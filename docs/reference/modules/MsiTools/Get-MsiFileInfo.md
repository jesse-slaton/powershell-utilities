# Get-MsiFileInfo

<!-- Generated from the comment-based help in Modules/MsiTools/Public/Get-MsiFileInfo.ps1. Edit the help there, not this page. -->

Extracts properties and metadata from MSI (Microsoft Installer) files.

Module: [MsiTools](index.md). Source: [`Modules/MsiTools/Public/Get-MsiFileInfo.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/MsiTools/Public/Get-MsiFileInfo.ps1)

Aliases: `Get-MSIProperties`.

## Description

Reads the Property table of each MSI file through the Windows Installer COM object and returns one hashtable per file mapping property name to value (ProductName, ProductVersion, Manufacturer, ProductCode, and so on). Keys are case-sensitive, as MSI property names are: \$result\['ProductName'\] works, \$result\['productname'\] does not. The database is opened read-only; nothing is written to the MSI. Optional MST transform files are applied in memory before the table is read, so the result shows the transformed values.

A missing file or transform, an unresolvable or non-file-system path, or a file that is not a readable MSI database writes a non-terminating error and the next file is processed.

Formerly Get-MSIProperties in Scripts/FileSystem/Get-MSIFileInfo.ps1; that name is kept as an alias.

## Syntax

```powershell
Get-MsiFileInfo [-Path] <string[]> [[-Transform] <string[]>] [[-PropertyType] <string>] [<CommonParameters>]
```

## Parameters

### -Path

The path to the MSI file(s) to query. Accepts pipeline input by value or by property name (for example from Get-ChildItem, which binds by FullName or PSPath) and multiple files. Formerly -FilePath; that name is kept as an alias. A relative path is resolved against the current PowerShell location. Wildcards are not expanded.

- Type: `string[]`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `FilePath`, `FullName`, `PSPath`

### -Transform

Optional path(s) to MST transform files, applied in order to each MSI database before its properties are read. Each must be a file system path; a missing or non-file-system transform is reported as an error for that MSI.

- Type: `string[]`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

### -PropertyType

Public returns only public properties (names in all upper case, which users can set on the msiexec command line). Private returns only the others. Omit it to return every property.

- Type: `string`
- Mandatory: No
- Position: 2
- Default value: None
- Pipeline input: No
- Accepted values: `Public`, `Private`

## Examples

### Example 1

```powershell
Get-MsiFileInfo -Path 'C:\Installers\app.msi'
```

Returns every property of app.msi as a hashtable.

### Example 2

```powershell
Get-ChildItem 'C:\Installers\*.msi' | Get-MsiFileInfo -PropertyType Public
```

Returns the public properties of every MSI in C:\\Installers.

### Example 3

```powershell
(Get-MsiFileInfo -Path 'C:\app.msi' -Transform 'C:\custom.mst').ProductVersion
```

Reads ProductVersion after applying custom.mst.

## Notes

Windows only: requires the WindowsInstaller.Installer COM object. Part of the MsiTools module.
