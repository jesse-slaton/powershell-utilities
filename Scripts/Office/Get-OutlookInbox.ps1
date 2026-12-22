#Requires -Version 7.0

<#
.SYNOPSIS
    Defines Search-Office2016, which searches indexed Outlook items through Windows Search.

.DESCRIPTION
    Running the script only defines the Search-Office2016 function; it searches nothing
    and writes no output. Dot-source the script, then call the function.

    Search-Office2016 -Keyword <text> [-Store <store>] queries the Windows Search index
    through the Search.CollatorDSO OLE DB provider for items that CONTAIN the keyword in
    the given search store (default mapi16). It
    outputs objects with Store, DateReceived, Subject, FromAddress, FromName and Content
    (the indexed auto-summary). Read-only. See Get-Help Search-Office2016 -Full after
    dot-sourcing.

.EXAMPLE
    . .\Get-OutlookInbox.ps1
    Search-Office2016 -Keyword 'invoice'

    Searches the indexed Outlook mail of the current user for "invoice".

.EXAMPLE
    . .\Get-OutlookInbox.ps1
    Search-Office2016 -Keyword 'invoice' -Store 'mapi15' -Verbose

    Searches the mapi15 store instead of the default and shows the query and the
    result count.

.NOTES
    Requires the Windows Search service with Outlook items indexed, run as the user whose
    mailbox is indexed. Uses System.Data.OleDb, which ships with PowerShell 7 on Windows.
    Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Office/Get-OutlookInbox/
#>

[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

# The comment-based help above describes this script, not the functions below.
function Invoke-WindowsSearchQuery {
    <#
    .SYNOPSIS
        Runs a Windows Search SQL query through the Search.CollatorDSO OLE DB provider.
    .PARAMETER Query
        Windows Search SQL query to run.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Office/Get-OutlookInbox/
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Query
    )

    $provider = 'provider=Search.CollatorDSO.1;Extended Properties="Application=Windows"'

    $adapter = [System.Data.OleDb.OleDbDataAdapter]::new($Query, $provider)
    $dataSet = [System.Data.DataSet]::new()

    $count = $adapter.Fill($dataSet)
    Write-Verbose "Found $count results"

    if ($count -gt 0) {
        $dataSet.Tables[0].Rows
    }
}

function Search-Office2016 {
    <#
    .SYNOPSIS
        Searches indexed Outlook items through the Windows Search index.

    .DESCRIPTION
        Builds a Windows Search SQL query for items in the given search store that CONTAIN the
        keyword, runs it through the Search.CollatorDSO OLE DB provider, and outputs objects
        with Store, DateReceived, Subject, FromAddress, FromName and Content (the indexed
        auto-summary). Single quotes in the keyword and store are doubled so the query stays
        intact. Read-only.

    .PARAMETER Keyword
        Text to search for, used in a CONTAINS('<Keyword>') condition. Required.

    .PARAMETER Store
        Windows Search store to search (System.Search.Store). Defaults to mapi16.

    .EXAMPLE
        Search-Office2016 -Keyword 'invoice'

        Searches the indexed Outlook mail of the current user for "invoice".

    .EXAMPLE
        Search-Office2016 -Keyword 'invoice' -Store 'mapi15' -Verbose

        Searches the mapi15 store instead of the default and shows the query and the
        result count.

    .NOTES
        Requires the Windows Search service with Outlook items indexed. Uses
        System.Data.OleDb, which ships with PowerShell 7 on Windows.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Office/Get-OutlookInbox/
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Keyword,
        # Change this according to your Outlook version
        [string] $Store = 'mapi16'
    )

    $escapedKeyword = $Keyword.Replace("'", "''")
    $escapedStore = $Store.Replace("'", "''")
    $query = "SELECT System.Search.Store, System.Message.DateReceived, System.ItemName, System.Message.FromAddress, System.Message.FromName, System.Search.AutoSummary FROM SystemIndex WHERE CONTAINS('$escapedKeyword') AND System.Search.Store = '$escapedStore'"
    Write-Verbose "Searching using query: $query"

    Invoke-WindowsSearchQuery -Query $query | Select-Object @{
        Name = 'Store'
        Expression = { $_.'System.Search.Store' }
    },
    @{
        Name = 'DateReceived'
        Expression = { $_.'System.Message.DateReceived' }
    },
    @{
        Name = 'Subject'
        Expression = { $_.'System.ItemName' }
    },
    @{
        Name = 'FromAddress'
        Expression = { [string]$_.'System.Message.FromAddress' }
    },
    @{
        Name = 'FromName'
        Expression = { [string]$_.'System.Message.FromName' }
    },
    @{
        Name = 'Content'
        Expression = { $_.'System.Search.Autosummary' }
    }
}
