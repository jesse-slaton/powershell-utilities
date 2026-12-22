<#
.SYNOPSIS
    Defines Test-SoapData, which checks that a web response contains a SOAP envelope body.

.DESCRIPTION
    Running the script only defines the Test-SoapData function; it writes no output.
    Dot-source the script, then call the function.

    Test-SoapData -SoapData <response> casts the Content property of the object it is
    given (for example the result of Invoke-WebRequest) to [xml] and outputs $true when
    Envelope.Body has a value, otherwise $false. Content that is not valid XML makes the
    cast fail with an error. Read-only; it sends no request itself.

.EXAMPLE
    . .\Test-SoapData.ps1
    $response = Invoke-WebRequest -Uri $Uri -Method Post -Body $Envelope -ContentType 'text/xml' -UseBasicParsing
    Test-SoapData -SoapData $response

    Outputs True when the response holds a SOAP body.

.EXAMPLE
    . .\Test-SoapData.ps1
    Test-SoapData -SoapData ([pscustomobject]@{ Content = '<Envelope><Body><Ok/></Body></Envelope>' })

    True

.NOTES
    None. Making the SOAP request that produces the response needs network access to
    the service. Dot-sourcing the script sets strict mode -Version 3.0 in the caller's
    session.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Office/Test-SoapData/
#>

#Requires -Version 7.0
[CmdletBinding()]
param ()

Set-StrictMode -Version 3.0

# The comment-based help above describes this script, not the function below.
function Test-SoapData {
    <#
    .SYNOPSIS
        Checks that a web response contains a SOAP envelope body.

    .DESCRIPTION
        Casts the Content property of SoapData to [xml] and outputs $true when
        Envelope.Body has a value, otherwise $false. Content that is not valid XML makes
        the cast fail with an error.

    .PARAMETER SoapData
        Object with a Content property holding the response text, for example the result
        of Invoke-WebRequest.

    .EXAMPLE
        Test-SoapData -SoapData $response

        Outputs True when $response.Content holds a SOAP body.

    .EXAMPLE
        Test-SoapData -SoapData ([pscustomobject]@{ Content = '<Envelope><Body><Ok/></Body></Envelope>' })

        True

    .NOTES
        None.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Office/Test-SoapData/
    #>
    [cmdletbinding()]
    param (
        $SoapData
    )
    [xml]$SoapDataXml = ($SoapData).Content
    $envelopeProperty = if ($null -ne $SoapDataXml) { $SoapDataXml.PSObject.Properties['Envelope'] } else { $null }
    $bodyProperty = if ($null -ne $envelopeProperty -and $null -ne $envelopeProperty.Value) { $envelopeProperty.Value.PSObject.Properties['Body'] } else { $null }
    if ($null -ne $bodyProperty -and $null -ne $bodyProperty.Value) {
        Write-Output $true
    } else {
        Write-Output $false
    }
}
