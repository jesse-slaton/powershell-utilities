# Repair-PathEntry

<!-- Generated from the comment-based help in Modules/PathRepair/Public/Repair-PathEntry.ps1. Edit the help there, not this page. -->

Repairs malformed entries in the User PATH, locally or on a remote computer.

Module: [PathRepair](index.md). Source: [`Modules/PathRepair/Public/Repair-PathEntry.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/PathRepair/Public/Repair-PathEntry.ps1)

Aliases: `Repair-PathEntries`.

## Description

Reads the User-scope PATH, works out which entries to fix or remove for the selected issue types, and asks ShouldProcess about each change, so -WhatIf lists every change without writing anything and -Confirm (or -Prompt) asks about each one. A declined change leaves that entry as it is. The IncorrectSemicolons joins are asked about first, and the other changes are worked out afterwards on the PATH with the approved joins applied. -WhatIf lists every join, then the other changes as they would be with every join approved. When at least one change is approved, re-reads the User PATH and, only if its text and its registry value kind are both unchanged since the preview, saves it to the User-scope BADPATH variable (undo with Restore-PathFromBackup), sets PATH\_FIX\_DATE to the current time and BADPATH\_SCOPE to User\|&lt;that time&gt; (the marker Restore-PathFromBackup checks), and writes the User PATH with exactly the approved changes. It writes nothing, and reports an error, when the User PATH text or value kind changed in between or when the repair would leave it with no non-blank entry. The Machine PATH is never read or changed.

The User PATH and BADPATH are read from HKCU\\Environment as written, without expanding %VAR% references, and written back with the registry value kind PATH had, so a REG\_EXPAND\_SZ PATH keeps its kind and its %USERPROFILE%-style entries. In a REG\_EXPAND\_SZ PATH only the directory checks expand them, for the check alone, and an entry whose variable this process cannot expand is never removed as non-existent. An entry whose variable expands to several folders (a value holding ';') is removed as non-existent only when none of them exists. Duplicates compares entries as written, so %USERPROFILE%\\bin and its expanded form are both kept.

Windows does not expand %VAR% in a REG\_SZ PATH, so there such an entry is checked as written. It is never removed as non-existent (the expanded folder is what was meant): it is kept, and a warning names it and suggests making PATH REG\_EXPAND\_SZ, even when a folder with that literal name exists. The value kind is never changed.

After a write, running programs are told about the change (a WM\_SETTINGCHANGE "Environment" broadcast). The write is already complete then, so a failed broadcast is only a warning and the result still has Applied \$true.

```text
Issue types:
- UnbalancedQuotes: removes every double quote from an entry with an odd number
- IncorrectSemicolons: joins a bare drive root and the relative entry after it, so
  C:\;Program Files\Foo becomes C:\Program Files\Foo, when that directory exists
  (checked as written, %VAR% unexpanded, in a REG_SZ PATH). A drive root followed by a
  rooted entry or one holding a double quote, a join that does not exist, or in a
  REG_SZ PATH a join holding %VAR%, is left alone. The joins are asked about first;
  every other check then runs on the PATH with the approved joins applied. So a join
  that repeats an earlier entry is followed by a second question, its Duplicates
  removal (without Duplicates the copy stays), and a declined join leaves both
  entries to the other checks, as if it had never been offered
- Duplicates: removes later copies of an entry (case-insensitive)
- BlankEntries: removes empty and blank entries
- NonExistentPaths: removes entries that are not an existing directory (a bare drive root is kept),
  but unquotes a quoted entry holding semicolons (stray quotes around several entries)
```

Outputs one object with ComputerName, OriginalPath, NewPath, Changes (Entry, NewEntry, which is \$null for a removal, and Reason; only the approved changes once applied) and Applied. With nothing approved, the object describes the proposed repair and Applied is \$false.

Formerly Repair-PathEntries in Scripts/System/Repair-PathEntries.ps1; that name is kept as an alias, and so is the old -Credentials parameter name.

## Syntax

```powershell
Repair-PathEntry [[-FixTypes] <string[]>] [[-ComputerName] <string[]>] [[-Credential] <pscredential>] [-Prompt] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -FixTypes

Issue types to fix. Defaults to all five.

- Type: `string[]`
- Mandatory: No
- Position: 0
- Default value: `@('UnbalancedQuotes', 'IncorrectSemicolons', 'Duplicates', 'BlankEntries', 'NonExistentPaths')`
- Pipeline input: No
- Accepted values: `UnbalancedQuotes`, `IncorrectSemicolons`, `Duplicates`, `BlankEntries`, `NonExistentPaths`

### -ComputerName

Remote computers to repair through PowerShell remoting (Invoke-Command). Omit it to repair this computer. The module does not need to be installed there. A remote session cannot reach network shares or mapped drives (the second hop), so their entries look missing: UNC (\\\\server\\share) entries, written out or reached through a %VAR% that expands to one, are never removed as non-existent remotely, but mapped-drive entries are. Run with -WhatIf first. Accepts pipeline input, by value or by the Name or DNSHostName property (for example Get-ADComputer output), and repairs each computer in turn. A failure on one computer is a non-terminating error and the rest continue. A blank name is an error, never this computer.

- Type: `string[]`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `Name`, `DNSHostName`

### -Credential

Credential for the remote connection. Used only with ComputerName.

- Type: `pscredential`
- Mandatory: No
- Position: 2
- Default value: None
- Pipeline input: No
- Aliases: `Credentials`

### -Prompt

Asks for confirmation before each change, the same as -Confirm.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

## Inputs

System.String. Computer names, or objects with a Name or DNSHostName property.

## Examples

### Example 1

```powershell
Repair-PathEntry -FixTypes Duplicates, NonExistentPaths -WhatIf
```

Lists the duplicate and missing-directory entries it would remove, changing nothing.

### Example 2

```powershell
Repair-PathEntry -FixTypes UnbalancedQuotes -ComputerName PC01 -Credential (Get-Credential)
```

Removes unbalanced quotes from the User PATH of the connecting user on PC01.

### Example 3

```powershell
'PC01', 'PC02' | Repair-PathEntry -FixTypes Duplicates -WhatIf
```

Lists the duplicate entries it would remove from the User PATH on each piped computer.

## Notes

Windows only: the User environment scope is stored in the registry. The repaired PATH applies to processes started afterwards. The remote form needs PowerShell remoting (WinRM) enabled on the target, and it repairs the User PATH of the account that connects.

On a remote computer the broadcast reaches only the remoting session, so the user's own desktop sees the repaired PATH after the next sign-in. With an approved join, the remote computer is called once more, to work out the other changes there. For the same reason, with an approved join a caller's -WarningVariable collects each warning twice; the console and 3&gt;&1 show it once. Part of the PathRepair module.
