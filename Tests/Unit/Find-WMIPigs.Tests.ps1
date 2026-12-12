Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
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

Describe 'Find-WMIPigs.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:TopLevelCommand = @($ast.EndBlock.Statements |
                Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] } |
                ForEach-Object { $_.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) } |
                ForEach-Object { $_.GetCommandName() })
    }

    It 'starts the trace, waits, then stops it, in that order, before it reads any event' {
        $order = @($script:TopLevelCommand | Where-Object { $_ -in 'Start-WmiTrace', 'Start-Sleep', 'Stop-WmiTrace', 'Get-WinEvent', 'Export-WmiUsageReport' })
        $order | Should -Be @('Start-WmiTrace', 'Start-Sleep', 'Stop-WmiTrace', 'Get-WinEvent', 'Get-WinEvent', 'Export-WmiUsageReport')
    }
}

Describe 'Join-Object' {
    BeforeAll {
        $script:Left = @(
            [pscustomobject]@{ Id = 1; Name = 'one' }
            [pscustomobject]@{ Id = 2; Name = 'two' }
        )
        $script:Right = @(
            [pscustomobject]@{ Id = 2; Name = 'second'; Extra = 'x' }
            [pscustomobject]@{ Id = 3; Name = 'third'; Extra = 'y' }
        )
    }

    It 'keeps every left row and fills the right-hand columns only where an Id matches (AllInLeft)' {
        $result = @(Join-Object -Left $script:Left -Right $script:Right -LeftJoinProperty Id -RightJoinProperty Id -Prefix r_ -Type AllInLeft)
        $result.Count | Should -Be 2
        $one = $result | Where-Object { $_.Id -eq 1 }
        $two = $result | Where-Object { $_.Id -eq 2 }
        $one.r_Name | Should -BeNullOrEmpty
        $two.r_Name | Should -Be 'second'
        $two.r_Extra | Should -Be 'x'
    }

    It 'keeps only rows that match on both sides (OnlyIfInBoth)' {
        $result = @(Join-Object -Left $script:Left -Right $script:Right -LeftJoinProperty Id -RightJoinProperty Id -Prefix r_ -Type OnlyIfInBoth)
        $result.Count | Should -Be 1
        $result[0].Id | Should -Be 2
    }

    It 'keeps unmatched rows from both sides (AllInBoth)' {
        $result = @(Join-Object -Left $script:Left -Right $script:Right -LeftJoinProperty Id -RightJoinProperty Id -Prefix r_ -Type AllInBoth)
        $result.Count | Should -Be 3
    }

    It 'lists left columns first, then the prefixed right columns' {
        $result = @(Join-Object -Left $script:Left -Right $script:Right -LeftJoinProperty Id -RightJoinProperty Id -Prefix sec_)
        $result[0].PSObject.Properties.Name | Should -Be @('Id', 'Name', 'sec_Id', 'sec_Name', 'sec_Extra')
    }

    It 'repeats a left row once per matching right row' {
        $many = @(
            [pscustomobject]@{ Id = 2; Name = 'a' }
            [pscustomobject]@{ Id = 2; Name = 'b' }
        )
        $result = @(Join-Object -Left $script:Left -Right $many -LeftJoinProperty Id -RightJoinProperty Id -Prefix r_ -Type OnlyIfInBoth)
        $result.Count | Should -Be 2
        ($result.r_Name | Sort-Object) | Should -Be @('a', 'b')
    }

    It 'rejects a calculated property that has no name' {
        { Join-Object -Left $script:Left -Right $script:Right -LeftJoinProperty Id -RightJoinProperty Id -LeftProperties @{ Expression = { 1 } } } |
            Should -Throw '*Property is missing a name*'
    }
}

