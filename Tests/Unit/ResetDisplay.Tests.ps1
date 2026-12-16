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

    It 'asks once under -Confirm, and the answer <Answer> gives: <Expected>' -ForEach @(
        @{ Answer = 'N'; Expected = '' }
        @{ Answer = 'Y'; Expected = 'disable,enable' }
    ) {
        # A child process reads the answer from standard input, so the real prompt is used.
        # The stand-ins support ShouldProcess, so a missing -Confirm:$false would ask again.
        $child = Join-Path -Path $TestDrive -ChildPath 'confirm.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function Get-CimInstance { [pscustomobject]@{ DeviceID = 'MONITOR\ABC'; Service = 'monitor' } }
function Start-Sleep { }
function Disable-PnpDevice { [CmdletBinding(SupportsShouldProcess)] param($InstanceId) if ($PSCmdlet.ShouldProcess($InstanceId)) { 'CALL:disable' } }
function Enable-PnpDevice { [CmdletBinding(SupportsShouldProcess)] param($InstanceId) if ($PSCmdlet.ShouldProcess($InstanceId)) { 'CALL:enable' } }
Reset-Display -Confirm
'@
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $output = @($Answer, 'N', 'N', 'N' | & $shell -NoProfile -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath) -join "`n"
        # Only the first answer can be yes, so a second prompt would drop a call from this list.
        ([regex]::Matches($output, 'CALL:(\w+)') | ForEach-Object { $_.Groups[1].Value }) -join ',' | Should -Be $Expected
    }
}

Describe 'Reset-Display -Confirm without a console' {
    It 'exits nonzero and changes nothing when the confirmation cannot be asked' {
        # A non-interactive child cannot prompt, so ShouldProcess throws. The stand-ins record any change.
        $child = Join-Path -Path $TestDrive -ChildPath 'unpromptable.ps1'
        $marker = Join-Path -Path $TestDrive -ChildPath 'changes.txt'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script, $Marker)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function Get-CimInstance { [pscustomobject]@{ DeviceID = 'MONITOR\ABC'; Service = 'monitor' } }
function Disable-PnpDevice { Add-Content -LiteralPath $Marker -Value 'Disable-PnpDevice' -Confirm:$false }
function Enable-PnpDevice { Add-Content -LiteralPath $Marker -Value 'Enable-PnpDevice' -Confirm:$false }
function Start-Sleep { }
Reset-Display -Confirm
'@
        $shell = (Get-Process -Id $PID).Path
        $output = (& $shell -NoProfile -NonInteractive -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath $marker *>&1) -join "`n"
        $LASTEXITCODE | Should -Not -Be 0
        $output | Should -Match 'NonInteractive'
        Test-Path -LiteralPath $marker | Should -BeFalse
    }
}
