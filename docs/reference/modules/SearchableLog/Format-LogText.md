# Format-LogText

<!-- Generated from the comment-based help in Modules/SearchableLog/Public/Format-LogText.ps1. Edit the help there, not this page. -->

Turns a message into one plain-ASCII line that grep, findstr and Ctrl\+F can find.

Module: [SearchableLog](index.md). Source: [`Modules/SearchableLog/Public/Format-LogText.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SearchableLog/Public/Format-LogText.ps1)

## Description

Applies the logging half of the searchability rule (\#193, \#194):

```text
- typographic quotes become ' and ", and en and em dashes become -;
- a no-break space becomes a space;
- zero-width characters and bidirectional controls are removed;
- a byte-order mark is removed;
- every other non-ASCII character becomes \uXXXX, or \UXXXXXXXX outside the BMP, so it is
  still findable and nothing turns into ?;
- a control character other than tab becomes \uXXXX, so the result is always one line.
```

The escape uses uppercase hex digits. The function does not split a multi-line message; Write-Log does that before calling it.

## Syntax

```powershell
Format-LogText [-Text] <string> [<CommonParameters>]
```

## Parameters

### -Text

The message text to sanitize. Empty and null are allowed and return an empty string.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: ByValue

## Examples

### Example 1

```powershell
Format-LogText -Text "It's a dash - here"
```

Returns the same text with ASCII quotes and dash.

### Example 2

```powershell
Format-LogText -Text "cafe$([char]0x00E9)"
```

Returns "cafe\\u00E9", so the character is still findable by its escape.

## Notes

Added by \#194. Part of Modules/SearchableLog.
