#Requires -Version 5.1
#Requires -RunAsAdministrator
<#
.SYNOPSIS
  Safely purge old temporary files, clear the current user's recycle bins,
  reset DNS/Winsock, and run DISM followed by SFC.
.EXAMPLE
  .\Invoke-WindowsMaintenance.ps1 -WhatIf
.EXAMPLE
  .\Invoke-WindowsMaintenance.ps1
.NOTES
  Run from an elevated Windows PowerShell or PowerShell 7 console. SFC /scannow
  can repair protected system files. A reboot is usually needed after Winsock reset.
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [ValidateRange(0, 8760)][int]$TempMinAgeHours = 24,
    [ValidateRange(0, 365)][int]$PrefetchMinAgeDays = 7,
    [ValidateRange(0, 365)][int]$UpdateMinAgeDays = 14,
    [switch]$SkipNetworkReset,
    [switch]$SkipSfc
)

$ErrorActionPreference = 'Stop'
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    throw 'This script runs only on Windows.'
}
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Start PowerShell as Administrator and run the script again.'
}
if (-not (Test-Path -LiteralPath 'C:\Windows\System32' -PathType Container)) {
    throw 'The expected C:\Windows installation was not found. No cleanup was started.'
}

$results = [System.Collections.Generic.List[object]]::new()
$nowUtc = [DateTime]::UtcNow

function New-Stats {
    return @{
        CandidateBytes = [long]0
        FreedBytes     = [long]0
        DeletedFiles   = 0
        SkippedFiles   = 0
        Errors         = 0
        Details        = [System.Collections.Generic.List[string]]::new()
    }
}

function Record-Error([hashtable]$Stats, [string]$Message) {
    $Stats.Errors++
    if ($Stats.Details.Count -lt 10) { $Stats.Details.Add($Message) }
}

