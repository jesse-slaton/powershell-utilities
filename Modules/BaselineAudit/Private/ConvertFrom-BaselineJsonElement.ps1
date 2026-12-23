<#
.SYNOPSIS
    Defines ConvertFrom-BaselineJsonElement, the JSON reader for baseline audit results.

.DESCRIPTION
    BaselineAudit.psm1 dot-sources this file to define one private function. Running the
    file on its own only defines the function in the caller's scope and changes nothing.
    ConvertFrom-Json turns every date-like string, values included, into a DateTime, and its
    -DateKind switch needs PowerShell 7.5. System.Text.Json keeps each string as written.

.EXAMPLE
    Import-Module ./Modules/BaselineAudit/BaselineAudit.psd1

    Loads the module, which dot-sources this file.

.EXAMPLE
    . ./Modules/BaselineAudit/Private/ConvertFrom-BaselineJsonElement.ps1

    Defines the function in the current scope, as the module loader does.

.NOTES
    Private to BaselineAudit. Read-BaselineAuditResult calls it, and so does
    Scripts/System/Set-BaselineSettings.ps1, through the scope of the module, to read its backup.
#>
#Requires -Version 7.0
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function ConvertFrom-BaselineJsonElement {
    <#
    .SYNOPSIS
        Converts a System.Text.Json element to PowerShell objects, keeping strings as written.

    .DESCRIPTION
        Walks a parsed JSON element and returns the matching PowerShell value: an object becomes
        an ordered [pscustomobject], an array becomes an object array, a string stays the same
        string, a whole number becomes [int] when it fits and [long] otherwise, any other number
        becomes [double], true and false become booleans, and null becomes $null. Unlike
        ConvertFrom-Json, a date-like string is never turned into a DateTime. Reads only.
        Private to BaselineAudit; Read-BaselineAuditResult and Set-BaselineSettings.ps1 use it.

    .PARAMETER Element
        The JSON element to convert, such as the RootElement of a parsed JsonDocument.

    .EXAMPLE
        $json = [System.Text.Json.JsonDocument]::Parse('{"StartedUtc":"2026-12-14T08:00:00Z"}')
        (ConvertFrom-BaselineJsonElement -Element $json.RootElement).StartedUtc

        Returns the string 2026-12-14T08:00:00Z, not a DateTime.

    .EXAMPLE
        $json = [System.Text.Json.JsonDocument]::Parse('[1, 3000000000, 1.5]')
        ConvertFrom-BaselineJsonElement -Element $json.RootElement

        Returns an [int], a [long] and a [double].

    .NOTES
        The caller owns the JsonDocument and must dispose of it after the conversion.
    #>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [System.Text.Json.JsonElement]$Element
    )

    switch ($Element.ValueKind) {
        ([System.Text.Json.JsonValueKind]::Object) {
            $properties = [ordered]@{}
            foreach ($property in $Element.EnumerateObject()) { $properties[$property.Name] = ConvertFrom-BaselineJsonElement -Element $property.Value }
            return [pscustomobject]$properties
        }
        ([System.Text.Json.JsonValueKind]::Array) {
            $items = [System.Collections.Generic.List[object]]::new()
            foreach ($item in $Element.EnumerateArray()) { $items.Add((ConvertFrom-BaselineJsonElement -Element $item)) }
            return , $items.ToArray()
        }
        ([System.Text.Json.JsonValueKind]::String) { return $Element.GetString() }
        ([System.Text.Json.JsonValueKind]::Number) {
            $whole = [long]0
            if ($Element.TryGetInt64([ref]$whole)) {
                if ($whole -ge [int]::MinValue -and $whole -le [int]::MaxValue) { return [int]$whole }
                return $whole
            }
            return $Element.GetDouble()
        }
        ([System.Text.Json.JsonValueKind]::True) { return $true }
        ([System.Text.Json.JsonValueKind]::False) { return $false }
        default { return $null }
    }
}
