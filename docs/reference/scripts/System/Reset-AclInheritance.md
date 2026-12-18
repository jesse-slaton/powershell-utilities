# Reset-AclInheritance

<!-- Generated from the comment-based help in Scripts/System/Reset-AclInheritance.ps1. Edit the help there, not this page. -->

Defines Reset-AclInheritance, a function that removes explicit ACEs and re-enables inheritance on this computer or on remote targets.

Script: [`Scripts/System/Reset-AclInheritance.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Reset-AclInheritance.ps1)

## Description

Running the script only defines Reset-AclInheritance and its helper; dot-source it (. .\\Reset-AclInheritance.ps1) to make the function available, then call it. Dot-sourcing changes nothing else in the calling scope: strict mode is set inside the function.

Reset-AclInheritance takes -Path, one or more file, folder or registry paths, also from the pipeline by value and by property name (FullName or PSPath). For each one it removes every explicit ACE, re-enables inheritance and repeats that for everything below a folder or key. Supports -WhatIf and -Confirm.

It also takes the target parameters of Invoke-Command: -ComputerName (WinRM, or SSH with -SSHTransport), -HostName (SSH) and -Session, with -Credential, -Port, -UseSSL, -ConfigurationName, -UserName, -KeyFilePath, -Subsystem and -ThrottleLimit. With a target, -Path names paths on the target and must be fully qualified, and all the paths, piped or given, are reset on each target in one connection. Its full help is shown by Get-Help Reset-AclInheritance after dot-sourcing.

## Syntax

```powershell
Reset-AclInheritance.ps1
```

## Examples

### Example 1

```powershell
. .\Reset-AclInheritance.ps1
Reset-AclInheritance -Path 'C:\temp' -WhatIf
```

Defines the function, then shows what resetting C:\\temp and its contents would change.

### Example 2

```powershell
. .\Reset-AclInheritance.ps1
'D:\Share', 'D:\Data' | Reset-AclInheritance -ComputerName FS01
```

Defines the function, then resets both folders on FS01 over WinRM.

## Notes

Requires administrator rights on the computer whose ACLs change.

## Function Reset-AclInheritance

Resets all non-inherited ACEs and re-enables inheritance on an object's ACL.

### Description (Reset-AclInheritance)

This function removes all non-inherited Access Control Entries (ACEs) from a file or folder's Access Control List (ACL) and re-enables inheritance. If the target is a container (folder), the function will recursively apply these changes to all child objects. This is equivalent to running 'icacls.exe /reset /t' but using PowerShell .NET classes for better error handling and integration. Accepts paths from the pipeline by value and by property name (FullName or PSPath), so Get-ChildItem output can be piped in.

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget). -Path then names paths on the target: each must be a full drive path such as C:\\Data, a registry path such as HKLM:\\Software\\Example, or a provider-qualified path such as Registry::HKEY\_LOCAL\_MACHINE\\Software\\Example, and anything else is refused before any connection is made. Paths piped in are collected and sent together, so every target is reached once. A target that cannot be reached writes an error and the others still run. An error that would stop a local run is written as an error for that target; -ErrorAction Stop makes it stop the run. A missing path is the one difference: here it is reported and the run goes on, but with a target and -ErrorAction Stop it ends that target's run, and the paths the target has already reset stay reset. -WhatIf, -Confirm and -Verbose apply on each target: the preview or question names the target.

### Syntax (Reset-AclInheritance)

```powershell
Reset-AclInheritance [-Path] <String[]> [-WhatIf] [-Confirm] [<CommonParameters>]
Reset-AclInheritance [-Path] <String[]> -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Reset-AclInheritance [-Path] <String[]> [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Reset-AclInheritance [-Path] <String[]> -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
Reset-AclInheritance [-Path] <String[]> -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [-WhatIf] [-Confirm] [<CommonParameters>]
```

### Parameters (Reset-AclInheritance)

#### -Path (Reset-AclInheritance)

One or more paths to the files or folders to reset. This parameter is mandatory. Supports both file system paths and registry paths. Accepts pipeline input by value and by property name; objects such as Get-ChildItem output bind through FullName or PSPath. With a remote target, a fully qualified path on the target.

- Type: `String[]`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: ByValue, ByPropertyName
- Aliases: `FullName`, `PSPath`
- Parameter sets: Local, ComputerName, SSHComputerName, HostName, Session

#### -ComputerName (Reset-AclInheritance)

The computers to change over WinRM, or over SSH with -SSHTransport.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName

#### -Credential (Reset-AclInheritance)

The account for the WinRM connection. Defaults to the current user.

- Type: `pscredential`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

#### -Port (Reset-AclInheritance)

The port for the WinRM or SSH connection. Defaults to the transport's default port.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName

#### -UseSSL (Reset-AclInheritance)

Connects over WinRM with HTTPS.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

#### -ConfigurationName (Reset-AclInheritance)

The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7, the endpoint that Enable-PSRemoting creates when it runs in PowerShell 7, because this function needs PowerShell 7 and the WinRM default is Windows PowerShell 5.1.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

#### -HostName (Reset-AclInheritance)

The computers to change over SSH. Each may be written user@host.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: HostName

#### -SSHTransport (Reset-AclInheritance)

With -ComputerName, connects over SSH instead of WinRM.

- Type: `switch`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName

#### -UserName (Reset-AclInheritance)

The account for the SSH connection. Defaults to the current user.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

#### -KeyFilePath (Reset-AclInheritance)

The private key file for the SSH connection.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

#### -Subsystem (Reset-AclInheritance)

The SSH subsystem that hosts PowerShell on the target. Defaults to powershell.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

#### -Session (Reset-AclInheritance)

Sessions you opened with New-PSSession. They are used as they are and left open.

- Type: `System.Management.Automation.Runspaces.PSSession[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Session

#### -ThrottleLimit (Reset-AclInheritance)

The most targets to connect to and run on at once. Defaults to 32.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName, Session

### Inputs (Reset-AclInheritance)

System.String System.IO.FileInfo Paths, or objects with FullName or PSPath properties, such as Get-ChildItem output.

### Examples (Reset-AclInheritance)

#### Example 1 (Reset-AclInheritance)

```powershell
Reset-AclInheritance -Path "C:\temp"
```

Resets ACL inheritance for the C:\\temp folder and all its contents.

#### Example 2 (Reset-AclInheritance)

```powershell
Reset-AclInheritance -Path "C:\MyFile.txt" -Verbose
```

Resets ACL inheritance for a single file with detailed progress output.

#### Example 3 (Reset-AclInheritance)

```powershell
Reset-AclInheritance -Path "C:\SecureFolder" -WhatIf
```

Shows what would happen if you reset the ACL without actually making changes.

#### Example 4 (Reset-AclInheritance)

```powershell
'C:\temp', 'C:\SecureFolder' | Reset-AclInheritance
```

Resets ACL inheritance for both folders.

#### Example 5 (Reset-AclInheritance)

```powershell
Reset-AclInheritance -Path 'D:\Share' -ComputerName FS01, FS02 -Credential (Get-Credential)
```

Resets D:\\Share and its contents on FS01 and FS02 over WinRM.

#### Example 6 (Reset-AclInheritance)

```powershell
Reset-AclInheritance -Path 'HKLM:\Software\Contoso' -HostName admin@FS01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf
```

Shows what would change under the key on FS01, over SSH, and changes nothing. Needs PowerShell 7 here and on FS01.

### Notes (Reset-AclInheritance)

Author: System Administrator Purpose: ACL management and security remediation Requires: Administrator privileges, SeBackupPrivilege and SeRestorePrivilege recommended Similar to: icacls.exe &lt;Path&gt; /reset /t

Remote targets need the repository's Modules folder next to Scripts on this computer, and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint, and use an account that is an administrator on the target. SSH needs the powershell SSH subsystem configured on the target.

### Related links (Reset-AclInheritance)

- Get-Acl Set-Acl

## Function Write-SecurityDescriptor

Writes a security descriptor back to a path through Set-Acl.

### Description (Write-SecurityDescriptor)

Wraps Set-Acl so tests can replace it with a plain object: the real Set-Acl -AclObject parameter is typed as System.Security.AccessControl.ObjectSecurity, which a fake descriptor does not bind to. Reset-AclInheritance has already confirmed the change, so this helper performs no ShouldProcess check of its own.

### Syntax (Write-SecurityDescriptor)

```powershell
Write-SecurityDescriptor [[-Path] <string>] [[-AclObject] <object>] [<CommonParameters>]
```

### Parameters (Write-SecurityDescriptor)

#### -Path (Write-SecurityDescriptor)

The path whose security descriptor is written.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

#### -AclObject (Write-SecurityDescriptor)

The security descriptor to write.

- Type: `object`
- Mandatory: No
- Position: 1
- Default value: None
- Pipeline input: No

### Examples (Write-SecurityDescriptor)

#### Example 1 (Write-SecurityDescriptor)

```powershell
Write-SecurityDescriptor -Path 'C:\temp' -AclObject $descriptor
```

Writes the descriptor to the C:\\temp ACL.

#### Example 2 (Write-SecurityDescriptor)

```powershell
Write-SecurityDescriptor -Path 'HKLM:\Software\Example' -AclObject $descriptor
```

Writes the descriptor to a registry key ACL.

### Notes (Write-SecurityDescriptor)

Internal helper for Reset-AclInheritance.
