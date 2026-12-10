@{
    RootModule           = 'SearchableLog.psm1'
    ModuleVersion        = '0.1.0'
    GUID                 = '91df9e21-8ed2-477e-bba9-e6b05097e39e'
    Author               = 'powershell-utilities contributors'
    Description          = 'Synchronous single-file logger that writes plain-ASCII, one-line-per-entry logs, with a console status-mark helper.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    RequiredModules      = @()
    FunctionsToExport    = @('Format-LogText', 'Format-StatusMark', 'Initialize-LogSession', 'Close-LogSession', 'Write-Log')
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
}
