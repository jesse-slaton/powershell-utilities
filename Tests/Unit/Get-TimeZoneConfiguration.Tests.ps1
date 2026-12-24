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

Describe 'Get-TimeZoneConfiguration.ps1' {
    BeforeAll {
        Import-Module (Join-Path -Path (Get-RepoRoot) -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
        # The platform stubs as text, so the Pester mocks and the clean runspace use the same ones.
        $script:Stub = @"
function New-FakeRegistry {${function:New-FakeRegistry}}
function Open-RegistryStub { New-FakeRegistry -Keys @{ '$script:LocationKey' = @{ Value = 'Allow' }; '$script:ParametersKey' = @{ Type = 'NT5DS'; NtpServer = 'time.windows.com,0x9' } } }
function Get-ServiceStub { [pscustomobject]@{ StartType = 'Manual'; Status = 'Stopped' } }
"@
        . ([scriptblock]::Create($script:Stub))
    }

    AfterAll {
        Remove-Module -Name RemoteTarget -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
    }

    BeforeEach {
        # Unqualified on purpose: in a mock called from the script under test, $script: is
        # that script's scope, not this file's.
        $targetSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        $sentScripts = [System.Collections.Generic.List[scriptblock]]::new()
        Mock Open-LocalMachineRegistry64 { Open-RegistryStub }
        Mock Get-Service { Get-ServiceStub }
        Mock New-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Get-PSSession -ModuleName RemoteTarget { $targetSession }
        Mock Remove-PSSession -ModuleName RemoteTarget {}
        Mock Test-SshRemotingSupport -ModuleName RemoteTarget { $true }
        Mock Invoke-Command -ModuleName RemoteTarget { $sentScripts.Add($ScriptBlock); 'remote result' }
    }

    It 'runs on this computer with no target, without a session or the RemoteTarget module' {
        # A copy with no Modules folder beside it: importing the module would fail.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        $result = @(& (Join-Path -Path $TestDrive -ChildPath 'Get-TimeZoneConfiguration.ps1'))
        $result | Should -BeExactly @('Manual|Stopped|True|False|True')
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'runs on -ComputerName over WinRM on the PowerShell.7 endpoint by default' {
        & $script:ScriptPath -ComputerName 'PC01', 'PC02' -UseSSL | Should -Be 'remote result'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
            ($ComputerName -join ',') -eq 'PC01,PC02' -and $UseSSL -and $ConfigurationName -eq 'PowerShell.7'
        }
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
    }

    It 'uses the PowerShell.7 endpoint when -SSHTransport is given as false' {
        & $script:ScriptPath -ComputerName 'PC01' -SSHTransport:$false | Should -Be 'remote result'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
            "$ComputerName" -eq 'PC01' -and $ConfigurationName -eq 'PowerShell.7'
        }
    }

    It 'uses the endpoint given with -ConfigurationName' {
        & $script:ScriptPath -ComputerName 'PC01' -ConfigurationName 'JEA' | Should -Be 'remote result'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $ConfigurationName -eq 'JEA' }
    }

    It 'runs in caller sessions with no endpoint of its own and leaves them open' {
        $callerSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        & $script:ScriptPath -Session $callerSession -ThrottleLimit 3 | Should -Be 'remote result'
        Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
            [object]::ReferenceEquals($Session[0], $callerSession) -and $ThrottleLimit -eq 3
        }
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
    }

    It 'runs on -HostName over SSH with the SSH parameters and no endpoint' {
        & $script:ScriptPath -HostName 'admin@srv01' -KeyFilePath '/keys/id' | Should -Be 'remote result'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
            $HostName -eq 'admin@srv01' -and $KeyFilePath -eq '/keys/id' -and
            -not $PesterBoundParameters.ContainsKey('ComputerName') -and -not $PesterBoundParameters.ContainsKey('ConfigurationName')
        }
    }

    It 'runs on -ComputerName -SSHTransport over SSH with no endpoint' {
        & $script:ScriptPath -ComputerName 'srv01' -SSHTransport | Should -Be 'remote result'
        Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
            $HostName -eq 'srv01' -and -not $PesterBoundParameters.ContainsKey('ConfigurationName')
        }
    }

    It 'passes its error preference on, so an unreachable target stops the run only when asked' {
        Mock New-PSSession -ModuleName RemoteTarget { Write-Error -Message 'cannot connect to PC02' -ErrorAction $PesterBoundParameters['ErrorAction']; $targetSession }
        & $script:ScriptPath -ComputerName 'PC01', 'PC02' -ErrorAction SilentlyContinue | Should -Be 'remote result' # the error is asserted below
        { & $script:ScriptPath -ComputerName 'PC01', 'PC02' -ErrorAction Stop } | Should -Throw '*cannot connect to PC02*'
    }

    It 'sends a self-contained script block that gives the local output in a clean runspace' {
        $null = & $script:ScriptPath -ComputerName 'PC01'
        # The stub below replaces the registry wrapper, so check that the block defines it.
        $defined = @($sentScripts[0].Ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true).Name)
        $defined | Should -Be @('Open-LocalMachineRegistry64', 'Get-TimeZoneConfiguration')
        $shell = [powershell]::Create()
        try {
            # The alias stands in for the registry wrapper: an alias wins over the function the
            # script block defines, as it does for a Pester mock.
            $null = $shell.AddScript("$script:Stub; Set-Alias -Name Open-LocalMachineRegistry64 -Value Open-RegistryStub; Set-Alias -Name Get-Service -Value Get-ServiceStub").AddStatement().AddScript($sentScripts[0].ToString())
            $remote = @($shell.Invoke())
            @($shell.Streams.Error) | Should -BeNullOrEmpty
        } finally {
            $shell.Dispose()
        }
        $remote | Should -BeExactly @(& $script:ScriptPath)
        $remote | Should -BeExactly @('Manual|Stopped|True|False|True')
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
