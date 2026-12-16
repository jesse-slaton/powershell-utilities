# RemoveTableauDesktop

<!-- Generated from the comment-based help in Scripts/Application/RemoveTableauDesktop.ps1. Edit the help there, not this page. -->

Runs the Tableau Desktop uninstaller passed as the first argument, silently.

Script: [`Scripts/Application/RemoveTableauDesktop.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Application/RemoveTableauDesktop.ps1)

## Description

URL-decodes the first positional argument (the uninstaller path, optionally followed by ' /modify'), removes ' /modify' from it, and starts that file with the arguments '/uninstall /quiet' in a hidden window, waiting for it to finish.

Exit codes 0, 1605 and 3010 mean the uninstall succeeded; the script writes a success line. Any other exit code, or a start that failed before a process ran, writes an error and calls \$Host.SetShouldExit(1) so the host exits with code 1.

Supports -WhatIf and -Confirm: the whole uninstall is one confirmed operation.

## Syntax

```powershell
RemoveTableauDesktop.ps1 [-UninstallString] <string> [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -UninstallString

The uninstaller path, optionally followed by ' /modify'. Passed positionally, as in .\\RemoveTableauDesktop.ps1 '&lt;UninstallString&gt;'.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
.\RemoveTableauDesktop.ps1 '<UninstallString>'
```

Runs the given uninstaller with '/uninstall /quiet' after removing a trailing ' /modify'.

### Example 2

```powershell
.\RemoveTableauDesktop.ps1 -UninstallString '<UninstallString>' -WhatIf
```

Shows which uninstaller would run without starting it.

## Notes

Requires administrator rights. The argument must be only the uninstaller path, optionally followed by ' /modify'; any quotes or other arguments in it become part of the path passed to Start-Process.
