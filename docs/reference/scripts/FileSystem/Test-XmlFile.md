# Test-XmlFile

<!-- Generated from the comment-based help in Scripts/FileSystem/Test-XmlFile.ps1. Edit the help there, not this page. -->

A function library: dot-source it to define `Test-XmlFile`.

Script: [`Scripts/FileSystem/Test-XmlFile.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/FileSystem/Test-XmlFile.ps1)

## Function Test-XmlFile

Tests whether a file contains valid XML content.

### Description (Test-XmlFile)

This function validates that a file contains well-formed XML by using the Read-XmlFile function to parse its contents. Returns \$true if the file is valid XML, \$false otherwise. Supports pipeline input by value and by property name (FullName or PSPath) for processing multiple files at once.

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

#### Example 3 (Test-XmlFile)

```powershell
'C:\configs\a.xml', 'C:\configs\b.xml' | Test-XmlFile
```

Tests two XML files piped as direct path strings.

#### Example 4 (Test-XmlFile)

```powershell
Test-XmlFile -Path "C:\data\settings.xml" -Verbose
```

Tests the file with verbose output showing validation details.

### Notes (Test-XmlFile)

Author: System Administrator Purpose: XML file validation Returns: Boolean (\$true for valid XML, \$false for invalid) Dependencies: Read-XmlFile function

### Related links (Test-XmlFile)

- Read-XmlFile Test-JsonFile
