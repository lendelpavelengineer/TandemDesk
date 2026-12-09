param([string]$WdkRoot = '')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
. .\tools.ps1
Add-KitRoot $WdkRoot

$build = Join-Path $PSScriptRoot 'build'
$dll = Join-Path $build 'TandemPad.dll'
if (-not (Test-Path $dll)) { throw 'Build the driver first: run build.ps1.' }

$inf2cat = Find-KitTool 'Inf2Cat.exe' 'x86'
$signtool = Find-KitTool 'signtool.exe' 'x64'

$package = Join-Path $build 'package'
if (Test-Path $package) { Remove-Item $package -Recurse -Force }
New-Item -ItemType Directory -Path $package | Out-Null
Copy-Item $dll $package
$date = (Get-Date).ToUniversalTime().ToString('MM/dd/yyyy', [Globalization.CultureInfo]::InvariantCulture)
$version = "$date,1.0.0.0"
(Get-Content 'TandemPad.inf.in' -Raw).Replace('$DRIVERVER$', $version) |
    Set-Content (Join-Path $package 'TandemPad.inf') -Encoding Unicode

& $inf2cat "/driver:$package" '/os:10_X64'
if ($LASTEXITCODE -ne 0) { throw 'Inf2Cat failed' }

$certificate = New-SelfSignedCertificate -Type CodeSigningCert -Subject $Subject -KeyUsage DigitalSignature `
    -CertStoreLocation 'Cert:\CurrentUser\My' -NotAfter (Get-Date).AddYears(10)
try {
    & $signtool sign /fd SHA256 /sha1 $certificate.Thumbprint (Join-Path $package 'TandemPad.cat')
    if ($LASTEXITCODE -ne 0) { throw 'Signing failed' }
    Export-Certificate -Cert $certificate -FilePath (Join-Path $package 'TandemPad.cer') | Out-Null
}
finally {
    Remove-Item "Cert:\CurrentUser\My\$($certificate.Thumbprint)" -DeleteKey
}

Get-ChildItem $package | Format-Table Name, Length
Write-Host "Package: $package"
