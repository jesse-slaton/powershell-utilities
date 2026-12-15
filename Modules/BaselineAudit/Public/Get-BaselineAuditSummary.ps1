#Requires -Version 7.0

<#
.SYNOPSIS
    Summarises one shared baseline audit result file.
.DESCRIPTION
    This file defines Get-BaselineAuditSummary; the function body has the parameter help.
.EXAMPLE
    Get-BaselineAuditSummary -Path C:\Audit\baseline-audit-HOST01.json
.NOTES
    Part of the BaselineAudit module. PowerShell 7.0 or later. Read-only.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Get-BaselineAuditSummary {
    <#
    .SYNOPSIS
        Summarises one shared baseline audit result file: counts by result and severity, the failed settings and the settings that were not read.

    .DESCRIPTION
        Reads a saved baseline audit result through Read-BaselineAuditResult and returns one
        summary object. ByResult holds all four result values (Passed, Failed, NotRead, Manual)
        with a zero for a value the file does not use, so a table has stable columns. BySeverity
        counts every row, FailedBySeverity counts only failed rows, and the Failed and NotRead
        properties hold the matching rows from the contract unchanged.

    .PARAMETER Path
        Path of the baseline audit result JSON file.

    .EXAMPLE
        Get-BaselineAuditSummary -Path C:\Audit\baseline-audit-HOST01.json

        Returns the counts, the failed settings and the not-read settings of the saved result.

    .EXAMPLE
        $summary = Get-BaselineAuditSummary -Path ./result.json
        "$($summary.ByResult.Failed) failed, $($summary.ByResult.NotRead) not read"

        Prints the two headline counts for a saved result.

    .NOTES
        Part of the BaselineAudit module. PowerShell 7.0 or later. No admin rights needed and
        no baseline tool is required or executed.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $document = Read-BaselineAuditResult -Path $Path
    $rows = @($document.Results)

    $byResult = [ordered]@{
        Passed  = 0
        Failed  = 0
        NotRead = 0
        Manual  = 0
    }
    $bySeverity = [ordered]@{
        High    = 0
        Medium  = 0
        Low     = 0
        Unknown = 0
    }
    $failedBySeverity = [ordered]@{
        High    = 0
        Medium  = 0
        Low     = 0
        Unknown = 0
    }
    $failed = New-Object System.Collections.Generic.List[object]
    $notRead = New-Object System.Collections.Generic.List[object]

    foreach ($row in $rows) {
        $byResult[[string]$row.Result]++
        $bySeverity[[string]$row.Severity]++
        if ($row.Result -eq 'Failed') {
            $failedBySeverity[[string]$row.Severity]++
            $failed.Add($row)
        } elseif ($row.Result -eq 'NotRead') {
            $notRead.Add($row)
        }
    }

    $startedValue = $document.StartedUtc
    $startedText = if ($startedValue -is [datetime]) {
        $utcStarted = if ($startedValue.Kind -eq [System.DateTimeKind]::Local) { $startedValue.ToUniversalTime() } else { $startedValue }
        $utcStarted.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
    } else {
        [string]$startedValue
    }
    $finishedValue = $document.FinishedUtc
    $finishedText = if ($finishedValue -is [datetime]) {
        $utcFinished = if ($finishedValue.Kind -eq [System.DateTimeKind]::Local) { $finishedValue.ToUniversalTime() } else { $finishedValue }
        $utcFinished.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
    } else {
        [string]$finishedValue
    }

    [pscustomobject]@{
        SchemaVersion    = 1
        Tool             = [string]$document.Tool
        ToolVersion      = [string]$document.ToolVersion
        Benchmark        = [string]$document.Benchmark
        BenchmarkVersion = [string]$document.BenchmarkVersion
        ComputerName     = [string]$document.ComputerName
        OSCaption        = [string]$document.OSCaption
        OSVersion        = [string]$document.OSVersion
        OSBuild          = [int]$document.OSBuild
        StartedUtc       = $startedText
        FinishedUtc      = $finishedText
        Total            = $rows.Count
        ByResult         = [pscustomobject]$byResult
        BySeverity       = [pscustomobject]$bySeverity
        FailedBySeverity = [pscustomobject]$failedBySeverity
        Failed           = $failed.ToArray()
        NotRead          = $notRead.ToArray()
    }
}
