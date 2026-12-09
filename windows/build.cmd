@echo off
setlocal
cd /d "%~dp0"
set CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe
if not exist "%CSC%" set CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe
if not exist build mkdir build
set DRIVER=
if exist driver\build\package\TandemPad.dll (
    set DRIVER=/resource:driver\build\package\TandemPad.dll,TandemDesk.Setup.TandemPad.dll /resource:driver\build\package\TandemPad.inf,TandemDesk.Setup.TandemPad.inf /resource:driver\build\package\TandemPad.cat,TandemDesk.Setup.TandemPad.cat /resource:driver\build\package\TandemPad.cer,TandemDesk.Setup.TandemPad.cer
    echo Embedding the gamepad driver package
)
"%CSC%" /nologo /warnaserror+ /optimize+ /unsafe /target:winexe /out:build\TandemDesk.exe /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Security.dll %DRIVER% /recurse:src\*.cs
if errorlevel 1 exit /b 1
echo Built %~dp0build\TandemDesk.exe
