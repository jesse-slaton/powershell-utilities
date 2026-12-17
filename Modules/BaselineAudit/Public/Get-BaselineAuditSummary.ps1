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
        Path of the baseline audit result JSON file. Accepts pipeline input, by value or by the
        FullName or PSPath property (for example Get-ChildItem output), and returns one summary
        per file.

    .EXAMPLE
        Get-BaselineAuditSummary -Path C:\Audit\baseline-audit-HOST01.json

        Returns the counts, the failed settings and the not-read settings of the saved result.

    .EXAMPLE
        $summary = Get-BaselineAuditSummary -Path ./result.json
        "$($summary.ByResult.Failed) failed, $($summary.ByResult.NotRead) not read"

        Prints the two headline counts for a saved result.

    .EXAMPLE
        Get-ChildItem -Path C:\Audit -Filter baseline-audit-*.json | Get-BaselineAuditSummary

        Returns one summary for each saved result in the folder.

    .INPUTS
        System.String. File paths, or objects with a FullName or PSPath property.

    .NOTES
        Part of the BaselineAudit module. PowerShell 7.0 or later. No admin rights needed and
        no baseline tool is required or executed.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/BaselineAudit/Get-BaselineAuditSummary/
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName', 'PSPath')]
        [string[]]$Path
    )

    process {
        foreach ($item in $Path) {
            $document = Read-BaselineAuditResult -Path $item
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

            # Read-BaselineAuditResult returns the timestamps as the validated contract strings.
            $startedText = [string]$document.StartedUtc
            $finishedText = [string]$document.FinishedUtc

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
    }
}
