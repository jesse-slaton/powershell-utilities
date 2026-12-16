#Requires -Version 7.0

<#
.SYNOPSIS
    Defines the private SupportPath helper that tells whether the process runs as SYSTEM.
.DESCRIPTION
    SupportPath.psm1 dot-sources this file to define Test-SystemIdentity. Running the file on its
    own only defines the function.
.EXAMPLE
    Import-Module ./Modules/SupportPath/SupportPath.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Private to the SupportPath module. Resolve-SupportPath reaches the account check only through
    this function so tests can mock it on any OS.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Test-SystemIdentity {
    <#
    .SYNOPSIS
        Returns $true when the current process runs as the LocalSystem account.

    .DESCRIPTION
        Reads [System.Security.Principal.WindowsIdentity]::GetCurrent().IsSystem. Returns
        $false on a host that is not Windows. Reads only; changes nothing. Private to
        SupportPath.

    .EXAMPLE
        Test-SystemIdentity

    .EXAMPLE
        if (Test-SystemIdentity) { 'Use the machine TEMP folder.' }

    .NOTES
        Uses only syntax and APIs that Windows PowerShell 5.1 also has.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param ()

    if ([System.Environment]::OSVersion.Platform -ne [System.PlatformID]::Win32NT) {
        return $false
    }
    [System.Security.Principal.WindowsIdentity]::GetCurrent().IsSystem
}
