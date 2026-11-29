@echo off
setlocal
cd /d "%~dp0"
set CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe
if not exist "%CSC%" set CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe
if not exist build mkdir build
"%CSC%" /nologo /warnaserror+ /optimize+ /unsafe /target:winexe /out:build\TandemDesk.exe /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Security.dll /recurse:src\*.cs
if errorlevel 1 exit /b 1
echo Built %~dp0build\TandemDesk.exe
