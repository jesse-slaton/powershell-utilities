Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Join-Object -Parameter Left, Right, LeftJoinProperty, RightJoinProperty, LeftProperties, RightProperties, Prefix, Type
    Register-CommandStub -Name Get-WinEvent -Parameter FilterHashtable -Switch Oldest
    # Install-PSResource is missing from PowerShell 7 before 7.4, so stand it in for the mocks.
    Register-CommandStub -Name Install-PSResource -Parameter Name, Repository -Switch TrustRepository, AcceptLicense, Confirm
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    # Event objects shaped like Get-WinEvent output: a ToXml() method and TimeCreated.
    function New-EventStub {
        param ([string]$Xml, [datetime]$TimeCreated = [datetime]'2026-12-11T10:15:30')
        $stub = [pscustomobject]@{ TimeCreated = $TimeCreated }
        $stub | Add-Member -MemberType ScriptMethod -Name ToXml -Value ([scriptblock]::Create("'$($Xml.Replace("'", "''"))'"))
        $stub
    }

    function New-WmiEventStub {
        param (
            [string]$ClientProcessId,
            [string]$Operation,
            [string]$SystemTime = '2026-12-11T10:00:00.0000000Z',
            [object]$KernelTime = 0,
            [object]$UserTime = 0
        )
        $encoded = [System.Security.SecurityElement]::Escape($Operation)
        $execution = '<Execution ProcessID="4" ThreadID="8"'
        if ($null -ne $KernelTime) { $execution += ' KernelTime="{0}"' -f $KernelTime }
        if ($null -ne $UserTime) { $execution += ' UserTime="{0}"' -f $UserTime }
        $execution += '/>'
        New-EventStub -Xml ('<Event xmlns="http://schemas.microsoft.com/win/2004/08/events/event"><System><TimeCreated SystemTime="{0}"/>{1}</System><UserData><Operation_New xmlns="http://manifests.microsoft.com/win/2006/windows/WMI"><ClientProcessId>{2}</ClientProcessId><Operation>{3}</Operation></Operation_New></UserData></Event>' -f $SystemTime, $execution, $ClientProcessId, $encoded)
    }

    function New-AuditEventStub {
        param ([hashtable]$Data, [datetime]$TimeCreated = [datetime]'2026-12-11T10:15:30')
        $items = foreach ($key in $Data.Keys) { '<Data Name="{0}">{1}</Data>' -f $key, [System.Security.SecurityElement]::Escape([string]$Data[$key]) }
        New-EventStub -TimeCreated $TimeCreated -Xml ('<Event xmlns="http://schemas.microsoft.com/win/2004/08/events/event"><EventData>{0}</EventData></Event>' -f ($items -join ''))
    }
}

AfterAll {
    Remove-CommandStub -Name Join-Object, Get-WinEvent, Install-PSResource
}

Describe 'Get-ProcessFileName' {
    It 'returns the executable file name when the path resolves' {
        $exe = Join-Path -Path $TestDrive -ChildPath 'real.exe'
        Set-Content -LiteralPath $exe -Value 'x'
        Get-ProcessFileName -Process ([pscustomobject]@{ Name = 'fallback.exe'; Path = $exe }) | Should -Be 'real.exe'
    }

    It 'falls back to the process name when the path does not resolve' {
        Get-ProcessFileName -Process ([pscustomobject]@{ Name = 'fallback.exe'; Path = 'C:\missing\gone.exe' }) | Should -Be 'fallback.exe'
    }
}

Describe 'Get-ProcessNameTable' {
    It 'merges both snapshots and keeps the after name for a process in both' {
        $before = @(
            [pscustomobject]@{ Name = 'before.exe'; Id = 1; Path = 'C:\missing\before.exe' }
            [pscustomobject]@{ Name = 'gone.exe'; Id = 2; Path = 'C:\missing\gone.exe' }
        )
        $after = @(
            [pscustomobject]@{ Name = 'after.exe'; Id = 1; Path = 'C:\missing\after.exe' }
            [pscustomobject]@{ Name = 'new.exe'; Id = 3; Path = 'C:\missing\new.exe' }
        )
        $table = Get-ProcessNameTable -BeforeProcesses $before -AfterProcesses $after
        $table['1'] | Should -Be 'after.exe'
        $table['2'] | Should -Be 'gone.exe'
        $table['3'] | Should -Be 'new.exe'
        $table.Count | Should -Be 3
    }

    It 'keys the table by string process ID' {
        $after = @([pscustomobject]@{ Name = 'a.exe'; Id = 42; Path = 'C:\missing\a.exe' })
        $table = Get-ProcessNameTable -BeforeProcesses @() -AfterProcesses $after
        $table.Keys | Should -Contain '42'
        $table['42'] | Should -Be 'a.exe'
    }
}

Describe 'ConvertFrom-WmiActivityEvent' {
    BeforeAll {
        $script:Query = 'Start IWbemServices::ExecQuery - root\cimv2 : SELECT * FROM Win32_Process'
    }

    It 'adds kernel and user time as numbers, not concatenated strings' {
        $entry = New-WmiEventStub -ClientProcessId 7 -Operation $script:Query -KernelTime 10 -UserTime 5
        $result = ConvertFrom-WmiActivityEvent -Entry $entry -ProcessNameTable @{}
        ($result.OperationStopTime - $result.OperationStartTime).Ticks | Should -Be 15
        $result.OperationElapsedTime | Should -Be 0.0015
    }

    It 'treats an event with no KernelTime or UserTime as zero elapsed time' {
        Set-StrictMode -Version 3.0
        $entry = New-WmiEventStub -ClientProcessId 7 -Operation $script:Query -KernelTime $null -UserTime $null
        $result = ConvertFrom-WmiActivityEvent -Entry $entry -ProcessNameTable @{}
        ($result.OperationStopTime - $result.OperationStartTime).Ticks | Should -Be 0
        $result.OperationElapsedTime | Should -Be 0
    }

    It 'resolves the process name from the table and reports the operation, namespace and query' {
        $table = @{ '1234' = 'wmiprvse.exe' }
        $result = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 1234 -Operation $script:Query) -ProcessNameTable $table
        $result.ProcessID | Should -Be '1234'
        $result.ProcessName | Should -Be 'wmiprvse.exe'
        $result.Namespace | Should -Be 'root\cimv2'
        $result.Query | Should -Be 'SELECT * FROM Win32_Process'
    }

    It 'leaves namespace and query empty for an operation that is not ExecQuery' {
        $result = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 7 -Operation 'Start IWbemServices::OpenNamespace - root\cimv2') -ProcessNameTable @{}
        $result.Namespace | Should -BeNullOrEmpty
        $result.Query | Should -BeNullOrEmpty
    }

    It 'leaves the process name empty when the process ID is not in the table' {
        $result = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 999 -Operation $script:Query) -ProcessNameTable @{}
        $result.ProcessName | Should -BeNullOrEmpty
    }

    It 'outputs one record with the eight documented properties' {
        $result = @(ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 1 -Operation $script:Query) -ProcessNameTable @{})
        $result.Count | Should -Be 1
        $result[0].PSObject.Properties.Name | Should -Be @('ProcessID', 'ProcessName', 'OperationStartTime', 'OperationStopTime', 'OperationElapsedTime', 'Operation', 'Namespace', 'Query')
    }
}

