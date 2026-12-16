# CreateSupportPath

<!-- Generated from the comment-based help in Scripts/General/CreateSupportPath.ps1. Edit the help there, not this page. -->

Creates the support folder and its compressed logs folder and publishes both as machine environment variables.

Script: [`Scripts/General/CreateSupportPath.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/CreateSupportPath.ps1)

## Description

Creates the support folder and the logs folder, compresses the logs folder with NTFS compression, and sets two machine-scope environment variables: SUPPORT\_PATH (the support folder) and SUPPORT\_LOGS\_PATH (the logs folder). Other scripts read them with Resolve-SupportPath (Modules/SupportPath) instead of hardcoding an output folder.

Support folder: -Path, else the existing machine SUPPORT\_PATH, else %ProgramData%\\Support (normally C:\\ProgramData\\Support).

Logs folder: -LogsPath, else the existing machine SUPPORT\_LOGS\_PATH when neither -Path nor -LogsPath is given, else Logs under the support folder. So running the script again with no arguments keeps the location it set earlier. Running it with -Path alone puts the logs folder back at &lt;Path&gt;\\Logs; an old custom logs folder is neither moved nor deleted.

Relative paths are resolved against the current location. A path that is not a file system path, is blank, or names an existing file is refused. A folder that already exists is kept and its contents are not touched. The logs folder is compressed even when it already exists, unless it is already compressed.

Setting machine variables needs an elevated session. The script checks that before it changes anything and stops with an error when the session is not elevated, so it never leaves the folders half set up. The variables are written only after both folders are ready; if the second write fails, the first is put back.

Programs that are already running keep the environment they started with. A long-running service such as the Tanium client sees the new variables after it restarts.

## Syntax

```powershell
CreateSupportPath.ps1 [[-Path] <string>] [[-LogsPath] <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -Path

The support folder. Defaults to the existing machine SUPPORT\_PATH, else %ProgramData%\\Support.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### -LogsPath

The logs folder. Defaults to the existing machine SUPPORT\_LOGS\_PATH when -Path is also omitted, else Logs under the support folder.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
.\CreateSupportPath.ps1
```

Sets up %ProgramData%\\Support (or the folder the machine SUPPORT\_PATH already names) and its Logs folder, and publishes both variables. Run it from an elevated console.

### Example 2

```powershell
.\CreateSupportPath.ps1 -Path D:\Support -LogsPath D:\SupportLogs
```

Uses D:\\Support and D:\\SupportLogs and sets SUPPORT\_PATH and SUPPORT\_LOGS\_PATH to them.

### Example 3

```powershell
.\CreateSupportPath.ps1 -Path D:\Support -WhatIf
```

Shows what would be created, compressed and set without changing anything.

## Notes

Author: Jesse Slaton Date: 2023-04-20

Windows only, and the logs folder must be on an NTFS volume. The contract for the two variables and the temp folder fallback is in STANDARDS.md ("Output folders").
