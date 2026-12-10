[CmdletBinding(SupportsShouldProcess)]
param()
$path = 'x'
Remove-Item -LiteralPath $path
