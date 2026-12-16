#Requires -Version 7.0

<#
.SYNOPSIS
    Generates the documentation site reference pages from comment-based help, or checks them.

.DESCRIPTION
    Reads the settings file, parses every script and exported module function it names (no
    scanned file is imported, dot-sourced or run), and writes one Markdown page per script and per
    exported function under the reference folder, plus the Reference block of the site nav.

    Every documented command's first .LINK must be its page URL (SiteUrl in the settings file), so
    Get-Help -Online opens the page. -Check fails when one is missing or different; -FixLinks edits
    the source help to set it before the pages are generated, keeping every other .LINK.

    With -Check nothing is written: the pages and nav are rebuilt in memory and compared with the
    files on disk. Any difference is listed and the exit code is 1.

    Help problems that make a page impossible (a file that does not parse, or no .SYNOPSIS) stop
    the run with exit code 2 and the path of each file. Weaker help, such as a parameter with no
    .PARAMETER text, is reported as a warning.

.PARAMETER ConfigPath
    The settings file. Paths in it are relative to its folder. Defaults to .reference-docs.psd1 at
    the repository root.

.PARAMETER Check
    Compare instead of write. Exit code 0 means the committed pages are current and every first
    .LINK is the page URL.

.PARAMETER FixLinks
    Set the first .LINK of each documented command's help to its page URL, in the source files,
    then generate the pages. Cannot be combined with -Check.

.EXAMPLE
    ./Tools/Docs/Build-ReferenceDocs.ps1

    Regenerates docs/reference and the Reference nav after a help change.

.EXAMPLE
    ./Tools/Docs/Build-ReferenceDocs.ps1 -Check

    Fails when a committed page or the nav no longer matches the help, or a first .LINK is not
    the page URL. The gate and the docs workflow run this.

.EXAMPLE
    ./Tools/Docs/Build-ReferenceDocs.ps1 -FixLinks

    Adds or corrects the page URL as the first .LINK of new or renamed commands, then regenerates.

.OUTPUTS
    System.String. One line per page written, removed or out of date.

.NOTES
    Exit codes: 0 current or written, 1 drift or a wrong first .LINK found by -Check, 2 generation failed.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$ConfigPath = (Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath '.reference-docs.psd1'),

    [switch]$Check,

    [switch]$FixLinks
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'

try {
    if ($Check -and $FixLinks) { throw '-Check and -FixLinks cannot be combined; -Check never writes.' }
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath 'ReferenceDocs.psm1') -Force
    $config = Read-ReferenceDocConfig -Path $ConfigPath
    $model = Get-ReferenceDocModel -Config $config
    if ($FixLinks) {
        Repair-ReferenceDocLink -Model $model -Config $config -WhatIf:$WhatIfPreference
        if (-not $WhatIfPreference) { $model = Get-ReferenceDocModel -Config $config }
    }
    foreach ($warning in $model.Warnings) { Write-Warning -Message $warning }
    $output = ConvertTo-ReferenceDocPage -Model $model -Config $config
    if ($Check) {
        $drift = @(Get-ReferenceDocDrift -Config $config -Output $output)
        $links = @(Get-ReferenceDocLinkFinding -Model $model -Config $config)
        if ($drift.Count -eq 0 -and $links.Count -eq 0) {
            "Reference pages are current ($($output.Pages.Count) pages)."
            exit 0
        }
        $drift | ForEach-Object { "$($_.State): $($_.Path)" }
        $links | ForEach-Object { "link: $($_.Path): $($_.Name) first .LINK is '$($_.Actual)', expected '$($_.Expected)'" }
        if ($drift.Count -gt 0) { [Console]::Error.WriteLine('Reference pages are out of date. Run ./Tools/Docs/Build-ReferenceDocs.ps1 and commit the result.') }
        if ($links.Count -gt 0) { [Console]::Error.WriteLine('Help links are wrong. Run ./Tools/Docs/Build-ReferenceDocs.ps1 -FixLinks and commit the result.') }
        exit 1
    }
    Sync-ReferenceDoc -Config $config -Output $output -WhatIf:$WhatIfPreference
    "Reference pages are current ($($output.Pages.Count) pages)."
    exit 0
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 2
}
