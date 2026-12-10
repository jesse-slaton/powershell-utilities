# The defaults below are deliberate.
$PSDefaultParameterValues = @{
    'Get-Item:ErrorAction' = 'SilentlyContinue'
}
Get-Item -LiteralPath 'x'
