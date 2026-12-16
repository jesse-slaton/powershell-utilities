# GetTZConfiguration

<!-- Generated from the comment-based help in Scripts/Network/GetTZConfiguration.ps1. Edit the help there, not this page. -->

Reports the automatic time zone and NTP settings as one pipe-delimited line.

Script: [`Scripts/Network/GetTZConfiguration.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Network/GetTZConfiguration.ps1)

## Description

```text
Reads, from the 64-bit view of HKLM:
- CapabilityAccessManager\ConsentStore\location Value (True when it is "Allow");
- W32Time\Parameters Type (True when it is "NTP");
- W32Time\Parameters NtpServer (True when it is exactly "time.windows.com,0x9");
and the StartType and Status of the tzautoupdate service.
```

Outputs one line in this form: &lt;StartType&gt;\|&lt;Status&gt;\|&lt;LocationAllowed&gt;\|&lt;TypeIsNTP&gt;\|&lt;NtpServerMatches&gt; where the last three fields are True or False. Changes nothing.

## Syntax

```powershell
GetTZConfiguration.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
.\GetTZConfiguration.ps1
```

Outputs a line such as &lt;StartType&gt;\|&lt;Status&gt;\|True\|True\|False.

## Notes

No admin rights needed. If one of the registry keys is missing, OpenSubKey returns nothing and the GetValue call on it fails with a "null-valued expression" error. That error stops only that statement, so the script continues: the matching field is empty and the line is still written. Works in PowerShell 7. EnableTimeZoneUpdate.ps1 and EnableNTPClient.ps1 change the settings it checks.
