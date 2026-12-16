#Requires -Version 7.0

<#
.SYNOPSIS
    Defines the private SupportPath helper that reads an environment variable.
.DESCRIPTION
    SupportPath.psm1 dot-sources this file to define Read-EnvironmentVariable. Running the file on
    its own only defines the function.
.EXAMPLE
    Import-Module ./Modules/SupportPath/SupportPath.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Private to the SupportPath module. Resolve-SupportPath reaches the environment only through
    this function so tests can mock it on any OS.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Read-EnvironmentVariable {
    <#
    .SYNOPSIS
        Returns the value of an environment variable in one scope.

    .DESCRIPTION
        Calls [System.Environment]::GetEnvironmentVariable and returns $null when the
        variable is not set. Reads only; changes nothing. Private to SupportPath.

    .PARAMETER Name
        The variable name, such as SUPPORT_PATH or TEMP.

    .PARAMETER Target
        Process or Machine.

    .EXAMPLE
        Read-EnvironmentVariable -Name SUPPORT_PATH -Target Machine

    .EXAMPLE
        Read-EnvironmentVariable -Name TEMP -Target Process

    .NOTES
        The Machine scope is read from the registry, so it exists only on Windows.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Process', 'Machine')]
        [string]$Target
    )

    [System.Environment]::GetEnvironmentVariable($Name, $Target)
}
