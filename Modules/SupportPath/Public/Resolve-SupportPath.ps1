#Requires -Version 7.0

<#
.SYNOPSIS
    Defines Resolve-SupportPath, which picks the folder a script writes its output to.
.DESCRIPTION
    This file defines Resolve-SupportPath; the function body has the parameter help. Running the
    file on its own only defines the function.
.EXAMPLE
    Import-Module ./Modules/SupportPath/SupportPath.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Part of the SupportPath module. PowerShell 7.0 or later. Read-only.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Resolve-SupportPath {
    <#
    .SYNOPSIS
        Returns the folder a script should write its output to.

    .DESCRIPTION
        Picks the folder in this order and returns the first one found:

        1. The -Path value, which a script passes from its own parameter (for example
           -OutputPath or -LogPath), when it is not blank.
        2. The machine-scope environment variable Initialize-SupportPath.ps1 sets:
           SUPPORT_PATH for -Kind Support, SUPPORT_LOGS_PATH for -Kind Logs. A blank value
           counts as not set.
        3. A temp folder: the machine TEMP variable (normally C:\Windows\Temp) when the
           process runs as SYSTEM, otherwise the current user's TEMP. Under SYSTEM the
           process TEMP is never used, because it points into the SYSTEM profile.

        The machine variable is read from the machine scope, not from $env:, because a
        long-running process such as the Tanium client keeps the environment it started
        with and does not see a variable set later until it restarts.

        Returns one string and nothing else. It does not create the folder, make the
        path absolute, or change the environment. Throws when the temp folder it needs
        is not defined (no machine TEMP under SYSTEM).

    .PARAMETER Kind
        Support for the support folder (SUPPORT_PATH) or Logs for its logs folder
        (SUPPORT_LOGS_PATH).

    .PARAMETER Path
        The folder the caller was given on its own parameter. Returned as is when it is
        not blank.

    .EXAMPLE
        Resolve-SupportPath -Kind Logs -Path $LogPath

        Returns $LogPath when the caller passed one, else the machine SUPPORT_LOGS_PATH,
        else the temp folder.

    .EXAMPLE
        $reportFolder = Resolve-SupportPath -Kind Support
        $reportFile = Join-Path -Path $reportFolder -ChildPath 'report.csv'

        Picks the output folder for a script that has no folder parameter.

    .NOTES
        To inline the resolver into a Tanium sensor, copy three function definitions: this
        one and the two private helpers it calls, Read-EnvironmentVariable and
        Test-SystemIdentity (in Modules/SupportPath/Private). Copy only the function
        blocks, not the file headers, because each file starts with #Requires -Version 7.0.
        The three function bodies use only syntax and APIs that Windows PowerShell 5.1 has.
        The module itself targets PowerShell 7 like the other modules here, so a 5.1
        sensor cannot import it. Part of the SupportPath module.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/SupportPath/Resolve-SupportPath/
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory = $true)]
        [ValidateSet('Support', 'Logs')]
        [string]$Kind,

        [string]$Path
    )

    if (-not [string]::IsNullOrWhiteSpace($Path)) {
        return $Path
    }

    $variableName = 'SUPPORT_PATH'
    if ($Kind -eq 'Logs') {
        $variableName = 'SUPPORT_LOGS_PATH'
    }
    $machineValue = Read-EnvironmentVariable -Name $variableName -Target Machine
    if (-not [string]::IsNullOrWhiteSpace($machineValue)) {
        return $machineValue
    }

    if (Test-SystemIdentity) {
        $systemTemp = Read-EnvironmentVariable -Name 'TEMP' -Target Machine
        if ([string]::IsNullOrWhiteSpace($systemTemp)) {
            throw 'Running as SYSTEM and the machine TEMP environment variable is not set, so there is no temp folder to fall back to.'
        }
        return $systemTemp
    }

    $userTemp = Read-EnvironmentVariable -Name 'TEMP' -Target Process
    if ([string]::IsNullOrWhiteSpace($userTemp)) {
        throw 'No folder was given, the machine SUPPORT_PATH variables are not set, and the TEMP environment variable is not defined.'
    }
    $userTemp
}
