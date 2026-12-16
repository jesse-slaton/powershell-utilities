# GetLastComputerPolicyRefresh

<!-- Generated from the comment-based help in Scripts/ActiveDirectory/GetLastComputerPolicyRefresh.ps1. Edit the help there, not this page. -->

Reports how long ago Group Policy last finished processing for the computer.

Script: [`Scripts/ActiveDirectory/GetLastComputerPolicyRefresh.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/ActiveDirectory/GetLastComputerPolicyRefresh.ps1)

## Description

Reads the endTimeHi and endTimeLo values of the core Group Policy extension state key (HKLM\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Group Policy\\State\\Machine\\ Extension-List\\\{00000000-0000-0000-0000-000000000000\}), combines them into a file time, and writes the time elapsed since then as text:

```text
- "Less than 1 hour", "1 hour" or "<n> hours" when it was under a day ago
- "1 day" or "<n> days" when it was 1 to 364 days ago
- "Over 1 year" when it was 365 days or more ago
- "Could not get last GPUpdate datetime" if the registry values are missing or
  cannot be read or converted
```

Runs in-process in the current PowerShell; it needs no PowerShell remoting. Read-only.

The key is read through the 64-bit registry view (\[Microsoft.Win32.RegistryView\]::Registry64), so a 32-bit host on 64-bit Windows reads the same values as a 64-bit host whether or not WOW64 redirects this key.

## Syntax

```powershell
GetLastComputerPolicyRefresh.ps1
```

## Examples

### Example 1

```powershell
.\GetLastComputerPolicyRefresh.ps1
```

3 hours

## Notes

Windows PowerShell 5.1 or PowerShell 7 on Windows. Reading the key needs no administrator rights.
