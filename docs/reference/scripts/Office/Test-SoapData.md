# Test-SoapData

<!-- Generated from the comment-based help in Scripts/Office/Test-SoapData.ps1. Edit the help there, not this page. -->

Defines Test-SoapData, which checks that a web response contains a SOAP envelope body.

Script: [`Scripts/Office/Test-SoapData.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/Office/Test-SoapData.ps1)

## Description

Running the script only defines the Test-SoapData function; it writes no output. Dot-source the script, then call the function.

Test-SoapData -SoapData &lt;response&gt; casts the Content property of the object it is given (for example the result of Invoke-WebRequest) to \[xml\] and outputs \$true when Envelope.Body has a value, otherwise \$false. Content that is not valid XML makes the cast fail with an error. Read-only; it sends no request itself.

## Syntax

```powershell
Test-SoapData.ps1 [<CommonParameters>]
```

## Examples

### Example 1

```powershell
. .\Test-SoapData.ps1
$response = Invoke-WebRequest -Uri $Uri -Method Post -Body $Envelope -ContentType 'text/xml' -UseBasicParsing
Test-SoapData -SoapData $response
```

Outputs True when the response holds a SOAP body.

### Example 2

```powershell
. .\Test-SoapData.ps1
Test-SoapData -SoapData ([pscustomobject]@{ Content = '<Envelope><Body><Ok/></Body></Envelope>' })
```

True

## Notes

None. Making the SOAP request that produces the response needs network access to the service. Dot-sourcing the script sets strict mode -Version 3.0 in the caller's session.

## Function Test-SoapData

Checks that a web response contains a SOAP envelope body.

### Description (Test-SoapData)

Casts the Content property of SoapData to \[xml\] and outputs \$true when Envelope.Body has a value, otherwise \$false. Content that is not valid XML makes the cast fail with an error.

### Syntax (Test-SoapData)

```powershell
Test-SoapData [[-SoapData] <object>] [<CommonParameters>]
```

### Parameters (Test-SoapData)

#### -SoapData (Test-SoapData)

Object with a Content property holding the response text, for example the result of Invoke-WebRequest.

- Type: `object`
- Mandatory: No
- Position: 0
- Default value: None
- Pipeline input: No

### Examples (Test-SoapData)

#### Example 1 (Test-SoapData)

```powershell
Test-SoapData -SoapData $response
```

Outputs True when \$response.Content holds a SOAP body.

#### Example 2 (Test-SoapData)

```powershell
Test-SoapData -SoapData ([pscustomobject]@{ Content = '<Envelope><Body><Ok/></Body></Envelope>' })
```

True

### Notes (Test-SoapData)

None.
