#Requires -Version 7.0
<#
.SYNOPSIS
  Copy live configuration files, custom scripts, and registry/system exports into
  my-config-backup, scan for accidental credentials, then commit and push changes.
.EXAMPLE
  pwsh -NoProfile -File .\sync-dotfiles.ps1 -DryRun
.EXAMPLE
  pwsh -NoProfile -File .\sync-dotfiles.ps1 -SkipExports
.EXAMPLE
  pwsh -NoProfile -File .\sync-dotfiles.ps1
#>
[CmdletBinding()]
param(
    [string]$RepoPath,
    [string]$AutoHotkeyDirectory = 'D:\Scripts\AutoHotkey',
    [switch]$DryRun,
    [switch]$SkipExports,
    [switch]$SkipPush
)

$ErrorActionPreference = 'Stop'
if (-not $RepoPath) {
    if (-not $env:OneDrive) { throw 'Pass -RepoPath (the OneDrive environment variable is unavailable).' }
    $RepoPath = Join-Path $env:OneDrive 'Desktop\my-config-backup'
}
$repo = (Resolve-Path -LiteralPath $RepoPath).Path
if (-not (Test-Path -LiteralPath (Join-Path $repo '.git'))) { throw "Not a Git checkout: $repo" }

function Git([string[]]$Arguments) {
    $result = & git.exe -C $repo @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "git $($Arguments -join ' ') failed (exit $LASTEXITCODE): $($result -join ' ')"
    }
    return $result
}

if (-not $DryRun) {
    $alreadyStaged = @(Git -Arguments @('diff', '--cached', '--name-only'))
    if ($alreadyStaged.Count) { throw "The Git index already has staged changes: $($alreadyStaged -join ', '). Commit or unstage them first." }
}

$profileRoot = $env:USERPROFILE
$roaming = $env:APPDATA
$local = $env:LOCALAPPDATA
$oneDriveDesktop = Join-Path $env:OneDrive 'Desktop'
$oneDriveDocuments = Join-Path $env:OneDrive 'Documents'
$wsl = '\\wsl.localhost\Ubuntu'
$terminal = Join-Path $local 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState'
$nvim = Join-Path $local 'nvim'
$mappings = [System.Collections.Generic.List[object]]::new()

function Map([string]$Source, [string]$Destination) {
    $mappings.Add([pscustomobject]@{ Source = $Source; Destination = $Destination })
}

function Copy-AtomicIfChanged([string]$Source, [string]$Target) {
    $sourceHash = (Get-FileHash -LiteralPath $Source -Algorithm SHA256).Hash
    $targetHash = if (Test-Path -LiteralPath $Target -PathType Leaf) { (Get-FileHash -LiteralPath $Target -Algorithm SHA256).Hash } else { $null }
    if ($sourceHash -eq $targetHash) { return $false }
    $parent = Split-Path -Parent $Target
    [IO.Directory]::CreateDirectory($parent) | Out-Null
    $temporary = "$Target.sync-$([guid]::NewGuid().ToString('N')).tmp"
    try {
        Copy-Item -LiteralPath $Source -Destination $temporary -ErrorAction Stop
        [IO.File]::Move($temporary, $Target, $true)
    } finally {
        if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Force }
    }
    return $true
}