Describe 'ConvertFrom-ProcessAuditEvent' {
    It 'converts the hexadecimal NewProcessId to a decimal string' {
        $event = New-AuditEventStub -Data @{ NewProcessId = '0x4d2'; NewProcessName = 'C:\missing\tool.exe'; ParentProcessName = 'C:\Windows\explorer.exe'; CommandLine = 'tool.exe /x' }
        $result = ConvertFrom-ProcessAuditEvent -AuditEvent $event
        $result.ProcessID | Should -Be '1234'
        $result.ParentProcessName | Should -Be 'C:\Windows\explorer.exe'
        $result.CommandLine | Should -Be 'tool.exe /x'
    }

    It 'leaves the ID, name and parent empty for an event without those fields' {
        Set-StrictMode -Version 3.0
        $event = New-AuditEventStub -Data @{ ProcessId = '0x10'; SubjectUserName = 'SYSTEM' }
        $result = ConvertFrom-ProcessAuditEvent -AuditEvent $event
        $result.ProcessID | Should -BeNullOrEmpty
        $result.ProcessName | Should -BeNullOrEmpty
        $result.ParentProcessName | Should -BeNullOrEmpty
        $result.CommandLine | Should -BeNullOrEmpty
    }

    It 'leaves the command line empty for an empty CommandLine element' {
        Set-StrictMode -Version 3.0
        $event = New-AuditEventStub -Data @{ NewProcessId = '0x10'; NewProcessName = 'C:\missing\tool.exe'; CommandLine = '' }
        $result = ConvertFrom-ProcessAuditEvent -AuditEvent $event
        $result.CommandLine | Should -BeNullOrEmpty
    }
}

