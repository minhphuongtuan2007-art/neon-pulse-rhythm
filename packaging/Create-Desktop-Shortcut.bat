@echo off
setlocal
title Pulse Break 4*4 - Create Desktop Shortcut

set "APP_DIR=%~dp0"
if "%APP_DIR:~-1%"=="\" set "APP_DIR=%APP_DIR:~0,-1%"
set "EXE_PATH=%APP_DIR%\NeonPulse4x4.exe"
set "ICON_PATH=%APP_DIR%\NeonPulse4x4.ico"

if not exist "%EXE_PATH%" (
    echo [ERROR] Could not find NeonPulse4x4.exe in:
    echo   "%APP_DIR%"
    echo Make sure this script stays in the same folder as NeonPulse4x4.exe.
    echo.
    pause
    exit /b 1
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference = 'Stop'; " ^
  "$desk = [Environment]::GetFolderPath('Desktop'); " ^
  "$lnk = Join-Path $desk 'Pulse Break 4x4.lnk'; " ^
  "$ws = New-Object -ComObject WScript.Shell; " ^
  "$s = $ws.CreateShortcut($lnk); " ^
  "$s.TargetPath = '%EXE_PATH%'; " ^
  "$s.WorkingDirectory = '%APP_DIR%'; " ^
  "if (Test-Path '%ICON_PATH%') { $s.IconLocation = '%ICON_PATH%' } else { $s.IconLocation = '%EXE_PATH%,0' }; " ^
  "$s.Description = 'Pulse Break 4*4 Rhythm Game'; " ^
  "$s.Save(); " ^
  "Write-Host ('[OK] Desktop shortcut created: ' + $lnk)"

if errorlevel 1 (
    echo.
    echo [ERROR] Failed to create the Desktop shortcut.
    pause
    exit /b 1
)

echo.
pause
