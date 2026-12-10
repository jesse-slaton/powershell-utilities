if (-not ($PSVersionTable.PSEdition -eq 'Desktop')) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}
