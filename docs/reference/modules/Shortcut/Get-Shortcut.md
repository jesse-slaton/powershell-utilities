# Get-Shortcut

<!-- Generated from the comment-based help in Modules/Shortcut/Public/Get-Shortcut.ps1. Edit the help there, not this page. -->

Reads Windows shortcut (.lnk) and Internet shortcut (.url) files.

Module: [Shortcut](index.md). Source: [`Modules/Shortcut/Public/Get-Shortcut.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/Shortcut/Public/Get-Shortcut.ps1)

## Description

Returns one object per file with the values stored in the shortcut. The target is not resolved: a moved or missing target is not searched for, and environment variables such as %SYSTEMROOT% stay as they are. A missing file, or a file that is not a shortcut, writes a non-terminating error and the next file is read. Description is null when it names a text resource that does not exist.

A file that ends in .url gives its address as TargetPath, and IconPath and IconIndex. The other values are null. A .url file without an address is not a shortcut.

## Syntax

```powershell
Get-Shortcut [-LiteralPath] <string[]> [<CommonParameters>]
```

## Parameters

### -LiteralPath

The shortcut files. Wildcards are not expanded. Accepts pipeline input.

- Type: `string[]`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `FullName`, `Path`

## Outputs

PSCustomObject with Path, TargetPath, Arguments, WorkingDirectory, Description, IconPath, IconIndex, WindowStyle (Normal, Maximized or Minimized) and Hotkey (such as Ctrl\+Alt\+F).

## Examples

### Example 1

```powershell
Get-Shortcut -LiteralPath "$env:PUBLIC\Desktop\Tool.lnk"
```

Reads one shortcut.

### Example 2

```powershell
Get-ChildItem -Path "$env:ProgramData\Microsoft\Windows\Start Menu" -Filter *.lnk -Recurse | Get-Shortcut
```

Reads every shortcut in the all-users Start menu.

## Notes

Windows only. Part of the Shortcut module.
