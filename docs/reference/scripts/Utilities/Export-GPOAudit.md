# Export-GPOAudit

<!-- Generated from the comment-based help in Scripts/Utilities/Export-GPOAudit.ps1. Edit the help there, not this page. -->

Exports an HTML report for every Group Policy Object in the domain.

Script: [`Scripts/Utilities/Export-GPOAudit.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Utilities/Export-GPOAudit.ps1)

## Description

Gets every GPO with Get-GPO -All and writes Get-GPOReport -ReportType HTML for each to &lt;OutputPath&gt;\\&lt;GPO display name&gt;.html. Produces no pipeline output.

Characters that are invalid in Windows file names (&lt; &gt; : " / \\ \| ? \* and control characters 0-31) are replaced with '\_', and a name that Windows reserves for a device, such as CON or LPT1, gets a '\_' prefix. A name too long for a Windows path is cut. When this changes a name, or when an earlier GPO already has the file name (compared without case), the GPO id is appended as ' \{&lt;gpo id&gt;\}' before .html. A report that fails is reported as a non-terminating error naming the GPO, and the remaining GPOs are still exported.

Supports -WhatIf and -Confirm: the whole export is one confirmed operation.

## Syntax

```powershell
Export-GPOAudit.ps1 [[-OutputPath] <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -OutputPath

Folder that receives the HTML reports. Must already exist. When blank, the machine SUPPORT\_PATH variable is used, else the user's temp folder (the machine TEMP when running as SYSTEM).

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
.\Export-GPOAudit.ps1
```

Writes one HTML report per GPO to the machine SUPPORT\_PATH folder, or the temp folder when that variable is not set.

### Example 2

```powershell
.\Export-GPOAudit.ps1 -OutputPath 'D:\Reports\GPO'
```

Writes one HTML report per GPO to D:\\Reports\\GPO.

## Notes

Requires the GroupPolicy module (RSAT Group Policy Management Tools), a domain-joined computer, and read access to the domain's GPOs. The output folder must exist.
