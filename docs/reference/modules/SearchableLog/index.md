# SearchableLog

<!-- Generated from the comment-based help in Modules/SearchableLog/SearchableLog.psd1. Edit the help there, not this page. -->

Synchronous single-file logger that writes plain-ASCII, one-line-per-entry logs, with a console status-mark helper.

Manifest: [`Modules/SearchableLog/SearchableLog.psd1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SearchableLog/SearchableLog.psd1). Version 0.1.0, PowerShell 7.0 or later, editions: Core.

## Commands

| Command | Synopsis |
| --- | --- |
| [Close-LogSession](Close-LogSession.md) | Ends the current log session. |
| [Format-LogText](Format-LogText.md) | Turns a message into one plain-ASCII line that grep, findstr and Ctrl\+F can find. |
| [Format-StatusMark](Format-StatusMark.md) | Returns a status mark for a person at a console, or an ASCII word for a log or a pipe. |
| [Initialize-LogSession](Initialize-LogSession.md) | Starts a synchronous log session: one file, one minimum level, one source name. |
| [Write-Log](Write-Log.md) | Writes one sanitized entry per message line to the session log and its stream. |
