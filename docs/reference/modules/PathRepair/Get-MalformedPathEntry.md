# Get-MalformedPathEntry

<!-- Generated from the comment-based help in Modules/PathRepair/Public/Get-MalformedPathEntry.ps1. Edit the help there, not this page. -->

Reports malformed entries in the PATH environment variable of the current process.

Module: [PathRepair](index.md). Source: [`Modules/PathRepair/Public/Get-MalformedPathEntry.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/PathRepair/Public/Get-MalformedPathEntry.ps1)

Aliases: `Get-MalformedPathEntries`.

## Description

```text
Splits the current process PATH (the merged Machine and User PATH) on semicolons
outside double quotes (on every semicolon when the quotes are unbalanced) and checks
each entry for:
- Unbalanced double quotes
- A semicolon after a drive root that splits one entry in two: a bare drive root
  followed by a relative entry, such as C:\;Program Files\Foo, reported as one entry
  when the joined path (C:\Program Files\Foo) is an existing directory and holds no
  %VAR% reference (see NOTES)
- An empty or blank entry
- A duplicate of an earlier entry (case-insensitive)
- A directory that does not exist (a bare drive root such as C:\ is never reported)
- A quoted entry holding semicolons that is not a directory (stray quotes around entries)
- A %VAR% reference that this process can expand but Windows did not: the process
  PATH is already expanded, so it came from a REG_SZ PATH, where Windows does not
  expand %VAR%. Reported with SuggestedEntry the entry unchanged, since the fix is
  to make that PATH REG_EXPAND_SZ, even when a folder with the literal %VAR% name
  exists (it is never checked for existence). An entry whose variable is not set
  is checked as written, like any other
```

Outputs one object per malformed entry with Entry, Issue and SuggestedEntry properties. When an entry has several issues, the last check that matched wins, in the order listed above, except that a duplicate copy of an unexpanded %VAR% entry stays a Duplicate entry (Delete): the first copy carries the %VAR% report. SuggestedEntry is either a corrected entry or the word Delete. For a split drive root, Entry is the pair as it appears in PATH and SuggestedEntry the joined path, or Delete when the joined path repeats an earlier entry. A later entry equal to a joined path (C:\\;Tools;C:\\Tools) is a duplicate only once that join is applied, so it is reported with the Issue naming the joined entry and SuggestedEntry 'Delete after joining' (not a bare Delete); a later entry equal to a real earlier entry stays a plain duplicate to Delete. Repair-PathEntry handles that case as two questions, the join and then a Duplicates removal, so with -FixTypes IncorrectSemicolons alone the duplicate stays. Reads only; changes nothing.

Formerly Get-MalformedPathEntries in Scripts/System/Get-MalformedPathEntries-Sensor.ps1; that name is kept as an alias, and the script is now a thin wrapper around this function.

## Syntax

```powershell
Get-MalformedPathEntry [<CommonParameters>]
```

## Examples

### Example 1

```powershell
Get-MalformedPathEntry
```

Lists the malformed entries of the current PATH.

### Example 2

```powershell
Get-MalformedPathEntry | ForEach-Object { "$($_.Entry)|$($_.Issue)|$($_.SuggestedEntry)" }
```

Formats the result as pipe-delimited lines, as the sensor script does.

## Notes

A drive root followed by a rooted entry (C:\\;D:\\Tools), a quoted one, or a join that is not an existing directory is not a split entry. Nor is a join holding a %VAR% reference: the process PATH is already expanded, so that %VAR% is one Windows did not expand, and the pair follows the rule Repair-PathEntry uses in a REG\_SZ PATH (no join). The entry after the drive root is then checked on its own, as listed above. Part of the PathRepair module.
