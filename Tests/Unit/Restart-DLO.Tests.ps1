Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-Service -Parameter Name
    Register-CommandStub -Name Stop-Service, Start-Service -Parameter InputObject, Name -PipelineParameter InputObject -Switch Force
    Register-CommandStub -Name Get-CimInstance -Parameter ClassName, Filter
    Register-CommandStub -Name Invoke-DloProcessTerminate -Parameter InputObject, MethodName
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll {
    Remove-CommandStub -Name Get-Service, Stop-Service, Start-Service, Get-CimInstance, Invoke-DloProcessTerminate
}

Describe 'Invoke-DloProcessTerminate' {
    It 'calls Terminate on the process through CIM' -Skip:(-not $IsWindows) {
        $process = New-CimInstance -ClassName Win32_Process -ClientOnly -Property @{ ProcessId = 11 }
        Mock Invoke-CimMethod { [pscustomobject]@{ ReturnValue = 0 } }
        Invoke-DloProcessTerminate -Process $process
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter { $MethodName -eq 'Terminate' }
    }
}

Describe 'Invoke-DloProcessStop' {
    BeforeEach {
        Mock Get-CimInstance {
            [pscustomobject]@{ ProcessId = 11 }
            [pscustomobject]@{ ProcessId = 12 }
        }
        Mock Invoke-DloProcessTerminate { }
    }

    It 'looks up the processes by image name through Win32_Process' {
        Invoke-DloProcessStop -ProcessName 'DLOClientu.exe'
        Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter {
            $ClassName -eq 'Win32_Process' -and $Filter -eq "name='DLOClientu.exe'"
        }
    }

    It 'terminates every process it finds' {
        Invoke-DloProcessStop -ProcessName 'DLOClientu.exe'
        Should -Invoke Invoke-DloProcessTerminate -Times 2 -Exactly
        Should -Invoke Invoke-DloProcessTerminate -Times 1 -Exactly -ParameterFilter { $Process.ProcessId -eq 11 }
        Should -Invoke Invoke-DloProcessTerminate -Times 1 -Exactly -ParameterFilter { $Process.ProcessId -eq 12 }
    }

    It 'terminates nothing when no process has that name' {
        Mock Get-CimInstance { }
        Invoke-DloProcessStop -ProcessName 'DLOClientu.exe'
        Should -Invoke Invoke-DloProcessTerminate -Times 0 -Exactly
    }

    It 'writes the Terminate results to the output' {
        Mock Invoke-DloProcessTerminate { [pscustomobject]@{ ReturnValue = 0 } }
        @(Invoke-DloProcessStop -ProcessName 'DLOClientu.exe').Count | Should -Be 2
    }
}

