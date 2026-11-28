# Complete PC Configuration, Script & Modification Inventory

Backup repository: `C:\Users\kaura\OneDrive\Desktop\my-config-backup`  
Git remote: `https://github.com/AnantTux/all_my_windows_configs.git` (`main`)

---

## 1. Windows Desktop, Shell & UI Customizations
| Software / Mod | Live Location / Registry | Backup Location | Notes |
|---|---|---|---|
| **ExplorerPatcher** (`26100.9711.71.3`) | `HKCU\Software\ExplorerPatcher` | `Windows/ExplorerPatcher/ExplorerPatcher_live.reg` | OldTaskbar, OrbStyle, FileExplorerCommandUI, LegacyFileTransferDialog, ShrinkExplorerAddressBar, DisableWindows11ContextMenu, etc. Legacy 2025 export also archived from `E:\Settings`. |
| **Open-Shell** (`4.4.198`) | `HKCU\Software\OpenShell\{StartMenu,ClassicExplorer,OpenShell}\Settings` + `%APPDATA%\OpenShell\Pinned\startscreen.lnk` | `Windows/Open-Shell/OpenShell_Settings_live.reg` + `Pinned/` | Settings-only export (excludes `MRU` and `ItemRanks`). Legacy XML from `E:\Settings\Menu Settings.xml` also archived. |
| **AutoHotkey v2** (`2.0.31`) | `D:\Scripts\AutoHotkey\` (`Combined_shortcuts.ahk`, `FindCopilot.ahk`, `BackUp_AutoHotKey.txt`, `VirtualDesktopAccessor.dll`) | `Windows/AutoHotkey/` | Autostarts via `Personal AutoHotkeys.lnk`. Virtual desktops (`Win+1..0`), `Win+E` File Pilot, `Win+Enter` Alacritty, window shortcuts, Notepad auto-maximize. |
| **Microsoft PowerToys** (`0.102.3101.0`) | `%LOCALAPPDATA%\Microsoft\PowerToys\` | `Windows/PowerToys/` | Main `settings.json`, `Keyboard Manager` (`default.json`), `FancyZones` (`settings.json`, `applied-layouts.json`), and module JSONs (excludes logs/telemetry). |
| **WinXCorners** | `D:\Software\Portable\settings.ini` | `Windows/WinXCorners/settings.ini` | Hot corners (`TopLeft=All Windows`, `BottomLeft=Desktop`, `BottomRight=Action Center`). Autostarts via `WinXCorners.exe - Shortcut.lnk`. |
| **SageThumbs** (`2.0.0.23`) | `HKCU\Software\SageThumbs` | `Windows/ShellExtensions/SageThumbs.reg` | Explorer image thumbnail shell extension config. |
| **O&O ShutUp10++** | `E:\Settings\OOSU10.cfg` | `Windows/System/OOSU10.cfg` | Windows privacy/telemetry hardening profile. |

---

## 2. Terminals, Shells, Prompts & Editors
| Tool | Live Location | Backup Location | Notes |
|---|---|---|---|
| **Windows Terminal** | `%LOCALAPPDATA%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\` | `Windows/Windows Terminal/` | `settings.json` + 6 cyberpunk wallpaper/credit files. |
| **Alacritty** (`0.17.0`) | `%APPDATA%\alacritty\alacritty.toml` | `Windows/Alacritty/alacritty.toml` | Borderless maximized terminal running PowerShell 7 with JetBrainsMono NF. |
| **Zellij** (`0.46.0`) | `%APPDATA%\Zellij\config\` | `Windows/Zellij/` | `config.kdl` + `powershell-no-logo.cmd`. |
| **PowerShell 7 & Windows PowerShell** | `OneDrive\Documents\PowerShell\` & `WindowsPowerShell\` + `~\.config\powershell\` | `Windows/PowerShell/` | Profiles (`eza`, `fzf`, `zoxide`, `yazi`, `bat`, `lazygit`, `bottom`, `fastfetch`, `starship`), `powershell.config.json`, `winget-tool-directories.txt`. |
| **Starship** (`1.27.0`) | `~\.config\starship.toml` | `Windows/Starship/starship.toml` | Custom prompt shared with PowerShell. |
| **Git** (`2.56.0.4`) | `~\.gitconfig` | `Windows/Git/.gitconfig` | `delta` side-by-side pager, `zdiff3` merge conflict style, `autocrlf = false`. |
| **Yazi** (`26.9.1`) | `%APPDATA%\yazi\config\keymap.toml` | `Windows/Yazi/keymap.toml` | Custom Yazi keybindings. |
| **Neovim** (`0.12.4`) | `%LOCALAPPDATA%\nvim\` | `Windows/Neovim/` | `init.lua`, `lazy-lock.json`, `colors/vscode_black.lua`, `bin/zig-cc.cmd`, `templates/template.java`. (`nvim-tools` LSP binaries excluded due to size.) |
| **VS Code** (`1.147.0`) | `%APPDATA%\Code\User\` | `Windows/VSCode/` | `settings.json`, `keybindings.json`, and `extensions.txt`. |

---

## 3. Productivity, Browsers, Readers & Media/Audio Apps
| App | Live Location / Registry | Backup Location | Notes |
|---|---|---|---|
| **File Pilot** (`0.7.0`) | `%APPDATA%\Voidstar\FilePilot\FPilot-Config.json` | `Windows/FilePilot/FPilot-Config.json` | Voidstar theme, Vim-like hotkeys, behavior options (excludes session/user history JSONs). |
| **SumatraPDF** (`3.6.1`) | `%LOCALAPPDATA%\SumatraPDF\SumatraPDF-settings.txt` | `Windows/SumatraPDF/SumatraPDF-settings.txt` | Dark theme, inverted colors, sidebar layout. |
| **Zen Browser** (`1.24.3b`) | `%APPDATA%\zen\Profiles\or7jt2fi.Default (release)\` + `D:\Scripts\improvedtube_firefox.json` | `Windows/ZenBrowser/` | `customKeys.json`, `zen-themes.json`, `chrome/zen-themes.css`, ImprovedTube extension settings (excludes cookies/logins/history). |
| **K-Lite / MPC-HC / LAV / madVR** (`20.2.0`) | `HKCU\Software\{LAV,MPC-HC,MPC-BE Filters,madshi}` + `Desktop\klite-backup\` + `%APPDATA%\MPC-HC\default.mpcpl` | `Windows/K-Lite/` | Live HKCU exports + HKLM exports + `restore_settings.bat`. |
| **FxSound** (`1.2.16.0`) | `%APPDATA%\FxSound\` | `Windows/FxSound/` | `FxSound.settings`, `Presets/*.fac`, `AutoSave/*.fac`. |
| **Peace EQ (Equalizer APO)** | `OneDrive\Documents\Peace automatic configurations backup\` | `Windows/PeaceEQ/` | Archived `peace.ini` + `.peace` EQ profiles (Equalizer APO currently uninstalled). |
| **qBittorrent** (`5.3.0`) | `%APPDATA%\qBittorrent\qBittorrent.ini` | `Windows/qBittorrent/qBittorrent.ini` | Client preferences & layout. |
| **Obsidian** (`1.15.1`) | `D:\Obsidian\.obsidian\` | `Windows/Obsidian/` | `app.json`, `appearance.json`, `community-plugins.json`, `core-plugins.json`, `graph.json`. |
| **Calibre** (`9.18.0`) | `%APPDATA%\calibre\` | `Windows/Calibre/` | Global/GUI/tweak/viewer/conversion configs. **`plugins/readest.json` excluded** (contains OAuth tokens). |
| **OpenComic** (`2.0.0`) | `%APPDATA%\OpenComic\storage\` | `Windows/OpenComic/` | `config.json` & `shortcuts.json` (excludes reading history/cache). |
| **CDisplayEx** (`1.10.x`) | `HKCU\Software\CDisplayEx\{Options,Shortcuts}` | `Windows/CDisplayEx/` | Viewer options & shortcuts registry exports. |
| **Beetroot** (`1.6.7`) | `%APPDATA%\com.beetroot.desktop\` + `HKCU\Run\Beetroot` | Installed via `MNardit.Beetroot` | Clipboard manager; `clipboard.db` history intentionally excluded from Git. |
| **LocalSend** (`1.18.2`) & **KeePassXC** (`2.8.0`) | `%APPDATA%\LocalSend\settings.json`, `%APPDATA%\KeePassXC\keepassxc.ini` | Installed via winget | Config files contain RSA/KeeShare private keys, so intentionally excluded from Git. |
| **Readest** (`0.12.20`) | `%APPDATA%\com.bilingify.readest\` + Task `Readest_Runner` | Installed via `chrox.Readest` | Library/progress synced via `E-Book Collection` repo; `Readest_Runner` registered by `bootstrap\03-Setup-WSL-And-Tasks.ps1`. |
| **Gemini / Antigravity Global Rules** | `~\.gemini\GEMINI.md` | `Windows/Gemini/GEMINI.md` | Global user rules for E-Book Collection & Readest synchronization. |

---

## 4. Custom Scripts & System Inventories
| Script / Snapshot | Live Location | Backup Location | Notes |
|---|---|---|---|
| **Windows Maintenance** | `OneDrive\Desktop\Invoke-WindowsMaintenance.ps1` + `MAINTENANCE-USAGE.md` | `Windows/Scripts/` | Temp/Prefetch/Update cleanup, DNS/Winsock reset, DISM, SFC. |
| **Network Reset** | `OneDrive\Desktop\Reset-NetworkToDefaults.bat` (also `Desktop\`, `D:\Scripts\`) | `Windows/Scripts/Reset-NetworkToDefaults.bat` | Full DHCP, proxy, DNS, TCP/IP, Winsock, firewall reset. |
| **D:\Scripts Utilities** | `D:\Scripts\` | `Windows/Scripts/` | `Enable_Clipboard_History_for_all_users.reg`, `Fix_PC_System_Services_Admin.bat`, `Installed app list.ps1`, `Restart_explorer.bat`, `safe_drive_organizer.py`, `fix_minimize_issue/*.bat`. |
| **System Snapshots** | Generated live | `Windows/System/` | `winget-packages.json`, `installed-apps.txt`, `user-env-vars.json`, `startup-and-tasks.txt` (includes `Readest_Runner` & Startup `.lnk` targets). |

---

## 5. WSL2 Ubuntu & Linux Scripts
| File | Live Location | Backup Location |
|---|---|---|
| **WSL Config** | `\\wsl.localhost\Ubuntu\etc\wsl.conf` | `WSL/Ubuntu/etc/wsl.conf` |
| **Shells & Git** | `\\wsl.localhost\Ubuntu\home\ubuntu\{.bashrc,.zshrc,.gitconfig,.profile}` | `WSL/Ubuntu/home/ubuntu/` |
| **Prompt & Theme** | `starship.toml` & `neon-cyberpunk.zsh-theme` | `WSL/Ubuntu/home/ubuntu/...` |
| **Linux Scripts** | `D:\Scripts\Linux_Scripts\` | `WSL/Linux_Scripts/` |

---

## 6. Intentionally Excluded (Security, Binaries, or Separate Repos)
- **Credentials / Tokens / Browser Auth**: `calibre\plugins\readest.json` (OAuth JWTs), `LocalSend\settings.json` (TLS RSA private key), `KeePassXC\keepassxc.ini` (KeeShare private key), `com.beetroot.desktop\clipboard.db*` (clipboard history), Zen Browser `logins.json`/`cookies.sqlite`/`key4.db`/`places.sqlite`, `.gemini\config\mcp_config.json`, `.claude.json`, `.bootdev.yaml`, KeePassXC `.kdbx` databases.
- **Third-Party Activation / Compiled Binaries**: `D:\Scripts\IAS.cmd`, `D:\Scripts\fix_minimize_issue\Fix_Stuck_Tooltip.exe`, `nvim-tools` LSP binaries, `VirtualBox VMs`, `D:\Software\Portable\WinXCorners.exe`.
- **Separate Git Repositories**:
  - `C:\Users\kaura\Downloads\E-Book Collection` (`__Scripts__` & library repo)
  - `D:\Scripts\AutoHotkey` (local repo; its `.ahk` scripts are mirrored into `Windows/AutoHotkey/`)
  - `C:\Users\kaura\Downloads\Programs\telegram_media_downloader`
  - `C:\Users\kaura\git_ml_repos\*` and `D:\Projects\*`
- **Legacy Uninstalled / Empty AppData Leftovers**: `FlowLauncher`, `Everything`, `MusicBee`, `Equalizer APO` (replaced by PowerToys CmdPal / File Pilot / FxSound).