Describe 'Enable-WmiActivityTrace and Disable-WmiActivityTrace' {
    BeforeAll {
        $script:Log = 'Microsoft-Windows-WMI-Activity/Trace'
        # Functions shadow the native tools during command lookup, so neither ever runs.
        function global:wevtutil {
            $global:WmiTraceCalls.Add(('wevtutil ' + ($args -join ' ') + ' | input=' + (@($input) -join ',')))
            'wevtutil output'
        }
        function global:auditpol.exe {
            $global:WmiTraceCalls.Add('auditpol.exe ' + ($args -join ' '))
            'auditpol output'
        }
    }

    AfterAll {
        Remove-Item -LiteralPath 'Function:\wevtutil', 'Function:\auditpol.exe' -ErrorAction Stop
        # Best effort: the variable is absent when the test failed before creating it.
        Remove-Variable -Name WmiTraceCalls -Scope Global -ErrorAction SilentlyContinue
    }

    BeforeEach {
        $global:WmiTraceCalls = [System.Collections.Generic.List[string]]::new()
        Mock Install-PSResource { }
        Mock Add-Type { }
        Mock Get-Item { [pscustomobject]@{ PSPath = 'Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\audit' } }
        Mock New-ItemProperty { [pscustomobject]@{ PSPath = 'Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\audit\processcreationincludecmdline_enabled' } }
        Mock Get-Process { [pscustomobject]@{ PriorityClass = 'Idle' } }
    }

    It 'Enable-WmiActivityTrace installs the module and clears and enables the log and auditing' {
        Enable-WmiActivityTrace -LogName $script:Log
        Should -Invoke Install-PSResource -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'Join-Object' -and $Confirm -eq $false
        }
        $global:WmiTraceCalls | Should -Contain "wevtutil set-log $script:Log /enabled:false | input="
        $global:WmiTraceCalls | Should -Contain "wevtutil set-log $script:Log /enabled:true /quiet:true | input=y"
        Should -Invoke New-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'processcreationincludecmdline_enabled' -and $Value -eq 1 -and $PropertyType -eq 'dword' -and $Force -and $Confirm -eq $false
        }
        $global:WmiTraceCalls | Should -Contain 'auditpol.exe /set /subcategory:process creation /success:enable'
        $global:WmiTraceCalls | Should -Contain 'auditpol.exe /set /subcategory:process termination /success:enable'
    }

    It 'Disable-WmiActivityTrace disables the log and auditing' {
        Disable-WmiActivityTrace -LogName $script:Log
        @($global:WmiTraceCalls) | Should -Be @(
            "wevtutil set-log $script:Log /enabled:false | input="
            'auditpol.exe /set /subcategory:process creation /success:disable'
            'auditpol.exe /set /subcategory:process termination /success:disable'
        )
        Should -Invoke New-ItemProperty -Times 0 -Exactly
    }

    It 'Enable-WmiActivityTrace outputs nothing' {
        @(Enable-WmiActivityTrace -LogName $script:Log) | Should -BeNullOrEmpty
    }

    It 'Disable-WmiActivityTrace outputs nothing' {
        @(Disable-WmiActivityTrace -LogName $script:Log) | Should -BeNullOrEmpty
    }
}

