# Invoke-AgentContract

<!-- Generated from the comment-based help in Modules/AgentContract/Public/Invoke-AgentContract.ps1. Edit the help there, not this page. -->

Runs an agent-callable script: checks its input, plans, and applies a plan only with its token.

Module: [AgentContract](index.md). Source: [`Modules/AgentContract/Public/Invoke-AgentContract.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/AgentContract/Public/Invoke-AgentContract.ps1)

## Description

The one call an agent-callable script makes, as its last statement. It prints the result and ends the script with an exit code from the contract's table, so nothing after it runs.

The script declares -Apply, -PlanToken and -Describe next to its own parameters, and SupportsShouldProcess. By default the run is a dry run: it lists the items and returns a plan token. With -Apply and that token it changes the items that still need it. -WhatIf always means a dry run. -Describe prints the parameters and exit codes.

Success prints one JSON document on stdout. Failure prints nothing on stdout and one JSON line with kind, message and hint on stderr. Warnings from the script blocks go into the warnings array of the result. Other text they print is dropped, except what a program started with Start-Process -NoNewWindow prints. The module never asks a question.

Every path must be under the folder in the machine-level AGENT\_ALLOWED\_ROOT environment variable, with no link or junction in it. Without that variable only -Describe works. The agent-callable scripts guide describes the contract and its limits.

## Syntax

```powershell
Invoke-AgentContract [-Cmdlet] <System.Management.Automation.PSCmdlet> [-Operation] <string> [-Parameter] <System.Collections.IDictionary> [-MaxItem] <int> [[-PathProperty] <string[]>] [-GetItem] <scriptblock> [-TestItem] <scriptblock> [-SetItem] <scriptblock> [<CommonParameters>]
```

## Parameters

### -Cmdlet

The script's own \$PSCmdlet.

- Type: `System.Management.Automation.PSCmdlet`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

### -Operation

A short name of what the script does. It is part of the plan token.

- Type: `string`
- Mandatory: Yes
- Position: 1
- Default value: None
- Pipeline input: No

### -Parameter

One entry for each of the script's own parameters: a hashtable with Type (path, string, int or switch) and Description, and optionally Required, Default, Minimum and Maximum (int) and MustExist (path). The checks and -Describe both use this table. In the param block, declare a switch as \[switch\] and the rest as \[string\], without Mandatory, a default or a validation attribute, because PowerShell reports those failures itself, outside the contract.

- Type: `System.Collections.IDictionary`
- Mandatory: Yes
- Position: 2
- Default value: None
- Pipeline input: No

### -MaxItem

The most items one run may change. A dry run over it is cut short and has no plan token.

- Type: `int`
- Mandatory: Yes
- Position: 3
- Default value: None
- Pipeline input: No

### -PathProperty

The item properties that hold a path. Every item must have each of them, and each is checked against the allowed root. The root itself is refused. The default is Path.

- Type: `string[]`
- Mandatory: No
- Position: 4
- Default value: `@('Path')`
- Pipeline input: No

### -GetItem

Lists the items, changing nothing. It receives one object with the checked parameter values and returns hashtables or custom objects whose values are strings, whole numbers, booleans or null. Put every value that decides what will be written into the item, and leave out anything that a finished run changes.

- Type: `scriptblock`
- Mandatory: Yes
- Position: 5
- Default value: None
- Pipeline input: No

### -TestItem

Returns \$true when the item it receives is already as wanted, and \$false when it needs the change. It runs again after SetItem, and the run fails unless it then returns \$true.

- Type: `scriptblock`
- Mandatory: Yes
- Position: 6
- Default value: None
- Pipeline input: No

### -SetItem

Changes the one item it receives. It runs only with -Apply and the plan token of the current plan. The token does not show that a person approved the plan.

- Type: `scriptblock`
- Mandatory: Yes
- Position: 7
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Invoke-AgentContract -Cmdlet $PSCmdlet -Operation 'create folders' -MaxItem 20 -Parameter @{
    Path = @{ Type = 'path'; Required = $true; Description = 'The folder to create.' }
} -GetItem { param($Value) @{ Path = $Value.Path } } `
    -TestItem { param($Item) Test-Path -LiteralPath $Item.Path -PathType Container } `
    -SetItem { param($Item) New-Item -Path $Item.Path -ItemType Directory }
```

The body of a script that creates one folder under the allowed root.

### Example 2

```powershell
Invoke-AgentContract @contract -PathProperty Path, Destination
```

Also checks the Destination of every item, for a script that moves files.

## Notes

Part of the AgentContract module. PowerShell 7.4 or later. Windows only in use, because the allowed root is a machine-level environment variable. Start agent-callable scripts with pwsh -NoProfile -NonInteractive -File. Mark them with the comment line "\# agent-callable".
