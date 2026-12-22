<#
.SYNOPSIS
    Defines the Read-XmlFile function, which loads a file as an [xml] document.

.DESCRIPTION
    Running this script only defines the Read-XmlFile function; nothing is read and
    nothing is output. Dot-source it to use the function.

    Read-XmlFile -Path reads each file with Get-Content, casts it to [xml], and outputs
    the XmlDocument. It writes a warning instead when a file does not exist or is not
    valid XML. Accepts paths from the pipeline by value or property name (FullName or
    PSPath), so Get-ChildItem output can be piped in. Read-only.

.INPUTS
    System.String
    System.IO.FileInfo
    Paths, or objects with FullName or PSPath properties such as Get-ChildItem output.

.EXAMPLE
    . .\Read-XmlFile.ps1
    $config = Read-XmlFile -Path 'C:\Temp\settings.xml'

    Defines the function, then loads settings.xml into $config.

.EXAMPLE
    . .\Read-XmlFile.ps1
    Get-ChildItem -Path 'C:\Temp\*.xml' | Read-XmlFile

    Defines the function, then outputs one XmlDocument for each XML file in C:\Temp.

.NOTES
    Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/FileSystem/Read-XmlFile/
#>

#Requires -Version 7.0
[CmdletBinding()]
param ()

Set-StrictMode -Version 3.0

# The comment-based help above describes this script, not the function below.
function Read-XmlFile {
    <#
    .SYNOPSIS
        Loads a file as an [xml] document.

    .DESCRIPTION
        If Path exists, reads it with Get-Content, casts the content to [xml], and
        outputs the XmlDocument. Writes the warning "<Path> is not a valid XML file."
        if the cast fails, or "<Path> not found" if the path does not exist. Accepts paths
        from the pipeline by value and by property name (FullName or PSPath), so
        Get-ChildItem output can be piped in. Read-only.

    .PARAMETER Path
        One or more paths of XML files to read. Not mandatory, but an empty value makes
        Test-Path fail with a parameter binding error. Accepts pipeline input by value and
        by property name; objects such as Get-ChildItem output bind through FullName or
        PSPath.

    .INPUTS
        System.String
        System.IO.FileInfo
        Paths, or objects with FullName or PSPath properties, such as Get-ChildItem output.

    .EXAMPLE
        Read-XmlFile -Path 'C:\Temp\settings.xml'

        Outputs the XmlDocument for settings.xml.

    .EXAMPLE
        Get-ChildItem -Path 'C:\Temp\*.xml' | Read-XmlFile

        Outputs one XmlDocument for each XML file piped from Get-ChildItem.

    .EXAMPLE
        (Read-XmlFile -Path 'C:\Temp\settings.xml' -Verbose).DocumentElement.Name

        Writes "Found file at C:\Temp\settings.xml" as verbose output, then the name of
        the root element.

    .NOTES
        None.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/FileSystem/Read-XmlFile/
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('FullName', 'PSPath')]
        [string[]]$Path
    )
    process {
        foreach ($itemPath in $Path) {
            if (Test-Path -LiteralPath $itemPath) {
                Write-Verbose "Found file at $itemPath"
                try {
                    [xml]$xmlFile = Get-Content -LiteralPath $itemPath -ErrorAction Stop
                    $xmlFile
                } catch {
                    Write-Warning "$itemPath is not a valid XML file."
                }
            } else {
                Write-Warning "$itemPath not found"
            }
        }
    }
}
