Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    # Loaded here so the script's own import is a no-op and the environment mocks below apply to it.
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/SupportPath/SupportPath.psd1') -Force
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
        param ([string]$ClientProcessId, [string]$Operation, [string]$SystemTime = '2026-12-11T10:00:00.0000000Z', [int64]$KernelTime = 0, [int64]$UserTime = 0)
        $encoded = [System.Security.SecurityElement]::Escape($Operation)
        New-EventStub -Xml ('<Event xmlns="http://schemas.microsoft.com/win/2004/08/events/event"><System><TimeCreated SystemTime="{0}"/><Execution ProcessID="4" ThreadID="8" KernelTime="{1}" UserTime="{2}"/></System><UserData><Operation_New xmlns="http://manifests.microsoft.com/win/2006/windows/WMI"><ClientProcessId>{3}</ClientProcessId><Operation>{4}</Operation></Operation_New></UserData></Event>' -f $SystemTime, $KernelTime, $UserTime, $ClientProcessId, $encoded)
    }

    function New-AuditEventStub {
        param ([hashtable]$Data, [datetime]$TimeCreated = [datetime]'2026-12-11T10:15:30')
        $items = foreach ($key in $Data.Keys) { '<Data Name="{0}">{1}</Data>' -f $key, [System.Security.SecurityElement]::Escape([string]$Data[$key]) }
        New-EventStub -TimeCreated $TimeCreated -Xml ('<Event xmlns="http://schemas.microsoft.com/win/2004/08/events/event"><EventData>{0}</EventData></Event>' -f ($items -join ''))
    }
}

AfterAll {
    Remove-Module -Name SupportPath -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
}

Describe 'Find-WMIPigs.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Capture = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-WmiActivityCapture' }, $false))[0]
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'starts the trace, waits, then stops it, in that order, before it reads any event' {
        $order = @($script:Capture.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) |
                ForEach-Object { $_.GetCommandName() } |
                Where-Object { $_ -in 'Start-WmiTrace', 'Start-Sleep', 'Stop-WmiTrace', 'Get-WinEvent', 'Export-WmiUsageReport' })
        $order | Should -Be @('Start-WmiTrace', 'Start-Sleep', 'Stop-WmiTrace', 'Get-WinEvent', 'Get-WinEvent', 'Export-WmiUsageReport')
    }

    It 'forwards its bound parameters, including -WhatIf, to Invoke-WmiActivityCapture in a local run' {
        "$($script:Top[-1].Clauses[0].Item1)" | Should -BeExactly '$PSCmdlet.ParameterSetName -eq ''Local'''
        "$($script:Top[-1].Clauses[0].Item2.Statements[-1])" | Should -BeExactly 'Invoke-WmiActivityCapture @PSBoundParameters'
    }

    It 'imports SupportPath in the local run before the capture' {
        "$($script:Top[-1].Clauses[0].Item2.Statements[0])" | Should -Match 'Import-Module.*SupportPath'
    }

    It 'keeps -DurationSeconds at position 0 and -OutputPath at position 1 in every parameter set' {
        $command = Get-Command -Name $script:ScriptPath
        foreach ($set in $command.ParameterSets) {
            ($set.Parameters | Where-Object { $_.Name -eq 'DurationSeconds' }).Position | Should -Be 0
            ($set.Parameters | Where-Object { $_.Name -eq 'OutputPath' }).Position | Should -Be 1
        }
    }

    It 'keeps the computer name as the local -WhatIf/-Confirm target text' {
        $body = "$($script:Capture.Body)"
        $body | Should -Match '\$changeTarget = \$env:COMPUTERNAME'
        $body | Should -Not -Match 'this computer'
    }
}

Describe 'Find-WMIPigs.ps1 remote targets' {
    BeforeAll {
        Register-CommandStub -Name Get-WinEvent -Parameter FilterHashtable -Switch Oldest
    }

    AfterAll {
        Remove-CommandStub -Name Get-WinEvent
    }

    It 'sends -Module SupportPath to the target' {
        Mock Import-Module { }
        $sent = [System.Collections.Generic.List[hashtable]]::new()
        function Invoke-ScriptOnTarget {
            param($ScriptBlock, $ArgumentList, $Module, $BoundParameters)
            $sent.Add(@{ ScriptBlock = $ScriptBlock; ArgumentList = $ArgumentList; Module = $Module; BoundParameters = $BoundParameters })
        }
        & $script:ScriptPath -ComputerName 'PC01'
        $expected = Join-Path -Path (Get-RepoRoot) -ChildPath 'Modules/SupportPath/SupportPath.psd1'
        [System.IO.Path]::GetFullPath(@($sent[0].Module)[0]) | Should -Be ([System.IO.Path]::GetFullPath($expected))
    }

    It 'sends <Case> to the target' -ForEach @(
        @{ Case = '-DurationSeconds and -OutputPath'; Values = @{ DurationSeconds = 30; OutputPath = 'D:\Reports' } }
        @{ Case = '-DurationSeconds alone'; Values = @{ DurationSeconds = 30 } }
        @{ Case = '-OutputPath alone'; Values = @{ OutputPath = 'D:\Reports' } }
    ) {
        Mock Import-Module { }
        $sent = [System.Collections.Generic.List[hashtable]]::new()
        function Invoke-ScriptOnTarget {
            param($ScriptBlock, $ArgumentList, $Module, $BoundParameters)
            $null = $ScriptBlock, $Module, $BoundParameters
            $sent.Add($ArgumentList)
        }
        & $script:ScriptPath -ComputerName 'PC01' @Values
        $sent[0].Count | Should -Be (3 + $Values.Count)
        foreach ($name in $Values.Keys) { $sent[0][$name] | Should -BeExactly $Values[$name] }
    }

    It 'sends the caller error preference <Preference> to the target capture' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        Mock Import-Module { }
        $sent = [System.Collections.Generic.List[hashtable]]::new()
        function Invoke-ScriptOnTarget {
            param($ScriptBlock, $ArgumentList, $Module, $BoundParameters)
            $null = $ScriptBlock, $Module, $BoundParameters
            $sent.Add($ArgumentList)
        }
        & $script:ScriptPath -ComputerName 'PC01' -ErrorAction $Preference
        $sent[0]['ErrorAction'] | Should -BeExactly $Preference
    }

    It 'refuses -OutputPath "<Value>" for a target before it connects' -ForEach @(
        @{ Value = 'Reports' }
        @{ Value = '\Reports' }
        @{ Value = 'D:Reports' }
        @{ Value = '.\Reports' }
        @{ Value = '\\server\share' }
    ) {
        Mock Import-Module { throw 'reached the remote run' }
        { & $script:ScriptPath -ComputerName 'PC01' -OutputPath $Value } | Should -Throw '*-OutputPath must be a local full path on the target*'
    }

    It 'treats -OutputPath "" as not given on a remote target' {
        Mock Import-Module { }
        $sent = [System.Collections.Generic.List[hashtable]]::new()
        function Invoke-ScriptOnTarget {
            param($ScriptBlock, $ArgumentList, $Module, $BoundParameters)
            $null = $ScriptBlock, $Module, $BoundParameters
            $sent.Add($ArgumentList)
        }
        & $script:ScriptPath -ComputerName 'PC01' -OutputPath ''
        $sent[0]['OutputPath'] | Should -BeExactly ''
    }

    It 'returns the report rows from a remote target too' {
        Mock Import-Module { }
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $TestDrive)
        Mock Test-SystemIdentity -ModuleName SupportPath { $false }
        Mock Start-WmiTrace { }
        Mock Stop-WmiTrace { }
        Mock Start-Sleep { }
        Mock Get-WinEvent { @() }
        Mock Export-WmiUsageReport { }
        Mock ConvertTo-WmiUsageRow { [pscustomobject]@{ 'Process Name' = 'remote.exe' } }
        function Invoke-ScriptOnTarget {
            param($ScriptBlock, $ArgumentList, $Module, $BoundParameters)
            $null = $Module, $BoundParameters
            $PSSenderInfo = 'a remote session'
            & $ScriptBlock $ArgumentList
        }
        $output = @(& $script:ScriptPath -ComputerName 'PC01')
        $output.Count | Should -Be 1
        $output[0].'Process Name' | Should -BeExactly 'remote.exe'
    }

    It 'opens no capture on a remote target under -WhatIf' {
        Mock Import-Module { }
        Mock Start-WmiTrace { throw 'capture reached' }
        Mock Start-Sleep { throw 'capture reached' }
        function Invoke-ScriptOnTarget {
            param($ScriptBlock, $ArgumentList, $Module, $BoundParameters)
            $null = $Module, $BoundParameters
            & $ScriptBlock $ArgumentList
        }
        { & $script:ScriptPath -ComputerName 'PC01' -WhatIf *> $null } | Should -Not -Throw
    }
}

