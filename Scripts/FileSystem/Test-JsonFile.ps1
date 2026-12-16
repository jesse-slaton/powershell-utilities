<#
.SYNOPSIS
    Tests whether a file contains valid JSON content.

.DESCRIPTION
    This function validates that a file contains well-formed JSON by attempting to parse
    its contents using ConvertFrom-Json. Returns $true if the file is valid JSON, $false
    otherwise. An empty or whitespace-only file, or a file that cannot be read, returns
    $false. Supports pipeline input for processing multiple files at once.

.PARAMETER Path
    The path to the JSON file(s) to test. Supports multiple paths and pipeline input.
    Accepts both FullName property from file objects and direct path strings.

.EXAMPLE
    Test-JsonFile -Path "C:\config.json"

    Tests if config.json contains valid JSON content.

.EXAMPLE
    Get-ChildItem "C:\configs\*.json" | Test-JsonFile

    Tests all JSON files in the configs directory using pipeline input.

.EXAMPLE
    Test-JsonFile -Path "C:\data\settings.json" -Verbose

    Tests the file with verbose output showing validation details.

.NOTES
    Author: System Administrator
    Purpose: JSON file validation
    Returns: Boolean ($true for valid JSON, $false for invalid)
    Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.

.LINK
    ConvertFrom-Json
    Test-XmlFile
#>

#Requires -Version 7.0
[CmdletBinding()]
param ()

Set-StrictMode -Version 3.0

function Test-JsonFile {
    [cmdletbinding()]
    param (
        [alias('FullName')]
        [parameter(Mandatory = $true,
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
