Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-ADComputer -Parameter Filter
    Register-CommandStub -Name Resolve-DnsName -Parameter Name
    Register-CommandStub -Name Get-CimInstance -Parameter Namespace, ClassName, ComputerName
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll {
    Remove-CommandStub -Name Get-ADComputer, Resolve-DnsName, Get-CimInstance
}

Describe 'Get-LoadAverageSample' {
    BeforeEach {
        Mock Start-Sleep { }
        Mock Get-CimInstance {
            [pscustomobject]@{ LoadPercentage = 50 }
            [pscustomobject]@{ LoadPercentage = 60 }
        }
    }

    It 'takes exactly 10 samples and divides the total by 10' {
        Get-LoadAverageSample | Should -Be 55
        Should -Invoke Get-CimInstance -Times 10 -Exactly
        Should -Invoke Start-Sleep -Times 10 -Exactly
    }

    It 'reads the LoadPercentage over CIM on the computer it runs on' {
        Get-LoadAverageSample | Out-Null
        Should -Invoke Get-CimInstance -Times 10 -Exactly -ParameterFilter {
            $ClassName -eq 'win32_processor' -and -not $PesterBoundParameters.ContainsKey('ComputerName')
        }
    }

    It 'stops on a CIM read error instead of counting the sample as zero' {
        Mock Get-CimInstance { Write-Error 'Access is denied.' }
        { $ErrorActionPreference = 'Continue'; Get-LoadAverageSample } | Should -Throw
        Should -Invoke Get-CimInstance -Times 1 -Exactly
        Should -Invoke Start-Sleep -Times 0 -Exactly
    }

    It 'asks Get-CimInstance to stop on an error' {
        Get-LoadAverageSample | Out-Null
        Should -Invoke Get-CimInstance -Times 10 -Exactly -ParameterFilter {
            $ErrorAction -eq 'Stop'
        }
    }
}

Describe 'Test-ComputerReachable' {
    It 'pings the computer once and returns the quiet result' {
        Mock Test-Connection { $true }
        Test-ComputerReachable -ComputerName 'server01' | Should -BeTrue
        Should -Invoke Test-Connection -Times 1 -Exactly -ParameterFilter {
            $TargetName -eq 'server01' -and $Quiet -and $Count -eq 1
        }
    }

    It 'returns false when the computer does not answer' {
        Mock Test-Connection { $false }
        Test-ComputerReachable -ComputerName 'server01' | Should -BeFalse
    }
}

