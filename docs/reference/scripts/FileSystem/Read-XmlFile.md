# Read-XmlFile

<!-- Generated from the comment-based help in Scripts/FileSystem/Read-XmlFile.ps1. Edit the help there, not this page. -->

Defines the Read-XmlFile function, which loads a file as an \[xml\] document.

Script: [`Scripts/FileSystem/Read-XmlFile.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/FileSystem/Read-XmlFile.ps1)

## Description

Running this script only defines the Read-XmlFile function; nothing is read and nothing is output. Dot-source it to use the function.

Read-XmlFile -Path reads each file with Get-Content, casts it to \[xml\], and outputs the XmlDocument. It writes a warning instead when a file does not exist or is not valid XML. Accepts paths from the pipeline by value or property name (FullName or PSPath), so Get-ChildItem output can be piped in. Read-only.

## Syntax

```powershell
Read-XmlFile.ps1 [<CommonParameters>]
```

## Inputs

System.String System.IO.FileInfo Paths, or objects with FullName or PSPath properties such as Get-ChildItem output.

## Examples

### Example 1

```powershell
. .\Read-XmlFile.ps1
$config = Read-XmlFile -Path 'C:\Temp\settings.xml'
```

Defines the function, then loads settings.xml into \$config.

### Example 2

```powershell
. .\Read-XmlFile.ps1
Get-ChildItem -Path 'C:\Temp\*.xml' | Read-XmlFile
```

Defines the function, then outputs one XmlDocument for each XML file in C:\\Temp.

## Notes

Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.

## Function Read-XmlFile

Loads a file as an \[xml\] document.

### Description (Read-XmlFile)

If Path exists, reads it with Get-Content, casts the content to \[xml\], and outputs the XmlDocument. Writes the warning "&lt;Path&gt; is not a valid XML file." if the cast fails, or "&lt;Path&gt; not found" if the path does not exist. Accepts paths from the pipeline by value and by property name (FullName or PSPath), so Get-ChildItem output can be piped in. Read-only.

### Syntax (Read-XmlFile)

```powershell
Read-XmlFile [[-Path] <string[]>] [<CommonParameters>]
```

### Parameters (Read-XmlFile)

#### -Path (Read-XmlFile)

One or more paths of XML files to read. Not mandatory, but an empty value makes Test-Path fail with a parameter binding error. Accepts pipeline input by value and by property name; objects such as Get-ChildItem output bind through FullName or PSPath.

- Type: `string[]`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `FullName`, `PSPath`

### Inputs (Read-XmlFile)

System.String System.IO.FileInfo Paths, or objects with FullName or PSPath properties, such as Get-ChildItem output.

### Examples (Read-XmlFile)

#### Example 1 (Read-XmlFile)

```powershell
Read-XmlFile -Path 'C:\Temp\settings.xml'
```

Outputs the XmlDocument for settings.xml.

#### Example 2 (Read-XmlFile)

```powershell
Get-ChildItem -Path 'C:\Temp\*.xml' | Read-XmlFile
```

Outputs one XmlDocument for each XML file piped from Get-ChildItem.

#### Example 3 (Read-XmlFile)

```powershell
(Read-XmlFile -Path 'C:\Temp\settings.xml' -Verbose).DocumentElement.Name
```

Writes "Found file at C:\\Temp\\settings.xml" as verbose output, then the name of the root element.

### Notes (Read-XmlFile)

None.
