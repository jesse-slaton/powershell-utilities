#Requires -Version 7.0
# Behavior tests for Modules/BaselineAudit. Every fixture is written to $TestDrive; the module
# is imported (importing only defines functions) and no baseline tool is needed on any OS.

Set-StrictMode -Version 3.0

BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    Import-Module -Name (Join-Path -Path $repoRoot -ChildPath 'Modules/BaselineAudit/BaselineAudit.psd1') -Force

    function Write-AuditJson {
        param(
            [Parameter(Mandatory)]
            [string]$Name,

            [Parameter(Mandatory)]
            [object]$Document,

            [switch]$Bom,

            [switch]$Crlf
        )
        $path = Join-Path -Path $TestDrive -ChildPath $Name
        $json = $Document | ConvertTo-Json -Depth 5
        if ($Crlf) {
            $json = $json -replace "\r?\n", "`r`n"
        }
        [System.IO.File]::WriteAllText($path, $json, [System.Text.UTF8Encoding]::new([bool]$Bom))
        $path
    }

    function Write-RawFixture {
        param(
            [Parameter(Mandatory)]
            [string]$Name,

            [Parameter(Mandatory)]
            [AllowEmptyString()]
            [string]$Content
        )
        $path = Join-Path -Path $TestDrive -ChildPath $Name
        [System.IO.File]::WriteAllText($path, $Content, [System.Text.UTF8Encoding]::new($false))
        $path
    }

    function New-AuditRow {
        param(
            [string]$Id = '1.1.1',
            [string]$Name = 'A setting',
            [string]$Result = 'Passed',
            [string]$Severity = 'Low',
            [object]$CurrentValue = '1',
            [string]$RecommendedValue = '1',
            [string]$Tool = 'HardeningKitty'
        )
        [pscustomobject][ordered]@{
            Id               = $Id
            Name             = $Name
            CurrentValue     = $CurrentValue
            RecommendedValue = $RecommendedValue
            Result           = $Result
            Severity         = $Severity
            Tool             = $Tool
            Benchmark        = 'CIS Microsoft Windows 11 Enterprise'
            BenchmarkVersion = '4.0.0'
        }
    }

    function New-AuditDocument {
        param([object[]]$Results)
        [pscustomobject][ordered]@{
            SchemaVersion    = 1
            Tool             = 'HardeningKitty'
            ToolVersion      = '0.9.4'
            Benchmark        = 'CIS Microsoft Windows 11 Enterprise'
            BenchmarkVersion = '4.0.0'
            ComputerName     = 'HOST01'
            OSCaption        = 'Microsoft Windows 11 Enterprise'
            OSVersion        = '10.0.26100'
            OSBuild          = 26100
            StartedUtc       = '2026-12-14T21:00:00Z'
            FinishedUtc      = '2026-12-14T21:03:10Z'
            Results          = @($Results)
        }
    }
}