# --- Core Terminals, Shells & Editors ---
Map (Join-Path $roaming 'alacritty\alacritty.toml') 'Windows/Alacritty/alacritty.toml'
Map (Join-Path $roaming 'Zellij\config\config.kdl') 'Windows/Zellij/config.kdl'
Map (Join-Path $roaming 'Zellij\config\powershell-no-logo.cmd') 'Windows/Zellij/powershell-no-logo.cmd'
Map (Join-Path $nvim 'init.lua') 'Windows/Neovim/init.lua'
Map (Join-Path $nvim 'lazy-lock.json') 'Windows/Neovim/lazy-lock.json'
Map (Join-Path $nvim 'colors\vscode_black.lua') 'Windows/Neovim/colors/vscode_black.lua'
Map (Join-Path $nvim 'bin\zig-cc.cmd') 'Windows/Neovim/bin/zig-cc.cmd'
Map (Join-Path $nvim 'templates\template.java') 'Windows/Neovim/templates/template.java'
Map (Join-Path $oneDriveDocuments 'PowerShell\Microsoft.PowerShell_profile.ps1') 'Windows/PowerShell/Microsoft.PowerShell_profile.ps1'
Map (Join-Path $oneDriveDocuments 'PowerShell\powershell.config.json') 'Windows/PowerShell/powershell.config.json'
Map (Join-Path $oneDriveDocuments 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1') 'Windows/PowerShell/WindowsPowerShell_profile.ps1'
Map (Join-Path $profileRoot '.config\powershell\winget-tool-directories.txt') 'Windows/PowerShell/winget-tool-directories.txt'
Map (Join-Path $profileRoot '.config\starship.toml') 'Windows/Starship/starship.toml'
Map (Join-Path $profileRoot '.gitconfig') 'Windows/Git/.gitconfig'
Map (Join-Path $roaming 'yazi\config\keymap.toml') 'Windows/Yazi/keymap.toml'
Map (Join-Path $terminal 'settings.json') 'Windows/Windows Terminal/settings.json'

foreach ($name in @('cyberpunk-avatar.jpg', 'cyberpunk-back.png', 'cyberpunk-front.png', 'final-terminal-clean.png', 'gemini-neon-warrior.png', 'wallpaper-credits.txt')) {
    Map (Join-Path $terminal "wallpapers\$name") "Windows/Windows Terminal/wallpapers/$name"
}

# --- AutoHotkey v2 (exclude nested .git) ---
foreach ($name in @('Combined_shortcuts.ahk', 'FindCopilot.ahk', 'BackUp_AutoHotKey.txt', 'VirtualDesktopAccessor.dll')) {
    Map (Join-Path $AutoHotkeyDirectory $name) "Windows/AutoHotkey/$name"
}

# --- Desktop & Window Utilities ---
Map 'D:\Software\Portable\settings.ini' 'Windows/WinXCorners/settings.ini'
Map (Join-Path $roaming 'OpenShell\Pinned\startscreen.lnk') 'Windows/Open-Shell/Pinned/startscreen.lnk'
Map 'E:\Settings\ExplorerPatcher_22621.4317.67.1.reg' 'Windows/ExplorerPatcher/ExplorerPatcher_2025-03-06_archive.reg'
Map 'E:\Settings\Menu Settings.xml' 'Windows/Open-Shell/Menu Settings (legacy 2025-03-06).xml'
Map 'E:\Settings\OOSU10.cfg' 'Windows/System/OOSU10.cfg'

# PowerToys (configs only, excluding Logs/Updates/telemetry)
$ptRoot = Join-Path $local 'Microsoft\PowerToys'
if (Test-Path -LiteralPath $ptRoot) {
    Map (Join-Path $ptRoot 'settings.json') 'Windows/PowerToys/settings.json'
    foreach ($f in @('default.json', 'editorSettings.json', 'settings.json')) {
        Map (Join-Path $ptRoot "Keyboard Manager\$f") "Windows/PowerToys/Keyboard Manager/$f"
    }
    foreach ($f in @('settings.json', 'applied-layouts.json')) {
        Map (Join-Path $ptRoot "FancyZones\$f") "Windows/PowerToys/FancyZones/$f"
    }
    Get-ChildItem -LiteralPath $ptRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        $mod = $_.Name
        if ($mod -in @('Logs', 'RunnerLogs', 'UpdateLogs', 'Updates', 'Keyboard Manager', 'FancyZones')) { return }
        Get-ChildItem -LiteralPath $_.FullName -Filter '*.json' -File -ErrorAction SilentlyContinue | ForEach-Object {
            Map $_.FullName "Windows/PowerToys/$mod/$($_.Name)"
        }
    }
}

