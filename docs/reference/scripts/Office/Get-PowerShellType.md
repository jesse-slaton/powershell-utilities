# Get-PowerShellType

<!-- Generated from the comment-based help in Scripts/Office/Get-PowerShellType.ps1. Edit the help there, not this page. -->

Defines Get-PowerShellType, which reports the PowerShell edition and platform in use.

Script: [`Scripts/Office/Get-PowerShellType.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Office/Get-PowerShellType.ps1)

## Description

Running the script only defines the Get-PowerShellType function; it writes no output. Dot-source the script, then call the function.

```text
Get-PowerShellType reads $PSVersionTable and outputs one string:
- DesktopWindows for PowerShell 2.0, 3.0 or 4.0, or when PSEdition is Desktop
- CoreLinux, CoreMacOS or CoreWindows when PSEdition is Core, based on $IsLinux,
  $IsMacOS and $IsWindows
With -Verbose it also writes the edition, version and OS. When none of these cases
match (for example PowerShell 5.0, whose $PSVersionTable has no PSEdition), it
outputs nothing. Read-only.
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

DesktopWindows

### Example 2

```powershell
. .\Get-PowerShellType.ps1
Get-PowerShellType -Verbose
```

Also writes the edition, version and OS as a verbose message.

## Notes

None.

## Function Get-PowerShellType

Reports the PowerShell edition and platform in use.

### Description (Get-PowerShellType)

Reads \$PSVersionTable and outputs DesktopWindows (PowerShell 2.0, 3.0, 4.0, or PSEdition Desktop), or CoreLinux, CoreMacOS or CoreWindows (PSEdition Core, based on \$IsLinux, \$IsMacOS and \$IsWindows). Outputs nothing when no case matches, for example on PowerShell 5.0. With -Verbose it also writes the edition, version and OS.

### Syntax (Get-PowerShellType)

```powershell
Get-PowerShellType [<CommonParameters>]
```

### Examples (Get-PowerShellType)

#### Example 1 (Get-PowerShellType)

```powershell
Get-PowerShellType
```

DesktopWindows

#### Example 2 (Get-PowerShellType)

```powershell
Get-PowerShellType -Verbose
```

Also writes the edition, version and OS as a verbose message.

### Notes (Get-PowerShellType)

None.
