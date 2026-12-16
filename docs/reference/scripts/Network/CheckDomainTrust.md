# CheckDomainTrust

<!-- Generated from the comment-based help in Scripts/Network/CheckDomainTrust.ps1. Edit the help there, not this page. -->

Tests the computer's secure channel to its domain when domain controller SRV records resolve.

Script: [`Scripts/Network/CheckDomainTrust.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Network/CheckDomainTrust.ps1)

## Description

Looks up the \_ldap.\_tcp.dc.\_msdcs SRV records for the domain named by -DomainName, or for the domain the computer is joined to when -DomainName is not given. If any record resolves, runs nltest /sc\_verify:&lt;domain&gt; and outputs True when the secure channel and trust verification both succeed, False when nltest runs but reports any error status (such as ERROR\_ACCESS\_DENIED from the domain controller), or False when nltest fails with a broken trust (ERROR\_NO\_LOGON\_SERVERS, ERROR\_NO\_TRUST\_LSA\_SECRET, ERROR\_NO\_TRUST\_SAM\_ACCOUNT, ERROR\_TRUSTED\_DOMAIN\_FAILURE or ERROR\_TRUSTED\_RELATIONSHIP\_FAILURE). If nothing resolves, outputs the string "Unable to resolve domain controller addresses."

Any other nltest result (for example access denied when not run as administrator, or an unknown domain) is a terminating error that quotes the nltest output, so a failure to check is never reported as True or False.

Never repairs the channel (no /sc\_reset). Changes nothing.

## Syntax

```powershell
CheckDomainTrust.ps1 [[-DomainName] <string>] [<CommonParameters>]
```

## Parameters

### -DomainName

DNS name of the domain to check, such as corp.contoso.com. Defaults to the domain the computer is joined to; without -DomainName the script stops with an error when the computer is not joined to a domain.

- Type: `string`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

## Examples

### Example 1

```powershell
.\CheckDomainTrust.ps1
```

Checks the secure channel to the domain this computer is joined to.

### Example 2

```powershell
.\CheckDomainTrust.ps1 -DomainName corp.contoso.com
```

Outputs True when the secure channel is healthy, False when it is broken, or the resolution message when no domain controller is found.

## Notes

Requires a domain-joined computer, DNS access to the domain and administrator rights (nltest /sc\_verify needs them). Uses nltest.exe instead of Test-ComputerSecureChannel, which PowerShell 7 does not have, so it runs on Windows PowerShell 5.1 and PowerShell 7. Resolve-DnsName needs the DnsClient module (Windows 8 / Server 2012 or later).
