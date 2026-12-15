@{
    RootModule           = 'BaselineAudit.psm1'
    ModuleVersion        = '0.1.0'
    GUID                 = '5c124dea-9764-40f9-aa1c-b2412c443099'
    Author               = 'powershell-utilities contributors'
    Description          = 'Reads, summarises and renders the shared baseline audit result that the HardeningKitty and PowerSTIG audit scripts write.'
    PowerShellVersion    = '7.5'
    CompatiblePSEditions = @('Core')
    RequiredModules      = @()
    FunctionsToExport    = @('Export-BaselineAuditHtml', 'Get-BaselineAuditSummary', 'Read-BaselineAuditResult')
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
}
