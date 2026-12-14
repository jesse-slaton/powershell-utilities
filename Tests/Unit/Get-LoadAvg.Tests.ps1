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
        Get-LoadAverageSample -ComputerName 'server01' | Should -Be 55
        Should -Invoke Get-CimInstance -Times 10 -Exactly
        Should -Invoke Start-Sleep -Times 10 -Exactly
    }

    It 'reads the LoadPercentage over CIM from the named computer' {
        Get-LoadAverageSample -ComputerName 'server01' | Out-Null
        Should -Invoke Get-CimInstance -Times 10 -Exactly -ParameterFilter {
            $ClassName -eq 'win32_processor' -and $ComputerName -eq 'server01'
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
    It 'escapes single quotes in the AD filter' {
        $script:FilterUsed = $null
        Mock Get-ADComputer { $script:FilterUsed = $Filter }
        Mock Resolve-DnsName { }
        Get-ComputerLoadAverage -ComputerNameFilter "o'brien*" -SamplingDefinition 'param($c) 0'
        $script:FilterUsed | Should -Be "Name -like 'o''brien*'"
    }

    It 'queries AD computers whose name matches the filter' {
        Mock Get-ADComputer { [pscustomobject]@{ DNSHostName = 'server01.contoso.com' } }
        Mock Resolve-DnsName { [pscustomobject]@{ Name = 'server01' } }
        Get-ComputerLoadAverage -ComputerNameFilter 'server*' -ReachabilityDefinition 'param($c) $true' -SamplingDefinition 'param($c) 42' | Out-Null
        Should -Invoke Get-ADComputer -Times 1 -Exactly -ParameterFilter { $Filter -eq "Name -like 'server*'" }
    }

    It 'samples each reachable computer and outputs the name and the average' {
        Mock Get-ADComputer { [pscustomobject]@{ DNSHostName = 'server01.contoso.com' } }
        Mock Resolve-DnsName { [pscustomobject]@{ Name = 'server01' } }
        $result = @(Get-ComputerLoadAverage -ComputerNameFilter 'server*' -ReachabilityDefinition 'param($c) $true' -SamplingDefinition 'param($c) 42')
        $result.Count | Should -Be 2
        $result[0] | Should -Be 'server01,'
        $result[1] | Should -Be 42
    }

    It 'samples only the computers that answer a ping' {
        Mock Get-ADComputer {
            [pscustomobject]@{ DNSHostName = 'a.contoso.com' }
            [pscustomobject]@{ DNSHostName = 'b.contoso.com' }
        }
        Mock Resolve-DnsName { [pscustomobject]@{ Name = $Name.Substring(0, 1) } }
        $result = @(Get-ComputerLoadAverage -ComputerNameFilter 'x' -ReachabilityDefinition 'param($c) $c -eq "a"' -SamplingDefinition 'param($c) 42')
        $result.Count | Should -Be 2
        $result[0] | Should -Be 'a,'
        $result[1] | Should -Be 42
    }

    It 'keeps each average next to its computer when samples finish at the same time' {
        Mock Get-ADComputer { 1..100 | ForEach-Object { [pscustomobject]@{ DNSHostName = "$_" } } }
        Mock Resolve-DnsName { [pscustomobject]@{ Name = $Name } }
        # The barrier releases five samples (the default throttle) at once, so their output
        # races. The timeout only stops a hang if a runspace never arrives.
        [AppDomain]::CurrentDomain.SetData('LoadAvgBarrier', [System.Threading.Barrier]::new(5))
        $sampling = 'param($c) $null = [AppDomain]::CurrentDomain.GetData("LoadAvgBarrier").SignalAndWait(2000); [int]$c'
        try {
            $result = @(Get-ComputerLoadAverage -ComputerNameFilter 'x' -ReachabilityDefinition 'param($c) $true' -SamplingDefinition $sampling)
        } finally {
            [AppDomain]::CurrentDomain.SetData('LoadAvgBarrier', $null)
        }
        $result.Count | Should -Be 200
        for ($i = 0; $i -lt $result.Count; $i += 2) {
            $result[$i] | Should -Be "$($result[$i + 1]),"
        }
    }

    It 'requires -ComputerNameFilter on the <Target>' -ForEach @(
        @{ Target = 'function' }
        @{ Target = 'script' }
    ) {
        $command = Get-Command -Name $(if ($Target -eq 'script') { $script:ScriptPath } else { 'Get-ComputerLoadAverage' })
        $command.Parameters['ComputerNameFilter'].Attributes |
            Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] } |
            ForEach-Object { $_.Mandatory } | Should -BeTrue
    }
}
