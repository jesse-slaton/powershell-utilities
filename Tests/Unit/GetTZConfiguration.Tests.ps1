Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-Service -Parameter Name
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    # A stand-in for the 64-bit HKLM base key. $Keys maps a sub key path (any run of
    # backslashes counts as one) to a hashtable of its values; a path not in $Keys opens
    # as $null, as OpenSubKey does for a missing key. Opened paths are recorded.
    function New-FakeRegistry {
        param ([hashtable]$Keys)
        $fake = [pscustomobject]@{ Opened = [System.Collections.Generic.List[string]]::new(); Keys = $Keys }
        $fake | Add-Member -MemberType ScriptMethod -Name OpenSubKey -Value {
            param ($Path)
            $this.Opened.Add($Path)
            $normal = $Path -replace '\\+', '\'
            if (-not $this.Keys.ContainsKey($normal)) { return $null }
            $key = [pscustomobject]@{ Values = $this.Keys[$normal] }
            $key | Add-Member -MemberType ScriptMethod -Name GetValue -Value { param ($name) $this.Values[$name] }
            $key
        }
        $fake
    }

    $script:LocationKey = 'SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location'
    $script:ParametersKey = 'SYSTEM\CurrentControlSet\Services\W32Time\Parameters'
}

AfterAll {
    Remove-CommandStub -Name Get-Service
}

Describe 'Get-TimeZoneConfiguration' {
    BeforeEach {
        $script:Registry = New-FakeRegistry -Keys @{
            $script:LocationKey   = @{ Value = 'Allow' }
            $script:ParametersKey = @{ Type = 'NTP'; NtpServer = 'time.windows.com,0x9' }
        }
        Mock Open-LocalMachineRegistry64 { $script:Registry }
        Mock Get-Service { [pscustomobject]@{ Name = 'tzautoupdate'; StartType = 'Automatic'; Status = 'Running'; DisplayName = 'Auto Time Zone Updater' } }
    }

    It 'outputs <StartType>|<Status>|<LocationAllowed>|<TypeIsNTP>|<NtpServerMatches> as one line' {
        $line = @(Get-TimeZoneConfiguration)
        $line.Count | Should -Be 1
        $line[0] | Should -BeExactly 'Automatic|Running|True|True|True'
    }

    It 'reports the service start type and status as Get-Service gives them' {
        Mock Get-Service { [pscustomobject]@{ StartType = 'Manual'; Status = 'Stopped' } }
        Get-TimeZoneConfiguration | Should -BeExactly 'Manual|Stopped|True|True|True'
        Should -Invoke Get-Service -Times 1 -Exactly -ParameterFilter { $name -eq 'tzautoupdate' }
    }

    It 'reports False for location when it is not "Allow"' {
        $script:Registry = New-FakeRegistry -Keys @{
            $script:LocationKey   = @{ Value = 'Deny' }
            $script:ParametersKey = @{ Type = 'NTP'; NtpServer = 'time.windows.com,0x9' }
        }
        Get-TimeZoneConfiguration | Should -BeExactly 'Automatic|Running|False|True|True'
    }

    It 'reports False for Type when it is not "NTP"' {
        $script:Registry = New-FakeRegistry -Keys @{
            $script:LocationKey   = @{ Value = 'Allow' }
            $script:ParametersKey = @{ Type = 'NT5DS'; NtpServer = 'time.windows.com,0x9' }
        }
        Get-TimeZoneConfiguration | Should -BeExactly 'Automatic|Running|True|False|True'
    }

    It 'reports False for the server unless it is exactly time.windows.com,0x9' {
        $script:Registry = New-FakeRegistry -Keys @{
            $script:LocationKey   = @{ Value = 'Allow' }
            $script:ParametersKey = @{ Type = 'NTP'; NtpServer = 'time.windows.com,0x8' }
        }
        Get-TimeZoneConfiguration | Should -BeExactly 'Automatic|Running|True|True|False'
    }

    It 'reads the three values from the location consent key and the W32Time Parameters key' {
        $null = Get-TimeZoneConfiguration
        $opened = @($script:Registry.Opened | ForEach-Object { $_ -replace '\\+', '\' })
        $opened | Should -Be @($script:LocationKey, $script:ParametersKey, $script:ParametersKey)
    }

    It 'opens the 64-bit view of HKLM once' {
        $null = Get-TimeZoneConfiguration
        Should -Invoke Open-LocalMachineRegistry64 -Times 1 -Exactly
    }

    It 'reads only: it never calls a registry write or a service change' {
        Register-CommandStub -Name Set-Service, Start-Service -Parameter Name
        try {
            Mock Set-Service { }
            Mock Start-Service { }
            $null = Get-TimeZoneConfiguration
            Should -Invoke Set-Service -Times 0 -Exactly
            Should -Invoke Start-Service -Times 0 -Exactly
        } finally {
            Remove-CommandStub -Name Set-Service, Start-Service
        }
    }

    # A missing key makes OpenSubKey return $null, and the GetValue call on it fails. Run from the
    # script, with no try block above it, that error stops only the one statement and the line is
    # still written with an empty field. Pester runs every test inside a try block, which turns the
    # same statement-terminating error into an exception, so the test can only pin that it is raised.
    It 'raises the null-valued-expression error, never a quiet False, when a registry key is missing' {
        $script:Registry = New-FakeRegistry -Keys @{
            $script:ParametersKey = @{ Type = 'NTP'; NtpServer = 'time.windows.com,0x9' }
        }
        { Get-TimeZoneConfiguration } | Should -Throw '*null-valued expression*'
    }
}

Describe 'GetTZConfiguration.ps1' {
    It 'calls Get-TimeZoneConfiguration when it runs' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
        $calls = @($top | Where-Object { "$_" -ne 'Set-StrictMode -Version 3.0' })
        $calls.Count | Should -Be 1
        "$($calls[0])" | Should -BeExactly 'Get-TimeZoneConfiguration'
    }
}

Describe 'Open-LocalMachineRegistry64' {
    It 'opens the 64-bit view of HKLM on Windows' -Skip:($env:OS -ne 'Windows_NT') {
        $key = Open-LocalMachineRegistry64
        try {
            $key | Should -BeOfType ([Microsoft.Win32.RegistryKey])
            $key.View | Should -Be ([Microsoft.Win32.RegistryView]::Registry64)
            $key.Name | Should -Be 'HKEY_LOCAL_MACHINE'
        } finally {
            $key.Dispose()
        }
    }
}
