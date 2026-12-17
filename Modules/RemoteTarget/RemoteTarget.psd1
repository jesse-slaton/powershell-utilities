@{
    RootModule           = 'RemoteTarget.psm1'
    ModuleVersion        = '0.1.0'
    GUID                 = '01a28136-1a5f-74b4-ab4c-77910cdaa240'
    Author               = 'powershell-utilities contributors'
    Description          = 'Runs a script block on the local computer, or on remote computers over WinRM or SSH, with the target parameters of Invoke-Command, so every script offers the same -ComputerName, -HostName and -Session parameters.'
    PowerShellVersion    = '5.1'
    CompatiblePSEditions = @('Desktop', 'Core')
    RequiredModules      = @()
    FunctionsToExport    = @('Invoke-ScriptOnTarget')
    CmdletsToExport      = @()
    VariablesToExport    = @()
    AliasesToExport      = @()
}
