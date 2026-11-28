# Windows maintenance script

Open **PowerShell as Administrator**, then run a preview first:

```powershell
Set-Location "$env:OneDrive\Desktop"
.\Invoke-WindowsMaintenance.ps1 -WhatIf
```

Run the maintenance after reviewing the preview:

```powershell
.\Invoke-WindowsMaintenance.ps1
```

The script removes old temporary files, skips locked files, empties the current user's recycle bins, clears old Windows Update downloads, flushes DNS, resets Winsock, runs DISM `/CheckHealth`, and runs `sfc /scannow`. It prints the megabytes freed for each cleanup section.

Defaults: temp files older than 24 hours, Prefetch files older than 7 days, and Windows Update downloads older than 14 days. Override them if needed:

```powershell
.\Invoke-WindowsMaintenance.ps1 -TempMinAgeHours 48 -PrefetchMinAgeDays 14 -UpdateMinAgeDays 30
```

Use `-SkipNetworkReset` to avoid changing network settings, or `-SkipSfc` to omit the SFC scan. Restart Windows after a Winsock reset.
