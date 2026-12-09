$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
. .\tools.ps1
if ([Environment]::OSVersion.Version.Build -lt 22000) { throw 'The gamepad driver needs Windows 11.' }

Write-Host ''
Write-Host 'This installs the gamepad driver and makes this PC trust the certificate in the package.'
Write-Host 'Quit TandemDesk on this PC before continuing.'
Write-Host 'TandemDesk.exe from the release does the same thing from its menu.'
Write-Host 'remove.cmd undoes both.'
if ((Read-Host 'Type YES to continue') -cne 'YES') { exit 1 }

$devcon = Find-KitTool 'devcon.exe' 'x64'
$package = Join-Path $PSScriptRoot 'build\package'
if (-not (Test-Path (Join-Path $package 'TandemPad.cer'))) { & (Join-Path $PSScriptRoot 'package.ps1') }

Remove-LocalCertificate
foreach ($store in 'Cert:\LocalMachine\Root', 'Cert:\LocalMachine\TrustedPublisher') {
    Import-Certificate -FilePath (Join-Path $package 'TandemPad.cer') -CertStoreLocation $store | Out-Null
}

& $devcon remove 'ROOT\TANDEMPAD' | Out-Null
Remove-DriverPackage | Out-Null
& $devcon install (Join-Path $package 'TandemPad.inf') 'ROOT\TANDEMPAD'
if ($LASTEXITCODE -ge 2) { throw "The driver was not installed, devcon returned $LASTEXITCODE" }
if ($LASTEXITCODE -eq 1) { Write-Host 'Restart the PC to finish the installation.' }
Start-Sleep -Seconds 5
& (Join-Path $PSScriptRoot 'check.ps1')
