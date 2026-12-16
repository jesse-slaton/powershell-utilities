# DSQuery Shortcut

<!-- Generated from the comment-based help in Scripts/General/DSQuery Shortcut.ps1. Edit the help there, not this page. -->

Creates "Manage Distribution Lists" shortcuts that open the Active Directory Find dialog.

Script: [`Scripts/General/DSQuery Shortcut.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/DSQuery%20Shortcut.ps1)

## Description

Deletes any existing "Manage Distribution Lists.lnk" and "DSQuery.lnk" from the Public desktop (\$env:PUBLIC\\Desktop) and the all-users Start Menu (\$env:ProgramData\\Microsoft\\Windows\\Start Menu\\Programs), then creates "Manage Distribution Lists.lnk" in both places. Each shortcut runs %SYSTEMROOT%\\System32\\rundll32.exe with the arguments "dsquery,OpenQueryWindow" (the Find Users, Contacts, and Groups dialog) and uses icon 74 of c:\\windows\\system32\\imageres.dll. The name, target, arguments and icon are the defaults of the parameters of Install-DistributionListShortcut, the function that does the work. If saving a shortcut fails, the error record is written to the output; otherwise the script produces no output.

## Syntax

```powershell
DSQuery Shortcut.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
& '.\DSQuery Shortcut.ps1'
```

Replaces the old DSQuery shortcuts with "Manage Distribution Lists" shortcuts for all users.

## Notes

Requires administrator rights (writes to the Public desktop and the all-users Start Menu). The dialog is only useful on a domain-joined computer. Uses the WScript.Shell COM object, so Windows only. The shortcut dependency is the Windows Script Host COM object model (WScript.Shell), not the VBScript engine; verified with the VBScript feature removed on Windows Server 2025, build 26100.33828.
