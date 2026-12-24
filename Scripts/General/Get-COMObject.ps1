<#
.SYNOPSIS
    Lists the COM ProgIDs registered on the computer.

.DESCRIPTION
    Defines the Get-ComObject function, which reads HKLM:\Software\Classes and returns
    the ProgIDs (names of the form Word.Application) that have a CLSID subkey, either
    all of them (-ListAll) or those matching a -like wildcard (-Filter). The script then
    runs Get-ComObject -ListAll.

    A normal run writes every ProgID to the pipeline, as strings. A dot-sourced run writes
    nothing: it defines Get-ComObject in the session and puts the ProgIDs in the array
    $comObjects. Read-only.

.EXAMPLE
    .\Get-COMObject.ps1 | Where-Object { $_ -like 'Excel.*' }

    Runs the script and keeps the ProgIDs that start with "Excel.".

.EXAMPLE
    . .\Get-COMObject.ps1
    $comObjects.Count

    Dot-sources the script, then shows how many ProgIDs were found.

.EXAMPLE
    . .\Get-COMObject.ps1
    Get-ComObject -Filter 'WScript.*'

    Dot-sources the script, then lists the ProgIDs that start with "WScript.".

.NOTES
    Windows only. No admin rights needed (HKLM:\Software\Classes is readable by all
    users). Works in PowerShell 7. Dot-sourcing the script sets strict mode -Version 3.0
    in the caller's session.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/Get-COMObject/
#>

#Requires -Version 7.0
[CmdletBinding()]
param ()

Set-StrictMode -Version 3.0

# The comment-based help above describes this script, not the function below.
function Get-ComObject {

    <#
    .SYNOPSIS
        Lists COM ProgIDs registered under HKLM:\Software\Classes.

    .DESCRIPTION
        Returns the names of keys under HKLM:\Software\Classes that look like a ProgID
        (two word-character parts joined by a dot, such as Word.Application) and have a
        CLSID subkey. Version-suffixed ProgIDs with more than one dot are not included.
        Outputs strings. Read-only.

    .PARAMETER Filter
        Wildcard pattern (matched with -like) that the ProgID must match, for example
        'Excel.*'. A pattern without wildcards must match the whole ProgID.

    .PARAMETER ListAll
        Returns every ProgID found, without filtering.

    .EXAMPLE
        Get-ComObject -ListAll

        Lists every matching ProgID on the computer.

    .EXAMPLE
        Get-ComObject -Filter 'Shell.*'

        Lists ProgIDs that start with "Shell.".
    #>
    param(
        [Parameter(Mandatory = $true,
            ParameterSetName = 'FilterByName')]
        [string]$Filter,

        [Parameter(Mandatory = $true,
            ParameterSetName = 'ListAllComObjects')]
        [switch]$ListAll
    )

    # A missing or unreadable Classes key leaves the list empty; there is nothing to list.
    $listOfObjects = Get-ChildItem HKLM:\Software\Classes -ErrorAction SilentlyContinue | Where-Object {
        $_.PSChildName -match '^\w+\.\w+$' -and (Test-Path -LiteralPath "$($_.PSPath)\CLSID")
    } | Select-Object -ExpandProperty PSChildName

    if ($Filter) {
        $listOfObjects | Where-Object { $_ -like $Filter }
    } else {
        $listOfObjects
    }
}

$comObjects = @(Get-ComObject -ListAll)

# A dot-sourced run keeps the list in the session and writes nothing.
if ($MyInvocation.InvocationName -ne '.') {
    $comObjects
}
