# Test-Threatpulse

<!-- Generated from the comment-based help in Scripts/Development/Test-Threatpulse.ps1. Edit the help there, not this page. -->

Tests whether web traffic is going through the Symantec (Broadcom) WSS/ThreatPulse proxy.

Script: [`Scripts/Development/Test-Threatpulse.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Development/Test-Threatpulse.ps1)

## Description

Requests <http://test.threatpulse.com> and outputs True when the response contains the ThreatPulse "currently protecting your browser" text, otherwise False. If the request fails, it first outputs the HTTP status code of the failure (when there is one), then False.

## Syntax

```powershell
Test-Threatpulse.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
.\Test-Threatpulse.ps1
```

True

## Notes

Needs outbound HTTP access to test.threatpulse.com. No admin rights needed. The request times out after 30 seconds.
