@echo off
cd /d "%~dp0"
net session >nul 2>&1
if errorlevel 1 (
    echo Right-click setup.cmd and choose "Run as administrator".
    goto done
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build.ps1"
if errorlevel 1 goto done
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
if errorlevel 1 goto done
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0check.ps1"
:done
pause
