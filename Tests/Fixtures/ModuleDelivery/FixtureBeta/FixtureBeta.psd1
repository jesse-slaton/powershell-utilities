@{
    RootModule           = 'FixtureBeta.psm1'
    ModuleVersion        = '0.1.0'
    GUID                 = '019b1954-69de-4d6f-84ad-462a5e3ff9a9'
    Author               = 'powershell-utilities contributors'
    Description          = 'Delivery fixture: the second of two modules, which calls the first.'
    PowerShellVersion    = '7.0'
    CompatiblePSEditions = @('Core')
    RequiredModules      = @()
    FunctionsToExport    = @('Get-FixtureBetaValue')
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
}
