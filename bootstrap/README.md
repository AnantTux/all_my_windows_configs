# Laptop Replication / Bootstrap Guide

Replicate this entire Windows 11 + WSL2 setup on a new laptop in **3 commands** from PowerShell 7 (or Windows PowerShell for Step 1):

```powershell
# 1. Clone the backup repository
git clone https://github.com/AnantTux/all_my_windows_configs.git "$env:OneDrive\Desktop\my-config-backup"
cd "$env:OneDrive\Desktop\my-config-backup"

# 2. Install all apps, CLI tools, fonts, and VS Code extensions
#    (Add -CoreOnly to skip heavy/optional apps like Docker, MySQL, SafeExamBrowser, IntelliJ)
pwsh -NoProfile -File .\bootstrap\01-Install-Apps.ps1

# 3. Restore all configs, registry tweaks (ExplorerPatcher, Open-Shell, K-Lite, SageThumbs, CDisplayEx),
#    PowerToys, AutoHotkey, WinXCorners, File Pilot, terminals, Neovim, Zen, FxSound, and Startup entries
pwsh -NoProfile -File .\bootstrap\02-Restore-Configs.ps1

# 4. Set up WSL2 Ubuntu (Zsh + Oh My Zsh + Starship + dotfiles) & scheduled tasks
pwsh -NoProfile -File .\bootstrap\03-Setup-WSL-And-Tasks.ps1
```

> **Tip**: Launch **Zen Browser** once before running `02-Restore-Configs.ps1` so its profile folder exists, or re-run `02-Restore-Configs.ps1` after opening Zen once.
> **Manual / Private Items** (intentionally excluded from Git): KeePassXC database, `calibre\plugins\readest.json` OAuth login, browser logins/cookies, `D:\Scripts\IAS.cmd`, and `OOSU10.cfg` (apply manually via O&O ShutUp10++ using `Windows\System\OOSU10.cfg`).
