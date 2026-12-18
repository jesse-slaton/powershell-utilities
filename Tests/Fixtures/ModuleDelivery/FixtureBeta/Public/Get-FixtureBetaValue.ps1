function Get-FixtureBetaValue {
    [CmdletBinding()]
    param()

    'beta-' + (Get-FixtureAlphaValue)
}
