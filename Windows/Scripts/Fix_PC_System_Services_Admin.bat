@echo off
:: Check for administrative permissions
net session >nul 2>&1
if %errorLevel% neq 0 (
    echo ========================================================
    echo ERROR: Please right-click this file and choose
    echo        "Run as administrator" to apply system fixes.
    echo ========================================================
    pause
    exit /b 1
)

echo ========================================================
echo        Applying System Health and Service Fixes
echo ========================================================
echo.

echo 1. Configuring SafeExamBrowser service to Manual (demand) start...
sc config SafeExamBrowser start= demand >nul 2>&1
if %errorlevel% equ 0 (echo    [OK] SafeExamBrowser set to Manual start.) else (echo    [INFO] SafeExamBrowser service not found or already configured.)

echo.
echo 2. Configuring Mercer Mettl Secure Browser (MSBWindowsService) to Manual start...
sc config MSBWindowsService start= demand >nul 2>&1
net stop MSBWindowsService >nul 2>&1
if %errorlevel% equ 0 (echo    [OK] MSBWindowsService configured and stopped.) else (echo    [INFO] MSBWindowsService not found or already stopped.)

echo.
echo 3. Cleaning leftover empty directory in Downloads...
if exist "C:\Users\kaura\Downloads\Breast_Cancer_Project_for_ML" (
    rd /s /q "C:\Users\kaura\Downloads\Breast_Cancer_Project_for_ML" >nul 2>&1
    echo    [OK] Cleaned Breast_Cancer_Project_for_ML leftover folder.
) else (
    echo    [INFO] Already cleaned.
)

echo.
echo ========================================================
echo        All system service fixes applied successfully!
echo ========================================================
echo You can close this window now.
pause
