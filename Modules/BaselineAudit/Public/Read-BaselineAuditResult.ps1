#Requires -Version 7.0

<#
.SYNOPSIS
    Reads one shared baseline audit result JSON file.
.DESCRIPTION
    This file defines Read-BaselineAuditResult; the function body has the parameter help.
.EXAMPLE
    Read-BaselineAuditResult -Path C:\Audit\baseline-audit-HOST01.json
.NOTES
    Part of the BaselineAudit module. PowerShell 7.0 or later. Read-only.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 3.0

function Read-BaselineAuditResult {
    <#
    .SYNOPSIS
        Reads one shared baseline audit result JSON file and validates it against schema version 1.

    .DESCRIPTION
        Reads the UTF-8 JSON file that the HardeningKitty and PowerSTIG audit scripts write and
        returns the document unchanged. The reader refuses an unknown SchemaVersion, a Result
        outside Passed, Failed, NotRead and Manual, a Severity outside High, Medium, Low and
        Unknown, an unknown Tool, and a missing required string. A CurrentValue of null is
        accepted: it means nothing was read. A byte order mark and CRLF line endings are
        tolerated, so a file copied through Windows tools still reads.

        An empty RecommendedValue is valid: some user-right findings recommend that no account
        holds the right, and the finding list stores that as an empty value. The reader never
        invents a value and never turns a missing value into an empty one.

    .PARAMETER Path
        Path of the baseline audit result JSON file to read.

    .EXAMPLE
        Read-BaselineAuditResult -Path C:\Audit\baseline-audit-HOST01.json

        Reads and validates the saved result and returns the document.

    .EXAMPLE
        $document = Read-BaselineAuditResult -Path ./result.json
        $document.Results | Where-Object { $_.Result -eq 'Failed' }

        Returns the failed rows of a saved result without running the audit again.

    .NOTES
        Part of the BaselineAudit module. PowerShell 7.0 or later. No admin rights needed.
        The reader does not change the file and does not run any baseline tool.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $resolvedPath = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
    if (Test-Path -LiteralPath $resolvedPath -PathType Container) {
        throw "The baseline audit result path '$resolvedPath' is a folder. Pass the JSON file."
    }

    $raw = Get-Content -LiteralPath $resolvedPath -Raw -Encoding utf8 -ErrorAction Stop
    if ([string]::IsNullOrWhiteSpace($raw)) {
        throw "The baseline audit result file '$resolvedPath' is empty."
    }
    $raw = $raw.TrimStart([char]0xFEFF)

    # ConvertFrom-BaselineJsonElement (below in this file) keeps date-like strings as
    # written, which ConvertFrom-Json on PowerShell 7 before 7.5 cannot.
    try {
        $jsonDocument = [System.Text.Json.JsonDocument]::Parse($raw)
        try {
            $document = ConvertFrom-BaselineJsonElement -Element $jsonDocument.RootElement
        } finally {
            $jsonDocument.Dispose()
        }
    } catch {
        throw "The baseline audit result file '$resolvedPath' is not valid JSON: $($_.Exception.Message)"
    }
    if ($document -isnot [System.Management.Automation.PSCustomObject]) {
        throw "The baseline audit result file '$resolvedPath' does not hold one JSON object."
    }

    if ($null -eq $document.PSObject.Properties['SchemaVersion']) {
        throw "The baseline audit result file '$resolvedPath' has no SchemaVersion. Only schema version 1 is supported."
    }
    $schemaVersion = $document.SchemaVersion
    if (($schemaVersion -isnot [int]) -and ($schemaVersion -isnot [long])) {
        throw "The baseline audit result file '$resolvedPath' has SchemaVersion '$schemaVersion', which is not the integer 1. Only schema version 1 is supported."
    }
    if ($schemaVersion -ne 1) {
        throw "The baseline audit result file '$resolvedPath' declares SchemaVersion '$schemaVersion'. Only schema version 1 is supported."
    }

    foreach ($name in @('Tool', 'ToolVersion', 'Benchmark', 'BenchmarkVersion', 'ComputerName', 'OSCaption', 'OSVersion', 'StartedUtc', 'FinishedUtc')) {
        $property = $document.PSObject.Properties[$name]
        if ($null -eq $property -or [string]::IsNullOrWhiteSpace([string]$property.Value)) {
            throw "The baseline audit result file '$resolvedPath' has no usable '$name' value."
        }
    }

    if ($document.Tool -isnot [string]) {
        throw "The baseline audit result file '$resolvedPath' has a Tool value that is not a string. Expected HardeningKitty or PowerSTIG."
    }
    $tool = [string]$document.Tool
    if ($tool -cnotin @('HardeningKitty', 'PowerSTIG')) {
        throw "The baseline audit result file '$resolvedPath' names Tool '$tool'. Expected HardeningKitty or PowerSTIG."
    }

    # Accept only the contract's exact yyyy-MM-ddTHH:mm:ssZ form, as the string in the file.
    foreach ($name in @('StartedUtc', 'FinishedUtc')) {
        $value = $null
        if ($null -ne $document.PSObject.Properties[$name]) { $value = $document.$name }
        $parsedTime = [datetime]::MinValue
        $isContractForm = ($value -is [string]) -and ($value -cmatch '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$')
        if ($isContractForm) {
            $isContractForm = [datetime]::TryParseExact($value, 'yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::AssumeUniversal, [ref]$parsedTime)
        }
        if (-not $isContractForm) {
            throw "The baseline audit result file '$resolvedPath' has '$name' value '$value', which is not in the required yyyy-MM-ddTHH:mm:ssZ form."
        }
    }

    if (($document.OSBuild -isnot [int]) -and ($document.OSBuild -isnot [long])) {
        throw "The baseline audit result file '$resolvedPath' has OSBuild value '$($document.OSBuild)', which is not a whole number."
    }
    if ($document.OSBuild -le 0 -or $document.OSBuild -gt [int]::MaxValue) {
        throw "The baseline audit result file '$resolvedPath' has OSBuild value '$($document.OSBuild)', which is outside the supported range 1 to $([int]::MaxValue)."
    }

    if ($null -eq $document.PSObject.Properties['Results']) {
        throw "The baseline audit result file '$resolvedPath' has no Results. A result file always carries a Results array."
    }

    $rows = @($document.Results)
    $allowedResults = @('Passed', 'Failed', 'NotRead', 'Manual')
    $allowedSeverities = @('High', 'Medium', 'Low', 'Unknown')
    $index = 0
    foreach ($row in $rows) {
        $index++
        if ($row -isnot [System.Management.Automation.PSCustomObject]) {
            throw "The baseline audit result file '$resolvedPath' has a Results[$index] entry that is not a JSON object."
        }
        foreach ($name in @('Id', 'Name', 'Tool', 'Benchmark', 'BenchmarkVersion')) {
            $property = $row.PSObject.Properties[$name]
            if ($null -eq $property -or [string]::IsNullOrWhiteSpace([string]$property.Value)) {
                throw "The baseline audit result file '$resolvedPath' has a Results[$index] entry with no usable '$name' value."
            }
        }
        foreach ($name in @('Result', 'Severity', 'RecommendedValue', 'CurrentValue')) {
            if ($null -eq $row.PSObject.Properties[$name]) {
                throw "The baseline audit result file '$resolvedPath' has a Results[$index] entry with no '$name' property."
            }
        }
        if ($row.Result -isnot [string]) {
            throw "The baseline audit result file '$resolvedPath' has Results[$index] ('$($row.Id)') with a Result that is not a string. Expected Passed, Failed, NotRead or Manual."
        }
        $result = [string]$row.Result
        if ($result -cnotin $allowedResults) {
            throw "The baseline audit result file '$resolvedPath' has Results[$index] ('$($row.Id)') with Result '$result'. Expected Passed, Failed, NotRead or Manual."
        }
        if ($row.Severity -isnot [string]) {
            throw "The baseline audit result file '$resolvedPath' has Results[$index] ('$($row.Id)') with a Severity that is not a string. Expected High, Medium, Low or Unknown."
        }
        $severity = [string]$row.Severity
        if ($severity -cnotin $allowedSeverities) {
            throw "The baseline audit result file '$resolvedPath' has Results[$index] ('$($row.Id)') with Severity '$severity'. Expected High, Medium, Low or Unknown."
        }
        if ($row.Tool -isnot [string]) {
            throw "The baseline audit result file '$resolvedPath' has Results[$index] ('$($row.Id)') with a Tool that is not a string. Expected HardeningKitty or PowerSTIG."
        }
        $rowTool = [string]$row.Tool
        if ($rowTool -cnotin @('HardeningKitty', 'PowerSTIG')) {
            throw "The baseline audit result file '$resolvedPath' has Results[$index] ('$($row.Id)') with Tool '$rowTool'. Expected HardeningKitty or PowerSTIG."
        }
    }

    $document
}

# ConvertFrom-Json turns every date-like string, values included, into a DateTime, and its
# -DateKind switch needs PowerShell 7.5. System.Text.Json keeps each string as written.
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
        Not exported: the module exports only the function each Public file is named for.
        Read-BaselineAuditResult uses it.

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
