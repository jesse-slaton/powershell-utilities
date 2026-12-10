$PSDefaultParameterValues = @{
    # The path is absent on a clean machine, which is not an error.
    'Get-Item:ErrorAction' = 'SilentlyContinue'
}
Get-Item -LiteralPath 'x'
