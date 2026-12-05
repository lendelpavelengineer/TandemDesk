$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
. .\tools.ps1
if ([Environment]::OSVersion.Version.Build -lt 22000) { throw 'The gamepad driver needs Windows 11.' }

Write-Host ''
Write-Host 'This installs the gamepad driver and makes this PC trust a certificate created right now on this PC.'
Write-Host 'Quit TandemDesk on this PC before continuing.'
Write-Host 'The private key is deleted after signing, so nothing else can be signed with it.'
Write-Host 'remove.cmd undoes both.'
if ((Read-Host 'Type YES to continue') -cne 'YES') { exit 1 }

$inf2cat = Find-KitTool 'Inf2Cat.exe' 'x86'
$signtool = Find-KitTool 'signtool.exe' 'x64'
$devcon = Find-KitTool 'devcon.exe' 'x64'

$package = Join-Path $PSScriptRoot 'build\package'
if (Test-Path $package) { Remove-Item $package -Recurse -Force }
New-Item -ItemType Directory -Path $package | Out-Null
Copy-Item 'build\TandemPad.dll' $package
$date = (Get-Date).ToUniversalTime().ToString('MM/dd/yyyy', [Globalization.CultureInfo]::InvariantCulture)
$version = "$date,1.0.0.0"
(Get-Content 'TandemPad.inf.in' -Raw).Replace('$DRIVERVER$', $version) |
    Set-Content (Join-Path $package 'TandemPad.inf') -Encoding Unicode

& $inf2cat "/driver:$package" '/os:10_X64'
if ($LASTEXITCODE -ne 0) { throw 'Inf2Cat failed' }

$certificate = New-SelfSignedCertificate -Type CodeSigningCert -Subject $Subject -KeyUsage DigitalSignature `
    -CertStoreLocation 'Cert:\CurrentUser\My' -NotAfter (Get-Date).AddYears(5)
try {
    & $signtool sign /fd SHA256 /sha1 $certificate.Thumbprint (Join-Path $package 'TandemPad.cat')
    if ($LASTEXITCODE -ne 0) { throw 'Signing failed' }
    $public = Join-Path $package 'TandemPad.cer'
    Export-Certificate -Cert $certificate -FilePath $public | Out-Null
}
finally {
    Remove-Item "Cert:\CurrentUser\My\$($certificate.Thumbprint)" -DeleteKey
}

Remove-LocalCertificate
foreach ($store in 'Cert:\LocalMachine\Root', 'Cert:\LocalMachine\TrustedPublisher') {
    Import-Certificate -FilePath $public -CertStoreLocation $store | Out-Null
}

& $devcon remove 'ROOT\TANDEMPAD' | Out-Null
Remove-DriverPackage | Out-Null
& $devcon install (Join-Path $package 'TandemPad.inf') 'ROOT\TANDEMPAD'
if ($LASTEXITCODE -ge 2) { throw "The driver was not installed, devcon returned $LASTEXITCODE" }
if ($LASTEXITCODE -eq 1) { Write-Host 'Restart the PC to finish the installation.' }
Start-Sleep -Seconds 5
