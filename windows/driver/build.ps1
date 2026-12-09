param([string]$WdkRoot = '')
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

# Windows kits. The SDK comes with Visual Studio; the WDK is either installed next to it or unpacked from its NuGet
# package, which keeps everything under a "c" directory.
$sdk = "${env:ProgramFiles(x86)}\Windows Kits\10"
$kits = @($sdk)
foreach ($root in @($WdkRoot)) {
    if (-not $root) { continue }
    $kits += $root
    $kits += (Join-Path $root 'c')
}
if (Test-Path (Join-Path $sdk 'c\Include')) { $kits += (Join-Path $sdk 'c') }

$version = Get-ChildItem (Join-Path $sdk 'Include') -Directory -ErrorAction SilentlyContinue |
    Where-Object { Test-Path (Join-Path $_.FullName 'um\windows.h') } |
    Sort-Object { [version]$_.Name } -Descending |
    Select-Object -First 1 -ExpandProperty Name
if (-not $version) { throw 'The Windows SDK is not installed.' }

$wdkInclude = $null
$wdkLibrary = $null
$wdkVersion = $null
foreach ($kit in $kits) {
    if (-not (Test-Path $kit)) { continue }
    if (-not $wdkInclude -and (Test-Path (Join-Path $kit 'Include\wdf\umdf\2.15'))) { $wdkInclude = $kit }
    if ($wdkVersion) { continue }
    $found = Get-ChildItem (Join-Path $kit 'Lib') -Directory -ErrorAction SilentlyContinue |
        Where-Object { Test-Path (Join-Path $_.FullName 'um\x64\VhfUm.lib') } |
        Sort-Object { [version]$_.Name } -Descending |
        Select-Object -First 1 -ExpandProperty Name
    if ($found) {
        $wdkVersion = $found
        $wdkLibrary = $kit
    }
}
if (-not $wdkInclude -or -not $wdkLibrary) {
    throw 'The Windows Driver Kit was not found. Install it or pass -WdkRoot with the unpacked NuGet package.'
}
Write-Host "MSVC: $msvc"
Write-Host "SDK: $version"
Write-Host "WDK: $wdkLibrary"

$include = Join-Path $sdk "Include\$version"
$library = Join-Path $sdk "Lib\$version"
$env:INCLUDE = @(
    (Join-Path $msvc 'include'),
    (Join-Path $include 'ucrt'),
    (Join-Path $include 'um'),
    (Join-Path $include 'shared'),
    (Join-Path $wdkInclude 'Include\wdf\umdf\2.15')
) -join ';'
$env:LIB = @(
    (Join-Path $msvc 'lib\x64'),
    (Join-Path $library 'ucrt\x64'),
    (Join-Path $library 'um\x64'),
    (Join-Path $wdkLibrary "Lib\$wdkVersion\um\x64"),
    (Join-Path $wdkLibrary 'Lib\wdf\umdf\x64\2.15')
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
