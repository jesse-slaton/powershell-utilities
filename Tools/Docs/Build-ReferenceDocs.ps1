#Requires -Version 7.0

<#
.SYNOPSIS
    Generates the documentation site reference pages from comment-based help, or checks them.

.DESCRIPTION
    Reads the settings file, parses every script and exported module function it names (no
    scanned file is imported, dot-sourced or run), and writes one Markdown page per script and per
    exported function under the reference folder, plus the Reference block of the site nav.

    With -Check nothing is written: the pages and nav are rebuilt in memory and compared with the
    files on disk. Any difference is listed and the exit code is 1.

    Help problems that make a page impossible (a file that does not parse, or no .SYNOPSIS) stop
    the run with exit code 2 and the path of each file. Weaker help, such as a parameter with no
    .PARAMETER text, is reported as a warning.

.PARAMETER ConfigPath
    The settings file. Paths in it are relative to its folder. Defaults to .reference-docs.psd1 at
    the repository root.

.PARAMETER Check
    Compare instead of write. Exit code 0 means the committed pages are current.

.EXAMPLE
    ./Tools/Docs/Build-ReferenceDocs.ps1

    Regenerates docs/reference and the Reference nav after a help change.

.EXAMPLE
    ./Tools/Docs/Build-ReferenceDocs.ps1 -Check

    Fails when a committed page or the nav no longer matches the help. The gate and the docs
    workflow run this.

.OUTPUTS
    System.String. One line per page written, removed or out of date.

.NOTES
    Exit codes: 0 current or written, 1 drift found by -Check, 2 generation failed.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$ConfigPath = (Join-Path -Path (Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent) -ChildPath '.reference-docs.psd1'),

    [switch]$Check
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'

try {
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath 'ReferenceDocs.psm1') -Force
    $config = Read-ReferenceDocConfig -Path $ConfigPath
    $model = Get-ReferenceDocModel -Config $config
    foreach ($warning in $model.Warnings) { Write-Warning -Message $warning }
    $output = ConvertTo-ReferenceDocPage -Model $model -Config $config
    if ($Check) {
        $drift = @(Get-ReferenceDocDrift -Config $config -Output $output)
        if ($drift.Count -eq 0) {
            "Reference pages are current ($($output.Pages.Count) pages)."
            exit 0
        }
        $drift | ForEach-Object { "$($_.State): $($_.Path)" }
        [Console]::Error.WriteLine("Reference pages are out of date. Run ./Tools/Docs/Build-ReferenceDocs.ps1 and commit the result.")
        exit 1
    }
    Sync-ReferenceDoc -Config $config -Output $output -WhatIf:$WhatIfPreference
    "Reference pages are current ($($output.Pages.Count) pages)."
    exit 0
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 2
}
