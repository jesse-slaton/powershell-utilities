# Baseline audits

Two scripts check this computer against a security baseline. Both write the same result file, a
UTF-8 JSON document with schema version 1, and neither changes a setting. Two more scripts,
`Set-BaselineSettings.ps1` and `Set-DisaStigSettings.ps1`, change settings that you choose from a
result. The `BaselineAudit`
module reads that file later. Why each tool was chosen is recorded in
[BASELINE-AUDIT.md](https://github.com/jesse-slaton/powershell-utilities/blob/main/BASELINE-AUDIT.md).

| Script | Tool | Baseline | Runs on |
| --- | --- | --- | --- |
| [Invoke-HardeningKittyAudit](../reference/scripts/System/Invoke-HardeningKittyAudit.md) | HardeningKitty 0.9.4 | CIS or Microsoft | PowerShell 7.0 or later |
| [Invoke-PowerStigAudit](../reference/scripts/System/Invoke-PowerStigAudit.md) | PowerSTIG 4.30.0 | DISA STIG | Windows PowerShell 5.1, 64-bit |

Neither tool is in this repository. Each script's help says how to install it and what else it
needs, such as elevation.

## Data flow

```mermaid
flowchart TB
  subgraph hk["Invoke-HardeningKittyAudit.ps1 (PowerShell 7)"]
    hk1["Match a finding list to this Windows version"] --> hk2["Invoke-HardeningKitty -Mode Audit"]
    hk2 --> hk3["Convert its temporary CSV report"]
  end
  subgraph ps["Invoke-PowerStigAudit.ps1 (Windows PowerShell 5.1)"]
    ps1["DisaStig: check the host and prerequisites, select the STIG"] --> ps2["Compile a MOF in a temporary folder"]
    ps2 --> ps3["Test-DscConfiguration -ReferenceConfiguration"]
  end
  hk3 --> json[("Result JSON, schema 1")]
  ps3 --> json
  ps3 -.->|"optional -ChecklistPath"| ckl["STIG Viewer checklist (.ckl)"]
  json --> reader["BaselineAudit: Read-BaselineAuditResult"]
  reader --> summary["Get-BaselineAuditSummary"]
  reader --> html["Export-BaselineAuditHtml: HTML report"]
  json -->|"HardeningKitty results only"| base["Set-BaselineSettings.ps1"]
  base --> basePlan["List of settings"]
  base -.->|"-Apply"| baseApply["Backup, apply once, read again"]
  baseApply -.->|"-Restore"| restore["Put back the values in the backup"]
  json -->|"PowerSTIG results only"| set["Set-DisaStigSettings.ps1"]
  set --> plan["Reduced MOF and list of settings"]
  set -.->|"-Apply"| apply["Backup, apply once, audit again"]
  apply -.->|"-Restore"| restore
```

## Run an audit

The HardeningKitty audit runs `Invoke-HardeningKitty` in audit mode only. It stops when no finding
list matches the Windows version exactly. It writes the JSON result and an HTML report with the
same base name beside it, and returns one object per setting. Run the machine scope elevated and
the user scope as the user:

```powershell
./Scripts/System/Invoke-HardeningKittyAudit.ps1 -Benchmark CIS -Scope Machine -OutputPath C:\Audit\cis.json
```

HardeningKitty 0.9.4 must already be installed under
`$env:ProgramFiles\WindowsPowerShell\Modules\HardeningKitty\0.9.4` with its `lists` folder. To let
the script install it on a clean computer, pass `-InstallPrerequisites` from an elevated Windows
PowerShell 7 session. It downloads
`https://github.com/scipag/HardeningKitty/archive/refs/tags/v.0.9.4.zip`, verifies the pinned
SHA256 before extraction, extracts to a temporary folder that is removed afterward, and copies
`HardeningKitty.psd1`, `HardeningKitty.psm1` and the whole `lists` folder into that folder. The
install is opt-in and High impact, so it asks once first; `-WhatIf` installs nothing, and
`-Confirm:$false` installs without a prompt. A wrong hash or a failed copy leaves the destination
unchanged. `-PrerequisiteSource` takes a local copy of the same archive, still checked against the
pinned hash, so no download is made; it requires `-InstallPrerequisites`. The caller's archive is
hash-checked before the prompt and copied to a private temporary file whose hash is checked again
before extraction. Installs for the same destination are serialized, and on Windows the temporary
staging folder is restricted to the installing identity, Administrators and SYSTEM before any file
is written. The module and complete lists folder are copied before the manifest is published last
with an atomic rename; if rollback cannot restore a previous install, the warning names the
preserved backup path. What was installed is logged to the support logs folder
(`SUPPORT_LOGS_PATH`). With a remote target the install runs on each target and needs
`-Confirm:$false` unless `-WhatIf` is given, because a remote session cannot show the High-impact
confirmation:

```powershell
./Scripts/System/Invoke-HardeningKittyAudit.ps1 -Benchmark CIS -InstallPrerequisites -Confirm:$false -OutputPath C:\Audit\cis.json
./Scripts/System/Invoke-HardeningKittyAudit.ps1 -Benchmark CIS -InstallPrerequisites -PrerequisiteSource C:\Packages\HardeningKitty-v.0.9.4.zip -Confirm:$false -OutputPath C:\Audit\cis.json
```

Without `-InstallPrerequisites`, a missing module still stops the audit with the manual install
steps. The install needs elevated Windows PowerShell 7 and never bootstraps anything beyond the
pinned archive. The install targets the machine module folder only; an explicit
`-HardeningKittyModulePath` must already point to HardeningKitty 0.9.4, and an invalid explicit path
is reported without installing or downloading.

The PowerSTIG audit uses the `DisaStig` module to check the host, find the matching STIG and
compile a DSC configuration. It then tests the computer with
`Test-DscConfiguration -ReferenceConfiguration` and never calls `Start-DscConfiguration`. With
`-ChecklistPath` it also writes a STIG Viewer checklist. Run it in an elevated, 64-bit Windows
PowerShell 5.1 session:

```powershell
.\Scripts\System\Invoke-PowerStigAudit.ps1 -OutputPath C:\Temp\stig-audit.json
```

PowerSTIG 4.30.0 and its required modules must already be installed at their exact versions under
`$env:ProgramFiles\WindowsPowerShell\Modules` (the DSC Local Configuration Manager runs as SYSTEM
and searches there). To let the script install them on a clean computer, pass
`-InstallPrerequisites`. It installs for all users with `Install-PSResource` (PSResourceGet), and
falls back to `Install-Module` (PowerShellGet v2) where PSResourceGet is absent, asking once first
because the install is High impact. `-WhatIf` installs nothing, and `-Confirm:$false` installs
without a prompt. What it installs is logged to the support logs folder (`SUPPORT_LOGS_PATH`).
`-PrerequisiteSource` names a registered repository for the install, such as an offline one; it
requires `-InstallPrerequisites`, and empty means the installers' default, the PowerShell Gallery:

```powershell
.\Scripts\System\Invoke-PowerStigAudit.ps1 -OutputPath C:\Temp\stig-audit.json -InstallPrerequisites -Confirm:$false
.\Scripts\System\Invoke-PowerStigAudit.ps1 -OutputPath C:\Temp\stig-audit.json -InstallPrerequisites -PrerequisiteSource LocalPsRepo -Confirm:$false
```

Windows PowerShell 5.1 does not ship PSResourceGet, so on a host without it the `Install-Module`
fallback needs NuGet provider 2.8.5.201 or later and the named repository (PSGallery by default)
already registered; the script never bootstraps NuGet or registers a repository. It refuses a host
other than 64-bit Windows PowerShell 5.1 before checking or changing prerequisites. An offline
repository must contain the package's full dependency closure.

`Vmware.vSphereDsc` is not in the PowerSTIG 4.30.0 manifest `RequiredModules`; it is a
package-level dependency the repository resolves when PowerSTIG itself is installed, so the audit's
prerequisite check does not name it.

## Read a saved result

The `BaselineAudit` module reads a result from either tool. It needs PowerShell 7, but not the
audit tool or administrator rights. `Read-BaselineAuditResult` checks the file against schema
version 1. Each row has one of four results: Passed, Failed, NotRead or Manual.

```powershell
Import-Module ./Modules/BaselineAudit/BaselineAudit.psd1
Get-BaselineAuditSummary -Path C:\Temp\stig-audit.json
Export-BaselineAuditHtml -Path C:\Temp\stig-audit.json -OutputPath C:\Temp\stig-audit.html
```

## Result format

Both audit scripts write the same file: one UTF-8 JSON object without a byte order mark.
`Read-BaselineAuditResult` refuses invalid JSON, a missing required field, or a wrong type or
disallowed value, and names the field. The audit scripts also guarantee that the fields agree
with each other (for example, a row's `Tool` matches the document's) and that an unread setting is
never `Passed`; the reader does not cross-check every such combination.

| Field | Value |
| --- | --- |
| `SchemaVersion` | The integer `1`. Any other version is refused. |
| `Tool` | `HardeningKitty` or `PowerSTIG`, with that exact case. |
| `ToolVersion`, `Benchmark`, `BenchmarkVersion` | The tool version and the baseline it used, such as `CIS Microsoft Windows 11 Enterprise` and `4.0.0`. |
| `ComputerName`, `OSCaption`, `OSVersion` | The audited computer. |
| `OSBuild` | The Windows build as a whole number, such as `26100`. |
| `StartedUtc`, `FinishedUtc` | UTC times in the form `2026-12-14T21:00:00Z`, with no fraction and no offset. |
| `Results` | One row per setting. |

Each row in `Results` has these fields:

| Field | Value |
| --- | --- |
| `Id`, `Name` | The rule ID and the setting name from the finding list or the STIG. |
| `CurrentValue` | The value read from the computer, or `null` when nothing was read. |
| `RecommendedValue` | The value the baseline asks for. It can be empty: some user rights recommend that no account holds them. |
| `Operator` | Optional. How `CurrentValue` is compared with `RecommendedValue`; see below. |
| `Result` | `Passed`, `Failed`, `NotRead` or `Manual`. The audit scripts never write `Passed` for a setting that was not read. |
| `Severity` | `High`, `Medium`, `Low` or `Unknown`. |
| `Tool`, `Benchmark`, `BenchmarkVersion` | The same values as the document, so a row can be read on its own. |

`Operator` is one of the operators the HardeningKitty 0.9.4 CIS and Microsoft finding lists use.
A row without it is compared for equality, so a result saved before the field existed still reads.
The HardeningKitty audit copies it from the finding list, and stops before HardeningKitty runs if
a list row uses any other operator. The PowerSTIG audit writes none, because it reports the value
PowerSTIG asks for. The HTML report shows each operator in words:

| Operator | Meaning | Shown as |
| --- | --- | --- |
| `=`, or none | Equal to the value | `1` |
| `!=` | Anything but the value | `anything except Administrator` |
| `>=` | At least the value | `24 or more` |
| `<=` | At most the value | `5 or less` |
| `<=!0` | At most the value, and not 0 | `365 or less, but not 0` |
| `contains` | Contains the value | `contains BUILTIN\Administrators` |
| `notcontains` | Does not contain the value | `does not contain TLS_RSA_` |

The `=|0` operator means equal to the value or not set, and is shown as `1, or not set`. It is
described apart from the table because its name contains a pipe, which a Markdown table reads as a
column separator.

The tool still decides `Passed` and `Failed`; the operator only explains the recommended value.

## Set CIS and Microsoft settings

`Set-BaselineSettings.ps1` takes a HardeningKitty result of the machine scope and the IDs of the
settings to change. It runs on the local computer only, elevated, in 64-bit PowerShell 7. Without
`-Apply` it checks everything, returns the list of settings with their current and new values, and
changes nothing.

Take a snapshot or a system backup before you apply. No restore point is made, because PowerShell 7
cannot make one and Windows Server has none. Also create a folder for the backup that only
administrators can write to. The two IDs are the Administrators group and the SYSTEM account:

```powershell
New-Item -ItemType Directory -Path C:\BaselineBackup
icacls C:\BaselineBackup /inheritance:r /grant:r '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F'
```

Then list the settings and apply them:

```powershell
./Scripts/System/Set-BaselineSettings.ps1 -AuditPath C:\Audit\cis.json -SettingId 18.10.8.2, 17.1.1
./Scripts/System/Set-BaselineSettings.ps1 -AuditPath C:\Audit\cis.json -SettingId 18.10.8.2, 17.1.1 -Apply -BackupPath C:\BaselineBackup\1.json
```

The script stops before it asks when the result is from another computer or another Windows version,
or when its rows are not those of the finding list for this computer. It checks the SHA-256 of the
HardeningKitty module code, the signature of the list manifest, the certificate that signed it and
the SHA-256 of the list. Paths and values come only from that list, not from the result.

If the module code is not that of the 0.9.4 release, delete the folder that the error names. Then
install the release again with `Invoke-HardeningKittyAudit.ps1 -InstallPrerequisites`, which installs
only when no copy is found.

With `-Apply` it asks once. It then writes the earlier values, with their exact registry type, to
`-BackupPath` and reads the file back. The backup also names the registry keys that the apply has to
create. It never replaces an existing backup file. HardeningKitty gets
a list with only the chosen rows. Afterwards the script reads each value itself, so `Changed`,
`AlreadySet` and `Failed` do not depend on what HardeningKitty reports. A setting that cannot
be written does not stop the others. If HardeningKitty itself stops early, the settings it did not reach
are not tried again. Each `Failed` setting has its reason in the result, and the script writes an error
that names the backup.

Do not change the same settings with another tool during an apply. A change that lands between the
backup and the write is replaced, and it is not in the backup.

### Settings it does not change

The script sets registry values under `HKEY_LOCAL_MACHINE` and audit policy subcategories. It does
not set user rights, password and account policy, Defender attack surface reduction (ASR) rules and
exclusions, the service rows of a list, or user settings. So it cannot make a computer meet a full CIS
or Microsoft baseline. Other Defender policy values in the registry are set like any other value.

It refuses settings for another server role. On a domain controller these are the ones marked
`(Member)` or `(MS only)`. On all other computers these are the ones marked `(DC)` or `(DC only)`, and
the ones named `Domain controller: ...`.

It also refuses registry settings that HardeningKitty 0.9.4 would write wrongly:

- The baseline asks for anything but the listed value, or for a value without it. HardeningKitty
  would write the listed value itself. Examples are the logon message text and the list of TLS cipher
  suites.
- The listed value is empty. HardeningKitty would write empty text and not remove the value.
- Windows keeps the number as text, such as the number of cached logons, and HardeningKitty would
  write a DWord.
- Another row of the list sets the same value to something else, for example one row for domain
  controllers and one for member servers.

If one chosen ID cannot be set, nothing is changed, and the error names every such ID.

### What to look for in the warnings

- Some settings can cut off remote access or sign-in. The script warns about the ones it knows, but
  that list is not complete. Keep console access that does not need the network.
- HardeningKitty always writes the listed value. For a limit such as "5 or less" it can replace a
  stricter value. The script warns when the current value already meets the baseline.
- Group Policy or another tool can set a value again later. The script warns when the local policy
  file has an entry for it. It cannot see what a domain policy will do.
- `NeedsRestart` is `Yes` for settings that are known to need a restart. `Unknown` does not mean that
  no restart is needed.

### Restore the earlier values

`Set-BaselineSettings.ps1 -Restore` puts back every value in a backup that `-Apply` wrote. It runs on
the local computer only, elevated, in 64-bit PowerShell 7. It takes no audit result or setting IDs,
and it does not need HardeningKitty. List the changes with `-WhatIf` first, and check every row:

```powershell
./Scripts/System/Set-BaselineSettings.ps1 -Restore -BackupPath C:\BaselineBackup\1.json -WhatIf | Select-Object -ExpandProperty Settings
./Scripts/System/Set-BaselineSettings.ps1 -Restore -BackupPath C:\BaselineBackup\1.json
```

The script checks the whole backup before it changes anything. The backup must come from this
computer with the same Windows version and build. The script asks once. A value that existed gets its
earlier type and data, and a value that did not exist is deleted. An audit policy subcategory gets
both of its earlier flags. Registry keys that the apply had to create are deleted too, but only while
they have no values and no subkeys.

The script warns about a value that changed after the apply, and restores it too. A setting is in
`Restored` only when its value reads back as recorded. One that does not is in `Failed` with the
reason, and the others are still restored. Fix the cause, then run the same `-Restore` again.

A restore is not a full undo. It cannot undo:

- a firmware (UEFI) lock: with the value 1, LSA protection, Credential Guard and memory integrity can
  stay on after the registry value is back
- values that Group Policy or another tool sets again
- what a setting did while it was active
- registry keys that the apply created and something else now uses
- changes made between the backup and the apply, which are not in the backup

Do not use another tool on the same settings or keys during a restore. A value that Group Policy or
another tool writes to a created key just before the key is deleted is lost with it.

`NeedsRestart` is `Yes` when a restored setting is known to need a restart. `Unknown` does not mean
that no restart is needed.

## Prepare STIG settings

`Set-DisaStigSettings.ps1` takes a PowerSTIG result and the rule IDs to set. It checks that the
result came from the same computer and STIG, and that each rule is an automated registry setting
it can handle. It then compiles PowerSTIG again with every other rule skipped and keeps only the
selected settings. It returns the reduced configuration and the list of settings, and applies
nothing unless you pass `-Apply`. `-WhatIf` lists the settings without compiling.

With `-Apply` the script applies the reduced configuration on the local computer only. Before it
applies anything it writes its own backup of the current value of every chosen setting to
`-BackupPath` and reads it back, stopping if that fails. The file at `-BackupPath` is overwritten
if it already exists, so use a distinct path for each apply if you need to keep earlier backups.
It refuses to run when the DSC Local Configuration Manager already has an applied configuration
unless you pass `-ReplaceExistingDscConfiguration`. It applies once with
`Start-DscConfiguration -Wait`, then audits the chosen settings again, reporting what changed,
what failed and whether a restart is needed (read from the Local Configuration Manager's
`RebootRequested` status). By default it removes the DSC documents afterward so the configuration
applies once and does not come back; with `-Enforce` it retains the configuration active in the
Local Configuration Manager only when the apply and the re-audit both complete without error. That
retains the configuration under the Local Configuration Manager's existing mode; it does not
enable automatic correction: `ApplyOnly` does not check later drift, `ApplyAndMonitor` detects
drift without correcting it, and automatic correction requires `ApplyAndAutoCorrect` (the script
does not set it). `-Enforce` requires `-Apply`, and when an existing configuration is present it
requires `-ReplaceExistingDscConfiguration` as well. The script never changes the Local
Configuration Manager, so its `RebootNodeIfNeeded` setting keeps its current value; if that value
is already true, DSC can reboot automatically when a setting requests a restart, and the report
includes the request as `NeedsRestart`. The JSON backup records, for each chosen setting, the
earlier `HKEY_LOCAL_MACHINE` value and, for a `RegistryPolicyFile` rule, the earlier entry in the
local policy file (`Registry.pol`). Keep a snapshot or another recovery point before you apply:
the backup does not hold everything an apply can change.

Keep the backup in a folder that only administrators can write to, not in `C:\Temp`. A restore runs
elevated and writes the values in the file, so anyone who can change the file can choose them.
Create such a folder once, from an elevated session. The two IDs are the Administrators group and
the SYSTEM account:

```powershell
New-Item -ItemType Directory -Path C:\StigBackup
icacls C:\StigBackup /inheritance:r /grant:r '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F'
```

Then list the settings and apply them:

```powershell
.\Scripts\System\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -RuleId V-253291 -WhatIf
.\Scripts\System\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -RuleId V-253291 -Apply -BackupPath C:\StigBackup\v253291.json
```

### Computers that `-Apply` refuses

A `RegistryPolicyFile` rule is written by `GPRegistryPolicyDsc` 1.3.1, which writes the whole local
policy file (`Registry.pol`) again and cannot keep every entry in it. When such a rule is chosen,
`-Apply` checks the file first. If any entry would change, or the file cannot be read, the script
stops with an error before it asks, compiles, backs up or applies anything, also with `-WhatIf`.
The error names the first 20 entries at risk and says why, without their data.

These entries stop the apply:

- binary values, and types such as `REG_NONE` that hold data
- empty strings, and strings or lists of strings without the usual end mark
- a `DWORD` that is not 4 bytes, or a `QWORD` that is not 8
- text, keys or value names outside ASCII, and a semicolon in a key or value name
- an empty key or value name, and an unknown type
- any byte above `0x7F`, when the system code page has characters of more than one byte, as on
  Japanese Windows or with the UTF-8 option on

Expect this on some computers. Certificate and Encrypting File System policies, for example, are
stored as binary values. There is no switch to go on anyway. Do not delete the entries to get past
the check, because they belong to other policies. Choose only `Registry` rules for `-Apply` on that
computer, and set the `RegistryPolicyFile` rules in the Local Group Policy Editor or a domain Group
Policy Object. `ResourceName` in the `Changes` list of a run without `-Apply` shows which kind each
rule is.

## Restore STIG settings

`Set-DisaStigSettings.ps1 -Restore` puts back every value in a backup that `-Apply` wrote. It runs
on the local computer only, elevated, and takes no audit result or rule IDs. It does not need
PowerSTIG. List the changes with `-WhatIf` first, and check every row:

```powershell
.\Scripts\System\Set-DisaStigSettings.ps1 -Restore -BackupPath C:\StigBackup\v253291.json -WhatIf | Select-Object -ExpandProperty Values
.\Scripts\System\Set-DisaStigSettings.ps1 -Restore -BackupPath C:\StigBackup\v253291.json
```

The script checks the whole backup before it changes anything. The backup must be schema 2 and
come from this computer with the same Windows version and build. An older schema 1 backup is
refused, because it does not record the local policy file: the next policy refresh could set a
restored value again. Its values can be put back by hand.

If the DSC Local Configuration Manager has an applied configuration, for example after `-Enforce`,
the script stops, because that configuration could set the values again. Pass
`-ReplaceExistingDscConfiguration` to remove it first.

A value that did not exist before the apply is deleted. A value that existed gets its earlier type
and data. For a `RegistryPolicyFile` rule the script also puts back or removes the entry in
`Registry.pol`, leaves every other entry as it is, and refreshes the machine policy once. It warns
about a value that changed after the apply, and restores it too. A setting is listed in `Restored`
only when everything reads back as recorded. One that does not is in `Failed` with the reason, and
the script writes an error for it.

If the policy refresh fails, for example because a domain laptop cannot reach a domain controller,
or if `Registry.pol` cannot be edited, every `RegistryPolicyFile` setting is in `Failed`. Windows can
still change those values. Fix the cause, then run the same `-Restore` again. After a failed edit the
script puts the earlier file back. If it cannot, it keeps the copies and the error names their paths.

A restore is not a full undo. It cannot undo:

- other Group Policy or registry state
- entries of other policies in `Registry.pol` that an apply changed before the script checked for
  them
- a domain Group Policy Object, which sets its values again at the next refresh
- registry keys that the apply created
- DSC documents that were removed or replaced
- what a setting did while it was active

Some restored settings need a restart or a new sign-in to take effect. The script cannot tell
which.
