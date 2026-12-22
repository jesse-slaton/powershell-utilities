# Get-PowerShellType

<!-- Generated from the comment-based help in Scripts/Office/Get-PowerShellType.ps1. Edit the help there, not this page. -->

Defines Get-PowerShellType, which reports the PowerShell edition and platform in use.

Script: [`Scripts/Office/Get-PowerShellType.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Office/Get-PowerShellType.ps1)

## Description

Running the script only defines the Get-PowerShellType function; it writes no output. Dot-source the script, then call the function. The script requires PowerShell 7.0.

```text
Get-PowerShellType reads $PSVersionTable and outputs one string:
- CoreLinux, CoreMacOS or CoreWindows when PSEdition is Core, based on $IsLinux,
  $IsMacOS and $IsWindows
- DesktopWindows when PSEdition is Desktop
With -Verbose it also writes the edition, version and OS. When no case matches
(for example an unknown or absent PSEdition), it outputs nothing. Read-only.
```

## Syntax

```powershell
Get-PowerShellType.ps1
```

## Examples

### Example 1

```powershell
. .\Get-PowerShellType.ps1
Get-PowerShellType
```

CoreWindows

### Example 2

```powershell
. .\Get-PowerShellType.ps1
Get-PowerShellType -Verbose
```

Also writes the edition, version and OS as a verbose message.

## Notes

Requires PowerShell 7.0.

## Function Get-PowerShellType

Reports the PowerShell edition and platform in use.

### Description (Get-PowerShellType)

Reads \$PSVersionTable and outputs DesktopWindows when PSEdition is Desktop, or CoreLinux, CoreMacOS or CoreWindows when PSEdition is Core (based on \$IsLinux, \$IsMacOS and \$IsWindows). Outputs nothing when no case matches, for example an unknown or absent PSEdition. With -Verbose it also writes the edition, version and OS. Requires PowerShell 7.0.

### Syntax (Get-PowerShellType)

```powershell
Get-PowerShellType [<CommonParameters>]
```

### Examples (Get-PowerShellType)

#### Example 1 (Get-PowerShellType)

```powershell
Get-PowerShellType
```

CoreWindows

#### Example 2 (Get-PowerShellType)

```powershell
Get-PowerShellType -Verbose
```

Also writes the edition, version and OS as a verbose message.

### Notes (Get-PowerShellType)

Requires PowerShell 7.0.
