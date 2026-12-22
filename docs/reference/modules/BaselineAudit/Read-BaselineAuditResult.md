# Read-BaselineAuditResult

<!-- Generated from the comment-based help in Modules/BaselineAudit/Public/Read-BaselineAuditResult.ps1. Edit the help there, not this page. -->

Reads one shared baseline audit result JSON file and validates it against schema version 1.

Module: [BaselineAudit](index.md). Source: [`Modules/BaselineAudit/Public/Read-BaselineAuditResult.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/BaselineAudit/Public/Read-BaselineAuditResult.ps1)

## Description

Reads the UTF-8 JSON file that the HardeningKitty and PowerSTIG audit scripts write and returns the document unchanged. The reader refuses an unknown SchemaVersion, a Result outside Passed, Failed, NotRead and Manual, a Severity outside High, Medium, Low and Unknown, an unknown Tool, and a missing required string. A CurrentValue of null is accepted: it means nothing was read. A byte order mark and CRLF line endings are tolerated, so a file copied through Windows tools still reads.

An empty RecommendedValue is valid: some user-right findings recommend that no account holds the right, and the finding list stores that as an empty value. The reader never invents a value and never turns a missing value into an empty one.

A row may carry an optional Operator: how the current value is compared with RecommendedValue. It must be one of \=, !\=, &lt;\=, &gt;\=, &lt;\=!0, \=\|0, contains or notcontains (the operators the HardeningKitty 0.9.4 CIS and Microsoft finding lists use). A row without one is compared for equality, so results saved before the field existed, and PowerSTIG results, still read.

## Syntax

```powershell
Read-BaselineAuditResult [-Path] <string[]> [<CommonParameters>]
```

## Parameters

### -Path

Path of the baseline audit result JSON file to read. Accepts pipeline input, by value or by the FullName or PSPath property (for example Get-ChildItem output), and reads each file in turn. A file that fails validation stops the command with a terminating error.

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
Read-BaselineAuditResult -Path C:\Audit\baseline-audit-HOST01.json
```

Reads and validates the saved result and returns the document.

### Example 2

```powershell
$document = Read-BaselineAuditResult -Path ./result.json
$document.Results | Where-Object { $_.Result -eq 'Failed' }
```

Returns the failed rows of a saved result without running the audit again.

### Example 3

```powershell
Get-ChildItem -Path C:\Audit -Filter baseline-audit-*.json | Read-BaselineAuditResult
```

Reads and validates every saved result in the folder and returns one document per file.

## Notes

Part of the BaselineAudit module. PowerShell 7.0 or later. No admin rights needed. The reader does not change the file and does not run any baseline tool.
