# Test-XmlFile

<!-- Generated from the comment-based help in Scripts/FileSystem/Test-XmlFile.ps1. Edit the help there, not this page. -->

Tests whether a file contains valid XML content.

Script: [`Scripts/FileSystem/Test-XmlFile.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/FileSystem/Test-XmlFile.ps1)

## Description

A function library: dot-source Read-XmlFile.ps1 and then this script to load the Read-XmlFile and Test-XmlFile functions. This function validates that a file contains well-formed XML by using the Read-XmlFile function to parse its contents. Returns \$true if the file is valid XML, \$false otherwise. Supports pipeline input by value and by property name (FullName or PSPath) for processing multiple files at once.

## Syntax

```powershell
Test-XmlFile.ps1 [<CommonParameters>]
```

## Inputs

System.String System.IO.FileInfo Paths, or objects with FullName or PSPath properties, such as Get-ChildItem output.

## Examples

### Example 1

```powershell
. .\Read-XmlFile.ps1
. .\Test-XmlFile.ps1
Test-XmlFile -Path "C:\config.xml"
```

Loads the XML function library, then tests config.xml.

### Example 2

```powershell
Test-XmlFile -Path "C:\config.xml"
```

Tests if config.xml contains valid XML content.

### Example 3

```powershell
Get-ChildItem "C:\configs\*.xml" | Test-XmlFile
```

Tests all XML files in the configs directory using pipeline input.

### Example 4

```powershell
'C:\configs\a.xml', 'C:\configs\b.xml' | Test-XmlFile
```

Tests two XML files piped as direct path strings.

### Example 5

```powershell
Test-XmlFile -Path "C:\data\settings.xml" -Verbose
```

Tests the file with verbose output showing validation details.

## Notes

Author: System Administrator Purpose: XML file validation Returns: Boolean (\$true for valid XML, \$false for invalid) Dependencies: Read-XmlFile function Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.

## Related links

- Read-XmlFile Test-JsonFile

## Function Test-XmlFile

Tests whether a file contains valid XML content.

### Description (Test-XmlFile)

Tests whether a file contains well-formed XML by using the Read-XmlFile function to parse its contents. Returns \$true if the file is valid XML, \$false otherwise. Supports pipeline input by value and by property name (FullName or PSPath) for multiple files.

### Syntax (Test-XmlFile)

```powershell
Test-XmlFile [-Path] <string[]> [<CommonParameters>]
```

### Parameters (Test-XmlFile)

#### -Path (Test-XmlFile)

The path to the XML file(s) to test. Supports multiple paths and pipeline input by value and by property name. Accepts both direct path strings and file objects, which bind through FullName or PSPath.

- Type: `string[]`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `FullName`, `PSPath`

### Inputs (Test-XmlFile)

System.String System.IO.FileInfo Paths, or objects with FullName or PSPath properties, such as Get-ChildItem output.

### Examples (Test-XmlFile)

#### Example 1 (Test-XmlFile)

```powershell
Test-XmlFile -Path "C:\config.xml"
```

Tests if config.xml contains valid XML content.

#### Example 2 (Test-XmlFile)

```powershell
Get-ChildItem "C:\configs\*.xml" | Test-XmlFile
```

Tests all XML files in the configs directory using pipeline input.

### Notes (Test-XmlFile)

None.
