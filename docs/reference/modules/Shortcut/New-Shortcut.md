# New-Shortcut

<!-- Generated from the comment-based help in Modules/Shortcut/Public/New-Shortcut.ps1. Edit the help there, not this page. -->

Creates a Windows shortcut (.lnk) or an Internet shortcut (.url) file.

Module: [Shortcut](index.md). Source: [`Modules/Shortcut/Public/New-Shortcut.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/Shortcut/Public/New-Shortcut.ps1)

## Description

Saves to a new file in the same folder, then moves it into place, so a failure keeps the old shortcut. An existing file needs -Force, which writes a new shortcut: settings not offered here, such as "Run as administrator", are lost. The target need not exist. A value that Windows would cut off is refused: over 260 characters, 32767 for Arguments, or 2083 for the address of a .url file.

A .url file opens an address, such as a web page. It holds only TargetPath, IconPath and IconIndex; giving another value is an error.

## Syntax

```powershell
New-Shortcut [-LiteralPath] <string> -TargetPath <string> [-Arguments <string>] [-WorkingDirectory <string>] [-Description <string>] [-IconPath <string>] [-IconIndex <int>] [-WindowStyle <string>] [-Hotkey <string>] [-Force] [-PassThru] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -LiteralPath

The shortcut to create, ending in .lnk or .url, in a folder that exists. No wildcards.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

### -TargetPath

What the shortcut opens. Environment variables such as %SYSTEMROOT% are stored as written; use single quotes. A bare name such as notepad.exe is stored as its full path. For a .url file, a whole address of at most 2083 characters, stored as written.

- Type: `string`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No

### -Arguments

The command line arguments for the target.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -WorkingDirectory

The folder the target starts in.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -Description

The comment shown for the shortcut.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -IconPath

The file that holds the icon.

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

Normal (default), Maximized or Minimized.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: `'Normal'`
- Pipeline input: No
- Accepted values: `Normal`, `Maximized`, `Minimized`

### -Hotkey

The shortcut key, such as Ctrl\+Alt\+F: modifiers and a letter, digit, key name or 0xNN code, joined with \+. Only F1 to F24 may go without Ctrl or Alt.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -Force

Replace an existing file.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -PassThru

Return the new shortcut, as Get-Shortcut does.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

## Outputs

None, or with -PassThru the object that Get-Shortcut returns.

## Examples

### Example 1

```powershell
New-Shortcut -LiteralPath "$env:PUBLIC\Desktop\Notepad.lnk" -TargetPath '%SYSTEMROOT%\notepad.exe'
```

Puts a Notepad shortcut on the desktop of all users.

### Example 2

```powershell
New-Shortcut -LiteralPath C:\Temp\Tool.lnk -TargetPath C:\Tools\tool.exe -Hotkey Ctrl+Alt+T -Force
```

### Example 3

```powershell
New-Shortcut -LiteralPath "$env:PUBLIC\Desktop\Help desk.url" -TargetPath 'https://helpdesk.example.com/'
```

Puts a link to a web page on the desktop of all users.

## Notes

Windows only. Part of the Shortcut module.
