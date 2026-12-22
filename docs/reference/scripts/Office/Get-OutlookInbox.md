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

## Function Invoke-WindowsSearchQuery

Runs a Windows Search SQL query through the Search.CollatorDSO OLE DB provider.

### Syntax (Invoke-WindowsSearchQuery)

```powershell
Invoke-WindowsSearchQuery [-Query] <string> [<CommonParameters>]
```

### Parameters (Invoke-WindowsSearchQuery)

#### -Query (Invoke-WindowsSearchQuery)

Windows Search SQL query to run.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

## Function Search-Office2016

Searches indexed Outlook items through the Windows Search index.

### Description (Search-Office2016)

Builds a Windows Search SQL query for items in the given search store that CONTAIN the keyword, runs it through the Search.CollatorDSO OLE DB provider, and outputs objects with Store, DateReceived, Subject, FromAddress, FromName and Content (the indexed auto-summary). Single quotes in the keyword and store are doubled so the query stays intact. Read-only.

### Syntax (Search-Office2016)

```powershell
Search-Office2016 [-Keyword] <string> [[-Store] <string>] [<CommonParameters>]
```

### Parameters (Search-Office2016)

#### -Keyword (Search-Office2016)

Text to search for, used in a CONTAINS('&lt;Keyword&gt;') condition. Required.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

#### -Store (Search-Office2016)

Windows Search store to search (System.Search.Store). Defaults to mapi16.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: `'mapi16'`
- Pipeline input: No

### Examples (Search-Office2016)

#### Example 1 (Search-Office2016)

```powershell
Search-Office2016 -Keyword 'invoice'
```

Searches the indexed Outlook mail of the current user for "invoice".

#### Example 2 (Search-Office2016)

```powershell
Search-Office2016 -Keyword 'invoice' -Store 'mapi15' -Verbose
```

Searches the mapi15 store instead of the default and shows the query and the result count.

### Notes (Search-Office2016)

Requires the Windows Search service with Outlook items indexed. Uses System.Data.OleDb, which ships with PowerShell 7 on Windows.