Describe 'Find-WMIPigs.ps1 capture timing' {
    BeforeAll {
        Register-CommandStub -Name Get-WinEvent -Parameter FilterHashtable -Switch Oldest
    }

    AfterAll {
        Remove-CommandStub -Name Get-WinEvent
    }

    BeforeEach {
        Mock Start-WmiTrace { $Changed['TraceLog'] = $true; $Changed['Auditing'] = $true }
        Mock Stop-WmiTrace { }
        Mock Start-Sleep { }
        Mock Get-WinEvent { @() }
        Mock Export-WmiUsageReport { }
        # No machine variable is set, the user TEMP is a folder that exists, and the caller is not SYSTEM.
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $TestDrive)
        Mock Test-SystemIdentity -ModuleName SupportPath { $false }
    }

    It 'writes to -OutputPath when it is given, ahead of the machine variable' {
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $TestDrive -SupportPath (Join-Path -Path $TestDrive -ChildPath 'machine'))
        $given = Join-Path -Path $TestDrive -ChildPath 'given'
        & $script:ScriptPath -OutputPath $given
        Should -Invoke Export-WmiUsageReport -Times 1 -Exactly -ParameterFilter { $OutputPath -eq $given }
    }

    It 'writes to the machine SUPPORT_PATH when -OutputPath is omitted' {
        $machine = Join-Path -Path $TestDrive -ChildPath 'machine'
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $TestDrive -SupportPath $machine)
        & $script:ScriptPath
        Should -Invoke Export-WmiUsageReport -Times 1 -Exactly -ParameterFilter { $OutputPath -eq $machine }
    }

    It 'falls back to the user TEMP, never a fixed folder, when neither is set' {
        & $script:ScriptPath
        Should -Invoke Export-WmiUsageReport -Times 1 -Exactly -ParameterFilter { $OutputPath -eq $TestDrive }
    }

    It 'falls back to the machine TEMP, not the profile TEMP, under SYSTEM' {
        $machineTemp = Join-Path -Path $TestDrive -ChildPath 'machine-temp'
        $null = New-Item -ItemType Directory -Path $machineTemp -Force -Confirm:$false
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp (Join-Path -Path $TestDrive -ChildPath 'profile-temp') -MachineTemp $machineTemp)
        Mock Test-SystemIdentity -ModuleName SupportPath { $true }
        & $script:ScriptPath
        Should -Invoke Export-WmiUsageReport -Times 1 -Exactly -ParameterFilter { $OutputPath -eq $machineTemp }
    }

    It 'creates a missing output folder' {
        $missing = Join-Path -Path $TestDrive -ChildPath 'new/folder'
        & $script:ScriptPath -OutputPath $missing
        Test-Path -LiteralPath $missing -PathType Container | Should -BeTrue
    }

    It 'waits five seconds when -DurationSeconds is omitted' {
        & $script:ScriptPath
        Should -Invoke Start-Sleep -Times 1 -Exactly -ParameterFilter { $Seconds -eq 5 }
    }

    It 'passes -DurationSeconds to Start-Sleep' {
        & $script:ScriptPath -DurationSeconds 12
        Should -Invoke Start-Sleep -Times 1 -Exactly -ParameterFilter { $Seconds -eq 12 }
    }

    It 'rejects a -DurationSeconds outside 1 to 3600' {
        { & $script:ScriptPath -DurationSeconds 0 } | Should -Throw
        { & $script:ScriptPath -DurationSeconds 3601 } | Should -Throw
        Should -Invoke Start-Sleep -Times 0 -Exactly
    }

    It 'writes the report rows to the pipeline' {
        Mock ConvertTo-WmiUsageRow { [pscustomobject]@{ 'Process Name' = 'wmi.exe' } }
        $output = @(& $script:ScriptPath)
        $output.Count | Should -Be 1
        $output[0].'Process Name' | Should -BeExactly 'wmi.exe'
    }

    It 'starts nothing, reads nothing and writes nothing under -WhatIf' {
        & $script:ScriptPath -WhatIf *> $null
        Should -Invoke Start-WmiTrace -Times 0 -Exactly
        Should -Invoke Start-Sleep -Times 0 -Exactly
        Should -Invoke Stop-WmiTrace -Times 0 -Exactly
        Should -Invoke Get-WinEvent -Times 0 -Exactly
        Should -Invoke Export-WmiUsageReport -Times 0 -Exactly
    }

    It 'runs each step once and passes -Confirm:$false to the nested trace calls once confirmed' {
        & $script:ScriptPath
        Should -Invoke Start-WmiTrace -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters.ContainsKey('Confirm') -and -not $PesterBoundParameters['Confirm'] }
        Should -Invoke Stop-WmiTrace -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters.ContainsKey('Confirm') -and -not $PesterBoundParameters['Confirm'] }
        Should -Invoke Start-Sleep -Times 1 -Exactly
        Should -Invoke Get-WinEvent -Times 2 -Exactly
        Should -Invoke Export-WmiUsageReport -Times 1 -Exactly
    }

    It 'binds -DurationSeconds and -OutputPath by position' {
        $given = Join-Path -Path $TestDrive -ChildPath 'pos'
        & $script:ScriptPath 3 $given
        Should -Invoke Start-Sleep -Times 1 -Exactly -ParameterFilter { $Seconds -eq 3 }
        Should -Invoke Export-WmiUsageReport -Times 1 -Exactly -ParameterFilter { $OutputPath -eq $given }
    }

    It 'runs Stop-WmiTrace once when the capture sleep throws' {
        Mock Start-Sleep { throw 'interrupted' }
        { & $script:ScriptPath } | Should -Throw '*interrupted*'
        Should -Invoke Stop-WmiTrace -Times 1 -Exactly
    }

    It 'undoes only the trace log when Start-WmiTrace throws before it turns on auditing' {
        Mock Start-WmiTrace { $Changed['TraceLog'] = $true; throw 'trace failed' }
        { & $script:ScriptPath } | Should -Throw '*trace failed*'
        Should -Invoke Stop-WmiTrace -Times 1 -Exactly -ParameterFilter { @($Undo) -join ',' -eq 'TraceLog' }
    }

    It 'runs no cleanup when Start-WmiTrace throws before it changes anything' {
        Mock Start-WmiTrace { throw 'trace failed' }
        { & $script:ScriptPath } | Should -Throw '*trace failed*'
        Should -Invoke Stop-WmiTrace -Times 0 -Exactly
    }

    It 'undoes both changes after a full capture' {
        & $script:ScriptPath
        Should -Invoke Stop-WmiTrace -Times 1 -Exactly -ParameterFilter { (@($Undo) | Sort-Object) -join ',' -eq 'Auditing,TraceLog' }
    }

    It 'treats an empty capture as zero events, writes the files, and warns' {
        Mock Get-WinEvent {
            throw [System.Management.Automation.ErrorRecord]::new(
                [Exception]::new('No events were found that match the specified selection criteria.'),
                'NoMatchingEventsFound,Microsoft.PowerShell.Commands.GetWinEventCommand',
                [System.Management.Automation.ErrorCategory]::ObjectNotFound,
                $null)
        }
        $warnings = [System.Collections.Generic.List[string]]::new()
        Mock Write-Warning { $warnings.Add($Message) }
        $output = @(& $script:ScriptPath)
        $output | Should -BeNullOrEmpty
        Should -Invoke Export-WmiUsageReport -Times 1 -Exactly
        ($warnings -join ' ') | Should -Match 'No WMI activity'
    }

    It 'surfaces a real Get-WinEvent error' {
        Mock Get-WinEvent { throw 'log read failed' }
        { & $script:ScriptPath } | Should -Throw '*log read failed*'
    }

    It 'does not reuse a process name across two runs in the same session' {
        Mock Get-WinEvent {
            # The real Get-WinEvent (Windows) binds -FilterHashtable as [hashtable[]], the stub as one
            # hashtable; @(...)[0] reads the ID either way.
            if (@($FilterHashtable)[0]['ID'] -eq 11) {
                New-WmiEventStub -ClientProcessId 4242 -Operation 'Start IWbemServices::ExecQuery - root\cimv2 : SELECT 1'
            } else {
                @()
            }
        }
        $first = Join-Path -Path $TestDrive -ChildPath 'first-owner.exe'
        Set-Content -LiteralPath $first -Value 'x'
        Mock Get-Process { [pscustomobject]@{ Path = $first } }
        $run1 = @(Invoke-WmiActivityCapture)
        $run1[0].'Process Name' | Should -BeExactly 'first-owner.exe'

        $second = Join-Path -Path $TestDrive -ChildPath 'second-owner.exe'
        Set-Content -LiteralPath $second -Value 'x'
        Mock Get-Process { [pscustomobject]@{ Path = $second } }
        $run2 = @(Invoke-WmiActivityCapture)
        $run2[0].'Process Name' | Should -BeExactly 'second-owner.exe'
    }
}

