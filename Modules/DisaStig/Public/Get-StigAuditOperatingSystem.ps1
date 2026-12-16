#Requires -Version 5.1

<#
.SYNOPSIS
    Returns the operating system and domain facts that select the STIG.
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

function Get-StigAuditOperatingSystem {
    <#
    .SYNOPSIS
        Returns the operating system and domain facts that select the STIG.

    .DESCRIPTION
        Reads Win32_OperatingSystem and Win32_ComputerSystem and returns one object with Caption,
        Version, BuildNumber, ProductType, OperatingSystemSKU, CSName, DomainRole, PartOfDomain and
        Domain. Throws when either CIM query fails.

    .EXAMPLE
        Get-StigAuditOperatingSystem

        Returns the facts of the local computer.

    .NOTES
        Part of the DisaStig module. Windows only. Reads only, through CIM.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/DisaStig/Get-StigAuditOperatingSystem/
    #>
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $system = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    return [pscustomobject]@{ Caption = [string]$os.Caption; Version = [string]$os.Version; BuildNumber = [int]$os.BuildNumber; ProductType = [int]$os.ProductType; OperatingSystemSKU = [int]$os.OperatingSystemSKU; CSName = [string]$os.CSName; DomainRole = [int]$system.DomainRole; PartOfDomain = [bool]$system.PartOfDomain; Domain = [string]$system.Domain }
}
