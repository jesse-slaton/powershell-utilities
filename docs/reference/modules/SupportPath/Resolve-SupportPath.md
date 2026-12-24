# Resolve-SupportPath

<!-- Generated from the comment-based help in Modules/SupportPath/Public/Resolve-SupportPath.ps1. Edit the help there, not this page. -->

Returns the folder a script should write its output to.

Module: [SupportPath](index.md). Source: [`Modules/SupportPath/Public/Resolve-SupportPath.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/SupportPath/Public/Resolve-SupportPath.ps1)

## Description

Picks the folder in this order and returns the first one found:

```text
1. The -Path value, which a script passes from its own parameter (for example
   -OutputPath or -LogPath), when it is not blank.
2. The machine-scope environment variable Initialize-SupportPath.ps1 sets:
   SUPPORT_PATH for -Kind Support, SUPPORT_LOGS_PATH for -Kind Logs. A blank value
   counts as not set.
3. A temp folder: the machine TEMP variable (normally C:\Windows\Temp) when the
   process runs as SYSTEM, otherwise the current user's TEMP. Under SYSTEM the
   process TEMP is never used, because it points into the SYSTEM profile.
```

The machine variable is read from the machine scope, not from \$env:, because a long-running process such as the Tanium client keeps the environment it started with and does not see a variable set later until it restarts.

Returns one string and nothing else. It does not create the folder, make the path absolute, or change the environment. Throws when the temp folder it needs is not defined (no machine TEMP under SYSTEM).

## Syntax

```powershell
Resolve-SupportPath [-Kind] <string> [[-Path] <string>] [<CommonParameters>]
```

## Parameters

### -Kind

Support for the support folder (SUPPORT\_PATH) or Logs for its logs folder (SUPPORT\_LOGS\_PATH).

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No
- Accepted values: `Support`, `Logs`

### -Path

The folder the caller was given on its own parameter. Returned as is when it is not blank.

- Type: `string`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
Resolve-SupportPath -Kind Logs -Path $LogPath
```

Returns \$LogPath when the caller passed one, else the machine SUPPORT\_LOGS\_PATH, else the temp folder.

### Example 2

```powershell
$reportFolder = Resolve-SupportPath -Kind Support
$reportFile = Join-Path -Path $reportFolder -ChildPath 'report.csv'
```

Picks the output folder for a script that has no folder parameter.

## Notes

To inline the resolver into a Tanium sensor, copy three function definitions: this one and the two private helpers it calls, Read-EnvironmentVariable and Test-SystemIdentity (in Modules/SupportPath/Private). Copy only the function blocks, not the file headers, because each file starts with \#Requires -Version 7.0. The three function bodies use only syntax and APIs that Windows PowerShell 5.1 has. The module itself targets PowerShell 7 like the other modules here, so a 5.1 sensor cannot import it. Part of the SupportPath module.
