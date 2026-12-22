Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    # New-Object has no -ComObject off Windows, and Pester cannot mock a parameter the real
    # command lacks. A function of the same name wins command lookup, so no COM object is ever
    # created on any OS. Anything but -ComObject is passed to the real cmdlet, because Pester and
    # the test code itself still use New-Object. It is removed in AfterAll.
    function global:New-Object {
        [CmdletBinding()]
        param ([Parameter(Position = 0)] $TypeName, [Parameter(Position = 1)] $ArgumentList, $ComObject, $Property)
        if ($ComObject) { throw 'New-Object -ComObject is a test shadow; Mock it before calling it.' }
        $forward = @{}
        foreach ($key in $PSBoundParameters.Keys) { $forward[$key] = $PSBoundParameters[$key] }
        Microsoft.PowerShell.Utility\New-Object @forward
    }
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    # The folder part of a query, between the quotes of its LIKE literal.
    function Get-QueriedPath ([string]$Sql) { $Sql -replace "^.* System\.ItemPathDisplay LIKE '(.*)'$", '$1' }
    # What the folder part should be for a real temporary folder, whose path may hold a _.
    function Get-ExpectedPath ([string]$Folder) { $Folder.Replace('_', '[_]') + '\%' }
}

AfterAll {
    Remove-Item -LiteralPath 'Function:\New-Object' -ErrorAction Stop
}

