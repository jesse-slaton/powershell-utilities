# Test-JsonFile

<!-- Generated from the comment-based help in Scripts/FileSystem/Test-JsonFile.ps1. Edit the help there, not this page. -->

Defines Test-JsonFile, a function that tests whether a file contains valid JSON content.

Script: [`Scripts/FileSystem/Test-JsonFile.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/FileSystem/Test-JsonFile.ps1)

## Description

Running the script only defines the Test-JsonFile function; dot-source it (. .\\Test-JsonFile.ps1) to make the function available, then call it.

Test-JsonFile takes -Path, one or more file paths, also from the pipeline by value and by property name (FullName or PSPath), so Get-ChildItem output can be piped in. It returns \$true for each file that holds well-formed JSON and \$false otherwise, including for an empty or unreadable file, and warns about a path that does not exist. Its full help is shown by Get-Help Test-JsonFile after dot-sourcing.

## Syntax

```powershell
Test-JsonFile.ps1 [<CommonParameters>]
```

## Inputs

System.String System.IO.FileInfo Paths, or objects with FullName or PSPath properties such as Get-ChildItem output.

## Examples

### Example 1

```powershell
. .\Test-JsonFile.ps1
Test-JsonFile -Path "C:\config.json"
```

Defines the function, then tests whether config.json contains valid JSON.

### Example 2

```powershell
. .\Test-JsonFile.ps1
Get-ChildItem "C:\configs\*.json" | Test-JsonFile
```

Defines the function, then tests every JSON file in the configs folder.

### Example 3

```powershell
. .\Test-JsonFile.ps1
'C:\configs\a.json', 'C:\configs\b.json' | Test-JsonFile
```

Defines the function, then tests two JSON files piped as paths.

## Notes

Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.

## Related links

- ConvertFrom-Json Test-XmlFile

## Function Test-JsonFile

Tests whether a file contains valid JSON content.

### Description (Test-JsonFile)

This function validates that a file contains well-formed JSON by attempting to parse its contents using ConvertFrom-Json. Returns \$true if the file is valid JSON, \$false otherwise. An empty or whitespace-only file, or a file that cannot be read, returns \$false. Supports pipeline input by value and by property name (FullName or PSPath) for processing multiple files at once.

### Syntax (Test-JsonFile)

```powershell
Test-JsonFile [-Path] <string[]> [<CommonParameters>]
```

### Parameters (Test-JsonFile)

#### -Path (Test-JsonFile)

The path to the JSON file(s) to test. Supports multiple paths and pipeline input by value and by property name. Accepts both direct path strings and file objects, which bind through FullName or PSPath.

- Type: `string[]`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `FullName`, `PSPath`

### Inputs (Test-JsonFile)

System.String System.IO.FileInfo Paths, or objects with FullName or PSPath properties, such as Get-ChildItem output.

### Examples (Test-JsonFile)

#### Example 1 (Test-JsonFile)

```powershell
Test-JsonFile -Path "C:\config.json"
```

Tests if config.json contains valid JSON content.

#### Example 2 (Test-JsonFile)

```powershell
Get-ChildItem "C:\configs\*.json" | Test-JsonFile
```

Tests all JSON files in the configs directory using pipeline input.

#### Example 3 (Test-JsonFile)

```powershell
'C:\configs\a.json', 'C:\configs\b.json' | Test-JsonFile
```

Tests two JSON files piped as direct path strings.

#### Example 4 (Test-JsonFile)

```powershell
Test-JsonFile -Path "C:\data\settings.json" -Verbose
```

Tests the file with verbose output showing validation details.

### Notes (Test-JsonFile)

Author: System Administrator Purpose: JSON file validation Returns: Boolean (\$true for valid JSON, \$false for invalid)

### Related links (Test-JsonFile)

- ConvertFrom-Json Test-XmlFile
