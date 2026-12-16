# CreateSupportPath

<!-- Generated from the comment-based help in Scripts/General/CreateSupportPath.ps1. Edit the help there, not this page. -->

This PowerShell script creates a Logs directory under the Support directory and compresses it if it doesn't exist.

Script: [`Scripts/General/CreateSupportPath.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/CreateSupportPath.ps1)

## Description

The script defines a function named CreateLogsPath that creates the Logs directory and compresses it. It initializes variables within the function to reduce global scope pollution. Finally, it checks if the Support directory exists and if the Logs directory exists, and creates them if needed.

## Syntax

```powershell
CreateSupportPath.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
To run this script, open a PowerShell console and navigate to the directory containing the script.
Then run it by typing:
.\ScriptName.ps1
```

## Notes

Author: Jesse Slaton Date: 2023-04-20
