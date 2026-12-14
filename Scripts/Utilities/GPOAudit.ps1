#Requires -Version 7.0

<#
.SYNOPSIS
    Exports an HTML report for every Group Policy Object in the domain.

.DESCRIPTION
    Gets every GPO with Get-GPO -All and writes Get-GPOReport -ReportType HTML for each to
    <OutputPath>\<GPO display name>.html. Produces no pipeline output.

    Characters that are invalid in Windows file names (< > : " / \ | ? * and control
    characters 0-31) are replaced with '_', and a name that Windows reserves for a device,
    such as CON or LPT1, gets a '_' prefix. When this changes a name, or when
    an earlier GPO already has the file name (compared without case), the GPO id is appended
    as ' {<gpo id>}' before .html. A report that fails is reported as a non-terminating
    error naming the GPO, and the remaining GPOs are still exported.

    Supports -WhatIf and -Confirm: the whole export is one confirmed operation.

.PARAMETER OutputPath
    Folder that receives the HTML reports. Must already exist. Defaults to C:\GPOExport.

.EXAMPLE
    .\GPOAudit.ps1

    Writes one HTML report per GPO to C:\GPOExport.

.EXAMPLE
    .\GPOAudit.ps1 -OutputPath 'D:\Reports\GPO'

    Writes one HTML report per GPO to D:\Reports\GPO.

.NOTES
    Requires the GroupPolicy module (RSAT Group Policy Management Tools), a domain-joined
    computer, and read access to the domain's GPOs. The output folder must exist.
#>

[CmdletBinding(SupportsShouldProcess)]
param (
    [string]$OutputPath = 'C:\GPOExport'
)

Set-StrictMode -Version 3.0

function Export-GPOAudit {
    <#
    .SYNOPSIS
        Exports an HTML report for every Group Policy Object in the domain.

    .PARAMETER OutputPath
        Folder that receives the HTML reports. Must already exist. Defaults to C:\GPOExport.

    .EXAMPLE
        Export-GPOAudit

        Writes one HTML report per GPO to C:\GPOExport.

    .EXAMPLE
        Export-GPOAudit -OutputPath 'D:\Reports\GPO'

        Writes one HTML report per GPO to D:\Reports\GPO.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [string]$OutputPath = 'C:\GPOExport'
    )

    try {
        if (-not $PSCmdlet.ShouldProcess($OutputPath, 'export an HTML report for every Group Policy Object')) {
            return
        }
    } catch {
        # A non-interactive -Confirm cannot prompt; report it and change nothing.
        Write-Error -ErrorRecord $_
        return
    }

    # Listed explicitly because [IO.Path]::GetInvalidFileNameChars() differs on macOS.
    $invalidChars = '[<>:"/\\|?*\x00-\x1F]'
    # Reserved with or without an extension, so 'CON.policy' counts too.
    $reservedName = '^(CON|PRN|AUX|NUL|COM[0-9\u00B9\u00B2\u00B3]|LPT[0-9\u00B9\u00B2\u00B3])\s*(\.|$)'
    $usedNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($gpo in (Get-GPO -All)) {
        $displayName = [string]$gpo.DisplayName
        $safeName = $displayName -replace $invalidChars, '_'
        if ($safeName -match $reservedName) { $safeName = "_$safeName" }
        $baseName = if ($safeName -cne $displayName) { "$safeName {$($gpo.Id)}" } else { $safeName }
        # Reserve the final name: another GPO can be named like one with an id appended.
        while (-not $usedNames.Add($baseName)) {
            $baseName = "$baseName {$($gpo.Id)}"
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

Export-GPOAudit -OutputPath $OutputPath
