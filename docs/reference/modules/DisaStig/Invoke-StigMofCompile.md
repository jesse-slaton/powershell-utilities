# Invoke-StigMofCompile

<!-- Generated from the comment-based help in Modules/DisaStig/Public/Invoke-StigMofCompile.ps1. Edit the help there, not this page. -->

Compiles the PowerSTIG baseline to a MOF file in a new temp folder.

Module: [DisaStig](index.md). Source: [`Modules/DisaStig/Public/Invoke-StigMofCompile.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/DisaStig/Public/Invoke-StigMofCompile.ps1)

## Description

Writes the configuration from Get-StigConfigurationText to a unique folder under \$env:TEMP, dot-sources and runs it, and returns MofPath and TempDirectory; the caller removes the folder. When compiling fails, the folder is removed and the original error is thrown. Compiling a MOF applies no configuration.

## Syntax

```powershell
Invoke-StigMofCompile [[-Target] <object>] [[-StigVersion] <string>] [[-DomainName] <string>] [[-ForestName] <string>] [[-SkipRule] <string[]>] [-Enforce]
```

## Parameters

### -Target

Target from Resolve-StigAuditTarget.

- Type: `object`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### -StigVersion

STIG version from Select-StigRelease.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

### -DomainName

Domain name to pass to PowerSTIG. Empty by default.

- Type: `string`
- Mandatory: No
- Position: 2
- Default value: `''`
- Pipeline input: No

### -ForestName

Forest name to pass to PowerSTIG. Empty by default.

- Type: `string`
- Mandatory: No
- Position: 3
- Default value: `''`
- Pipeline input: No

### -SkipRule

Rule IDs for PowerSTIG to skip, such as 'V-253291'. Empty by default, which compiles the whole baseline. Each ID must match V-&lt;digits&gt; with an optional .&lt;letter&gt; suffix. PowerSTIG skips a rule whose full ID, or the part before the dot, is listed; it never matches by prefix.

- Type: `string[]`
- Mandatory: No
- Position: 4
- Default value: `@()`
- Pipeline input: No

### -Enforce

Sets Enforce \= \$true on the PowerSTIG composite, which makes the DSC resources write the desired value even when another authority such as Group Policy manages it. Off by default.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
$compile = Invoke-StigMofCompile -Target $target -StigVersion '2.3'
```

Compiles the MOF and keeps its path in \$compile.MofPath.

### Example 2

```powershell
Invoke-StigMofCompile -Target $target -StigVersion $stigVersion -DomainName $domain.DomainName -ForestName $domain.ForestName
```

Compiles the MOF with the domain and forest names.

### Example 3

```powershell
Invoke-StigMofCompile -Target $target -StigVersion $stigVersion -SkipRule 'V-253260', 'V-253261'
```

Compiles the MOF with the two rules turned into PowerSTIG skip resources.

### Example 4

```powershell
Invoke-StigMofCompile -Target $target -StigVersion $stigVersion -Enforce
```

Compiles the MOF with Enforce \= \$true, so settings managed by Group Policy are overwritten.

## Notes

Part of the DisaStig module. Needs PowerSTIG 4.30.0 and its required modules. Writes only under \$env:TEMP.
