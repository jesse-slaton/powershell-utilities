# Search-WindowsIndex

<!-- Generated from the comment-based help in Scripts/General/Search-WindowsIndex.ps1. Edit the help there, not this page. -->

Defines the Search-WindowsIndex function, which finds files through the Windows Search index.

Script: [`Scripts/General/Search-WindowsIndex.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Search-WindowsIndex.ps1)

## Description

Defines Search-WindowsIndex and does nothing else: running the script without dot-sourcing it produces no output and leaves nothing defined. After the script is dot-sourced, Search-WindowsIndex -Pattern &lt;Pattern&gt; \[-Path &lt;Folder&gt;\] queries the Windows Search index (through the ADODB COM objects and the Search.CollatorDSO provider) and outputs the full path of each indexed file whose name matches the pattern under that folder. See Get-Help Search-WindowsIndex -Full for its parameters. Read-only.

## Syntax

```powershell
Search-WindowsIndex.ps1
```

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

## Notes

Windows only. Requires the Windows Search service to be running, and only finds files in indexed locations. Uses the ADODB COM objects. No admin rights needed.

## Function Search-WindowsIndex

Searches the Windows Search index for files by name under a folder.

### Description (Search-WindowsIndex)

Opens an ADODB connection to the Windows Search provider (Search.CollatorDSO) and queries SYSTEMINDEX for items whose System.FileName matches Pattern and whose System.ItemPathDisplay is under Path. Outputs the full path of each match as a string. Only indexed locations return results. Read-only.

### Syntax (Search-WindowsIndex)

```powershell
Search-WindowsIndex [[-Path] <string>] [-Pattern] <string> [<CommonParameters>]
```

### Parameters (Search-WindowsIndex)

#### -Path (Search-WindowsIndex)

Folder to search under, including its subfolders. Defaults to the current location when omitted or empty. Accepts pipeline input, but only the last piped value is used because the function has no process block.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: ByValue

#### -Pattern (Search-WindowsIndex)

File name pattern. Each \* is turned into the SQL LIKE wildcard %, so '\*.log' matches names ending in .log. A single quote is doubled before the query is built, so a name such as o'brien stays inside the SQL string literal.

- Type: `string`
- Mandatory: Yes
- Position: 1
- Default value: None
- Pipeline input: No

### Examples (Search-WindowsIndex)

#### Example 1 (Search-WindowsIndex)

```powershell
Search-WindowsIndex -Pattern '*.pdf'
```

Lists indexed PDF files under the current folder.

#### Example 2 (Search-WindowsIndex)

```powershell
Search-WindowsIndex -Path 'C:\Users\Public\Documents' -Pattern 'report*'
```

Lists indexed files whose names start with "report" under that folder.
