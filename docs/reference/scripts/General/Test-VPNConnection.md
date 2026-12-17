# Test-VPNConnection

<!-- Generated from the comment-based help in Scripts/General/Test-VPNConnection.ps1. Edit the help there, not this page. -->

Defines Test-VPNConnection, a function that checks for an active VPN connection on this computer or on remote targets.

Script: [`Scripts/General/Test-VPNConnection.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Test-VPNConnection.ps1)

## Description

Running the script only defines the Test-VPNConnection function (and the helper it uses); dot-source it (. .\\Test-VPNConnection.ps1) to make the function available, then call it. Dot-sourcing changes nothing else in the calling scope: strict mode is set inside the function.

Test-VPNConnection returns \$true when an IP-enabled, non-physical network adapter matches its criteria, and \$false otherwise, also when the CIM query fails. The criteria are -NotMatchAdapterDescription, -LikeAdapterDescription, -LikeAdapterDNSDomain, -LikeAdapterDHCPServer and -LikeAdapterDefaultGateway, which also bind by position in that order; -DisplayNetworkAdapterTable writes the adapter tables. Read-only.

It also takes the target parameters of Invoke-Command: -ComputerName (WinRM, or SSH with -SSHTransport), -HostName (SSH) and -Session, with -Credential, -Port, -UseSSL, -ConfigurationName, -UserName, -KeyFilePath, -Subsystem and -ThrottleLimit. With a target it sends itself to each one through Invoke-ScriptOnTarget (Modules/RemoteTarget), runs there with the criteria given, and returns one result per target with PSComputerName set. Over WinRM it uses the PowerShell.7 endpoint unless -ConfigurationName names another. Its full help is shown by Get-Help Test-VPNConnection after dot-sourcing.

## Syntax

```powershell
Test-VPNConnection.ps1
```

## Examples

### Example 1

```powershell
. .\Test-VPNConnection.ps1
Test-VPNConnection
```

Defines the function, then checks this computer for an active VPN connection.

### Example 2

```powershell
. .\Test-VPNConnection.ps1
Test-VPNConnection -ComputerName PC01, PC02
```

Defines the function, then checks PC01 and PC02 over WinRM.

## Notes

Requires Windows (Win32\_NetworkAdapter and Win32\_NetworkAdapterConfiguration through CIM) and PowerShell 7. No admin rights or modules needed for a local check. Remote targets need the repository's Modules folder next to Scripts on this computer.

## Function Write-ColoredInformation

Writes a line in a color to the information stream, which the console shows as it shows Write-Host output.

### Description (Write-ColoredInformation)

Write-Host is banned by STANDARDS.md rule 3. This writes the kind of record Write-Host writes (a HostInformationMessage, shown even when \$InformationPreference is SilentlyContinue), so the adapter tables still reach the console in color, also from a remote target, and a caller can still capture them with 6&gt;. Like Write-Host it keeps the console's background color, and -InformationAction Ignore silences it.

### Syntax (Write-ColoredInformation)

```powershell
Write-ColoredInformation [-Message] <string> [-ForegroundColor] <System.ConsoleColor> [<CommonParameters>]
```

### Parameters (Write-ColoredInformation)

#### -Message (Write-ColoredInformation)

The text to write.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

#### -ForegroundColor (Write-ColoredInformation)

The text color.

- Type: `System.ConsoleColor`
- Mandatory: Yes
- Position: 1
- Default value: None
- Pipeline input: No

### Examples (Write-ColoredInformation)

#### Example 1 (Write-ColoredInformation)

```powershell
Write-ColoredInformation -Message 'All network adapters:' -ForegroundColor Magenta
```

Writes the line in magenta.

### Notes (Write-ColoredInformation)

Internal helper for Test-VPNConnection.

## Function Test-VPNConnection

Check to see if there is an active VPN connection.

### Description (Test-VPNConnection)

```text
Check to see if there is an active VPN connection by using the Win32_NetworkAdapter and the
 Win32_NetworkAdapterConfiguration WMI classes.
Returns $true when an IP-enabled, non-physical adapter that is not excluded matches one of
 the Like* criteria (checked in precedence order), and $false otherwise or on a CIM error.
 Read-only.
```

With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget) and writes one result per target, with PSComputerName set to the target. The criteria parameters are sent to each target. A target that cannot be reached writes an error and the others still run. An error that would stop a local run is written as an error for that target; -ErrorAction Stop makes it stop the run.

### Syntax (Test-VPNConnection)

```powershell
Test-VPNConnection [[-NotMatchAdapterDescription] <string[]>] [[-LikeAdapterDescription] <string[]>] [[-LikeAdapterDNSDomain] <string[]>] [[-LikeAdapterDHCPServer] <string[]>] [[-LikeAdapterDefaultGateway] <string[]>] [-DisplayNetworkAdapterTable] [<CommonParameters>]
Test-VPNConnection [[-NotMatchAdapterDescription] <string[]>] [[-LikeAdapterDescription] <string[]>] [[-LikeAdapterDNSDomain] <string[]>] [[-LikeAdapterDHCPServer] <string[]>] [[-LikeAdapterDefaultGateway] <string[]>] [-DisplayNetworkAdapterTable] -ComputerName <string[]> [-Credential <pscredential>] [-Port <int>] [-UseSSL] [-ConfigurationName <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Test-VPNConnection [[-NotMatchAdapterDescription] <string[]>] [[-LikeAdapterDescription] <string[]>] [[-LikeAdapterDNSDomain] <string[]>] [[-LikeAdapterDHCPServer] <string[]>] [[-LikeAdapterDefaultGateway] <string[]>] [-DisplayNetworkAdapterTable] [-Port <int>] -HostName <string[]> [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
Test-VPNConnection [[-NotMatchAdapterDescription] <string[]>] [[-LikeAdapterDescription] <string[]>] [[-LikeAdapterDNSDomain] <string[]>] [[-LikeAdapterDHCPServer] <string[]>] [[-LikeAdapterDefaultGateway] <string[]>] [-DisplayNetworkAdapterTable] -Session <System.Management.Automation.Runspaces.PSSession[]> [-ThrottleLimit <int>] [<CommonParameters>]
Test-VPNConnection [[-NotMatchAdapterDescription] <string[]>] [[-LikeAdapterDescription] <string[]>] [[-LikeAdapterDNSDomain] <string[]>] [[-LikeAdapterDHCPServer] <string[]>] [[-LikeAdapterDefaultGateway] <string[]>] [-DisplayNetworkAdapterTable] -ComputerName <string[]> [-Port <int>] -SSHTransport [-UserName <string>] [-KeyFilePath <string>] [-Subsystem <string>] [-ThrottleLimit <int>] [<CommonParameters>]
```

### Parameters (Test-VPNConnection)

#### -NotMatchAdapterDescription (Test-VPNConnection)

```text
Excludes on the network adapter description field using regex matching. Precedence order: 0.
Following WAN Miniport adapters are used for Microsoft Remote Access based VPN
 so are not excluded by default: L2TP, SSTP, IKEv2, PPTP
```

- Type: `string[]`
- Mandatory: No
- Position: 0
- Default value: `('^WAN Miniport \(PPPOE\)', '^WAN Miniport \(IPv6\)', '^WAN Miniport \(Network Monitor\)', '^WAN Miniport \(IP\)', '^Microsoft 6to4 Adapter', '^Microsoft Virtual WiFi Miniport Adapter', '^Microsoft WiFi Direct Virtual Adapter', '^Microsoft ISATAP Adapter', '^Direct Parallel', '^Microsoft Kernel Debug Network Adapter', '^Microsoft Teredo', '^Packet Scheduler Miniport', '^VMware Virtual', '^vmxnet', 'VirtualBox', '^Bluetooth Device', '^RAS Async Adapter', 'USB')`
- Pipeline input: No

#### -LikeAdapterDescription (Test-VPNConnection)

Matches on the network adapter description field using wild card matching. Precedence order: 1.

- Type: `string[]`
- Mandatory: No
- Position: 1
- Default value: `('*vpn*', '*juniper*', '*check point*', '*cisco anyconnect*')`
- Pipeline input: No

#### -LikeAdapterDNSDomain (Test-VPNConnection)

Matches on the network adapter DNS Domain field using wild card matching. Precedence order: 2.

- Type: `string[]`
- Mandatory: No
- Position: 2
- Default value: `('*.*')`
- Pipeline input: No

#### -LikeAdapterDHCPServer (Test-VPNConnection)

Matches on the network adapter DHCP Server field using wild card matching. Precedence order: 3.

- Type: `string[]`
- Mandatory: No
- Position: 3
- Default value: None
- Pipeline input: No

#### -LikeAdapterDefaultGateway (Test-VPNConnection)

Matches on the network adapter Default Gateway field using wild card matching. Precedence order: 4.

- Type: `string[]`
- Mandatory: No
- Position: 4
- Default value: None
- Pipeline input: No

#### -DisplayNetworkAdapterTable (Test-VPNConnection)

```text
Logs the full list of network adapters and also the filtered list of possible VPN connection
 network adapters. The tables go to the information stream, as Write-Host output does, so
 a remote target's tables are shown here too.
```

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: `$false`
- Pipeline input: No

#### -ComputerName (Test-VPNConnection)

The computers to check over WinRM, or over SSH with -SSHTransport.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName

#### -Credential (Test-VPNConnection)

The account for the WinRM connection. Defaults to the current user.

- Type: `pscredential`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

#### -Port (Test-VPNConnection)

The port for the WinRM or SSH connection. Defaults to the transport's default port.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName

#### -UseSSL (Test-VPNConnection)

Connects over WinRM with HTTPS.

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

#### -ConfigurationName (Test-VPNConnection)

The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7, the endpoint that Enable-PSRemoting creates when it runs in PowerShell 7, because this function needs PowerShell 7 and the WinRM default is Windows PowerShell 5.1.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName

#### -HostName (Test-VPNConnection)

The computers to check over SSH. Each may be written user@host.

- Type: `string[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: HostName

#### -SSHTransport (Test-VPNConnection)

With -ComputerName, connects over SSH instead of WinRM.

- Type: `switch`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName

#### -UserName (Test-VPNConnection)

The account for the SSH connection. Defaults to the current user.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

#### -KeyFilePath (Test-VPNConnection)

The private key file for the SSH connection.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

#### -Subsystem (Test-VPNConnection)

The SSH subsystem that hosts PowerShell on the target. Defaults to powershell.

- Type: `string`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: SSHComputerName, HostName

#### -Session (Test-VPNConnection)

Sessions you opened with New-PSSession. They are used as they are and left open.

- Type: `System.Management.Automation.Runspaces.PSSession[]`
- Mandatory: Yes
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: Session

#### -ThrottleLimit (Test-VPNConnection)

The most targets to connect to and run on at once. Defaults to 32.

- Type: `int`
- Mandatory: No
- Position: Named
- Default value: None
- Pipeline input: No
- Parameter sets: ComputerName, SSHComputerName, HostName, Session

### Examples (Test-VPNConnection)

#### Example 1 (Test-VPNConnection)

```powershell
Test-VPNConnection
```

#### Example 2 (Test-VPNConnection)

```powershell
Test-VPNConnection -LikeAdapterDNSDomain '*corp.contoso.com' -DisplayNetworkAdapterTable
```

```text
The LikeAdapterDescription defaults are still checked first. If none of them matches, an
 adapter matches only when its DNS domain ends in corp.contoso.com (the default '*.*'
 accepts any dotted domain). Writes the adapter tables to the host so the criteria can
 be tuned.
```

#### Example 3 (Test-VPNConnection)

```powershell
Test-VPNConnection -ComputerName PC01, PC02 -Credential (Get-Credential)
```

Checks PC01 and PC02 over WinRM and returns one result for each.

#### Example 4 (Test-VPNConnection)

```powershell
Test-VPNConnection -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -LikeAdapterDescription '*wireguard*'
```

Checks PC01 over SSH for a WireGuard adapter. Needs PowerShell 7 here and on PC01.

### Notes (Test-VPNConnection)

```text
Requires Windows (Win32_NetworkAdapter and Win32_NetworkAdapterConfiguration through CIM).
No admin rights or modules needed. The script only defines Test-VPNConnection.
$allNetworkAdapterConfigTable contains all criteria for detecting VPN connections.
Try to choose criteria that:
  1) Uniquely identifies the network(s) of interest.
  2) Try not to rely on networking data that may change in future. For example, default gateways
     and DNS and DHCP addresses may change over time or there may be too many to match on.
     Try to use wildcard or regular expression matches if there is an available pattern
     to match multiple values on.
```

Remote targets need the repository's Modules folder next to Scripts on this computer, and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the PowerShell.7 endpoint. SSH needs the powershell SSH subsystem configured on the target.