Describe 'Invoke-WmiActivityTrace' {
    BeforeAll {
        $script:Log = 'Microsoft-Windows-WMI-Activity/Trace'
        $script:Query = 'Start IWbemServices::ExecQuery - root\cimv2 : SELECT * FROM Win32_Process'
        $script:OpenNamespace = 'Start IWbemServices::OpenNamespace - root\cimv2'
    }

    BeforeEach {
        $script:Order = [System.Collections.Generic.List[string]]::new()
        $script:ProcessCalls = 0
        Mock Get-Process {
            if ($script:ProcessCalls -eq 0) {
                $script:ProcessCalls++
                # Before snapshot: gone.exe is running and will exit during the trace.
                [pscustomobject]@{ Name = 'gone.exe'; Id = 999; Path = 'C:\missing\gone.exe' }
            } else {
                $script:ProcessCalls++
                # After snapshot: gone.exe has exited.
                [pscustomobject]@{ Name = 'other.exe'; Id = 1; Path = 'C:\missing\other.exe' }
            }
        }
        Mock Enable-WmiActivityTrace { $script:Order.Add('enable') }
        Mock Disable-WmiActivityTrace { $script:Order.Add('disable') }
        Mock Start-Sleep { $script:Order.Add("sleep:$Seconds") }
        Mock Get-WinEvent {
            if ($FilterHashtable.Logname -eq 'Microsoft-Windows-WMI-Activity/Trace') {
                New-WmiEventStub -ClientProcessId 999 -Operation $script:Query
                New-WmiEventStub -ClientProcessId 1 -Operation $script:OpenNamespace
            } else {
                New-AuditEventStub -Data @{ NewProcessId = '0x3e7'; NewProcessName = 'C:\missing\gone.exe'; ParentProcessName = 'C:\Windows\explorer.exe'; CommandLine = 'gone.exe' }
            }
        }
        Mock Join-Object {
            foreach ($wmi in $Left) {
                $sec = @($Right | Where-Object { $_.ProcessID -eq $wmi.ProcessID } | Select-Object -First 1)[0]
                [pscustomobject]@{
                    ProcessID            = $wmi.ProcessID
                    ProcessName          = $wmi.ProcessName
                    OperationStartTime   = $wmi.OperationStartTime
                    OperationStopTime    = $wmi.OperationStopTime
                    OperationElapsedTime = $wmi.OperationElapsedTime
                    Operation            = $wmi.Operation
                    Namespace            = $wmi.Namespace
                    Query                = $wmi.Query
                    sec_TimeCreated       = $(if ($sec) { $sec.TimeCreated } else { $null })
                    sec_ProcessName       = $(if ($sec) { $sec.ProcessName } else { $null })
                    sec_ParentProcessName = $(if ($sec) { $sec.ParentProcessName } else { $null })
                    sec_CommandLine       = $(if ($sec) { $sec.CommandLine } else { $null })
                }
            }
        }
    }

    It 'enables, sleeps 180 seconds, then disables, in that order' {
        Invoke-WmiActivityTrace | Out-Null
        $script:Order -join ',' | Should -Be 'enable,sleep:180,disable'
    }

    It 'outputs the 12 report columns grouped by Operation' {
        $result = @(Invoke-WmiActivityTrace)
        $result.Count | Should -Be 2
        @($result | Where-Object { $_.Name -eq $script:Query }).Count | Should -Be 1
        @($result | Where-Object { $_.Name -eq $script:OpenNamespace }).Count | Should -Be 1
        $queryGroup = @($result | Where-Object { $_.Name -eq $script:Query })[0]
        $queryGroup.Group.Count | Should -Be 1
        $queryGroup.Group[0].PSObject.Properties.Name | Should -Be @(
            'Computer Name', 'Time Created', 'Process ID', 'ProcessName', 'Operation', 'WMI Namespace', 'WMI Query',
            'WMI Operation Start Time', 'WMI Operation Stop Time', 'WMI Operation Elapsed Time (ms)', 'Command Line', 'Parent Process Name')
    }

    It 'resolves a process that exited during the trace from the before snapshot' {
        $result = @(Invoke-WmiActivityTrace)
        $queryGroup = @($result | Where-Object { $_.Name -eq $script:Query })[0]
        $queryGroup.Group[0].ProcessName | Should -Be 'gone.exe'
    }

    It 'reads the path of a running process before the trace, since it is lost on exit' {
        $script:GonePath = Join-Path -Path $TestDrive -ChildPath 'gone.exe'
        Set-Content -LiteralPath $script:GonePath -Value 'x'
        Mock Start-Sleep { $script:GonePath = $null }
        Mock Get-Process {
            $script:ProcessCalls++
            # Like the real object, Path is looked up on each read and is empty after the exit.
            [pscustomobject]@{ Name = 'gone'; Id = 999 } |
                Add-Member -MemberType ScriptProperty -Name Path -Value { $script:GonePath } -PassThru
        } -ParameterFilter { $script:ProcessCalls -eq 0 }
        $result = @(Invoke-WmiActivityTrace)
        $queryGroup = @($result | Where-Object { $_.Name -eq $script:Query })[0]
        $queryGroup.Group[0].ProcessName | Should -Be 'gone.exe'
    }

    It 'changes nothing under -WhatIf' {
        Invoke-WmiActivityTrace -WhatIf *> $null
        Should -Invoke Get-Process -Times 0 -Exactly
        Should -Invoke Enable-WmiActivityTrace -Times 0 -Exactly
        Should -Invoke Disable-WmiActivityTrace -Times 0 -Exactly
        Should -Invoke Start-Sleep -Times 0 -Exactly
        Should -Invoke Get-WinEvent -Times 0 -Exactly
        Should -Invoke Join-Object -Times 0 -Exactly
    }

    It 'asks once under -Confirm, and the answer <Answer> runs: <Expected>' -ForEach @(
        @{ Answer = 'N'; Expected = '' }
        @{ Answer = 'Y'; Expected = 'install,log,log,registry,audit,audit,sleep,log,audit,audit,read,read,join' }
    ) {
        # A child process reads the answer from standard input, so the real prompt is used.
        # Install-PSResource and New-ItemProperty support ShouldProcess here as the real ones
        # do, so a missing -Confirm:$false would ask again. Nothing real is called.
        $child = Join-Path -Path $TestDrive -ChildPath 'confirm.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function Add-Type { }
function Get-Item { 'key' }
function Get-Process { [pscustomobject]@{ Name = 'a.exe'; Id = 1; Path = 'C:\missing\a.exe'; PriorityClass = 'Idle' } }
function Install-PSResource { [CmdletBinding(SupportsShouldProcess)] param($Name, $Repository, [switch]$TrustRepository, [switch]$AcceptLicense) if ($PSCmdlet.ShouldProcess($Name)) { Write-Host 'CALL:install' } }
function New-ItemProperty { [CmdletBinding(SupportsShouldProcess)] param([Parameter(ValueFromPipeline)]$Key, $Name, $Value, $PropertyType, [switch]$Force) process { if ($PSCmdlet.ShouldProcess($Name)) { Write-Host 'CALL:registry' } } }
function wevtutil { Write-Host 'CALL:log' }
function auditpol.exe { Write-Host 'CALL:audit' }
function Start-Sleep { Write-Host 'CALL:sleep' }
function Get-WinEvent { Write-Host 'CALL:read' }
function Join-Object { Write-Host 'CALL:join' }
Invoke-WmiActivityTrace -Confirm
'@
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $output = @($Answer, 'N', 'N', 'N' | & $shell -NoProfile -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath) -join "`n"
        # Only the first answer can be yes, so a second prompt would drop a call from this list.
        ([regex]::Matches($output, 'CALL:(\w+)') | ForEach-Object { $_.Groups[1].Value }) -join ',' | Should -Be $Expected
    }
}

Describe 'Invoke-WmiActivityTrace -Confirm without a console' {
    It 'exits nonzero and changes nothing when the confirmation cannot be asked' {
        # A non-interactive child cannot prompt, so ShouldProcess throws. The stand-ins record any change.
        $child = Join-Path -Path $TestDrive -ChildPath 'unpromptable.ps1'
        $marker = Join-Path -Path $TestDrive -ChildPath 'changes.txt'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script, $Marker)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function Get-Process { }
function Start-Sleep { }
function Get-WinEvent { }
function Enable-WmiActivityTrace { Add-Content -LiteralPath $Marker -Value 'Enable-WmiActivityTrace' -Confirm:$false }
function Disable-WmiActivityTrace { Add-Content -LiteralPath $Marker -Value 'Disable-WmiActivityTrace' -Confirm:$false }
Invoke-WmiActivityTrace -Confirm
'@
        $shell = (Get-Process -Id $PID).Path
        $output = (& $shell -NoProfile -NonInteractive -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath $marker *>&1) -join "`n"
        $LASTEXITCODE | Should -Not -Be 0
        $output | Should -Match 'NonInteractive'
        Test-Path -LiteralPath $marker | Should -BeFalse
    }
}
