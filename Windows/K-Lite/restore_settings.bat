@echo off
echo Restoring K-Lite Codec Pack, MPC-HC, LAV Filters, and madVR user settings...

taskkill /F /IM mpc-hc.exe /T 2>nul
taskkill /F /IM mpc-hc64.exe /T 2>nul
taskkill /F /IM CodecTweakTool.exe /T 2>nul

echo Importing LAV Filters settings...
if exist "%~dp0HKCU_LAV.reg" reg import "%~dp0HKCU_LAV.reg"
if exist "%~dp0HKLM_LAV.reg" reg import "%~dp0HKLM_LAV.reg"

echo Importing MPC-HC settings...
if exist "%~dp0HKCU_MPC-HC.reg" reg import "%~dp0HKCU_MPC-HC.reg"

echo Importing MPC-BE Filters settings...
if exist "%~dp0HKCU_MPC-BE_Filters.reg" reg import "%~dp0HKCU_MPC-BE_Filters.reg"

echo Importing madVR settings...
if exist "%~dp0HKCU_madshi.reg" reg import "%~dp0HKCU_madshi.reg"

echo Restoring MPC-HC AppData...
if exist "%~dp0AppData_MPC-HC" (
    xcopy /E /I /Y "%~dp0AppData_MPC-HC" "%APPDATA%\MPC-HC"
)

echo.
echo All settings have been restored successfully!
pause
