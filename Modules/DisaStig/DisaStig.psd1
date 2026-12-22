@{
    RootModule           = 'DisaStig.psm1'
    ModuleVersion        = '0.1.0'
    GUID                 = '4d32571e-ead2-47ba-84da-6aad0a38e6ed'
    Author               = 'powershell-utilities contributors'
    Description          = 'Shared PowerSTIG helpers for the DISA STIG audit: host and prerequisite checks, STIG selection, STIG definition reading and MOF compilation.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop')
    RequiredModules      = @()
    FunctionsToExport    = @('Get-StigAuditOperatingSystem', 'Get-StigDefinition', 'Get-StigMissingPrerequisite', 'Get-StigPowerStigModuleBase', 'Install-StigPrerequisite', 'Invoke-StigMofCompile', 'Resolve-StigAuditDomain', 'Resolve-StigAuditTarget', 'Select-StigRelease', 'Test-StigAuditHost')
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
}
