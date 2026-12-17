#Requires -Version 7.0
# Behavior tests for Modules/RemoteTarget. The module is imported (it only defines functions);
# New-PSSession, Get-PSSession, Invoke-Command and Remove-PSSession are mocked, so these run on any OS and never
# open a connection. The sessions are uninitialized PSSession objects from New-MockObject, which
# only have to bind to the -Session parameters.

Set-StrictMode -Version 3.0

BeforeAll {
    $repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    Import-Module (Join-Path -Path $repoRoot -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
    # The New-PSSession parameters a test may expect; Pester also lists each bound parameter's
    # aliases (Cn for ComputerName), and the command adds its own error handling parameters.
    $script:SessionParameterNames = @('ComputerName', 'Credential', 'Port', 'UseSSL', 'ConfigurationName', 'ThrottleLimit', 'HostName', 'UserName', 'KeyFilePath', 'Subsystem')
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
