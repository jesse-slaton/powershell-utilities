# Write-Log

<!-- Generated from the comment-based help in Modules/SearchableLog/Public/Write-Log.ps1. Edit the help there, not this page. -->

Writes one sanitized entry per message line to the session log and its stream.

Module: [SearchableLog](index.md). Source: [`Modules/SearchableLog/Public/Write-Log.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SearchableLog/Public/Write-Log.ps1)

## Description

Each line of Message becomes one entry in the layout \`2026-11-26T21:28:05-08:00 \[INFO\] &lt;source&gt; &lt;message&gt;\`, so a multi-line message never leaves a continuation line that grep misses. The message is sanitized with Format-LogText before it is written, and blank lines are skipped.

The entry goes to the file first, then to the stream that matches the level: Debug, Verbose, Information, Warning or Error. Nothing is written to the success stream, which is data. Levels below the session minimum are dropped.

Write-Log needs a session: call Initialize-LogSession first.

## Syntax

```powershell
Write-Log [-Message] <string> [[-Level] <string>] [<CommonParameters>]
```

## Parameters

### -Message

The text to log. A newline starts a new entry.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

### -Level

Debug, Verbose, Info (the default), Warn or Error. The level filters against the session minimum and picks the PowerShell stream.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: `'Info'`
- Pipeline input: No
- Accepted values: `Debug`, `Verbose`, `Info`, `Warn`, `Error`

## Examples

### Example 1

```powershell
Write-Log -Message 'Starting the disk check' -Level Info
```

Writes one Info entry to the file and the information stream.

### Example 2

```powershell
Write-Log -Message "Checked 4 disks`nOne disk failed" -Level Error
```

Writes two entries; the second is also raised on the error stream.

## Notes

Added by \#194. Part of Modules/SearchableLog.