# --- Apps, Media & Readers ---
Map (Join-Path $roaming 'Voidstar\FilePilot\FPilot-Config.json') 'Windows/FilePilot/FPilot-Config.json'
Map (Join-Path $local 'SumatraPDF\SumatraPDF-settings.txt') 'Windows/SumatraPDF/SumatraPDF-settings.txt'
Map (Join-Path $roaming 'Code\User\settings.json') 'Windows/VSCode/settings.json'
Map (Join-Path $roaming 'Code\User\keybindings.json') 'Windows/VSCode/keybindings.json'
Map (Join-Path $roaming 'qBittorrent\qBittorrent.ini') 'Windows/qBittorrent/qBittorrent.ini'
Map (Join-Path $profileRoot '.gemini\GEMINI.md') 'Windows/Gemini/GEMINI.md'

$zenProfile = Join-Path $roaming 'zen\Profiles\or7jt2fi.Default (release)'
Map (Join-Path $zenProfile 'customKeys.json') 'Windows/ZenBrowser/customKeys.json'
Map (Join-Path $zenProfile 'zen-themes.json') 'Windows/ZenBrowser/zen-themes.json'
Map (Join-Path $zenProfile 'chrome\zen-themes.css') 'Windows/ZenBrowser/chrome/zen-themes.css'
Map 'D:\Scripts\improvedtube_firefox.json' 'Windows/ZenBrowser/improvedtube_firefox.json'

# K-Lite static/HKLM files
Map (Join-Path $profileRoot 'Desktop\klite-backup\restore_settings.bat') 'Windows/K-Lite/restore_settings.bat'
Map (Join-Path $profileRoot 'Desktop\klite-backup\HKLM_KLCodecPack.reg') 'Windows/K-Lite/HKLM_KLCodecPack.reg'
Map (Join-Path $profileRoot 'Desktop\klite-backup\HKLM_LAV.reg') 'Windows/K-Lite/HKLM_LAV.reg'
Map (Join-Path $roaming 'MPC-HC\default.mpcpl') 'Windows/K-Lite/AppData_MPC-HC/default.mpcpl'

# FxSound & Peace EQ
Map (Join-Path $roaming 'FxSound\FxSound.settings') 'Windows/FxSound/FxSound.settings'
Get-ChildItem -Path (Join-Path $roaming 'FxSound\Presets\*.fac') -ErrorAction SilentlyContinue | ForEach-Object {
    Map $_.FullName "Windows/FxSound/Presets/$($_.Name)"
}
Get-ChildItem -Path (Join-Path $roaming 'FxSound\AutoSave\*.fac') -ErrorAction SilentlyContinue | ForEach-Object {
    Map $_.FullName "Windows/FxSound/AutoSave/$($_.Name)"
}
Get-ChildItem -Path (Join-Path $oneDriveDocuments 'Peace automatic configurations backup') -File -ErrorAction SilentlyContinue | ForEach-Object {
    Map $_.FullName "Windows/PeaceEQ/$($_.Name)"
}

# Obsidian & Calibre (explicitly exclude calibre/plugins/readest.json OAuth tokens)
foreach ($f in @('app.json', 'appearance.json', 'community-plugins.json', 'core-plugins.json', 'graph.json')) {
    Map "D:\Obsidian\.obsidian\$f" "Windows/Obsidian/$f"
}
foreach ($f in @('customize.py.json', 'global.py.json', 'gui.json', 'gui.py.json', 'tweak_book_gui.json', 'viewer-webengine.json')) {
    Map (Join-Path $roaming "calibre\$f") "Windows/Calibre/$f"
}
Map (Join-Path $roaming 'calibre\conversion\page_setup.py') 'Windows/Calibre/conversion/page_setup.py'
Map (Join-Path $roaming 'OpenComic\storage\config.json') 'Windows/OpenComic/config.json'
Map (Join-Path $roaming 'OpenComic\storage\shortcuts.json') 'Windows/OpenComic/shortcuts.json'

