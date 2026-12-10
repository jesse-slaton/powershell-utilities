if ($PSVersionTable.PSEdition -eq 'Desktop') {
    'desktop'
} else {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}
