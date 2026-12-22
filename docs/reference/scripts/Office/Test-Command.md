# Test-Command

<!-- Generated from the comment-based help in Scripts/Office/Test-Command.ps1. Edit the help there, not this page. -->

Defines Test-Command, which reports whether a command is available in the session.

Script: [`Scripts/Office/Test-Command.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Office/Test-Command.ps1)

## Description

Running the script only defines the Test-Command function; it writes no output. Dot-source the script, then call the function.

Test-Command -Name &lt;name&gt; runs Get-Command -Name &lt;name&gt; -ErrorAction Stop and outputs \$true when it returns a command. When Get-Command throws, it writes the warning "Unable to find command &lt;name&gt;" and outputs \$false. Read-only.

## Syntax

```powershell
Test-Command.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
. .\Test-Command.ps1
Test-Command -Name 'Get-CimInstance'
```

True

### Example 2

```powershell
. .\Test-Command.ps1
if (-not (Test-Command -Name 'Get-BitLockerVolume')) { 'BitLocker module not available' }
```

Uses the result to decide whether a command can be called.

## Notes

Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.

## Function Test-Command

Reports whether a command is available in the session.

### Description (Test-Command)

Runs Get-Command -Name &lt;Name&gt; -ErrorAction Stop and outputs \$true when it returns a command. When Get-Command throws, writes the warning "Unable to find command &lt;Name&gt;" and outputs \$false.

### Syntax (Test-Command)

```powershell
Test-Command [[-Name] <string>] [<CommonParameters>]
```

### Parameters (Test-Command)

#### -Name (Test-Command)

Name of the command (cmdlet, function, alias or application) to look for.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### Examples (Test-Command)

#### Example 1 (Test-Command)

```powershell
Test-Command -Name 'Get-CimInstance'
```

True

#### Example 2 (Test-Command)

```powershell
if (-not (Test-Command -Name 'Get-BitLockerVolume')) { 'BitLocker module not available' }
```

Uses the result to decide whether a command can be called.

### Notes (Test-Command)

None.
