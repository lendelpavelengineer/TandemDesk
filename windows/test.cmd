@echo off
setlocal
cd /d "%~dp0"
set CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe
if not exist "%CSC%" set CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe
if not exist build mkdir build
"%CSC%" /nologo /warnaserror+ /unsafe /target:exe /main:TandemDesk.Tests.TestProgram /out:build\Tests.exe /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Security.dll /recurse:src\*.cs /recurse:tests\*.cs
if errorlevel 1 exit /b 1
build\Tests.exe
