function Remove-Sample {
    [CmdletBinding()]
    param([string] $Name)
    Remove-Item -LiteralPath $Name
}
