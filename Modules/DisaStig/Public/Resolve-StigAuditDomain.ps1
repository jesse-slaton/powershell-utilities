#Requires -Version 5.1

<#
.SYNOPSIS
    Returns the domain and forest names to pass to PowerSTIG.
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

function Resolve-StigAuditDomain {
    <#
    .SYNOPSIS
        Returns the domain and forest names to pass to PowerSTIG.

    .DESCRIPTION
        Returns empty names for a computer that is not domain joined. For a domain-joined computer it
        returns the domain and the forest from Get-StigAuditForestName. When the forest cannot be read it
        writes a warning and uses the domain name as the forest name.

    .PARAMETER PartOfDomain
        Whether the computer is domain joined, from Win32_ComputerSystem.

    .PARAMETER DomainName
        Domain name from Win32_ComputerSystem. Formerly -Domain; that name is kept as an alias.
        Both parameters accept pipeline input by property name, so a Win32_ComputerSystem object
        can be piped in; each piped object is resolved separately.

    .EXAMPLE
        Resolve-StigAuditDomain -PartOfDomain $true -DomainName 'corp.example.com'

        Returns the domain and its forest.

    .EXAMPLE
        Resolve-StigAuditDomain -PartOfDomain $false -DomainName 'WORKGROUP'

        Returns an empty DomainName and ForestName.

    .NOTES
        Part of the DisaStig module. Queries the domain only; changes nothing.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/DisaStig/Resolve-StigAuditDomain/
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [bool]$PartOfDomain,

        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [Alias('Domain')]
        [string]$DomainName
    )
    process {
        if (-not $PartOfDomain -or -not $DomainName) { return [pscustomobject]@{ DomainName = ''; ForestName = '' } }
        $forest = ''
        try { $forest = [string](Get-StigAuditForestName) } catch { $forest = '' }
        if (-not $forest) {
            Write-Warning "Could not read the forest of domain '$DomainName'; using the domain name as the forest name."
            $forest = $DomainName
        }
        return [pscustomobject]@{ DomainName = $DomainName; ForestName = $forest }
    }
}
