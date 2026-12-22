# Get-COMObject

<!-- Generated from the comment-based help in Scripts/General/Get-COMObject.ps1. Edit the help there, not this page. -->

Defines Get-ComObject and stores the list of registered COM ProgIDs in \$ComObjects.

Script: [`Scripts/General/Get-COMObject.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Get-COMObject.ps1)

## Description

Defines the Get-ComObject function, which reads HKLM:\\Software\\Classes and returns the ProgIDs (names of the form Word.Application) that have a CLSID subkey, either all of them (-ListAll) or those matching a -like wildcard (-Filter). The script then runs Get-ComObject -ListAll and assigns the result to \$ComObjects. It writes nothing to the output. Run normally, the function and \$ComObjects are discarded when the script ends, so dot-source it to use them. Read-only.

## Syntax

```powershell
Get-COMObject.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
. .\Get-COMObject.ps1
$ComObjects.Count
```

Dot-sources the script, then shows how many ProgIDs were found.

### Example 2

```powershell
. .\Get-COMObject.ps1
Get-ComObject -Filter 'WScript.*'
```

Dot-sources the script, then lists the ProgIDs that start with "WScript.".

## Notes

Windows only. No admin rights needed (HKLM:\\Software\\Classes is readable by all users). Works in PowerShell 7. Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.
