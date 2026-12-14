# Baseline audit tools

Which tool to use to check a Windows computer against a CIS, Microsoft or DISA STIG baseline, and
why. This is the decision for
[#215](https://github.com/jesse-slaton/powershell-utilities/issues/215). It replaces the archived
[nsacyber/Windows-Secure-Host-Baseline](https://github.com/nsacyber/Windows-Secure-Host-Baseline),
which has no successor.

No script in this repository uses a baseline tool yet, so nothing here is a dependency.

Versions were checked on 2026-12-14. Check them again before you rely on them.

## Decision

| Baseline | Tool | Runs on |
|---|---|---|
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
|---|---|---|---|---|---|
| HardeningKitty 0.9.4 (2026-07-21, MIT) | 5.1 or 7 | No | No | Yes for machine settings; run user settings as the user | No, with `-Mode Audit` |
| PowerSTIG 4.30.0 (2026-06-19, MIT) | 5.1 | Yes, DSC 1.1 depends on it | DSC 1.1 Local Configuration Manager, plus PowerSTIG and the 14 modules it requires | Yes | No settings, with `Test-DscConfiguration -ReferenceConfiguration`; the modules must be installed |
| ansible-lockdown Windows roles (MIT) | None of its own; an Ansible controller connects | Yes | No | Yes | The roles change settings; some have an optional audit that installs a scanner |
| DSC 3.3.0 (2026-09-17) | Not tied to a version | No | Its own `dsc` program | Depends on the resource | Not applicable: no baseline content found |

## How far the benchmarks are behind

The CIS versions come from the CIS site. The DISA site did not load without a browser, so the STIG
versions come from [STIG Viewer](https://www.stigviewer.com/stigs), a copy kept by a third party.

### CIS

| Product | CIS | HardeningKitty 0.9.4 | ansible-lockdown |
|---|---|---|---|
| Windows 11 Enterprise | 5.1.1 | 4.0.0 | 3.0.0 |
| Windows Server 2019 | 5.0.1 | 3.0.0 | 4.0.0 |
| Windows Server 2022 | 5.1.0 | 4.0.0 | 4.0.0 |
| Windows Server 2025 | 2.1.1 | 1.0.0 | 1.0.0 |

HardeningKitty is one major version behind, and two for Server 2019.

### DISA STIG

| Product | DISA | PowerSTIG 4.30.0 | HardeningKitty 0.9.4 | ansible-lockdown |
|---|---|---|---|---|
| Windows 11 | V2R11 | V2R7 | None | V2R9 |
| Windows Server 2019 | V3R9 or later | V3R8 | V2R1 | V3R9 |
| Windows Server 2022 | V2R11 | V2R8 | None | V2R10 |
| Windows Server 2025 | V1R4 | V1R1 | None | V1R2 |

STIG Viewer still shows V3R8 for Server 2019, but the ansible-lockdown role is based on V3R9 of
2026-07-01, so the table uses that.

PowerSTIG is three or four releases behind. The issue said it matches DISA exactly and last had a
release in 2023; neither is true now. It had six releases between February 2025 and June 2026. A
report must name the STIG version it used, and a result does not prove compliance with the current one.

### Microsoft

| Baseline | In the Security Compliance Toolkit | HardeningKitty 0.9.4 |
|---|---|---|
| Windows 11 | 26H2 | 25H2 |
| Windows Server 2025 | Version not stated | 2602 |
| Microsoft 365 Apps | 2512 | 2512 |
| Microsoft Edge | 151 | 139 |

## Why not the others

- **ansible-lockdown** has the newest STIG content, but its own documentation calls it a remediation
  tool and not an audit tool. It also needs an Ansible controller. It is an outside tool for people who
  already run Ansible, and out of scope here.
- **DSC v3** is an engine, not a baseline. No maintained set of STIG or CIS resources for it was found.
  Look again if PowerSTIG moves to it.
- **OSConfig** (`Microsoft.OSConfig`) can report compliance, but only with Microsoft's own baseline and
  only on Windows Server 2025.

## Rules for a script that uses one of them

HardeningKitty:

- Follow [STANDARDS.md](STANDARDS.md) as usual, with `#Requires -Version 7.0`.
- Call it with `-Mode Audit` only. `HailMary` mode changes the computer.

PowerSTIG:

- It runs on Windows PowerShell 5.1 and nothing else. Use both `#Requires -Version 5.1` and
  `#Requires -PSEdition Desktop`. The first line alone sets a minimum, so PowerShell 7 would pass it.
- Check the version and edition in the script as well, and stop with an error that names the host it
  needs. Test that check.
- Call `Test-DscConfiguration -ReferenceConfiguration`, never `Start-DscConfiguration`.
- The first such script also has to record the exception to the 7.0 rule in STANDARDS.md, check that its
  syntax parses on 5.1 (the `ps51-syntax` rule is off here), and run its tests on 5.1. CI has no 5.1 job.

Both:

- Put the tool, the benchmark and the benchmark version in the output.
- Stop with an error when the tool has no list for the Windows version, and do not use the nearest one.
- Add the tool to [EXTERNAL_REPOS.txt](EXTERNAL_REPOS.txt) in the same pull request.
