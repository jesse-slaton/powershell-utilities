# Set-BaselineSettings

<!-- Generated from the comment-based help in Scripts/System/Set-BaselineSettings.ps1. Edit the help there, not this page. -->

Checks chosen CIS or Microsoft baseline settings against a saved audit result, and with -Apply backs up, applies and re-reads them on this computer with HardeningKitty 0.9.4. -Restore puts the values from that backup back.

Script: [`Scripts/System/Set-BaselineSettings.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Set-BaselineSettings.ps1)

## Description

Reads the JSON result of Invoke-HardeningKittyAudit.ps1 and the IDs of the settings to change. Without -Apply it checks everything, returns the plan and changes nothing. It never applies a whole baseline: only the IDs you give.

Before it asks, the script checks that the result has schema 1, came from HardeningKitty 0.9.4, from this computer, with the same Windows version and build, and from the finding list that fits this computer now. It then verifies HardeningKitty itself: the SHA-256 of its two module files, the signature of its list manifest, the certificate that signed it, and the SHA-256 of the list. Registry paths and values come only from the verified list, never from the audit result.

```text
Every ID must be in the result and once in the list. If one ID cannot be set, the whole run stops
and names every such ID. The script sets only:
- registry values under HKEY_LOCAL_MACHINE
- audit policy subcategories
```

It does not set user rights, password and account policy, Defender attack surface reduction (ASR) rules and exclusions, services that the list gives as a service row, local accounts, or user settings. So it cannot make a computer meet a full CIS or Microsoft baseline. Other Defender policy values in the registry are set like any other registry value.

```text
A setting for another server role is refused: on a domain controller those marked (Member) or
(MS only), and on all other computers those marked (DC) or (DC only) or named Domain controller.
These registry settings are refused too, because HardeningKitty 0.9.4 skips them or would write
something else than the baseline asks for:
- a setting that must not have, or not contain, the listed value, such as a logon message text
- an empty value, which HardeningKitty writes as empty text and does not remove
- a number that Windows stores as text, such as the number of cached logons
- Defender ASR rules, the switch that turns them on, and Defender exclusions
- a value that another row of the list sets to something else, such as one setting for domain
  controllers and another for member servers
```

With -Apply the script asks once, writes a backup of the exact earlier values and reads it back, and stops before any change when that fails. Then it gives HardeningKitty a list with only the chosen rows, one time. Afterwards it reads every value directly and compares it with the expected one. What HardeningKitty reports is only added to the reason of a failure.

No restore point is made: PowerShell 7 cannot make one, and Windows Server has none. Take a snapshot or a system backup first.

With -Restore the script puts back every value in a backup that -Apply wrote. It needs neither the audit result nor HardeningKitty. It checks the whole backup, and that it is from this computer with the same Windows version and build, before it asks once. A value that existed gets its earlier type and data, and one that did not exist is deleted. Registry keys that the apply had to create are deleted too, but only while they are empty. Then every value is read again. One failed setting does not stop the others, and the same restore can be run again.

## Syntax

```powershell
Set-BaselineSettings.ps1 [-AuditPath] <string> [-SettingId] <string[]> [-Apply] [-BackupPath <string>] [-HardeningKittyModulePath <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
Set-BaselineSettings.ps1 -BackupPath <string> -Restore [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -AuditPath

Path of the JSON result that Invoke-HardeningKittyAudit.ps1 wrote on this computer with -Scope Machine.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No
- Parameter sets: Baseline

### -SettingId

IDs of the settings, such as 18.10.8.2 or 10217. Accepts pipeline input by value and by the property Id, so rows of the audit can be piped in. Piped IDs are collected first and a duplicate counts once. Without a pipeline, an ID given twice is refused. A blank ID, or a pipeline that gives no ID, stops the run.

- Type: `string[]`
- Mandatory: Yes
- Position: 1
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `Id`
- Parameter sets: Baseline

### -Apply

Backs up and applies the settings. Needs -BackupPath. Without it nothing is changed.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Baseline

### -BackupPath

Path of the JSON backup that -Apply writes. The folder must exist, and the file must not: an existing file is never replaced, because it may hold the only copy of the original values. Keep it where only administrators can write. With -Restore, the path of the backup to read; the script does not change it. Refused without -Apply or -Restore.

- Type: `string`
- Mandatory: No in Baseline, Yes in Restore
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Baseline, Restore

### -HardeningKittyModulePath

Path to the HardeningKitty 0.9.4 manifest (HardeningKitty.psd1) or its folder, for a copy that is not in a PSModulePath folder.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Baseline

### -Restore

Restores every value in the backup at -BackupPath. It does not accept -AuditPath, -SettingId, -Apply, -HardeningKittyModulePath or pipeline input. Use -WhatIf first to see the plan.

- Type: `switch`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Restore

## Inputs

System.String Setting IDs, or objects with an Id property such as the rows of an Invoke-HardeningKittyAudit.ps1 result.

## Outputs

System.Management.Automation.PSCustomObject One object for the run. Settings has one row per ID with Before, Expected, After, Outcome (NotRun, Changed, AlreadySet or Failed), Reason and NeedsRestart. Changed, AlreadySet and Failed list the IDs, and NeedsRestart is Yes when one of the settings is known to need a restart. Applied is True only when HardeningKitty was called.

With -Restore, Settings has one row per value in the backup, with Action (Set or Delete), Before, Recorded, After, Outcome (NotRun, Restored or Failed), Reason, NeedsRestart and CreatedKey, the highest registry key that the apply had to create. Two IDs that set the same value share a row. Restored and Failed list the IDs.

## Examples

### Example 1

```powershell
.\Set-BaselineSettings.ps1 -AuditPath C:\Audit\cis.json -SettingId 18.10.8.2, 17.1.1
```

Checks two settings and returns the plan. Nothing is changed.

### Example 2

```powershell
$result = .\Set-BaselineSettings.ps1 -AuditPath C:\Audit\cis.json -SettingId 17.1.1 -Apply -BackupPath C:\BaselineBackup\1.json
$result.Settings | Format-List
```

Asks once, writes the backup, applies the setting and shows the value before and after. C:\\BaselineBackup must exist, and only administrators should be able to write to it.

### Example 3

```powershell
Import-Module .\Modules\BaselineAudit\BaselineAudit.psd1
(Read-BaselineAuditResult -Path C:\Audit\ms.json).Results |
    Where-Object { $_.Name -like 'Windows Firewall*' -and $_.Result -eq 'Failed' } |
    .\Scripts\System\Set-BaselineSettings.ps1 -AuditPath C:\Audit\ms.json -Apply -BackupPath C:\BaselineBackup\2.json -WhatIf
```

Run from the repository folder. Pipes failed settings in and shows what an apply would do. -WhatIf writes nothing, not even the backup.

### Example 4

```powershell
.\Set-BaselineSettings.ps1 -Restore -BackupPath C:\BaselineBackup\1.json -WhatIf | Select-Object -ExpandProperty Settings
.\Set-BaselineSettings.ps1 -Restore -BackupPath C:\BaselineBackup\1.json
```

Lists what a restore would change, then asks once, puts the recorded values back and reports what was restored and what failed.

## Notes

Windows, 64-bit PowerShell 7.0 or later, elevated. HardeningKitty 0.9.4 with its lists folder must be installed; Invoke-HardeningKittyAudit.ps1 -InstallPrerequisites installs it. -Restore does not need it. Runs on the local computer only.

A setting can cut off remote access or sign-in. The script warns about the ones it knows; that list is not complete. Keep console access that does not need the network.

HardeningKitty always writes the listed value. For a setting such as "4 or less" it can replace a stricter value with a weaker one. The script warns when the current value already meets the baseline.

Group Policy, or another management tool, can set a value again later. The script warns when the local policy file has an entry for the value. It cannot see what a domain policy will do.

Do not change the same settings with another tool during an apply. A change that lands between the backup and the write is replaced, and it is not in the backup.

NeedsRestart is Yes for changed settings that are known to need a restart, and Unknown for all others. The list of known settings is not complete, so Unknown does not mean that no restart is needed.

Keep the backup where only administrators can write, because a restore writes what it says. It holds only the chosen values and, for each, the first registry key of its path that did not exist, because the apply creates that key.

```text
A restore is not a full undo. It cannot undo:
- a firmware (UEFI) lock: with the value 1, LSA protection, Credential Guard and memory integrity
  can stay on after the registry value is back. The script warns about these.
- values that Group Policy or another tool sets again
- what a setting did while it was active, such as a refused logon
- registry keys that the apply created and something else now uses: they stay, and the row says so
- changes made between the backup and the apply, which are not in the backup
A value that changed after the apply is replaced too, with a warning. Do not use another tool on
the same settings or keys during a restore. A value that Group Policy or another tool writes to a
created key just before the key is deleted is lost with it.
```

Not standalone: the script needs Invoke-HardeningKittyAudit.ps1 in the same folder, and the repository's BaselineAudit and SettingsBackup modules in ../../Modules.
