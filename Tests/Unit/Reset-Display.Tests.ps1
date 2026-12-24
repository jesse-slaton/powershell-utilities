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

    Context 'when the first of two monitors fails' {
        BeforeEach {
            $script:Calls = [System.Collections.Generic.List[string]]::new()
            $script:Failing = @()
            Mock Get-CimInstance {
                [pscustomobject]@{ DeviceID = 'A'; Service = 'monitor' }
                [pscustomobject]@{ DeviceID = 'B'; Service = 'monitor' }
            }
            Mock Disable-PnpDevice { $script:Calls.Add("disable:$InstanceId"); if ("disable:$InstanceId" -in $script:Failing) { throw "cannot disable $InstanceId" } }
            Mock Enable-PnpDevice { $script:Calls.Add("enable:$InstanceId"); if ("enable:$InstanceId" -in $script:Failing) { throw "cannot enable $InstanceId" } }
        }

        It 'reports <Expected> and still resets the second, with -ErrorAction <Action>' -ForEach @(
            foreach ($action in 'Continue', 'Stop') {
                @{ Action = $action; Fail = @('disable:A'); Expected = 'cannot disable A' }
                @{ Action = $action; Fail = @('enable:A'); Expected = 'cannot enable A' }
                @{ Action = $action; Fail = @('disable:A', 'enable:A'); Expected = 'cannot disable A,cannot enable A' }
            }
        ) {
            $script:Failing = $Fail
            $output = @(Reset-Display -ErrorAction $Action 2>&1)
            ($output | ForEach-Object { "$_" }) -join ',' | Should -Be $Expected
            $output | Should -BeOfType [System.Management.Automation.ErrorRecord]
            $script:Calls -join ',' | Should -Be 'disable:A,enable:A,disable:B,enable:B'
        }
    }

    It 'enables the monitor when the run is stopped during the wait, as Ctrl+C does' {
        $calls = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
        $shell = [powershell]::Create()
        try {
            $null = $shell.AddScript(@'
param($Helpers, $Script, $Calls)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function Get-CimInstance { [pscustomobject]@{ DeviceID = 'A'; Service = 'monitor' } }
function Disable-PnpDevice { $Calls.Enqueue('disable') }
function Enable-PnpDevice { $Calls.Enqueue('enable') }
function Start-Sleep { $Calls.Enqueue('wait'); Microsoft.PowerShell.Utility\Start-Sleep -Seconds 60 }
Reset-Display
'@).AddArgument("$PSScriptRoot/../TestHelpers.psm1").AddArgument($script:ScriptPath).AddArgument($calls)
            $null = $shell.BeginInvoke()
            $clock = [System.Diagnostics.Stopwatch]::StartNew()
            while ($calls -notcontains 'wait' -and $clock.Elapsed.TotalSeconds -lt 30) { [System.Threading.Thread]::Sleep(20) }
            $shell.Stop()
        } finally {
            $shell.Dispose()
        }
        @($calls) -join ',' | Should -Be 'disable,wait,enable'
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
    It 'changes nothing when the confirmation cannot be asked, with -ErrorAction <Action>' -ForEach @(
        @{ Action = 'Continue'; Reported = $true }
        @{ Action = 'Stop'; Reported = $true }
        @{ Action = 'SilentlyContinue'; Reported = $false }
        @{ Action = 'Ignore'; Reported = $false }
    ) {
        # A non-interactive child cannot prompt, so ShouldProcess throws. The stand-ins record any change.
        $child = Join-Path -Path $TestDrive -ChildPath 'unpromptable.ps1'
        $marker = Join-Path -Path $TestDrive -ChildPath 'changes.txt'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script, $Marker, $Action)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function Get-CimInstance { [pscustomobject]@{ DeviceID = 'MONITOR\ABC'; Service = 'monitor' } }
function Disable-PnpDevice { Add-Content -LiteralPath $Marker -Value 'Disable-PnpDevice' -Confirm:$false }
function Enable-PnpDevice { Add-Content -LiteralPath $Marker -Value 'Enable-PnpDevice' -Confirm:$false }
function Start-Sleep { }
Reset-Display -Confirm -ErrorAction $Action
'@
        $shell = (Get-Process -Id $PID).Path
        $output = (& $shell -NoProfile -NonInteractive -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath $marker $Action *>&1) -join "`n"
        Test-Path -LiteralPath $marker | Should -BeFalse
        $LASTEXITCODE -ne 0 | Should -Be $Reported
        $output -match 'NonInteractive' | Should -Be $Reported
    }
}

