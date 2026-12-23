# Set-DisaStigSettings

<!-- Generated from the comment-based help in Scripts/System/Set-DisaStigSettings.ps1. Edit the help there, not this page. -->

Checks chosen DISA STIG registry rules against an audit report and compiles a reduced PowerSTIG configuration for them, on the local computer or over WinRM; with -Apply it applies and audits them again on the local computer only, and with -Restore it puts back the values recorded in a backup.

Script: [`Scripts/System/Set-DisaStigSettings.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Set-DisaStigSettings.ps1)

## Description

Reads a JSON report from Invoke-PowerStigAudit.ps1 and the rule IDs to set, then checks the report against the local computer: schema 1, PowerSTIG 4.30.0, the same computer name, OS version, OS build, benchmark and benchmark version. Each rule must be in the report, automated, not a duplicate of another rule, with no skipped sub-rule, and every sub-rule must be a PowerSTIG Registry or RegistryPolicyFile setting that writes a String or DWord value under HKEY\_LOCAL\_MACHINE with Ensure Present, a value name and value data. A rule that shares its key and value name with any other registry rule is refused. A rule listed twice in the report is refused. Any failed check stops the script before anything is compiled.

The script then prints a warning for each setting that can cut off remote access (WinRM, Remote Desktop, network logon, the firewall, UAC remote token filtering, remote RPC or hardened UNC paths), asks for confirmation once, and compiles the PowerSTIG baseline with every other rule given to SkipRule. PowerSTIG skips a rule whose full ID, or the part before the dot, is in SkipRule; it never matches by prefix, so V-2532 does not skip V-253291. The script reads the compiled MOF and keeps only the selected Registry and RegistryPolicyFile resources and the configuration document. PowerSTIG always adds a RefreshRegistryPolicy resource, which runs gpupdate /force after a RegistryPolicyFile change; it is kept only when a RegistryPolicyFile rule is selected. The script drops PowerSTIG skip resources of unselected rules and stops on any other resource, on a value that differs from the STIG data, or on a missing selected sub-rule. The reduced MOF is parsed and checked again, and returned as text with the list of settings.

With -Apply the script then applies the reduced MOF on the local computer. Before applying it writes its own backup of the current value of every chosen setting to -BackupPath and reads the backup back, stopping before anything is applied when the write or the read-back fails. It refuses to apply when the DSC Local Configuration Manager already has an applied configuration, unless -ReplaceExistingDscConfiguration is given. It applies once with Start-DscConfiguration -Wait, then audits the chosen settings again with Test-DscConfiguration, reporting what changed, what failed and whether a restart is needed. By default it removes the DSC documents afterward so the configuration does not apply itself again; -Enforce instead leaves the applied configuration active in the Local Configuration Manager when the apply and the re-audit both complete without error. That retains the configuration under the LCM's existing mode: ApplyOnly does not check later drift, ApplyAndMonitor detects drift without correcting it, and automatic correction requires ApplyAndAutoCorrect, which the script does not set.

-Apply with a RegistryPolicyFile rule first checks the local policy file (Registry.pol). GPRegistryPolicyDsc 1.3.1, which PowerSTIG uses for these rules, writes the whole file again and cannot keep every entry. If any entry would change, or the file cannot be read, the script stops with an error before it asks, backs up, compiles or applies anything, also with -WhatIf. The error names the entries at risk, never their data. Entries that stop it include binary values, empty strings, text or names outside ASCII, a semicolon in a name, and data that does not fit its type. Some computers are refused for this reason, for example when certificate or Encrypting File System policies are set locally. There is no switch to go on anyway. Choose only Registry rules for -Apply on such a computer, and set the RegistryPolicyFile rules in the Local Group Policy Editor or a domain Group Policy Object. Compiling without -Apply is not affected.

With -Restore the script puts back every value recorded in a backup that -Apply wrote, on the local computer only. It first checks the whole backup: the tool, schema 2, this computer's name, OS version and OS build, and that every value is a known kind under HKEY\_LOCAL\_MACHINE with data that fits. A schema 1 backup is refused, because it does not record the local policy file. It also stops when the Local Configuration Manager has an applied configuration, unless -ReplaceExistingDscConfiguration is given. It warns about a value that changed after the apply, then asks once for the whole restore. -WhatIf changes nothing and returns the plan in Values: the current value, the recorded value and the action for each setting.

The restore removes the DSC documents if asked, puts back or removes the recorded entries in the local policy file (Registry.pol) without changing its other entries, refreshes the machine policy once with gpupdate, and writes the registry values. A value that did not exist before the apply is deleted. Then it reads everything back. A setting is in Restored only when its registry value, and its policy file entry if it has one, match the backup. A setting that failed does not stop the others: it is in Failed with the reason, and the script writes an error for it. PolicyRefresh has the result of the policy refresh. When the refresh fails, or the policy file cannot be edited, every RegistryPolicyFile setting is in Failed, because Windows can still change its value: fix the cause, then run the same -Restore again. PolicyFileCopy is empty unless the earlier policy file, which is kept beside the new one during the edit, could not be deleted afterwards; it then has that path.

With no target parameter it runs on this computer and returns the plan object, as before. With -ComputerName or -Session it runs the same functions on each target over WinRM through Invoke-ScriptOnTarget (Modules/RemoteTarget), which sends this repository's DisaStig module into the session, so DisaStig is not installed there. Each target checks its own edition, architecture and prerequisites (PowerSTIG 4.30.0 and its modules), reads its own audit report at -AuditPath, checks the report against itself, prints the remote access warnings, which reach this console, and compiles, all in one call, so the plan cannot change between the check and the compile. The temp folder is removed on the target, and nothing is applied there. Each target returns a plan with the same properties as a local run, with PSComputerName set to the target: the Changes rows are custom objects, which keep every property across remoting (the remoting serialization depth cuts down only the properties of other object types). A target whose check fails writes an error and the others still run; -ErrorAction Stop makes it stop the run.

A remote session cannot show the confirmation prompt, so a run against remote targets is refused before any session opens unless -Confirm:\$false is given; -WhatIf runs every check on each target and returns the plan with the settings list, compiling nothing. Applying is supported only on the local computer: -Apply, -Enforce, -ReplaceExistingDscConfiguration and -BackupPath are local-only parameters, so a remote target always compiles and inspects, never applies.

## Syntax

```powershell
Set-DisaStigSettings.ps1 [-AuditPath] <string> [-RuleId] <string[]> [-Apply] [-Enforce] [-ReplaceExistingDscConfiguration] [-BackupPath <string>] [-WhatIf] [-Confirm] [<CommonParameters>]
Set-DisaStigSettings.ps1 [-AuditPath] <string> [-RuleId] <string[]> -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Set-DisaStigSettings.ps1 [-ReplaceExistingDscConfiguration] -BackupPath <string> -Restore [-WhatIf] [-Confirm] [<CommonParameters>]
Set-DisaStigSettings.ps1 [-AuditPath] <string> [-RuleId] <string[]> -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -AuditPath

Path of the JSON report that Invoke-PowerStigAudit.ps1 wrote on this computer. With a remote target it is the report on that target, and must be a local full path there, such as D:\\Audit\\stig.json; a relative or UNC path is refused before any session opens.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No
- Parameter sets: Local, ComputerName, Session

### -RuleId

One or more STIG rule IDs to set, such as V-253291. Sub-rule IDs such as V-253260.a are refused; give the rule ID and all of its sub-rules are included. Accepts pipeline input by value and by property name (Id or RuleId), so rows of an Invoke-PowerStigAudit.ps1 report can be piped in. Piped IDs are collected first, a duplicate is counted once, and the check, the single confirmation, the compile and the result cover all of them together. Without pipeline input a rule ID given twice is refused. If something is piped but no rule ID arrives (an empty pipeline), or any ID is blank or null, the script stops with an error and selects nothing; it never falls back to other rules. An object with neither property is refused when its text is not a rule ID. Do not combine piped IDs with -RuleId. With remote targets every target gets the same rule IDs in one call.

- Type: `string[]`
- Mandatory: Yes
- Position: 1
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `Id`
- Parameter sets: Local, ComputerName, Session

### -ComputerName

The computers to compile on over WinRM. SSH is not offered: PowerSTIG needs Windows PowerShell 5.1.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -Credential

The account for the WinRM connection. Defaults to the current user.

- Type: `pscredential`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -Port

The port for the WinRM connection. Defaults to the WinRM default port.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -UseSSL

Connects over WinRM with HTTPS.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -ConfigurationName

The WinRM session configuration (endpoint) on the target. Defaults to Microsoft.PowerShell, the 64-bit Windows PowerShell 5.1 endpoint that PowerSTIG needs.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -Session

WinRM sessions you opened with New-PSSession. They are used as they are and left open; a session that is not WinRM is refused before anything runs.

- Type: `System.Management.Automation.Runspaces.PSSession[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Session

### -ThrottleLimit

The most targets to connect to and run on at once. Defaults to 32.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, Session

### -Apply

Applies the reduced configuration on the local computer after compiling it, then audits the chosen settings again. Requires -BackupPath. Local only: it is not available with -ComputerName or -Session. Without it the script compiles and inspects only, and changes nothing.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Local

### -Enforce

Leaves the applied configuration active in the DSC Local Configuration Manager instead of removing its documents after the apply. This retains the configuration under the Local Configuration Manager's existing mode; automatic correction is not enabled by this switch: ApplyOnly does not check later drift, ApplyAndMonitor detects drift without correcting it, and automatic correction requires ApplyAndAutoCorrect, which the script does not set. Requires -Apply; when an existing DSC configuration is present, -ReplaceExistingDscConfiguration is also required. Local only. The switch is honored only when the apply and the re-audit complete without error; a failed apply still removes the documents. The script never changes the Local Configuration Manager, so its RebootNodeIfNeeded setting keeps its current value. If that value is already true, DSC can still reboot automatically when a setting requests a restart; the report includes the restart request in NeedsRestart.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Local

### -ReplaceExistingDscConfiguration

With -Apply, applies even when the DSC Local Configuration Manager already has an applied configuration, and so replaces it. With -Restore, removes that configuration's documents and checks that they are gone before it restores anything, because a kept configuration could set the values again. The removed documents are not backed up. Requires -Apply or -Restore. Local only. Without it, an existing configuration refuses the apply or the restore and changes nothing.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Local, Restore

### -BackupPath

Path of the script's own JSON backup. With -Apply the script writes it before applying; it overwrites an existing file at this path, so use a distinct path for each apply if you need to keep earlier backups. With -Restore the script reads it and does not change it. Required with both. Local only. Keep it in a folder that only administrators can write to: a restore writes what the file says to HKEY\_LOCAL\_MACHINE.

- Type: `string`
- Mandatory: No in Local, Yes in Restore
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Local, Restore

### -Restore

Restores every value in the backup at -BackupPath. It does not accept -AuditPath, -RuleId or pipeline input. Local only: it is not available with -ComputerName or -Session. It needs administrator elevation, but not PowerSTIG or its modules. Check the list from -WhatIf first.

- Type: `switch`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Restore

## Inputs

System.String Rule IDs, or objects with an Id or RuleId property such as the Results rows of an Invoke-PowerStigAudit.ps1 report.

## Examples

### Example 1

```powershell
.\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -RuleId V-253291 -WhatIf
```

Checks the rule against the report and the computer, and lists the settings without compiling.

### Example 2

```powershell
$plan = .\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -RuleId V-253291, V-253260
$plan.Changes | Format-Table
```

Compiles the reduced configuration after one confirmation and lists the settings it holds.

### Example 3

```powershell
$report = Get-Content -LiteralPath C:\Temp\stig-audit.json -Raw | ConvertFrom-Json
$report.Results | Where-Object { $_.Id -in 'V-253291', 'V-253260' } |
    .\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -WhatIf
```

Pipes two report rows in. Both rules are checked and listed together, with one confirmation.

### Example 4

```powershell
.\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -RuleId V-253291 -Apply -BackupPath C:\StigBackup\v253291.json
```

Backs up the current value, applies the reduced configuration after one confirmation, removes the DSC documents, audits again and reports what changed, what failed and whether a restart is needed. C:\\StigBackup must exist, and only administrators should be able to write to it.

### Example 5

```powershell
.\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -RuleId V-253291 -Apply -BackupPath C:\StigBackup\enforce.json -Enforce -ReplaceExistingDscConfiguration
```

Applies the reduced configuration and retains it in the DSC Local Configuration Manager under that manager's existing mode instead of removing the documents afterward; automatic correction depends on the Local Configuration Manager mode and is not enabled by this script.

### Example 6

```powershell
.\Set-DisaStigSettings.ps1 -ComputerName PC01, PC02 -AuditPath D:\Audit\stig.json -RuleId V-253291 -Confirm:$false
```

Compiles the reduced configuration on PC01 and PC02 over WinRM, each from the report at D:\\Audit\\stig.json on itself, and returns one plan per target with PSComputerName set. -Confirm:\$false is required: a remote session cannot ask.

### Example 7

```powershell
$session = New-PSSession -ComputerName SRV01
.\Set-DisaStigSettings.ps1 -Session $session -AuditPath D:\Audit\stig.json -RuleId V-253291, V-253260 -WhatIf
```

Checks both rules against the report and SRV01 in a session you opened, prints the warnings, and returns the settings list without compiling; the session stays open.

### Example 8

```powershell
.\Set-DisaStigSettings.ps1 -Restore -BackupPath C:\StigBackup\v253291.json -WhatIf | Select-Object -ExpandProperty Values
.\Set-DisaStigSettings.ps1 -Restore -BackupPath C:\StigBackup\v253291.json
```

Lists what a restore would change, then puts the recorded values back after one confirmation and reports what was restored and what failed.

## Notes

Windows PowerShell 5.1 (Desktop edition, 64-bit) only, elevated. Checking, compiling and applying also need the same PowerSTIG 4.30.0 prerequisites as Invoke-PowerStigAudit.ps1, and its audit report from the same computer. -Restore needs neither.

Group Policy can undo these settings. A RegistryPolicyFile rule writes the local policy file (Registry.pol); a domain Group Policy Object that sets the same value wins at the next Group Policy refresh, and a Registry rule under a Policies key can be overwritten the same way. Change the Group Policy Object instead when one manages the setting.

A setting that blocks remote access can lock you out. Keep local console access, such as a hypervisor console or an out-of-band management port, when you apply settings.

Applying records the current value of every chosen setting in the JSON backup at -BackupPath before anything is applied, and refuses to apply when that backup cannot be written or read back. For each setting the backup records the STIG value, the HKEY\_LOCAL\_MACHINE value before the apply and, for a RegistryPolicyFile rule, the entry in the local policy file. Keep a virtual machine snapshot or another recovery point before you apply: -Restore is not a full undo.

Keep the backup in a folder that only administrators can write to, not in C:\\Temp. A restore runs elevated and writes the values in the file, so anyone who can change the file can choose them. Run the restore with -WhatIf first and check every row.

```text
A restore cannot undo:
- other Group Policy or registry state, such as the version count in gpt.ini
- entries of other policies in Registry.pol that an apply changed before this script checked
  for them
- a domain Group Policy Object, which sets its values again at the next refresh
- registry keys the apply created: a key left empty stays, and so does an empty policy file
- DSC documents that the apply or the restore removed or replaced
- what a setting did while it was active, such as a refused logon or a changed file
Some restored settings need a restart or a new sign-in to take effect. The script cannot tell
which, so it does not report it.
```

A restart may be needed for some settings to take effect; the report reads the reboot request from the DSC Local Configuration Manager's status (RebootRequested). The script does not change the Local Configuration Manager, so its RebootNodeIfNeeded setting keeps its current value; if that value is already true, DSC can reboot automatically when a setting requests a restart. By default the applied configuration is removed from the Local Configuration Manager afterward, so it applies once and does not come back; with -Enforce the configuration is retained there under the Local Configuration Manager's existing mode (ApplyOnly does not check later drift, ApplyAndMonitor detects drift without correcting it, and automatic correction requires ApplyAndAutoCorrect, which the script does not set). A Group Policy Object that manages a setting can still reapply it at its next refresh.

Not standalone: the script imports this repository's DisaStig module from ../../Modules/DisaStig relative to the script, so copy that folder with it. -Apply and -Restore also need ../../Modules/SettingsBackup. Remote targets also need ../../Modules/RemoteTarget on this computer.

Remote targets: WinRM only, on the default Microsoft.PowerShell endpoint (64-bit Windows PowerShell 5.1) unless -ConfigurationName names another; a PowerShell 7 or 32-bit endpoint is refused on the target before any work. -Confirm:\$false is required (or -WhatIf), because a remote session cannot show the confirmation prompt. The audit report must be on the target, written there by Invoke-PowerStigAudit.ps1 (its -ComputerName runs do that). PowerSTIG 4.30.0 and its required modules must be installed on each target; this script does not install them, and a target without them reports what is missing. The connecting account must be an administrator on the target. Nothing is applied on a target: the MOF is compiled, checked and returned as text, as in a local run; -Apply is local-only and cannot be combined with a remote target.
