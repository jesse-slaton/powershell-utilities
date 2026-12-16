# Test-JsonFile

<!-- Generated from the comment-based help in Scripts/FileSystem/Test-JsonFile.ps1. Edit the help there, not this page. -->

Tests whether a file contains valid JSON content.

Script: [`Scripts/FileSystem/Test-JsonFile.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/FileSystem/Test-JsonFile.ps1)

## Description

This function validates that a file contains well-formed JSON by attempting to parse its contents using ConvertFrom-Json. Returns \$true if the file is valid JSON, \$false otherwise. An empty or whitespace-only file, or a file that cannot be read, returns \$false. Supports pipeline input for processing multiple files at once.

## Syntax

```powershell
Test-JsonFile.ps1 [<CommonParameters>]
```

## Parameters

### -PATH

The path to the JSON file(s) to test. Supports multiple paths and pipeline input. Accepts both FullName property from file objects and direct path strings.

Documented in the help but not declared in the param block.

## Examples

### Example 1

```powershell
Test-JsonFile -Path "C:\config.json"
```

Tests if config.json contains valid JSON content.

### Example 2

```powershell
Get-ChildItem "C:\configs\*.json" | Test-JsonFile
```

Tests all JSON files in the configs directory using pipeline input.

### Example 3

```powershell
Test-JsonFile -Path "C:\data\settings.json" -Verbose
```

Tests the file with verbose output showing validation details.

## Notes

Author: System Administrator Purpose: JSON file validation Returns: Boolean (\$true for valid JSON, \$false for invalid) Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.

## Related links

- ConvertFrom-Json Test-XmlFile