Describe 'ConvertFrom-WmiActivityEvent' {
    BeforeAll {
        $script:Query = 'Start IWbemServices::ExecQuery - root\cimv2 : SELECT * FROM Win32_Process'
    }

    It 'reads the client process, operation, namespace and query of an ExecQuery event' {
        Mock Get-Process { throw 'gone' }
        $result = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 1234 -Operation $script:Query)
        $result.ProcessID | Should -BeExactly '1234'
        $result.Operation | Should -BeExactly $script:Query
        $result.Namespace | Should -BeExactly 'root\cimv2'
        $result.Query | Should -BeExactly 'SELECT * FROM Win32_Process'
    }

    It 'leaves namespace and query empty for an operation that is not ExecQuery' {
        Mock Get-Process { throw 'gone' }
        $result = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 7 -Operation 'Start IWbemServices::OpenNamespace - root\cimv2')
        $result.Operation | Should -Be 'Start IWbemServices::OpenNamespace - root\cimv2'
        $result.Namespace | Should -BeNullOrEmpty
        $result.Query | Should -BeNullOrEmpty
    }

    # The XML attributes are strings; "10000" + "15000" must be added, not joined into 1000015000.
    It 'adds kernel and user time to the start time as ticks and reports the elapsed milliseconds' {
        Mock Get-Process { throw 'gone' }
        # 25,000 ticks = 2.5 ms
        $result = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 7 -Operation $script:Query -KernelTime 10000 -UserTime 15000)
        $result.OperationElapsedTime | Should -Be 2.5
        ($result.OperationStopTime - $result.OperationStartTime).Ticks | Should -Be 25000
        $result.OperationStartTime | Should -Be ([datetime]'2026-12-11T10:00:00.0000000Z')
    }

    It 'names the process by the file name of its path' {
        $exe = Join-Path -Path $TestDrive -ChildPath 'wmiclient.exe'
        Set-Content -LiteralPath $exe -Value 'x'
        Mock Get-Process { [pscustomobject]@{ Path = $exe } } -ParameterFilter { $Id -eq '4321' }
        $result = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 4321 -Operation $script:Query)
        $result.ProcessName | Should -BeExactly 'wmiclient.exe'
        Should -Invoke Get-Process -Times 1 -Exactly -ParameterFilter { $Id -eq '4321' }
    }

    It 'leaves the process name empty when the process has already exited' {
        Mock Get-Process { throw 'Cannot find a process with the process identifier 4321.' }
        $result = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 4321 -Operation $script:Query)
        $result.ProcessName | Should -BeNullOrEmpty
    }

    It 'outputs one record with the eight documented properties' {
        Mock Get-Process { throw 'gone' }
        $result = @(ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 1 -Operation $script:Query))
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

    It 'matches the WMI record on ProcessID, so a decimal client process ID joins to a hex NewProcessId' {
        Mock Get-Process { throw 'gone' }
        $wmi = ConvertFrom-WmiActivityEvent -Entry (New-WmiEventStub -ClientProcessId 1234 -Operation 'Start IWbemServices::ExecQuery - root\cimv2 : SELECT 1')
        $sec = ConvertFrom-ProcessAuditEvent -AuditEvent (New-AuditEventStub -Data @{ NewProcessId = '0x4d2'; NewProcessName = 'C:\Missing\a.exe'; CommandLine = 'a.exe' })
        $joined = @(Join-Object -Left @($wmi) -Right @($sec) -LeftJoinProperty ProcessID -RightJoinProperty ProcessID -Prefix sec_ -Type AllInLeft)
        $joined.Count | Should -Be 1
        $joined[0].sec_CommandLine | Should -BeExactly 'a.exe'
    }
}