Describe 'Search-WindowsIndex' {
    BeforeEach {
        $script:Paths = @('C:\Docs\a.pdf', 'C:\Docs\sub\b.pdf')
        $script:Opened = [System.Collections.Generic.List[object]]::new()
        $script:Queries = [System.Collections.Generic.List[string]]::new()
        $script:Query = $null
        $script:ConnectionClosed = 0
        $script:RecordsetClosed = 0

        # Stand-ins for the two ADODB objects. The recordset hands back the rows in $script:Paths
        # one at a time through EOF, Fields.Item(...).Value and MoveNext, as the real one does.
        $connection = [pscustomobject]@{}
        $connection | Add-Member -MemberType ScriptMethod -Name Open -Value {
            param ($ConnectionString)
            $script:Opened.Add($ConnectionString)
        }
        $connection | Add-Member -MemberType ScriptMethod -Name Close -Value {
            $script:ConnectionClosed++
        }
        $recordset = [pscustomobject]@{ Index = 0 }
        $recordset | Add-Member -MemberType ScriptMethod -Name Open -Value {
            param ($Sql, $Connection)
            $script:Query = $Sql
            $script:Queries.Add($Sql)
        }
        $recordset | Add-Member -MemberType ScriptMethod -Name Close -Value {
            $script:RecordsetClosed++
        }
        $recordset | Add-Member -MemberType ScriptProperty -Name EOF -Value { $this.Index -ge @($script:Paths).Count }
        $recordset | Add-Member -MemberType ScriptMethod -Name MoveNext -Value { $this.Index++ }
        $fields = [pscustomobject]@{ Recordset = $recordset }
        $fields | Add-Member -MemberType ScriptMethod -Name Item -Value {
            param ($Name)
            [pscustomobject]@{ Value = @($script:Paths)[$this.Recordset.Index] }
        }
        $recordset | Add-Member -MemberType NoteProperty -Name Fields -Value $fields

        $script:Connection = $connection
        $script:Recordset = $recordset
        Mock New-Object { $script:Connection } -ParameterFilter { $ComObject -eq 'ADODB.Connection' }
        Mock New-Object { $script:Recordset } -ParameterFilter { $ComObject -eq 'ADODB.Recordset' }
    }

    It 'opens the Windows Search provider' {
        $null = Search-WindowsIndex -Path 'C:\Docs' -Pattern '*.pdf'
        $script:Opened.Count | Should -Be 1
        $script:Opened[0] | Should -Be "Provider=Search.CollatorDSO;Extended Properties='Application=Windows';"
    }

    It 'queries SYSTEMINDEX by file name and by path' {
        $null = Search-WindowsIndex -Path 'C:\Docs' -Pattern 'report.pdf'
        $script:Query | Should -Be "SELECT System.ItemPathDisplay FROM SYSTEMINDEX WHERE System.FileName LIKE 'report.pdf' AND System.ItemPathDisplay LIKE 'C:\Docs\%'"
    }

    It 'turns every * in the pattern into the SQL wildcard %' {
        $null = Search-WindowsIndex -Path 'C:\Docs' -Pattern 'rep*t*.p*'
        $script:Query | Should -BeLike "*System.FileName LIKE 'rep%t%.p%' AND*"
    }

    It 'searches under the current location when -Path is empty' {
        Push-Location -LiteralPath $TestDrive
        try {
            $null = Search-WindowsIndex -Path '' -Pattern '*.pdf'
            Get-QueriedPath $script:Query | Should -Be (Get-ExpectedPath $TestDrive)
        } finally {
            Pop-Location
        }
    }

    It 'searches under the current location when -Path is left out' {
        Push-Location -LiteralPath $TestDrive
        try {
            $null = Search-WindowsIndex -Pattern '*.pdf'
            Get-QueriedPath $script:Query | Should -Be (Get-ExpectedPath $TestDrive)
        } finally {
            Pop-Location
        }
    }

    It 'outputs the full path of each match, as strings, in order' {
        $result = @(Search-WindowsIndex -Path 'C:\Docs' -Pattern '*.pdf')
        $result | Should -Be @('C:\Docs\a.pdf', 'C:\Docs\sub\b.pdf')
        $result[0] | Should -BeOfType [string]
    }

    It 'outputs nothing when the index has no match' {
        $script:Paths = @()
        Search-WindowsIndex -Path 'C:\Docs' -Pattern '*.xyz' | Should -BeNullOrEmpty
    }

    It 'searches each path piped as a string' {
        $paths = @('C:\First', 'C:\Second')
        $null = $paths | Search-WindowsIndex -Pattern '*.pdf'
        $script:Queries.Count | Should -Be 2
        $script:Queries[0] | Should -BeLike "*System.ItemPathDisplay LIKE 'C:\First\%'"
        $script:Queries[1] | Should -BeLike "*System.ItemPathDisplay LIKE 'C:\Second\%'"
        $script:Opened.Count | Should -Be 1
        $script:ConnectionClosed | Should -Be 1
        $script:RecordsetClosed | Should -Be 2
    }

    It 'searches each folder piped from Get-ChildItem' {
        $first = Join-Path -Path $TestDrive -ChildPath 'First'
        $second = Join-Path -Path $TestDrive -ChildPath 'Second'
        $null = New-Item -ItemType Directory -Path $first, $second
        $null = Get-ChildItem -LiteralPath $TestDrive -Directory | Sort-Object Name | Search-WindowsIndex -Pattern '*.pdf'
        $script:Queries.Count | Should -Be 2
        Get-QueriedPath $script:Queries[0] | Should -Be (Get-ExpectedPath $first)
        Get-QueriedPath $script:Queries[1] | Should -Be (Get-ExpectedPath $second)
    }

    It 'binds paths from FullName and PSPath properties' {
        $piped = @([pscustomobject]@{ FullName = 'C:\First' }, [pscustomobject]@{ PSPath = 'Microsoft.PowerShell.Core\FileSystem::C:\Second' })
        $null = $piped | Search-WindowsIndex -Pattern '*.pdf'
        $script:Queries.Count | Should -Be 2
        $script:Queries[0] | Should -BeLike "*System.ItemPathDisplay LIKE 'C:\First\%'"
        $script:Queries[1] | Should -BeLike "*System.ItemPathDisplay LIKE 'C:\Second\%'"
    }

    It 'searches <Folder> as <Expected>' -ForEach @(
        @{ Folder = 'FileSystem::C:\Docs'; Expected = 'C:\Docs\%' }
        @{ Folder = 'Microsoft.PowerShell.Core\FileSystem::\\srv\share'; Expected = '\\srv\share\%' }
        @{ Folder = 'C:\[Archive]'; Expected = 'C:\[[]Archive]\%' }
        @{ Folder = 'C:\my_docs'; Expected = 'C:\my[_]docs\%' }
        @{ Folder = 'C:\100%'; Expected = 'C:\100[%]\%' }
        @{ Folder = 'C:\'; Expected = 'C:\%' }
    ) {
        $null = Search-WindowsIndex -Path $Folder -Pattern '*.pdf'
        Get-QueriedPath $script:Query | Should -Be $Expected
    }

    It 'requires a pattern' {
        { Search-WindowsIndex -Path 'C:\Docs' -Pattern $null } | Should -Throw
    }

    It 'doubles a single quote in the pattern so the SQL literal stays intact' {
        $null = Search-WindowsIndex -Path 'C:\Docs' -Pattern "o'brien*"
        $script:Query | Should -BeLike "*System.FileName LIKE 'o''brien%' AND*"
    }

    It 'doubles a single quote in the path too' {
        $null = Search-WindowsIndex -Path "C:\O'Brien" -Pattern 'report*'
        $script:Query | Should -BeLike "*System.ItemPathDisplay LIKE 'C:\O''Brien\%'"
    }
}

Describe 'Search-WindowsIndex.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] -and "$_" -ne 'Set-StrictMode -Version 3.0' })
    }

    It 'only defines Search-WindowsIndex and runs nothing else' {
        $script:Top | Should -BeNullOrEmpty
    }
}
