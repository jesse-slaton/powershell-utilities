# New-Shortcut

<!-- Generated from the comment-based help in Modules/Shortcut/Public/New-Shortcut.ps1. Edit the help there, not this page. -->

Creates a Windows shortcut (.lnk) file.

Module: [Shortcut](index.md). Source: [`Modules/Shortcut/Public/New-Shortcut.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/Shortcut/Public/New-Shortcut.ps1)

## Description

Saves the shortcut to a new file in the same folder, then moves it into place in one step. When anything fails, the new file is removed and an existing shortcut stays as it was. An existing file is refused without -Force; -Force replaces it with a new shortcut, so settings this command does not offer, such as "Run as administrator", are not kept. The target does not have to exist. Supports -WhatIf and -Confirm.

## Syntax

```powershell
New-Shortcut [-LiteralPath] <string> -TargetPath <string> [-Arguments <string>] [-WorkingDirectory <string>] [-Description <string>] [-IconPath <string>] [-IconIndex <int>] [-WindowStyle <string>] [-Hotkey <string>] [-Force] [-PassThru] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -LiteralPath

The shortcut to create. The name ends in .lnk and the folder exists. Wildcards are not expanded.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

### -TargetPath

What the shortcut opens. Environment variables such as %SYSTEMROOT% are stored as written; use single quotes so that PowerShell leaves them alone.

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

The shortcut key: any of Ctrl, Alt and Shift, then a letter, digit or key name, joined with \+, such as Ctrl\+Alt\+F.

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

## Notes

Windows only. Part of the Shortcut module.
