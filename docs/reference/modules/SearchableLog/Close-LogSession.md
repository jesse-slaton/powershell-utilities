# Close-LogSession

<!-- Generated from the comment-based help in Modules/SearchableLog/Public/Close-LogSession.ps1. Edit the help there, not this page. -->

Ends the current log session.

Module: [SearchableLog](index.md). Source: [`Modules/SearchableLog/Public/Close-LogSession.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SearchableLog/Public/Close-LogSession.ps1)

## Description

Clears the session Initialize-LogSession set, so a later Write-Log fails instead of writing to a log the caller thought was closed. There is no background writer, so there is nothing to flush or wait for.

## Syntax

```powershell
Close-LogSession [<CommonParameters>]
```

## Examples

### Example 1

```powershell
Close-LogSession
```

Ends the session; a following Write-Log throws until Initialize-LogSession runs again.

## Notes

Added by \#194. Part of Modules/SearchableLog.
