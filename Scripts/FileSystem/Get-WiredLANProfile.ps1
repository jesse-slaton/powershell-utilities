<#
.SYNOPSIS
    Outputs the 802.1X settings of the first wired LAN profile and the dot3svc status.

.DESCRIPTION
    Checks the Wired AutoConfig service (dot3svc). If it is not running, the script sets
    it to start automatically and starts it (Set-Service -StartupType Automatic -Status
    Running), and throws "Check that dot3svc is running." if that fails. Supports -WhatIf
    and -Confirm for that service change; when it is skipped, the script writes nothing
    further and returns because netsh needs the service.

    It then runs 'netsh lan show profiles', parses the text output into one object per
    profile, and writes the first profile as one line:

        <ProfileOnInterface>|<Type>|<Enabled802_1x>|<Enforced802_1x>|<EAPType>|<AuthCredential802_1x>|<ServiceStatus>

    ServiceStatus is the dot3svc status read before any start attempt. If netsh returns
    no profile, the script writes one warning and outputs nothing.

.EXAMPLE
    .\Get-WiredLANProfile.ps1

    <InterfaceName>|<Type>|Enabled|<Enforcement>|<EAPType>|<AuthCredential>|Running

.NOTES
    Requires administrator rights when dot3svc is not running (it changes the service
    startup type and starts it). The parser reads English netsh output. PowerShell 7.0
    or later.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/FileSystem/Get-WiredLANProfile/
#>

#Requires -Version 7.0
[CmdletBinding(SupportsShouldProcess)]
param ()

Set-StrictMode -Version 3.0

# The comment-based help above describes this script, not the function below.
function ConvertFrom-NetshProfiles {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [AllowNull()]
        [array]$Profiles
    )
    $hash = [ordered]@{}
    foreach ($line in $Profiles) {
        if ($null -eq $line) { continue }
        if ($line -notmatch "=======================================================================") {
            switch -Regex ($line) {
                '^Profile on interface\s+(?<ProfileOnInterface>.*$)' { $hash.ProfileOnInterface = $Matches.ProfileOnInterface; break }
                '^Applied:\s+(?<Applied>.*$)' { $hash.Applied = $Matches.Applied; break }
                '\s*Profile version\s*:\s+(?<ProfileVersion>.*$)' { $hash.ProfileVersion = $Matches.ProfileVersion; break }
                '\s{4,}Type\s*:\s+(?<Type>.*$)' { $hash.Type = $Matches.Type; break }
                '\s*AutoConfig Version\s*:\s+(?<AutoConfigVersion>.*$)' { $hash.AutoConfigVersion = $Matches.AutoConfigVersion; break }
                '\s*802\.1x\s*:\s+(?<Enforced802_1x>(?!Enabled).*$)' { $hash.Enforced802_1x = $Matches.Enforced802_1x; break }
                '\s*802\.1x\s*:\s+(?<Enabled802_1x>.*$)' { $hash.Enabled802_1x = $Matches.Enabled802_1x; break }
                '\s*EAP type\s*:\s+(?<EAPType>.*$)' { $hash.EAPType = $Matches.EAPType; break }
                '\s*802\.1X auth credential\s*:\s+(?<AuthCredential802_1x>.*$)' { $hash.AuthCredential802_1x = $Matches.AuthCredential802_1x; break }
                '\s*Cache user information\s*:\s+(?<CacheUserInformation>.*$)' { $hash.CacheUserInformation = $Matches.CacheUserInformation; Write-Output (New-Object psobject -Property $hash); break }
                default { break }
            }
        }
    }
}

function Get-WiredLANProfile {
    <#
    .SYNOPSIS
        Outputs the 802.1X settings of the first wired LAN profile and the dot3svc status.

    .DESCRIPTION
        Reads the dot3svc status, starts the service when it is not running, runs
        'netsh lan show profiles' and writes the first profile as one pipe-delimited line.
        Supports -WhatIf and -Confirm for the service start.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param ()

    $serviceName = 'dot3svc'
    $serviceStatus = (Get-Service -Name $serviceName).Status
    if ($serviceStatus -ne 'Running') {
        try {
            if (-not $PSCmdlet.ShouldProcess($serviceName, 'set the service to start automatically and start it')) {
                return
            }
        } catch {
            # A non-interactive -Confirm cannot prompt; report it and change nothing.
            Write-Error -ErrorRecord $_
            return
        }
        try {
            Set-Service -Name $serviceName -StartupType Automatic -Status Running -ErrorAction Stop -Confirm:$false
        } catch {
            throw "Check that $serviceName is running."
        }
    }

    $dot1x = @(ConvertFrom-NetshProfiles -Profiles (& netsh lan show profiles))
    if ($dot1x.Count -eq 0) {
        Write-Warning 'No wired LAN profile was found.'
        return
    }

    $profile = $dot1x[0]
    $values = foreach ($field in 'ProfileOnInterface', 'Type', 'Enabled802_1x', 'Enforced802_1x', 'EAPType', 'AuthCredential802_1x') {
        $property = $profile.PSObject.Properties[$field]
        if ($property) { $property.Value } else { '' }
    }
    ($values + $serviceStatus) -join '|'
}

Get-WiredLANProfile
