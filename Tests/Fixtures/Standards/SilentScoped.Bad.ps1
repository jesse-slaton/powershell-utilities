$script:PSDefaultParameterValues['Get-Item:ErrorAction'] = 'SilentlyContinue'
Get-Item -LiteralPath 'x'
