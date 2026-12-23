#Requires -Version 5.1
# Behavior tests for Modules/SettingsBackup, on PowerShell 7 and Windows PowerShell 5.1. Every write
# goes to a fake key: Open-SettingRegistryKey is mocked inside the module, so no test writes the real
# registry. The reads of the real registry run on Windows only.
Set-StrictMode -Version 3.0

BeforeDiscovery {
    $script:OnWindows = $env:OS -eq 'Windows_NT'
}

BeforeAll {
    $script:ModuleFolder = Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/SettingsBackup'
    Import-Module -Name (Join-Path -Path $script:ModuleFolder -ChildPath 'SettingsBackup.psd1') -Force
}

AfterAll {
    Remove-Module -Name SettingsBackup -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
}

Describe 'SettingsBackup source' {
    It 'keeps the Windows calls that no mock can run: <Name>' -ForEach @(
        @{ Name = 'Open-SettingRegistryKey'; Folder = 'Private'; Expected = 'if ($Create) { return [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey($subKey) }' }
        @{ Name = 'Open-SettingRegistryKey'; Folder = 'Private'; Expected = 'return [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($subKey, $true)' }
        @{ Name = 'Get-SettingRegistryValue'; Folder = 'Public'; Expected = '[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames' }
    ) {
        $path = Join-Path -Path $script:ModuleFolder -ChildPath "$Folder/$Name.ps1"
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null)
        # Statements only: a comment or the help must not satisfy the check.
        $code = @($ast.EndBlock.Statements[0].Body.EndBlock.Statements | ForEach-Object { "$_" }) -join "`n"
        $code.Contains($Expected) | Should -BeTrue
        $code | Should -Not -Match '\[Microsoft\.Win32\.RegistryValueOptions\]::None'
    }
    It 'does not use the DisaStig module' {
        foreach ($file in @(Get-ChildItem -LiteralPath $script:ModuleFolder -Filter '*.ps*1' -File -Recurse)) {
            [System.IO.File]::ReadAllText($file.FullName) | Should -Not -Match 'DisaStig|-Stig'
        }
    }
}

Describe 'Get-SettingValueText' {
    It 'returns the kind and data as one text for <Kind> (<Case>)' -ForEach @(
        @{ Kind = 'DWord'; Case = 'signed'; Data = -1; Expected = 'dword|4294967295' }
        @{ Kind = 'DWord'; Case = 'unsigned text'; Data = '4294967295'; Expected = 'dword|4294967295' }
        @{ Kind = 'Dword'; Case = 'other case'; Data = 1; Expected = 'dword|1' }
        @{ Kind = 'QWord'; Case = 'negative'; Data = [long]::MinValue; Expected = 'qword|-9223372036854775808' }
        @{ Kind = 'Binary'; Case = 'bytes'; Data = [byte[]](0, 255); Expected = 'binary|00-FF' }
        @{ Kind = 'Binary'; Case = 'empty'; Data = [byte[]]@(); Expected = 'binary|' }
        @{ Kind = 'MultiString'; Case = 'two strings'; Data = [string[]]('a', 'b'); Expected = "multistring|2:a$([char]0)b" }
        @{ Kind = 'MultiString'; Case = 'empty'; Data = [string[]]@(); Expected = 'multistring|0:' }
        @{ Kind = 'String'; Case = 'text'; Data = 'High'; Expected = 'string|High' }
        @{ Kind = 'ExpandString'; Case = 'text'; Data = '%x%'; Expected = 'expandstring|%x%' }
    ) {
        Get-SettingValueText -Exists $true -Kind $Kind -Data $Data | Should -BeExactly $Expected
    }
    It 'returns absent for a value that does not exist' {
        Get-SettingValueText -Exists $false -Kind '' -Data $null | Should -BeExactly 'absent'
    }
}