Describe 'Get-ComputerLoadAverage' {
    BeforeEach {
        Mock Start-Sleep { }
        Mock Get-CimInstance { [pscustomobject]@{ LoadPercentage = 42 } }
        $sent = [System.Collections.Generic.List[hashtable]]::new()
        $targets = @()
        # Stands in for the helper: records what it was handed, runs the sent text as a target
        # would, then sends the output back through the remoting serializer with PSComputerName.
        function Invoke-ScriptOnTarget {
            [CmdletBinding()]
            param($ScriptBlock, $BoundParameters)
            $sent.Add(@{ ScriptBlock = $ScriptBlock; BoundParameters = $BoundParameters; ErrorAction = "$ErrorActionPreference" })
            $names = if ($BoundParameters.ContainsKey('ComputerName')) { $BoundParameters['ComputerName'] } else { $targets }
            foreach ($name in $names) {
                $xml = [System.Management.Automation.PSSerializer]::Serialize(@(& $ScriptBlock), 1)
                foreach ($item in [System.Management.Automation.PSSerializer]::Deserialize($xml)) {
                    $item | Add-Member -NotePropertyName PSComputerName -NotePropertyValue $name -PassThru
                }
            }
        }
    }

    It 'escapes single quotes in the AD filter' {
        $filterUsed = $null
        Mock Get-ADComputer { Set-Variable -Name filterUsed -Value $Filter -Scope 1 }
        Mock Resolve-DnsName { }
        Get-ComputerLoadAverage -BoundParameters @{ ComputerNameFilter = "o'brien*" }
        Should -Invoke Get-ADComputer -Times 1 -Exactly -ParameterFilter { $Filter -eq "Name -like 'o''brien*'" }
    }

    It 'hands the reachable AD computers to the helper as -ComputerName on PowerShell.7' {
        Mock Get-ADComputer { [pscustomobject]@{ DNSHostName = 'server01.contoso.com' } }
        Mock Resolve-DnsName { [pscustomobject]@{ Name = 'server01.contoso.com' } }
        $null = Get-ComputerLoadAverage -BoundParameters @{ ComputerNameFilter = 'server*' } -ReachabilityDefinition 'param($c) $true'
        Should -Invoke Get-ADComputer -Times 1 -Exactly -ParameterFilter { $Filter -eq "Name -like 'server*'" }
        $sent.Count | Should -Be 1
        $sent[0].BoundParameters.Keys | Sort-Object | Should -Be @('ComputerName', 'ConfigurationName')
        $sent[0].BoundParameters['ComputerName'] | Should -Be @('server01.contoso.com')
        $sent[0].BoundParameters['ConfigurationName'] | Should -BeExactly 'PowerShell.7'
    }

    It 'forwards the WinRM options with the AD computers and leaves the caller''s dictionary alone' {
        Mock Get-ADComputer { [pscustomobject]@{ DNSHostName = 'a' } }
        Mock Resolve-DnsName { [pscustomobject]@{ Name = 'a' } }
        $credential = [pscredential]::new('user', (ConvertTo-SecureString -String 'x' -AsPlainText -Force))
        $bound = @{ ComputerNameFilter = 'x'; Credential = $credential; UseSSL = [switch]$true; ThrottleLimit = 7; ConfigurationName = 'Microsoft.PowerShell' }
        $null = Get-ComputerLoadAverage -BoundParameters $bound -ReachabilityDefinition 'param($c) $true'
        $sent[0].BoundParameters['ThrottleLimit'] | Should -Be 7
        $sent[0].BoundParameters['UseSSL'] | Should -BeTrue
        [object]::ReferenceEquals($sent[0].BoundParameters['Credential'], $credential) | Should -BeTrue
        $sent[0].BoundParameters['ConfigurationName'] | Should -BeExactly 'Microsoft.PowerShell'
        $sent[0].BoundParameters.ContainsKey('ComputerNameFilter') | Should -BeFalse
        $bound.ContainsKey('ComputerNameFilter') | Should -BeTrue
        $bound.ContainsKey('ComputerName') | Should -BeFalse
    }

    It 'outputs "<name>," then the average for each target, in the order they come back' {
        Mock Get-ADComputer {
            [pscustomobject]@{ DNSHostName = 'a.contoso.com' }
            [pscustomobject]@{ DNSHostName = 'b.contoso.com' }
        }
        Mock Resolve-DnsName { [pscustomobject]@{ Name = $Name } }
        $result = @(Get-ComputerLoadAverage -BoundParameters @{ ComputerNameFilter = 'x' } -ReachabilityDefinition 'param($c) $true')
        $result.Count | Should -Be 4
        $names = @($result[0], $result[2])
        $names | Sort-Object | Should -Be @('a.contoso.com,', 'b.contoso.com,')
        $names | Should -Be @($sent[0].BoundParameters['ComputerName'] | ForEach-Object { "$_," })
        foreach ($index in 1, 3) {
            $result[$index] | Should -BeOfType [double]
            $result[$index] | Should -Be 42
            $result[$index].PSObject.Properties.Name | Should -Not -Contain 'PSComputerName'
        }
        ($result | Out-String) -replace '\r', '' | Should -BeExactly "$($names[0])`n42`n$($names[1])`n42`n"
    }

    It 'skips a computer that does not answer a ping without an error, and names it under -Verbose' {
        Mock Get-ADComputer {
            [pscustomobject]@{ DNSHostName = 'a' }
            [pscustomobject]@{ DNSHostName = 'b' }
        }
        Mock Resolve-DnsName { [pscustomobject]@{ Name = $Name } }
        $errors = @()
        $verbose = @(Get-ComputerLoadAverage -BoundParameters @{ ComputerNameFilter = 'x' } -ReachabilityDefinition 'param($c) $c -eq "a"' -Verbose -ErrorVariable errors 4>&1 |
                Where-Object { $_ -is [System.Management.Automation.VerboseRecord] })
        $errors.Count | Should -Be 0
        "$verbose" | Should -Match 'b does not answer a ping'
        $sent[0].BoundParameters['ComputerName'] | Should -Be @('a')
    }

    It 'outputs nothing and calls no helper when no computer answers' {
        Mock Get-ADComputer { [pscustomobject]@{ DNSHostName = 'a' } }
        Mock Resolve-DnsName { [pscustomobject]@{ Name = 'a' } }
        @(Get-ComputerLoadAverage -BoundParameters @{ ComputerNameFilter = 'x' } -ReachabilityDefinition 'param($c) $false').Count | Should -Be 0
        $sent.Count | Should -Be 0
    }

    It 'hands <Case> to the helper as given, with no AD lookup' -ForEach @(
        @{ Case = '-ComputerName'; Bound = @{ ComputerName = @('PC01') }; Expected = @{ ComputerName = @('PC01'); ConfigurationName = 'PowerShell.7' } }
        @{ Case = '-ComputerName with -ConfigurationName'; Bound = @{ ComputerName = @('PC01'); ConfigurationName = 'JEA' }; Expected = @{ ComputerName = @('PC01'); ConfigurationName = 'JEA' } }
        @{ Case = '-SSHTransport given as false'; Bound = @{ ComputerName = @('PC01'); SSHTransport = [switch]$false }; Expected = @{ ComputerName = @('PC01'); SSHTransport = $false; ConfigurationName = 'PowerShell.7' } }
        @{ Case = '-SSHTransport'; Bound = @{ ComputerName = @('srv01'); SSHTransport = [switch]$true }; Expected = @{ ComputerName = @('srv01'); SSHTransport = $true } }
        @{ Case = '-HostName'; Bound = @{ HostName = @('admin@srv01'); KeyFilePath = '/keys/id' }; Expected = @{ HostName = @('admin@srv01'); KeyFilePath = '/keys/id' } }
    ) {
        Mock Get-ADComputer { }
        $targets = @('srv01')
        $null = Get-ComputerLoadAverage -BoundParameters $Bound
        Should -Invoke Get-ADComputer -Times 0 -Exactly
        $sent[0].BoundParameters.Keys | Sort-Object | Should -Be @($Expected.Keys | Sort-Object)
        foreach ($key in $Expected.Keys) { "$($sent[0].BoundParameters[$key])" | Should -BeExactly "$($Expected[$key])" }
    }

    It 'names each -Session target by its PSComputerName' {
        $session = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
        $targets = @('PC01')
        $result = @(Get-ComputerLoadAverage -BoundParameters @{ Session = @($session) })
        [object]::ReferenceEquals($sent[0].BoundParameters['Session'][0], $session) | Should -BeTrue
        $sent[0].BoundParameters.ContainsKey('ConfigurationName') | Should -BeFalse
        $result | Should -Be @('PC01,', 42)
    }

    It 'sends the sampling function unchanged and calls it last, under strict mode' {
        $null = Get-ComputerLoadAverage -BoundParameters @{ ComputerName = @('PC01') }
        $ast = $sent[0].ScriptBlock.Ast
        $functions = @($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))
        $functions.Count | Should -Be 1
        "$($functions[0].Body)" | Should -BeExactly "$(${function:Get-LoadAverageSample}.Ast.Body)"
        "$($ast.EndBlock.Statements[0])" | Should -BeExactly 'Set-StrictMode -Version 3.0'
        "$($ast.EndBlock.Statements[-1])" | Should -BeExactly '[pscustomobject]@{ Average = Get-LoadAverageSample }'
    }

    It 'passes its error preference of <Preference> to the helper' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        & { Set-Variable -Name ErrorActionPreference -Value $Preference; $null = Get-ComputerLoadAverage -BoundParameters @{ ComputerName = @('PC01') } }
        $sent[0].ErrorAction | Should -BeExactly $Preference
    }
}