Describe 'Invoke-DloRestart' {
    BeforeEach {
        $script:SavedSystemDrive = $env:Systemdrive
        $script:SavedLocalAppData = $env:LOCALAPPDATA
        $env:Systemdrive = 'C:'
        $env:LOCALAPPDATA = 'C:\Users\jo\AppData\Local'
        $script:Calls = [System.Collections.Generic.List[string]]::new()

        $script:Service = [pscustomobject]@{ Name = 'DLOChangeJournalSvc' }
        Mock Get-Service { $script:Service }
        Mock Stop-Service { $script:Calls.Add('stop-service') }
        Mock Start-Service { $script:Calls.Add('start-service') }
        Mock Get-CimInstance { [pscustomobject]@{ ProcessId = 7 } }
        Mock Invoke-DloProcessTerminate { $script:Calls.Add("terminate:$($Process.ProcessId)") }
        # Start-Process takes -FilePath as a string, so, like a FileInfo, each fake converts to its path.
        Mock Get-Item {
            foreach ($client in @(@('C:\Program Files\Veritas\DLO\DloClientu.exe', '20.1'), @('C:\Program Files (x86)\Veritas\DLO\DloClientu.exe', '21.4'))) {
                $file = [pscustomobject]@{ FullName = $client[0]; VersionInfo = $client[1] }
                $file | Add-Member -MemberType ScriptMethod -Name ToString -Value { $this.FullName } -Force
                $file
            }
        } -ParameterFilter { $Path -like '*DloClientu.exe' }
        Mock Get-Item {
            [pscustomobject]@{ PSPath = 'C:\Users\jo\AppData\Local\Veritas\DLO' }
        } -ParameterFilter { $Path -like '\\?\*DLO' }
        Mock Remove-Item { $script:Calls.Add('remove-item') }
        Mock Start-Process { $script:Calls.Add('start-process') }
    }

    AfterEach {
        $env:Systemdrive = $script:SavedSystemDrive
        $env:LOCALAPPDATA = $script:SavedLocalAppData
    }

    It 'changes nothing under -WhatIf' {
        Invoke-DloRestart -WhatIf
        Should -Invoke Stop-Service -Times 0 -Exactly
        Should -Invoke Invoke-DloProcessTerminate -Times 0 -Exactly
        Should -Invoke Remove-Item -Times 0 -Exactly
        Should -Invoke Start-Service -Times 0 -Exactly
        Should -Invoke Start-Process -Times 0 -Exactly
    }

    It 'gets the DLO change-journal service by name' {
        Invoke-DloRestart
        Should -Invoke Get-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'DLOChangeJournalSvc' }
    }

    It 'reports a service that does not exist, and still restarts the client' {
        Mock Get-Service { Write-Error 'Cannot find any service' -ErrorAction Continue }
        $output = @(Invoke-DloRestart 2>&1)
        @($output | Where-Object { "$_" -eq 'Cannot find any service' }).Count | Should -Be 1
        $script:Calls | Should -Contain 'start-process'
    }

    It 'stops the service with -Force and does not kill its process when that works' {
        Invoke-DloRestart
        Should -Invoke Stop-Service -Times 1 -Exactly -ParameterFilter { $Force -and $Name -eq 'DLOChangeJournalSvc' }
        Should -Invoke Get-CimInstance -Times 0 -Exactly -ParameterFilter { $Filter -eq "name='DLOChangeLogSvcu.exe'" }
    }

    It 'terminates the DLOChangeLogSvcu.exe processes when the service will not stop' {
        Mock Stop-Service { throw 'cannot stop' }
        Invoke-DloRestart
        Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter { $Filter -eq "name='DLOChangeLogSvcu.exe'" }
    }

    It 'terminates the DLOClientu.exe processes' {
        Invoke-DloRestart
        Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter { $Filter -eq "name='DLOClientu.exe'" }
        $script:Calls | Should -Contain 'terminate:7'
    }

    It 'deletes every DLO folder one level under the user''s LocalAppData, recursively and with -Force' {
        Invoke-DloRestart
        Should -Invoke Get-Item -Times 1 -Exactly -ParameterFilter { $Path -eq '\\?\C:\Users\jo\AppData\Local\*\DLO' }
        Should -Invoke Remove-Item -Times 1 -Exactly -ParameterFilter { $Recurse -and $Force }
    }

    It 'starts the service again' {
        Invoke-DloRestart
        Should -Invoke Start-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'DLOChangeJournalSvc' }
    }

    It 'starts the newest DloClientu.exe with -u' {
        Invoke-DloRestart
        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
            $FilePath -eq 'C:\Program Files (x86)\Veritas\DLO\DloClientu.exe' -and $ArgumentList -eq '-u'
        }
    }

    It 'searches the Program Files folders of the system drive for the client' {
        Invoke-DloRestart
        Should -Invoke Get-Item -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\Program Files*\*\*DLO\DLO\DloClientu.exe' }
    }

    It 'does the steps in order: stop service, end client, clean settings, start service, start client' {
        Invoke-DloRestart
        $script:Calls -join ',' | Should -Be 'stop-service,terminate:7,remove-item,start-service,start-process'
    }
}

Describe 'Invoke-DloRestart -Confirm' {
    It 'asks once under -Confirm, and the answer <Answer> gives: <Expected>' -ForEach @(
        @{ Answer = 'N'; Expected = '' }
        @{ Answer = 'Y'; Expected = 'stop-service,terminate,remove-item,start-service,start-process' }
    ) {
        $child = Join-Path -Path $TestDrive -ChildPath "confirm-$Answer.ps1"
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
$env:SystemDrive = 'C:'
$env:LOCALAPPDATA = 'C:\Users\jo\AppData\Local'
function Get-Service { [CmdletBinding()] param($Name) [pscustomobject]@{ Name = $Name } }
function Stop-Service { [CmdletBinding(SupportsShouldProcess)] param($Name, [switch]$Force) if ($PSCmdlet.ShouldProcess($Name)) { 'CALL:stop-service' } }
function Start-Service { [CmdletBinding(SupportsShouldProcess)] param($Name) if ($PSCmdlet.ShouldProcess($Name)) { 'CALL:start-service' } }
function Get-CimInstance { [CmdletBinding()] param($ClassName, $Filter) if ($Filter -eq "name='DLOClientu.exe'") { [pscustomobject]@{ ProcessId = 11 } } }
function Invoke-CimMethod { [CmdletBinding(SupportsShouldProcess)] param($InputObject, $MethodName) if ($PSCmdlet.ShouldProcess($MethodName)) { 'CALL:terminate' } }
function Get-Item {
    [CmdletBinding()]
    param($Path)
    $item = [pscustomobject]@{ FullName = 'C:\Program Files\Veritas\DLO\DloClientu.exe'; VersionInfo = '20.1' }
    $item | Add-Member -MemberType ScriptMethod -Name ToString -Value { $this.FullName } -Force
    $item
}
function Remove-Item { [CmdletBinding(SupportsShouldProcess)] param([Parameter(ValueFromPipeline)]$InputObject, [switch]$Recurse, [switch]$Force) process { if ($PSCmdlet.ShouldProcess('remove-item')) { 'CALL:remove-item' } } }
function Start-Process { [CmdletBinding(SupportsShouldProcess)] param($FilePath, $ArgumentList) if ($PSCmdlet.ShouldProcess('start-process')) { 'CALL:start-process' } }
Invoke-DloRestart -Confirm
'@
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $output = @($Answer, 'N', 'N', 'N' | & $shell -NoProfile -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath) -join "`n"
        # Only the first answer can be yes, so a second prompt would drop a call from this list.
        ([regex]::Matches($output, 'CALL:([\w-]+)') | ForEach-Object { $_.Groups[1].Value }) -join ',' | Should -Be $Expected
    }
}