function Test-ReparsePoint([IO.FileSystemInfo]$Item) {
    return (($Item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0)
}

function Clear-AgedTree([string]$Folder, [DateTime]$CutoffUtc, [bool]$Execute, [hashtable]$Stats) {
    try {
        $children = @(Get-ChildItem -LiteralPath $Folder -Force -ErrorAction Stop)
    } catch {
        Record-Error $Stats "Cannot list $Folder`: $($_.Exception.Message)"
        return
    }
    foreach ($entry in $children) {
        if (Test-ReparsePoint $entry) { $Stats.SkippedFiles++; continue }
        if ($entry.PSIsContainer) {
            Clear-AgedTree $entry.FullName $CutoffUtc $Execute $Stats
            if ($Execute -and $entry.LastWriteTimeUtc -lt $CutoffUtc) {
                # No -Recurse: a directory with new or locked contents stays intact.
                try { Remove-Item -LiteralPath $entry.FullName -Force -ErrorAction Stop }
                catch { } # Usually nonempty; individual file failures are counted above.
            }
            continue
        }
        if ($entry.LastWriteTimeUtc -ge $CutoffUtc) { $Stats.SkippedFiles++; continue }
        $Stats.CandidateBytes += [long]$entry.Length
        if (-not $Execute) { continue }
        try {
            # An exclusive open detects files held by an active process.
            $handle = [IO.File]::Open($entry.FullName, [IO.FileMode]::Open,
                [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
            $handle.Dispose()
            Remove-Item -LiteralPath $entry.FullName -Force -ErrorAction Stop
            $Stats.FreedBytes += [long]$entry.Length
            $Stats.DeletedFiles++
        } catch [IO.IOException] {
            $Stats.SkippedFiles++
        } catch [UnauthorizedAccessException] {
            $Stats.SkippedFiles++
        } catch {
            $Stats.SkippedFiles++
            Record-Error $Stats "Could not delete $($entry.FullName): $($_.Exception.Message)"
        }
    }
}

function Measure-TreeBytes([string]$Folder) {
    if (-not (Test-Path -LiteralPath $Folder -PathType Container)) { return [long]0 }
    $sum = [long]0
    foreach ($entry in (Get-ChildItem -LiteralPath $Folder -Force -ErrorAction Stop)) {
        if (Test-ReparsePoint $entry) { continue }
        if ($entry.PSIsContainer) { $sum += Measure-TreeBytes $entry.FullName }
        else { $sum += [long]$entry.Length }
    }
    return $sum
}

function Add-Result([string]$Section, [hashtable]$Stats, [string]$Status) {
    $results.Add([pscustomobject]@{
        Section     = $Section
        CandidateMB = [math]::Round($Stats.CandidateBytes / 1MB, 2)
        FreedMB     = [math]::Round($Stats.FreedBytes / 1MB, 2)
        Files       = $Stats.DeletedFiles
        Skipped     = $Stats.SkippedFiles
        Status      = $Status
    })
    foreach ($detail in $Stats.Details) { Write-Warning $detail }
}

function Invoke-Native([string]$Program, [string[]]$Arguments) {
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Program exited with code $LASTEXITCODE."
    }
}

try {
    # Enumerate real local user profiles instead of guessing C:\Users\*.
    $tempStats = New-Stats
    $tempRoots = [System.Collections.Generic.List[string]]::new()
    $tempRoots.Add('C:\Windows\Temp')
    try {
        $profiles = @(Get-CimInstance -ClassName Win32_UserProfile -ErrorAction Stop |
            Where-Object { -not $_.Special -and $_.LocalPath })
        foreach ($profile in $profiles) {
            $profilePath = [IO.Path]::GetFullPath($profile.LocalPath)
            $candidate = [IO.Path]::GetFullPath((Join-Path $profilePath 'AppData\Local\Temp'))
            if ($candidate.StartsWith($profilePath.TrimEnd('\') + '\',
                [StringComparison]::OrdinalIgnoreCase)) {
                $tempRoots.Add($candidate)
            }
        }
    } catch {
        Record-Error $tempStats "Could not enumerate user profiles: $($_.Exception.Message)"
    }
    foreach ($root in ($tempRoots | Select-Object -Unique)) {
        try {
            if (-not (Test-Path -LiteralPath $root -PathType Container)) { continue }
            $rootInfo = Get-Item -LiteralPath $root -Force
            if (Test-ReparsePoint $rootInfo) { $tempStats.SkippedFiles++; continue }
            $execute = $PSCmdlet.ShouldProcess($root, "Purge files older than $TempMinAgeHours hours")
            Clear-AgedTree $root $nowUtc.AddHours(-$TempMinAgeHours) $execute $tempStats
        } catch {
            Record-Error $tempStats "Temp cleanup failed in $root`: $($_.Exception.Message)"
        }
    }
    Add-Result 'Temp files' $tempStats $(if ($tempStats.Errors) { 'Partial' } elseif ($WhatIfPreference) { 'Preview' } else { 'Done' })

    $prefetchStats = New-Stats
    $prefetchRoot = 'C:\Windows\Prefetch'
    try {
        if (Test-Path -LiteralPath $prefetchRoot -PathType Container) {
            $info = Get-Item -LiteralPath $prefetchRoot -Force
            if (Test-ReparsePoint $info) { throw 'Prefetch root is a reparse point.' }
            $execute = $PSCmdlet.ShouldProcess($prefetchRoot, "Purge files older than $PrefetchMinAgeDays days")
            Clear-AgedTree $prefetchRoot $nowUtc.AddDays(-$PrefetchMinAgeDays) $execute $prefetchStats
        }
    } catch { Record-Error $prefetchStats $_.Exception.Message }
    Add-Result 'Prefetch' $prefetchStats $(if ($prefetchStats.Errors) { 'Partial' } elseif ($WhatIfPreference) { 'Preview' } else { 'Done' })

    $recycleStats = New-Stats
    try {
        $sid = $identity.User.Value
        $drives = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType = 2 OR DriveType = 3' |
            ForEach-Object { $_.DeviceID.TrimEnd(':') } | Sort-Object -Unique)
        foreach ($drive in $drives) {
            $bin = Join-Path "${drive}:\" (Join-Path '$Recycle.Bin' $sid)
            try {
                $before = $null
                try {
                    $before = Measure-TreeBytes $bin
                    $recycleStats.CandidateBytes += $before
                } catch {
                    Record-Error $recycleStats "Could not measure recycle bin on ${drive}: $($_.Exception.Message)"
                }
                if ($PSCmdlet.ShouldProcess("${drive}: recycle bin", 'Empty current-user recycle bin')) {
                    # -Force disables Clear-RecycleBin's own WhatIf; outer ShouldProcess protects it.
                    Clear-RecycleBin -DriveLetter $drive -Force -Confirm:$false -ErrorAction Stop
                    if ($null -ne $before) {
                        try {
                            $after = Measure-TreeBytes $bin
                            $recycleStats.FreedBytes += [math]::Max([long]0, $before - $after)
                        } catch {
                            Record-Error $recycleStats "Could not remeasure recycle bin on ${drive}: $($_.Exception.Message)"
                        }
                    }
                }
            } catch {
                Record-Error $recycleStats "Recycle bin on ${drive}: $($_.Exception.Message)"
            }
        }
    } catch { Record-Error $recycleStats $_.Exception.Message }
    Add-Result 'Recycle Bin' $recycleStats $(if ($recycleStats.Errors) { 'Partial' } elseif ($WhatIfPreference) { 'Preview' } else { 'Done' })

    $updateStats = New-Stats
    $updateRoot = 'C:\Windows\SoftwareDistribution\Download'
    $updateStatus = 'Done'
    $wasRunning = [System.Collections.Generic.List[string]]::new()
    try {
        if (Test-Path -LiteralPath $updateRoot -PathType Container) {
            $info = Get-Item -LiteralPath $updateRoot -Force
            if (Test-ReparsePoint $info) { throw 'Windows Update cache root is a reparse point.' }
            $execute = $PSCmdlet.ShouldProcess($updateRoot,
                "Purge cached downloads older than $UpdateMinAgeDays days")
            if ($execute) {
                $servicing = @(Get-Process -Name 'TiWorker', 'TrustedInstaller',
                    'MoUsoCoreWorker' -ErrorAction SilentlyContinue)
                if ($servicing.Count) {
                    $execute = $false
                    $updateStatus = 'Skipped: servicing active'
                } else {
                    foreach ($name in @('bits', 'wuauserv')) {
                        $service = Get-Service -Name $name -ErrorAction Stop
                        if ($service.Status -eq 'Running') {
                            $wasRunning.Add($name)
                            Stop-Service -Name $name -ErrorAction Stop
                            (Get-Service -Name $name).WaitForStatus('Stopped',
                                [TimeSpan]::FromSeconds(20))
                        }
                    }
                    $stillRunning = @(Get-Service -Name 'bits', 'wuauserv' |
                        Where-Object { $_.Status -ne 'Stopped' })
                    if ($stillRunning.Count) {
                        throw 'BITS or Windows Update restarted before cache cleanup.'
                    }
                }
            } else { $updateStatus = 'Preview' }
            if ($updateStatus -ne 'Skipped: servicing active') {
                Clear-AgedTree $updateRoot $nowUtc.AddDays(-$UpdateMinAgeDays) $execute $updateStats
            }
        }
    } catch {
        Record-Error $updateStats "Update cache cleanup failed: $($_.Exception.Message)"
        $updateStatus = 'Partial'
    } finally {
        foreach ($name in $wasRunning) {
            try {
                if ((Get-Service -Name $name).Status -eq 'Stopped') {
                    Start-Service -Name $name -ErrorAction Stop
                }
            } catch {
                Record-Error $updateStats "Could not restart $name`: $($_.Exception.Message)"
                $updateStatus = 'Partial'
            }
        }
    }
    if ($updateStats.Errors -and $updateStatus -eq 'Done') { $updateStatus = 'Partial' }
    Add-Result 'Update cache' $updateStats $updateStatus

    $networkStats = New-Stats
    $networkStatus = if ($SkipNetworkReset) { 'Skipped by option' } else { 'Done' }
    if (-not $SkipNetworkReset) {
        if ($PSCmdlet.ShouldProcess('DNS cache and Winsock catalog', 'Flush DNS and reset Winsock')) {
            try { Invoke-Native -Program 'ipconfig.exe' -Arguments @('/flushdns') }
            catch {
                Record-Error $networkStats "DNS flush failed: $($_.Exception.Message)"
                $networkStatus = 'Partial'
            }
            try {
                Invoke-Native -Program 'netsh.exe' -Arguments @('winsock', 'reset')
                Write-Host 'Winsock reset completed. Restart Windows before judging network results.'
            } catch {
                Record-Error $networkStats "Winsock reset failed: $($_.Exception.Message)"
                $networkStatus = 'Partial'
            }
        } else { $networkStatus = 'Preview' }
    }
    Add-Result 'DNS / Winsock' $networkStats $networkStatus

    $dismStats = New-Stats
    $dismStatus = 'Done'
    try {
        if ($PSCmdlet.ShouldProcess('Windows component store', 'Run DISM /CheckHealth')) {
            Invoke-Native -Program 'dism.exe' -Arguments @('/Online', '/Cleanup-Image', '/CheckHealth')
        } else { $dismStatus = 'Preview' }
    } catch {
        Record-Error $dismStats "DISM failed: $($_.Exception.Message)"
        $dismStatus = 'Failed'
    }
    Add-Result 'DISM CheckHealth' $dismStats $dismStatus

    $sfcStats = New-Stats
    $sfcStatus = if ($SkipSfc) { 'Skipped by option' } else { 'Done' }
    if (-not $SkipSfc) {
        try {
            if ($PSCmdlet.ShouldProcess('Protected system files', 'Run SFC /scannow')) {
                Write-Host 'Starting SFC /scannow. This can take a while and may repair system files.'
                Invoke-Native -Program 'sfc.exe' -Arguments @('/scannow')
            } else { $sfcStatus = 'Preview' }
        } catch {
            Record-Error $sfcStats "SFC failed: $($_.Exception.Message)"
            $sfcStatus = 'Failed'
        }
    }
    Add-Result 'SFC scan' $sfcStats $sfcStatus
} finally {
    Write-Host "`nMaintenance summary (MB = logical file bytes / 1,048,576):"
    $results | Format-Table -AutoSize | Out-String | Write-Host
    $total = ($results | Measure-Object -Property FreedMB -Sum).Sum
    Write-Host ('Total measured freed: {0:N2} MB' -f $total)
}

if (@($results | Where-Object { $_.Status -in @('Partial', 'Failed') }).Count) { exit 1 }
