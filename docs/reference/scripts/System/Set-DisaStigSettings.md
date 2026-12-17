# Set-DisaStigSettings

<!-- Generated from the comment-based help in Scripts/System/Set-DisaStigSettings.ps1. Edit the help there, not this page. -->

Checks chosen DISA STIG registry rules against an audit report and compiles a reduced PowerSTIG configuration for them. This release changes no settings.

Script: [`Scripts/System/Set-DisaStigSettings.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Set-DisaStigSettings.ps1)

## Description

Reads a JSON report from Invoke-PowerStigAudit.ps1 and the rule IDs to set, then checks the report against the local computer: schema 1, PowerSTIG 4.30.0, the same computer name, OS version, OS build, benchmark and benchmark version. Each rule must be in the report, automated, not a duplicate of another rule, with no skipped sub-rule, and every sub-rule must be a PowerSTIG Registry or RegistryPolicyFile setting that writes a String or DWord value under HKEY\_LOCAL\_MACHINE with Ensure Present, a value name and value data. A rule that shares its key and value name with any other registry rule is refused. A rule listed twice in the report is refused. Any failed check stops the script before anything is compiled.

The script then prints a warning for each setting that can cut off remote access (WinRM, Remote Desktop, network logon, the firewall, UAC remote token filtering, remote RPC or hardened UNC paths), asks for confirmation once, and compiles the PowerSTIG baseline with every other rule given to SkipRule. PowerSTIG skips a rule whose full ID, or the part before the dot, is in SkipRule; it never matches by prefix, so V-2532 does not skip V-253291. The script reads the compiled MOF and keeps only the selected Registry and RegistryPolicyFile resources and the configuration document. PowerSTIG always adds a RefreshRegistryPolicy resource, which runs gpupdate /force after a RegistryPolicyFile change; it is kept only when a RegistryPolicyFile rule is selected. The script drops PowerSTIG skip resources of unselected rules and stops on any other resource, on a value that differs from the STIG data, or on a missing selected sub-rule. The reduced MOF is parsed and checked again, and returned as text with the list of settings.

This release compiles and inspects only. It never calls Start-DscConfiguration and writes nothing outside the temp folder, which it removes. Applying the reduced MOF, saving a backup of the current values and auditing again come in a later release.

## Syntax

```powershell
Set-DisaStigSettings.ps1 [-AuditPath] <string> [-RuleId] <string[]> [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Parameters

### -AuditPath

Path of the JSON report that Invoke-PowerStigAudit.ps1 wrote on this computer.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

### -RuleId

One or more STIG rule IDs to set, such as V-253291. Sub-rule IDs such as V-253260.a are refused; give the rule ID and all of its sub-rules are included. Accepts pipeline input by value and by property name (Id or RuleId), so rows of an Invoke-PowerStigAudit.ps1 report can be piped in. Piped IDs are collected first, a duplicate is counted once, and the check, the single confirmation, the compile and the result cover all of them together. Without pipeline input a rule ID given twice is refused. If something is piped but no rule ID arrives (an empty pipeline), or any ID is blank or null, the script stops with an error and selects nothing; it never falls back to other rules. An object with neither property is refused when its text is not a rule ID. Do not combine piped IDs with -RuleId.

- Type: `string[]`
- Mandatory: Yes
- Position: 1
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `Id`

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

## Notes

Windows PowerShell 5.1 (Desktop edition, 64-bit) only, elevated, with the same PowerSTIG 4.30.0 prerequisites as Invoke-PowerStigAudit.ps1. Run the audit first on the same computer.

Group Policy can undo these settings. A RegistryPolicyFile rule writes the local policy file (Registry.pol); a domain Group Policy Object that sets the same value wins at the next Group Policy refresh, and a Registry rule under a Policies key can be overwritten the same way. Change the Group Policy Object instead when one manages the setting.

A setting that blocks remote access can lock you out. Keep local console access, such as a hypervisor console or an out-of-band management port, when you apply settings later.

Not standalone: the script imports this repository's DisaStig module from ../../Modules/DisaStig relative to the script, so copy that folder with it.
