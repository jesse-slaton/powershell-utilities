function Get-FixtureAlphaValue {
    [CmdletBinding()]
    param()

    'alpha-' + (Get-FixtureAlphaSecret)
}
