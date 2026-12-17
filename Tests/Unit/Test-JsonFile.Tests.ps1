Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
    function New-TestJsonFile {
        param([string]$Directory, [string]$Name, [string]$Content)
        $path = Join-Path -Path $Directory -ChildPath $Name
        [System.IO.File]::WriteAllText($path, $Content)
        $path
    }
}
Describe 'Test-JsonFile' {
    It 'returns true for valid JSON that is falsy: <Content>' -ForEach @(
        @{ Content = 'false' }
        @{ Content = '0' }
        @{ Content = 'null' }
        @{ Content = '""' }
        @{ Content = '[]' }
        @{ Content = '{}' }
    ) {
        $path = New-TestJsonFile -Directory $TestDrive -Name 'falsy.json' -Content $Content
        Test-JsonFile -Path $path | Should -BeTrue
    }
    It 'returns false for an empty or whitespace-only file: <Label>' -ForEach @(
        @{ Label = 'empty'; Content = '' }
        @{ Label = 'whitespace'; Content = " `r`n`t " }
    ) {
        $path = New-TestJsonFile -Directory $TestDrive -Name "$Label.json" -Content $Content
        Test-JsonFile -Path $path | Should -BeFalse
    }
    It 'returns false for invalid JSON' {
        $path = New-TestJsonFile -Directory $TestDrive -Name 'invalid.json' -Content '{"name":'
        Test-JsonFile -Path $path | Should -BeFalse
    }
    It 'takes wildcard characters in the path literally' {
        $path = New-TestJsonFile -Directory $TestDrive -Name 'literal[1].json' -Content '{"a":1}'
        # Read as a wildcard, the path would match this invalid file instead.
        $null = New-TestJsonFile -Directory $TestDrive -Name 'literal1.json' -Content '{'
        $result = @(Test-JsonFile -Path $path)
        $result.Count | Should -Be 1
        $result[0] | Should -BeTrue
    }
    It 'returns false for a file that cannot be read' {
        $path = New-TestJsonFile -Directory $TestDrive -Name 'unreadable.json' -Content '{}'
        Mock Get-Content { Write-Error 'Access denied' }
        $previous = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $result = @(Test-JsonFile -Path $path)
        } finally {
            $ErrorActionPreference = $previous
        }
        $result.Count | Should -Be 1
        $result[0] | Should -BeFalse
    }
    It 'returns one boolean per existing path' {
        $valid = New-TestJsonFile -Directory $TestDrive -Name 'valid.json' -Content '{"a":1}'
        $falsy = New-TestJsonFile -Directory $TestDrive -Name 'false.json' -Content 'false'
        $empty = New-TestJsonFile -Directory $TestDrive -Name 'empty.json' -Content ''
        $invalid = New-TestJsonFile -Directory $TestDrive -Name 'invalid.json' -Content '{'
        $result = @(Test-JsonFile -Path @($valid, $falsy, $empty, $invalid))
        $result.Count | Should -Be 4
        ($result -join ',') | Should -Be 'True,True,False,False'
        foreach ($item in $result) { $item | Should -BeOfType [bool] }
    }
    It 'writes a warning and outputs nothing for a missing file' {
        $path = Join-Path -Path $TestDrive -ChildPath 'missing.json'
        $warnings = @()
        $result = @(Test-JsonFile -Path $path -WarningVariable warnings 3>$null)
        $result | Should -BeNullOrEmpty
        @($warnings).Count | Should -Be 1
        $warnings[0].Message | Should -BeExactly "$path does not exist"
    }
    It 'takes paths from the pipeline FullName property' {
        $path = New-TestJsonFile -Directory $TestDrive -Name 'piped.json' -Content 'false'
        $result = @([pscustomobject]@{ FullName = $path } | Test-JsonFile)
        $result.Count | Should -Be 1
        $result[0] | Should -BeTrue
    }
    It 'takes paths from the pipeline by value as strings' {
        $valid = New-TestJsonFile -Directory $TestDrive -Name 'first.json' -Content '{"a":1}'
        $invalid = New-TestJsonFile -Directory $TestDrive -Name 'second.json' -Content '{'
        $paths = @($valid, $invalid)
        $result = @($paths | Test-JsonFile)
        $result.Count | Should -Be 2
        $result[0] | Should -BeTrue
        $result[1] | Should -BeFalse
    }
    It 'takes multiple FileInfo objects piped from Get-ChildItem' {
        $directory = Join-Path -Path $TestDrive -ChildPath 'piped-files'
        $null = New-Item -ItemType Directory -Path $directory
        $null = New-TestJsonFile -Directory $directory -Name 'a.json' -Content '{"a":1}'
        $null = New-TestJsonFile -Directory $directory -Name 'b.json' -Content 'false'
        $result = @(Get-ChildItem -LiteralPath $directory -Filter '*.json' | Sort-Object Name | Test-JsonFile)
        $result.Count | Should -Be 2
        $result[0] | Should -BeTrue
        $result[1] | Should -BeTrue
    }
    It 'binds paths from FullName and PSPath properties' {
        $valid = New-TestJsonFile -Directory $TestDrive -Name 'fullname.json' -Content '{"a":1}'
        $invalid = New-TestJsonFile -Directory $TestDrive -Name 'pspath.json' -Content '{'
        $piped = @([pscustomobject]@{ FullName = $valid }, [pscustomobject]@{ PSPath = $invalid })
        $result = @($piped | Test-JsonFile)
        $result.Count | Should -Be 2
        $result[0] | Should -BeTrue
        $result[1] | Should -BeFalse
    }
}
