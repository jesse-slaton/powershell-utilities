# Exit-AgentContract

<!-- Generated from the comment-based help in Modules/AgentContract/Public/Exit-AgentContract.ps1. Edit the help there, not this page. -->

Stops an agent-callable script with one of the contract's failure kinds.

Module: [AgentContract](index.md). Source: [`Modules/AgentContract/Public/Exit-AgentContract.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/AgentContract/Public/Exit-AgentContract.ps1)

## Description

Call it inside a script block given to Invoke-AgentContract when the script itself finds a reason to stop, such as a record that does not exist. It throws an error that Invoke-AgentContract turns into the JSON error line and the matching exit code. The message and hint are printed as given, so never put a secret in them. Any other error is reported as internal, without its text.

## Syntax

```powershell
Exit-AgentContract [-Kind] <string> [-Message] <string> [-Hint] <string> [<CommonParameters>]
```

## Parameters

### -Kind

The failure kind from the exit code table: confirmation\_required, usage, not\_found, internal, refused or config.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

### -Message

What went wrong.

- Type: `string`
- Mandatory: Yes
- Position: 1
- Default value: None
- Pipeline input: No

### -Hint

What the caller can do about it.

- Type: `string`
- Mandatory: Yes
- Position: 2
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Exit-AgentContract -Kind not_found -Message 'The list file has no entry for this name.' -Hint 'Check -Name.'
```

Ends the script with exit code 66.

### Example 2

```powershell
Exit-AgentContract -Kind refused -Message 'The folder is in use.' -Hint 'Try again later.'
```

Ends the script with exit code 77.

## Notes

Part of the AgentContract module. PowerShell 7.4 or later. Changes nothing.