Describe 'Reset-Display.ps1 in a local run' {
    BeforeAll {
        # A copy with no Modules folder beside it: importing the module would fail.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        $script:LocalCopy = Join-Path -Path $TestDrive -ChildPath 'Reset-Display.ps1'
    }

    BeforeEach {
        Mock Get-CimInstance { [pscustomobject]@{ DeviceID = 'MONITOR\ABC'; Service = 'monitor' } }
        Mock Disable-PnpDevice { }
        Mock Enable-PnpDevice { }
        Mock Start-Sleep { }
    }

    It 'makes the change with no target, without the RemoteTarget module' {
        $null = & $script:LocalCopy
        Should -Invoke Disable-PnpDevice -Times 1 -Exactly
        Should -Invoke Enable-PnpDevice -Times 1 -Exactly
    }

    It 'changes nothing under -WhatIf' {
        $null = & $script:LocalCopy -WhatIf
        Should -Invoke Disable-PnpDevice -Times 0 -Exactly
        Should -Invoke Enable-PnpDevice -Times 0 -Exactly
    }

    It 'lets no command ask again under -Confirm, which is answered once' {
        $null = & $script:LocalCopy
        Should -Invoke Disable-PnpDevice -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
        Should -Invoke Enable-PnpDevice -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
    }
}

Describe 'A refusal stops the whole script under SilentlyContinue (#346)' {
    BeforeAll {
        # A throw outside a try does not stop a script under -ErrorAction SilentlyContinue, so a
        # Pester test (which runs inside a try) cannot prove the guard. Run the whole script at the
        # top level of a non-interactive child process; the marker after the script shows whether
        # execution carried on past the refusal.
        $script:Shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    }

    It 'stops at the refusal and reports it (SilentlyContinue by <_>)' -ForEach @('Parameter', 'Preference') {
        $mode = $_
        $refusal = 'NonInteractive'
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $root
        # A copy with a marker line after the script's last statement: reaching it means the guard
        # did not stop the script.
        $copy = Join-Path -Path $root -ChildPath 'Reset-Display.ps1'
        [System.IO.File]::WriteAllText($copy, ([System.IO.File]::ReadAllText($script:ScriptPath) + "`n[Console]::Out.WriteLine('CARRIED-ON')`n"))
        $scriptPath = $copy -replace "'", "''"
        $arguments = '-Confirm'
        $call = if ($mode -eq 'Parameter') {
            "& '$scriptPath' $arguments -ErrorAction SilentlyContinue"
        } else {
            "`$ErrorActionPreference = 'SilentlyContinue'`n& '$scriptPath' $arguments"
        }
        # No try around the call: inside one, a throw would always stop and the test would prove nothing.
        $child = Join-Path -Path $root -ChildPath 'child.ps1'
        Set-Content -LiteralPath $child -Value @"
`$Error.Clear()
$call
[Console]::Out.WriteLine("ERROR:`$(`$Error[0])")
"@
        $ErrorActionPreference = 'Continue'
        $output = @(& $script:Shell -NoProfile -NonInteractive -File $child 2>&1) -join "`n"

        $output | Should -Not -Match 'CARRIED-ON'
        # The refusal is the last error: nothing ran after it to add another.
        $output | Should -Match "(?m)^ERROR:.*($refusal)"
    }
}
