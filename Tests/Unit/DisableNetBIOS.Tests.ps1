Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-CimInstance -Parameter Query, ClassName
    Register-CommandStub -Name Invoke-CimMethod -Parameter InputObject, MethodName, Arguments
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll {
    Remove-CommandStub -Name Get-CimInstance, Invoke-CimMethod
}

Describe 'Disable-NetBiosOverTcpIp' {
    BeforeEach {
        Mock Get-CimInstance {
            [pscustomobject]@{ Index = 1; Description = 'Adapter one' }
            [pscustomobject]@{ Index = 2; Description = 'Adapter two' }
        }
        Mock Invoke-CimMethod { [pscustomobject]@{ ReturnValue = 0 } }
    }

    It 'asks only for IP-enabled adapters' {
        $null = Disable-NetBiosOverTcpIp
        Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter {
            $Query -eq 'SELECT * from Win32_NetworkAdapterConfiguration WHERE IPEnabled = TRUE'
        }
    }

    It 'calls SetTcpipNetbios on each adapter, once' {
        $null = Disable-NetBiosOverTcpIp
        Should -Invoke Invoke-CimMethod -Times 2 -Exactly -ParameterFilter { $MethodName -eq 'SetTcpipNetbios' }
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter { $InputObject.Index -eq 1 }
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter { $InputObject.Index -eq 2 }
    }

    It 'sets the option to 2 (Disabled) as a UInt32, which the CIM method requires' {
        $null = Disable-NetBiosOverTcpIp
        Should -Invoke Invoke-CimMethod -Times 2 -Exactly -ParameterFilter {
            $Arguments.TcpipNetbiosOptions -eq 2 -and $Arguments.TcpipNetbiosOptions -is [uint32] -and $Arguments.Count -eq 1
        }
    }

    It 'outputs the CIM method result of each adapter so the caller can read ReturnValue' {
        Mock Invoke-CimMethod { [pscustomobject]@{ ReturnValue = $InputObject.Index } }
        $result = @(Disable-NetBiosOverTcpIp)
        $result.Count | Should -Be 2
        $result.ReturnValue | Should -Be @(1, 2)
    }

    It 'changes nothing under -WhatIf' {
        Disable-NetBiosOverTcpIp -WhatIf *> $null
        Should -Invoke Get-CimInstance -Times 1 -Exactly
        Should -Invoke Invoke-CimMethod -Times 0 -Exactly
    }

    It 'reports a failing adapter as an error and still handles the next one' {
        Mock Invoke-CimMethod {
            if ($InputObject.Index -eq 1) { throw 'access denied' }
            [pscustomobject]@{ ReturnValue = 0 }
        }
        $output = @(Disable-NetBiosOverTcpIp -ErrorAction Continue 2>&1)
        $failure = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $result = @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
        $failure.Count | Should -Be 1
        "$($failure[0])" | Should -Match 'access denied'
        $result.Count | Should -Be 1
        Should -Invoke Invoke-CimMethod -Times 2 -Exactly
    }

    It 'calls no CIM method and outputs nothing when no adapter is IP-enabled' {
        Mock Get-CimInstance { }
        @(Disable-NetBiosOverTcpIp) | Should -BeNullOrEmpty
        Should -Invoke Invoke-CimMethod -Times 0 -Exactly
    }
}

Describe 'DisableNetBIOS.ps1' {
    It 'runs the function when the script runs, so dot-sourcing or running it still disables NetBIOS' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
        $top.Count | Should -Be 1
        "$($top[0])" | Should -BeExactly 'Disable-NetBiosOverTcpIp'
    }
}
