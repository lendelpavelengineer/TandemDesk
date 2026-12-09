$Subject = 'CN=TandemDesk Local Driver'
$script:KitRoots = @("${env:ProgramFiles(x86)}\Windows Kits\10")

function Add-KitRoot($path) {
    foreach ($candidate in @($path, (Join-Path $path 'c'))) {
        if ($candidate -and (Test-Path $candidate) -and -not ($script:KitRoots -contains $candidate)) {
            $script:KitRoots += $candidate
        }
    }
}

function Find-KitTool($name, $architecture) {
    foreach ($root in $script:KitRoots) {
        $found = Get-ChildItem -Path $root -Recurse -Filter $name -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -like "*\$architecture\*" } |
            Sort-Object FullName -Descending |
            Select-Object -First 1
        if ($found) { return $found.FullName }
    }
    throw "$name was not found. Install the Windows Driver Kit or pass -WdkRoot."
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