Describe 'Read-BaselineAuditResult' {
    It 'returns the document with one row of each result' {
        $rows = @(
            New-AuditRow -Id '1.1.1' -Result 'Passed' -Severity 'Low' -CurrentValue '24'
            New-AuditRow -Id '1.2.1' -Result 'Failed' -Severity 'Medium' -CurrentValue '30'
            New-AuditRow -Id '2.3.10.7' -Result 'NotRead' -Severity 'High' -CurrentValue $null
            New-AuditRow -Id 'V-253256' -Result 'Manual' -Severity 'Unknown' -CurrentValue $null -Tool 'PowerSTIG'
        )
        $path = Write-AuditJson -Name 'valid.json' -Document (New-AuditDocument -Results $rows)

        $document = Read-BaselineAuditResult -Path $path

        $document.SchemaVersion | Should -Be 1
        $document.Results.Count | Should -Be 4
        $document.Results[0].Result | Should -Be 'Passed'
        $document.Results[3].Result | Should -Be 'Manual'
        ($null -eq $document.Results[2].CurrentValue) | Should -BeTrue -Because 'null means nothing was read and must stay null'
    }
    It 'keeps date-like CurrentValue and RecommendedValue strings exactly as saved' {
        $row = New-AuditRow -Id '9.9.9' -Result 'Failed' -Severity 'Medium' -CurrentValue '2026-01-02T03:04:05Z' -RecommendedValue '2026-01-02T03:04:05+02:00'
        $path = Write-AuditJson -Name 'date-values.json' -Document (New-AuditDocument -Results @($row))

        $document = Read-BaselineAuditResult -Path $path

        $document.Results[0].CurrentValue | Should -BeOfType [string]
        $document.Results[0].CurrentValue | Should -BeExactly '2026-01-02T03:04:05Z'
        $document.Results[0].RecommendedValue | Should -BeExactly '2026-01-02T03:04:05+02:00'
    }

    It 'returns the timestamps as the saved strings, not DateTime values' {
        $path = Write-AuditJson -Name 'timestamps.json' -Document (New-AuditDocument -Results @(New-AuditRow -Id '1.1.1' -Result 'Passed' -Severity 'Low' -CurrentValue '24'))

        $document = Read-BaselineAuditResult -Path $path

        $document.StartedUtc | Should -BeOfType [string]
        $document.StartedUtc | Should -BeExactly '2026-12-14T21:00:00Z'
        $document.FinishedUtc | Should -BeOfType [string]
        $document.FinishedUtc | Should -BeExactly '2026-12-14T21:03:10Z'
    }

    It 'accepts a single Results object as well as an array' {
        $row = New-AuditRow
        $documentFixture = New-AuditDocument -Results @($row)
        $documentFixture.Results = $row
        $path = Write-AuditJson -Name 'single.json' -Document $documentFixture

        $document = Read-BaselineAuditResult -Path $path

        $document.Results.Count | Should -Be 1
    }

    It 'accepts a byte order mark and CRLF line endings' {
        $path = Write-AuditJson -Name 'bom.json' -Document (New-AuditDocument -Results @((New-AuditRow))) -Bom -Crlf

        { Read-BaselineAuditResult -Path $path } | Should -Not -Throw
    }

    It 'accepts an empty RecommendedValue because some rights recommend that no account holds them' {
        $row = New-AuditRow -Id '2.2.1' -Result 'Failed' -Severity 'Medium' -RecommendedValue ''
        $path = Write-AuditJson -Name 'empty-recommended.json' -Document (New-AuditDocument -Results @($row))

        $document = Read-BaselineAuditResult -Path $path

        $document.Results[0].RecommendedValue | Should -BeExactly ''
    }

    It 'refuses an unknown SchemaVersion' {
        $documentFixture = New-AuditDocument -Results @((New-AuditRow))
        $documentFixture.SchemaVersion = 2
        $path = Write-AuditJson -Name 'schema2.json' -Document $documentFixture

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*SchemaVersion*'
    }

    It 'refuses a Result outside the four contract values' {
        $row = New-AuditRow
        $row.Result = 'Skipped'
        $path = Write-AuditJson -Name 'bad-result.json' -Document (New-AuditDocument -Results @($row))

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*Skipped*'
    }

    It 'refuses a Severity outside the four contract values' {
        $row = New-AuditRow
        $row.Severity = 'Critical'
        $path = Write-AuditJson -Name 'bad-severity.json' -Document (New-AuditDocument -Results @($row))

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*Severity*'
    }

    It 'refuses an unknown Tool' {
        $documentFixture = New-AuditDocument -Results @((New-AuditRow))
        $documentFixture.Tool = 'Other'
        $path = Write-AuditJson -Name 'bad-tool.json' -Document $documentFixture

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*Tool*'
    }

    It 'refuses a document with no Results' {
        $documentFixture = New-AuditDocument -Results @((New-AuditRow))
        $documentFixture.PSObject.Properties.Remove('Results')
        $path = Write-AuditJson -Name 'no-results.json' -Document $documentFixture

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*Results*'
    }

    It 'refuses a missing file' {
        { Read-BaselineAuditResult -Path (Join-Path -Path $TestDrive -ChildPath 'absent.json') } | Should -Throw
    }

    It 'refuses a document with no SchemaVersion' {
        $documentFixture = New-AuditDocument -Results @((New-AuditRow))
        $documentFixture.PSObject.Properties.Remove('SchemaVersion')
        $path = Write-AuditJson -Name 'no-schema.json' -Document $documentFixture

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*SchemaVersion*'
    }

    It 'refuses a folder path' {
        { Read-BaselineAuditResult -Path $TestDrive } | Should -Throw -ExpectedMessage '*folder*'
    }

    It 'refuses an empty file' {
        $path = Write-RawFixture -Name 'empty.json' -Content ''

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*empty*'
    }

    It 'refuses invalid JSON' {
        $path = Write-RawFixture -Name 'invalid.json' -Content '{ not json'

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*not valid JSON*'
    }

    It 'refuses a document that is not one JSON object' {
        $path = Write-RawFixture -Name 'array-document.json' -Content '[1, 2]'

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*one JSON object*'
    }

    It 'refuses a Results entry that is not an object' {
        $content = '{"SchemaVersion":1,"Tool":"HardeningKitty","ToolVersion":"0.9.4","Benchmark":"B","BenchmarkVersion":"1","ComputerName":"H","OSCaption":"C","OSVersion":"10.0.1","OSBuild":1,"StartedUtc":"2026-12-14T21:00:00Z","FinishedUtc":"2026-12-14T21:00:00Z","Results":["not-an-object"]}'
        $path = Write-RawFixture -Name 'row-not-object.json' -Content $content

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*not a JSON object*'
    }

    It 'refuses a missing document string' {
        $documentFixture = New-AuditDocument -Results @((New-AuditRow))
        $documentFixture.PSObject.Properties.Remove('ComputerName')
        $path = Write-AuditJson -Name 'no-computer.json' -Document $documentFixture

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*ComputerName*'
    }

    It 'refuses a row with a missing string' {
        $row = New-AuditRow
        $row.PSObject.Properties.Remove('Name')
        $path = Write-AuditJson -Name 'no-row-name.json' -Document (New-AuditDocument -Results @($row))

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage "*'Name'*"
    }

    It 'refuses a row with a missing property' {
        $row = New-AuditRow
        $row.PSObject.Properties.Remove('CurrentValue')
        $path = Write-AuditJson -Name 'no-current-value.json' -Document (New-AuditDocument -Results @($row))

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*CurrentValue*'
    }

    It 'refuses a row with an unknown Tool' {
        $row = New-AuditRow
        $row.Tool = 'Other'
        $path = Write-AuditJson -Name 'bad-row-tool.json' -Document (New-AuditDocument -Results @($row))

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*Tool*'
    }

    It 'refuses a bad timestamp' {
        $documentFixture = New-AuditDocument -Results @((New-AuditRow))
        $documentFixture.StartedUtc = 'not-a-date'
        $path = Write-AuditJson -Name 'bad-time.json' -Document $documentFixture

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*StartedUtc*'
    }

    It 'refuses a timestamp with no time zone' {
        $documentFixture = New-AuditDocument -Results @((New-AuditRow))
        $documentFixture.StartedUtc = '2026-12-14T21:00:00'
        $path = Write-AuditJson -Name 'zone-less-time.json' -Document $documentFixture

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*yyyy-MM-ddTHH:mm:ssZ*'
    }

    It 'refuses a non-ISO timestamp' {
        $documentFixture = New-AuditDocument -Results @((New-AuditRow))
        $documentFixture.StartedUtc = '12/14/2026'
        $path = Write-AuditJson -Name 'short-date.json' -Document $documentFixture

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*yyyy-MM-ddTHH:mm:ssZ*'
    }

    It 'refuses a non-integer OSBuild' {
        $documentFixture = New-AuditDocument -Results @((New-AuditRow))
        $documentFixture.OSBuild = 'abc'
        $path = Write-AuditJson -Name 'bad-build.json' -Document $documentFixture

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*OSBuild*'
    }

    It 'refuses a negative OSBuild' {
        $documentFixture = New-AuditDocument -Results @((New-AuditRow))
        $documentFixture.OSBuild = -1
        $path = Write-AuditJson -Name 'negative-build.json' -Document $documentFixture

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*OSBuild*'
    }

    It 'refuses an OSBuild above the integer range' {
        $documentFixture = New-AuditDocument -Results @((New-AuditRow))
        $documentFixture.OSBuild = 3000000000
        $path = Write-AuditJson -Name 'large-build.json' -Document $documentFixture

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*OSBuild*'
    }

    It 'refuses a non-integer SchemaVersion <Text>' -TestCases @(
        @{ Text = 'true' }
        @{ Text = '[1]' }
        @{ Text = '"1"' }
        @{ Text = '1.0' }
    ) {
        param($Text)
        $json = (New-AuditDocument -Results @((New-AuditRow))) | ConvertTo-Json -Depth 5
        $json = $json -replace '"SchemaVersion":\s*1', ('"SchemaVersion": ' + $Text)
        $path = Write-RawFixture -Name ('schema-' + [guid]::NewGuid().ToString('N') + '.json') -Content $json

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*SchemaVersion*'
    }

    It 'refuses a lower-case Result' {
        $row = New-AuditRow
        $row.Result = 'passed'
        $path = Write-AuditJson -Name 'lower-result.json' -Document (New-AuditDocument -Results @($row))

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*passed*'
    }

    It 'refuses a lower-case Severity' {
        $row = New-AuditRow
        $row.Severity = 'low'
        $path = Write-AuditJson -Name 'lower-severity.json' -Document (New-AuditDocument -Results @($row))

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*low*'
    }

    It 'refuses a lower-case document Tool' {
        $documentFixture = New-AuditDocument -Results @((New-AuditRow))
        $documentFixture.Tool = 'hardeningkitty'
        $path = Write-AuditJson -Name 'lower-tool.json' -Document $documentFixture

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*Tool*'
    }

    It 'refuses a lower-case row Tool' {
        $row = New-AuditRow
        $row.Tool = 'hardeningkitty'
        $path = Write-AuditJson -Name 'lower-row-tool.json' -Document (New-AuditDocument -Results @($row))

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*Tool*'
    }

    It 'refuses a row Severity that is not a string' {
        $row = New-AuditRow
        $row.Severity = @('Low')
        $path = Write-AuditJson -Name 'array-severity.json' -Document (New-AuditDocument -Results @($row))

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*Severity*'
    }

    It 'refuses a document Tool that is not a string' {
        $documentFixture = New-AuditDocument -Results @((New-AuditRow))
        $documentFixture.Tool = @('HardeningKitty')
        $path = Write-AuditJson -Name 'array-document-tool.json' -Document $documentFixture

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*Tool*'
    }

    It 'refuses a row Tool that is not a string' {
        $row = New-AuditRow
        $row.Tool = @('HardeningKitty')
        $path = Write-AuditJson -Name 'array-row-tool.json' -Document (New-AuditDocument -Results @($row))

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*Tool*'
    }

    It 'refuses a Result that is not a string' {
        $json = (New-AuditDocument -Results @((New-AuditRow))) | ConvertTo-Json -Depth 5
        $json = $json -replace '"Result": "Passed"', '"Result": ["Passed"]'
        $path = Write-RawFixture -Name 'array-result.json' -Content $json

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage '*Result*'
    }

    It 'accepts a row with Operator <Operator>' -ForEach @(
        @{ Operator = '=' }, @{ Operator = '!=' }, @{ Operator = '<=' }, @{ Operator = '>=' }, @{ Operator = '<=!0' }, @{ Operator = '=|0' }, @{ Operator = 'contains' }, @{ Operator = 'notcontains' }
    ) {
        $row = New-AuditRow -Id '2.3.1.3' -Result 'Failed' -CurrentValue 'Administrator' -RecommendedValue 'Administrator'
        $row | Add-Member -NotePropertyName Operator -NotePropertyValue $Operator
        $path = Write-AuditJson -Name 'operator-known.json' -Document (New-AuditDocument -Results @($row))

        (Read-BaselineAuditResult -Path $path).Results[0].Operator | Should -BeExactly $Operator
    }

    It 'accepts a saved result with no Operator, as written before the field existed' {
        $path = Write-AuditJson -Name 'operator-absent.json' -Document (New-AuditDocument -Results @(New-AuditRow))

        $document = Read-BaselineAuditResult -Path $path

        $null -eq $document.Results[0].PSObject.Properties['Operator'] | Should -BeTrue
    }

    It 'refuses Operator <Name>, under <Preference>' -ForEach @(
        @{ Name = 'an unknown operator'; Value = '=>'; Message = "*Operator '=>'*"; Preference = 'Stop' }
        @{ Name = 'an upper-case operator'; Value = 'CONTAINS'; Message = "*Operator 'CONTAINS'*"; Preference = 'Continue' }
        @{ Name = 'a blank operator'; Value = ''; Message = "*Operator ''*"; Preference = 'Stop' }
        @{ Name = 'a null operator'; Value = $null; Message = '*Operator that is not a string*'; Preference = 'Continue' }
        @{ Name = 'a numeric operator'; Value = 1; Message = '*Operator that is not a string*'; Preference = 'Stop' }
    ) {
        $row = New-AuditRow
        $row | Add-Member -NotePropertyName Operator -NotePropertyValue $Value
        $path = Write-AuditJson -Name 'operator-bad.json' -Document (New-AuditDocument -Results @($row))
        $ErrorActionPreference = $Preference

        { Read-BaselineAuditResult -Path $path } | Should -Throw -ExpectedMessage $Message
    }

    It 'reads an ISO timestamp under fi-FI' {
        if (-not (Test-CultureData -Name 'fi-FI')) {
            Set-ItResult -Skipped -Because 'this host has no fi-FI culture data (globalization-invariant mode)'
            return
        }
        $path = Write-AuditJson -Name 'fi-fi-reader.json' -Document (New-AuditDocument -Results @((New-AuditRow)))
        $previousCulture = [System.Globalization.CultureInfo]::CurrentCulture
        try {
            [System.Globalization.CultureInfo]::CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('fi-FI')
            { Read-BaselineAuditResult -Path $path } | Should -Not -Throw
        } finally {
            [System.Globalization.CultureInfo]::CurrentCulture = $previousCulture
        }
    }
}

