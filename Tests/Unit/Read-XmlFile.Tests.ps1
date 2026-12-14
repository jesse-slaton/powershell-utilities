Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
    function New-TestXmlFile {
        param([string]$Directory, [string]$Name, [string]$Content)
        $path = Join-Path -Path $Directory -ChildPath $Name
        [System.IO.File]::WriteAllText($path, $Content)
        $path
    }
}
Describe 'Read-XmlFile' {
    It 'reads a valid XML file and returns the XmlDocument' {
        $path = New-TestXmlFile -Directory $TestDrive -Name 'valid.xml' -Content '<settings><value>42</value></settings>'
        $xml = Read-XmlFile -Path $path
        $xml | Should -BeOfType [System.Xml.XmlDocument]
        $xml.DocumentElement.Name | Should -Be 'settings'
        $xml.DocumentElement.SelectSingleNode('value').InnerText | Should -Be '42'
    }
    It 'warns that the file is not valid XML and outputs nothing' {
        $path = New-TestXmlFile -Directory $TestDrive -Name 'invalid.xml' -Content '<settings><value></settings>'
        $warnings = @()
        $result = @(Read-XmlFile -Path $path -WarningVariable warnings 3>$null)
        $result | Should -BeNullOrEmpty
        @($warnings).Count | Should -Be 1
        $warnings[0].Message | Should -BeExactly "$path is not a valid XML file."
    }
    It 'warns that the file was not found and outputs nothing' {
        $path = Join-Path -Path $TestDrive -ChildPath 'missing.xml'
        $warnings = @()
        $result = @(Read-XmlFile -Path $path -WarningVariable warnings 3>$null)
        $result | Should -BeNullOrEmpty
        @($warnings).Count | Should -Be 1
        $warnings[0].Message | Should -BeExactly "$path not found"
    }
}
