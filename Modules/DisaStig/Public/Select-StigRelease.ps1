#Requires -Version 5.1

<#
.SYNOPSIS
    Returns the newest PowerSTIG STIG version for a technology, version and role.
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

function Select-StigRelease {
    <#
    .SYNOPSIS
        Returns the newest PowerSTIG STIG version for a technology, version and role.

    .DESCRIPTION
        Lists the STIGs PowerSTIG has for the technology with Get-Stig, keeps those with a matching
        TechnologyVersion and, for a server, a matching TechnologyRole, and returns the highest version
        as a string. Throws when none match.

    .PARAMETER Technology
        PowerSTIG technology: WindowsClient or WindowsServer.

    .PARAMETER OsVersion
        Technology version, for example 11 or 2022.

    .PARAMETER OsRole
        Server role, DC or MS. Ignored for WindowsClient.

    .EXAMPLE
        Select-StigRelease -Technology WindowsServer -OsVersion 2022 -OsRole MS

        Returns the newest Windows Server 2022 member server STIG version.

    .EXAMPLE
        Select-StigRelease -Technology WindowsClient -OsVersion 11 -OsRole ''

        Returns the newest Windows 11 STIG version.

    .NOTES
        Part of the DisaStig module. Needs PowerSTIG 4.30.0 imported, because Get-Stig is a PowerSTIG
        command. Reads only.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/DisaStig/Select-StigRelease/
    #>
    param([string]$Technology, [string]$OsVersion, [string]$OsRole)
    $available = @(Get-Stig -Technology $Technology -ErrorAction Stop)
    $matching = @($available | Where-Object { $_.TechnologyVersion -eq $OsVersion -and ($Technology -eq 'WindowsClient' -or $_.TechnologyRole -eq $OsRole) })
    if ($matching.Count -eq 0) {
        $roleText = ''
        if ($OsRole) { $roleText = " $OsRole" }
        throw "PowerSTIG 4.30.0 has no STIG data for $Technology $OsVersion$roleText."
    }
    return [string](($matching | Sort-Object -Property Version -Descending | Select-Object -First 1).Version)
}
