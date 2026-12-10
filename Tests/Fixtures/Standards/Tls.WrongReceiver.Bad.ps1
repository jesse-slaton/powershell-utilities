$settings = @{ PSEdition = 'Desktop' }
if ($settings.PSEdition -eq 'Desktop') {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}
