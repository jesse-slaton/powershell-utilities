#Requires -Version 5.1

<#
.SYNOPSIS
    Throws unless the host is 64-bit Windows PowerShell 5.1 (Desktop edition).
.DESCRIPTION
    DisaStig.psm1 dot-sources this file to define one exported function; the function body has the
    parameter help. Running the file on its own only defines the function.
.EXAMPLE
    Import-Module ./Modules/DisaStig/DisaStig.psd1

    Loads the module, which dot-sources this file.
.NOTES
    Part of the DisaStig module. Windows PowerShell 5.1 (Desktop edition): the manifest
    declares Desktop, and Test-StigAuditHost enforces Windows PowerShell 5.1 at run time. Running
    the file changes nothing.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Test-StigAuditHost {
    <#
    .SYNOPSIS
        Throws unless the host is 64-bit Windows PowerShell 5.1 (Desktop edition).

    .DESCRIPTION
        Checks the PowerShell edition and version, and refuses a 32-bit process on 64-bit Windows,
        because that process reads a WOW64-redirected execution policy key. Returns nothing when the
        host is supported. Each parameter defaults to the running host.

    .PARAMETER Edition
        PowerShell edition to check. Defaults to $PSVersionTable.PSEdition.

    .PARAMETER PSVersion
        PowerShell version to check. Defaults to $PSVersionTable.PSVersion.

    .PARAMETER Is64BitOperatingSystem
        Whether Windows is 64-bit. Defaults to [Environment]::Is64BitOperatingSystem.

    .PARAMETER Is64BitProcess
        Whether the process is 64-bit. Defaults to [Environment]::Is64BitProcess.

    .EXAMPLE
        Test-StigAuditHost

        Throws when the current host is not 64-bit Windows PowerShell 5.1.

    .EXAMPLE
        Test-StigAuditHost -Edition Core -PSVersion '7.4.0'

        Throws, because PowerShell 7 is refused.

    .NOTES
        Part of the DisaStig module. Reads only; no admin rights needed.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/DisaStig/Test-StigAuditHost/
    #>
    param(
        [string]$Edition = $PSVersionTable.PSEdition,
        [version]$PSVersion = $PSVersionTable.PSVersion,
        [bool]$Is64BitOperatingSystem = [Environment]::Is64BitOperatingSystem,
        [bool]$Is64BitProcess = [Environment]::Is64BitProcess
    )
    if ($Edition -ne 'Desktop' -or $PSVersion.Major -ne 5 -or $PSVersion.Minor -ne 1) {
        throw ("This script requires Windows PowerShell 5.1 (Desktop edition). The current host is PowerShell {0} ({1} edition)." -f $PSVersion, $Edition)
    }
    if ($Is64BitOperatingSystem -and -not $Is64BitProcess) {
        throw 'This script requires 64-bit Windows PowerShell 5.1: a 32-bit process on 64-bit Windows reads a WOW64-redirected HKLM\SOFTWARE\Microsoft\PowerShell\1\ShellIds key. Run the 64-bit Windows PowerShell 5.1 host.'
    }
}
