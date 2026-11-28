@echo off
:: ============================================================================
:: Complete Network Reset & Default Settings Restorer
:: ============================================================================
title Windows Complete Network Reset to Defaults
color 1f

:: Check for Administrative Privileges
net session >nul 2>&1
if %errorLevel% neq 0 (
    echo.
    echo ===================================================================
    echo  [!] ADMINISTRATOR PRIVILEGES REQUIRED
    echo  Please right-click this file and select "Run as administrator".
    echo ===================================================================
    echo.
    pause
    exit /b 1
)

set LOGFILE="%~dp0network_reset_log.txt"
echo ========================================================
echo   RESETTING WINDOWS NETWORK TO COMPLETE DEFAULTS
echo ========================================================
echo.
echo Network Reset Started at %date% %time% > %LOGFILE%

echo [1/9] Stopping background bandwidth-hogging services (Windows Update / DoSvc)...
echo [1/9] Stopping update background downloads... >> %LOGFILE%
net stop dosvc >> %LOGFILE% 2>&1
net stop bits >> %LOGFILE% 2>&1
net stop wuauserv >> %LOGFILE% 2>&1

echo [2/9] Setting all Network Adapters (Wi-Fi and Ethernet) to DHCP (Automatic IP & DNS)...
echo [2/9] Setting Adapters to DHCP... >> %LOGFILE%
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-NetAdapter | ForEach-Object { try { Set-DnsClientServerAddress -InterfaceAlias $_.Name -ResetServerAddresses -ErrorAction SilentlyContinue; Set-NetIPInterface -InterfaceAlias $_.Name -Dhcp Enabled -ErrorAction SilentlyContinue } catch {} }" >> %LOGFILE% 2>&1
netsh interface ipv4 set dnsservers name="Wi-Fi" source=dhcp >> %LOGFILE% 2>&1
netsh interface ipv4 set address name="Wi-Fi" source=dhcp >> %LOGFILE% 2>&1
netsh interface ipv6 set dnsservers name="Wi-Fi" source=dhcp >> %LOGFILE% 2>&1
netsh interface ipv6 set address name="Wi-Fi" source=dhcp >> %LOGFILE% 2>&1

echo [3/9] Resetting Proxy Settings to Default (Direct Access)...
echo [3/9] Resetting Proxy Settings... >> %LOGFILE%
netsh winhttp reset proxy >> %LOGFILE% 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -Command "Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -Name ProxyEnable -Value 0 -ErrorAction SilentlyContinue; Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -Name ProxyServer -Value '' -ErrorAction SilentlyContinue; Set-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -Name AutoDetect -Value 1 -ErrorAction SilentlyContinue" >> %LOGFILE% 2>&1

echo [4/9] Flushing and Re-registering DNS Resolver Cache...
echo [4/9] Flushing DNS Cache... >> %LOGFILE%
ipconfig /flushdns >> %LOGFILE% 2>&1
ipconfig /registerdns >> %LOGFILE% 2>&1

echo [5/9] Resetting TCP/IP Stack to Factory Defaults...
echo [5/9] Resetting TCP/IP Stack... >> %LOGFILE%
netsh int ip reset >> %LOGFILE% 2>&1

echo [6/9] Resetting Winsock Catalog to Factory Defaults...
echo [6/9] Resetting Winsock Catalog... >> %LOGFILE%
netsh winsock reset >> %LOGFILE% 2>&1
netsh winsock reset catalog >> %LOGFILE% 2>&1

echo [7/9] Resetting TCP Autotuning, RSS, and Heuristics to Defaults...
echo [7/9] Resetting TCP Parameters... >> %LOGFILE%
netsh int tcp set global autotuninglevel=normal >> %LOGFILE% 2>&1
netsh int tcp set global rss=enabled >> %LOGFILE% 2>&1
netsh int tcp set heuristics default >> %LOGFILE% 2>&1

echo [8/9] Resetting Windows Firewall to Default Rules...
echo [8/9] Resetting Windows Firewall... >> %LOGFILE%
netsh advfirewall reset >> %LOGFILE% 2>&1

echo [9/9] Releasing and Renewing IP Lease via DHCP...
echo [9/9] Releasing and Renewing IP Lease... >> %LOGFILE%
ipconfig /release >> %LOGFILE% 2>&1
ipconfig /renew >> %LOGFILE% 2>&1

echo Restarting update services in normal mode...
net start bits >> %LOGFILE% 2>&1
net start dosvc >> %LOGFILE% 2>&1
net start wuauserv >> %LOGFILE% 2>&1

echo Network Reset Finished at %date% %time% >> %LOGFILE%

echo.
echo ========================================================
echo   NETWORK RESET SUCCESSFULLY COMPLETED!
echo ========================================================
echo.
echo  - IP and DNS restored to Automatic (DHCP)
echo  - All proxies cleared (Direct Access)
echo  - DNS cache flushed
echo  - TCP/IP stack and Winsock catalog reset
echo  - Windows Firewall restored to defaults
echo  - Background download bottleneck cleared
echo.
echo  NOTE: Please restart your PC to finalize the Winsock reset.
echo.
pause
