$options = @{ ErrorAction = 'SilentlyContinue' }
# The path is absent on a clean machine, which is not an error.
Get-Item -LiteralPath 'x' @options
