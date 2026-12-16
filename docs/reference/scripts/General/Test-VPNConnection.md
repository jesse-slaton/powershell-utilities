# Test-VPNConnection

<!-- Generated from the comment-based help in Scripts/General/Test-VPNConnection.ps1. Edit the help there, not this page. -->

A function library: dot-source it to define `Test-VPNConnection`.

Script: [`Scripts/General/Test-VPNConnection.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Test-VPNConnection.ps1)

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

### Syntax (Test-VPNConnection)

```powershell
Test-VPNConnection [[-NotMatchAdapterDescription] <string[]>] [[-LikeAdapterDescription] <string[]>] [[-LikeAdapterDNSDomain] <string[]>] [[-LikeAdapterDHCPServer] <string[]>] [[-LikeAdapterDefaultGateway] <string[]>] [-DisplayNetworkAdapterTable] [<CommonParameters>]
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
 network adapters.
```

- Type: `switch`
- Mandatory: No
- Position: Named
- Default value: `$false`
- Pipeline input: No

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

### Notes (Test-VPNConnection)

```text
Requires Windows (Win32_NetworkAdapter and Win32_NetworkAdapterConfiguration through CIM).
No admin rights or modules needed. The script only defines Test-VPNConnection.
$AllNetworkAdapterConfigTable contains all criteria for detecting VPN connections.
Try to choose criteria that:
  1) Uniquely identifies the network(s) of interest.
  2) Try not to rely on networking data that may change in future. For example, default gateways
     and DNS and DHCP addresses may change over time or there may be too many to match on.
     Try to use wildcard or regular expression matches if there is an available pattern
     to match multiple values on.
```
