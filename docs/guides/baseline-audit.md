# Baseline audits

Two scripts check this computer against a security baseline. Both write the same result file, a
UTF-8 JSON document with schema version 1, and neither changes a setting. The `BaselineAudit`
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
  json -->|"PowerSTIG results only"| set["Set-DisaStigSettings.ps1"]
  set --> plan["Reduced MOF and list of settings, nothing applied"]
```

## Run an audit

The HardeningKitty audit runs `Invoke-HardeningKitty` in audit mode only. It stops when no finding
list matches the Windows version exactly. It writes the JSON result and an HTML report with the
same base name beside it, and returns one object per setting. Run the machine scope elevated and
the user scope as the user:

```powershell
./Scripts/System/Invoke-HardeningKittyAudit.ps1 -Benchmark CIS -Scope Machine -OutputPath C:\Audit\cis.json
```

The PowerSTIG audit uses the `DisaStig` module to check the host, find the matching STIG and
compile a DSC configuration. It then tests the computer with
`Test-DscConfiguration -ReferenceConfiguration` and never calls `Start-DscConfiguration`. With
`-ChecklistPath` it also writes a STIG Viewer checklist. Run it in an elevated, 64-bit Windows
PowerShell 5.1 session:

```powershell
.\Scripts\System\Invoke-PowerStigAudit.ps1 -OutputPath C:\Temp\stig-audit.json
```

## Read a saved result

The `BaselineAudit` module reads a result from either tool. It needs PowerShell 7, but not the
audit tool or administrator rights. `Read-BaselineAuditResult` checks the file against schema
version 1. Each row has one of four results: Passed, Failed, NotRead or Manual.

```powershell
Import-Module ./Modules/BaselineAudit/BaselineAudit.psd1
Get-BaselineAuditSummary -Path C:\Temp\stig-audit.json
Export-BaselineAuditHtml -Path C:\Temp\stig-audit.json -OutputPath C:\Temp\stig-audit.html
```

## Prepare STIG settings

`Set-DisaStigSettings.ps1` takes a PowerSTIG result and the rule IDs to set. It checks that the
result came from the same computer and STIG, and that each rule is an automated registry setting
it can handle. It then compiles PowerSTIG again with every other rule skipped and keeps only the
selected settings. This release returns the reduced configuration and the list of settings. It
applies nothing, and `-WhatIf` lists the settings without compiling.

```powershell
.\Scripts\System\Set-DisaStigSettings.ps1 -AuditPath C:\Temp\stig-audit.json -RuleId V-253291 -WhatIf
```
