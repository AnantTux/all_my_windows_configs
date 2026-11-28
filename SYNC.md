# Config backup sync

Run this on Windows with PowerShell 7 from the `my-config-backup` directory:

```powershell
pwsh -NoProfile -File .\sync-dotfiles.ps1 -DryRun
pwsh -NoProfile -File .\sync-dotfiles.ps1
```

The script defaults to `%OneDrive%\Desktop\my-config-backup`. Use `-RepoPath` if the checkout is elsewhere, `-AutoHotkeyDirectory` if the scripts move, `-SkipExports` to skip live registry/`winget`/`code` exports, or `-SkipPush` to create only a local commit. Each run compares SHA-256 hashes, copies changed live files, refreshes live registry and system snapshots, stages named paths, scans added lines for credentials/JWTs, commits with a local timestamp, and pushes `main` to `origin`. It never deletes a backup file when a live source is unavailable.

Tracked sources include:
- **Terminals & Shells**: Windows Terminal (`settings.json` + wallpapers), Alacritty, Zellij, Starship, PowerShell 7 + Windows PowerShell profiles + `powershell.config.json` + `winget-tool-directories.txt`, Git (`.gitconfig`), Yazi, Neovim (`init.lua`, `lazy-lock.json`, `vscode_black.lua`, templates, `zig-cc.cmd`)
- **Desktop & Shell Tweaks**: ExplorerPatcher (`HKCU\Software\ExplorerPatcher` live export + legacy archive), Open-Shell (`Settings`-only registry export + Pinned + legacy XML), PowerToys (main + module settings, FancyZones, Keyboard Manager), WinXCorners (`settings.ini`), SageThumbs (`HKCU\Software\SageThumbs`), O&O ShutUp10++ (`OOSU10.cfg`), AutoHotkey v2 (`D:\Scripts\AutoHotkey`)
- **Apps, Media & Editors**: File Pilot (`FPilot-Config.json`), SumatraPDF, VS Code (`settings.json`, `keybindings.json`, `extensions.txt`), Zen Browser (`customKeys.json`, `zen-themes.json`, `zen-themes.css`, `improvedtube_firefox.json`), K-Lite / MPC-HC / LAV / madVR, FxSound (`FxSound.settings` + presets), Peace EQ presets, qBittorrent (`qBittorrent.ini`), Obsidian (`.obsidian` core settings), Calibre configs (excluding `plugins/readest.json` OAuth tokens), Gemini global rules (`GEMINI.md`)
- **Scripts & System Snapshots**: `OneDrive\Desktop` and `D:\Scripts` maintenance/utility scripts (excluding `IAS.cmd` and `.exe` binaries), `winget` package export, installed apps list, User `PATH`/env vars, startup shortcuts & scheduled tasks
- **WSL Ubuntu & Linux Scripts**: `wsl.conf`, `.bashrc`, `.zshrc`, `.gitconfig`, `.profile`, `starship.toml`, `neon-cyberpunk.zsh-theme`, and `D:\Scripts\Linux_Scripts`

WSL must be running (or accessible via `\\wsl.localhost\Ubuntu`) for WSL paths to be readable. For scheduled runs, create a Windows Task Scheduler task under your account that invokes `pwsh.exe` with `-NoProfile -File "C:\Users\kaura\OneDrive\Desktop\my-config-backup\sync-dotfiles.ps1"`.
