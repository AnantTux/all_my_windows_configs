# All My Windows & WSL2 Configs (`my-config-backup`)

A single, unified Git backup of all my Windows 11 and WSL2 Ubuntu configuration files, custom scripts, registry-backed customizations, and installed software lists.

---

## Replicate This Setup on a New Windows Laptop (3 Scripts)

Open PowerShell on the new PC (`git` and `winget` required; run `winget install Git.Git` first if Git is not installed):

```powershell
# 1. Clone this repository
git clone https://github.com/AnantTux/all_my_windows_configs.git "$env:OneDrive\Desktop\my-config-backup"
cd "$env:OneDrive\Desktop\my-config-backup"

# 2. Install all apps, CLI tools, Nerd Font, Beetroot, WinXCorners, and VS Code extensions
#    (Add -CoreOnly to skip heavy/optional apps like Docker, MySQL, IntelliJ, or Safe Exam Browser)
powershell -ExecutionPolicy Bypass -File .\bootstrap\01-Install-Apps.ps1

# 3. Restore all configs, registry tweaks (ExplorerPatcher, Open-Shell, SageThumbs, CDisplayEx, K-Lite),
#    PowerToys, AutoHotkey, WinXCorners, File Pilot, terminals, Neovim, Zen, FxSound & Startup shortcuts
pwsh -NoProfile -File .\bootstrap\02-Restore-Configs.ps1

# 4. Set up WSL2 Ubuntu (Zsh + Oh My Zsh + Starship + dotfiles) & scheduled tasks (Readest_Runner)
pwsh -NoProfile -File .\bootstrap\03-Setup-WSL-And-Tasks.ps1
```

> - All three scripts support `-DryRun` to preview actions without making changes.
> - Launch **Zen Browser** once before (or re-run `02-Restore-Configs.ps1` after) so its profile directory exists.
> - Install WSL Ubuntu first (`wsl --install -d Ubuntu`) before running `03-Setup-WSL-And-Tasks.ps1`.
> - Apply privacy hardening manually in **O&O ShutUp10++** using `Windows/System/OOSU10.cfg`.

---

## Keep This Backup Updated

Run from inside `my-config-backup` (PowerShell 7):

```powershell
pwsh -NoProfile -File .\sync-dotfiles.ps1 -DryRun
pwsh -NoProfile -File .\sync-dotfiles.ps1
```

`sync-dotfiles.ps1` diffs live files by SHA-256, refreshes live registry exports (`ExplorerPatcher`, `Open-Shell`, `K-Lite`, `SageThumbs`, `CDisplayEx`) and system inventories (`winget`, `installed-apps.txt`, `extensions.txt`, env vars, Startup/Tasks), scans additions for credentials/JWTs, commits, and pushes to `origin/main`.

---

## What Is Included (Singular Repo Structure)

- **`bootstrap/`** — 3-step laptop replication scripts (`01-Install-Apps.ps1`, `02-Restore-Configs.ps1`, `03-Setup-WSL-And-Tasks.ps1`, `README.md`)
- **`Windows/`**
  - **Shell & UI Tweaks**: `ExplorerPatcher/`, `Open-Shell/`, `PowerToys/`, `WinXCorners/`, `AutoHotkey/`, `ShellExtensions/SageThumbs.reg`
  - **Terminals, Shells & Editors**: `Windows Terminal/`, `Alacritty/`, `Zellij/`, `PowerShell/`, `Starship/`, `Git/`, `Yazi/`, `Neovim/`, `VSCode/`
  - **Apps, Readers & Audio/Video**: `FilePilot/`, `SumatraPDF/`, `ZenBrowser/`, `K-Lite/`, `FxSound/`, `PeaceEQ/`, `qBittorrent/`, `Obsidian/`, `Calibre/`, `OpenComic/`, `CDisplayEx/`, `Gemini/`
  - **Scripts & Snapshots**: `Scripts/` (maintenance, network reset, system service & drive utilities), `System/` (`winget-packages.json`, `installed-apps.txt`, `user-env-vars.json`, `startup-and-tasks.txt`, `OOSU10.cfg`)
- **`WSL/`** — `Ubuntu/` (`wsl.conf`, `.bashrc`, `.zshrc`, `.gitconfig`, `.profile`, `starship.toml`, `neon-cyberpunk.zsh-theme`) and `Linux_Scripts/`
- **Docs**: [`CONFIG_INVENTORY.md`](CONFIG_INVENTORY.md) | [`RESTORE PATHS.txt`](RESTORE%20PATHS.txt) | [`SYNC.md`](SYNC.md)

### Intentionally Excluded (Security & Binaries)
Auth tokens, private keys, clipboard history, browser logins/cookies, third-party activation scripts (`IAS.cmd`), and compiled `.exe` binaries (`Fix_Stuck_Tooltip.exe`, `WinXCorners.exe`, `nvim-tools`) are excluded via `.gitignore` and script filters.
