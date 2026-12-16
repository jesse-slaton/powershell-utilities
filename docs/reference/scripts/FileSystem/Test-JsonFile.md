# Test-JsonFile

<!-- Generated from the comment-based help in Scripts/FileSystem/Test-JsonFile.ps1. Edit the help there, not this page. -->

Defines Test-JsonFile, a function that tests whether a file contains valid JSON content.

Script: [`Scripts/FileSystem/Test-JsonFile.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/FileSystem/Test-JsonFile.ps1)

## Description

Running the script only defines the Test-JsonFile function; dot-source it (. .\\Test-JsonFile.ps1) to make the function available, then call it.

Test-JsonFile takes -Path, one or more file paths, also from the pipeline by property name (FullName), so Get-ChildItem output can be piped in. It returns \$true for each file that holds well-formed JSON and \$false otherwise, including for an empty or unreadable file, and warns about a path that does not exist. Its full help is shown by Get-Help Test-JsonFile after dot-sourcing.

## Syntax

```powershell
Test-JsonFile.ps1 [<CommonParameters>]
```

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

## Notes

Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.

## Related links

- ConvertFrom-Json Test-XmlFile
