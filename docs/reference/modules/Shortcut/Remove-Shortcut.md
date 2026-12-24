# Remove-Shortcut

<!-- Generated from the comment-based help in Modules/Shortcut/Public/Remove-Shortcut.ps1. Edit the help there, not this page. -->

Deletes Windows shortcut (.lnk) and Internet shortcut (.url) files.

Module: [Shortcut](index.md). Source: [`Modules/Shortcut/Public/Remove-Shortcut.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/Shortcut/Public/Remove-Shortcut.ps1)

## Description

Reads each file first and deletes it only when it can be read as a shortcut. A file that ends in .url needs an address. Any other file has to be a .lnk shortcut inside, whatever its name. The target of the shortcut is not touched, and the file does not go to the Recycle Bin. A missing file, a file that is not a shortcut, a symbolic link, or a file that cannot be deleted, such as a read-only one, writes a non-terminating error and the next file is handled. Use Remove-Item to delete a symbolic link or a damaged file. -WhatIf does not check whether Windows allows the deletion.

## Syntax

```powershell
Remove-Shortcut [-LiteralPath] <string[]> [-WhatIf] [-Confirm] [<CommonParameters>]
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

None.

## Examples

### Example 1

```powershell
Remove-Shortcut -LiteralPath "$env:PUBLIC\Desktop\Tool.lnk"
```

Deletes one shortcut.

### Example 2

```powershell
Get-ChildItem -Path "$env:PUBLIC\Desktop" -Filter *.lnk | Get-Shortcut |
    Where-Object -Property TargetPath -Like 'C:\OldTool\*' | Remove-Shortcut -WhatIf
```

Shows which desktop shortcuts to an old program would be deleted.

## Notes

Windows only. Part of the Shortcut module.
