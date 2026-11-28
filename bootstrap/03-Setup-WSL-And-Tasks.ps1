#Requires -Version 7.0
<#
.SYNOPSIS
  Step 3/3: Set up WSL2 Ubuntu dotfiles (Zsh, Oh My Zsh, Starship, Git, wsl.conf),
  Linux_Scripts, and Windows Task Scheduler tasks (Readest_Runner).
.EXAMPLE
  pwsh -NoProfile -File .\bootstrap\03-Setup-WSL-And-Tasks.ps1 -DryRun
.EXAMPLE
  pwsh -NoProfile -File .\bootstrap\03-Setup-WSL-And-Tasks.ps1
#>
[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$SkipWSL,
    [switch]$SkipTasks
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$scriptsBase = if (Test-Path -LiteralPath 'D:\') { 'D:\Scripts' } else { Join-Path $env:USERPROFILE 'Scripts' }

# 1. WSL Ubuntu setup & dotfile restore
if (-not $SkipWSL) {
    if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
        Write-Warning 'wsl.exe not found. Run "wsl --install -d Ubuntu" as Administrator and reboot, then re-run this script.'
    } else {
        $distros = @(& wsl.exe -l -q 2>$null | ForEach-Object { ($_ -replace "`0", '').Trim() } | Where-Object { $_ })
        if ($distros -notcontains 'Ubuntu') {
            if ($DryRun) {
                Write-Host '[DryRun] Ubuntu distro not installed; would run wsl --install -d Ubuntu'
            } else {
                Write-Warning 'Ubuntu WSL distro is not installed yet. Run: wsl --install -d Ubuntu, complete initial username setup, then re-run this script.'
            }
        } else {
            $wslUser = (& wsl.exe -d Ubuntu -- whoami 2>$null).Trim()
            if (-not $wslUser) { $wslUser = 'ubuntu' }
            $wslHomeUnc = "\\wsl.localhost\Ubuntu\home\$wslUser"

            if ($DryRun) {
                Write-Host "[DryRun] Would restore wsl.conf, .bashrc, .zshrc, .gitconfig, .profile, starship.toml, neon-cyberpunk.zsh-theme for WSL user '$wslUser'"
            } else {
                # Install zsh, oh-my-zsh, and starship inside Ubuntu if missing
                & wsl.exe -d Ubuntu -- bash -lc '
                    set -e
                    if ! command -v zsh >/dev/null 2>&1; then
                        sudo apt-get update && sudo apt-get install -y zsh curl git
                    fi
                    if [ ! -d "$HOME/.oh-my-zsh" ]; then
                        RUNZSH=no CHSH=no sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
                    fi
                    if ! command -v starship >/dev/null 2>&1; then
                        curl -sS https://starship.rs/install.sh | sh -s -- -y
                    fi
                '
                $wslPairs = @(
                    @{ Src = 'WSL\Ubuntu\etc\wsl.conf'; Dst = '\\wsl.localhost\Ubuntu\etc\wsl.conf' },
                    @{ Src = 'WSL\Ubuntu\home\ubuntu\.bashrc'; Dst = "$wslHomeUnc\.bashrc" },
                    @{ Src = 'WSL\Ubuntu\home\ubuntu\.zshrc'; Dst = "$wslHomeUnc\.zshrc" },
                    @{ Src = 'WSL\Ubuntu\home\ubuntu\.gitconfig'; Dst = "$wslHomeUnc\.gitconfig" },
                    @{ Src = 'WSL\Ubuntu\home\ubuntu\.profile'; Dst = "$wslHomeUnc\.profile" },
                    @{ Src = 'WSL\Ubuntu\home\ubuntu\.config\starship.toml'; Dst = "$wslHomeUnc\.config\starship.toml" },
                    @{ Src = 'WSL\Ubuntu\home\ubuntu\.oh-my-zsh\custom\themes\neon-cyberpunk.zsh-theme'; Dst = "$wslHomeUnc\.oh-my-zsh\custom\themes\neon-cyberpunk.zsh-theme" }
                )
                foreach ($p in $wslPairs) {
                    $src = Join-Path $repo $p.Src
                    if (-not (Test-Path -LiteralPath $src)) { continue }
                    [IO.Directory]::CreateDirectory((Split-Path -Parent $p.Dst)) | Out-Null
                    Copy-Item -LiteralPath $src -Destination $p.Dst -Force
                    Write-Host "Restored WSL: $($p.Dst)"
                }
                & wsl.exe -d Ubuntu -- bash -lc 'chsh -s "$(which zsh)" || true'
            }
        }
    }

    # Restore D:\Scripts\Linux_Scripts
    $linuxScriptsSrc = Join-Path $repo 'WSL\Linux_Scripts'
    if (Test-Path -LiteralPath $linuxScriptsSrc) {
        $linuxScriptsDst = Join-Path $scriptsBase 'Linux_Scripts'
        if ($DryRun) {
            Write-Host "[DryRun] Restore WSL\Linux_Scripts -> $linuxScriptsDst"
        } else {
            [IO.Directory]::CreateDirectory($linuxScriptsDst) | Out-Null
            Copy-Item -Path "$linuxScriptsSrc\*" -Destination $linuxScriptsDst -Force
            Write-Host "Restored: $linuxScriptsDst"
        }
    }
}

# 2. Scheduled Tasks (Readest_Runner)
if (-not $SkipTasks) {
    $readestExe = 'C:\Program Files\Readest\Readest.exe'
    if (Test-Path -LiteralPath $readestExe) {
        if ($DryRun) {
            Write-Host "[DryRun] Would register scheduled task Readest_Runner -> $readestExe"
        } else {
            $action = New-ScheduledTaskAction -Execute $readestExe -WorkingDirectory 'C:\Program Files\Readest'
            Register-ScheduledTask -TaskName 'Readest_Runner' -Action $action -Force | Out-Null
            Write-Host 'Registered scheduled task: Readest_Runner'
        }
    }
}

# 3. Reminder for O&O ShutUp10++
$oosu = Join-Path $repo 'Windows\System\OOSU10.cfg'
if (Test-Path -LiteralPath $oosu) {
    Write-Host "`nOptional privacy hardening: Open O&O ShutUp10++ and import $oosu" -ForegroundColor Yellow
}

Write-Host "`nStep 3 complete! Reboot or log out/in once so wsl.conf, startup apps, and shell changes settle cleanly." -ForegroundColor Green