Describe 'Restart-DLO.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'ends by running Invoke-DloRestart with no arguments, guarded against SilentlyContinue' {
        "$($script:Top[-1])" | Should -BeExactly 'try { Invoke-DloRestart } catch { $PSCmdlet.ThrowTerminatingError($_) }'
    }
}

Describe 'Invoke-DloRestart -Confirm without a console' {
    It 'exits nonzero and changes nothing when the confirmation cannot be asked' {
        # A non-interactive child cannot prompt, so ShouldProcess throws. The stand-ins record any change.
        $child = Join-Path -Path $TestDrive -ChildPath 'unpromptable.ps1'
        $marker = Join-Path -Path $TestDrive -ChildPath 'changes.txt'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script, $Marker)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function Get-Service { }
function Get-Item { }
function Stop-Service { Add-Content -LiteralPath $Marker -Value 'Stop-Service' -Confirm:$false }
function Start-Service { Add-Content -LiteralPath $Marker -Value 'Start-Service' -Confirm:$false }
function Remove-Item { Add-Content -LiteralPath $Marker -Value 'Remove-Item' -Confirm:$false }
function Start-Process { Add-Content -LiteralPath $Marker -Value 'Start-Process' -Confirm:$false }
function Get-CimInstance { }
function Invoke-CimMethod { Add-Content -LiteralPath $Marker -Value 'Invoke-CimMethod' -Confirm:$false }
Invoke-DloRestart -Confirm
'@
        $shell = (Get-Process -Id $PID).Path
        $ErrorActionPreference = 'Continue' # PowerShell 7.0 would stop at the error text of the child
        $output = (& $shell -NoProfile -NonInteractive -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath $marker *>&1) -join "`n"
        $LASTEXITCODE | Should -Not -Be 0
        $output | Should -Match 'NonInteractive'
        Test-Path -LiteralPath $marker | Should -BeFalse
    }
}

Describe 'A refusal stops the whole script under SilentlyContinue (#346)' {
    BeforeAll {
        $script:Shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    }

    It 'stops at the refusal and reports it (SilentlyContinue by <_>)' -ForEach @('Parameter', 'Preference') {
        $mode = $_
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $root
        $copy = Join-Path -Path $root -ChildPath 'Restart-DLO.ps1'
        [System.IO.File]::WriteAllText($copy, ([System.IO.File]::ReadAllText($script:ScriptPath) + "`n[Console]::Out.WriteLine('CARRIED-ON')`n"))
        $scriptPath = $copy -replace "'", "''"
        $call = if ($mode -eq 'Parameter') {
            "& '$scriptPath' -ErrorAction SilentlyContinue"
        } else {
            "`$ErrorActionPreference = 'SilentlyContinue'`n& '$scriptPath'"
        }
        $child = Join-Path -Path $root -ChildPath 'child.ps1'
        Set-Content -LiteralPath $child -Value @"
`$env:Systemdrive = 'C:'
`$env:LOCALAPPDATA = 'C:\Users\jo\AppData\Local'
`$ConfirmPreference = 'Low'
function global:Get-Service { [CmdletBinding()] param([string]`$Name) [pscustomobject]@{ Name = `$Name } }
function global:Get-Item {
    [CmdletBinding()]
    param([string]`$Path)
    `$file = [pscustomobject]@{ FullName = 'C:\DLO\DloClientu.exe'; VersionInfo = '21.4' }
    `$file | Add-Member -MemberType ScriptMethod -Name ToString -Value { `$this.FullName } -Force
    `$file
}
function global:Get-CimInstance { [CmdletBinding()] param([string]`$ClassName, [string]`$Filter) [pscustomobject]@{ ProcessId = 7 } }
function global:Invoke-CimMethod { [CmdletBinding()] param(`$InputObject, [string]`$MethodName) }
function global:Stop-Service { [CmdletBinding(SupportsShouldProcess)] param([string]`$Name, [switch]`$Force) }
function global:Start-Service { [CmdletBinding(SupportsShouldProcess)] param([string]`$Name) }
function global:Remove-Item { [CmdletBinding(SupportsShouldProcess)] param([Parameter(ValueFromPipeline)]`$InputObject, [switch]`$Recurse, [switch]`$Force) process { } }
function global:Start-Process { [CmdletBinding(SupportsShouldProcess)] param(`$FilePath, `$ArgumentList) }
`$Error.Clear()
$call
[Console]::Out.WriteLine("ERROR:`$(`$Error[0])")
"@
        $ErrorActionPreference = 'Continue'
        $output = @(& $script:Shell -NoProfile -NonInteractive -File $child 2>&1) -join "`n"

        $output | Should -Not -Match 'CARRIED-ON'
        $output | Should -Match '(?m)^ERROR:.*NonInteractive'
    }
}
