Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-CimInstance -Parameter Namespace, ClassName
    Register-CommandStub -Name Disable-PnpDevice, Enable-PnpDevice -Parameter InstanceId -Switch Confirm
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll {
    Remove-CommandStub -Name Get-CimInstance, Disable-PnpDevice, Enable-PnpDevice
}

Describe 'Reset-Display' {
    BeforeEach {
        Mock Start-Sleep { }
        Mock Disable-PnpDevice { }
        Mock Enable-PnpDevice { }
    }

    It 'touches only devices whose Service is monitor' {
        Mock Get-CimInstance {
            [pscustomobject]@{ DeviceID = 'MONITOR\ABC'; Service = 'monitor' }
            [pscustomobject]@{ DeviceID = 'USB\XYZ'; Service = 'usbhub' }
        }
        Reset-Display
        Should -Invoke Disable-PnpDevice -Times 1 -Exactly -ParameterFilter { $InstanceId -eq 'MONITOR\ABC' }
        Should -Invoke Disable-PnpDevice -Times 0 -Exactly -ParameterFilter { $InstanceId -eq 'USB\XYZ' }
    }

    It 'disables, waits two seconds, then enables each monitor by InstanceId' {
        $script:Calls = [System.Collections.Generic.List[string]]::new()
        Mock Get-CimInstance { [pscustomobject]@{ DeviceID = 'MONITOR\ABC'; Service = 'monitor' } }
        Mock Disable-PnpDevice { $script:Calls.Add("disable:$InstanceId") }
        Mock Enable-PnpDevice { $script:Calls.Add("enable:$InstanceId") }
        Mock Start-Sleep { $script:Calls.Add("sleep:$Seconds") }
        Reset-Display
        $script:Calls -join ',' | Should -Be 'disable:MONITOR\ABC,sleep:2,enable:MONITOR\ABC'
    }

    It 'passes -Confirm:$false to the PnP device commands' {
        Mock Get-CimInstance { [pscustomobject]@{ DeviceID = 'MONITOR\ABC'; Service = 'monitor' } }
        Reset-Display
        Should -Invoke Disable-PnpDevice -Times 1 -Exactly -ParameterFilter { $InstanceId -eq 'MONITOR\ABC' -and -not $Confirm }
        Should -Invoke Enable-PnpDevice -Times 1 -Exactly -ParameterFilter { $InstanceId -eq 'MONITOR\ABC' -and -not $Confirm }
    }

    It 'changes nothing when there are no monitor devices' {
        Mock Get-CimInstance { [pscustomobject]@{ DeviceID = 'USB\XYZ'; Service = 'usbhub' } }
        Reset-Display
        Should -Invoke Disable-PnpDevice -Times 0 -Exactly
        Should -Invoke Enable-PnpDevice -Times 0 -Exactly
    }

    It 'changes nothing under -WhatIf' {
        Mock Get-CimInstance { [pscustomobject]@{ DeviceID = 'MONITOR\ABC'; Service = 'monitor' } }
        Reset-Display -WhatIf *> $null
        Should -Invoke Disable-PnpDevice -Times 0 -Exactly
        Should -Invoke Enable-PnpDevice -Times 0 -Exactly
        Should -Invoke Start-Sleep -Times 0 -Exactly
    }
}
