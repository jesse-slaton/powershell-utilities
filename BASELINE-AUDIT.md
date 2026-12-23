# Baseline audit tools

Which tool to use to check a Windows computer against a CIS, Microsoft or DISA STIG baseline, and
why. This is the decision for
[#215](https://github.com/jesse-slaton/powershell-utilities/issues/215). It replaces the archived
[nsacyber/Windows-Secure-Host-Baseline](https://github.com/nsacyber/Windows-Secure-Host-Baseline),
which has no successor.

The repository now uses both chosen tools. Neither is a dependency of anything else: each script
checks for its tool and says how to install it.

| Tool | Audit and report | Apply settings |
| --- | --- | --- |
| HardeningKitty | `Scripts/System/Invoke-HardeningKittyAudit.ps1` ([#254](https://github.com/jesse-slaton/powershell-utilities/issues/254)) | `Scripts/System/Set-BaselineSettings.ps1` ([#255](https://github.com/jesse-slaton/powershell-utilities/issues/255)); it checks and lists the chosen registry and audit policy settings, and with `-Apply` backs up, applies and reads them again on the local computer; restoring from that backup is planned in the same issue |
| PowerSTIG | `Scripts/System/Invoke-PowerStigAudit.ps1` ([#256](https://github.com/jesse-slaton/powershell-utilities/issues/256)) | `Scripts/System/Set-DisaStigSettings.ps1` ([#257](https://github.com/jesse-slaton/powershell-utilities/issues/257)); it compiles and lists the chosen settings, and with `-Apply` backs up, applies and audits them again on the local computer; `-Restore` puts the values from that backup back |

Both audits write the same result file, which the `BaselineAudit` module reads, summarizes and
turns into an HTML report. The `DisaStig` module holds the PowerSTIG host checks, STIG selection
and compile steps. How to run each script, the data flow and the result format are in the
[Baseline audits guide](https://jesse-slaton.github.io/powershell-utilities/guides/baseline-audit/).
This document keeps the tool decision and the rules for the scripts.

Versions were checked on 2026-12-14. Check them again before you rely on them.

## Decision

| Baseline | Tool | Runs on |
| --- | --- | --- |
| CIS Benchmarks | [HardeningKitty](https://github.com/scipag/HardeningKitty) | PowerShell 7 or Windows PowerShell 5.1 |
| Microsoft security baselines | HardeningKitty | PowerShell 7 or Windows PowerShell 5.1 |
| DISA STIG | [PowerSTIG](https://github.com/microsoft/PowerStig) | Windows PowerShell 5.1 only |

The selection rule is to prefer a tool that runs on PowerShell 7, and to accept a tool that needs
5.1 only if nothing comparable runs on 7.

- HardeningKitty meets the rule. It audits without changing the computer and needs neither DSC nor
  WinRM. It is the first choice wherever it has a usable list.
- PowerSTIG is the exception the rule allows. HardeningKitty's STIG lists are years old and leave out
  Windows 11, Server 2022 and Server 2025. No tool that was checked runs on PowerShell 7 and audits
  those STIGs without other infrastructure.

## What each tool needs on the target

| Tool | PowerShell | WinRM | DSC | Elevation | Changes the target in an audit |
| --- | --- | --- | --- | --- | --- |
| HardeningKitty 0.9.4 (2026-07-21, MIT) | 5.1 or 7 | No | No | Yes for machine settings; run user settings as the user | No, with `-Mode Audit` |
| PowerSTIG 4.30.0 (2026-06-19, MIT) | 5.1 | Yes, DSC 1.1 depends on it | DSC 1.1 Local Configuration Manager, plus PowerSTIG and the 14 modules it requires | Yes | No settings, with `Test-DscConfiguration -ReferenceConfiguration`; the modules must be installed |
| ansible-lockdown Windows roles (MIT) | 5.1, which Ansible's Windows hosts have by default | Yes, or SSH with Ansible 2.18 or later | No | Yes | No settings, with `audit_only`; a scanner is put on the target |
| OSConfig (`Microsoft.OSConfig` module) | Version not stated | Not stated | No | Yes | No, with `Get-OSConfigDesiredConfiguration` |
| DSC 3.3.0 (2026-09-17) | Not tied to a version | No | Its own `dsc` program | Depends on the resource | Not applicable: no baseline content found |

ansible-lockdown also needs a controller that runs Ansible. The controller cannot be a Windows computer.

## How far the benchmarks are behind

The CIS versions come from the CIS site. The DISA site did not load without a browser, so the STIG
versions come from [STIG Viewer](https://www.stigviewer.com/stigs), a copy kept by a third party.

### CIS

| Product | CIS | HardeningKitty 0.9.4 | ansible-lockdown |
| --- | --- | --- | --- |
| Windows 11 Enterprise | 5.1.1 | 4.0.0 | 3.0.0 |
| Windows Server 2019 | 5.0.1 | 3.0.0 | 4.0.0 |
| Windows Server 2022 | 5.1.0 | 4.0.0 | 4.0.0 |
| Windows Server 2025 | 2.1.1 | 1.0.0 | 1.0.0 |

HardeningKitty is one major version behind, and two for Server 2019.

### DISA STIG

| Product | DISA | PowerSTIG 4.30.0 | HardeningKitty 0.9.4 | ansible-lockdown |
| --- | --- | --- | --- | --- |
| Windows 11 | V2R11 | V2R7 | None | V2R9 |
| Windows Server 2019 | V3R9 or later | V3R8 | V2R1 | V3R9 |
| Windows Server 2022 | V2R11 | V2R8 | None | V2R10 |
| Windows Server 2025 | V1R4 | V1R1 | None | V1R2 |

STIG Viewer still shows V3R8 for Server 2019, but the ansible-lockdown role is based on V3R9 of
2026-07-01, so the table uses that.

PowerSTIG is four releases behind for Windows 11, three for Server 2022 and Server 2025, and at least
one for Server 2019. The issue said it matches DISA exactly and last had a
release in 2023; neither is true now. It had six releases between February 2025 and June 2026. A
report must name the STIG version it used, and a result does not prove compliance with the current one.

### Microsoft

| Baseline | In the Security Compliance Toolkit | HardeningKitty 0.9.4 |
| --- | --- | --- |
| Windows 11 | 26H2 | 25H2 |
| Windows Server 2025 | Version not stated | 2602 |
| Microsoft 365 Apps | 2512 | 2512 |
| Microsoft Edge | 151 | 139 |

## Why not the others

- **ansible-lockdown** can audit without changing settings. The Windows 11, Server 2022 and Server 2025
  STIG roles run DISA's SCAP Compliance Checker (SCC) on the target, and the CIS roles have a beta audit
  that uses a scanner named syver. It also has the newest STIG content. It is out of scope because it
  needs an Ansible controller that is not Windows, a connection to each target, and a scanner copied
  there. It suits people who already run Ansible.
- **DSC v3** is an engine, not a baseline. No maintained set of STIG or CIS resources for it was found.
  Look again if PowerSTIG moves to it.
- **OSConfig** has two separate paths, and neither covers the Windows versions needed here. The
  `Microsoft.OSConfig` module reports compliance with Microsoft's own baseline on Windows Server 2025
  only. A CIS audit is in preview through Azure Policy. It covers level 1 on Server 2025 only, and the
  computer must be an Azure virtual machine or connected with Azure Arc. Microsoft lists its benchmark
  version as 1.0.0, one major version behind the 2.1.1 at CIS.

SCC was not a candidate in #215, so it was not compared. #256 checked it: SCC is more current
(Windows 11 V2R11 against PowerSTIG V2R7) and is DISA's SCAP-validated scanner, but it is an
installed native application with its own licence, content bundle and CLI, not a PowerShell
module. It was left out of scope for #256; a PowerShell wrapper for SCC is a possible follow-up if
current STIG content becomes a requirement.

## Rules for a script that uses one of them

HardeningKitty:

- Follow [STANDARDS.md](STANDARDS.md) as usual, with `#Requires -Version 7.0`.
- An audit script uses `-Mode Audit` only. Only a script that applies settings may use `HailMary` mode.
- `HailMary` mode makes a restore point first, and stops if it cannot. That works only on a client
  Windows version with Windows PowerShell 5.1: PowerShell 7 does not have the cmdlet, and Windows Server
  does not support restore points. In both of those cases it needs `-SkipRestorePoint` and another
  backup, such as a virtual machine snapshot or a system backup.
- `HailMary` mode writes the listed value whatever the operator of the row says, guesses the registry
  type from the value, and ends with `Break` or `Continue` when it refuses to run. A script that uses
  it refuses the rows it would write wrongly, calls it inside a loop of its own, and reads the values
  back instead of trusting its report.
- Its own backup (`-Mode Config -Backup`) does not record the registry type. Use the `SettingsBackup`
  module.

PowerSTIG:

- It runs on Windows PowerShell 5.1 and nothing else. Use both `#Requires -Version 5.1` and
  `#Requires -PSEdition Desktop`. The first line alone sets a minimum, so PowerShell 7 would pass it.
- Check the version and edition in the script as well, and stop with an error that names the host it
  needs. Test that check.
- An audit script calls `Test-DscConfiguration -ReferenceConfiguration`. Only a script that applies
  settings may call `Start-DscConfiguration`.
- A 5.1 script is an exception to the 7.0 rule, recorded in STANDARDS.md. Check that its syntax
  parses on 5.1 (the `ps51-syntax` rule is off here) and run its tests on 5.1; the `pester-ps51` CI
  job runs them on Windows PowerShell 5.1.

Both:

- Keep the audit and the script that applies settings separate. The second one backs up the current
  values first and supports `-WhatIf` and `-Confirm`.
- Put the tool, the benchmark and the benchmark version in the output.
- Stop with an error when the tool has no list for the Windows version, and do not use the nearest one.
- Add the tool to [EXTERNAL_REPOS.txt](EXTERNAL_REPOS.txt) in the same pull request.
