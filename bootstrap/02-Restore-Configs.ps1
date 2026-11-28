#Requires -Version 7.0
<#
.SYNOPSIS
  Step 2/3: Restore all config files, registry exports (ExplorerPatcher, Open-Shell,
  K-Lite, SageThumbs, CDisplayEx), PowerToys, AutoHotkey, WinXCorners, scripts,
  Startup shortcuts, and custom user environment variables.
.EXAMPLE
  pwsh -NoProfile -File .\bootstrap\02-Restore-Configs.ps1 -DryRun
.EXAMPLE
  pwsh -NoProfile -File .\bootstrap\02-Restore-Configs.ps1
#>
[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$SkipRegistry,
    [switch]$SkipRestartExplorer
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'

$roaming = $env:APPDATA
$local = $env:LOCALAPPDATA
$profileRoot = $env:USERPROFILE
$docsRoot = if ($env:OneDrive -and (Test-Path -LiteralPath (Join-Path $env:OneDrive 'Documents'))) {
    Join-Path $env:OneDrive 'Documents'
} else {
    [Environment]::GetFolderPath('MyDocuments')
}
$desktopRoot = if ($env:OneDrive -and (Test-Path -LiteralPath (Join-Path $env:OneDrive 'Desktop'))) {
    Join-Path $env:OneDrive 'Desktop'
} else {
    [Environment]::GetFolderPath('Desktop')
}
$scriptsBase = if (Test-Path -LiteralPath 'D:\') { 'D:\Scripts' } else { Join-Path $profileRoot 'Scripts' }
$ahkDir = Join-Path $scriptsBase 'AutoHotkey'
$winXDir = if (Test-Path -LiteralPath 'D:\') { 'D:\Software\Portable' } else { Join-Path $local 'Programs\WinXCorners' }

function Restore-File([string]$RelSrc, [string]$DestPath) {
    $src = Join-Path $repo ($RelSrc.Replace('/', [IO.Path]::DirectorySeparatorChar))
    if (-not (Test-Path -LiteralPath $src -PathType Leaf)) { return }
    if ($DryRun) {
        Write-Host "[DryRun] Copy $RelSrc -> $DestPath"
        return
    }
    [IO.Directory]::CreateDirectory((Split-Path -Parent $DestPath)) | Out-Null
    if (Test-Path -LiteralPath $DestPath -PathType Leaf) {
        $srcHash = (Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash
        $dstHash = (Get-FileHash -LiteralPath $DestPath -Algorithm SHA256).Hash
        if ($srcHash -eq $dstHash) { return }
        Copy-Item -LiteralPath $DestPath -Destination "$DestPath.bak-$stamp" -Force
    }
    Copy-Item -LiteralPath $src -Destination $DestPath -Force
    Write-Host "Restored: $DestPath"
}

function Restore-Tree([string]$RelSrcDir, [string]$DestDir) {
    $srcDir = Join-Path $repo ($RelSrcDir.Replace('/', [IO.Path]::DirectorySeparatorChar))
    if (-not (Test-Path -LiteralPath $srcDir -PathType Container)) { return }
    Get-ChildItem -LiteralPath $srcDir -File -Recurse | ForEach-Object {
        $rel = $_.FullName.Substring($srcDir.Length).TrimStart('\', '/')
        $relRepo = ($RelSrcDir.TrimEnd('/') + '/' + $rel.Replace('\', '/'))
        Restore-File $relRepo (Join-Path $DestDir $rel)
    }
}

# 1. Terminals, Shells, Prompts & Editors
Restore-File 'Windows/Alacritty/alacritty.toml' (Join-Path $roaming 'alacritty\alacritty.toml')
Restore-File 'Windows/Zellij/config.kdl' (Join-Path $roaming 'Zellij\config\config.kdl')
Restore-File 'Windows/Zellij/powershell-no-logo.cmd' (Join-Path $roaming 'Zellij\config\powershell-no-logo.cmd')
Restore-File 'Windows/Starship/starship.toml' (Join-Path $profileRoot '.config\starship.toml')
Restore-File 'Windows/Git/.gitconfig' (Join-Path $profileRoot '.gitconfig')
Restore-File 'Windows/Yazi/keymap.toml' (Join-Path $roaming 'yazi\config\keymap.toml')
Restore-Tree 'Windows/Neovim' (Join-Path $local 'nvim')

Restore-File 'Windows/PowerShell/Microsoft.PowerShell_profile.ps1' (Join-Path $docsRoot 'PowerShell\Microsoft.PowerShell_profile.ps1')
Restore-File 'Windows/PowerShell/powershell.config.json' (Join-Path $docsRoot 'PowerShell\powershell.config.json')
Restore-File 'Windows/PowerShell/WindowsPowerShell_profile.ps1' (Join-Path $docsRoot 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1')
Restore-File 'Windows/PowerShell/winget-tool-directories.txt' (Join-Path $profileRoot '.config\powershell\winget-tool-directories.txt')

$wtState = Join-Path $local 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState'
Restore-File 'Windows/Windows Terminal/settings.json' (Join-Path $wtState 'settings.json')
Restore-Tree 'Windows/Windows Terminal/wallpapers' (Join-Path $wtState 'wallpapers')

Restore-File 'Windows/VSCode/settings.json' (Join-Path $roaming 'Code\User\settings.json')
Restore-File 'Windows/VSCode/keybindings.json' (Join-Path $roaming 'Code\User\keybindings.json')

# 2. Desktop Utilities, AutoHotkey, PowerToys, WinXCorners
Restore-Tree 'Windows/AutoHotkey' $ahkDir
Restore-File 'Windows/WinXCorners/settings.ini' (Join-Path $winXDir 'settings.ini')
Restore-File 'Windows/Open-Shell/Pinned/startscreen.lnk' (Join-Path $roaming 'OpenShell\Pinned\startscreen.lnk')
Restore-Tree 'Windows/PowerToys' (Join-Path $local 'Microsoft\PowerToys')

# 3. Apps, Readers & Audio/Media
Restore-File 'Windows/FilePilot/FPilot-Config.json' (Join-Path $roaming 'Voidstar\FilePilot\FPilot-Config.json')
Restore-File 'Windows/SumatraPDF/SumatraPDF-settings.txt' (Join-Path $local 'SumatraPDF\SumatraPDF-settings.txt')
Restore-File 'Windows/qBittorrent/qBittorrent.ini' (Join-Path $roaming 'qBittorrent\qBittorrent.ini')
Restore-Tree 'Windows/FxSound' (Join-Path $roaming 'FxSound')
Restore-Tree 'Windows/PeaceEQ' (Join-Path $docsRoot 'Peace automatic configurations backup')
Restore-Tree 'Windows/Calibre' (Join-Path $roaming 'calibre')
Restore-File 'Windows/OpenComic/config.json' (Join-Path $roaming 'OpenComic\storage\config.json')
Restore-File 'Windows/OpenComic/shortcuts.json' (Join-Path $roaming 'OpenComic\storage\shortcuts.json')
Restore-File 'Windows/Gemini/GEMINI.md' (Join-Path $profileRoot '.gemini\GEMINI.md')

# Zen Browser: restore into active profile if present
$zenProfilesRoot = Join-Path $roaming 'zen\Profiles'
if (Test-Path -LiteralPath $zenProfilesRoot) {
    $zenProfile = Get-ChildItem -LiteralPath $zenProfilesRoot -Directory | Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($zenProfile) {
        Restore-File 'Windows/ZenBrowser/customKeys.json' (Join-Path $zenProfile.FullName 'customKeys.json')
        Restore-File 'Windows/ZenBrowser/zen-themes.json' (Join-Path $zenProfile.FullName 'zen-themes.json')
        Restore-File 'Windows/ZenBrowser/chrome/zen-themes.css' (Join-Path $zenProfile.FullName 'chrome\zen-themes.css')
    } else {
        Write-Warning 'Zen Browser profile directory not initialized yet. Open Zen Browser once, then re-run this script.'
    }
} else {
    Write-Warning 'Zen Browser profile directory not found. Open Zen Browser once, then re-run this script.'
}

# Obsidian config (restore if vault exists)
$obsidianVault = if (Test-Path -LiteralPath 'D:\Obsidian') { 'D:\Obsidian' } else { $null }
if ($obsidianVault) {
    Restore-Tree 'Windows/Obsidian' (Join-Path $obsidianVault '.obsidian')
}

# 4. Custom Scripts
Restore-File 'Windows/Scripts/Invoke-WindowsMaintenance.ps1' (Join-Path $desktopRoot 'Invoke-WindowsMaintenance.ps1')
Restore-File 'Windows/Scripts/MAINTENANCE-USAGE.md' (Join-Path $desktopRoot 'MAINTENANCE-USAGE.md')
Restore-File 'Windows/Scripts/Reset-NetworkToDefaults.bat' (Join-Path $desktopRoot 'Reset-NetworkToDefaults.bat')
foreach ($s in @('Enable_Clipboard_History_for_all_users.reg', 'Fix_PC_System_Services_Admin.bat', 'Installed app list.ps1', 'Restart_explorer.bat', 'safe_drive_organizer.py')) {
    Restore-File "Windows/Scripts/$s" (Join-Path $scriptsBase $s)
}
Restore-File 'Windows/Scripts/fix_minimize_issue/Fix_Stuck_Minimize_Tooltip.bat' (Join-Path $scriptsBase 'fix_minimize_issue\Fix_Stuck_Minimize_Tooltip.bat')
Restore-File 'Windows/Scripts/fix_minimize_issue/Fix_Stuck_Tooltip.bat' (Join-Path $scriptsBase 'fix_minimize_issue\Fix_Stuck_Tooltip.bat')
Restore-File 'Windows/ZenBrowser/improvedtube_firefox.json' (Join-Path $scriptsBase 'improvedtube_firefox.json')

# 5. Registry-based customizations (ExplorerPatcher, Open-Shell, SageThumbs, CDisplayEx, K-Lite)
if (-not $SkipRegistry) {
    $regFiles = @(
        'Windows/ExplorerPatcher/ExplorerPatcher_live.reg',
        'Windows/Open-Shell/OpenShell_Settings_live.reg',
        'Windows/ShellExtensions/SageThumbs.reg',
        'Windows/CDisplayEx/CDisplayEx_Options.reg',
        'Windows/CDisplayEx/CDisplayEx_Shortcuts.reg',
        'Windows/K-Lite/HKCU_LAV.reg',
        'Windows/K-Lite/HKCU_MPC-HC.reg',
        'Windows/K-Lite/HKCU_MPC-BE_Filters.reg',
        'Windows/K-Lite/HKCU_madshi.reg'
    )
    foreach ($rf in $regFiles) {
        $fullReg = Join-Path $repo ($rf.Replace('/', [IO.Path]::DirectorySeparatorChar))
        if (-not (Test-Path -LiteralPath $fullReg -PathType Leaf)) { continue }
        if ($DryRun) {
            Write-Host "[DryRun] reg import `"$rf`""
        } else {
            & reg.exe import $fullReg 2>&1 | Out-Null
            Write-Host "Imported registry: $rf"
        }
    }
    Restore-File 'Windows/K-Lite/AppData_MPC-HC/default.mpcpl' (Join-Path $roaming 'MPC-HC\default.mpcpl')
}

# 6. Startup shortcuts & Environment variables
$startupDir = Join-Path $roaming 'Microsoft\Windows\Start Menu\Programs\Startup'
function Set-StartupShortcut([string]$LinkName, [string]$Target, [string]$Arguments = '', [string]$WorkDir = '') {
    if (-not (Test-Path -LiteralPath $Target)) { return }
    $lnkPath = Join-Path $startupDir $LinkName
    if ($DryRun) {
        Write-Host "[DryRun] Create Startup shortcut: $LinkName -> $Target $Arguments"
        return
    }
    $sh = New-Object -ComObject WScript.Shell
    $sc = $sh.CreateShortcut($lnkPath)
    $sc.TargetPath = $Target
    if ($Arguments) { $sc.Arguments = $Arguments }
    if ($WorkDir) { $sc.WorkingDirectory = $WorkDir }
    $sc.Save()
    Write-Host "Startup shortcut ensured: $LinkName"
}

$ahkExe = 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe'
$ahkMain = Join-Path $ahkDir 'Combined_shortcuts.ahk'
if ((Test-Path -LiteralPath $ahkExe) -and (Test-Path -LiteralPath $ahkMain)) {
    Set-StartupShortcut 'Personal AutoHotkeys.lnk' $ahkExe "`"$ahkMain`"" $ahkDir
}
$winXExe = Join-Path $winXDir 'WinXCorners.exe'
Set-StartupShortcut 'WinXCorners.exe - Shortcut.lnk' $winXExe '' $winXDir
Set-StartupShortcut 'FxSound.lnk' 'C:\Program Files\FxSound LLC\FxSound\FxSound.exe'

# Ensure YAZI_FILE_ONE & Beetroot autostart
if (-not $DryRun) {
    if (Test-Path -LiteralPath 'C:\Program Files\Git\usr\bin\file.exe') {
        [Environment]::SetEnvironmentVariable('YAZI_FILE_ONE', 'C:\Program Files\Git\usr\bin\file.exe', 'User')
    }
    $beetrootExe = Join-Path $local 'Programs\Beetroot\beetroot.exe'
    if (-not (Test-Path -LiteralPath $beetrootExe)) { $beetrootExe = 'C:\Program Files\Beetroot\beetroot.exe' }
    if (Test-Path -LiteralPath $beetrootExe) {
        Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'Beetroot' -Value $beetrootExe -ErrorAction SilentlyContinue
    }
}

# 7. Restart Explorer once so ExplorerPatcher, Open-Shell, and SageThumbs apply cleanly
if (-not $DryRun -and -not $SkipRegistry -and -not $SkipRestartExplorer) {
    Write-Host 'Restarting explorer.exe to apply shell customizations...' -ForegroundColor Cyan
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Process explorer.exe
}

Write-Host "`nStep 2 complete! Run .\bootstrap\03-Setup-WSL-And-Tasks.ps1 next for WSL Ubuntu & scheduled tasks." -ForegroundColor Green
