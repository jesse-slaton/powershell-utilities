$options = @{
    # The path is absent on a clean machine, which is not an error.
    ErrorAction = 'SilentlyContinue'
}
Get-Item -LiteralPath 'missing' @options
