# Get-BaselineAuditSummary

<!-- Generated from the comment-based help in Modules/BaselineAudit/Public/Get-BaselineAuditSummary.ps1. Edit the help there, not this page. -->

Summarises one shared baseline audit result file: counts by result and severity, the failed settings and the settings that were not read.

Module: [BaselineAudit](index.md). Source: [`Modules/BaselineAudit/Public/Get-BaselineAuditSummary.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/BaselineAudit/Public/Get-BaselineAuditSummary.ps1)

## Description

Reads a saved baseline audit result through Read-BaselineAuditResult and returns one summary object. ByResult holds all four result values (Passed, Failed, NotRead, Manual) with a zero for a value the file does not use, so a table has stable columns. BySeverity counts every row, FailedBySeverity counts only failed rows, and the Failed and NotRead properties hold the matching rows from the contract unchanged.

## Syntax

```powershell
Get-BaselineAuditSummary [-Path] <string[]> [<CommonParameters>]
```

## Parameters

### -Path

Path of the baseline audit result JSON file. Accepts pipeline input, by value or by the FullName or PSPath property (for example Get-ChildItem output), and returns one summary per file.

- Type: `string[]`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `FullName`, `PSPath`

## Inputs

System.String. File paths, or objects with a FullName or PSPath property.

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

### Example 3

```powershell
Get-ChildItem -Path C:\Audit -Filter baseline-audit-*.json | Get-BaselineAuditSummary
```

Returns one summary for each saved result in the folder.

## Notes

Part of the BaselineAudit module. PowerShell 7.0 or later. No admin rights needed and no baseline tool is required or executed.
