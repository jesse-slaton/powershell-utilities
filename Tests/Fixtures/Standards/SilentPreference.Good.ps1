$path = 'x'
# The path is absent on a clean machine, which is not an error.
Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
