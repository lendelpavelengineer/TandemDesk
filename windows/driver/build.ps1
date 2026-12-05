$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

# Compiler
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (-not (Test-Path $vswhere)) { throw 'Visual Studio Build Tools are not installed.' }
$studio = & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $studio) { throw 'The C++ x64 compiler is not installed.' }
$msvc = Get-ChildItem (Join-Path $studio 'VC\Tools\MSVC') -Directory |
    Sort-Object { [version]$_.Name } -Descending |
    Select-Object -First 1 -ExpandProperty FullName
$compiler = Join-Path $msvc 'bin\Hostx64\x64\cl.exe'

# Windows kits
$kits = "${env:ProgramFiles(x86)}\Windows Kits\10"
$version = Get-ChildItem (Join-Path $kits 'Include') -Directory |
    Where-Object {
        (Test-Path (Join-Path $_.FullName 'um\windows.h')) -and
        (Test-Path (Join-Path $_.FullName 'shared\vhf.h')) -and
        (Test-Path (Join-Path $kits "Lib\$($_.Name)\um\x64\VhfUm.lib"))
    } |
    Sort-Object { [version]$_.Name } -Descending |
    Select-Object -First 1 -ExpandProperty Name
if (-not $version) { throw 'No Windows kit has both the SDK and the WDK of the same version.' }
Write-Host "MSVC: $msvc"
Write-Host "Windows kit: $version"

$include = Join-Path $kits "Include\$version"
$library = Join-Path $kits "Lib\$version"
$env:INCLUDE = @(
    (Join-Path $msvc 'include'),
    (Join-Path $include 'ucrt'),
    (Join-Path $include 'um'),
    (Join-Path $include 'shared'),
    (Join-Path $kits 'Include\wdf\umdf\2.15')
) -join ';'
$env:LIB = @(
    (Join-Path $msvc 'lib\x64'),
    (Join-Path $library 'ucrt\x64'),
    (Join-Path $library 'um\x64'),
    (Join-Path $kits 'Lib\wdf\umdf\x64\2.15')
) -join ';'

# Build
New-Item -ItemType Directory -Path build -Force | Out-Null
$log = Join-Path ([Environment]::GetFolderPath('Desktop')) 'tandempad-build.txt'
& $compiler /nologo /W4 /O2 /GS /MT /guard:cf `
    /D_WIN64 /D_AMD64_ /DAMD64 /DUNICODE /D_UNICODE /D_WIN32_WINNT=0x0A00 `
    /DUMDF_VERSION_MAJOR=2 /DUMDF_VERSION_MINOR=15 `
    /Fobuild\driver.obj driver.c `
    /link /DLL /OUT:build\TandemPad.dll /MACHINE:X64 /GUARD:CF /EXPORT:FxDriverEntryUm `
    WdfDriverStubUm.lib VhfUm.lib ntdll.lib kernel32.lib advapi32.lib |
    Tee-Object -FilePath $log
if ($LASTEXITCODE -ne 0) { throw "The driver did not compile. Details: $log" }
