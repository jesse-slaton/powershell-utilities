# Get-OSArchitecture

<!-- Generated from the comment-based help in Scripts/System/Get-OSArchitecture.ps1. Edit the help there, not this page. -->

Reports whether the operating system of this computer, or of remote computers, is 64-bit or 32-bit.

Script: [`Scripts/System/Get-OSArchitecture.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/System/Get-OSArchitecture.ps1)

## Description

Reads the Win32\_Processor class (root/cimv2) with Get-CimInstance, takes the AddressWidth of the processor whose DeviceID is CPU0, and writes one string to the output: AMD64 when the width is 64, x86 when it is 32, and Unknown for any other value (including when no CPU0 instance is returned). It changes nothing.

The script defines the Get-OSArchitecture function and then calls it, so running the file produces the result directly.

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same function on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget) and writes one string per target, with PSComputerName set to the target. A target that cannot be reached writes an error and the others still run.

## Syntax

```powershell
Get-OSArchitecture.ps1 [<CommonParameters>]
Get-OSArchitecture.ps1 -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Get-OSArchitecture.ps1 [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Get-OSArchitecture.ps1 -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [<CommonParameters>]
Get-OSArchitecture.ps1 -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
```

## Parameters

### -ComputerName

The computers to check over WinRM, or over SSH with -SSHTransport.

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

The WinRM session configuration (endpoint) on the target. Defaults to the WinRM default, which is Windows PowerShell 5.1.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

### -HostName

The computers to check over SSH. Each may be written user@host.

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

Sessions you opened with New-PSSession. They are used as they are and left open.

- Type: `System.Management.Automation.Runspaces.PSSession[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Session

### -ThrottleLimit

The most targets to connect to and run on at once. Defaults to 32.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName, Session

## Examples

### Example 1

```powershell
.\Get-OSArchitecture.ps1
```

AMD64

### Example 2

```powershell
.\Get-OSArchitecture.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)
```

Checks PC01 and PC02 over WinRM. Each result has PSComputerName set to the target.

### Example 3

```powershell
.\Get-OSArchitecture.ps1 -HostName admin@server01 -KeyFilePath ~/.ssh/id_ed25519
```

Checks server01 over SSH. Needs PowerShell 7 here and on server01.

## Notes

Requires Windows and the CIM cmdlets (Windows PowerShell 3.0 or later, or PowerShell 7 on Windows). No admin rights needed on this computer.

AddressWidth reports the width the operating system runs at, so a 32-bit Windows on a 64-bit processor reports x86. A 64-bit ARM system would also report AMD64, because only the address width is checked.

If the CIM query fails, the function throws a terminating error. It ends the script, not the PowerShell session; run with powershell.exe -File, the process exit code is 1. On a remote target the failure is written as an error for that target and the script goes on, so its exit code can be 0; -ErrorAction Stop makes the failure end the script.

Remote targets need Windows PowerShell 5.1 or PowerShell 7 here, with the repository's Modules folder next to Scripts. Over WinRM, each target needs PowerShell remoting enabled (Enable-PSRemoting); the default endpoint (Windows PowerShell 5.1) is enough. Use an account that is an administrator on the target: membership in Remote Management Users opens the session, but the CIM query is then refused with "Access denied". SSH needs PowerShell 7 on both ends, with the powershell SSH subsystem configured on the target.