# --- Custom Scripts (exclude IAS.cmd & compiled EXEs) ---
Map (Join-Path $oneDriveDesktop 'Invoke-WindowsMaintenance.ps1') 'Windows/Scripts/Invoke-WindowsMaintenance.ps1'
Map (Join-Path $oneDriveDesktop 'MAINTENANCE-USAGE.md') 'Windows/Scripts/MAINTENANCE-USAGE.md'
Map (Join-Path $oneDriveDesktop 'Reset-NetworkToDefaults.bat') 'Windows/Scripts/Reset-NetworkToDefaults.bat'
Map 'D:\Scripts\Enable_Clipboard_History_for_all_users.reg' 'Windows/Scripts/Enable_Clipboard_History_for_all_users.reg'
Map 'D:\Scripts\Fix_PC_System_Services_Admin.bat' 'Windows/Scripts/Fix_PC_System_Services_Admin.bat'
Map 'D:\Scripts\Installed app list.ps1' 'Windows/Scripts/Installed app list.ps1'
Map 'D:\Scripts\Restart_explorer.bat' 'Windows/Scripts/Restart_explorer.bat'
Map 'D:\Scripts\safe_drive_organizer.py' 'Windows/Scripts/safe_drive_organizer.py'
Map 'D:\Scripts\fix_minimize_issue\Fix_Stuck_Minimize_Tooltip.bat' 'Windows/Scripts/fix_minimize_issue/Fix_Stuck_Minimize_Tooltip.bat'
Map 'D:\Scripts\fix_minimize_issue\Fix_Stuck_Tooltip.bat' 'Windows/Scripts/fix_minimize_issue/Fix_Stuck_Tooltip.bat'

# --- WSL / Ubuntu & Linux Scripts ---
Map (Join-Path $wsl 'etc\wsl.conf') 'WSL/Ubuntu/etc/wsl.conf'
Map (Join-Path $wsl 'home\ubuntu\.bashrc') 'WSL/Ubuntu/home/ubuntu/.bashrc'
Map (Join-Path $wsl 'home\ubuntu\.zshrc') 'WSL/Ubuntu/home/ubuntu/.zshrc'
Map (Join-Path $wsl 'home\ubuntu\.gitconfig') 'WSL/Ubuntu/home/ubuntu/.gitconfig'
Map (Join-Path $wsl 'home\ubuntu\.profile') 'WSL/Ubuntu/home/ubuntu/.profile'
Map (Join-Path $wsl 'home\ubuntu\.config\starship.toml') 'WSL/Ubuntu/home/ubuntu/.config/starship.toml'
Map (Join-Path $wsl 'home\ubuntu\.oh-my-zsh\custom\themes\neon-cyberpunk.zsh-theme') 'WSL/Ubuntu/home/ubuntu/.oh-my-zsh/custom/themes/neon-cyberpunk.zsh-theme'
Get-ChildItem -Path 'D:\Scripts\Linux_Scripts' -File -ErrorAction SilentlyContinue | ForEach-Object {
    Map $_.FullName "WSL/Linux_Scripts/$($_.Name)"
}

$stagePaths = [System.Collections.Generic.List[string]]::new()
$changed = 0
$missing = 0
foreach ($item in $mappings) {
    $source = $item.Source
    $relative = $item.Destination
    $target = Join-Path $repo ($relative.Replace('/', [IO.Path]::DirectorySeparatorChar))
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
        Write-Warning "Skipped unavailable source: $source"
        $missing++
        continue
    }
    $stagePaths.Add($relative)
    $sourceHash = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
    $targetHash = if (Test-Path -LiteralPath $target -PathType Leaf) { (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash } else { $null }
    if ($sourceHash -eq $targetHash) { continue }
    Write-Host "Update: $relative"
    $changed++
    if ($DryRun) { continue }
    Copy-AtomicIfChanged -Source $source -Target $target | Out-Null
}

