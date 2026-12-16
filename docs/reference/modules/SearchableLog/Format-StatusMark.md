# Format-StatusMark

<!-- Generated from the comment-based help in Modules/SearchableLog/Public/Format-StatusMark.ps1. Edit the help there, not this page. -->

Returns a status mark for a person at a console, or an ASCII word for a log or a pipe.

Module: [SearchableLog](index.md). Source: [`Modules/SearchableLog/Public/Format-StatusMark.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SearchableLog/Public/Format-StatusMark.ps1)

## Description

A glyph is shown only when a person is watching: an interactive console, with NO\_GLYPHS unset, and the result is not piped. Every other case, including a pipe to Out-File or Tee-Object, a redirect, a scheduled task, a transcript and a host in Constrained Language Mode, gets the ASCII word, because nothing downstream can strip a glyph once the string is built.

The glyphs are built from code points, never written as literals, so the emoji and character check (\#193) needs no allowlist for them.

Ok returns a check mark or \[OK\], Fail a ballot X or \[FAIL\], and Warn an exclamation mark or \[WARN\].

## Syntax

```powershell
Format-StatusMark [-Status] <string> [-Ascii] [<CommonParameters>]
```

## Parameters

### -Status

Ok, Fail or Warn.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No
- Accepted values: `Ok`, `Fail`, `Warn`

### -Ascii

Return the ASCII word even at an interactive console. Log output and tests use this.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
$mark = Format-StatusMark -Status Ok
```

Returns a check mark at an interactive console and \[OK\] everywhere else.

### Example 2

```powershell
Write-Output ('{0} Disk check' -f (Format-StatusMark -Status Fail -Ascii))
```

Returns \[FAIL\] and writes it as data, never as a glyph.

## Notes

Added by \#194. Part of Modules/SearchableLog.
