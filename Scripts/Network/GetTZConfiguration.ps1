<#
.SYNOPSIS
    Reports the automatic time zone and NTP settings as one pipe-delimited line.

.DESCRIPTION
    Reads, from the 64-bit view of HKLM:
    - CapabilityAccessManager\ConsentStore\location Value (True when it is "Allow");
    - W32Time\Parameters Type (True when it is "NTP");
    - W32Time\Parameters NtpServer (True when it is exactly "time.windows.com,0x9");
    and the StartType and Status of the tzautoupdate service.

    Outputs one line in this form:
    <StartType>|<Status>|<LocationAllowed>|<TypeIsNTP>|<NtpServerMatches>
    where the last three fields are True or False. Changes nothing.

.EXAMPLE
    .\GetTZConfiguration.ps1

    Outputs a line such as <StartType>|<Status>|True|True|False.

.NOTES
    No admin rights needed. If one of the registry keys is missing, OpenSubKey returns
    nothing and the GetValue call on it fails with a "null-valued expression" error.
    That error stops only that statement, so the script continues: the matching field
    is empty and the line is still written. Works in PowerShell 7.
    EnableTimeZoneUpdate.ps1 and EnableNTPClient.ps1 change the settings it checks.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Network/GetTZConfiguration/
#>

#Requires -Version 7.0
[CmdletBinding()]
param ()

Set-StrictMode -Version 3.0

function Open-LocalMachineRegistry64 {
    <#
    .SYNOPSIS
        Opens the 64-bit view of HKEY_LOCAL_MACHINE for reading.
    #>
    [CmdletBinding()]
    param ()

    [Microsoft.Win32.RegistryKey]::OpenBaseKey('LocalMachine', 'Registry64')
}

function Get-TimeZoneConfiguration {
    <#
    .SYNOPSIS
        Returns the automatic time zone and NTP settings as one pipe-delimited line.
    #>
    [CmdletBinding()]
    param ()

    $wlsKeyPath = "SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\CapabilityAccessManager\\ConsentStore\\location"
    $ntpKeyPath = "SYSTEM\\CurrentControlSet\\Services\\W32Time\\Parameters"
    $ntpServerKeyPath = "SYSTEM\\CurrentControlSet\\Services\\W32Time\\Parameters"

    $reg = Open-LocalMachineRegistry64

    $wlsRegKey = $reg.OpenSubKey($wlsKeyPath)
    $ntpRegKey = $reg.OpenSubKey($ntpKeyPath)
    $ntpServerRegKey = $reg.OpenSubKey($ntpServerKeyPath)

    $wlsStatus = $wlsRegKey.GetValue('Value') -eq "Allow"
    $ntpStatus = $ntpRegKey.GetValue('Type') -eq "NTP"
    $ntpServerStatus = $ntpServerRegKey.GetValue('NtpServer') -eq "time.windows.com,0x9"

    $tzAutoUpdate = Get-Service -Name tzautoupdate | Select-Object -Property StartType, Status

    Write-Output "$($tzAutoUpdate.StartType)|$($tzAutoUpdate.Status)|$($wlsStatus)|$($ntpStatus)|$($ntpServerStatus)"
}

Get-TimeZoneConfiguration
