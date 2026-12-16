#Requires -Version 7.0

<#
.SYNOPSIS
    Tests whether web traffic is going through the Symantec (Broadcom) WSS/ThreatPulse proxy.

.DESCRIPTION
    Requests http://test.threatpulse.com and outputs True when the response contains the
    ThreatPulse "currently protecting your browser" text, otherwise False. If the request
    fails, it first outputs the HTTP status code of the failure (when there is one), then
    False.

.EXAMPLE
    .\Test-Threatpulse.ps1

    True

.NOTES
    Needs outbound HTTP access to test.threatpulse.com. No admin rights needed. The request
    times out after 30 seconds.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Development/Test-Threatpulse/
#>

[CmdletBinding()]
param ()

Set-StrictMode -Version 3.0

function Test-Threatpulse {
    <#
    .SYNOPSIS
        Tests whether web traffic is going through the Symantec (Broadcom) WSS/ThreatPulse proxy.

    .EXAMPLE
        Test-Threatpulse

        True
    #>
    [CmdletBinding()]
    param ()

    try {
        $threatpulseResponse = Invoke-RestMethod -Uri 'http://test.threatpulse.com' -TimeoutSec 30
    } catch {
        $exception = $_.Exception
        if ($null -ne $exception -and $exception.PSObject.Properties['Response']) {
            $response = $exception.Response
            if ($null -ne $response -and $response.PSObject.Properties['StatusCode']) {
                $statusCode = $response.StatusCode
                if ($null -ne $statusCode) {
                    Write-Output ([int]$statusCode)
                }
            }
        }
        $false
        return
    }
    $threatpulseResponse -match 'Threatpulse is currently protecting your browser from'
}

Test-Threatpulse