Describe 'Get-LoadAvg.ps1' {
    It 'takes -ComputerNameFilter as the default set, mandatory there, and the standard target sets' {
        $command = Get-Command -Name $script:ScriptPath
        @($command.ParameterSets | Where-Object { $_.IsDefault } | ForEach-Object { $_.Name }) | Should -Be @('ComputerNameFilter')
        @($command.ParameterSets.Name | Sort-Object) | Should -Be @('ComputerName', 'ComputerNameFilter', 'HostName', 'Session', 'SSHComputerName')
        $filter = $command.Parameters['ComputerNameFilter'].ParameterSets
        @($filter.Keys) | Should -Be @('ComputerNameFilter')
        $filter['ComputerNameFilter'].IsMandatory | Should -BeTrue
        $filter['ComputerNameFilter'].Position | Should -Be 0
        $filterSet = @($command.ParameterSets | Where-Object { $_.Name -eq 'ComputerNameFilter' })[0]
        foreach ($name in 'Credential', 'Port', 'UseSSL', 'ConfigurationName', 'ThrottleLimit') {
            $filterSet.Parameters.Name | Should -Contain $name
        }
        foreach ($name in 'HostName', 'SSHTransport', 'Session', 'ComputerName') {
            $filterSet.Parameters.Name | Should -Not -Contain $name
        }
    }

    Context 'with the helper standing in' {
        BeforeEach {
            Mock Import-Module { }
            Mock Get-ADComputer { [pscustomobject]@{ DNSHostName = 'server01' } }
            Mock Resolve-DnsName { [pscustomobject]@{ Name = 'server01' } }
            $handed = [System.Collections.Generic.List[object]]::new()
            function Invoke-ScriptOnTarget {
                param($ScriptBlock, $BoundParameters)
                $handed.Add($BoundParameters)
                [pscustomobject]@{ Average = 12.5; PSComputerName = 'server01' }
            }
        }

        It 'imports RemoteTarget and binds a positional filter as -ComputerNameFilter' {
            # The ping runs in parallel runspaces, where a mock of Test-Connection is not seen, so
            # here no computer answers; the function tests cover the reachable path.
            Mock Resolve-DnsName { [pscustomobject]@{ Name = 'host.invalid' } }
            $null = & $script:ScriptPath 'server*'
            Should -Invoke Import-Module -Times 1 -Exactly -ParameterFilter { $Name -like '*RemoteTarget.psd1' -and $ErrorAction -eq 'Stop' }
            Should -Invoke Get-ADComputer -Times 1 -Exactly -ParameterFilter { $Filter -eq "Name -like 'server*'" }
        }

        It 'hands -ComputerName and -ThrottleLimit to the helper without an AD lookup' {
            $null = & $script:ScriptPath -ComputerName 'PC01', 'PC02' -ThrottleLimit 3
            Should -Invoke Get-ADComputer -Times 0 -Exactly
            $handed[0]['ComputerName'] | Should -Be @('PC01', 'PC02')
            $handed[0]['ThrottleLimit'] | Should -Be 3
        }
    }

    Context 'through the real helper' {
        BeforeAll {
            Import-Module (Join-Path -Path (Get-RepoRoot) -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
        }

        AfterAll {
            Remove-Module -Name RemoteTarget -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
        }

        BeforeEach {
            $targetSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
            $opened = [System.Collections.Generic.List[string]]::new()
            Mock New-PSSession -ModuleName RemoteTarget {
                $opened.Add("$($PesterBoundParameters['ComputerName'])|$($PesterBoundParameters['ConfigurationName'])")
                if (@($PesterBoundParameters['ComputerName']) -contains 'PC02') { Write-Error -Message 'cannot connect to PC02' -ErrorAction $PesterBoundParameters['ErrorAction'] }
                $targetSession
            }
            Mock Get-PSSession -ModuleName RemoteTarget { $targetSession }
            Mock Remove-PSSession -ModuleName RemoteTarget { }
            Mock Invoke-Command -ModuleName RemoteTarget { [pscustomobject]@{ Average = 30.0; PSComputerName = 'PC01' } }
        }

        It 'measures over WinRM on PowerShell.7, closes the sessions and keeps the output contract' {
            $result = @(& $script:ScriptPath -ComputerName 'PC01')
            $result | Should -Be @('PC01,', 30)
            $opened | Should -Be @('PC01|PowerShell.7')
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
        }

        It 'writes an error for an unreachable target and still outputs the others, unless -ErrorAction Stop' {
            $all = @(& $script:ScriptPath -ComputerName 'PC01', 'PC02' -ErrorAction Continue 2>&1) # pattern-ok: test-child-stderr a script, not a native command, and its -ErrorAction Continue sets the preference
            @($all | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }) | Should -Be @('PC01,', 30)
            "$(@($all | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] }))" | Should -Match 'cannot connect to PC02'
            @(& $script:ScriptPath -ComputerName 'PC01', 'PC02' -ErrorAction SilentlyContinue) | Should -Be @('PC01,', 30) # the error is checked above; this proves it is not output
            { & $script:ScriptPath -ComputerName 'PC01', 'PC02' -ErrorAction Stop } | Should -Throw '*cannot connect to PC02*'
        }
    }

    It 'has no bare throw, which would not stop under -ErrorAction SilentlyContinue (#346)' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        @($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.ThrowStatementAst] }, $true)).Count | Should -Be 0
    }
}
