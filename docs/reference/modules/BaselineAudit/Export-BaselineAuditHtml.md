# Export-BaselineAuditHtml

<!-- Generated from the comment-based help in Modules/BaselineAudit/Public/Export-BaselineAuditHtml.ps1. Edit the help there, not this page. -->

Writes a self-contained HTML report for one shared baseline audit result file.

Module: [BaselineAudit](index.md). Source: [`Modules/BaselineAudit/Public/Export-BaselineAuditHtml.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/BaselineAudit/Public/Export-BaselineAuditHtml.ps1)

## Description

Reads a saved baseline audit result and writes one HTML file that opens in any browser without a network connection, a script, a style sheet or an image. The report shows the audit metadata (tool, tool version, benchmark, benchmark version, computer, operating system, start and finish time), a summary with counts by result and by severity, the failed settings, the settings that could not be read, and every setting in a collapsible table. Every value is HTML encoded, so a setting name or a registry value cannot inject markup. A recommended value is shown with its comparison operator in words, so a rule such as "the account is not named Administrator" reads "anything except Administrator" instead of "Administrator". A row with no Operator is shown as the value alone.

The output is deterministic: the same input file and source name produce the same bytes, so two runs can be compared. Viewing a saved result needs neither HardeningKitty nor PowerSTIG. Read-only: the source file is not changed.

## Syntax

```powershell
Export-BaselineAuditHtml [-Path] <string> [-OutputPath] <string> [<CommonParameters>]
```

## Parameters

### -Path

Path of the baseline audit result JSON file to render.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

### -OutputPath

Path of the HTML file to write. The parent folder must already exist, and it must not be the -Path file.

- Type: `string`
- Mandatory: Yes
- Position: 1
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Export-BaselineAuditHtml -Path C:\Audit\baseline-audit-HOST01.json -OutputPath C:\Audit\baseline-audit-HOST01.html
```

Writes the HTML report beside the saved JSON result.

### Example 2

```powershell
Export-BaselineAuditHtml -Path ./result.json -OutputPath ./result.html
```

Renders a saved result later, without running the audit again.

## Notes

Part of the BaselineAudit module. PowerShell 7.0 or later is required by the manifest, so a saved result is viewed with PowerShell 7. No admin rights, no baseline tool installation and no Windows are needed. The function writes only the HTML file.
