# Get-StigDefinition

<!-- Generated from the comment-based help in Modules/DisaStig/Public/Get-StigDefinition.ps1. Edit the help there, not this page. -->

Reads the PowerSTIG processed STIG data and XCCDF benchmark for one target.

Module: [DisaStig](index.md). Source: [`Modules/DisaStig/Public/Get-StigDefinition.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/DisaStig/Public/Get-StigDefinition.ps1)

## Description

Loads the processed STIG XML, its organizational defaults and the archived XCCDF from the PowerSTIG StigData folder. Returns the benchmark name and version, release info, title, XCCDF path and one rule per XCCDF group. Each rule has its severity, whether it is manual, its sub-rules with resource name and expected properties, the skipped sub-rules, its DuplicateOf target and its recommended value. Throws when a file is missing or when a rule mixes independent sub-rules with a DuplicateOf target.

## Syntax

```powershell
Get-StigDefinition [[-ModuleBase] <string>] [[-Target] <object>] [[-StigVersion] <string>]
```

## Parameters

### -ModuleBase

Folder of PowerSTIG 4.30.0, from Get-StigPowerStigModuleBase.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### -Target

Target from Resolve-StigAuditTarget, with Technology, OsVersion, OsRole and Benchmark.

- Type: `object`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

### -StigVersion

STIG version from Select-StigRelease.

- Type: `string`
- Mandatory: No
- Position: 2
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Get-StigDefinition -ModuleBase (Get-StigPowerStigModuleBase) -Target $target -StigVersion '2.3'
```

Returns the definition of the 2.3 STIG for the target.

### Example 2

```powershell
(Get-StigDefinition -ModuleBase $moduleBase -Target $target -StigVersion $stigVersion).Rules.Count
```

Counts the rules of the selected STIG.

## Notes

Part of the DisaStig module. Reads the PowerSTIG data files only.
