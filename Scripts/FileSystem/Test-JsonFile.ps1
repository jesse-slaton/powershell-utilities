<#
.SYNOPSIS
    Defines Test-JsonFile, a function that tests whether a file contains valid JSON content.

.DESCRIPTION
    Running the script only defines the Test-JsonFile function; dot-source it
    (. .\Test-JsonFile.ps1) to make the function available, then call it.

    Test-JsonFile takes -Path, one or more file paths, also from the pipeline by value
    and by property name (FullName or PSPath), so Get-ChildItem output can be piped in.
    It returns $true for each file that holds well-formed JSON and $false otherwise,
    including for an empty or unreadable file, and warns about a path that does not
    exist. Its full help is shown by Get-Help Test-JsonFile after dot-sourcing.

.INPUTS
    System.String
    System.IO.FileInfo
    Paths, or objects with FullName or PSPath properties such as Get-ChildItem output.

.EXAMPLE
    . .\Test-JsonFile.ps1
    Test-JsonFile -Path "C:\config.json"

    Defines the function, then tests whether config.json contains valid JSON.

.EXAMPLE
    . .\Test-JsonFile.ps1
    Get-ChildItem "C:\configs\*.json" | Test-JsonFile

    Defines the function, then tests every JSON file in the configs folder.

.EXAMPLE
    . .\Test-JsonFile.ps1
    'C:\configs\a.json', 'C:\configs\b.json' | Test-JsonFile

    Defines the function, then tests two JSON files piped as paths.

.NOTES
    Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.

.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/FileSystem/Test-JsonFile/
.LINK
    ConvertFrom-Json
    Test-XmlFile
#>

#Requires -Version 7.0
[CmdletBinding()]
param ()

Set-StrictMode -Version 3.0

function Test-JsonFile {
    <#
    .SYNOPSIS
        Tests whether a file contains valid JSON content.

    .DESCRIPTION
        This function validates that a file contains well-formed JSON by attempting to parse
        its contents using ConvertFrom-Json. Returns $true if the file is valid JSON, $false
        otherwise. An empty or whitespace-only file, or a file that cannot be read, returns
        $false. Supports pipeline input by value and by property name (FullName or PSPath)
        for processing multiple files at once.

    .PARAMETER Path
        The path to the JSON file(s) to test. Supports multiple paths and pipeline input by
        value and by property name. Accepts both direct path strings and file objects, which
        bind through FullName or PSPath.

    .INPUTS
        System.String
        System.IO.FileInfo
        Paths, or objects with FullName or PSPath properties, such as Get-ChildItem output.

    .EXAMPLE
        Test-JsonFile -Path "C:\config.json"

        Tests if config.json contains valid JSON content.

    .EXAMPLE
        Get-ChildItem "C:\configs\*.json" | Test-JsonFile

        Tests all JSON files in the configs directory using pipeline input.

    .EXAMPLE
        'C:\configs\a.json', 'C:\configs\b.json' | Test-JsonFile

        Tests two JSON files piped as direct path strings.

    .EXAMPLE
        Test-JsonFile -Path "C:\data\settings.json" -Verbose

        Tests the file with verbose output showing validation details.

    .NOTES
        Author: System Administrator
        Purpose: JSON file validation
        Returns: Boolean ($true for valid JSON, $false for invalid)

    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/FileSystem/Test-JsonFile/
    .LINK
        ConvertFrom-Json
        Test-XmlFile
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
                try {
                    $content = Get-Content -LiteralPath $file -Raw -ErrorAction Stop
                    if ([string]::IsNullOrWhiteSpace($content)) {
                        throw 'Empty JSON file.'
                    }
                    $null = ConvertFrom-Json -InputObject $content -ErrorAction Stop
                    Write-Verbose "$file is a valid json file"
                    Write-Output $true
                } catch {
                    Write-Verbose "$file is not a valid json file"
                    Write-Output $false
                }
            } else {
                Write-Warning "$file does not exist"
            }
        }
    }
    end {}
}
