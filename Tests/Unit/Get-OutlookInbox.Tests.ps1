Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
    function New-SearchRow {
        param([string]$Store, [string]$Subject)
        $table = [System.Data.DataTable]::new()
        foreach ($column in 'System.Search.Store', 'System.Message.DateReceived', 'System.ItemName', 'System.Message.FromAddress', 'System.Message.FromName', 'System.Search.AutoSummary') {
            $null = $table.Columns.Add($column, [string])
        }
        $row = $table.NewRow()
        $row['System.Search.Store'] = $Store
        $row['System.Message.DateReceived'] = '2026-01-02'
        $row['System.ItemName'] = $Subject
        $row['System.Message.FromAddress'] = 'alice@example.com'
        $row['System.Message.FromName'] = 'Alice'
        $row['System.Search.AutoSummary'] = "summary of $Subject"
        $table.Rows.Add($row)
        $row
    }
}
Describe 'Search-Office2016' {
    BeforeEach {
        $script:Queries = [System.Collections.Generic.List[string]]::new()
        Mock Invoke-WindowsSearchQuery {
            $script:Queries.Add($Query)
            @()
        }
    }
    It 'queries the default mapi16 store for the keyword' {
        $null = Search-Office2016 -Keyword 'invoice'
        $script:Queries.Count | Should -Be 1
        $script:Queries[0] | Should -Be "SELECT System.Search.Store, System.Message.DateReceived, System.ItemName, System.Message.FromAddress, System.Message.FromName, System.Search.AutoSummary FROM SystemIndex WHERE CONTAINS('invoice') AND System.Search.Store = 'mapi16'"
    }
    It 'uses the store given in -Store' {
        $null = Search-Office2016 -Keyword 'invoice' -Store 'mapi15'
        $script:Queries[0] | Should -BeLike "*AND System.Search.Store = 'mapi15'"
    }
    It 'doubles single quotes in the <Name>' -ForEach @(
        @{ Name = 'keyword'; Parameters = @{ Keyword = "o'brien" }; Expected = "*CONTAINS('o''brien')*" }
        @{ Name = 'store'; Parameters = @{ Keyword = 'invoice'; Store = "ma'pi" }; Expected = "*System.Search.Store = 'ma''pi'" }
    ) {
        $null = Search-Office2016 @Parameters
        $script:Queries[0] | Should -BeLike $Expected
    }
    It 'runs the query once and outputs each row once with named columns under strict mode' {
        Set-StrictMode -Version 3.0
        $script:Rows = @((New-SearchRow -Store 'mapi16' -Subject 'first'), (New-SearchRow -Store 'mapi16' -Subject 'second'))
        Mock Invoke-WindowsSearchQuery { $script:Rows }
        $result = @(Search-Office2016 -Keyword 'invoice')
        $result.Count | Should -Be 2
        Should -Invoke Invoke-WindowsSearchQuery -Times 1 -Exactly
        $result[0].Store | Should -Be 'mapi16'
        $result[0].DateReceived | Should -Be '2026-01-02'
        $result[0].Subject | Should -Be 'first'
        $result[0].FromAddress | Should -Be 'alice@example.com'
        $result[0].FromName | Should -Be 'Alice'
        $result[0].Content | Should -Be 'summary of first'
        @($result | ForEach-Object Subject) | Should -Be @('first', 'second')
    }
    It 'outputs nothing when the query returns no rows' {
        @(Search-Office2016 -Keyword 'nothing').Count | Should -Be 0
    }
}