Describe 'ConvertFrom-WmiActivityEvent' {
    BeforeAll {
        $script:Query = 'Start IWbemServices::ExecQuery - root\cimv2 : SELECT * FROM Win32_Process'
    }

    BeforeEach {
        $script:Cache = @{}
    }

    It 'reads the client process, operation, namespace and query of an ExecQuery event' {
        Mock Get-Process { throw 'gone' }
        $result = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 1234 -Operation $script:Query) -ProcessNameCache $script:Cache
        $result.ProcessID | Should -BeExactly '1234'
        $result.Operation | Should -BeExactly $script:Query
        $result.Namespace | Should -BeExactly 'root\cimv2'
        $result.Query | Should -BeExactly 'SELECT * FROM Win32_Process'
    }

    It 'leaves namespace and query empty for an operation that is not ExecQuery' {
        Mock Get-Process { throw 'gone' }
        $result = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 7 -Operation 'Start IWbemServices::OpenNamespace - root\cimv2') -ProcessNameCache $script:Cache
        $result.Operation | Should -Be 'Start IWbemServices::OpenNamespace - root\cimv2'
        $result.Namespace | Should -BeNullOrEmpty
        $result.Query | Should -BeNullOrEmpty
    }

    # The XML attributes are strings; "10000" + "15000" must be added, not joined into 1000015000.
    It 'adds kernel and user time to the start time as ticks and reports the elapsed milliseconds' {
        Mock Get-Process { throw 'gone' }
        # 25,000 ticks = 2.5 ms
        $result = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 7 -Operation $script:Query -KernelTime 10000 -UserTime 15000) -ProcessNameCache $script:Cache
        $result.OperationElapsedTime | Should -Be 2.5
        ($result.OperationStopTime - $result.OperationStartTime).Ticks | Should -Be 25000
        $result.OperationStartTime | Should -Be ([datetime]'2026-12-11T10:00:00.0000000Z')
    }

    # Real WMI-Activity events can lack the timing attributes; under strict mode a missing
    # property read throws, so the parser must treat them as zero.
    It 'treats missing kernel and user time as zero' {
        Mock Get-Process { throw 'gone' }
        $xml = '<Event xmlns="http://schemas.microsoft.com/win/2004/08/events/event"><System><TimeCreated SystemTime="2026-12-11T10:00:00.0000000Z"/><Execution ProcessID="4" ThreadID="8"/></System><UserData><Operation_New xmlns="http://manifests.microsoft.com/win/2006/windows/WMI"><ClientProcessId>7</ClientProcessId><Operation>x</Operation></Operation_New></UserData></Event>'
        $result = ConvertFrom-WmiActivityEvent -Entry (New-EventStub -Xml $xml) -ProcessNameCache $script:Cache
        $result.OperationElapsedTime | Should -Be 0
        $result.ProcessID | Should -Be '7'
    }

    It 'names the process by the file name of its path' {
        $exe = Join-Path -Path $TestDrive -ChildPath 'wmiclient.exe'
        Set-Content -LiteralPath $exe -Value 'x'
        Mock Get-Process { [pscustomobject]@{ Path = $exe } } -ParameterFilter { $Id -eq '4321' }
        $result = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 4321 -Operation $script:Query) -ProcessNameCache $script:Cache
        $result.ProcessName | Should -BeExactly 'wmiclient.exe'
        Should -Invoke Get-Process -Times 1 -Exactly -ParameterFilter { $Id -eq '4321' }
    }

    It 'leaves the process name empty when the process has already exited' {
        Mock Get-Process { throw 'Cannot find a process with the process identifier 4321.' }
        $result = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 4321 -Operation $script:Query) -ProcessNameCache $script:Cache
        $result.ProcessName | Should -BeNullOrEmpty
    }

    It 'calls Get-Process once for two events with the same process ID' {
        $exe = Join-Path -Path $TestDrive -ChildPath 'shared.exe'
        Set-Content -LiteralPath $exe -Value 'x'
        Mock Get-Process { [pscustomobject]@{ Path = $exe } } -ParameterFilter { $Id -eq '5678' }
        $first = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 5678 -Operation $script:Query) -ProcessNameCache $script:Cache
        $second = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 5678 -Operation $script:Query) -ProcessNameCache $script:Cache
        $first.ProcessName | Should -BeExactly 'shared.exe'
        $second.ProcessName | Should -BeExactly 'shared.exe'
        Should -Invoke Get-Process -Times 1 -Exactly -ParameterFilter { $Id -eq '5678' }
    }

    It 'outputs one record with the eight documented properties' {
        Mock Get-Process { throw 'gone' }
        $result = @(ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 1 -Operation $script:Query) -ProcessNameCache $script:Cache)
        $result.Count | Should -Be 1
        $result[0].PSObject.Properties.Name | Should -Be @('ProcessID', 'ProcessName', 'OperationStartTime', 'OperationStopTime', 'OperationElapsedTime', 'Operation', 'Namespace', 'Query')
    }
}

