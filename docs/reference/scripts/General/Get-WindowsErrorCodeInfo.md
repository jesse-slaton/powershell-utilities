# Get-WindowsErrorCodeInfo

<!-- Generated from the comment-based help in Scripts/General/Get-WindowsErrorCodeInfo.ps1. Edit the help there, not this page. -->

Defines Get-WindowsErrorCodeInfo, which looks up Windows error codes in a downloaded JSON list.

Script: [`Scripts/General/Get-WindowsErrorCodeInfo.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Get-WindowsErrorCodeInfo.ps1)

## Description

Defines the Get-WindowsErrorCodeInfo function and does nothing else: running the script without dot-sourcing it produces no output and leaves nothing defined. The function downloads a JSON list of Windows error codes from a GitHub gist (or reads .\\ErrorCodes.json) and outputs the entries that match an exit code, or all entries. See Get-Help Get-WindowsErrorCodeInfo -Full for its parameters. Read-only.

## Syntax

```powershell
Get-WindowsErrorCodeInfo.ps1
```

## Examples

### Example 1

```powershell
. .\Get-WindowsErrorCodeInfo.ps1
Get-WindowsErrorCodeInfo -ExitCode 5
```

Dot-sources the script, then looks up exit code 5 in the downloaded list.

### Example 2

```powershell
. .\Get-WindowsErrorCodeInfo.ps1
1603, 1618 | Get-WindowsErrorCodeInfo
```

Looks up two exit codes from the pipeline.

## Notes

Needs network access to gist.githubusercontent.com unless -Path is used. The old names -LocalJSONFilePath and -GithubJSONUrl still work as aliases. Works in Windows PowerShell 5.1 and PowerShell 7. No admin rights needed.

## Function Get-WindowsErrorCodeInfo

Looks up Windows error (exit) codes in a JSON list downloaded from a GitHub gist.

### Description (Get-WindowsErrorCodeInfo)

In its begin block, loads the error-code list: from the JSON file at Path when Path is set, otherwise by downloading Uri with Invoke-WebRequest and converting it from JSON. With ExitCode, outputs the entries whose exitCode property equals ExitCode. Without it, outputs every entry. If loading the list throws, outputs the string "Something went wrong! please try running the script again." Read-only.

### Syntax (Get-WindowsErrorCodeInfo)

```powershell
Get-WindowsErrorCodeInfo [[-ExitCode] <String>] [[-Path] <String>] [[-Uri] <String>] [<CommonParameters>]
```

### Parameters (Get-WindowsErrorCodeInfo)

#### -ExitCode (Get-WindowsErrorCodeInfo)

Exit code to look up, for example 5. Accepts pipeline input. When omitted or empty, every entry is returned.

- Type: `String`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: ByValue

#### -Path (Get-WindowsErrorCodeInfo)

Path to a local JSON error-code list to read instead of downloading Uri. For compatibility with the old -LocalJSONFilePath switch-like use, a value that is not an existing file reads .\\ErrorCodes.json from the current folder and writes a warning.

- Type: `String`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No
- Aliases: `LocalJSONFilePath`

#### -Uri (Get-WindowsErrorCodeInfo)

URL of the JSON list to download. Defaults to a public gist (WindowsErrorCode.JSON on gist.githubusercontent.com).

- Type: `String`
- Mandatory: No
- Position: 2
- Default value: `"https://gist.githubusercontent.com/PrateekKumarSingh/72e5deda930831f0bb41a3518d2464e1/raw/ce98cc4120066b53ae738abf7d38668980cbaafd/WindowsErrorCode.JSON"`
- Pipeline input: No
- Aliases: `GithubJSONUrl`

### Examples (Get-WindowsErrorCodeInfo)

#### Example 1 (Get-WindowsErrorCodeInfo)

```powershell
Get-WindowsErrorCodeInfo -ExitCode 5
```

Downloads the list and returns any entries whose exitCode is 5.

#### Example 2 (Get-WindowsErrorCodeInfo)

```powershell
Get-WindowsErrorCodeInfo -ExitCode 1603 -Path .\ErrorCodes.json
```

Reads the local list instead of downloading it and returns any entries whose exitCode is 1603.
