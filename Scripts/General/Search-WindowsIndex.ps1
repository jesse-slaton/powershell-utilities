<#
.SYNOPSIS
    Defines the Search-WindowsIndex function, which finds files through the Windows Search index.

.DESCRIPTION
    Defines Search-WindowsIndex and does nothing else: running the script without
    dot-sourcing it produces no output and leaves nothing defined. After the script is
    dot-sourced, Search-WindowsIndex -Pattern <Pattern> [-Path <Folder>] queries the
    Windows Search index (through the ADODB COM objects and the Search.CollatorDSO
    provider) and outputs the full path of each indexed file whose name matches the
    pattern under each folder. -Path accepts pipeline input by value and by property
    name (FullName or PSPath), so Get-ChildItem output can be piped in. See Get-Help
    Search-WindowsIndex -Full for its parameters. Read-only.

.INPUTS
    System.String
    System.IO.FileInfo
    Folder paths, or objects with FullName or PSPath properties such as Get-ChildItem output.

.EXAMPLE
    . .\Search-WindowsIndex.ps1
    Search-WindowsIndex -Pattern '*.pdf'

    Dot-sources the script, then lists indexed PDF files under the current folder.

.EXAMPLE
    . .\Search-WindowsIndex.ps1
    Search-WindowsIndex -Path 'D:\Projects' -Pattern '*.ps1'

    Lists indexed .ps1 files under D:\Projects.

.EXAMPLE
    . .\Search-WindowsIndex.ps1
    'D:\Projects', 'D:\Archive' | Search-WindowsIndex -Pattern '*.ps1'

    Lists indexed .ps1 files under both folders.

.NOTES
    Windows only. Requires the Windows Search service to be running, and only finds
    files in indexed locations. Uses the ADODB COM objects. No admin rights needed.
    Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/Search-WindowsIndex/
#>

#Requires -Version 7.0
[CmdletBinding()]
param ()

Set-StrictMode -Version 3.0

# The comment-based help above describes this script, not the function below.
function Search-WindowsIndex {
    <#
    .SYNOPSIS
        Searches the Windows Search index for files by name under a folder.

    .DESCRIPTION
        Opens an ADODB connection to the Windows Search provider (Search.CollatorDSO)
        and queries SYSTEMINDEX for items whose System.FileName matches Pattern and
        whose System.ItemPathDisplay is under Path. Outputs the full path of each
        match as a string. Only indexed locations return results. Accepts folders from the
        pipeline by value and by property name (FullName or PSPath). Read-only.

    .PARAMETER Path
        One or more folders to search under, including their subfolders. Defaults to the
        current location when omitted or empty. Accepts pipeline input by value and by
        property name; objects such as Get-ChildItem output bind through FullName or PSPath.

    .PARAMETER Pattern
        File name pattern. Each * is turned into the SQL LIKE wildcard %, so '*.log'
        matches names ending in .log. A single quote is doubled before the query is built,
        so a name such as o'brien stays inside the SQL string literal.

    .INPUTS
        System.String
        System.IO.FileInfo
        Folder paths, or objects with FullName or PSPath properties, such as Get-ChildItem output.

    .EXAMPLE
        Search-WindowsIndex -Pattern '*.pdf'

        Lists indexed PDF files under the current folder.

    .EXAMPLE
        Search-WindowsIndex -Path 'C:\Users\Public\Documents' -Pattern 'report*'

        Lists indexed files whose names start with "report" under that folder.

    .EXAMPLE
        'C:\Users\Public\Documents', 'C:\Users\Public\Downloads' | Search-WindowsIndex -Pattern '*.pdf'

        Lists indexed PDF files under both folders.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/Search-WindowsIndex/
    #>
    [CmdletBinding()]
    param (
        [Parameter(ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('FullName', 'PSPath')]
        [string[]]$Path,
        [Parameter(Mandatory = $true)]
        [string]$Pattern
    )
    begin {
        $con = New-Object -ComObject ADODB.Connection
        $con.Open("Provider=Search.CollatorDSO;Extended Properties='Application=Windows';")
    }
    process {
        $targetPaths = @($Path | Where-Object { $_ })
        if ($targetPaths.Count -eq 0) { $targetPaths = @([string]$PWD) }

        $likePattern = $Pattern -replace "\*", "%"
        # ADODB has no parameter binding for the Windows Search provider, so a single quote in a
        # value must be doubled to stay inside the SQL string literal.
        $likePattern = $likePattern.Replace("'", "''")

        foreach ($targetPath in $targetPaths) {
            # A PSPath, or $PWD on a network share, starts with the provider name, which the index
            # does not store. A drive root already ends in the separator added below.
            $likePath = ($targetPath -replace '^(Microsoft\.PowerShell\.Core\\)?FileSystem::', '').TrimEnd('\')
            # In a LIKE pattern [, % and _ are wildcards, and a folder name can contain all three.
            # Brackets around one of them make it literal.
            $likePath = ($likePath -replace '[\[%_]', '[$0]') + '\%'
            $likePath = $likePath.Replace("'", "''")

            $rs = New-Object -ComObject ADODB.Recordset
            $rs.Open("SELECT System.ItemPathDisplay FROM SYSTEMINDEX WHERE System.FileName LIKE '" + $likePattern + "' AND System.ItemPathDisplay LIKE '" + $likePath + "'" , $con)

            while (-not $rs.EOF) {
                $rs.Fields.Item("System.ItemPathDisplay").Value
                $rs.MoveNext()
            }
            $rs.Close()
        }
    }
    end {
        if ($null -ne $con) { $con.Close() }
    }
}