Describe 'ConvertFrom-ProcessAuditEvent' {
    It 'converts the hexadecimal NewProcessId to a decimal string' {
        $event = New-AuditEventStub -Data @{ NewProcessId = '0x4d2'; NewProcessName = 'C:\Missing\tool.exe'; ParentProcessName = 'C:\Windows\explorer.exe'; CommandLine = 'tool.exe /x' }
        $result = ConvertFrom-ProcessAuditEvent -AuditEvent $event
        $result.ProcessID | Should -BeExactly '1234'
        $result.ParentProcessName | Should -BeExactly 'C:\Windows\explorer.exe'
        $result.CommandLine | Should -BeExactly 'tool.exe /x'
    }

    It 'formats TimeCreated with the general short (g) format' {
        $time = [datetime]'2026-12-11T10:15:30'
        $event = New-AuditEventStub -TimeCreated $time -Data @{ NewProcessId = '0x10'; NewProcessName = 'C:\Missing\tool.exe' }
        (ConvertFrom-ProcessAuditEvent -AuditEvent $event).TimeCreated | Should -BeExactly (Get-Date -Date $time -Format g)
    }

    It 'reduces the process name to its file name when the file can be resolved' {
        $exe = Join-Path -Path $TestDrive -ChildPath 'present.exe'
        Set-Content -LiteralPath $exe -Value 'x'
        $event = New-AuditEventStub -Data @{ NewProcessId = '0x10'; NewProcessName = $exe }
        (ConvertFrom-ProcessAuditEvent -AuditEvent $event).ProcessName | Should -BeExactly 'present.exe'
    }

    It 'keeps the full path as the name when the file cannot be resolved' {
        $missing = Join-Path -Path $TestDrive -ChildPath 'gone.exe'
        $event = New-AuditEventStub -Data @{ NewProcessId = '0x10'; NewProcessName = $missing }
        (ConvertFrom-ProcessAuditEvent -AuditEvent $event).ProcessName | Should -BeExactly $missing
    }

    It 'leaves the ID, name and parent empty when the event has no such data' {
        $event = New-AuditEventStub -Data @{ SubjectUserName = 'SYSTEM' }
        $result = ConvertFrom-ProcessAuditEvent -AuditEvent $event
        $result.ProcessID | Should -BeNullOrEmpty
        $result.ProcessName | Should -BeNullOrEmpty
        $result.ParentProcessName | Should -BeNullOrEmpty
        $result.CommandLine | Should -BeNullOrEmpty
    }

    It 'reads an empty CommandLine element as an empty string without throwing' {
        Set-StrictMode -Version 3.0
        $event = New-AuditEventStub -Data @{ NewProcessId = '0x10'; NewProcessName = 'C:\Missing\tool.exe'; CommandLine = '' }
        $script:CommandLineResult = $null
        { $script:CommandLineResult = ConvertFrom-ProcessAuditEvent -AuditEvent $event } | Should -Not -Throw
        $script:CommandLineResult.CommandLine | Should -BeExactly ''
    }

    It 'matches the WMI record on ProcessID, so a decimal client process ID joins to a hex NewProcessId' {
        Mock Get-Process { throw 'gone' }
        $wmi = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 1234 -Operation 'Start IWbemServices::ExecQuery - root\cimv2 : SELECT 1') -ProcessNameCache @{}
        $sec = ConvertFrom-ProcessAuditEvent -AuditEvent (New-AuditEventStub -Data @{ NewProcessId = '0x4d2'; NewProcessName = 'C:\Missing\a.exe'; CommandLine = 'a.exe' })
        $rows = @(ConvertTo-WmiUsageRow -WmiRecords @($wmi) -SecurityRecords @($sec))
        $rows.Count | Should -Be 1
        $rows[0].'Process ID' | Should -BeExactly '1234'
        $rows[0].'Command Line' | Should -BeExactly 'a.exe'
    }
}

Describe 'ConvertTo-WmiUsageRow' {
    BeforeAll {
        $script:Start = [datetime]'2026-12-11T10:00:00'
        $script:Stop = [datetime]'2026-12-11T10:00:01'
        function New-WmiRecord {
            param ([string]$ProcessId = '10', [string]$ProcessName = 'wmi.exe', [string]$Operation = 'op')
            [pscustomobject]@{
                ProcessID = $ProcessId; ProcessName = $ProcessName
                OperationStartTime = $script:Start; OperationStopTime = $script:Stop; OperationElapsedTime = 1000.0
                Operation = $Operation; Namespace = 'root\cimv2'; Query = 'SELECT 1'
            }
        }

        function New-SecurityRecord {
            param ([string]$ProcessId = '10', [string]$ProcessName = 'sec.exe', [string]$TimeCreated = '12/11/2026 10:00 AM', [string]$ParentProcessName = 'parent.exe', [string]$CommandLine = 'cmd /c x')
            [pscustomobject]@{
                TimeCreated = $TimeCreated; ProcessID = $ProcessId; ProcessName = $ProcessName
                ParentProcessName = $ParentProcessName; CommandLine = $CommandLine
            }
        }
    }

    It 'outputs the eleven report columns in order' {
        $row = ConvertTo-WmiUsageRow -WmiRecords @(New-WmiRecord) -SecurityRecords @(New-SecurityRecord)
        $row.PSObject.Properties.Name | Should -Be @(
            'Time Created', 'Process ID', 'Process Name', 'Operation', 'WMI Namespace', 'WMI Query',
            'WMI Operation Start Time', 'WMI Operation Stop Time', 'WMI Operation Elapsed Time (ms)', 'Command Line', 'Parent Process Name')
    }

    It 'fills the columns from matching WMI and Security records' {
        $row = ConvertTo-WmiUsageRow -WmiRecords @(New-WmiRecord) -SecurityRecords @(New-SecurityRecord)
        $row.'Time Created' | Should -Be '12/11/2026 10:00 AM'
        $row.'Process ID' | Should -Be '10'
        $row.'WMI Namespace' | Should -Be 'root\cimv2'
        $row.'WMI Query' | Should -Be 'SELECT 1'
        $row.'WMI Operation Elapsed Time (ms)' | Should -Be 1000
        $row.'Command Line' | Should -Be 'cmd /c x'
        $row.'Parent Process Name' | Should -Be 'parent.exe'
    }

    It 'prefers the Security log process name and falls back to the WMI process name' {
        (ConvertTo-WmiUsageRow -WmiRecords @(New-WmiRecord) -SecurityRecords @(New-SecurityRecord -ProcessName 'sec.exe')).'Process Name' | Should -Be 'sec.exe'
        (ConvertTo-WmiUsageRow -WmiRecords @(New-WmiRecord) -SecurityRecords @(New-SecurityRecord -ProcessName '')).'Process Name' | Should -Be 'wmi.exe'
    }

    It 'keeps a WMI operation that has no Security match, with empty Security columns and null Time Created' {
        $row = ConvertTo-WmiUsageRow -WmiRecords @(New-WmiRecord) -SecurityRecords @()
        $row.'Process Name' | Should -Be 'wmi.exe'
        ($null -eq $row.'Time Created') | Should -BeTrue
        $row.'Time Created' | Should -BeNullOrEmpty
        ($null -eq $row.'Command Line') | Should -BeTrue
        ($null -eq $row.'Parent Process Name') | Should -BeTrue
        $row.Operation | Should -Be 'op'
    }

    It 'emits one row per matching Security record' {
        $security = @(
            New-SecurityRecord -TimeCreated 'first'
            New-SecurityRecord -TimeCreated 'second' -CommandLine 'cmd /c y'
            New-SecurityRecord -ProcessId '99' -TimeCreated 'other'
        )
        $rows = @(ConvertTo-WmiUsageRow -WmiRecords @(New-WmiRecord -ProcessId '10') -SecurityRecords $security)
        $rows.Count | Should -Be 2
        $rows[0].'Time Created' | Should -Be 'first'
        $rows[1].'Time Created' | Should -Be 'second'
        $rows[1].'Command Line' | Should -Be 'cmd /c y'
    }

    It 'joins process IDs case-insensitively' {
        $row = ConvertTo-WmiUsageRow -WmiRecords @(New-WmiRecord -ProcessId '1A') -SecurityRecords @(New-SecurityRecord -ProcessId '1a' -CommandLine 'mixed')
        $row.'Command Line' | Should -Be 'mixed'
    }

    It 'outputs nothing for an empty join' {
        @(ConvertTo-WmiUsageRow -WmiRecords @() -SecurityRecords @()) | Should -BeNullOrEmpty
    }
}

