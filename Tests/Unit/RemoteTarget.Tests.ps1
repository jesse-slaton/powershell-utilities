#Requires -Version 7.0
# Behavior tests for Modules/RemoteTarget. The module is imported (it only defines functions);
# New-PSSession, Get-PSSession, Invoke-Command and Remove-PSSession are mocked, so these run on any OS and never
# open a connection. The sessions are uninitialized PSSession objects from New-MockObject, which
# only have to bind to the -Session parameters.

Set-StrictMode -Version 3.0

BeforeAll {
    # Runs the -Module wrapper script block in a fresh runspace, as a remote target does, and
    # returns its output and errors instead of throwing, so a test can assert either.
    function script:Invoke-ModuleWrapperInCleanRunspace {
        param(
            [string]$Stub = '',
            [Parameter(Mandatory = $true)]
            [string]$Script,
            [object[]]$ArgumentList = @()
        )

        $shell = [powershell]::Create()
        try {
            if ($Stub) {
                $null = $shell.AddScript($Stub).AddStatement()
            }
            $null = $shell.AddScript($Script)
            foreach ($argument in $ArgumentList) {
                $null = $shell.AddArgument($argument)
            }
            $output = @()
            $errors = @()
            try {
                $output = @($shell.Invoke())
                $errors = @($shell.Streams.Error)
            } catch {
                # An explicit throw in the wrapper surfaces as an Invoke() exception instead of a
                # stream error; keep the errors written before it as well, so a test sees them all.
                $errors = @($shell.Streams.Error) + @($_.Exception.InnerException)
            }
            [pscustomobject]@{
                Output = $output
                Error  = $errors
            }
        } finally {
            $shell.Dispose()
        }
    }

    $repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    Import-Module (Join-Path -Path $repoRoot -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
    # The New-PSSession parameters a test may expect; Pester also lists each bound parameter's
    # aliases (Cn for ComputerName), and the command adds its own error handling parameters.
    $script:SessionParameterNames = @('ComputerName', 'Credential', 'Port', 'UseSSL', 'ConfigurationName', 'ThrottleLimit', 'HostName', 'UserName', 'KeyFilePath', 'Subsystem')
    # Repo modules and fixtures the -Module delivery tests read on this computer.
    $script:SupportPathManifest = Join-Path -Path $repoRoot -ChildPath 'Modules/SupportPath/SupportPath.psd1'
    $script:FixtureAlphaManifest = Join-Path -Path $repoRoot -ChildPath 'Tests/Fixtures/ModuleDelivery/FixtureAlpha/FixtureAlpha.psd1'
    $script:FixtureBetaManifest = Join-Path -Path $repoRoot -ChildPath 'Tests/Fixtures/ModuleDelivery/FixtureBeta/FixtureBeta.psd1'
}

AfterAll {
    Remove-Module -Name RemoteTarget -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
}

Describe 'Invoke-ScriptOnTarget' {
    BeforeEach {
        $script:OpenedSessions = @(
            New-MockObject -Type System.Management.Automation.Runspaces.PSSession
            New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        )
        # What Get-PSSession finds: the sessions PowerShell registered, returned or not.
        $script:RegisteredSessions = $script:OpenedSessions
        Mock New-PSSession -ModuleName RemoteTarget { $script:OpenedSessions }
        Mock Get-PSSession -ModuleName RemoteTarget { $script:RegisteredSessions }
        Mock Invoke-Command -ModuleName RemoteTarget { 'remote result' }
        Mock Remove-PSSession -ModuleName RemoteTarget {}
        Mock Test-SshRemotingSupport -ModuleName RemoteTarget { $true }
    }

    Context 'with no target' {
        It 'runs the script block in this process with its arguments and touches no session cmdlet' {
            $result = Invoke-ScriptOnTarget -ScriptBlock { param($First, $Second) "$First-$Second-$PID" } -ArgumentList 'a', 'b'
            $result | Should -Be "a-b-$PID"
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'returns the output objects unchanged, without PSComputerName' {
            $result = @(Invoke-ScriptOnTarget -ScriptBlock { [pscustomobject]@{ Name = 'x' } })
            $result.Count | Should -Be 1
            @($result[0].PSObject.Properties.Name) | Should -Be @('Name')
        }
    }

    Context 'over WinRM' {
        It 'opens one New-PSSession call for every name with the WinRM parameters, runs in those sessions and removes them' {
            $credential = [pscredential]::new('user', [securestring]::new())
            $result = Invoke-ScriptOnTarget -ScriptBlock { 'probe' } -ArgumentList 'arg' -ComputerName 'PC01', 'PC02' `
                -Credential $credential -Port 5986 -UseSSL -ConfigurationName 'JEA'
            $result | Should -Be 'remote result'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
                ($ComputerName -join ',') -eq 'PC01,PC02' -and $Credential.UserName -eq 'user' -and
                $Port -eq 5986 -and $UseSSL -and $ConfigurationName -eq 'JEA' -and -not $PesterBoundParameters.ContainsKey('HostName')
            }
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
                $Session.Count -eq 2 -and [object]::ReferenceEquals($Session[0], $script:OpenedSessions[0]) -and
                ($ArgumentList -join ',') -eq 'arg' -and "$ScriptBlock".Trim() -eq "'probe'"
            }
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
                # Explicitly off, so a global WhatIf or Confirm preference cannot leave a session open.
                $Session.Count -eq 2 -and [object]::ReferenceEquals($Session[1], $script:OpenedSessions[1]) -and
                $PesterBoundParameters['WhatIf'] -eq $false -and $PesterBoundParameters['Confirm'] -eq $false
            }
        }

        It 'passes only the parameters the caller gave' {
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
                (@($PesterBoundParameters.Keys | Where-Object { $_ -in $script:SessionParameterNames }) -join ',') -eq 'ComputerName'
            }
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
                -not $PesterBoundParameters.ContainsKey('ArgumentList') -and -not $PesterBoundParameters.ContainsKey('ThrottleLimit')
            }
        }

        It 'removes the sessions it opened when the script block throws' {
            Mock Invoke-Command -ModuleName RemoteTarget { throw 'remote failure' }
            { Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01' } | Should -Throw '*remote failure*'
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
        }

        It 'does not run or remove anything when no session opened' {
            $script:RegisteredSessions = @()
            # The mocks write the connect error under the -ErrorAction they were given, as the
            # real New-PSSession does.
            Mock New-PSSession -ModuleName RemoteTarget { Write-Error -Message 'cannot connect' -ErrorAction $PesterBoundParameters['ErrorAction'] }
            $result = Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01' -ErrorVariable connectErrors -ErrorAction SilentlyContinue # the error is asserted below
            $result | Should -BeNullOrEmpty
            "$connectErrors" | Should -Match 'cannot connect'
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'writes the error for a target that cannot be reached and still runs on the others' {
            Mock New-PSSession -ModuleName RemoteTarget {
                Write-Error -Message 'cannot connect to PC02' -ErrorAction $PesterBoundParameters['ErrorAction']
                $script:OpenedSessions[0]
            }
            $result = Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01', 'PC02' -ErrorVariable connectErrors -ErrorAction SilentlyContinue # the error is asserted below
            $result | Should -Be 'remote result'
            @($connectErrors).Count | Should -Be 1
            "$connectErrors" | Should -Match 'cannot connect to PC02'
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
        }

        It 'removes the sessions that did open when the caller stops on the first error' {
            Mock New-PSSession -ModuleName RemoteTarget {
                Write-Error -Message 'cannot connect to PC02' -ErrorAction $PesterBoundParameters['ErrorAction']
                $script:OpenedSessions[0]
            }
            { Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01', 'PC02' -ErrorAction Stop } | Should -Throw '*cannot connect to PC02*'
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
                [object]::ReferenceEquals($Session[0], $script:OpenedSessions[0])
            }
        }

        It 'writes a throw on the only target as an error, and stops only with -ErrorAction Stop' {
            Mock Invoke-Command -ModuleName RemoteTarget { throw [System.Management.Automation.RemoteException]::new('bad target') }
            $failures = @()
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01' -ErrorAction SilentlyContinue -ErrorVariable failures # asserted below
            "$($failures[-1])" | Should -Be 'bad target'
            { Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01' -ErrorAction Stop } | Should -Throw '*bad target*'
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 2 -Exactly
        }

        It 'removes a session that opened but was never returned when connecting is interrupted' {
            $script:RegisteredSessions = @($script:OpenedSessions[0])
            Mock New-PSSession -ModuleName RemoteTarget { throw 'interrupted' }
            { Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01', 'PC02' } | Should -Throw '*interrupted*'
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
                $Session.Count -eq 1 -and [object]::ReferenceEquals($Session[0], $script:OpenedSessions[0])
            }
        }

        It 'looks for its sessions by names that are unique to the call' {
            $script:Names = [System.Collections.Generic.List[string]]::new()
            $script:Lookups = [System.Collections.Generic.List[string]]::new()
            Mock New-PSSession -ModuleName RemoteTarget { $Name | ForEach-Object { $script:Names.Add($_) }; $script:OpenedSessions }
            Mock Get-PSSession -ModuleName RemoteTarget { $script:Lookups.Add($Name[0]) }
            1..2 | ForEach-Object { Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01', 'PC02' }
            @($script:Names | Select-Object -Unique).Count | Should -Be 4
            @($script:Names | Where-Object { $_ -like $script:Lookups[0] }) | Should -Be $script:Names[0..1]
            @($script:Names | Where-Object { $_ -like $script:Lookups[1] }) | Should -Be $script:Names[2..3]
        }

        It 'forwards -ThrottleLimit to New-PSSession and Invoke-Command' {
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01', 'PC02' -ThrottleLimit 4
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $ThrottleLimit -eq 4 }
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $ThrottleLimit -eq 4 }
        }
    }

    Context 'over SSH' {
        It 'opens SSH sessions for -HostName with the SSH parameters and removes them' {
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -HostName 'admin@srv01', 'srv02' -UserName 'admin' `
                -KeyFilePath '/keys/id' -Port 2222 -Subsystem 'pwsh'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
                ($HostName -join ',') -eq 'admin@srv01,srv02' -and $UserName -eq 'admin' -and
                $KeyFilePath -eq '/keys/id' -and $Port -eq 2222 -and $Subsystem -eq 'pwsh' -and
                -not $PesterBoundParameters.ContainsKey('ComputerName')
            }
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
        }

        It 'opens SSH sessions to the -ComputerName names with -SSHTransport' {
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'srv01' -SSHTransport -UserName 'admin'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
                $HostName -eq 'srv01' -and $UserName -eq 'admin' -and -not $PesterBoundParameters.ContainsKey('ComputerName')
            }
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
        }

        It 'forwards -ThrottleLimit to Invoke-Command' {
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -HostName 'srv01', 'srv02' -ThrottleLimit 2
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $ThrottleLimit -eq 2 }
        }

        It 'connects to at most 32 hosts per call when no -ThrottleLimit is given' {
            $script:BatchSizes = [System.Collections.Generic.List[int]]::new()
            Mock New-PSSession -ModuleName RemoteTarget { $script:BatchSizes.Add(@($HostName).Count); $script:OpenedSessions[0] }
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -HostName (1..70 | ForEach-Object { "srv$_" })
            $script:BatchSizes | Should -Be @(32, 32, 6)
        }

        It 'connects to at most -ThrottleLimit hosts per call and reports an error from every call' {
            $script:Batches = [System.Collections.Generic.List[string]]::new()
            Mock New-PSSession -ModuleName RemoteTarget {
                $script:Batches.Add($HostName -join ',')
                Write-Error -Message "cannot connect from $($HostName[0])" -ErrorAction $PesterBoundParameters['ErrorAction']
                $script:OpenedSessions[0]
            }
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -HostName 'a', 'b', 'c' -ThrottleLimit 2 -ErrorVariable connectErrors -ErrorAction SilentlyContinue # the errors are asserted below
            $script:Batches | Should -Be @('a,b', 'c')
            "$connectErrors" | Should -Match 'from a.*from c'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly -ParameterFilter { $PesterBoundParameters.ContainsKey('ThrottleLimit') }
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $Session.Count -eq 2 }
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $Session.Count -eq 2 }
        }

        It 'connects in one call when -ThrottleLimit is above the number of hosts' {
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -HostName 'a', 'b' -ThrottleLimit 2147483647
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
        }

        It 'refuses <Name> on Windows PowerShell 5.1 instead of falling back to WinRM' -ForEach @(
            @{ Name = '-HostName'; Target = @{ HostName = 'srv01' } }
            @{ Name = '-ComputerName -SSHTransport'; Target = @{ ComputerName = 'srv01'; SSHTransport = $true } }
        ) {
            Mock Test-SshRemotingSupport -ModuleName RemoteTarget { $false }
            { Invoke-ScriptOnTarget -ScriptBlock { 1 } @Target } | Should -Throw '*needs PowerShell 7*'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'still allows WinRM on Windows PowerShell 5.1' {
            Mock Test-SshRemotingSupport -ModuleName RemoteTarget { $false }
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01' | Should -Be 'remote result'
        }
    }

    Context 'with caller sessions' {
        It 'runs in the sessions given, forwards -ThrottleLimit, and never opens or removes a session' {
            $callerSessions = @(New-MockObject -Type System.Management.Automation.Runspaces.PSSession)
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -Session $callerSessions -ThrottleLimit 8 | Should -Be 'remote result'
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
                [object]::ReferenceEquals($Session[0], $callerSessions[0]) -and $ThrottleLimit -eq 8
            }
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'leaves the caller sessions open when the script block throws' {
            Mock Invoke-Command -ModuleName RemoteTarget { throw 'remote failure' }
            $callerSessions = @(New-MockObject -Type System.Management.Automation.Runspaces.PSSession)
            { Invoke-ScriptOnTarget -ScriptBlock { 1 } -Session $callerSessions } | Should -Throw '*remote failure*'
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }
    }

    Context 'with -BoundParameters' {
        It 'runs locally when the caller bound no target parameter' {
            $bound = @{ Name = 'WinRM'; Verbose = [switch]$true }
            Invoke-ScriptOnTarget -ScriptBlock { param($Value) "local $Value" } -ArgumentList 'x' -BoundParameters $bound |
                Should -Be 'local x'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'forwards only the target parameters, dropping a switch set to $false' {
            $bound = @{ ComputerName = @('PC01'); Port = 5985; UseSSL = [switch]$false; Name = 'WinRM'; OutputPath = 'D:\x' }
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -BoundParameters $bound | Should -Be 'remote result'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
                (@($PesterBoundParameters.Keys | Where-Object { $_ -in $script:SessionParameterNames } | Sort-Object) -join ',') -eq 'ComputerName,Port'
            }
        }

        It 'treats a plain Boolean $false for a switch as not given' {
            Invoke-ScriptOnTarget -ScriptBlock { 'local' } -BoundParameters @{ UseSSL = $false } | Should -Be 'local'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -BoundParameters @{ ComputerName = 'PC01'; SSHTransport = $false } | Should -Be 'remote result'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $ComputerName -eq 'PC01' }
        }

        It 'accepts a real $PSBoundParameters from a calling function' {
            function Invoke-Caller {
                [CmdletBinding()]
                param ([string]$OutputPath, [string[]]$ComputerName, [switch]$UseSSL)
                Invoke-ScriptOnTarget -ScriptBlock { 1 } -BoundParameters $PSBoundParameters -ErrorAction Stop
            }
            Invoke-Caller -OutputPath 'D:\x' | Should -Be 1
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
            Invoke-Caller -OutputPath 'D:\x' -ComputerName 'PC01' | Should -Be 'remote result'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
                (@($PesterBoundParameters.Keys | Where-Object { $_ -in $script:SessionParameterNames } | Sort-Object) -join ',') -eq 'ComputerName'
            }
        }

        It 'selects SSH from -ComputerName with -SSHTransport' {
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -BoundParameters @{ ComputerName = 'srv01'; SSHTransport = [switch]$true }
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $HostName -eq 'srv01' }
        }

        It 'passes caller sessions through without removing them' {
            $callerSessions = @(New-MockObject -Type System.Management.Automation.Runspaces.PSSession)
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -BoundParameters @{ Session = $callerSessions; ThrottleLimit = 3 }
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter { $ThrottleLimit -eq 3 }
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }
    }

    Context 'with -Module' {
        BeforeEach {
            $script:SentScriptBlock = $null
            $script:SentArgumentList = $null
            Mock Invoke-Command -ModuleName RemoteTarget {
                $script:SentScriptBlock = $ScriptBlock
                $script:SentArgumentList = $ArgumentList
                'remote result'
            }
        }

        It 'refuses a missing path before opening any session, under <Preference>' -ForEach @(
            foreach ($preference in 'Continue', 'Stop') { @{ Preference = $preference } }
        ) {
            $previous = $ErrorActionPreference
            try {
                $ErrorActionPreference = $Preference
                { Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01' -Module (Join-Path -Path $TestDrive -ChildPath 'missing.psd1') } | Should -Throw '*does not exist or is not a file*'
            } finally { $ErrorActionPreference = $previous }
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'refuses a path that is not a .psd1, under <Preference>' -ForEach @(
            foreach ($preference in 'Continue', 'Stop') { @{ Preference = $preference } }
        ) {
            $notManifest = Join-Path -Path $TestDrive -ChildPath 'NotAManifest.psm1'
            Set-Content -LiteralPath $notManifest -Value 'Set-StrictMode -Version 3.0'
            $previous = $ErrorActionPreference
            try {
                $ErrorActionPreference = $Preference
                { Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01' -Module $notManifest } | Should -Throw '*is not a module manifest*'
            } finally { $ErrorActionPreference = $previous }
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'refuses a manifest with no sibling .psm1, under <Preference>' -ForEach @(
            foreach ($preference in 'Continue', 'Stop') { @{ Preference = $preference } }
        ) {
            $manifest = Join-Path -Path $TestDrive -ChildPath 'NoLoader.psd1'
            Set-Content -LiteralPath $manifest -Value "@{ RootModule = 'NoLoader.psm1' }"
            $previous = $ErrorActionPreference
            try {
                $ErrorActionPreference = $Preference
                { Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01' -Module $manifest } | Should -Throw '*no sibling loader*'
            } finally { $ErrorActionPreference = $previous }
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'sends the wrapper and the payload, script text and caller arguments to Invoke-Command, under <Preference>' -ForEach @(
            foreach ($preference in 'Continue', 'Stop') { @{ Preference = $preference } }
        ) {
            $previous = $ErrorActionPreference
            try {
                $ErrorActionPreference = $Preference
                Invoke-ScriptOnTarget -ScriptBlock { param($Folder) Resolve-SupportPath -Kind Support -Path $Folder } -ArgumentList 'D:\Reports' -ComputerName 'PC01' -Module $script:SupportPathManifest | Should -Be 'remote result'
            } finally { $ErrorActionPreference = $previous }
            "$($script:SentScriptBlock)" | Should -Match 'New-Module'
            "$($script:SentScriptBlock)" | Should -Match 'Remove-Module'
            $script:SentArgumentList.Count | Should -Be 3
            $script:SentArgumentList[0][0].Name | Should -Be 'SupportPath'
            "$($script:SentArgumentList[1])" | Should -Match 'Resolve-SupportPath'
            $script:SentArgumentList[2] | Should -Be @('D:\Reports')
        }

        It 'sends the caller script block as today when -Module is not given' {
            Invoke-ScriptOnTarget -ScriptBlock { 'probe' } -ArgumentList 'arg' -ComputerName 'PC01' | Should -Be 'remote result'
            "$($script:SentScriptBlock)".Trim() | Should -Be "'probe'"
            $script:SentArgumentList.Count | Should -Be 1
        }

        It 'forwards a Module key inside -BoundParameters' {
            $bound = @{ ComputerName = @('PC01'); Module = @($script:SupportPathManifest) }
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -BoundParameters $bound | Should -Be 'remote result'
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly -ParameterFilter {
                $ArgumentList.Count -eq 3 -and $ArgumentList[0][0].Name -eq 'SupportPath'
            }
        }

        It 'forwards a directly passed -Module beside -BoundParameters' {
            $bound = @{ ComputerName = @('PC01') }
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -Module $script:SupportPathManifest -BoundParameters $bound | Should -Be 'remote result'
            "$($script:SentScriptBlock)" | Should -Match 'New-Module'
            $script:SentArgumentList.Count | Should -Be 3
            $script:SentArgumentList[0][0].Name | Should -Be 'SupportPath'
        }

        It 'uses a directly passed -Module over a Module key inside -BoundParameters' {
            $bound = @{ ComputerName = @('PC01'); Module = @($script:SupportPathManifest) }
            Invoke-ScriptOnTarget -ScriptBlock { 1 } -Module $script:FixtureAlphaManifest -BoundParameters $bound | Should -Be 'remote result'
            @($script:SentArgumentList[0]).Name | Should -Be @('FixtureAlpha')
        }

        It 'allows $using: inside a nested script block, which the target resolves itself' {
            Invoke-ScriptOnTarget -ScriptBlock { 1, 2 | ForEach-Object -Parallel { $_ * $using:Factor } } -ComputerName 'PC01' -Module $script:SupportPathManifest | Should -Be 'remote result'
        }

        It 'refuses a $using: in the body of a function script block' {
            function Get-UsingProbe { 'before'; $using:LocalValue }
            { Invoke-ScriptOnTarget -ScriptBlock ${function:Get-UsingProbe} -ComputerName 'PC01' -Module $script:SupportPathManifest } | Should -Throw '*cannot reach it*'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'refuses a script block that uses $using: before opening any session' {
            { Invoke-ScriptOnTarget -ScriptBlock { $using:LocalValue } -ComputerName 'PC01' -Module $script:SupportPathManifest } | Should -Throw '*cannot reach it*'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'refuses a manifest with no Public folder, before opening any session' {
            $folder = Join-Path -Path $TestDrive -ChildPath 'NoPublic'
            $null = New-Item -ItemType Directory -Path $folder
            Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'NoPublic.psd1') -Value "@{ RootModule = 'NoPublic.psm1'; FunctionsToExport = @('Get-Thing') }"
            Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'NoPublic.psm1') -Value 'Set-StrictMode -Version 3.0'
            { Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01' -Module (Join-Path -Path $folder -ChildPath 'NoPublic.psd1') } | Should -Throw '*Public folder has no .ps1*'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'refuses a manifest with an empty FunctionsToExport, before opening any session' {
            $folder = Join-Path -Path $TestDrive -ChildPath 'EmptyExports'
            $null = New-Item -ItemType Directory -Path (Join-Path -Path $folder -ChildPath 'Public')
            Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'EmptyExports.psd1') -Value "@{ RootModule = 'EmptyExports.psm1'; FunctionsToExport = @() }"
            Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'EmptyExports.psm1') -Value 'Set-StrictMode -Version 3.0'
            Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'Public/Get-Thing.ps1') -Value 'function Get-Thing { 1 }'
            { Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01' -Module (Join-Path -Path $folder -ChildPath 'EmptyExports.psd1') } | Should -Throw '*exports no functions*'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'resolves a bare manifest name against the current location' {
            Push-Location -Path (Split-Path -Parent $script:SupportPathManifest)
            try {
                Invoke-ScriptOnTarget -ScriptBlock { 1 } -ComputerName 'PC01' -Module 'SupportPath.psd1' | Should -Be 'remote result'
            } finally {
                Pop-Location
            }
            "$($script:SentScriptBlock)" | Should -Match 'New-Module'
            $script:SentArgumentList[0][0].Name | Should -Be 'SupportPath'
        }

        It 'validates -Module on the local path' {
            { Invoke-ScriptOnTarget -ScriptBlock { 1 } -Module (Join-Path -Path $TestDrive -ChildPath 'missing.psd1') } | Should -Throw '*does not exist or is not a file*'
            Invoke-ScriptOnTarget -ScriptBlock { 'local' } -Module $script:SupportPathManifest | Should -Be 'local'
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }
    }

    Context 'with -Module in a clean runspace' {
        # These run in a fresh [powershell]::Create() runspace whose language mode is FullLanguage and
        # whose error preference is its own default, so the caller's $ErrorActionPreference cannot reach
        # them; the wrapper's error handling is what the tests assert.
        It 'builds SupportPath in memory and runs its exported function' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:SupportPathManifest
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $result = Invoke-ModuleWrapperInCleanRunspace -Script $wrapper.ToString() -ArgumentList @($payload, 'param($Given) Resolve-SupportPath -Kind Support -Path $Given', @('D:\Given'))
            @($result.Output) | Should -Be @('D:\Given')
            $result.Error.Count | Should -Be 0
        }

        It 'does not export the private helpers' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:SupportPathManifest
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $result = Invoke-ModuleWrapperInCleanRunspace -Script $wrapper.ToString() -ArgumentList @($payload, 'Get-Command Read-EnvironmentVariable -ErrorAction SilentlyContinue', @())
            @($result.Output).Count | Should -Be 0
        }

        It 'applies strict mode inside the modules' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:FixtureAlphaManifest
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $result = Invoke-ModuleWrapperInCleanRunspace -Script $wrapper.ToString() -ArgumentList @($payload, 'Test-FixtureStrictMode', @())
            $result.Error.Count | Should -Be 1
            "$($result.Error[0])" | Should -Match 'cannot be retrieved because it has not been set'
        }

        It 'loads two modules in order so the second may call the first' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList @($script:FixtureAlphaManifest, $script:FixtureBetaManifest)
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $result = Invoke-ModuleWrapperInCleanRunspace -Script $wrapper.ToString() -ArgumentList @($payload, 'Get-FixtureBetaValue', @())
            @($result.Output) | Should -Be @('beta-alpha-secret')
            $result.Error.Count | Should -Be 0
        }

        It 'removes the modules it loaded' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:FixtureAlphaManifest
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $shell = [powershell]::Create()
            try {
                $null = $shell.AddScript($wrapper.ToString())
                $null = $shell.AddArgument($payload)
                $null = $shell.AddArgument('Get-FixtureAlphaValue')
                $null = $shell.AddArgument(@())
                $null = $shell.AddStatement().AddScript('@(Get-Module -Name FixtureAlpha -ErrorAction SilentlyContinue).Count')
                $out = @($shell.Invoke())
                $out[0] | Should -Be 'alpha-secret'
                $out[1] | Should -Be 0
            } finally {
                $shell.Dispose()
            }
        }

        It 'writes no file on the target' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:SupportPathManifest
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $tmp = Join-Path -Path $TestDrive -ChildPath ('module-delivery-' + [guid]::NewGuid().ToString('N'))
            $null = New-Item -ItemType Directory -Path $tmp
            $stub = "Set-Location -LiteralPath '$($tmp.Replace("'", "''"))'"
            $result = Invoke-ModuleWrapperInCleanRunspace -Stub $stub -Script $wrapper.ToString() -ArgumentList @($payload, 'param($Given) Resolve-SupportPath -Kind Support -Path $Given', @('D:\Given'))
            @($result.Output) | Should -Be @('D:\Given')
            @(Get-ChildItem -LiteralPath $tmp -Force).Count | Should -Be 0
        }

        It 'carries file text, never the source paths, and builds from that text after the source is deleted' {
            $copy = Join-Path -Path $TestDrive -ChildPath 'copied-fixture'
            $null = New-Item -ItemType Directory -Path (Join-Path -Path $copy -ChildPath 'FixtureAlpha')
            Copy-Item -Path (Join-Path -Path (Split-Path -Parent $script:FixtureAlphaManifest) -ChildPath '*') -Destination (Join-Path -Path $copy -ChildPath 'FixtureAlpha') -Recurse
            $copyManifest = Join-Path -Path $copy -ChildPath 'FixtureAlpha/FixtureAlpha.psd1'
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $copyManifest
            # The payload holds only the file text and manifest metadata, no path properties.
            @($payload[0].PSObject.Properties.Name) | Should -Not -Contain 'Manifest'
            @($payload[0].PSObject.Properties.Name) | Should -Not -Contain 'Path'
            ($payload[0].PublicFiles -join "`n") | Should -Match 'function Get-FixtureAlphaValue'
            ($payload[0].PrivateFiles -join "`n") | Should -Match 'function Get-FixtureAlphaSecret'
            # Delete the source, then run the wrapper: the module must still load from the text.
            Remove-Item -LiteralPath $copy -Recurse -Force
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $result = Invoke-ModuleWrapperInCleanRunspace -Script $wrapper.ToString() -ArgumentList @($payload, 'Get-FixtureAlphaValue', @())
            @($result.Output) | Should -Be @('alpha-secret')
            $result.Error.Count | Should -Be 0
        }

        It 'refuses a module whose PowerShellVersion the endpoint cannot meet' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:SupportPathManifest
            $payload[0].PowerShellVersion = '99.0'
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $result = Invoke-ModuleWrapperInCleanRunspace -Script $wrapper.ToString() -ArgumentList @($payload, '1', @())
            $result.Error.Count | Should -Be 1
            "$($result.Error[0])" | Should -Match 'needs PowerShell 99.0'
            "$($result.Error[0])" | Should -Match 'PowerShell.7'
        }

        It 'refuses a module whose edition the endpoint does not match' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:SupportPathManifest
            $payload[0].CompatiblePSEditions = @('Desktop')
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $result = Invoke-ModuleWrapperInCleanRunspace -Script $wrapper.ToString() -ArgumentList @($payload, '1', @())
            $result.Error.Count | Should -Be 1
            "$($result.Error[0])" | Should -Match 'needs the Desktop edition'
            "$($result.Error[0])" | Should -Match 'default Microsoft.PowerShell endpoint'
            "$($result.Error[0])" | Should -Not -Match 'PowerShell.7'
        }

        It 'accepts a required module given <Case>' -ForEach @(
            @{ Case = 'as a hashtable naming a loaded module'; Required = @(@{ ModuleName = 'Microsoft.PowerShell.Utility'; ModuleVersion = '1.0' }) }
            @{ Case = 'by the name of an installed module that is not loaded'; Required = @('PSReadLine') }
            @{ Case = 'by the name of a module earlier in the payload'; Required = @('FixtureAlpha') }
        ) {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:FixtureAlphaManifest, $script:FixtureBetaManifest
            $payload[1].RequiredModules = $Required
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $result = Invoke-ModuleWrapperInCleanRunspace -Script $wrapper.ToString() -ArgumentList @($payload, 'Get-FixtureBetaValue', @())
            $result.Error.Count | Should -Be 0
            @($result.Output) | Should -Be @('beta-alpha-secret')
        }

        It 'refuses a module with a required module that is not available' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:SupportPathManifest
            $payload[0].RequiredModules = @('NoSuchModuleXYZ123')
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $result = Invoke-ModuleWrapperInCleanRunspace -Script $wrapper.ToString() -ArgumentList @($payload, '1', @())
            $result.Error.Count | Should -Be 1
            "$($result.Error[0])" | Should -Match "needs the module 'NoSuchModuleXYZ123'"
        }

        It 'refuses a ConstrainedLanguage endpoint' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:SupportPathManifest
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $stub = '$ExecutionContext.SessionState.LanguageMode = [System.Management.Automation.PSLanguageMode]::ConstrainedLanguage'
            $result = Invoke-ModuleWrapperInCleanRunspace -Stub $stub -Script $wrapper.ToString() -ArgumentList @($payload, '1', @())
            $result.Error.Count | Should -Be 1
            "$($result.Error[0])" | Should -Match 'needs a FullLanguage endpoint'
        }

        It 'exports the manifest aliases' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:FixtureAlphaManifest
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $result = Invoke-ModuleWrapperInCleanRunspace -Script $wrapper.ToString() -ArgumentList @($payload, 'Get-FixtureAlphaAlias', @())
            @($result.Output) | Should -Be @('alpha-secret')
            $result.Error.Count | Should -Be 0
        }

        It 'refuses when the session already has a command an export would replace' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:FixtureAlphaManifest
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $result = Invoke-ModuleWrapperInCleanRunspace -Stub 'function global:Get-FixtureAlphaValue { ''original'' }' -Script $wrapper.ToString() -ArgumentList @($payload, '1', @())
            $result.Error.Count | Should -Be 1
            "$($result.Error[0])" | Should -Match "already has a command named 'Get-FixtureAlphaValue'"
        }

        It 'refuses a module whose source does not parse, and removes the modules built before it' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:FixtureAlphaManifest, $script:FixtureBetaManifest
            $payload[1].PublicFiles = @('function Get-FixtureBetaValue { if ( }')
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $result = Invoke-ModuleWrapperInCleanRunspace -Script $wrapper.ToString() -ArgumentList @($payload, '''caller ran''', @())
            @($result.Output) | Should -Not -Contain 'caller ran'
            @($result.Error | Where-Object { "$_" -match "could not build 'FixtureBeta'" }).Count | Should -Be 1
        }

        It 'removes the modules even when the caller block turns on WhatIf' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:FixtureAlphaManifest
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $result = Invoke-ModuleWrapperInCleanRunspace -Script ('$w = ' + "{$wrapper}" + '; & $w @args; $global:WhatIfPreference = $false; [bool](Get-Module FixtureAlpha)') -ArgumentList @($payload, '$global:WhatIfPreference = $true', @())
            $result.Error.Count | Should -Be 0
            @($result.Output)[-1] | Should -BeFalse
        }

        It 'refuses when the session already has a module of the same name' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:FixtureAlphaManifest
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $stub = "Import-Module -Name '$($script:FixtureAlphaManifest.Replace("'", "''"))' -ErrorAction Stop"
            $result = Invoke-ModuleWrapperInCleanRunspace -Stub $stub -Script $wrapper.ToString() -ArgumentList @($payload, 'Get-FixtureAlphaValue', @())
            $result.Error.Count | Should -Be 1
            "$($result.Error[0])" | Should -Match 'already has a module with that name'
        }

        It 'leaves the caller block no variable beyond a plain runspace except reserved isot names' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:FixtureAlphaManifest
            $payload[0].RequiredModules = @('Microsoft.PowerShell.Utility')
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $caller = '(Get-Variable).Name'
            $plain = Invoke-ModuleWrapperInCleanRunspace -Script $caller
            $result = Invoke-ModuleWrapperInCleanRunspace -Script $wrapper.ToString() -ArgumentList @($payload, $caller, @())
            $result.Error.Count | Should -Be 0
            $extra = @($result.Output | Where-Object { $plain.Output -notcontains $_ -and $_ -notmatch '^(args|input|MyInvocation|PSBoundParameters|PSCmdlet|PSScriptRoot|PSCommandPath|_|this|foreach)$' })
            @($extra | Where-Object { $_ -notlike 'isot*' }) | Should -BeNullOrEmpty
            @($extra | Sort-Object) | Should -Be @('isotCallerArguments', 'isotCallerBlock', 'isotLoaded')
        }

        It 'does not expose the wrapper variables to the caller block' {
            $payload = InModuleScope RemoteTarget { Get-ScriptOnTargetModulePayload -Path $args } -ArgumentList $script:FixtureAlphaManifest
            $wrapper = InModuleScope RemoteTarget { Get-ScriptOnTargetModuleWrapper }
            $caller = 'param() [pscustomobject]@{ module = $module; entry = $entry; loaded = $loaded; payload = $ModulePayload; script = $CallerScript; args = $CallerArgs }'
            $result = Invoke-ModuleWrapperInCleanRunspace -Script $wrapper.ToString() -ArgumentList @($payload, $caller, @())
            $row = $result.Output[0]
            $row.module | Should -BeNullOrEmpty
            $row.entry | Should -BeNullOrEmpty
            $row.loaded | Should -BeNullOrEmpty
            $row.payload | Should -BeNullOrEmpty
            $row.script | Should -BeNullOrEmpty
            $row.args | Should -BeNullOrEmpty
            $result.Error.Count | Should -Be 0
        }
    }

    Context 'parameter sets' {
        It 'rejects <Name>' -ForEach @(
            @{ Name = '-ComputerName with -HostName'; Target = @{ ComputerName = 'a'; HostName = 'b' } }
            @{ Name = '-Credential with -HostName'; Target = @{ HostName = 'b'; Credential = [pscredential]::new('u', [securestring]::new()) } }
            @{ Name = '-UseSSL with -HostName'; Target = @{ HostName = 'b'; UseSSL = $true } }
            @{ Name = '-ThrottleLimit with no target'; Target = @{ ThrottleLimit = 2 } }
        ) {
            { Invoke-ScriptOnTarget -ScriptBlock { 1 } @Target } | Should -Throw
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }
    }
}

Describe 'Test-SshRemotingSupport' {
    It 'returns $true on PowerShell 7' {
        InModuleScope RemoteTarget { Test-SshRemotingSupport } | Should -BeTrue
    }
}
