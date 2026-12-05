@echo off
net session >nul 2>&1
if errorlevel 1 (
    echo Right-click remove.cmd and choose "Run as administrator".
    goto done
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0remove.ps1"
:done
pause