Describe 'A recorded value' {
    BeforeAll {
        function Get-TestState { param($Entry) Get-SettingBackupState -Entry $Entry -ExistedName 'Existed' -TypeName 'Kind' -DataName 'Data' -Label 'The value' }
    }
    BeforeEach {
        $script:Log = [System.Collections.Generic.List[string]]::new()
        $script:Written = $null; $script:KeyExists = $true
        Mock Open-SettingRegistryKey -ModuleName SettingsBackup {
            $script:Log.Add("open:$($Key):$([bool]$Create)")
            if (-not $script:KeyExists) { return $null }
            $fake = [pscustomobject]@{ Log = $script:Log; Test = @{ } }
            $fake | Add-Member -MemberType ScriptMethod -Name SetValue -Value { param($Name, $Data, $Kind) $this.Log.Add("set:$($Name):$Kind"); $this.Test.Data = $Data; if ($Name -eq 'Denied') { throw 'access denied' } }
            $fake | Add-Member -MemberType ScriptMethod -Name DeleteValue -Value { param($Name, $Throw) $this.Log.Add("delete:$($Name):$Throw") }
            $fake | Add-Member -MemberType ScriptMethod -Name Dispose -Value { $this.Log.Add('dispose') }
            $script:Written = $fake.Test
            $fake
        }
        $script:Row = [pscustomobject]@{ Key = 'HKEY_LOCAL_MACHINE\SOFTWARE\Test'; ValueName = 'Mode'; Existed = $true; CurrentValueType = 'DWord'; ValueData = 1 }
    }
    It 'goes through JSON and back to the registry with its kind and data: <Kind> (<Case>)' -ForEach @(
        @{ Kind = 'String'; Case = 'text'; Data = 'a "b" \'; Type = [string] }
        @{ Kind = 'String'; Case = 'empty'; Data = ''; Type = [string] }
        @{ Kind = 'ExpandString'; Case = 'text'; Data = '%SystemRoot%\x'; Type = [string] }
        @{ Kind = 'MultiString'; Case = 'two strings'; Data = [string[]]('a', 'b'); Type = [string[]] }
        @{ Kind = 'MultiString'; Case = 'one string'; Data = [string[]]@('a'); Type = [string[]] }
        @{ Kind = 'MultiString'; Case = 'empty'; Data = [string[]]@(); Type = [string[]] }
        @{ Kind = 'Binary'; Case = 'bytes'; Data = [byte[]](0, 128, 255); Type = [byte[]] }
        @{ Kind = 'Binary'; Case = 'empty'; Data = [byte[]]@(); Type = [byte[]] }
        @{ Kind = 'DWord'; Case = 'signed 0xFFFFFFFF'; Data = -1; Type = [int] }
        @{ Kind = 'DWord'; Case = 'unsigned 0xFFFFFFFF'; Data = 4294967295; Type = [int] }
        @{ Kind = 'QWord'; Case = 'largest'; Data = [long]::MaxValue; Type = [long] }
    ) {
        # A fresh array: Windows PowerShell 5.1 can write another one as an object with value and Count.
        $value = $Data
        if ($Data -is [array]) { $value = @($Data) }
        $json = ConvertTo-Json -InputObject ([pscustomobject]@{ Existed = $true; Kind = $Kind; Data = $value })

        $state = Get-TestState -Entry ($json | ConvertFrom-Json)
        $script:Row.CurrentValueType = $state.ValueType; $script:Row.ValueData = $state.ValueData
        Restore-SettingRegistryValue -Row $script:Row

        $state.Existed | Should -BeTrue
        , $script:Written.Data | Should -BeOfType $Type
        Get-SettingValueText -Exists $true -Kind $Kind -Data $script:Written.Data | Should -BeExactly (Get-SettingValueText -Exists $true -Kind $Kind -Data $Data)
        $script:Log | Should -Be @('open:HKEY_LOCAL_MACHINE\SOFTWARE\Test:True', "set:Mode:$Kind", 'dispose')
    }
    It 'reads a value that did not exist, and deletes it on restore' {
        $state = Get-TestState -Entry ('{ "Existed": false, "Kind": "", "Data": null }' | ConvertFrom-Json)
        $state.Existed | Should -BeFalse
        $state.ValueType | Should -BeExactly ''
        $state.ValueData | Should -BeNullOrEmpty

        $script:Row.Existed = $false
        Restore-SettingRegistryValue -Row $script:Row
        $script:Log | Should -Be @('open:HKEY_LOCAL_MACHINE\SOFTWARE\Test:False', 'delete:Mode:False', 'dispose')
    }
    It 'deletes nothing when the key is gone, and throws when a key to write cannot be opened' {
        $script:KeyExists = $false
        { Restore-SettingRegistryValue -Row $script:Row } | Should -Throw "The registry key 'HKEY_LOCAL_MACHINE\SOFTWARE\Test' could not be opened."
        $script:Row.Existed = $false
        { Restore-SettingRegistryValue -Row $script:Row } | Should -Not -Throw
    }
    It 'closes the key and reports the error when the write fails' {
        $script:Row.ValueName = 'Denied'
        { Restore-SettingRegistryValue -Row $script:Row } | Should -Throw '*access denied*'
        $script:Log[-1] | Should -BeExactly 'dispose'
    }
    It 'refuses <Case>' -ForEach @(
        @{ Case = 'no Existed'; Json = '{ "Kind": "DWord", "Data": 1 }'; Message = 'The value has no true or false Existed.' }
        @{ Case = 'Existed as text'; Json = '{ "Existed": "true", "Kind": "DWord", "Data": 1 }'; Message = 'The value has no true or false Existed.' }
        @{ Case = 'data for a value that did not exist'; Json = '{ "Existed": false, "Data": 1 }'; Message = 'The value did not exist, but the backup has data for it.' }
        @{ Case = 'null data'; Json = '{ "Existed": true, "Kind": "DWord", "Data": null }'; Message = 'The value existed, but the backup has no data for it.' }
        @{ Case = 'no data'; Json = '{ "Existed": true, "Kind": "DWord" }'; Message = 'The value existed, but the backup has no data for it.' }
        @{ Case = 'no kind'; Json = '{ "Existed": true, "Data": "x" }'; Message = "The value has the unknown registry kind ''." }
        @{ Case = 'an unknown kind'; Json = '{ "Existed": true, "Kind": "Link", "Data": "x" }'; Message = "The value has the unknown registry kind 'Link'." }
        @{ Case = 'text as DWord'; Json = '{ "Existed": true, "Kind": "DWord", "Data": "1" }'; Message = 'The value does not fit DWord.' }
        @{ Case = 'a DWord above the range'; Json = '{ "Existed": true, "Kind": "DWord", "Data": 4294967296 }'; Message = 'The value does not fit DWord.' }
        @{ Case = 'a DWord below the range'; Json = '{ "Existed": true, "Kind": "DWord", "Data": -2147483649 }'; Message = 'The value does not fit DWord.' }
        @{ Case = 'text as QWord'; Json = '{ "Existed": true, "Kind": "QWord", "Data": "1" }'; Message = 'The value does not fit QWord.' }
        @{ Case = 'a byte out of range'; Json = '{ "Existed": true, "Kind": "Binary", "Data": [1, 256] }'; Message = 'The value does not fit Binary.' }
        @{ Case = 'a number in a MultiString'; Json = '{ "Existed": true, "Kind": "MultiString", "Data": ["a", 1] }'; Message = 'The value does not fit MultiString.' }
        @{ Case = 'a number as String'; Json = '{ "Existed": true, "Kind": "String", "Data": 1 }'; Message = 'The value does not fit String.' }
    ) {
        { Get-TestState -Entry ($Json | ConvertFrom-Json) } | Should -Throw $Message
    }
}

Describe 'Get-SettingRegistryValue on Windows' -Skip:(-not $script:OnWindows) {
    It 'reads <Name> as <Kind>, not expanded' -ForEach @(
        @{ Key = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion'; Name = 'CurrentBuild'; Kind = 'String'; Pattern = '^\d+$' }
        @{ Key = 'SOFTWARE\Microsoft\Windows NT\CurrentVersion'; Name = 'CurrentMajorVersionNumber'; Kind = 'DWord'; Pattern = '^\d+$' }
        @{ Key = 'HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'; Name = 'windir'; Kind = 'ExpandString'; Pattern = '^%SystemRoot%$' }
    ) {
        $value = Get-SettingRegistryValue -Key $Key -ValueName $Name
        $value.Exists | Should -BeTrue
        $value.ValueType | Should -BeExactly $Kind
        $value.ValueData | Should -Match $Pattern
    }
    It 'reports a missing <Case> as not existing' -ForEach @(
        @{ Case = 'value'; Key = 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft' }
        @{ Case = 'key'; Key = 'HKEY_LOCAL_MACHINE\SOFTWARE\SettingsBackup-test-missing' }
    ) {
        $value = Get-SettingRegistryValue -Key $Key -ValueName 'SettingsBackup-test-missing'
        $value.Exists | Should -BeFalse
        $value.ValueType | Should -BeExactly ''
        $value.ValueData | Should -BeNullOrEmpty
    }
}
