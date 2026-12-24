Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-CimInstance -Parameter Query, ClassName
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll {
    Remove-CommandStub -Name Get-CimInstance
}

Describe 'Disable-NetBiosOverTcpIp' {
    BeforeEach {
        Mock Get-CimInstance {
            [pscustomobject]@{ Index = 1; Description = 'Adapter one' }
            [pscustomobject]@{ Index = 2; Description = 'Adapter two' }
        }
        Mock Invoke-NetBiosDisable { [pscustomobject]@{ ReturnValue = 0 } }
    }

    It 'asks only for IP-enabled adapters' {
        $null = Disable-NetBiosOverTcpIp
        Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter {
            $Query -eq 'SELECT * from Win32_NetworkAdapterConfiguration WHERE IPEnabled = TRUE'
        }
    }

    It 'disables NetBIOS on each adapter, once' {
        $null = Disable-NetBiosOverTcpIp
        Should -Invoke Invoke-NetBiosDisable -Times 2 -Exactly
        Should -Invoke Invoke-NetBiosDisable -Times 1 -Exactly -ParameterFilter { $Adapter.Index -eq 1 }
        Should -Invoke Invoke-NetBiosDisable -Times 1 -Exactly -ParameterFilter { $Adapter.Index -eq 2 }
    }

    It 'outputs the result of each adapter so the caller can read ReturnValue' {
        Mock Invoke-NetBiosDisable { [pscustomobject]@{ ReturnValue = $Adapter.Index } }
        $result = @(Disable-NetBiosOverTcpIp)
        $result.Count | Should -Be 2
        $result.ReturnValue | Should -Be @(1, 2)
    }

    It 'changes nothing under -WhatIf' {
        Disable-NetBiosOverTcpIp -WhatIf *> $null
        Should -Invoke Get-CimInstance -Times 1 -Exactly
        Should -Invoke Invoke-NetBiosDisable -Times 0 -Exactly
    }

    It 'reports a confirmation failure and still handles the next adapter' {
        Mock Request-NetBiosConfirmation {
            if ($Adapter.Index -eq 1) { throw 'Cannot prompt for confirmation.' }
            $true
        }
        $output = @(Disable-NetBiosOverTcpIp -ErrorAction Continue 2>&1)
        $failure = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $failure.Count | Should -Be 1
        "$($failure[0])" | Should -Match 'Cannot prompt'
        Should -Invoke Invoke-NetBiosDisable -Times 1 -Exactly -ParameterFilter { $Adapter.Index -eq 2 }
    }

    It 'reports a failing adapter as an error and still handles the next one' {
        Mock Invoke-NetBiosDisable {
            if ($Adapter.Index -eq 1) { throw 'access denied' }
            [pscustomobject]@{ ReturnValue = 0 }
        }
        $output = @(Disable-NetBiosOverTcpIp -ErrorAction Continue 2>&1)
        $failure = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $result = @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
        $failure.Count | Should -Be 1
        "$($failure[0])" | Should -Match 'access denied'
        $result.Count | Should -Be 1
        Should -Invoke Invoke-NetBiosDisable -Times 2 -Exactly
    }

    It 'calls nothing and outputs nothing when no adapter is IP-enabled' {
        Mock Get-CimInstance { }
        @(Disable-NetBiosOverTcpIp) | Should -BeNullOrEmpty
        Should -Invoke Invoke-NetBiosDisable -Times 0 -Exactly
    }
}

Describe 'Invoke-NetBiosDisable' {
    It 'sets the option to 2 (Disabled) as a UInt32, which the CIM method requires, without asking again' -Skip:(-not $IsWindows) {
        $adapter = New-CimInstance -ClassName Win32_NetworkAdapterConfiguration -ClientOnly -Property @{ Index = 1; Description = 'Adapter one' }
        Mock Invoke-CimMethod { [pscustomobject]@{ ReturnValue = 0 } }
        Invoke-NetBiosDisable -Adapter $adapter
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter {
            $MethodName -eq 'SetTcpipNetbios' -and $Arguments.TcpipNetbiosOptions -eq 2 -and
            $Arguments.TcpipNetbiosOptions -is [uint32] -and $Arguments.Count -eq 1 -and
            $PesterBoundParameters['Confirm'] -eq $false
        }
    }
}

Describe 'Disable-NetBiosOverTcpIp.ps1' {
    It 'runs on this computer with no target, without the RemoteTarget module' {
        # A copy with no Modules folder beside it: importing the module would fail. -WhatIf, because
        # the script defines its own Invoke-NetBiosDisable, which no mock here replaces.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        Mock Get-CimInstance { }
        & (Join-Path -Path $TestDrive -ChildPath 'Disable-NetBiosOverTcpIp.ps1') -WhatIf
        Should -Invoke Get-CimInstance -Times 1 -Exactly
    }
}
