function Get-FixtureAlphaValue {
    [Alias('Get-FixtureAlphaAlias')]
    [CmdletBinding()]
    param()

    'alpha-' + (Get-FixtureAlphaSecret)
}
