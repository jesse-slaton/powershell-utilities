<#
.SYNOPSIS
    Tests whether a file contains valid XML content.

.DESCRIPTION
    A function library: dot-source Read-XmlFile.ps1 and then this script to load the
    Read-XmlFile and Test-XmlFile functions. This function validates that a file contains
    well-formed XML by using the Read-XmlFile function to parse its contents. Returns $true
    if the file is valid XML, $false otherwise. Supports pipeline input by value and by
    property name (FullName or PSPath) for processing multiple files at once.

.INPUTS
    System.String
    System.IO.FileInfo
    Paths, or objects with FullName or PSPath properties, such as Get-ChildItem output.

.EXAMPLE
    . .\Read-XmlFile.ps1
    . .\Test-XmlFile.ps1
    Test-XmlFile -Path "C:\config.xml"

    Loads the XML function library, then tests config.xml.
.EXAMPLE
    Test-XmlFile -Path "C:\config.xml"

    Tests if config.xml contains valid XML content.

.EXAMPLE
    Get-ChildItem "C:\configs\*.xml" | Test-XmlFile

    Tests all XML files in the configs directory using pipeline input.

.EXAMPLE
    'C:\configs\a.xml', 'C:\configs\b.xml' | Test-XmlFile

    Tests two XML files piped as direct path strings.

.EXAMPLE
    Test-XmlFile -Path "C:\data\settings.xml" -Verbose

    Tests the file with verbose output showing validation details.

.NOTES
    Author: System Administrator
    Purpose: XML file validation
    Returns: Boolean ($true for valid XML, $false for invalid)
    Dependencies: Read-XmlFile function
    Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.

.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/FileSystem/Test-XmlFile/
.LINK
    Read-XmlFile
    Test-JsonFile
#>

#Requires -Version 7.0
[CmdletBinding()]
param ()

Set-StrictMode -Version 3.0

function Test-XmlFile {
    <#
    .SYNOPSIS
        Tests whether a file contains valid XML content.

    .DESCRIPTION
        Tests whether a file contains well-formed XML by using the Read-XmlFile function to
        parse its contents. Returns $true if the file is valid XML, $false otherwise. Supports
        pipeline input by value and by property name (FullName or PSPath) for multiple files.

    .PARAMETER Path
        The path to the XML file(s) to test. Supports multiple paths and pipeline input by value
        and by property name. Accepts both direct path strings and file objects, which bind through
        FullName or PSPath.

    .INPUTS
        System.String
        System.IO.FileInfo
        Paths, or objects with FullName or PSPath properties, such as Get-ChildItem output.

    .EXAMPLE
        Test-XmlFile -Path "C:\config.xml"

        Tests if config.xml contains valid XML content.

    .EXAMPLE
        Get-ChildItem "C:\configs\*.xml" | Test-XmlFile

        Tests all XML files in the configs directory using pipeline input.

    .NOTES
        None.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/FileSystem/Test-XmlFile/
    #>
    [cmdletbinding()]
    param (
        [alias('FullName', 'PSPath')]
        [parameter(Mandatory = $true,
            ValueFromPipeline = $true,
            ValueFromPipelineByPropertyName = $true)]
        [string[]]$Path
    )
    begin {}
    process {
        foreach ($file in $Path) {
            if (Test-Path -LiteralPath $file) {
                $xmlFile = Read-XmlFile -Path $file
                if ($xmlFile) {
                    Write-Verbose "$file is a valid xml file"
                    Write-Output $true
                } else {
                    Write-Verbose "$file is not a valid xml file"
                    Write-Output $false
                }
            } else {
                Write-Warning "$file does not exist"
            }
        }
    }
    end {}
}
