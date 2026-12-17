Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    $script:ReadXmlPath = Resolve-ScriptUnderTest -Name 'Read-XmlFile'
    . (Get-ScriptFunctionDefinition -Path $script:ReadXmlPath)
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
    function New-TestXmlFile {
        param([string]$Directory, [string]$Name, [string]$Content)
        $path = Join-Path -Path $Directory -ChildPath $Name
        [System.IO.File]::WriteAllText($path, $Content)
        $path
    }
}
Describe 'Test-XmlFile' {
    It 'returns true for a valid XML file' {
        $path = New-TestXmlFile -Directory $TestDrive -Name 'valid.xml' -Content '<root><child>ok</child></root>'
        Test-XmlFile -Path $path | Should -BeTrue
    }
    It 'returns false for invalid XML or an empty file: <Label>' -ForEach @(
        @{ Label = 'invalid'; Content = '<root><child></root>' }
        @{ Label = 'empty'; Content = '' }
    ) {
        $path = New-TestXmlFile -Directory $TestDrive -Name "$Label.xml" -Content $Content
        $result = @(Test-XmlFile -Path $path 3>$null)
        $result.Count | Should -Be 1
        $result[0] | Should -BeFalse
    }
    It 'warns and outputs nothing for a missing file' {
        $path = Join-Path -Path $TestDrive -ChildPath 'missing.xml'
        $warnings = @()
        $result = @(Test-XmlFile -Path $path -WarningVariable warnings 3>$null)
        $result | Should -BeNullOrEmpty
        @($warnings).Count | Should -Be 1
        $warnings[0].Message | Should -BeExactly "$path does not exist"
    }
    It 'returns one boolean per path, in order' {
        $valid = New-TestXmlFile -Directory $TestDrive -Name 'valid.xml' -Content '<root />'
        $invalid = New-TestXmlFile -Directory $TestDrive -Name 'invalid.xml' -Content '<root><child></root>'
        $result = @(Test-XmlFile -Path @($valid, $invalid) 3>$null)
        $result.Count | Should -Be 2
        $result[0] | Should -BeTrue
        $result[1] | Should -BeFalse
    }
    It 'takes paths from the pipeline FullName property' {
        $valid = New-TestXmlFile -Directory $TestDrive -Name 'valid.xml' -Content '<root />'
        $invalid = New-TestXmlFile -Directory $TestDrive -Name 'invalid.xml' -Content '<root><child></root>'
        $piped = @(
            [pscustomobject]@{ FullName = $valid }
            [pscustomobject]@{ FullName = $invalid }
        )
        $result = @($piped | Test-XmlFile 3>$null)
        $result.Count | Should -Be 2
        $result[0] | Should -BeTrue
        $result[1] | Should -BeFalse
    }
    It 'takes paths from the pipeline by value as strings' {
        $valid = New-TestXmlFile -Directory $TestDrive -Name 'first.xml' -Content '<root />'
        $invalid = New-TestXmlFile -Directory $TestDrive -Name 'second.xml' -Content '<root><child></root>'
        $paths = @($valid, $invalid)
        $result = @($paths | Test-XmlFile 3>$null)
        $result.Count | Should -Be 2
        $result[0] | Should -BeTrue
        $result[1] | Should -BeFalse
    }
    It 'takes multiple FileInfo objects piped from Get-ChildItem' {
        $directory = Join-Path -Path $TestDrive -ChildPath 'piped-files'
        $null = New-Item -ItemType Directory -Path $directory
        $null = New-TestXmlFile -Directory $directory -Name 'a.xml' -Content '<root />'
        $null = New-TestXmlFile -Directory $directory -Name 'b.xml' -Content '<root><child></root>'
        $result = @(Get-ChildItem -LiteralPath $directory -Filter '*.xml' | Sort-Object Name | Test-XmlFile 3>$null)
        $result.Count | Should -Be 2
        $result[0] | Should -BeTrue
        $result[1] | Should -BeFalse
    }
    It 'binds paths from FullName and PSPath properties' {
        $valid = New-TestXmlFile -Directory $TestDrive -Name 'fullname.xml' -Content '<root />'
        $invalid = New-TestXmlFile -Directory $TestDrive -Name 'pspath.xml' -Content '<root><child></root>'
        $piped = @([pscustomobject]@{ FullName = $valid }, [pscustomobject]@{ PSPath = $invalid })
        $result = @($piped | Test-XmlFile 3>$null)
        $result.Count | Should -Be 2
        $result[0] | Should -BeTrue
        $result[1] | Should -BeFalse
    }
}
