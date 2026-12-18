# Invoke-ScriptOnTarget

<!-- Generated from the comment-based help in Modules/RemoteTarget/Public/Invoke-ScriptOnTarget.ps1. Edit the help there, not this page. -->

Runs a script block on the local computer, or on remote computers over WinRM or SSH.

Module: [RemoteTarget](index.md). Source: [`Modules/RemoteTarget/Public/Invoke-ScriptOnTarget.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Modules/RemoteTarget/Public/Invoke-ScriptOnTarget.ps1)

## Description

Takes the target parameters of Invoke-Command, so a script that forwards them offers the same -ComputerName, -HostName and -Session parameters as the native cmdlets:

```text
- No target parameter: runs the script block in this process, with -ArgumentList as its
  arguments. The output is the script block's output, unchanged.
- -ComputerName: opens one WinRM session per name with New-PSSession, runs the script
  block in them with Invoke-Command, and removes those sessions afterward, also when the
  script block fails.
- -HostName, or -ComputerName with -SSHTransport: the same over SSH. SSH remoting needs
  PowerShell 7 on this computer and on the target, so on Windows PowerShell 5.1 this
  throws instead of falling back to WinRM.
- -Session: runs in sessions the caller opened and leaves them open.
- -BoundParameters: takes the caller's $PSBoundParameters, keeps only the target
  parameters above (ignoring the rest and any switch set to $false) and runs with them.
```

Remote output carries PSComputerName, as Invoke-Command output does. A target that cannot be reached, or on which the script block throws, writes an error and the other targets still run, however many there are, unless -ErrorAction makes that error stop the command; the sessions that did open are removed either way. A module does not see a calling script's \$ErrorActionPreference, so a script passes it as -ErrorAction. The script block runs on the target, so it must not call functions or modules that exist only on this computer; pass a repo module with -Module and the helper builds it in memory there. It gets its inputs from -ArgumentList, not from \$using: variables, which do not work on the local path.

## Syntax

```powershell
Invoke-ScriptOnTarget [-ScriptBlock] <scriptblock> [-ArgumentList <object[]>] [-Module <string[]>] [<CommonParameters>]
Invoke-ScriptOnTarget [-ScriptBlock] <scriptblock> [-ArgumentList <object[]>] [-Module <string[]>] -BoundParameters <System.Collections.IDictionary> [<CommonParameters>]
Invoke-ScriptOnTarget [-ScriptBlock] <scriptblock> [-ArgumentList <object[]>] [-Module <string[]>] -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Invoke-ScriptOnTarget [-ScriptBlock] <scriptblock> [-ArgumentList <object[]>] [-Module <string[]>] [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Invoke-ScriptOnTarget [-ScriptBlock] <scriptblock> [-ArgumentList <object[]>] [-Module <string[]>] -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [<CommonParameters>]
Invoke-ScriptOnTarget [-ScriptBlock] <scriptblock> [-ArgumentList <object[]>] [-Module <string[]>] -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
```

## Parameters

### -ScriptBlock

The code to run. It receives -ArgumentList as its arguments.

- Type: `scriptblock`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

### -ArgumentList

The arguments passed to the script block, in order.

- Type: `object[]`
- Mandatory: No
- Position: Named
- Default value: `@()`
- Pipeline input: No

### -Module

The path, on this computer, of each repo module manifest (.psd1) whose functions the script block needs on a remote target, for example Modules/SupportPath/SupportPath.psd1. Each module must be in the standard layout (README.md, "Module layout standard"). The helper sends the module source into the session and builds it in memory there, so nothing is installed on the target, and removes it afterward. On the target it checks the manifest's PowerShellVersion, CompatiblePSEditions and RequiredModules (by name) against the endpoint and refuses a mismatch with a message naming the module, what it needs and the remedy. The paths are also validated on the local path, where the calling script imports its modules itself and the helper does not. Needs a FullLanguage endpoint: a JEA endpoint refuses the wrapper before it can report anything, while a ConstrainedLanguage endpoint gets an error saying -Module needs FullLanguage. Inside a delivered module file \$PSScriptRoot is empty, so a module that needs a path must take it from -ArgumentList. Aliases listed in AliasesToExport are exported.

- Type: `string[]`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No

### -ComputerName

The computers to run on over WinRM, or over SSH with -SSHTransport. Scripts that used -Computer or -Server keep those names as aliases of their own -ComputerName.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName

### -Credential

The account for the WinRM connection. Defaults to the current user.

- Type: `pscredential`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -Port

The port for the WinRM or SSH connection. Defaults to the transport's default port.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName

### -UseSSL

Connects over WinRM with HTTPS.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -ConfigurationName

The WinRM session configuration (endpoint) on the target, for example a JEA endpoint.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -HostName

The computers to run on over SSH. Each may be written user@host.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: HostName

### -SSHTransport

With -ComputerName, connects over SSH instead of WinRM.

- Type: `switch`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName

### -UserName

The account for the SSH connection. Defaults to the current user.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

### -KeyFilePath

The private key file for the SSH connection.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

### -Subsystem

The SSH subsystem that hosts PowerShell on the target. Defaults to powershell.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

### -Session

Sessions the caller opened. They are used as they are and never removed.

- Type: `System.Management.Automation.Runspaces.PSSession[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Session

### -ThrottleLimit

The most targets to connect to and run on at once. Defaults to the Invoke-Command default (32).

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName, Session

### -BoundParameters

The caller's \$PSBoundParameters. Only the target parameters of this command are used; every other key is ignored, so a script can forward all of its parameters in one call.

- Type: `System.Collections.IDictionary`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: BoundParameters

## Examples

### Example 1

```powershell
Invoke-ScriptOnTarget -ScriptBlock { Get-Service -Name WinRM }
```

Runs on the local computer. The output is the same as running Get-Service directly.

### Example 2

```powershell
Invoke-ScriptOnTarget -ComputerName PC01, PC02 -Credential $cred -ScriptBlock {
    param($Name)
    Get-Service -Name $Name
} -ArgumentList 'WinRM'
```

Opens WinRM sessions to PC01 and PC02, runs the script block in both, and removes the sessions. Each result has a PSComputerName property.

### Example 3

```powershell
Invoke-ScriptOnTarget -HostName admin@server01 -KeyFilePath ~/.ssh/id_ed25519 -ScriptBlock { $PSVersionTable.PSVersion }
```

Runs over SSH. Needs PowerShell 7 here and on server01.

### Example 4

```powershell
Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $Name -BoundParameters $PSBoundParameters
```

Inside a script with the standard target parameters: runs locally when the user gave none, and on the targets the user named otherwise.

### Example 5

```powershell
Invoke-ScriptOnTarget -ComputerName PC01 -Module ./Modules/SupportPath/SupportPath.psd1 -ScriptBlock {
    param($Folder)
    Resolve-SupportPath -Kind Support -Path $Folder
} -ArgumentList 'D:\Reports'
```

Sends the SupportPath module source to PC01, builds it in memory there, and runs the script block against it. Nothing is installed on PC01.

## Notes

Windows PowerShell 5.1 or PowerShell 7. WinRM needs PowerShell remoting enabled on each target and an account allowed to use it. SSH needs PowerShell 7 on both ends, with the powershell SSH subsystem configured on the target. Part of the RemoteTarget module.

## Related links

- Invoke-Command
- New-PSSession