Describe 'Get-BaselineAuditSummary' {
    BeforeAll {
        $script:SummaryRows = @(
            New-AuditRow -Id '1.1.1' -Result 'Passed' -Severity 'Low'
            New-AuditRow -Id '1.2.1' -Result 'Failed' -Severity 'High'
            New-AuditRow -Id '1.2.2' -Result 'Failed' -Severity 'Medium'
            New-AuditRow -Id '2.3.10.7' -Result 'NotRead' -Severity 'Low' -CurrentValue $null
            New-AuditRow -Id 'V-253256' -Result 'Manual' -Severity 'Unknown' -CurrentValue $null -Tool 'PowerSTIG'
        )
        $script:SummaryPath = Write-AuditJson -Name 'summary.json' -Document (New-AuditDocument -Results $script:SummaryRows)
    }

    It 'counts every result value and every severity' {
        $summary = Get-BaselineAuditSummary -Path $script:SummaryPath

        $summary.Total | Should -Be 5
        $summary.ByResult.Passed | Should -Be 1
        $summary.ByResult.Failed | Should -Be 2
        $summary.ByResult.NotRead | Should -Be 1
        $summary.ByResult.Manual | Should -Be 1
        $summary.BySeverity.High | Should -Be 1
        $summary.BySeverity.Medium | Should -Be 1
        $summary.BySeverity.Low | Should -Be 2
        $summary.BySeverity.Unknown | Should -Be 1
    }

    It 'counts failed settings by severity separately' {
        $summary = Get-BaselineAuditSummary -Path $script:SummaryPath

        $summary.FailedBySeverity.High | Should -Be 1
        $summary.FailedBySeverity.Medium | Should -Be 1
        $summary.FailedBySeverity.Low | Should -Be 0
        $summary.FailedBySeverity.Unknown | Should -Be 0
    }

    It 'lists only the failed and not-read rows' {
        $summary = Get-BaselineAuditSummary -Path $script:SummaryPath

        $summary.Failed.Count | Should -Be 2
        @($summary.Failed | Where-Object { $_.Result -ne 'Failed' }).Count | Should -Be 0
        $summary.NotRead.Count | Should -Be 1
        $summary.NotRead[0].Id | Should -Be '2.3.10.7'
    }

    It 'formats timestamps as ISO 8601 in the invariant culture' {
        if (-not (Test-CultureData -Name 'fi-FI')) {
            Set-ItResult -Skipped -Because 'this host has no fi-FI culture data (globalization-invariant mode)'
            return
        }
        $previousCulture = [System.Globalization.CultureInfo]::CurrentCulture
        try {
            [System.Globalization.CultureInfo]::CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('fi-FI')

            $summary = Get-BaselineAuditSummary -Path $script:SummaryPath

            $summary.StartedUtc | Should -BeExactly '2026-12-14T21:00:00Z'
            $summary.FinishedUtc | Should -BeExactly '2026-12-14T21:03:10Z'
        } finally {
            [System.Globalization.CultureInfo]::CurrentCulture = $previousCulture
        }
    }

    It 'refuses a timestamp with an offset instead of converting it' {
        $json = (New-AuditDocument -Results @((New-AuditRow))) | ConvertTo-Json -Depth 5
        $json = $json -replace '"StartedUtc": "2026-12-14T21:00:00Z"', '"StartedUtc": "2026-12-14T23:00:00+02:00"'
        $path = Write-RawFixture -Name 'offset.json' -Content $json

        { Get-BaselineAuditSummary -Path $path } | Should -Throw -ExpectedMessage "*'StartedUtc' value '2026-12-14T23:00:00+02:00'*yyyy-MM-ddTHH:mm:ssZ*"
    }

    It 'refuses a timestamp with fractional seconds' {
        $json = (New-AuditDocument -Results @((New-AuditRow))) | ConvertTo-Json -Depth 5
        $json = $json -replace '"FinishedUtc": "2026-12-14T21:03:10Z"', '"FinishedUtc": "2026-12-14T21:03:10.123Z"'
        $path = Write-RawFixture -Name 'fraction.json' -Content $json

        { Get-BaselineAuditSummary -Path $path } | Should -Throw -ExpectedMessage "*'FinishedUtc' value '2026-12-14T21:03:10.123Z'*"
    }
}

