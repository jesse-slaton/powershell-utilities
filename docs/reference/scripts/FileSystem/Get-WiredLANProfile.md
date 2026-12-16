# Get-WiredLANProfile

<!-- Generated from the comment-based help in Scripts/FileSystem/Get-WiredLANProfile.ps1. Edit the help there, not this page. -->

Outputs the 802.1X settings of the first wired LAN profile and the dot3svc status.

Script: [`Scripts/FileSystem/Get-WiredLANProfile.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/FileSystem/Get-WiredLANProfile.ps1)

## Description

Checks the Wired AutoConfig service (dot3svc). If it is not running, the script sets it to start automatically and starts it (Set-Service -StartupType Automatic -Status Running), and throws "Check that dot3svc is running." if that fails. Supports -WhatIf and -Confirm for that service change; when it is skipped, the script writes nothing further and returns because netsh needs the service.

It then runs 'netsh lan show profiles', parses the text output into one object per profile, and writes the first profile as one line:

```text
    <ProfileOnInterface>|<Type>|<Enabled802_1x>|<Enforced802_1x>|<EAPType>|<AuthCredential802_1x>|<ServiceStatus>
```

ServiceStatus is the dot3svc status read before any start attempt. If netsh returns no profile, the script writes one warning and outputs nothing.

## Syntax

```powershell
Get-WiredLANProfile.ps1 [-WhatIf] [-Confirm] [<CommonParameters>]
```

## Examples

### Example 1

```powershell
.\Get-WiredLANProfile.ps1
```

&lt;InterfaceName&gt;\|&lt;Type&gt;\|Enabled\|&lt;Enforcement&gt;\|&lt;EAPType&gt;\|&lt;AuthCredential&gt;\|Running

## Notes

Requires administrator rights when dot3svc is not running (it changes the service startup type and starts it). The parser reads English netsh output. PowerShell 7.0 or later.
