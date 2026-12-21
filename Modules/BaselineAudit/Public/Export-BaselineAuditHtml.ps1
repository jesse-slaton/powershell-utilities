#Requires -Version 7.0

<#
.SYNOPSIS
    Writes a self-contained HTML report for one shared baseline audit result file.
.DESCRIPTION
    This file defines Export-BaselineAuditHtml; the function body has the parameter help.
.EXAMPLE
    Export-BaselineAuditHtml -Path C:\Audit\baseline-audit-HOST01.json -OutputPath C:\Audit\baseline-audit-HOST01.html
.NOTES
    Part of the BaselineAudit module. PowerShell 7.0 or later. The function writes only the HTML file.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Export-BaselineAuditHtml {
    <#
    .SYNOPSIS
        Writes a self-contained HTML report for one shared baseline audit result file.

    .DESCRIPTION
        Reads a saved baseline audit result and writes one HTML file that opens in any browser
        without a network connection, a script, a style sheet or an image. The report shows the
        audit metadata (tool, tool version, benchmark, benchmark version, computer, operating
        system, start and finish time), a summary with counts by result and by severity, the
        failed settings, the settings that could not be read, and every setting in a collapsible
        table. Every value is HTML encoded, so a setting name or a registry value cannot inject
        markup. A recommended value is shown with its comparison operator in words, so a rule
        such as "the account is not named Administrator" reads "anything except Administrator"
        instead of "Administrator". A row with no Operator is shown as the value alone.

        The output is deterministic: the same input file and source name produce the same bytes,
        so two runs can be compared. Viewing a saved result needs neither HardeningKitty nor
        PowerSTIG. Read-only: the source file is not changed.

    .PARAMETER Path
        Path of the baseline audit result JSON file to render.

    .PARAMETER OutputPath
        Path of the HTML file to write. The parent folder must already exist, and it must not be
        the -Path file.

    .EXAMPLE
        Export-BaselineAuditHtml -Path C:\Audit\baseline-audit-HOST01.json -OutputPath C:\Audit\baseline-audit-HOST01.html

        Writes the HTML report beside the saved JSON result.

    .EXAMPLE
        Export-BaselineAuditHtml -Path ./result.json -OutputPath ./result.html

        Renders a saved result later, without running the audit again.

    .NOTES
        Part of the BaselineAudit module. PowerShell 7.0 or later is required by the manifest,
        so a saved result is viewed with PowerShell 7. No admin rights, no baseline tool
        installation and no Windows are needed. The function writes only the HTML file.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/BaselineAudit/Export-BaselineAuditHtml/
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$OutputPath
    )

    $summary = Get-BaselineAuditSummary -Path $Path
    $document = Read-BaselineAuditResult -Path $Path
    $sourcePath = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
    $sourceName = [System.IO.Path]::GetFileName($sourcePath)

    if ([System.IO.Path]::IsPathRooted($OutputPath)) {
        $outputFullPath = [System.IO.Path]::GetFullPath($OutputPath)
    } else {
        $outputFullPath = [System.IO.Path]::GetFullPath((Join-Path -Path (Get-Location -PSProvider FileSystem).ProviderPath -ChildPath $OutputPath))
    }
    $parentFolder = [System.IO.Path]::GetDirectoryName($outputFullPath)
    if ([string]::IsNullOrEmpty($parentFolder) -or -not (Test-Path -LiteralPath $parentFolder -PathType Container)) {
        throw "The folder for the HTML report '$parentFolder' does not exist. Create it, or pass an -OutputPath inside an existing folder."
    }
    # Windows and default macOS volumes ignore case in file names; Linux file systems do not.
    $pathComparison = [System.StringComparison]::Ordinal
    if ($IsWindows -or $IsMacOS) { $pathComparison = [System.StringComparison]::OrdinalIgnoreCase }
    if ([string]::Equals($outputFullPath, $sourcePath, $pathComparison)) {
        throw "The -OutputPath '$outputFullPath' is the audit result file itself. Pass a different path so the result is not overwritten."
    }
    # A path can still reach the result through a linked folder, a hard link or another alias that
    # text comparison cannot see. If the output already exists with the result's exact bytes,
    # treat it as the result itself and refuse.
    $sourceBytes = [System.IO.File]::ReadAllBytes($sourcePath)
    if ([System.IO.File]::Exists($outputFullPath) -and ([System.IO.FileInfo]::new($outputFullPath).Length -eq $sourceBytes.Length)) {
        $outputBytes = [System.IO.File]::ReadAllBytes($outputFullPath)
        if ([System.Linq.Enumerable]::SequenceEqual($outputBytes, $sourceBytes)) {
            throw "The -OutputPath '$outputFullPath' holds the same bytes as the audit result file, so it is the result or a copy of it. Pass a different path so the result is not overwritten."
        }
    }

    # The words for each Read-BaselineAuditResult operator; a row without one is equality.
    $formatRecommended = {
        param([pscustomobject]$Row)
        $value = [string]$Row.RecommendedValue
        $operator = '='
        if ($null -ne $Row.PSObject.Properties['Operator']) { $operator = [string]$Row.Operator }
        $shown = $value
        if ($operator -cne '=' -and $value -eq '') { $shown = '(empty)' }
        $text = switch -CaseSensitive ($operator) {
            '!=' { 'anything except {0}' -f $shown }
            '>=' { '{0} or more' -f $shown }
            '<=' { '{0} or less' -f $shown }
            '<=!0' { '{0} or less, but not 0' -f $shown }
            '=|0' { '{0}, or not set' -f $shown }
            'contains' { 'contains {0}' -f $shown }
            'notcontains' { 'does not contain {0}' -f $shown }
            default { $value }
        }
        [System.Net.WebUtility]::HtmlEncode($text)
    }

    $html = New-Object System.Text.StringBuilder
    $null = $html.AppendLine('<!DOCTYPE html>')
    $null = $html.AppendLine('<html lang="en">')
    $null = $html.AppendLine('<head>')
    $null = $html.AppendLine('<meta charset="utf-8">')
    $null = $html.AppendLine('<meta name="viewport" content="width=device-width, initial-scale=1">')
    $null = $html.AppendLine('<title>Baseline audit report</title>')
    $null = $html.AppendLine('<style>')
    $null = $html.AppendLine('body { font-family: Segoe UI, Arial, sans-serif; margin: 2rem; color: #1f2328; line-height: 1.45; }')
    $null = $html.AppendLine('h1 { font-size: 1.5rem; margin-bottom: 0.25rem; }')
    $null = $html.AppendLine('h2 { font-size: 1.15rem; margin-top: 2rem; }')
    $null = $html.AppendLine('table { border-collapse: collapse; margin: 0.75rem 0; }')
    $null = $html.AppendLine('th, td { border: 1px solid #d0d7de; padding: 0.35rem 0.55rem; text-align: left; vertical-align: top; }')
    $null = $html.AppendLine('th { background: #f6f8fa; font-weight: 600; }')
    $null = $html.AppendLine('table.meta th { width: 13rem; }')
    $null = $html.AppendLine('.columns { display: flex; flex-wrap: wrap; gap: 2rem; }')
    $null = $html.AppendLine('.passed { color: #1a7f37; }')
    $null = $html.AppendLine('.failed { color: #b42318; }')
    $null = $html.AppendLine('.notread { color: #9a6700; }')
    $null = $html.AppendLine('.manual { color: #57606a; }')
    $null = $html.AppendLine('.muted { color: #6e7781; }')
    $null = $html.AppendLine('.lede { margin-top: 0; color: #57606a; }')
    $null = $html.AppendLine('footer { margin-top: 2rem; color: #6e7781; font-size: 0.9rem; }')
    $null = $html.AppendLine('@media print { body { margin: 0.5rem; } }')
    $null = $html.AppendLine('</style>')
    $null = $html.AppendLine('</head>')
    $null = $html.AppendLine('<body>')
    $null = $html.AppendLine('<h1>Baseline audit report</h1>')
    $null = $html.AppendLine('<p class="lede">Read-only audit. No setting was changed.</p>')

    $null = $html.AppendLine('<section>')
    $null = $html.AppendLine('<h2>Audit</h2>')
    $null = $html.AppendLine('<table class="meta">')
    $metadata = @(
        @('Tool', ('{0} {1}' -f $summary.Tool, $summary.ToolVersion)),
        @('Benchmark', $summary.Benchmark),
        @('Benchmark version', $summary.BenchmarkVersion),
        @('Computer', $summary.ComputerName),
        @('Operating system', ('{0} ({1}, build {2})' -f $summary.OSCaption, $summary.OSVersion, $summary.OSBuild)),
        @('Started (UTC)', $summary.StartedUtc),
        @('Finished (UTC)', $summary.FinishedUtc),
        @('Result file', $sourceName)
    )
    foreach ($pair in $metadata) {
        $label = [System.Net.WebUtility]::HtmlEncode([string]$pair[0])
        $value = [System.Net.WebUtility]::HtmlEncode([string]$pair[1])
        $null = $html.AppendLine(('            <tr><th>{0}</th><td>{1}</td></tr>' -f $label, $value))
    }
    $null = $html.AppendLine('</table>')
    $null = $html.AppendLine('</section>')

    $null = $html.AppendLine('<section>')
    $null = $html.AppendLine('<h2>Summary</h2>')
    $null = $html.AppendLine(('<p>{0} settings were assessed.</p>' -f $summary.Total))
    $null = $html.AppendLine('<div class="columns">')
    $null = $html.AppendLine('<table>')
    $null = $html.AppendLine('<tr><th>Result</th><th>Count</th></tr>')
    foreach ($name in @('Passed', 'Failed', 'NotRead', 'Manual')) {
        $count = [int]$summary.ByResult.PSObject.Properties[$name].Value
        $null = $html.AppendLine(('            <tr><td class="{0}">{1}</td><td>{2}</td></tr>' -f $name.ToLowerInvariant(), $name, $count))
    }
    $null = $html.AppendLine('</table>')
    $null = $html.AppendLine('<table>')
    $null = $html.AppendLine('<tr><th>Severity</th><th>Count</th></tr>')
    foreach ($name in @('High', 'Medium', 'Low', 'Unknown')) {
        $count = [int]$summary.BySeverity.PSObject.Properties[$name].Value
        $null = $html.AppendLine(('            <tr><td>{0}</td><td>{1}</td></tr>' -f $name, $count))
    }
    $null = $html.AppendLine('</table>')
    $null = $html.AppendLine('</div>')
    $null = $html.AppendLine('</section>')

    $null = $html.AppendLine('<section>')
    $null = $html.AppendLine(('<h2>Failed settings ({0})</h2>' -f $summary.Failed.Count))
    if ($summary.Failed.Count -eq 0) {
        $null = $html.AppendLine('<p class="muted">No failed settings.</p>')
    } else {
        $null = $html.AppendLine('<table>')
        $null = $html.AppendLine('<tr><th>ID</th><th>Setting</th><th>Current value</th><th>Recommended value</th><th>Severity</th></tr>')
        foreach ($row in $summary.Failed) {
            $id = [System.Net.WebUtility]::HtmlEncode([string]$row.Id)
            $name = [System.Net.WebUtility]::HtmlEncode([string]$row.Name)
            $current = if ($null -eq $row.CurrentValue) {
                '<span class="muted">(not read)</span>'
            } elseif ([string]$row.CurrentValue -eq '') {
                '<span class="muted">(empty)</span>'
            } else {
                [System.Net.WebUtility]::HtmlEncode([string]$row.CurrentValue)
            }
            $recommended = & $formatRecommended $row
            $severity = [System.Net.WebUtility]::HtmlEncode([string]$row.Severity)
            $null = $html.AppendLine(('            <tr><td>{0}</td><td>{1}</td><td>{2}</td><td>{3}</td><td>{4}</td></tr>' -f $id, $name, $current, $recommended, $severity))
        }
        $null = $html.AppendLine('</table>')
    }
    $null = $html.AppendLine('</section>')

    $null = $html.AppendLine('<section>')
    $null = $html.AppendLine(('<h2>Not read ({0})</h2>' -f $summary.NotRead.Count))
    $null = $html.AppendLine('<p class="muted">These settings could not be read, so no result is claimed for them. A setting that the audit tool could not read is never reported as passed.</p>')
    if ($summary.NotRead.Count -eq 0) {
        $null = $html.AppendLine('<p class="muted">Every setting was read.</p>')
    } else {
        $null = $html.AppendLine('<table>')
        $null = $html.AppendLine('<tr><th>ID</th><th>Setting</th><th>Recommended value</th><th>Severity</th></tr>')
        foreach ($row in $summary.NotRead) {
            $id = [System.Net.WebUtility]::HtmlEncode([string]$row.Id)
            $name = [System.Net.WebUtility]::HtmlEncode([string]$row.Name)
            $recommended = & $formatRecommended $row
            $severity = [System.Net.WebUtility]::HtmlEncode([string]$row.Severity)
            $null = $html.AppendLine(('            <tr><td>{0}</td><td>{1}</td><td>{2}</td><td>{3}</td></tr>' -f $id, $name, $recommended, $severity))
        }
        $null = $html.AppendLine('</table>')
    }
    $null = $html.AppendLine('</section>')

    $null = $html.AppendLine('<section>')
    $null = $html.AppendLine(('<details><summary>All settings ({0})</summary>' -f $summary.Total))
    $null = $html.AppendLine('<table>')
    $null = $html.AppendLine('<tr><th>ID</th><th>Setting</th><th>Result</th><th>Severity</th><th>Current value</th></tr>')
    foreach ($row in @($document.Results)) {
        $id = [System.Net.WebUtility]::HtmlEncode([string]$row.Id)
        $name = [System.Net.WebUtility]::HtmlEncode([string]$row.Name)
        $resultText = [string]$row.Result
        $resultHtml = [System.Net.WebUtility]::HtmlEncode($resultText)
        $resultClass = switch ($resultText) {
            'Passed' { 'passed' }
            'Failed' { 'failed' }
            'NotRead' { 'notread' }
            'Manual' { 'manual' }
            default { 'muted' }
        }
        $current = if ($null -eq $row.CurrentValue) {
            '<span class="muted">(not read)</span>'
        } elseif ([string]$row.CurrentValue -eq '') {
            '<span class="muted">(empty)</span>'
        } else {
            [System.Net.WebUtility]::HtmlEncode([string]$row.CurrentValue)
        }
        $severity = [System.Net.WebUtility]::HtmlEncode([string]$row.Severity)
        $null = $html.AppendLine(('            <tr><td>{0}</td><td>{1}</td><td class="{2}">{3}</td><td>{4}</td><td>{5}</td></tr>' -f $id, $name, $resultClass, $resultHtml, $severity, $current))
    }
    $null = $html.AppendLine('</table>')
    $null = $html.AppendLine('</details>')
    $null = $html.AppendLine('</section>')

    $null = $html.AppendLine(('<footer>Generated by the BaselineAudit module from {0}. Read-only audit; no setting was changed.</footer>' -f [System.Net.WebUtility]::HtmlEncode($sourceName)))
    $null = $html.AppendLine('</body>')
    $null = $html.AppendLine('</html>')

    # Write a temp file and rename it over the output. A rename replaces the directory entry, so
    # an -OutputPath that is a hard link or symbolic link to the result never truncates the result.
    $tempPath = Join-Path -Path $parentFolder -ChildPath ('.{0}.{1}.tmp' -f [System.IO.Path]::GetFileName($outputFullPath), [guid]::NewGuid().ToString('N'))  # pattern-ok: fixed-temp-name GUID-unique, and kept beside the output so the rename stays on one volume
    try {
        [System.IO.File]::WriteAllText($tempPath, $html.ToString(), [System.Text.UTF8Encoding]::new($false))
        [System.IO.File]::Move($tempPath, $outputFullPath, $true)
    } finally {
        if ([System.IO.File]::Exists($tempPath)) { [System.IO.File]::Delete($tempPath) }
    }
    Get-Item -LiteralPath $outputFullPath
}
