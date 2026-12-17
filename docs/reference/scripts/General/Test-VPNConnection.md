# Test-VPNConnection

<!-- Generated from the comment-based help in Scripts/General/Test-VPNConnection.ps1. Edit the help there, not this page. -->

Defines Test-VPNConnection, a function that checks for an active VPN connection on this computer or on remote targets.

Script: [`Scripts/General/Test-VPNConnection.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Test-VPNConnection.ps1)

## Description

Running the script only defines the Test-VPNConnection function (and the helper it uses); dot-source it (. .\\Test-VPNConnection.ps1) to make the function available, then call it. Dot-sourcing also turns on Set-StrictMode -Version 3.0 in the calling scope.

Test-VPNConnection returns \$true when an IP-enabled, non-physical network adapter matches its criteria, and \$false otherwise, also when the CIM query fails. The criteria are -NotMatchAdapterDescription, -LikeAdapterDescription, -LikeAdapterDNSDomain, -LikeAdapterDHCPServer and -LikeAdapterDefaultGateway, which also bind by position in that order; -DisplayNetworkAdapterTable writes the adapter tables. Read-only.

It also takes the target parameters of Invoke-Command: -ComputerName (WinRM, or SSH with -SSHTransport), -HostName (SSH) and -Session, with -Credential, -Port, -UseSSL, -ConfigurationName, -UserName, -KeyFilePath, -Subsystem and -ThrottleLimit. With a target it sends itself to each one through Invoke-ScriptOnTarget (Modules/RemoteTarget), runs there with the criteria given, and returns one result per target with PSComputerName set. Over WinRM it uses the PowerShell.7 endpoint unless -ConfigurationName names another. Its full help is shown by Get-Help Test-VPNConnection after dot-sourcing.

## Syntax

```powershell
Test-VPNConnection.ps1 [<CommonParameters>]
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
