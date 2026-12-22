# Search-WindowsIndex

<!-- Generated from the comment-based help in Scripts/General/Search-WindowsIndex.ps1. Edit the help there, not this page. -->

Defines the Search-WindowsIndex function, which finds files through the Windows Search index.

Script: [`Scripts/General/Search-WindowsIndex.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Search-WindowsIndex.ps1)

## Description

Defines Search-WindowsIndex and does nothing else: running the script without dot-sourcing it produces no output and leaves nothing defined. After the script is dot-sourced, Search-WindowsIndex -Pattern &lt;Pattern&gt; \[-Path &lt;Folder&gt;\] queries the Windows Search index (through the ADODB COM objects and the Search.CollatorDSO provider) and outputs the full path of each indexed file whose name matches the pattern under each folder. -Path accepts pipeline input by value and by property name (FullName or PSPath), so Get-ChildItem output can be piped in. See Get-Help Search-WindowsIndex -Full for its parameters. Read-only.

## Syntax

```powershell
Search-WindowsIndex.ps1 [<CommonParameters>]
```

## Inputs

System.String System.IO.FileInfo Folder paths, or objects with FullName or PSPath properties such as Get-ChildItem output.

## Examples

### Example 1

```powershell
. .\Search-WindowsIndex.ps1
Search-WindowsIndex -Pattern '*.pdf'
```

Dot-sources the script, then lists indexed PDF files under the current folder.

### Example 2

```powershell
. .\Search-WindowsIndex.ps1
Search-WindowsIndex -Path 'D:\Projects' -Pattern '*.ps1'
```

Lists indexed .ps1 files under D:\\Projects.

### Example 3

```powershell
. .\Search-WindowsIndex.ps1
'D:\Projects', 'D:\Archive' | Search-WindowsIndex -Pattern '*.ps1'
```

Lists indexed .ps1 files under both folders.

## Notes

Windows only. Requires the Windows Search service to be running, and only finds files in indexed locations. Uses the ADODB COM objects. No admin rights needed.
