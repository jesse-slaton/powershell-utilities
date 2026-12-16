# Get-BaselineAuditSummary

<!-- Generated from the comment-based help in Modules/BaselineAudit/Public/Get-BaselineAuditSummary.ps1. Edit the help there, not this page. -->

Summarises one shared baseline audit result file: counts by result and severity, the failed settings and the settings that were not read.

Module: [BaselineAudit](index.md). Source: [`Modules/BaselineAudit/Public/Get-BaselineAuditSummary.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/BaselineAudit/Public/Get-BaselineAuditSummary.ps1)

## Description

Reads a saved baseline audit result through Read-BaselineAuditResult and returns one summary object. ByResult holds all four result values (Passed, Failed, NotRead, Manual) with a zero for a value the file does not use, so a table has stable columns. BySeverity counts every row, FailedBySeverity counts only failed rows, and the Failed and NotRead properties hold the matching rows from the contract unchanged.

## Syntax

```powershell
Get-BaselineAuditSummary [-Path] <string> [<CommonParameters>]
```

## Parameters

### -Path

Path of the baseline audit result JSON file.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Get-BaselineAuditSummary -Path C:\Audit\baseline-audit-HOST01.json
```

Returns the counts, the failed settings and the not-read settings of the saved result.

### Example 2

```powershell
$summary = Get-BaselineAuditSummary -Path ./result.json
"$($summary.ByResult.Failed) failed, $($summary.ByResult.NotRead) not read"
```

Prints the two headline counts for a saved result.

## Notes

Part of the BaselineAudit module. PowerShell 7.0 or later. No admin rights needed and no baseline tool is required or executed.
