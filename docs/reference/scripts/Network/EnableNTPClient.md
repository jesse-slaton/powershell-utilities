# EnableNTPClient

<!-- Generated from the comment-based help in Scripts/Network/EnableNTPClient.ps1. Edit the help there, not this page. -->

Points the Windows Time service at time.windows.com, sets a 15-minute poll interval, and sets the service to start automatically.

Script: [`Scripts/Network/EnableNTPClient.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Network/EnableNTPClient.ps1)

## Description

```text
Writes these registry values:
- HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\Parameters NtpServer =
  "time.windows.com,0x9" (String)
- HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpClient
  SpecialPollInterval = 900 (DWORD, seconds)
Then sets the w32time service startup type to Automatic.
```

It does not change the Parameters Type value, and it does not start, restart or resync the service, so the new settings take effect only after the service next reads its configuration (for example after a restart). Produces no output.

## Syntax

```powershell
EnableNTPClient.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
.\EnableNTPClient.ps1
```

Applies the time server, poll interval and startup type.

## Notes

Requires administrator rights. Works in PowerShell 7. GetTZConfiguration.ps1 reports on these settings, as does GetWindowsTimeSettings-Package.ps1, now in jesse-slaton/tanium-powershell.
