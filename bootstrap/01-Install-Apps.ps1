#Requires -Version 5.1
<#
.SYNOPSIS
  Step 1/3: Install all Windows applications, terminal/CLI tools, Nerd Font, Beetroot,
  Neovim, bottom, WinXCorners, and VS Code extensions on a new PC.
.EXAMPLE
  .\bootstrap\01-Install-Apps.ps1 -DryRun
.EXAMPLE
  .\bootstrap\01-Install-Apps.ps1 -CoreOnly
.EXAMPLE
  .\bootstrap\01-Install-Apps.ps1
#>
[CmdletBinding()]
param(
    [switch]$CoreOnly,
    [switch]$SkipWinXCorners,
    [switch]$SkipVSCodeExtensions,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw 'winget (App Installer) is required. Install/update App Installer from Microsoft Store first.'
}

$coreIds = @(
    'Microsoft.PowerShell',
    'Microsoft.WindowsTerminal',
    'Microsoft.PowerToys',
    'valinet.ExplorerPatcher',
    'Open-Shell.Open-Shell-Menu',
    'AutoHotkey.AutoHotkey',
    'MNardit.Beetroot',
    'Voidstar.FilePilot',
    'DEVCOM.JetBrainsMonoNerdFont',
    'Alacritty.Alacritty',
    'Zellij.Zellij',
    'Starship.Starship',
    'Neovim.Neovim',
    'Git.Git',
    'dandavison.delta',
    'JesseDuffield.lazygit',
    'ajeetdsouza.zoxide',
    'eza-community.eza',
    'junegunn.fzf',
    'sharkdp.bat',
    'sharkdp.fd',
    'BurntSushi.ripgrep.MSVC',
    'chmln.sd',
    'Fastfetch-cli.Fastfetch',
    'Clement.bottom',
    'sxyazi.yazi',
    'zig.zig',
    'LuaLS.lua-language-server',
    'gerardog.gsudo',
    '7zip.7zip',
    'Microsoft.VisualStudioCode',
    'Zen-Team.Zen-Browser',
    'SumatraPDF.SumatraPDF',
    'CodecGuide.K-LiteCodecPack.Mega',
    'FxSound.FxSound',
    'CherubicSoftware.SageThumbs',
    'Obsidian.Obsidian',
    'calibre.calibre',
    'chrox.Readest',
    'OleguerLlopart.OpenComic',
    'qBittorrent.qBittorrent',
    'KeePassXCTeam.KeePassXC',
    'LocalSend.LocalSend',
    'VideoLAN.VLC',
    'Python.Python.3.13',
    'OpenJS.NodeJS.LTS'
)

$extraIdsNotInExport = @(
    'MNardit.Beetroot',
    'Neovim.Neovim',
    'Clement.bottom',
    'Discord.Discord',
    'enzo1982.freac'
)

function Install-WingetPackage([string]$Id) {
    if ($DryRun) {
        Write-Host "[DryRun] winget install --id $Id -e"
        return
    }
    Write-Host "Installing $Id..." -ForegroundColor Cyan
    & winget install --id $Id -e --accept-package-agreements --accept-source-agreements --silent
    if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne -1978335189) { # 0x8A15002B = already installed / no upgrade
        Write-Warning "winget install $Id exited with code $LASTEXITCODE (may already be installed or require interaction)."
    }
}

if ($CoreOnly) {
    Write-Host "Installing $($coreIds.Count) core packages..." -ForegroundColor Green
    foreach ($id in $coreIds) { Install-WingetPackage $id }
} else {
    $wingetJson = Join-Path $repo 'Windows\System\winget-packages.json'
    if (Test-Path -LiteralPath $wingetJson) {
        if ($DryRun) {
            Write-Host "[DryRun] winget import -i `"$wingetJson`""
        } else {
            Write-Host "Importing full package list from winget-packages.json..." -ForegroundColor Green
            & winget import -i $wingetJson --accept-package-agreements --accept-source-agreements --ignore-unavailable
        }
    }
    foreach ($id in $extraIdsNotInExport) { Install-WingetPackage $id }
}

# Portable WinXCorners (not in winget)
if (-not $SkipWinXCorners) {
    $winXDir = if (Test-Path 'D:\') { 'D:\Software\Portable' } else { Join-Path $env:LOCALAPPDATA 'Programs\WinXCorners' }
    $winXExe = Join-Path $winXDir 'WinXCorners.exe'
    if (-not (Test-Path -LiteralPath $winXExe)) {
        if ($DryRun) {
            Write-Host "[DryRun] Would download latest WinXCorners release to $winXDir"
        } else {
            try {
                [IO.Directory]::CreateDirectory($winXDir) | Out-Null
                $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/vitorgrs/WinXCorners/releases/latest' -Headers @{ 'User-Agent' = 'PowerShell' }
                $asset = $rel.assets | Where-Object { $_.name -match '\.zip$|\.exe$' } | Select-Object -First 1
                if ($asset) {
                    $dl = Join-Path $env:TEMP $asset.name
                    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $dl
                    if ($asset.name -match '\.zip$') {
                        Expand-Archive -LiteralPath $dl -DestinationPath $winXDir -Force
                    } else {
                        Move-Item -LiteralPath $dl -Destination $winXExe -Force
                    }
                    Remove-Item -LiteralPath $dl -Force -ErrorAction SilentlyContinue
                    Write-Host "Installed WinXCorners to $winXDir" -ForegroundColor Green
                }
            } catch {
                Write-Warning "Could not auto-download WinXCorners: $($_.Exception.Message). Download manually from https://github.com/vitorgrs/WinXCorners/releases"
            }
        }
    } else {
        Write-Host "WinXCorners already present at $winXExe"
    }
}

# VS Code extensions
$extFile = Join-Path $repo 'Windows\VSCode\extensions.txt'
if (-not $SkipVSCodeExtensions -and (Test-Path -LiteralPath $extFile)) {
    $codeCmd = Get-Command code -ErrorAction SilentlyContinue
    if (-not $codeCmd) {
        $fallback = Join-Path $env:LOCALAPPDATA 'Programs\Microsoft VS Code\bin\code.cmd'
        if (Test-Path -LiteralPath $fallback) { $codeCmd = $fallback }
    }
    if ($codeCmd) {
        $exts = Get-Content -LiteralPath $extFile | Where-Object { $_ -and $_.Trim() }
        if ($DryRun) {
            Write-Host "[DryRun] Would install $($exts.Count) VS Code extensions."
        } else {
            Write-Host "Installing $($exts.Count) VS Code extensions..." -ForegroundColor Green
            foreach ($ext in $exts) {
                & $codeCmd --install-extension $ext --force | Out-Null
            }
        }
    } else {
        Write-Warning 'VS Code CLI (code) not found in PATH yet; reopen terminal or run extension install after Step 2.'
    }
}

Write-Host "`nStep 1 complete. Open a fresh PowerShell 7 (pwsh) session and run .\bootstrap\02-Restore-Configs.ps1" -ForegroundColor Green
