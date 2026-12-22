# Format-MsiLog

<!-- Generated from the comment-based help in Modules/MsiTools/Public/Format-MsiLog.ps1. Edit the help there, not this page. -->

Writes text to the console, coloring each line by its leading level word.

Module: [MsiTools](index.md). Source: [`Modules/MsiTools/Public/Format-MsiLog.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/MsiTools/Public/Format-MsiLog.ps1)

Aliases: `Colorize-MsiLog`.

## Description

Splits each input string on line breaks (LF or CRLF) and writes every line to the information stream, which the console shows as it shows Write-Host output. A line whose first word (letters, digits or underscore, followed by whitespace) is Verbose, Debug, Info, Warning or Error is written in Gray, DarkGray, White, Yellow or Red respectively; any other line is written in the console's current color. Outputs nothing to the pipeline.

Standard Windows Installer log lines start with text such as "MSI (s)" or "Action", not with these level words, so most lines of a normal MSI log are written uncolored.

Formerly Colorize-MsiLog; that name is kept as an alias.

## Syntax

```powershell
Format-MsiLog [[-InputObject] <string[]>] [<CommonParameters>]
```

## Parameters

### -InputObject

Text to write. Accepts pipeline input by value or by property name; each string may contain several lines. Formerly -Log; that name is kept as an alias.

- Type: `string[]`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `Log`

## Examples

### Example 1

```powershell
Get-Content -Path 'C:\Temp\install.log' | Format-MsiLog
```

Writes install.log to the console, one line at a time.

### Example 2

```powershell
Format-MsiLog -InputObject "Error something failed`nInfo done"
```

Writes "Error something failed" in red and "Info done" in white.

## Notes

None. Part of the MsiTools module.
