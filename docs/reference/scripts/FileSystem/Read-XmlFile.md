# Read-XmlFile

<!-- Generated from the comment-based help in Scripts/FileSystem/Read-XmlFile.ps1. Edit the help there, not this page. -->

Defines the Read-XmlFile function, which loads a file as an \[xml\] document.

Script: [`Scripts/FileSystem/Read-XmlFile.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/FileSystem/Read-XmlFile.ps1)

## Description

Running this script only defines the Read-XmlFile function; nothing is read and nothing is output. Dot-source it to use the function.

Read-XmlFile -Path &lt;file&gt; reads the file with Get-Content, casts it to \[xml\], and outputs the XmlDocument. It writes a warning instead when the file does not exist or is not valid XML. Read-only.

## Syntax

```powershell
Read-XmlFile.ps1
```

## Examples

### Example 1

```powershell
. .\Read-XmlFile.ps1
$config = Read-XmlFile -Path 'C:\Temp\settings.xml'
```

Defines the function, then loads settings.xml into \$config.

## Notes

None.

## Function Read-XmlFile

Loads a file as an \[xml\] document.

### Description (Read-XmlFile)

If Path exists, reads it with Get-Content, casts the content to \[xml\], and outputs the XmlDocument. Writes the warning "&lt;Path&gt; is not a valid XML file." if the cast fails, or "&lt;Path&gt; not found" if the path does not exist. Read-only.

### Syntax (Read-XmlFile)

```powershell
Read-XmlFile [[-Path] <string>] [<CommonParameters>]
```

### Parameters (Read-XmlFile)

#### -Path (Read-XmlFile)

Path of the XML file to read. Not mandatory, but an empty value makes Test-Path fail with a parameter binding error.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### Examples (Read-XmlFile)

#### Example 1 (Read-XmlFile)

```powershell
Read-XmlFile -Path 'C:\Temp\settings.xml'
```

Outputs the XmlDocument for settings.xml.

#### Example 2 (Read-XmlFile)

```powershell
(Read-XmlFile -Path 'C:\Temp\settings.xml' -Verbose).DocumentElement.Name
```

Writes "Found file at C:\\Temp\\settings.xml" as verbose output, then the name of the root element.

### Notes (Read-XmlFile)

None.
