# Set-Shortcut

<!-- Generated from the comment-based help in Modules/Shortcut/Public/Set-Shortcut.ps1. Edit the help there, not this page. -->

Changes Windows shortcut (.lnk) and Internet shortcut (.url) files.

Module: [Shortcut](index.md). Source: [`Modules/Shortcut/Public/Set-Shortcut.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/Shortcut/Public/Set-Shortcut.ps1)

## Description

Changes only the values of the parameters you give. Everything else in the file stays, also settings not offered here, such as "Run as administrator". The changed shortcut is saved to a new file in the same folder, which then replaces the old one and keeps its permissions, attributes and creation time. A failure keeps the old shortcut, unless Windows had already removed it. Then the changed shortcut is kept and the error names its path. A missing file, a file that is not a shortcut, a symbolic link, or a failed save writes a non-terminating error and the next file is changed. A value that Windows would cut off is refused: over 260 characters, or 32767 for Arguments. \$null counts as given: it clears a text and sets IconIndex to 0.

For a .url file only TargetPath, IconPath and IconIndex can change. Another value is an error for that file, and the next file is changed. Line ends become CRLF, and text outside ASCII makes it a UTF-16 file.

## Syntax

```powershell
Set-Shortcut [-LiteralPath] <string[]> [-TargetPath <string>] [-Arguments <string>] [-WorkingDirectory <string>] [-Description <string>] [-IconPath <string>] [-IconIndex <int>] [-WindowStyle <string>] [-Hotkey <string>] [-PassThru] [-WhatIf] [-Confirm] [<CommonParameters>]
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

### -TargetPath

What the shortcut opens. It cannot be empty. Environment variables such as %SYSTEMROOT% are stored as written; use single quotes. For a .url file, a whole address of at most 2083 characters.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -Arguments

The command line arguments for the target. An empty string removes them.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -WorkingDirectory

The folder the target starts in. An empty string removes it.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -Description

The comment shown for the shortcut. An empty string removes it.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -IconPath

The file that holds the icon. An empty string removes it.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -IconIndex

The number of the icon in IconPath.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -WindowStyle

Normal, Maximized or Minimized.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Accepted values: `Normal`, `Maximized`, `Minimized`

### -Hotkey

The shortcut key, such as Ctrl\+Alt\+F: modifiers and a letter, digit, key name or 0xNN code, joined with \+. Only F1 to F24 may go without Ctrl or Alt. An empty string removes it.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -PassThru

Return each changed shortcut, as Get-Shortcut does.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

## Outputs

None, or with -PassThru the objects that Get-Shortcut returns.

## Examples

### Example 1

```powershell
Set-Shortcut -LiteralPath "$env:PUBLIC\Desktop\Tool.lnk" -TargetPath C:\Tools\tool2.exe
```

Points the shortcut at another program and leaves the rest as it was.

### Example 2

```powershell
Get-ChildItem -Path C:\Shortcuts -Filter *.lnk | Set-Shortcut -Hotkey '' -WhatIf
```

Shows which shortcuts would lose their hot key.

## Notes

Windows only. Part of the Shortcut module.