# --- Dynamic Registry & System Exports ---
$exportPaths = @(
    'Windows/ExplorerPatcher/ExplorerPatcher_live.reg',
    'Windows/Open-Shell/OpenShell_Settings_live.reg',
    'Windows/K-Lite/HKCU_LAV.reg',
    'Windows/K-Lite/HKCU_MPC-HC.reg',
    'Windows/K-Lite/HKCU_MPC-BE_Filters.reg',
    'Windows/K-Lite/HKCU_madshi.reg',
    'Windows/ShellExtensions/SageThumbs.reg',
    'Windows/CDisplayEx/CDisplayEx_Options.reg',
    'Windows/CDisplayEx/CDisplayEx_Shortcuts.reg',
    'Windows/VSCode/extensions.txt',
    'Windows/System/installed-apps.txt',
    'Windows/System/winget-packages.json',
    'Windows/System/user-env-vars.json',
    'Windows/System/startup-and-tasks.txt'
)

if (-not $DryRun -and -not $SkipExports) {
    $tmpDir = Join-Path ([IO.Path]::GetTempPath()) ("cfg-export-" + [guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($tmpDir) | Out-Null
    try {
        function Export-RegKey([string]$KeyPath, [string]$RelDest) {
            $tmpOut = Join-Path $tmpDir 'export.reg'
            & reg.exe export $KeyPath $tmpOut /y 2>$null | Out-Null
            if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $tmpOut)) {
                $dst = Join-Path $repo ($RelDest.Replace('/', [IO.Path]::DirectorySeparatorChar))
                if (Copy-AtomicIfChanged -Source $tmpOut -Target $dst) { Write-Host "Exported: $RelDest" }
            }
        }

        Export-RegKey 'HKCU\Software\ExplorerPatcher' 'Windows/ExplorerPatcher/ExplorerPatcher_live.reg'
        Export-RegKey 'HKCU\Software\LAV' 'Windows/K-Lite/HKCU_LAV.reg'
        Export-RegKey 'HKCU\Software\MPC-HC' 'Windows/K-Lite/HKCU_MPC-HC.reg'
        Export-RegKey 'HKCU\Software\MPC-BE Filters' 'Windows/K-Lite/HKCU_MPC-BE_Filters.reg'
        Export-RegKey 'HKCU\Software\madshi' 'Windows/K-Lite/HKCU_madshi.reg'
        Export-RegKey 'HKCU\Software\SageThumbs' 'Windows/ShellExtensions/SageThumbs.reg'
        Export-RegKey 'HKCU\Software\CDisplayEx\Options' 'Windows/CDisplayEx/CDisplayEx_Options.reg'
        Export-RegKey 'HKCU\Software\CDisplayEx\Shortcuts' 'Windows/CDisplayEx/CDisplayEx_Shortcuts.reg'

        # Open-Shell Settings-only export (skip MRU & ItemRanks history)
        $osTmp1 = Join-Path $tmpDir 'os1.reg'
        $osTmp2 = Join-Path $tmpDir 'os2.reg'
        $osTmp3 = Join-Path $tmpDir 'os3.reg'
        $osMerged = Join-Path $tmpDir 'OpenShell_Settings_live.reg'
        & reg.exe export 'HKCU\Software\OpenShell\StartMenu\Settings' $osTmp1 /y 2>$null | Out-Null
        & reg.exe export 'HKCU\Software\OpenShell\ClassicExplorer\Settings' $osTmp2 /y 2>$null | Out-Null
        & reg.exe export 'HKCU\Software\OpenShell\OpenShell\Settings' $osTmp3 /y 2>$null | Out-Null
        $lines = @()
        if (Test-Path $osTmp1) { $lines += Get-Content -LiteralPath $osTmp1 -Encoding Unicode }
        if (Test-Path $osTmp2) { $lines += (Get-Content -LiteralPath $osTmp2 -Encoding Unicode | Select-Object -Skip 1) }
        if (Test-Path $osTmp3) { $lines += (Get-Content -LiteralPath $osTmp3 -Encoding Unicode | Select-Object -Skip 1) }
        if ($lines.Count) {
            $lines | Set-Content -LiteralPath $osMerged -Encoding Unicode
            $dstOs = Join-Path $repo 'Windows\Open-Shell\OpenShell_Settings_live.reg'
            if (Copy-AtomicIfChanged -Source $osMerged -Target $dstOs) { Write-Host 'Exported: Windows/Open-Shell/OpenShell_Settings_live.reg' }
        }

        if (Get-Command code -ErrorAction SilentlyContinue) {
            $extTmp = Join-Path $tmpDir 'extensions.txt'
            & code --list-extensions 2>$null | Set-Content -LiteralPath $extTmp -Encoding utf8
            if (Copy-AtomicIfChanged -Source $extTmp -Target (Join-Path $repo 'Windows\VSCode\extensions.txt')) { Write-Host 'Exported: Windows/VSCode/extensions.txt' }
        }

        if (Test-Path -LiteralPath 'D:\Scripts\Installed app list.ps1') {
            $appsTmp = Join-Path $tmpDir 'installed-apps.txt'
            & 'D:\Scripts\Installed app list.ps1' | Out-String -Width 200 | Set-Content -LiteralPath $appsTmp -Encoding utf8
            if (Copy-AtomicIfChanged -Source $appsTmp -Target (Join-Path $repo 'Windows\System\installed-apps.txt')) { Write-Host 'Exported: Windows/System/installed-apps.txt' }
        }

        if (Get-Command winget -ErrorAction SilentlyContinue) {
            $wgTmp = Join-Path $tmpDir 'winget-packages.json'
            & winget export -o $wgTmp --accept-source-agreements 2>$null | Out-Null
            if (Test-Path -LiteralPath $wgTmp) {
                if (Copy-AtomicIfChanged -Source $wgTmp -Target (Join-Path $repo 'Windows\System\winget-packages.json')) { Write-Host 'Exported: Windows/System/winget-packages.json' }
            }
        }

        $envTmp = Join-Path $tmpDir 'user-env-vars.json'
        $envObj = [ordered]@{
            UserEnvironment = [ordered]@{}
            UserPathEntries = ([Environment]::GetEnvironmentVariable('Path', 'User') -split ';' | Where-Object { $_ })
        }
        foreach ($k in ([Environment]::GetEnvironmentVariables('User').Keys | Sort-Object)) {
            if ($k -ne 'Path') { $envObj.UserEnvironment[$k] = [Environment]::GetEnvironmentVariable($k, 'User') }
        }
        $envObj | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $envTmp -Encoding utf8
        if (Copy-AtomicIfChanged -Source $envTmp -Target (Join-Path $repo 'Windows\System\user-env-vars.json')) { Write-Host 'Exported: Windows/System/user-env-vars.json' }

        $tasksTmp = Join-Path $tmpDir 'startup-and-tasks.txt'
        $sh = New-Object -ComObject WScript.Shell
        $startupItems = Get-ChildItem "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup\*.lnk", "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup\*.lnk" -ErrorAction SilentlyContinue | ForEach-Object {
            $s = $sh.CreateShortcut($_.FullName)
            "$($_.Name) -> $($s.TargetPath) $($s.Arguments)"
        }
        $tasks = Get-ScheduledTask | Where-Object { $_.TaskPath -notlike "\Microsoft\*" } | Select-Object TaskName, TaskPath, State | Format-Table -AutoSize | Out-String
        $hkcuRun = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' | Select-Object * -ExcludeProperty PSPath, PSParentPath, PSChildName, PSDrive, PSProvider | Out-String
        $hklmRun = Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run' | Select-Object * -ExcludeProperty PSPath, PSParentPath, PSChildName, PSDrive, PSProvider | Out-String
        @('=== Startup Folder Shortcuts ===', $startupItems, "`n=== HKCU Run ===", $hkcuRun, '=== HKLM Run ===', $hklmRun, '=== Non-Microsoft Scheduled Tasks ===', $tasks) | Set-Content -LiteralPath $tasksTmp -Encoding utf8
        if (Copy-AtomicIfChanged -Source $tasksTmp -Target (Join-Path $repo 'Windows\System\startup-and-tasks.txt')) { Write-Host 'Exported: Windows/System/startup-and-tasks.txt' }
    } finally {
        Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host "Compared $($mappings.Count) file sources; $changed file(s) need copying; $missing source(s) unavailable."
if ($DryRun) {
    Write-Host 'Dry run: no files copied, exports refreshed, staged, committed, or pushed.'
    exit 0
}

foreach ($relative in ($exportPaths + @('.gitignore', 'README.md', 'sync-dotfiles.ps1', 'SYNC.md', 'RESTORE PATHS.txt', 'CONFIG_INVENTORY.md', 'bootstrap/README.md', 'bootstrap/01-Install-Apps.ps1', 'bootstrap/02-Restore-Configs.ps1', 'bootstrap/03-Setup-WSL-And-Tasks.ps1'))) {
    if (Test-Path -LiteralPath (Join-Path $repo $relative) -PathType Leaf) { $stagePaths.Add($relative) }
}
foreach ($relative in ($stagePaths | Select-Object -Unique)) {
    Git -Arguments @('add', '-A', '--', $relative) | Out-Null
}
$stagedNames = @(Git -Arguments @('diff', '--cached', '--name-only'))
if (-not $stagedNames.Count) { Write-Host 'No changes to commit or push.'; exit 0 }

# Stop on common credential/token formats in added lines, before anything is committed or sent.
$patterns = @(
    '-----BEGIN (?:OPENSSH |RSA |EC |DSA )?PRIVATE KEY-----',
    'github_pat_[A-Za-z0-9_]{20,}',
    'gh[pousr]_[A-Za-z0-9]{30,}',
    'AKIA[0-9A-Z]{16}',
    'xox[baprs]-[A-Za-z0-9-]{20,}',
    '\bsk-[A-Za-z0-9_-]{32,}',
    'eyJ[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}'
)
$patch = @(Git -Arguments (@('diff', '--cached', '--no-ext-diff', '--unified=0', '--') + $stagedNames))
foreach ($line in $patch) {
    if ($line.StartsWith('+') -and -not $line.StartsWith('+++')) {
        foreach ($pattern in $patterns) {
            if ($line -cmatch $pattern) { throw 'Potential credential or JWT found in staged additions. Review the staged diff; no commit or push was made.' }
        }
    }
}

Write-Host "Staged ($($stagedNames.Count) files): $($stagedNames -join ', ')"
$message = 'Config backup ' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')
Git -Arguments @('commit', '-m', $message) | Out-Host
if ($SkipPush) { Write-Host 'Committed locally; push skipped.'; exit 0 }

$branch = @(Git -Arguments @('branch', '--show-current'))[0]
if ($branch -ne 'main') { throw "Committed locally, but push requires the main branch (current: $branch)." }
Git -Arguments @('fetch', '--quiet', 'origin', 'main') | Out-Null
& git.exe -C $repo merge-base --is-ancestor 'origin/main' 'HEAD'
if ($LASTEXITCODE -ne 0) { throw 'Committed locally, but origin/main has diverged. Resolve it before pushing.' }
Git -Arguments @('push', 'origin', 'HEAD:main') | Out-Host
Write-Host 'Backup committed and pushed.'
