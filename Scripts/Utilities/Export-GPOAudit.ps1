#Requires -Version 7.0

<#
.SYNOPSIS
    Exports an HTML report for every Group Policy Object in the domain.

.DESCRIPTION
    Gets every GPO with Get-GPO -All and writes Get-GPOReport -ReportType HTML for each to
    <OutputPath>\<GPO display name>.html. Produces no pipeline output.

    Characters that are invalid in Windows file names (< > : " / \ | ? * and control
    characters 0-31) are replaced with '_', and a name that Windows reserves for a device,
    such as CON or LPT1, gets a '_' prefix. A name too long for a Windows path is cut. When
    this changes a name, or when an earlier GPO already has the file name (compared without
    case), the GPO id is appended as ' {<gpo id>}' before .html. A report that fails is
    reported as a non-terminating error naming the GPO, and the remaining GPOs are still
    exported.

    Supports -WhatIf and -Confirm: the whole export is one confirmed operation.

.PARAMETER OutputPath
    Folder that receives the HTML reports. Must already exist. When blank, the machine
    SUPPORT_PATH variable is used, else the user's temp folder (the machine TEMP when running as
    SYSTEM).

.EXAMPLE
    .\Export-GPOAudit.ps1

    Writes one HTML report per GPO to the machine SUPPORT_PATH folder, or the temp folder when
    that variable is not set.

.EXAMPLE
    .\Export-GPOAudit.ps1 -OutputPath 'D:\Reports\GPO'

    Writes one HTML report per GPO to D:\Reports\GPO.

.NOTES
    Requires the GroupPolicy module (RSAT Group Policy Management Tools), a domain-joined
    computer, and read access to the domain's GPOs. The output folder must exist.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Utilities/Export-GPOAudit/
#>

[CmdletBinding(SupportsShouldProcess)]
param (
    [string]$OutputPath
)

Set-StrictMode -Version 3.0

Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/SupportPath/SupportPath.psd1') -ErrorAction Stop

function Get-ShortenedName {
    <#
    .SYNOPSIS
        Returns Name plus Suffix, cutting the end of Name so the result fits in MaxLength.
    #>
    [CmdletBinding()]
    param (
        [string]$Name,
        [string]$Suffix,
        [int]$MaxLength
    )

    # Keep the suffix whole, even in a folder whose path leaves no room for the name.
    $room = [Math]::Max(0, $MaxLength - $Suffix.Length)
    $Name.Substring(0, [Math]::Min($Name.Length, $room)) + $Suffix
}

function Export-GPOAudit {
    <#
    .SYNOPSIS
        Exports an HTML report for every Group Policy Object in the domain.

    .PARAMETER OutputPath
        Folder that receives the HTML reports. Must already exist.

    .EXAMPLE
        Export-GPOAudit -OutputPath 'D:\Reports\GPO'

        Writes one HTML report per GPO to D:\Reports\GPO.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [Parameter(Mandatory)]
        [string]$OutputPath
    )

    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($OutputPath, 'export an HTML report for every Group Policy Object')
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end this run.
    if (-not $approved) { return }

    # Listed explicitly because [IO.Path]::GetInvalidFileNameChars() differs on macOS.
    $invalidChars = '[<>:"/\\|?*\x00-\x1F]'
    # Reserved with or without an extension, so 'CON.policy' counts too.
    $reservedName = '^(CON|PRN|AUX|NUL|COM[1-9\u00B9\u00B2\u00B3]|LPT[1-9\u00B9\u00B2\u00B3])\s*(\.|$)'
    # Get-GPOReport runs in Windows PowerShell, which allows 259 characters for the whole path.
    # A file name alone can have 255. Both counts include the separator or '.html'.
    $maxLength = [Math]::Min(255, 259 - $OutputPath.Length - 1) - '.html'.Length
    $usedNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($gpo in (Get-GPO -All)) {
        $displayName = [string]$gpo.DisplayName
        $safeName = $displayName -replace $invalidChars, '_'
        if ($safeName -match $reservedName) { $safeName = "_$safeName" }
        $idSuffix = " {$($gpo.Id)}"
        $suffix = if ($safeName -cne $displayName -or $safeName.Length -gt $maxLength) { $idSuffix } else { '' }
        $baseName = Get-ShortenedName -Name $safeName -Suffix $suffix -MaxLength $maxLength
        # Reserve the final name: another GPO can be named like one with an id appended.
        while (-not $usedNames.Add($baseName)) {
            $suffix += $idSuffix
            $baseName = Get-ShortenedName -Name $safeName -Suffix $suffix -MaxLength $maxLength
        }
        $fileName = "$baseName.html"
        $reportPath = [System.IO.Path]::Combine($OutputPath, $fileName)
        try {
            Get-GPOReport -Guid $gpo.Id -ReportType HTML -Path $reportPath -ErrorAction Stop
        } catch {
            Write-Error -ErrorAction Continue -Message "Cannot export the report for GPO '$displayName' ($($gpo.Id)): $($_.Exception.Message)"
        }
    }
}

# In a try, so that a refusal in the resolver or function ends the run: outside a try, a throw
# does not stop a script or function run with -ErrorAction SilentlyContinue, and the run carries on.
try { Export-GPOAudit -OutputPath (Resolve-SupportPath -Kind Support -Path $OutputPath) } catch { $PSCmdlet.ThrowTerminatingError($_) }