Describe 'Export-WmiUsageReport' {
    BeforeAll {
        $script:SavedComputerName = $env:COMPUTERNAME
    }

    AfterAll {
        $env:COMPUTERNAME = $script:SavedComputerName
    }

    BeforeEach {
        $env:COMPUTERNAME = 'PC01'
        $script:CsvPath = $null
        $script:CsvRows = [System.Collections.Generic.List[object]]::new()
        $script:JsonPath = $null
        $script:JsonText = $null
        Mock Export-Csv { $script:CsvPath = $LiteralPath; $script:CsvRows.Add($InputObject) }
        Mock Out-File { $script:JsonPath = $LiteralPath; $script:JsonText = $InputObject }
        $script:Rows = @(
            [pscustomobject]@{ 'Time Created' = 't1'; 'Process ID' = '10'; 'Process Name' = 'a.exe'; 'Operation' = 'op1'; 'WMI Namespace' = 'ns'; 'WMI Query' = 'q1'; 'WMI Operation Start Time' = [datetime]'2026-12-11T10:00:00'; 'WMI Operation Stop Time' = [datetime]'2026-12-11T10:00:01'; 'WMI Operation Elapsed Time (ms)' = 1000.0; 'Command Line' = 'c1'; 'Parent Process Name' = 'p1' }
            [pscustomobject]@{ 'Time Created' = 't2'; 'Process ID' = '11'; 'Process Name' = 'b.exe'; 'Operation' = 'op2'; 'WMI Namespace' = 'ns'; 'WMI Query' = 'q2'; 'WMI Operation Start Time' = [datetime]'2026-12-11T10:00:00'; 'WMI Operation Stop Time' = [datetime]'2026-12-11T10:00:02'; 'WMI Operation Elapsed Time (ms)' = 2000.0; 'Command Line' = 'c2'; 'Parent Process Name' = 'p2' }
        )
    }

    It 'names the CSV and JSON files alike, with underscores in place of the spaces' {
        Export-WmiUsageReport -OutputPath 'C:\Out' -Rows $script:Rows -LogStartTime '2026-12-11_10-15' 3> $null
        $script:CsvPath | Should -BeExactly ([System.IO.Path]::Combine('C:\Out', 'WMIUsage-PC01_2026-12-11_10-15.csv'))
        $script:JsonPath | Should -BeExactly ([System.IO.Path]::Combine('C:\Out', 'WMIUsage-PC01_2026-12-11_10-15.json'))
    }

    It 'writes the CSV without type information, forced over an existing file' {
        Export-WmiUsageReport -OutputPath 'C:\Out' -Rows $script:Rows -LogStartTime '2026-12-11_10-15' 3> $null
        Should -Invoke Export-Csv -ParameterFilter { $NoTypeInformation -and $Force }
    }

    It 'turns off WhatIf and Confirm on both writes, which the script gate has already answered' {
        Export-WmiUsageReport -OutputPath 'C:\Out' -Rows $script:Rows -LogStartTime '2026-12-11_10-15' 3> $null
        Should -Invoke Export-Csv -ParameterFilter { $PesterBoundParameters.ContainsKey('Confirm') -and -not $PesterBoundParameters['Confirm'] -and $PesterBoundParameters.ContainsKey('WhatIf') -and -not $PesterBoundParameters['WhatIf'] }
        Should -Invoke Out-File -ParameterFilter { $PesterBoundParameters.ContainsKey('Confirm') -and -not $PesterBoundParameters['Confirm'] -and $PesterBoundParameters.ContainsKey('WhatIf') -and -not $PesterBoundParameters['WhatIf'] }
    }

    It 'writes one CSV row per report row, with the report columns' {
        Export-WmiUsageReport -OutputPath 'C:\Out' -Rows $script:Rows -LogStartTime '2026-12-11_10-15' 3> $null
        $script:CsvRows.Count | Should -Be 2
        $script:CsvRows[0].'Process Name' | Should -Be 'a.exe'
        $script:CsvRows[1].Operation | Should -Be 'op2'
    }

    It 'writes the same rows to the JSON file' {
        Export-WmiUsageReport -OutputPath 'C:\Out' -Rows $script:Rows -LogStartTime '2026-12-11_10-15' 3> $null
        $json = @($script:JsonText | ConvertFrom-Json)
        $json.Count | Should -Be 2
        $json[0].'WMI Query' | Should -Be 'q1'
        $json[1].'Command Line' | Should -Be 'c2'
    }

    It 'does not touch the pipeline' {
        @(Export-WmiUsageReport -OutputPath 'C:\Out' -Rows $script:Rows -LogStartTime '2026-12-11_10-15' 3> $null) | Should -BeNullOrEmpty
    }
}

Describe 'Export-WmiUsageReport with a real folder' {
    BeforeAll {
        $script:SavedComputerName = $env:COMPUTERNAME
    }

    AfterAll {
        $env:COMPUTERNAME = $script:SavedComputerName
    }

    It 'writes both files into a folder whose name has wildcard brackets' {
        $env:COMPUTERNAME = 'PC01'
        $folder = Join-Path -Path $TestDrive -ChildPath 'Site[1]'
        $null = New-Item -ItemType Directory -Path $folder -Force -Confirm:$false
        $rows = @([pscustomobject]@{ 'Process Name' = 'a.exe'; 'WMI Query' = 'q1' })
        Export-WmiUsageReport -OutputPath $folder -Rows $rows -LogStartTime '2026-12-11_10-15'
        Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'WMIUsage-PC01_2026-12-11_10-15.csv') -PathType Leaf | Should -BeTrue
        Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath 'WMIUsage-PC01_2026-12-11_10-15.json') -PathType Leaf | Should -BeTrue
    }
}

