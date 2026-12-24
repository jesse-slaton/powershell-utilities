@{
    RootModule           = 'Shortcut.psm1'
    ModuleVersion        = '0.4.0'
    GUID                 = '6d0f6a57-3c0e-4f57-9a53-0c7a2b1e8d41'
    Author               = 'powershell-utilities contributors'
    Description          = 'Create, read, change and delete Windows shortcut (.lnk) files; create and read Internet shortcut (.url) files.'
    PowerShellVersion    = '7.0'
    CompatiblePSEditions = @('Core')
    RequiredModules      = @()
    FunctionsToExport    = @('Get-Shortcut', 'New-Shortcut', 'Remove-Shortcut', 'Set-Shortcut')
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
}
