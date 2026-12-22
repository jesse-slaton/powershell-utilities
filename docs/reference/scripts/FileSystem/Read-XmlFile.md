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

None.