Describe 'Export-BaselineAuditHtml' {
    BeforeAll {
        $script:HtmlRows = @(
            New-AuditRow -Id '1.1.1' -Name 'Length of password history maintained' -Result 'Passed' -Severity 'Low' -CurrentValue '24' -RecommendedValue '24'
            New-AuditRow -Id '1.2.1' -Name 'Account lockout duration' -Result 'Failed' -Severity 'High' -CurrentValue '30' -RecommendedValue '15'
            New-AuditRow -Id '2.3.10.7' -Name 'Network access: Remotely accessible registry paths' -Result 'NotRead' -Severity 'Medium' -CurrentValue $null -RecommendedValue 'System\CurrentControlSet\Control\ProductOptions'
        )
        $script:HtmlPath = Write-AuditJson -Name 'html.json' -Document (New-AuditDocument -Results $script:HtmlRows)
    }

    It 'writes a self-contained HTML file and returns it' {
        $output = Join-Path -Path $TestDrive -ChildPath 'report.html'

        $file = Export-BaselineAuditHtml -Path $script:HtmlPath -OutputPath $output

        $file.FullName | Should -Be ([System.IO.Path]::GetFullPath($output))
        $html = Get-Content -LiteralPath $output -Raw
        $html | Should -Match '^<!DOCTYPE html>'
        $html | Should -Match 'CIS Microsoft Windows 11 Enterprise'
        $html | Should -Match '4\.0\.0'
        $html | Should -Match '1\.2\.1'
        $html | Should -Match 'Not read \(1\)'
        $html | Should -Not -Match '<script'
        $html | Should -Not -Match 'https?://'
    }

    It 'writes UTF-8 without a byte order mark' {
        $output = Join-Path -Path $TestDrive -ChildPath 'no-bom.html'

        $null = Export-BaselineAuditHtml -Path $script:HtmlPath -OutputPath $output

        $bytes = [System.IO.File]::ReadAllBytes($output)
        $hasBom = $bytes.Count -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
        $hasBom | Should -BeFalse
    }

    It 'encodes a setting name so it cannot inject markup' {
        $row = New-AuditRow -Id '9.9.9' -Name '<script>alert(1)</script>' -Result 'Failed' -Severity 'High'
        $path = Write-AuditJson -Name 'escape.json' -Document (New-AuditDocument -Results @($row))
        $output = Join-Path -Path $TestDrive -ChildPath 'escape.html'

        $null = Export-BaselineAuditHtml -Path $path -OutputPath $output

        $html = Get-Content -LiteralPath $output -Raw
        $html | Should -Match '&lt;script&gt;alert\(1\)&lt;/script&gt;'
        $html | Should -Not -Match '<script>alert\(1\)</script>'
    }

    It 'is deterministic for the same input' {
        $first = Join-Path -Path $TestDrive -ChildPath 'first.html'
        $second = Join-Path -Path $TestDrive -ChildPath 'second.html'

        $null = Export-BaselineAuditHtml -Path $script:HtmlPath -OutputPath $first
        $null = Export-BaselineAuditHtml -Path $script:HtmlPath -OutputPath $second

        (Get-FileHash -LiteralPath $first).Hash | Should -Be (Get-FileHash -LiteralPath $second).Hash
    }

    It 'refuses an output folder that does not exist' {
        $output = Join-Path -Path $TestDrive -ChildPath 'missing/report.html'

        { Export-BaselineAuditHtml -Path $script:HtmlPath -OutputPath $output } | Should -Throw -ExpectedMessage '*does not exist*'
    }

    It 'refuses an output path that is the audit result file and leaves the result unchanged' {
        $before = [System.IO.File]::ReadAllText($script:HtmlPath)

        { Export-BaselineAuditHtml -Path $script:HtmlPath -OutputPath $script:HtmlPath } | Should -Throw -ExpectedMessage '*is the audit result file itself*'
        [System.IO.File]::ReadAllText($script:HtmlPath) | Should -BeExactly $before
    }

    It 'refuses an -OutputPath that reaches the result through a linked folder' -Skip:$IsWindows {
        $realFolder = Join-Path -Path $TestDrive -ChildPath 'real-folder'
        $null = New-Item -ItemType Directory -Path $realFolder
        $source = Join-Path -Path $realFolder -ChildPath 'result.json'
        Copy-Item -LiteralPath $script:HtmlPath -Destination $source
        $before = [System.IO.File]::ReadAllText($source)
        $linkFolder = Join-Path -Path $TestDrive -ChildPath 'link-folder'
        $null = New-Item -ItemType SymbolicLink -Path $linkFolder -Target $realFolder

        { Export-BaselineAuditHtml -Path $source -OutputPath (Join-Path -Path $linkFolder -ChildPath 'result.json') } | Should -Throw -ExpectedMessage '*same bytes as the audit result*'
        [System.IO.File]::ReadAllText($source) | Should -BeExactly $before
    }

    It 'refuses an -OutputPath that is a hard link to the result and leaves the result intact' -Skip:$IsWindows {
        $source = Write-AuditJson -Name 'linked.json' -Document (New-AuditDocument -Results $script:HtmlRows)
        $before = [System.IO.File]::ReadAllText($source)
        $link = Join-Path -Path $TestDrive -ChildPath 'linked.html'
        $null = New-Item -ItemType HardLink -Path $link -Target $source

        { Export-BaselineAuditHtml -Path $source -OutputPath $link } | Should -Throw -ExpectedMessage '*same bytes as the audit result*'

        [System.IO.File]::ReadAllText($source) | Should -BeExactly $before
    }

    It 'replaces an existing different file at -OutputPath' {
        $output = Join-Path -Path $TestDrive -ChildPath 'old-report.html'
        [System.IO.File]::WriteAllText($output, 'old report')

        $null = Export-BaselineAuditHtml -Path $script:HtmlPath -OutputPath $output

        [System.IO.File]::ReadAllText($output) | Should -Match '<!DOCTYPE html>'
    }

    It 'treats a different-case name as a different file on Linux' -Skip:(-not $IsLinux) {
        $source = Write-AuditJson -Name 'case.json' -Document (New-AuditDocument -Results $script:HtmlRows)
        $output = Join-Path -Path $TestDrive -ChildPath 'CASE.JSON'

        { Export-BaselineAuditHtml -Path $source -OutputPath $output } | Should -Not -Throw
        Test-Path -LiteralPath $output -PathType Leaf | Should -BeTrue
    }

    It 'shows the operator <Operator> with the recommended value as <Expected>' -ForEach @(
        @{ Operator = '!='; Value = 'Administrator'; Expected = 'anything except Administrator' }
        @{ Operator = '>='; Value = '24'; Expected = '24 or more' }
        @{ Operator = '<='; Value = '5'; Expected = '5 or less' }
        @{ Operator = '<=!0'; Value = '365'; Expected = '365 or less, but not 0' }
        @{ Operator = '=|0'; Value = '1'; Expected = '1, or not set' }
        @{ Operator = 'contains'; Value = 'BUILTIN\Administrators'; Expected = 'contains BUILTIN\Administrators' }
        @{ Operator = 'notcontains'; Value = 'TLS_RSA_'; Expected = 'does not contain TLS_RSA_' }
        @{ Operator = '='; Value = 'False'; Expected = 'False' }
        @{ Operator = '!='; Value = ''; Expected = 'anything except (empty)' }
    ) {
        $failedRow = New-AuditRow -Id '2.3.1.3' -Name 'Failed rule' -Result 'Failed' -Severity 'Medium' -CurrentValue 'current' -RecommendedValue $Value
        $failedRow | Add-Member -NotePropertyName Operator -NotePropertyValue $Operator
        $notReadRow = New-AuditRow -Id '2.3.1.4' -Name 'Unread rule' -Result 'NotRead' -Severity 'Low' -CurrentValue $null -RecommendedValue $Value
        $notReadRow | Add-Member -NotePropertyName Operator -NotePropertyValue $Operator
        $path = Write-AuditJson -Name 'operator-html.json' -Document (New-AuditDocument -Results @($failedRow, $notReadRow))
        $output = Join-Path -Path $TestDrive -ChildPath 'operator.html'

        $null = Export-BaselineAuditHtml -Path $path -OutputPath $output

        $html = Get-Content -LiteralPath $output -Raw
        $encoded = [regex]::Escape([System.Net.WebUtility]::HtmlEncode($Expected))
        $html | Should -Match "<td>Failed rule</td><td>current</td><td>$encoded</td>"
        $html | Should -Match "<td>Unread rule</td><td>$encoded</td>"
    }

    It 'shows a row with no Operator as the recommended value alone' {
        $output = Join-Path -Path $TestDrive -ChildPath 'no-operator.html'

        $null = Export-BaselineAuditHtml -Path $script:HtmlPath -OutputPath $output

        (Get-Content -LiteralPath $output -Raw) | Should -Match '<td>Account lockout duration</td><td>30</td><td>15</td>'
    }

    It 'encodes every rendered value' {
        $poison = '<script>x</script>'
        $failedRow = New-AuditRow -Id $poison -Name $poison -Result 'Failed' -Severity 'High' -CurrentValue $poison -RecommendedValue $poison
        $notReadRow = New-AuditRow -Id $poison -Name $poison -Result 'NotRead' -Severity 'Medium' -CurrentValue $null -RecommendedValue $poison
        $documentFixture = New-AuditDocument -Results @($failedRow, $notReadRow)
        $documentFixture.Benchmark = $poison
        $documentFixture.BenchmarkVersion = $poison
        $documentFixture.ComputerName = $poison
        $documentFixture.OSCaption = $poison
        $documentFixture.OSVersion = $poison
        $documentFixture.ToolVersion = $poison
        $path = Write-AuditJson -Name 'poison.json' -Document $documentFixture
        $output = Join-Path -Path $TestDrive -ChildPath 'poison.html'

        $null = Export-BaselineAuditHtml -Path $path -OutputPath $output

        $html = Get-Content -LiteralPath $output -Raw
        ($html -match [regex]::Escape($poison)) | Should -BeFalse
        $encoded = ([regex]::Matches($html, [regex]::Escape('&lt;script&gt;x&lt;/script&gt;'))).Count
        ($encoded -ge 15) | Should -BeTrue
    }
}