Describe 'Start-WmiTrace and Stop-WmiTrace' {
    BeforeAll {
        $script:Log = 'Microsoft-Windows-WMI-Activity/Trace'
        # Functions shadow the native tools during command lookup, so neither ever runs. They set
        # $LASTEXITCODE like the real tools do, so the success path never reads a stale value.
        function global:wevtutil {
            $global:WmiPigCalls.Add(('wevtutil ' + ($args -join ' ') + ' | input=' + (@($input) -join ',')))
            $global:LASTEXITCODE = 0
        }
        function global:auditpol.exe {
            $global:WmiPigCalls.Add('auditpol.exe ' + ($args -join ' '))
            $global:LASTEXITCODE = 0
        }
    }

    AfterAll {
        Remove-Item -LiteralPath 'Function:\wevtutil', 'Function:\auditpol.exe' -ErrorAction Stop
        # Best effort: the variable is absent when the test failed before creating it.
        Remove-Variable -Name WmiPigCalls -Scope Global -ErrorAction SilentlyContinue
    }

    BeforeEach {
        $global:WmiPigCalls = [System.Collections.Generic.List[string]]::new()
        Mock Get-Item { [pscustomobject]@{ PSPath = 'Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\audit' } }
        Mock New-ItemProperty { }
        # Process Creation auditing starts off; the tests of the read itself are further down.
        Mock Get-AuditSuccessSetting { @{ '{0CCE922B-69AE-11D9-BED3-505054503030}' = $false } }
    }

    It 'Start-WmiTrace disables then re-enables the log, answering the clear prompt with y' {
        Start-WmiTrace -LogName $script:Log
        $global:WmiPigCalls[0] | Should -Be "wevtutil set-log $script:Log /enabled:false | input="
        $global:WmiPigCalls[1] | Should -Be "wevtutil set-log $script:Log /enabled:true /quiet:true | input=y"
    }

    It 'Start-WmiTrace records the command line in process creation events, as a forced DWORD of 1' {
        Start-WmiTrace -LogName $script:Log
        Should -Invoke Get-Item -Times 1 -Exactly -ParameterFilter { $Path -eq 'hklm:\software\microsoft\windows\currentversion\policies\system\audit' }
        Should -Invoke New-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Name -eq 'processcreationincludecmdline_enabled' -and $Value -eq 1 -and $PropertyType -eq 'dword' -and $Force
        }
    }

    It 'Start-WmiTrace enables success auditing for process creation only' {
        Start-WmiTrace -LogName $script:Log
        $global:WmiPigCalls | Should -Contain 'auditpol.exe /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030} /success:enable'
        $global:WmiPigCalls.Count | Should -Be 3
    }

    It 'Start-WmiTrace records the trace log and auditing changes it made' {
        $changed = @{}
        Start-WmiTrace -LogName $script:Log -Changed $changed
        $changed['TraceLog'] | Should -BeTrue
        $changed['Auditing'] | Should -BeTrue
    }

    It 'Start-WmiTrace does not record auditing when the registry step fails before auditing is turned on' {
        Mock Get-Item { throw 'no audit key' }
        $changed = @{}
        { Start-WmiTrace -LogName $script:Log -Changed $changed -ErrorAction Stop } | Should -Throw '*no audit key*'
        $changed['TraceLog'] | Should -BeTrue
        $changed.ContainsKey('Auditing') | Should -BeFalse
        $global:WmiPigCalls | Should -Not -Contain 'auditpol.exe /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030} /success:enable'
    }

    It 'Stop-WmiTrace -Undo <Undo> runs only <Expected>' -ForEach @(
        @{ Undo = 'TraceLog'; Expected = 'wevtutil' }
        @{ Undo = 'Auditing'; Expected = 'auditpol.exe' }
    ) {
        Stop-WmiTrace -LogName $script:Log -Undo $Undo
        @($global:WmiPigCalls).Count | Should -Be 1
        $global:WmiPigCalls[0] | Should -BeLike "$Expected *"
    }

    It 'Stop-WmiTrace still turns off auditing when the trace-log command fails under -ErrorAction Stop' {
        function global:wevtutil {
            $global:WmiPigCalls.Add(('wevtutil ' + ($args -join ' ') + ' | input=' + (@($input) -join ',')))
            $global:LASTEXITCODE = 5
        }
        try {
            { Stop-WmiTrace -LogName $script:Log -ErrorAction Stop } | Should -Throw '*wevtutil set-log failed (5)*'
            $global:WmiPigCalls | Should -Contain 'auditpol.exe /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030} /success:disable'
        } finally {
            function global:wevtutil {
                $global:WmiPigCalls.Add(('wevtutil ' + ($args -join ' ') + ' | input=' + (@($input) -join ',')))
                $global:LASTEXITCODE = 0
            }
        }
    }

    It 'Stop-WmiTrace disables the log and process creation success auditing, and nothing else' {
        Stop-WmiTrace -LogName $script:Log
        @($global:WmiPigCalls) | Should -Be @(
            "wevtutil set-log $script:Log /enabled:false | input="
            'auditpol.exe /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030} /success:disable'
        )
        Should -Invoke New-ItemProperty -Times 0 -Exactly
    }

    # Event 4689 is no longer read, so termination auditing must be left as it was.
    It 'never toggles process termination auditing' {
        Start-WmiTrace -LogName $script:Log
        Stop-WmiTrace -LogName $script:Log
        @($global:WmiPigCalls | Where-Object { $_ -match 'termination' }) | Should -BeNullOrEmpty
    }

    It 'Start-WmiTrace changes nothing under -WhatIf' {
        Start-WmiTrace -LogName $script:Log -WhatIf *> $null
        $global:WmiPigCalls.Count | Should -Be 0
        Should -Invoke New-ItemProperty -Times 0 -Exactly
    }

    It 'Stop-WmiTrace changes nothing under -WhatIf' {
        Stop-WmiTrace -LogName $script:Log -WhatIf *> $null
        $global:WmiPigCalls.Count | Should -Be 0
    }

    It 'requires a log name' {
        (Get-Command -Name Start-WmiTrace).Parameters['LogName'].Attributes |
            Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] } |
            ForEach-Object { $_.Mandatory } | Should -BeTrue
    }

    It 'keeps the registry and audit output off the pipeline, through Write-Verbose' {
        Mock New-ItemProperty { 'registry-result' }
        function global:wevtutil {
            $global:WmiPigCalls.Add(('wevtutil ' + ($args -join ' ') + ' | input=' + (@($input) -join ',')))
            $global:LASTEXITCODE = 0
            'trace-status'
        }
        function global:auditpol.exe {
            $global:WmiPigCalls.Add('auditpol.exe ' + ($args -join ' '))
            $global:LASTEXITCODE = 0
            'audit-status'
        }
        @(Start-WmiTrace -LogName $script:Log) | Should -BeNullOrEmpty
        @(Stop-WmiTrace -LogName $script:Log) | Should -BeNullOrEmpty
        $verboseStart = Start-WmiTrace -LogName $script:Log -Verbose 4>&1
        ($verboseStart -join ' ') | Should -Match 'registry-result'
        ($verboseStart -join ' ') | Should -Match 'audit-status'
        ($verboseStart -join ' ') | Should -Match 'trace-status'
    }

    It 'writes a non-terminating error when a native tool exits nonzero' {
        function global:auditpol.exe {
            $global:WmiPigCalls.Add('auditpol.exe ' + ($args -join ' '))
            $global:LASTEXITCODE = 5
            'audit failed'
        }
        Mock Write-Error { }
        Stop-WmiTrace -LogName $script:Log
        Should -Invoke Write-Error -Times 1 -Exactly -ParameterFilter { $Message -like '*auditpol.exe*failed*5*' }
    }
}

