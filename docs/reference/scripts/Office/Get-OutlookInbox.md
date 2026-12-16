# Get-OutlookInbox

<!-- Generated from the comment-based help in Scripts/Office/Get-OutlookInbox.ps1. Edit the help there, not this page. -->

Defines Search-Office2016, which searches indexed Outlook items through Windows Search.

Script: [`Scripts/Office/Get-OutlookInbox.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Office/Get-OutlookInbox.ps1)

## Description

Running the script only defines the Search-Office2016 function; it searches nothing and writes no output. Dot-source the script, then call the function.

Search-Office2016 -Keyword &lt;text&gt; \[-Store &lt;store&gt;\] queries the Windows Search index through the Search.CollatorDSO OLE DB provider for items that CONTAIN the keyword in the given search store (default mapi16). It outputs objects with Store, DateReceived, Subject, FromAddress, FromName and Content (the indexed auto-summary). Read-only. See Get-Help Search-Office2016 -Full after dot-sourcing.

## Syntax

```powershell
Get-OutlookInbox.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
. .\Get-OutlookInbox.ps1
Search-Office2016 -Keyword 'invoice'
```

Searches the indexed Outlook mail of the current user for "invoice".

### Example 2

```powershell
. .\Get-OutlookInbox.ps1
Search-Office2016 -Keyword 'invoice' -Store 'mapi15' -Verbose
```

Searches the mapi15 store instead of the default and shows the query and the result count.

## Notes

Requires the Windows Search service with Outlook items indexed, run as the user whose mailbox is indexed. Uses System.Data.OleDb, which ships with PowerShell 7 on Windows. Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.