Describe 'BaselineAudit pipeline input' {
    BeforeAll {
        $script:PipeDirectory = Join-Path -Path $TestDrive -ChildPath 'pipeline'
        $null = New-Item -Path $script:PipeDirectory -ItemType Directory
        foreach ($name in 'one', 'two') {
            $document = New-AuditDocument -Results @((New-AuditRow -Id "$name-1" -Result 'Failed' -Severity 'High'), (New-AuditRow -Id "$name-2" -Result 'Passed' -Severity 'Low'))
            $document.ComputerName = $name
            $null = Write-AuditJson -Name "pipeline/$name.json" -Document $document
        }
        $script:PipePaths = @('one', 'two') | ForEach-Object { Join-Path -Path $script:PipeDirectory -ChildPath "$_.json" }
    }

    It '<Command> declares -Path as a pipeline string array with the FullName and PSPath aliases' -ForEach @(
        @{ Command = 'Read-BaselineAuditResult' }
        @{ Command = 'Get-BaselineAuditSummary' }
    ) {
        $parameter = (Get-Command $Command).Parameters['Path']
        $parameter.ParameterType | Should -Be ([string[]])
        $parameter.Aliases | Should -Contain 'FullName'
        $parameter.Aliases | Should -Contain 'PSPath'
        $attribute = $parameter.Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] }
        $attribute.ValueFromPipeline | Should -BeTrue
        $attribute.ValueFromPipelineByPropertyName | Should -BeTrue
    }

    It 'Read-BaselineAuditResult reads each piped path string' {
        $documents = @($script:PipePaths | Read-BaselineAuditResult)
        @($documents.ComputerName) | Should -Be @('one', 'two')
    }

    It 'Read-BaselineAuditResult reads each piped FileInfo object' {
        $documents = @(Get-ChildItem -Path $script:PipeDirectory -Filter '*.json' | Sort-Object -Property Name | Read-BaselineAuditResult)
        @($documents.ComputerName) | Should -Be @('one', 'two')
    }

    It 'Get-BaselineAuditSummary summarizes each piped path string' {
        $summaries = @($script:PipePaths | Get-BaselineAuditSummary)
        @($summaries.ComputerName) | Should -Be @('one', 'two')
        @($summaries.Total) | Should -Be @(2, 2)
    }

    It 'Get-BaselineAuditSummary summarizes each piped FileInfo object' {
        $summaries = @(Get-ChildItem -Path $script:PipeDirectory -Filter '*.json' | Sort-Object -Property Name | Get-BaselineAuditSummary)
        @($summaries.ComputerName) | Should -Be @('one', 'two')
        @($summaries.ByResult.Failed) | Should -Be @(1, 1)
    }

    It 'still reads a single non-piped path' {
        (Read-BaselineAuditResult -Path $script:PipePaths[0]).ComputerName | Should -Be 'one'
    }
}
