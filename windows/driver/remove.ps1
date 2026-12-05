$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
. .\tools.ps1

try {
    & (Find-KitTool 'devcon.exe' 'x64') remove 'ROOT\TANDEMPAD'
}
catch {
    Get-PnpDevice | Where-Object { $_.FriendlyName -eq 'TandemDesk Virtual Gamepad' } |
        ForEach-Object { pnputil /remove-device $_.InstanceId }
}
Remove-DriverPackage
Remove-LocalCertificate
Write-Host 'The gamepad driver and its certificate are removed.'
