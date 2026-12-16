# Set-OfficeC2RChannel

<!-- Generated from the comment-based help in Modules/OfficeC2R/Public/Set-OfficeC2RChannel.ps1. Edit the help there, not this page. -->

Switches Office Click-to-Run to another update channel and forces an update.

Module: [OfficeC2R](index.md). Source: [`Modules/OfficeC2R/Public/Set-OfficeC2RChannel.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/OfficeC2R/Public/Set-OfficeC2RChannel.ps1)

## Description

Looks for OfficeC2RClient.exe under microsoft shared\\ClickToRun in the 64-bit and the 32-bit Common Files folders (from CommonProgramW6432, CommonProgramFiles(x86) and CommonProgramFiles, then C:\\Program Files and C:\\Program Files (x86)), and uses the first one that exists. It then sets UpdateChannel under HKLM\\SOFTWARE\\Microsoft\\Office\\ClickToRun\\Configuration (64-bit registry view) to the CDN URL of the channel. It then runs OfficeC2RClient.exe with "/update user displaylevel\=false forceappshutdown\=true", which closes open Office apps without asking, waits for it, and outputs an object with Channel, UpdateChannel (the URL) and ExitCode.

Exit code 0 is success. 1601 (update already in progress), 1704 (an installation is suspended) and 3010 (reboot required) also write a warning; any other code writes a non-terminating error. It writes an error and outputs nothing, without running OfficeC2RClient.exe, when OfficeC2RClient.exe is missing or the registry write fails (such as without administrator rights); and it writes an error and outputs nothing when OfficeC2RClient.exe does not start. Supports -WhatIf and -Confirm.

Replaces Scripts/Office/SwitchOfficeC2RChannel.ps1, with its channel URLs corrected: the script sent MonthlyEnterprise to Current Channel (Preview), SemiAnnual to Semi-Annual Enterprise Channel (Preview) and Beta to Semi-Annual Enterprise Channel. The script's empty HKCU policy keys, unused CDN connectivity check and updatebranch value (not a setting Office documents under that key) are dropped. The script ended with the client's exit code; a caller that relies on it can run:

```text
    $r = Set-OfficeC2RChannel -OfficeChannel <channel>; if ($r) { exit $r.ExitCode }; exit 1
```

The shorter "exit (Set-OfficeC2RChannel -OfficeChannel &lt;channel&gt;).ExitCode" exits 0 when the function outputs nothing, so it hides the failures above.

## Syntax

```powershell
Set-OfficeC2RChannel [[-OfficeChannel] <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -OfficeChannel

The channel to switch to: Current, MonthlyEnterprise, SemiAnnual (Semi-Annual Enterprise Channel) or Beta. Default SemiAnnual. Each name selects only the CDN URL written to UpdateChannel; Beta is the Beta Channel URL, not an Office branch value.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: `'SemiAnnual'`
- Pipeline input: No
- Accepted values: `Current`, `MonthlyEnterprise`, `SemiAnnual`, `Beta`

## Examples

### Example 1

```powershell
Set-OfficeC2RChannel -OfficeChannel Current
```

Switches Office to Current Channel and runs an update.

### Example 2

```powershell
Set-OfficeC2RChannel -OfficeChannel MonthlyEnterprise -WhatIf
```

Shows what would change without writing the registry or starting an update.

## Notes

Requires administrator rights. Windows only. Closes running Office apps. Part of the OfficeC2R module.

An Office update policy overrides this function. When Group Policy or Cloud Update sets UpdatePath or UpdateBranch, for example under HKLM\\SOFTWARE\\Policies\\Microsoft\\office\\16.0\\Common\\officeupdate, Office keeps the policy channel even though the output names the new one. Check Get-OfficeC2RChannel after the next update.

## Related links

- <https://learn.microsoft.com/microsoft-365-apps/updates/overview-update-channels>