Describe 'ConvertTo-WmiUsageRow' {
    BeforeAll {
        $script:Start = [datetime]'2026-12-11T10:00:00'
        $script:Stop = [datetime]'2026-12-11T10:00:01'
        function New-Joined {
            param ($SecName, $SecTime)
            [pscustomobject]@{
                ProcessID = '10'; ProcessName = 'wmi.exe'; OperationStartTime = $script:Start; OperationStopTime = $script:Stop
                OperationElapsedTime = 1000.0; Operation = 'op'; Namespace = 'root\cimv2'; Query = 'SELECT 1'
                sec_TimeCreated = $SecTime; sec_ProcessName = $SecName; sec_ParentProcessName = 'parent.exe'; sec_CommandLine = 'cmd /c x'
            }
        }
    }

    It 'outputs the eleven report columns in order' {
        $row = ConvertTo-WmiUsageRow -CombinedObject (New-Joined -SecName 'sec.exe' -SecTime '12/11/2026 10:00 AM')
        $row.PSObject.Properties.Name | Should -Be @(
            'Time Created', 'Process ID', 'Process Name', 'Operation', 'WMI Namespace', 'WMI Query',
            'WMI Operation Start Time', 'WMI Operation Stop Time', 'WMI Operation Elapsed Time (ms)', 'Command Line', 'Parent Process Name')
    }

    It 'fills the columns from the joined record' {
        $row = ConvertTo-WmiUsageRow -CombinedObject (New-Joined -SecName 'sec.exe' -SecTime '12/11/2026 10:00 AM')
        $row.'Time Created' | Should -Be '12/11/2026 10:00 AM'
        $row.'Process ID' | Should -Be '10'
        $row.'WMI Namespace' | Should -Be 'root\cimv2'
        $row.'WMI Query' | Should -Be 'SELECT 1'
        $row.'WMI Operation Elapsed Time (ms)' | Should -Be 1000
        $row.'Command Line' | Should -Be 'cmd /c x'
        $row.'Parent Process Name' | Should -Be 'parent.exe'
    }

    It 'prefers the Security log process name and falls back to the Get-Process name' {
        (ConvertTo-WmiUsageRow -CombinedObject (New-Joined -SecName 'sec.exe' -SecTime 'x')).'Process Name' | Should -Be 'sec.exe'
        (ConvertTo-WmiUsageRow -CombinedObject (New-Joined -SecName '' -SecTime 'x')).'Process Name' | Should -Be 'wmi.exe'
    }

    It 'keeps a WMI operation that has no Security match, with empty Security columns' {
        $row = ConvertTo-WmiUsageRow -CombinedObject (New-Joined -SecName $null -SecTime $null)
        $row.'Process Name' | Should -Be 'wmi.exe'
        $row.'Time Created' | Should -BeNullOrEmpty
        $row.Operation | Should -Be 'op'
    }

    It 'outputs nothing for an empty join' {
        @(ConvertTo-WmiUsageRow -CombinedObject @()) | Should -BeNullOrEmpty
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
        Mock Export-Csv { $script:CsvPath = $Path; $script:CsvRows.Add($InputObject) }
        Mock Out-File { $script:JsonPath = $FilePath; $script:JsonText = $InputObject }
        $script:Joined = @(
            [pscustomobject]@{ ProcessID = '10'; ProcessName = 'a.exe'; OperationStartTime = [datetime]'2026-12-11T10:00:00'; OperationStopTime = [datetime]'2026-12-11T10:00:01'; OperationElapsedTime = 1000.0; Operation = 'op1'; Namespace = 'ns'; Query = 'q1'; sec_TimeCreated = 't1'; sec_ProcessName = ''; sec_ParentProcessName = 'p1'; sec_CommandLine = 'c1' }
            [pscustomobject]@{ ProcessID = '11'; ProcessName = 'b.exe'; OperationStartTime = [datetime]'2026-12-11T10:00:00'; OperationStopTime = [datetime]'2026-12-11T10:00:02'; OperationElapsedTime = 2000.0; Operation = 'op2'; Namespace = 'ns'; Query = 'q2'; sec_TimeCreated = 't2'; sec_ProcessName = ''; sec_ParentProcessName = 'p2'; sec_CommandLine = 'c2' }
        )
    }

    It 'names the CSV and JSON files alike, with underscores in place of the spaces' {
        Export-WmiUsageReport -CombinedObject $script:Joined -LogStartTime '2026-12-11_10-15' 3> $null
        $script:CsvPath | Should -BeExactly 'C:\DesktopSupportTools\WMIUsage-PC01_2026-12-11_10-15.csv'
        $script:JsonPath | Should -BeExactly 'C:\DesktopSupportTools\WMIUsage-PC01_2026-12-11_10-15.json'
    }

    It 'writes the CSV without type information, forced over an existing file' {
        Export-WmiUsageReport -CombinedObject $script:Joined -LogStartTime '2026-12-11_10-15' 3> $null
        Should -Invoke Export-Csv -ParameterFilter { $NoTypeInformation -and $Force }
    }

    It 'writes one CSV row per joined record, with the report columns' {
        Export-WmiUsageReport -CombinedObject $script:Joined -LogStartTime '2026-12-11_10-15' 3> $null
        $script:CsvRows.Count | Should -Be 2
        $script:CsvRows[0].'Process Name' | Should -Be 'a.exe'
        $script:CsvRows[1].Operation | Should -Be 'op2'
    }

    It 'writes the same rows to the JSON file' {
        Export-WmiUsageReport -CombinedObject $script:Joined -LogStartTime '2026-12-11_10-15' 3> $null
        $json = @($script:JsonText | ConvertFrom-Json)
        $json.Count | Should -Be 2
        $json[0].'WMI Query' | Should -Be 'q1'
        $json[1].'Command Line' | Should -Be 'c2'
    }

    It 'does not touch the pipeline' {
        @(Export-WmiUsageReport -CombinedObject $script:Joined -LogStartTime '2026-12-11_10-15' 3> $null) | Should -BeNullOrEmpty
    }
}

Describe 'Start-WmiTrace and Stop-WmiTrace' {
    BeforeAll {
        $script:Log = 'Microsoft-Windows-WMI-Activity/Trace'
        # Functions shadow the native tools during command lookup, so neither ever runs.
        function global:wevtutil {
            $global:WmiPigCalls.Add(('wevtutil ' + ($args -join ' ') + ' | input=' + (@($input) -join ',')))
        }
        function global:auditpol.exe {
            $global:WmiPigCalls.Add('auditpol.exe ' + ($args -join ' '))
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

    It 'Start-WmiTrace enables success auditing for process creation and termination' {
        Start-WmiTrace -LogName $script:Log
        $global:WmiPigCalls | Should -Contain 'auditpol.exe /set /subcategory:process creation /success:enable'
        $global:WmiPigCalls | Should -Contain 'auditpol.exe /set /subcategory:process termination /success:enable'
        $global:WmiPigCalls.Count | Should -Be 4
    }

    It 'Stop-WmiTrace disables the log and success auditing for both subcategories, and nothing else' {
        Stop-WmiTrace -LogName $script:Log
        @($global:WmiPigCalls) | Should -Be @(
            "wevtutil set-log $script:Log /enabled:false | input="
            'auditpol.exe /set /subcategory:process creation /success:disable'
            'auditpol.exe /set /subcategory:process termination /success:disable'
        )
        Should -Invoke New-ItemProperty -Times 0 -Exactly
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
}
