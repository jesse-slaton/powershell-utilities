@{
    RootModule           = 'SupportPath.psm1'
    ModuleVersion        = '0.1.0'
    GUID                 = '41679091-d5d2-425f-a3a0-a78932969245'
    Author               = 'powershell-utilities contributors'
    Description          = 'Picks the folder a script writes its output to: the script parameter, else the machine SUPPORT_PATH or SUPPORT_LOGS_PATH variable that Initialize-SupportPath.ps1 sets, else the right temp folder.'
    PowerShellVersion    = '7.0'
    CompatiblePSEditions = @('Core')
    RequiredModules      = @()
    FunctionsToExport    = @('Resolve-SupportPath')
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
}
