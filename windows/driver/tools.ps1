$Subject = 'CN=TandemDesk Local Driver'

function Find-KitTool($name, $architecture) {
    $kits = "${env:ProgramFiles(x86)}\Windows Kits\10"
    $found = Get-ChildItem -Path $kits -Recurse -Filter $name -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -like "*\$architecture\*" } |
        Sort-Object FullName -Descending |
        Select-Object -First 1
    if (-not $found) { throw "$name was not found in $kits. Install the Windows Driver Kit." }
    return $found.FullName
}

function Remove-DriverPackage {
    Get-WindowsDriver -Online | Where-Object { $_.OriginalFileName -like '*\tandempad.inf' } |
        ForEach-Object { pnputil /delete-driver $_.Driver /uninstall }
}

function Remove-LocalCertificate {
    foreach ($store in 'Cert:\LocalMachine\Root', 'Cert:\LocalMachine\TrustedPublisher') {
        Get-ChildItem $store | Where-Object { $_.Subject -eq $Subject } | Remove-Item
    }
}
