@{
    RootModule           = 'FixtureAlpha.psm1'
    ModuleVersion        = '0.1.0'
    GUID                 = 'b68a4471-1431-4f01-b3ae-5f6cfcbc9eb6'
    Author               = 'powershell-utilities contributors'
    Description          = 'Delivery fixture: the first of two modules whose second calls the first.'
    PowerShellVersion    = '7.0'
    CompatiblePSEditions = @('Core')
    RequiredModules      = @()
    FunctionsToExport    = @('Get-FixtureAlphaValue', 'Test-FixtureStrictMode')
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @('Get-FixtureAlphaAlias')
}