Describe 'Find-WMIPigs -Confirm without a console' {
    It 'exits nonzero and changes nothing when <Site> cannot ask the confirmation' -ForEach @(
        @{ Site = 'Start-WmiTrace'; Call = "Start-WmiTrace -LogName 'Trace' -Confirm" }
        @{ Site = 'Stop-WmiTrace'; Call = "Stop-WmiTrace -LogName 'Trace' -Confirm" }
        @{ Site = 'the script'; Call = '& $Script -Confirm' }
    ) {
        # A non-interactive child cannot prompt, so ShouldProcess throws. The stand-ins record any change.
        $child = Join-Path -Path $TestDrive -ChildPath 'unpromptable.ps1'
        $marker = Join-Path -Path $TestDrive -ChildPath 'changes.txt'
        Set-Content -LiteralPath $child -Value @"
param(`$Helpers, `$Script, `$Marker)
Import-Module `$Helpers
. (Get-ScriptFunctionDefinition -Path `$Script)
function wevtutil { Add-Content -LiteralPath `$Marker -Value 'wevtutil' -Confirm:`$false }
function auditpol.exe { Add-Content -LiteralPath `$Marker -Value 'auditpol' -Confirm:`$false }
function Get-Item { Add-Content -LiteralPath `$Marker -Value 'Get-Item' -Confirm:`$false }
function New-ItemProperty { Add-Content -LiteralPath `$Marker -Value 'New-ItemProperty' -Confirm:`$false }
function Start-Sleep { Add-Content -LiteralPath `$Marker -Value 'Start-Sleep' -Confirm:`$false }
function Get-WinEvent { Add-Content -LiteralPath `$Marker -Value 'Get-WinEvent' -Confirm:`$false }
$Call
"@
        $shell = (Get-Process -Id $PID).Path
        $output = (& $shell -NoProfile -NonInteractive -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath $marker *>&1) -join "`n"
        $LASTEXITCODE | Should -Not -Be 0
        $output | Should -Match 'NonInteractive'
        Test-Path -LiteralPath $marker | Should -BeFalse
    }
}

Describe 'Get-AuditSuccessSetting' {
    BeforeAll {
        $script:ProcessCreation = '{0CCE922B-69AE-11D9-BED3-505054503030}'
        $script:Header = 'Machine Name,Policy Target,Subcategory,Subcategory GUID,Inclusion Setting,Exclusion Setting,Setting Value'
        # Writes the backup the way auditpol.exe /backup /file:<path> does; the CSV text and the
        # exit code come from the test. $global:AuditBackupFile keeps the path it was given.
        function global:auditpol.exe {
            $global:AuditCalls.Add('auditpol.exe ' + ($args -join ' '))
            $global:AuditBackupFile = $args[1] -replace '^/file:', ''
            if ($null -ne $global:AuditBackupCsv) { Set-Content -LiteralPath $global:AuditBackupFile -Value $global:AuditBackupCsv -Encoding $global:AuditBackupEncoding -WhatIf:$false -Confirm:$false }
            $global:LASTEXITCODE = $global:AuditBackupExit
        }
    }

    AfterAll {
        Remove-Item -LiteralPath 'Function:\auditpol.exe' -ErrorAction Stop
        # Best effort: a variable is absent when the test failed before creating it.
        Remove-Variable -Name AuditCalls, AuditBackupFile, AuditBackupCsv, AuditBackupExit, AuditBackupEncoding -Scope Global -ErrorAction SilentlyContinue
    }

    BeforeEach {
        $global:AuditCalls = [System.Collections.Generic.List[string]]::new()
        $global:AuditBackupFile = $null
        $global:AuditBackupExit = 0
        $global:AuditBackupEncoding = 'utf8NoBOM'
        $global:AuditBackupCsv = @($script:Header, ",System,Process Creation,$script:ProcessCreation,No Auditing,,0")
    }

    It 'reads Setting Value <Value> as success auditing <Expected>, under -ErrorAction <Preference>' -ForEach @(
        @{ Value = '0'; Expected = $false; Preference = 'Stop' }
        @{ Value = '1'; Expected = $true; Preference = 'Stop' }
        @{ Value = '2'; Expected = $false; Preference = 'Continue' }
        @{ Value = '3'; Expected = $true; Preference = 'Continue' }
    ) {
        $global:AuditBackupCsv = @($script:Header, ",System,Process Creation,$script:ProcessCreation,x,,$Value")
        $settings = Get-AuditSuccessSetting -SubcategoryGuid $script:ProcessCreation -ErrorAction $Preference
        $settings[$script:ProcessCreation] | Should -Be $Expected
        $global:AuditCalls[0] | Should -BeLike 'auditpol.exe /backup /file:*'
    }

    It 'goes by the number, not the translated text: "<Text>" with <Value> is <Expected>' -ForEach @(
        @{ Text = 'Erfolg'; Name = 'Prozesserstellung'; Value = '0'; Expected = $false }
        @{ Text = 'Keine Ueberwachung'; Name = 'Prozesserstellung'; Value = '1'; Expected = $true }
        @{ Text = 'No Auditing'; Name = 'Creacion del proceso'; Value = '1'; Expected = $true }
    ) {
        $global:AuditBackupCsv = @($script:Header, ",Sistema,$Name,$script:ProcessCreation,$Text,,$Value")
        (Get-AuditSuccessSetting -SubcategoryGuid $script:ProcessCreation)[$script:ProcessCreation] | Should -Be $Expected
    }

    It 'reads a backup written as <Encoding> with a translated name' -ForEach @(
        @{ Encoding = 'unicode' }
        @{ Encoding = 'latin1' }
        @{ Encoding = 'utf8BOM' }
    ) {
        # A localized auditpol.exe may write the names in another encoding; the GUID and the number are ASCII.
        $global:AuditBackupEncoding = $Encoding
        $global:AuditBackupCsv = @($script:Header, ",Syst$([char]0x00E8)me,Cr$([char]0x00E9)ation du processus,$script:ProcessCreation,Succ$([char]0x00E8)s,,1")
        (Get-AuditSuccessSetting -SubcategoryGuid $script:ProcessCreation)[$script:ProcessCreation] | Should -BeTrue
        Test-Path -LiteralPath $global:AuditBackupFile | Should -BeFalse
    }

    It 'reads a valid backup without the subcategory as auditing off' {
        $global:AuditBackupCsv = @($script:Header, ',System,Process Termination,{0CCE922C-69AE-11D9-BED3-505054503030},Success,,1')
        $settings = Get-AuditSuccessSetting -SubcategoryGuid $script:ProcessCreation
        $settings.ContainsKey($script:ProcessCreation) | Should -BeTrue
        $settings[$script:ProcessCreation] | Should -BeFalse
    }

    It 'leaves the subcategory out when <Case>, under -ErrorAction <Preference>' -ForEach @(
        @{ Case = 'auditpol.exe exits nonzero'; Exit = 5; Csv = 'valid'; Preference = 'Stop' }
        @{ Case = 'auditpol.exe exits nonzero'; Exit = 5; Csv = 'valid'; Preference = 'Continue' }
        @{ Case = 'no backup file is written'; Exit = 0; Csv = $null; Preference = 'Stop' }
        @{ Case = 'no backup file is written'; Exit = 0; Csv = $null; Preference = 'Continue' }
        @{ Case = 'the columns are missing'; Exit = 0; Csv = 'columns'; Preference = 'Stop' }
        @{ Case = 'the backup has only the header'; Exit = 0; Csv = 'header'; Preference = 'Stop' }
        @{ Case = 'the backup is empty'; Exit = 0; Csv = 'empty'; Preference = 'Continue' }
        @{ Case = 'the setting is text'; Exit = 0; Csv = 'Success'; Preference = 'Stop' }
        @{ Case = 'the setting is out of range'; Exit = 0; Csv = '7'; Preference = 'Continue' }
        @{ Case = 'the setting is negative'; Exit = 0; Csv = '-1'; Preference = 'Stop' }
        @{ Case = 'two rows disagree'; Exit = 0; Csv = 'conflict'; Preference = 'Stop' }
    ) {
        $global:AuditBackupExit = $Exit
        # A named case writes that file; any other value is the Setting Value of a single row.
        $global:AuditBackupCsv = switch -Exact ($Csv) {
            $null { $null }
            'valid' { , @($script:Header, ",System,Process Creation,$script:ProcessCreation,Success,,1") }
            'conflict' { , @($script:Header, ",System,Process Creation,$script:ProcessCreation,Success,,1", ",System,Process Creation,$script:ProcessCreation,No Auditing,,0") }
            'columns' { , @('Name,Value', 'Process Creation,1') }
            'header' { , @($script:Header) }
            'empty' { '' }
            default { , @($script:Header, ",System,Process Creation,$script:ProcessCreation,Success,,$Csv") }
        }
        $settings = Get-AuditSuccessSetting -SubcategoryGuid $script:ProcessCreation -ErrorAction $Preference
        $settings.ContainsKey($script:ProcessCreation) | Should -BeFalse
    }

    It 'deletes the temporary backup file when <Case>' -ForEach @(
        @{ Case = 'the read succeeds'; Exit = 0 }
        @{ Case = 'auditpol.exe exits nonzero after writing it'; Exit = 5 }
    ) {
        $global:AuditBackupExit = $Exit
        $null = Get-AuditSuccessSetting -SubcategoryGuid $script:ProcessCreation
        $global:AuditBackupFile | Should -Not -BeNullOrEmpty
        [System.IO.Path]::GetDirectoryName($global:AuditBackupFile) | Should -Be ([System.IO.Path]::GetDirectoryName([System.IO.Path]::GetTempPath() + 'x'))
        Test-Path -LiteralPath $global:AuditBackupFile | Should -BeFalse
    }

    It 'deletes the temporary backup file when it cannot be parsed' {
        Mock Import-Csv { throw 'unreadable' }
        $settings = Get-AuditSuccessSetting -SubcategoryGuid $script:ProcessCreation -ErrorAction Stop
        $settings.Count | Should -Be 0
        Test-Path -LiteralPath $global:AuditBackupFile | Should -BeFalse
    }

    It 'warns, and does not fail, when the temporary backup file cannot be deleted' {
        Mock Remove-Item { throw 'locked' }
        Mock Write-Warning { }
        $settings = Get-AuditSuccessSetting -SubcategoryGuid $script:ProcessCreation -ErrorAction Stop
        $settings[$script:ProcessCreation] | Should -BeFalse
        Should -Invoke Write-Warning -Times 1 -Exactly -ParameterFilter { $Message -like '*could not be deleted*locked*' }
        [System.IO.File]::Delete($global:AuditBackupFile)
    }
}

Describe 'Start-WmiTrace audit state' {
    BeforeAll {
        $script:Log = 'Microsoft-Windows-WMI-Activity/Trace'
        $script:ProcessCreation = '{0CCE922B-69AE-11D9-BED3-505054503030}'
        function global:wevtutil {
            $global:WmiPigCalls.Add('wevtutil ' + ($args -join ' '))
            $global:LASTEXITCODE = 0
        }
        function global:auditpol.exe {
            $global:WmiPigCalls.Add('auditpol.exe ' + ($args -join ' '))
            $global:LASTEXITCODE = 0
        }
    }

    AfterAll {
        Remove-Item -LiteralPath 'Function:\wevtutil', 'Function:\auditpol.exe' -ErrorAction Stop
        # Best effort: the variable is absent when the test failed before creating it.
        Remove-Variable -Name WmiPigCalls -Scope Global -ErrorAction SilentlyContinue
    }

    BeforeEach {
        $global:WmiPigCalls = [System.Collections.Generic.List[string]]::new()
        Mock Get-Item { [pscustomobject]@{ PSPath = 'Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\audit' } }
        Mock New-ItemProperty { }
        Mock Write-Warning { $global:WmiPigCalls.Add("warning: $Message") }
    }

    It 'reads the setting before any trace change' {
        Mock Get-AuditSuccessSetting { $global:WmiPigCalls.Add("read: $SubcategoryGuid"); @{ $script:ProcessCreation = $false } }
        Start-WmiTrace -LogName $script:Log
        $global:WmiPigCalls[0] | Should -Be "read: $script:ProcessCreation"
        $global:WmiPigCalls[1] | Should -BeLike 'wevtutil *'
    }

    It 'leaves auditing that is already on alone, under -ErrorAction <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        Mock Get-AuditSuccessSetting { @{ $script:ProcessCreation = $true } }
        $changed = @{}
        Start-WmiTrace -LogName $script:Log -Changed $changed -ErrorAction $Preference
        @($global:WmiPigCalls | Where-Object { $_ -like 'auditpol.exe*' }) | Should -BeNullOrEmpty
        $changed.ContainsKey('Auditing') | Should -BeFalse
        $changed['TraceLog'] | Should -BeTrue
        Should -Invoke Write-Warning -Times 0 -Exactly
    }

    It 'warns before any trace change and leaves auditing alone when the setting cannot be read, under -ErrorAction <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        Mock Get-AuditSuccessSetting { @{} }
        $changed = @{}
        Start-WmiTrace -LogName $script:Log -Changed $changed -ErrorAction $Preference
        $global:WmiPigCalls[0] | Should -BeLike 'warning: The Process Creation audit setting could not be read*'
        @($global:WmiPigCalls | Where-Object { $_ -like 'auditpol.exe*' }) | Should -BeNullOrEmpty
        $changed.ContainsKey('Auditing') | Should -BeFalse
    }
}

