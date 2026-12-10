if ($PSVersionTable.PSEdition -eq 'Desktop' -or $allowFallback) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}
