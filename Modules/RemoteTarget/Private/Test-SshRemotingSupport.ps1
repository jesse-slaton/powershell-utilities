#Requires -Version 5.1

<#
.SYNOPSIS
    Defines the private RemoteTarget helper that tells whether this session can use SSH remoting.
.DESCRIPTION
    RemoteTarget.psm1 dot-sources this file to define Test-SshRemotingSupport. Running the file on
    its own only defines the function.
.EXAMPLE
    Import-Module ./Modules/RemoteTarget/RemoteTarget.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Private to the RemoteTarget module. Invoke-ScriptOnTarget reaches the edition check only
    through this function so tests can mock it on PowerShell 7.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Test-SshRemotingSupport {
    <#
    .SYNOPSIS
        Returns $true when the current session can open SSH remoting sessions.

    .DESCRIPTION
        Returns $true on PowerShell 7 (the Core edition) and $false on Windows PowerShell 5.1 (the
        Desktop edition), whose New-PSSession has no -HostName or -SSHTransport parameter. Reads
        $PSVersionTable only; changes nothing. Private to RemoteTarget.

    .EXAMPLE
        Test-SshRemotingSupport

    .EXAMPLE
        if (-not (Test-SshRemotingSupport)) { 'Use -ComputerName without -SSHTransport.' }

    .NOTES
        Uses only syntax and APIs that Windows PowerShell 5.1 also has.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param ()

    $PSVersionTable.PSEdition -eq 'Core'
}