Describe 'Invoke-WmiActivityCapture restores the auditing it found' {
    BeforeAll {
        Register-CommandStub -Name Get-WinEvent -Parameter FilterHashtable -Switch Oldest
        $script:ProcessCreation = '{0CCE922B-69AE-11D9-BED3-505054503030}'
        # A stand-in auditpol.exe with a policy: /backup writes it, /set changes success auditing.
        function global:auditpol.exe {
            $global:AuditCalls.Add('auditpol.exe ' + ($args -join ' '))
            $global:LASTEXITCODE = 0
            if ($args[0] -eq '/backup') {
                if ($global:AuditBackupExit -ne 0) { $global:LASTEXITCODE = $global:AuditBackupExit; return }
                $rows = @('Machine Name,Policy Target,Subcategory,Subcategory GUID,Inclusion Setting,Exclusion Setting,Setting Value')
                foreach ($guid in $global:AuditPolicy.Keys) { $rows += ",System,translated name,$guid,translated text,,$($global:AuditPolicy[$guid])" }
                Set-Content -LiteralPath ($args[1] -replace '^/file:', '') -Value $rows -WhatIf:$false -Confirm:$false
            } elseif ($args[0] -eq '/set') {
                $guid = $args[1] -replace '^/subcategory:', ''
                $global:AuditPolicy[$guid] = if ($args[2] -eq '/success:enable') { $global:AuditPolicy[$guid] -bor 1 } else { $global:AuditPolicy[$guid] -band 2 }
            }
        }
        function global:wevtutil { $global:LASTEXITCODE = 0 }
    }

    AfterAll {
        Remove-CommandStub -Name Get-WinEvent
        Remove-Item -LiteralPath 'Function:\wevtutil', 'Function:\auditpol.exe' -ErrorAction Stop
        # Best effort: a variable is absent when the test failed before creating it.
        Remove-Variable -Name AuditCalls, AuditPolicy, AuditBackupExit -Scope Global -ErrorAction SilentlyContinue
    }

    BeforeEach {
        $global:AuditCalls = [System.Collections.Generic.List[string]]::new()
        $global:AuditBackupExit = 0
        Mock Get-Item { [pscustomobject]@{ PSPath = 'Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\audit' } }
        Mock New-ItemProperty { }
        Mock Start-Sleep { }
        Mock Get-WinEvent { @() }
        Mock Export-WmiUsageReport { }
        Mock Write-Warning { }
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $TestDrive)
        Mock Test-SystemIdentity -ModuleName SupportPath { $false }
    }

    It 'leaves success auditing that was on (<Before>) on, under -ErrorAction <Preference>' -ForEach @(
        @{ Before = 1; Preference = 'Stop' }
        @{ Before = 3; Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference
        $global:AuditPolicy = @{ $script:ProcessCreation = $Before }
        $null = Invoke-WmiActivityCapture -DurationSeconds 1 -Confirm:$false
        $global:AuditPolicy[$script:ProcessCreation] | Should -Be $Before
        @($global:AuditCalls | Where-Object { $_ -like 'auditpol.exe /set*' }) | Should -BeNullOrEmpty
    }

    It 'turns success auditing that was off (<Before>) on for the capture and off again, under -ErrorAction <Preference>' -ForEach @(
        @{ Before = 0; Preference = 'Stop' }
        @{ Before = 2; Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference
        $global:AuditPolicy = @{ $script:ProcessCreation = $Before }
        Mock Start-Sleep { $script:DuringCapture = $global:AuditPolicy[$script:ProcessCreation] }
        $null = Invoke-WmiActivityCapture -DurationSeconds 1 -Confirm:$false
        $script:DuringCapture | Should -Be ($Before -bor 1)
        $global:AuditPolicy[$script:ProcessCreation] | Should -Be $Before
        @($global:AuditCalls | Where-Object { $_ -like 'auditpol.exe /set*' }) | Should -Be @(
            "auditpol.exe /set /subcategory:$script:ProcessCreation /success:enable"
            "auditpol.exe /set /subcategory:$script:ProcessCreation /success:disable"
        )
    }

    It 'changes no auditing when the setting cannot be read, under -ErrorAction <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference
        $global:AuditPolicy = @{ $script:ProcessCreation = 1 }
        $global:AuditBackupExit = 5
        $null = Invoke-WmiActivityCapture -DurationSeconds 1 -Confirm:$false
        @($global:AuditCalls | Where-Object { $_ -like 'auditpol.exe /set*' }) | Should -BeNullOrEmpty
        Should -Invoke Write-Warning -Times 1 -Exactly -ParameterFilter { $Message -like '*Process Creation*could not be read*' }
    }
}

Describe 'Find-WMIPigs.ps1 refusals outside a try' {
    It 'opens no remote run for a refused -OutputPath under SilentlyContinue (<Mode>)' -ForEach @(
        @{ Mode = 'Parameter' }
        @{ Mode = 'Preference' }
    ) {
        # Pester runs each test inside a try, where any throw stops; a console run has no try, so
        # the script runs at the top level of a child process. The stand-ins record what is reached;
        # the valid path shows they are.
        $child = Join-Path -Path $TestDrive -ChildPath 'silent.ps1'
        Set-Content -LiteralPath $child -Value @'
param($ScriptPath, $Mode)
function Import-Module { $global:reached.Add('Import-Module') }
function Invoke-ScriptOnTarget { $global:reached.Add('Invoke-ScriptOnTarget') }
$common = @{ ErrorAction = 'SilentlyContinue' }
if ($Mode -eq 'Preference') { $ErrorActionPreference = 'SilentlyContinue'; $common = @{} }
foreach ($path in 'Reports', '\\server\share', 'D:\Reports') {
    $global:reached = [System.Collections.Generic.List[string]]::new()
    $Error.Clear()
    & $ScriptPath -ComputerName PC01 -OutputPath $path @common
    $message = if ($Error.Count -gt 0) { $Error[0].Exception.Message } else { '' }
    "$($global:reached -join ',')|$message"
}
'@
        $shell = (Get-Process -Id $PID).Path
        $lines = @(& $shell -NoProfile -NonInteractive -File $child -ScriptPath $script:ScriptPath -Mode $Mode 2>$null)
        $lines.Count | Should -Be 3
        $lines[0] | Should -BeLike '|*-OutputPath must be a local full path*'
        $lines[1] | Should -BeLike '|*-OutputPath must be a local full path*'
        $lines[2] | Should -Be 'Import-Module,Invoke-ScriptOnTarget|'
    }
}
