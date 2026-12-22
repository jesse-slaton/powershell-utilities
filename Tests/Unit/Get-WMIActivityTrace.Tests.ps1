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

    # Writes "no events" the way the real Get-WinEvent does: a non-terminating error that
    # follows the -ErrorAction the command received.
    function Write-NoEventsError {
        param ([hashtable]$Bound)
        $record = [System.Management.Automation.ErrorRecord]::new(
            [Exception]::new('No events were found that match the specified selection criteria.'),
            'NoMatchingEventsFound,Microsoft.PowerShell.Commands.GetWinEventCommand',
            [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null)
        $action = if ($Bound.ContainsKey('ErrorAction')) { $Bound['ErrorAction'] } else { $ErrorActionPreference }
        Write-Error -ErrorRecord $record -ErrorAction $action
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
        # Functions shadow the native tools during command lookup, so neither ever runs. They set
        # $LASTEXITCODE as the real tools do; $global:WmiTraceExit maps a call to a failing code,
        # or to 'throw' for a command that cannot run at all.
        function global:wevtutil {
            $call = 'wevtutil ' + ($args -join ' ')
            $global:WmiTraceCalls.Add(($call + ' | input=' + (@($input) -join ',')))
            if ($global:WmiTraceExit[$call] -eq 'throw') { throw "$call threw" }
            $global:LASTEXITCODE = if ($global:WmiTraceExit.ContainsKey($call)) { $global:WmiTraceExit[$call] } else { 0 }
            'wevtutil output'
        }
        function global:auditpol.exe {
            $call = 'auditpol.exe ' + ($args -join ' ')
            $global:WmiTraceCalls.Add($call)
            if ($global:WmiTraceExit[$call] -eq 'throw') { throw "$call threw" }
            $global:LASTEXITCODE = if ($global:WmiTraceExit.ContainsKey($call)) { $global:WmiTraceExit[$call] } else { 0 }
            'auditpol output'
        }
    }

    AfterAll {
        Remove-Item -LiteralPath 'Function:\wevtutil', 'Function:\auditpol.exe' -ErrorAction Stop
        # Best effort: the variable is absent when the test failed before creating it.
        Remove-Variable -Name WmiTraceCalls, WmiTraceExit -Scope Global -ErrorAction SilentlyContinue
    }

    BeforeEach {
        $global:WmiTraceCalls = [System.Collections.Generic.List[string]]::new()
        $global:WmiTraceExit = @{}
        Mock Install-PSResource { }
        Mock Add-Type { }
        Mock Get-Item { [pscustomobject]@{ PSPath = 'Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\audit' } }
        Mock New-ItemProperty { [pscustomobject]@{ PSPath = 'Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\audit\processcreationincludecmdline_enabled' } }
        Mock Get-Process { [pscustomobject]@{ PriorityClass = 'Idle' } }
        # Both subcategories start off; the tests of the read itself are further down.
        Mock Get-AuditSuccessSetting { @{ '{0CCE922B-69AE-11D9-BED3-505054503030}' = $false; '{0CCE922C-69AE-11D9-BED3-505054503030}' = $false } }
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
        $global:WmiTraceCalls | Should -Contain 'auditpol.exe /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030} /success:enable'
        $global:WmiTraceCalls | Should -Contain 'auditpol.exe /set /subcategory:{0CCE922C-69AE-11D9-BED3-505054503030} /success:enable'
    }

    It 'Disable-WmiActivityTrace disables the log and auditing' {
        Disable-WmiActivityTrace -LogName $script:Log
        @($global:WmiTraceCalls) | Should -Be @(
            "wevtutil set-log $script:Log /enabled:false | input="
            'auditpol.exe /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030} /success:disable'
            'auditpol.exe /set /subcategory:{0CCE922C-69AE-11D9-BED3-505054503030} /success:disable'
        )
        Should -Invoke New-ItemProperty -Times 0 -Exactly
    }

    It 'Enable-WmiActivityTrace outputs nothing' {
        @(Enable-WmiActivityTrace -LogName $script:Log) | Should -BeNullOrEmpty
    }

    It 'Disable-WmiActivityTrace outputs nothing' {
        @(Disable-WmiActivityTrace -LogName $script:Log) | Should -BeNullOrEmpty
    }

    It 'Enable-WmiActivityTrace -SkipJoinObjectInstall installs nothing, even without Install-PSResource' {
        Mock Get-Command { } -ParameterFilter { $Name -eq 'Install-PSResource' }
        Enable-WmiActivityTrace -LogName $script:Log -SkipJoinObjectInstall
        Should -Invoke Install-PSResource -Times 0 -Exactly
        $global:WmiTraceCalls | Should -Contain 'auditpol.exe /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030} /success:enable'
    }

    It 'Enable-WmiActivityTrace records the trace log and auditing changes it made' {
        $changed = @{}
        Enable-WmiActivityTrace -LogName $script:Log -Changed $changed
        $changed['TraceLog'] | Should -BeTrue
        $changed['ProcessCreation'] | Should -BeTrue
        $changed['ProcessTermination'] | Should -BeTrue
    }

    It 'Enable-WmiActivityTrace does not record auditing when the registry step fails before auditing is turned on' {
        Mock Get-Item { throw 'no audit key' }
        $changed = @{}
        { Enable-WmiActivityTrace -LogName $script:Log -Changed $changed } | Should -Throw '*no audit key*'
        $changed['TraceLog'] | Should -BeTrue
        $changed.ContainsKey('ProcessCreation') | Should -BeFalse
        $changed.ContainsKey('ProcessTermination') | Should -BeFalse
        @($global:WmiTraceCalls | Where-Object { $_ -like 'auditpol.exe*' }) | Should -BeNullOrEmpty
    }

    It 'Disable-WmiActivityTrace -Undo <Undo> runs only <Expected>' -ForEach @(
        @{ Undo = 'TraceLog'; Expected = 'wevtutil'; Count = 1 }
        @{ Undo = 'ProcessCreation'; Expected = 'auditpol.exe /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030}'; Count = 1 }
        @{ Undo = 'ProcessTermination'; Expected = 'auditpol.exe /set /subcategory:{0CCE922C-69AE-11D9-BED3-505054503030}'; Count = 1 }
        @{ Undo = 'ProcessCreation', 'ProcessTermination'; Expected = 'auditpol.exe'; Count = 2 }
    ) {
        Disable-WmiActivityTrace -LogName $script:Log -Undo $Undo
        @($global:WmiTraceCalls).Count | Should -Be $Count
        @($global:WmiTraceCalls | Where-Object { $_ -notlike "$Expected *" }) | Should -BeNullOrEmpty
    }

    It 'Disable-WmiActivityTrace still turns off both auditing subcategories when <Failing> fails under -ErrorAction Stop' -ForEach @(
        @{ Failing = 'the trace-log command'; Call = 'wevtutil set-log Microsoft-Windows-WMI-Activity/Trace /enabled:false'; Pattern = '*wevtutil set-log failed (5)*' }
        @{ Failing = 'process creation auditing'; Call = 'auditpol.exe /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030} /success:disable'; Pattern = '*auditpol.exe failed (5)*' }
    ) {
        $global:WmiTraceExit[$Call] = 5
        { Disable-WmiActivityTrace -LogName $script:Log -ErrorAction Stop } | Should -Throw $Pattern
        $global:WmiTraceCalls | Should -Contain 'auditpol.exe /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030} /success:disable'
        $global:WmiTraceCalls | Should -Contain 'auditpol.exe /set /subcategory:{0CCE922C-69AE-11D9-BED3-505054503030} /success:disable'
    }

    It '<Function> writes a non-terminating error naming the command when it exits nonzero' -ForEach @(
        @{ Function = 'Enable-WmiActivityTrace'; Call = 'wevtutil set-log Microsoft-Windows-WMI-Activity/Trace /enabled:false'; Pattern = '*wevtutil set-log failed (5)*' }
        @{ Function = 'Enable-WmiActivityTrace'; Call = 'auditpol.exe /set /subcategory:{0CCE922C-69AE-11D9-BED3-505054503030} /success:enable'; Pattern = '*auditpol.exe failed (5)*' }
        @{ Function = 'Enable-WmiActivityTrace'; Call = 'wevtutil set-log Microsoft-Windows-WMI-Activity/Trace /enabled:true /quiet:true'; Pattern = '*wevtutil set-log failed (5)*' }
        @{ Function = 'Disable-WmiActivityTrace'; Call = 'auditpol.exe /set /subcategory:{0CCE922C-69AE-11D9-BED3-505054503030} /success:disable'; Pattern = '*auditpol.exe failed (5)*' }
    ) {
        $global:WmiTraceExit[$Call] = 5
        # The errors are read from -ErrorVariable, so they are kept off the console.
        $errors = @(& $Function -LogName $script:Log -ErrorAction SilentlyContinue -ErrorVariable failures; $failures)
        @($errors | Where-Object { "$_" -like $Pattern }).Count | Should -Be 1
    }

    It 'Enable-WmiActivityTrace records no change when its first trace-log command fails under -ErrorAction Stop' {
        $global:WmiTraceExit["wevtutil set-log $script:Log /enabled:false"] = 5
        $changed = @{}
        { Enable-WmiActivityTrace -LogName $script:Log -Changed $changed -ErrorAction Stop } | Should -Throw '*wevtutil set-log failed (5)*'
        $changed.ContainsKey('TraceLog') | Should -BeFalse
        $global:WmiTraceCalls.Count | Should -Be 1
    }

    It 'Disable-WmiActivityTrace still turns off both auditing subcategories when <Failing> throws' -ForEach @(
        @{ Failing = 'the trace-log command'; Call = 'wevtutil set-log Microsoft-Windows-WMI-Activity/Trace /enabled:false' }
        @{ Failing = 'process creation auditing'; Call = 'auditpol.exe /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030} /success:disable' }
    ) {
        $global:WmiTraceExit[$Call] = 'throw'
        { Disable-WmiActivityTrace -LogName $script:Log -ErrorAction Stop } | Should -Throw '*threw*'
        $global:WmiTraceCalls | Should -Contain 'auditpol.exe /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030} /success:disable'
        $global:WmiTraceCalls | Should -Contain 'auditpol.exe /set /subcategory:{0CCE922C-69AE-11D9-BED3-505054503030} /success:disable'
    }

    It 'Disable-WmiActivityTrace reports a nonzero exit and a thrown <Subcategory> command together, under -ErrorAction <Preference>' -ForEach @(
        @{ Preference = 'Stop'; Subcategory = '{0CCE922B-69AE-11D9-BED3-505054503030}' }
        @{ Preference = 'Continue'; Subcategory = '{0CCE922B-69AE-11D9-BED3-505054503030}' }
        @{ Preference = 'Stop'; Subcategory = '{0CCE922C-69AE-11D9-BED3-505054503030}' }
        @{ Preference = 'Continue'; Subcategory = '{0CCE922C-69AE-11D9-BED3-505054503030}' }
    ) {
        $global:WmiTraceExit["wevtutil set-log $script:Log /enabled:false"] = 5
        $global:WmiTraceExit["auditpol.exe /set /subcategory:$Subcategory /success:disable"] = 'throw'
        $caught = $null
        # The failures are read from -ErrorVariable, so they are kept off the console.
        try { Disable-WmiActivityTrace -LogName $script:Log -ErrorAction $Preference -ErrorVariable failures 2>$null } catch { $caught = $_ }
        if ($Preference -eq 'Stop') { "$caught" | Should -BeLike '*auditpol.exe failed*threw*' } else { $caught | Should -BeNullOrEmpty }
        @($failures | Where-Object { "$_" -like '*wevtutil set-log failed (5)*' }).Count | Should -Be 1
        @($failures | Where-Object { "$_" -like '*auditpol.exe failed*threw*' }).Count | Should -BeGreaterThan 0
        @($global:WmiTraceCalls).Count | Should -Be 3
    }

    It 'Disable-WmiActivityTrace reports both auditing failures under -ErrorAction Stop, the last one stopping it' {
        $global:WmiTraceExit['auditpol.exe /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030} /success:disable'] = 5
        $global:WmiTraceExit['auditpol.exe /set /subcategory:{0CCE922C-69AE-11D9-BED3-505054503030} /success:disable'] = 6
        $caught = $null
        # The earlier failure is read from -ErrorVariable, so it is kept off the console.
        try { Disable-WmiActivityTrace -LogName $script:Log -ErrorAction Stop -ErrorVariable failures 2>$null } catch { $caught = $_ }
        "$caught" | Should -BeLike '*auditpol.exe failed (6)*'
        @($failures | Where-Object { "$_" -like '*auditpol.exe failed (5)*' }).Count | Should -Be 1
    }

    It 'keeps the native tool output off the pipeline, through Write-Verbose' {
        $verbose = @(Enable-WmiActivityTrace -LogName $script:Log -Verbose 4>&1)
        ($verbose -join ' ') | Should -Match 'wevtutil: wevtutil output'
        ($verbose -join ' ') | Should -Match 'auditpol.exe: auditpol output'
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
        Mock Enable-WmiActivityTrace { $script:Order.Add('enable'); $Changed['TraceLog'] = $true; $Changed['ProcessCreation'] = $true; $Changed['ProcessTermination'] = $true }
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

    It 'runs Disable-WmiActivityTrace once when the wait throws' {
        Mock Start-Sleep { throw 'interrupted' }
        { Invoke-WmiActivityTrace } | Should -Throw '*interrupted*'
        Should -Invoke Disable-WmiActivityTrace -Times 1 -Exactly -ParameterFilter { (@($Undo) | Sort-Object) -join ',' -eq 'ProcessCreation,ProcessTermination,TraceLog' }
    }

    It 'undoes only the trace log when Enable-WmiActivityTrace fails before it turns on auditing' {
        Mock Enable-WmiActivityTrace { $Changed['TraceLog'] = $true; throw 'enable failed' }
        { Invoke-WmiActivityTrace } | Should -Throw '*enable failed*'
        Should -Invoke Disable-WmiActivityTrace -Times 1 -Exactly -ParameterFilter { @($Undo) -join ',' -eq 'TraceLog' }
    }

    It 'runs no cleanup when Enable-WmiActivityTrace fails before it changes anything' {
        Mock Enable-WmiActivityTrace { throw 'install failed' }
        { Invoke-WmiActivityTrace } | Should -Throw '*install failed*'
        Should -Invoke Disable-WmiActivityTrace -Times 0 -Exactly
    }

    It 'installs Join-Object in a local run' {
        Invoke-WmiActivityTrace | Out-Null
        Should -Invoke Enable-WmiActivityTrace -Times 1 -Exactly -ParameterFilter { -not $SkipJoinObjectInstall }
    }

    It 'warns and outputs nothing for an empty capture under -ErrorAction <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        Mock Get-WinEvent { Write-NoEventsError -Bound $PesterBoundParameters }
        # The warning is read from -WarningVariable, so it is kept off the console. The error
        # stream is merged in: -ErrorVariable would also hold errors the function catches itself.
        $output = @(Invoke-WmiActivityTrace -ErrorAction $Preference -WarningVariable warnings -WarningAction SilentlyContinue 2>&1)
        $output | Should -BeNullOrEmpty
        ($warnings -join ' ') | Should -Match 'No WMI activity'
        Should -Invoke Join-Object -Times 0 -Exactly
        Should -Invoke Disable-WmiActivityTrace -Times 1 -Exactly
    }

    It 'reports the records when the Security log has no matching events, under -ErrorAction <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        Mock Get-WinEvent { Write-NoEventsError -Bound $PesterBoundParameters } -ParameterFilter { @($FilterHashtable)[0]['Logname'] -eq 'Security' }
        # The error stream is merged in, so an error written there would show in the output.
        $output = @(Invoke-WmiActivityTrace -ErrorAction $Preference 2>&1)
        @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] }) | Should -BeNullOrEmpty
        $output.Count | Should -Be 2
    }

    It 'keeps the error that ended the run when the cleanup also fails under -ErrorAction Stop' {
        Mock Start-Sleep { throw 'interrupted' }
        Mock Disable-WmiActivityTrace { Write-Error 'cleanup failed' -ErrorAction $PesterBoundParameters['ErrorAction'] }
        $caught = $null
        # The cleanup failure is read from -ErrorVariable, so it is kept off the console.
        try { Invoke-WmiActivityTrace -ErrorAction Stop -ErrorVariable failures 2>$null } catch { $caught = $_ }
        "$caught" | Should -BeLike '*interrupted*'
        @($failures | Where-Object { "$_" -like '*cleanup failed*' }).Count | Should -Be 1
    }

    It 'keeps the error that ended the run when the cleanup throws, under -ErrorAction <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        Mock Start-Sleep { throw 'interrupted' }
        Mock Disable-WmiActivityTrace { throw 'cleanup threw' }
        $caught = $null
        # The cleanup failure is read from -ErrorVariable, so it is kept off the console.
        try { Invoke-WmiActivityTrace -ErrorAction $Preference -ErrorVariable failures 2>$null } catch { $caught = $_ }
        "$caught" | Should -BeLike '*interrupted*'
        @($failures | Where-Object { "$_" -like '*cleanup threw*' }).Count | Should -BeGreaterThan 0
    }

    It 'stops on a cleanup exception after a full capture under -ErrorAction Stop' {
        Mock Disable-WmiActivityTrace { throw 'cleanup threw' }
        { Invoke-WmiActivityTrace -ErrorAction Stop } | Should -Throw '*cleanup threw*'
    }

    It 'keeps the local behavior in a job or remote session that sets $PSSenderInfo' {
        $PSSenderInfo = 'a job'
        Mock Test-JoinObjectAvailable { $false }
        $result = @(Invoke-WmiActivityTrace)
        Should -Invoke Enable-WmiActivityTrace -Times 1 -Exactly -ParameterFilter { -not $SkipJoinObjectInstall }
        $result.Count | Should -Be 2
        $result | ForEach-Object { $_ | Should -BeOfType [Microsoft.PowerShell.Commands.GroupInfo] }
    }

    It 'surfaces a real Get-WinEvent error' {
        Mock Get-WinEvent { throw 'log read failed' }
        { Invoke-WmiActivityTrace } | Should -Throw '*log read failed*'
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
        @{ Answer = 'Y'; Expected = 'install,auditread,log,log,registry,audit,audit,sleep,log,audit,audit,read,read,join' }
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
function wevtutil { Write-Host 'CALL:log'; $global:LASTEXITCODE = 0 }
function auditpol.exe { Write-Host 'CALL:audit'; $global:LASTEXITCODE = 0 }
function Get-AuditSuccessSetting { Write-Host 'CALL:auditread'; @{ '{0CCE922B-69AE-11D9-BED3-505054503030}' = $false; '{0CCE922C-69AE-11D9-BED3-505054503030}' = $false } }
function Start-Sleep { Write-Host 'CALL:sleep' }
# One event, so the run reaches the join; an empty capture stops before it.
function Get-WinEvent {
    Write-Host 'CALL:read'
    [pscustomobject]@{ TimeCreated = Get-Date } | Add-Member -MemberType ScriptMethod -Name ToXml -PassThru -Value {
        '<Event><System><TimeCreated SystemTime="2026-12-11T10:00:00Z"/><Execution ProcessID="4" ThreadID="8"/></System><UserData><Operation_New><ClientProcessId>1</ClientProcessId><Operation>op</Operation></Operation_New></UserData></Event>'
    }
}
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

Describe 'Invoke-WmiActivityTrace on a remote target' {
    BeforeAll {
        $script:Query = 'Start IWbemServices::ExecQuery - root\cimv2 : SELECT * FROM Win32_Process'
    }

    BeforeEach {
        Mock Get-Process { [pscustomobject]@{ Name = 'a.exe'; Id = 1; Path = 'C:\missing\a.exe' } }
        Mock Enable-WmiActivityTrace { $Changed['TraceLog'] = $true; $Changed['ProcessCreation'] = $true; $Changed['ProcessTermination'] = $true }
        Mock Disable-WmiActivityTrace { }
        Mock Start-Sleep { }
        Mock Get-WinEvent {
            # The real cmdlet binds -FilterHashtable as [hashtable[]], the stub as one hashtable.
            if (@($FilterHashtable)[0]['Logname'] -eq 'Security') { return }
            New-WmiEventStub -ClientProcessId 1 -Operation $script:Query
            New-WmiEventStub -ClientProcessId 1 -Operation $script:Query
        }
        Mock Join-Object { $Left }
        Mock Test-JoinObjectAvailable { $true }
    }

    It 'refuses before any change when Join-Object is missing, under -ErrorAction <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'SilentlyContinue' }
    ) {
        Mock Test-JoinObjectAvailable { $false }
        $caught = $null
        try { $null = Invoke-WmiActivityTrace -OnTarget -ErrorAction $Preference } catch { $caught = $_ }
        "$caught" | Should -BeLike '*Join-Object is not available*Install-PSResource -Name Join-Object*#323*'
        $caught.FullyQualifiedErrorId | Should -BeLike 'JoinObjectNotAvailable*'
        Should -Invoke Get-Process -Times 0 -Exactly
        Should -Invoke Enable-WmiActivityTrace -Times 0 -Exactly
        Should -Invoke Disable-WmiActivityTrace -Times 0 -Exactly
        Should -Invoke Start-Sleep -Times 0 -Exactly
    }

    It 'does not install Join-Object and outputs the records ungrouped' {
        $output = @(Invoke-WmiActivityTrace -OnTarget)
        Should -Invoke Enable-WmiActivityTrace -Times 1 -Exactly -ParameterFilter { $SkipJoinObjectInstall }
        $output.Count | Should -Be 2
        $output | ForEach-Object { $_ | Should -Not -BeOfType [Microsoft.PowerShell.Commands.GroupInfo] }
        $output[0].Operation | Should -Be $script:Query
    }

    It 'changes nothing and checks nothing under -WhatIf' {
        Mock Test-JoinObjectAvailable { $false }
        Invoke-WmiActivityTrace -OnTarget -WhatIf *> $null
        Should -Invoke Test-JoinObjectAvailable -Times 0 -Exactly
        Should -Invoke Enable-WmiActivityTrace -Times 0 -Exactly
    }
}

Describe 'Test-JoinObjectAvailable' {
    # Get-Command is mocked, so the result does not depend on whether a real Join-Object is installed.
    It 'is <Expected> when Get-Command finds <Case>' -ForEach @(
        @{ Case = 'the gallery Join-Object'; Parameters = @('Left', 'Right', 'LeftJoinProperty'); Expected = $true }
        @{ Case = 'no Join-Object'; Parameters = $null; Expected = $false }
        @{ Case = 'another module''s Join-Object without -LeftJoinProperty'; Parameters = @('Left', 'Right', 'On', 'Equals'); Expected = $false }
    ) {
        $found = $Parameters
        Mock Get-Command {
            if ($null -ne $found) {
                $table = @{}
                foreach ($name in $found) { $table[$name] = $null }
                [pscustomobject]@{ Name = 'Join-Object'; Parameters = $table }
            }
        } -ParameterFilter { $Name -eq 'Join-Object' }
        Test-JoinObjectAvailable | Should -Be $Expected
        Should -Invoke Get-Command -Times 1 -Exactly -ParameterFilter { $Name -eq 'Join-Object' }
    }
}

Describe 'Get-WMIActivityTrace.ps1' {
    BeforeEach {
        # Unqualified on purpose: in a mock called from the script under test, $script: is
        # that script's scope, not this file's.
        $query = 'Start IWbemServices::ExecQuery - root\cimv2 : SELECT * FROM Win32_Process'
        $openNamespace = 'Start IWbemServices::OpenNamespace - root\cimv2'
        Mock Import-Module { }
        Mock Get-Process { [pscustomobject]@{ Name = 'a.exe'; Id = 7; Path = 'C:\missing\a.exe' } }
        Mock Enable-WmiActivityTrace { $Changed['TraceLog'] = $true; $Changed['ProcessCreation'] = $true; $Changed['ProcessTermination'] = $true }
        Mock Disable-WmiActivityTrace { }
        Mock Start-Sleep { }
        Mock Get-WinEvent {
            if (@($FilterHashtable)[0]['Logname'] -eq 'Security') { return }
            New-WmiEventStub -ClientProcessId 7 -Operation $query
            New-WmiEventStub -ClientProcessId 8 -Operation $query
            New-WmiEventStub -ClientProcessId 9 -Operation $openNamespace
        }
        Mock Join-Object { $Left }
        Mock Test-JoinObjectAvailable { $true }
        $sent = [System.Collections.Generic.List[hashtable]]::new()
        # Stands in for the helper: runs the sent text as a target would, then sends the output
        # back through the remoting serializer at its default depth (1) with PSComputerName.
        function Invoke-ScriptOnTarget {
            param($ScriptBlock, $ArgumentList, $Module, $BoundParameters)
            $sent.Add(@{ ScriptBlock = $ScriptBlock; Module = $Module; BoundParameters = $BoundParameters; Arguments = $ArgumentList })
            $PSSenderInfo = 'a remote session'
            foreach ($target in $targets) {
                $output = @(& $ScriptBlock $ArgumentList)
                $xml = [System.Management.Automation.PSSerializer]::Serialize($output, 1)
                foreach ($item in [System.Management.Automation.PSSerializer]::Deserialize($xml)) {
                    $item | Add-Member -NotePropertyName PSComputerName -NotePropertyValue $target -PassThru
                }
            }
        }
        $targets = @('PC01')
    }

    It 'calls the trace with -OnTarget in the sent text, not in the arguments' {
        $null = & $script:ScriptPath -ComputerName 'PC01'
        "$($sent[0].ScriptBlock.Ast.EndBlock.Statements[-1])" | Should -BeExactly 'Invoke-WmiActivityTrace @Arguments -OnTarget'
        $sent[0].Arguments.ContainsKey('OnTarget') | Should -BeFalse
    }

    It 'groups the records of two targets into one group per operation that holds both' {
        $targets = @('PC01', 'PC02')
        $output = @(& $script:ScriptPath -ComputerName 'PC01', 'PC02')
        $output.Count | Should -Be 2
        $queryGroup = @($output | Where-Object { $_.Name -eq $query })[0]
        $queryGroup.Count | Should -Be 4
        @($queryGroup.Group | ForEach-Object { $_.PSComputerName } | Sort-Object -Unique) | Should -Be @('PC01', 'PC02')
    }

    It 'groups the remote records on this computer, each record intact and naming its target' {
        $output = @(& $script:ScriptPath -ComputerName 'PC01')
        $output.Count | Should -Be 2
        $output | ForEach-Object { $_ | Should -BeOfType [Microsoft.PowerShell.Commands.GroupInfo] }
        $queryGroup = @($output | Where-Object { $_.Name -eq $query })[0]
        $queryGroup.Count | Should -Be 2
        @($queryGroup.Group | ForEach-Object { $_.'Process ID' }) | Should -Be @('7', '8')
        @($queryGroup.Group | ForEach-Object { $_.PSComputerName }) | Should -Be @('PC01', 'PC01')
        Should -Invoke Enable-WmiActivityTrace -Times 1 -Exactly -ParameterFilter { $SkipJoinObjectInstall }
    }

    It 'would lose the records if the target sent the groups (the reason for grouping here)' {
        $groups = @([pscustomobject]@{ Operation = 'op'; 'Process ID' = '7' } | Group-Object -Property Operation)
        $back = [System.Management.Automation.PSSerializer]::Deserialize([System.Management.Automation.PSSerializer]::Serialize($groups, 1))
        @($back)[0].Group[0] | Should -BeOfType [string]
    }

    It 'imports RemoteTarget and sends no repo module' {
        $null = & $script:ScriptPath -ComputerName 'PC01'
        Should -Invoke Import-Module -Times 1 -Exactly -ParameterFilter { $Name -like '*RemoteTarget.psd1' }
        $sent[0].Module | Should -BeNullOrEmpty
    }

    It 'writes the target refusal for a target without Join-Object and changes nothing' {
        Mock Test-JoinObjectAvailable { $false }
        { & $script:ScriptPath -ComputerName 'PC01' -ErrorAction Stop } | Should -Throw '*Join-Object is not available*#323*'
        Should -Invoke Enable-WmiActivityTrace -Times 0 -Exactly
    }

    It 'runs on this computer and groups there without a target parameter' {
        $output = @(& $script:ScriptPath)
        $output.Count | Should -Be 2
        $output | ForEach-Object { $_ | Should -BeOfType [Microsoft.PowerShell.Commands.GroupInfo] }
        Should -Invoke Enable-WmiActivityTrace -Times 1 -Exactly -ParameterFilter { -not $SkipJoinObjectInstall }
        Should -Invoke Import-Module -Times 0 -Exactly
        $sent.Count | Should -Be 0
    }
}

Describe 'Get-AuditSuccessSetting' {
    BeforeAll {
        $script:ProcessCreation = '{0CCE922B-69AE-11D9-BED3-505054503030}'
        $script:ProcessTermination = '{0CCE922C-69AE-11D9-BED3-505054503030}'
        $script:Header = 'Machine Name,Policy Target,Subcategory,Subcategory GUID,Inclusion Setting,Exclusion Setting,Setting Value'
        # Writes the backup the way auditpol.exe /backup /file:<path> does; the CSV text and the
        # exit code come from the test. $global:AuditBackupFile keeps the path it was given.
        function global:auditpol.exe {
            $global:AuditBackupFile = $args[1] -replace '^/file:', ''
            if ($null -ne $global:AuditBackupCsv) { Set-Content -LiteralPath $global:AuditBackupFile -Value $global:AuditBackupCsv -WhatIf:$false -Confirm:$false }
            $global:LASTEXITCODE = $global:AuditBackupExit
        }
    }

    AfterAll {
        Remove-Item -LiteralPath 'Function:\auditpol.exe' -ErrorAction Stop
        # Best effort: a variable is absent when the test failed before creating it.
        Remove-Variable -Name AuditBackupFile, AuditBackupCsv, AuditBackupExit -Scope Global -ErrorAction SilentlyContinue
    }

    BeforeEach {
        $global:AuditBackupFile = $null
        $global:AuditBackupExit = 0
    }

    It 'reads both subcategories by GUID and number, not by the translated text, under -ErrorAction <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $global:AuditBackupCsv = @(
            $script:Header
            ",Systeme,Creation du processus,$script:ProcessCreation,Aucun audit,,1"
            ",Systeme,Fin du processus,$script:ProcessTermination,Reussite,,2"
        )
        $settings = Get-AuditSuccessSetting -SubcategoryGuid $script:ProcessCreation, $script:ProcessTermination -ErrorAction $Preference
        $settings[$script:ProcessCreation] | Should -BeTrue
        $settings[$script:ProcessTermination] | Should -BeFalse
        Test-Path -LiteralPath $global:AuditBackupFile | Should -BeFalse
    }

    It 'leaves out only the subcategory whose setting is unreadable' {
        $global:AuditBackupCsv = @($script:Header, ",System,Process Creation,$script:ProcessCreation,Success,,Success", ",System,Process Termination,$script:ProcessTermination,Success,,3")
        $settings = Get-AuditSuccessSetting -SubcategoryGuid $script:ProcessCreation, $script:ProcessTermination
        $settings.ContainsKey($script:ProcessCreation) | Should -BeFalse
        $settings[$script:ProcessTermination] | Should -BeTrue
    }

    It 'leaves out a subcategory with no row in the backup' {
        $global:AuditBackupCsv = @($script:Header, ",System,Process Termination,$script:ProcessTermination,Success,,3")
        $settings = Get-AuditSuccessSetting -SubcategoryGuid $script:ProcessCreation, $script:ProcessTermination
        $settings.ContainsKey($script:ProcessCreation) | Should -BeFalse
        $settings[$script:ProcessTermination] | Should -BeTrue
    }

    It 'leaves both out and deletes the file when auditpol.exe exits nonzero, under -ErrorAction <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $global:AuditBackupCsv = @($script:Header, ",System,Process Creation,$script:ProcessCreation,Success,,1")
        $global:AuditBackupExit = 5
        $settings = Get-AuditSuccessSetting -SubcategoryGuid $script:ProcessCreation, $script:ProcessTermination -ErrorAction $Preference
        $settings.Count | Should -Be 0
        Test-Path -LiteralPath $global:AuditBackupFile | Should -BeFalse
    }
}

Describe 'Enable-WmiActivityTrace audit state' {
    BeforeAll {
        $script:Log = 'Microsoft-Windows-WMI-Activity/Trace'
        $script:ProcessCreation = '{0CCE922B-69AE-11D9-BED3-505054503030}'
        $script:ProcessTermination = '{0CCE922C-69AE-11D9-BED3-505054503030}'
        function global:wevtutil {
            $global:WmiTraceCalls.Add('wevtutil ' + ($args -join ' '))
            $global:LASTEXITCODE = 0
        }
        function global:auditpol.exe {
            $global:WmiTraceCalls.Add('auditpol.exe ' + ($args -join ' '))
            $global:LASTEXITCODE = 0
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
        Mock New-ItemProperty { }
        Mock Write-Warning { $global:WmiTraceCalls.Add("warning: $Message") }
    }

    It 'reads both settings before any trace change' {
        Mock Get-AuditSuccessSetting { $global:WmiTraceCalls.Add("read: $($SubcategoryGuid -join ',')"); @{ $script:ProcessCreation = $false; $script:ProcessTermination = $false } }
        Enable-WmiActivityTrace -LogName $script:Log
        $global:WmiTraceCalls[0] | Should -Be "read: $script:ProcessCreation,$script:ProcessTermination"
        $global:WmiTraceCalls[1] | Should -BeLike 'wevtutil *'
    }

    It 'turns on only <Off> when <On> is already on, under -ErrorAction <Preference>' -ForEach @(
        @{ On = 'ProcessCreation'; Off = 'ProcessTermination'; Preference = 'Stop' }
        @{ On = 'ProcessTermination'; Off = 'ProcessCreation'; Preference = 'Continue' }
    ) {
        $guids = @{ ProcessCreation = $script:ProcessCreation; ProcessTermination = $script:ProcessTermination }
        $settings = @{ $guids[$On] = $true; $guids[$Off] = $false }
        Mock Get-AuditSuccessSetting { $settings }.GetNewClosure()
        $changed = @{}
        Enable-WmiActivityTrace -LogName $script:Log -Changed $changed -ErrorAction $Preference
        @($global:WmiTraceCalls | Where-Object { $_ -like 'auditpol.exe*' }) | Should -Be @("auditpol.exe /set /subcategory:$($guids[$Off]) /success:enable")
        @($changed.Keys | Sort-Object) | Should -Be @($Off, 'TraceLog' | Sort-Object)
    }

    It 'warns before any trace change and leaves <Name> alone when its setting cannot be read, under -ErrorAction <Preference>' -ForEach @(
        @{ Name = 'Process Creation'; Unread = 'ProcessCreation'; Other = 'ProcessTermination'; Preference = 'Stop' }
        @{ Name = 'Process Termination'; Unread = 'ProcessTermination'; Other = 'ProcessCreation'; Preference = 'Continue' }
    ) {
        $guids = @{ ProcessCreation = $script:ProcessCreation; ProcessTermination = $script:ProcessTermination }
        $settings = @{ $guids[$Other] = $false }
        Mock Get-AuditSuccessSetting { $settings }.GetNewClosure()
        $changed = @{}
        Enable-WmiActivityTrace -LogName $script:Log -Changed $changed -ErrorAction $Preference
        $global:WmiTraceCalls[0] | Should -BeLike "warning: The $Name audit setting could not be read*"
        @($global:WmiTraceCalls | Where-Object { $_ -like 'auditpol.exe*' }) | Should -Be @("auditpol.exe /set /subcategory:$($guids[$Other]) /success:enable")
        $changed.ContainsKey($Unread) | Should -BeFalse
    }
}

Describe 'Invoke-WmiActivityTrace restores the auditing it found' {
    BeforeAll {
        $script:ProcessCreation = '{0CCE922B-69AE-11D9-BED3-505054503030}'
        $script:ProcessTermination = '{0CCE922C-69AE-11D9-BED3-505054503030}'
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
        Remove-Item -LiteralPath 'Function:\wevtutil', 'Function:\auditpol.exe' -ErrorAction Stop
        # Best effort: a variable is absent when the test failed before creating it.
        Remove-Variable -Name AuditCalls, AuditPolicy, AuditBackupExit -Scope Global -ErrorAction SilentlyContinue
    }

    BeforeEach {
        $global:AuditCalls = [System.Collections.Generic.List[string]]::new()
        $global:AuditBackupExit = 0
        Mock Install-PSResource { }
        Mock Add-Type { }
        Mock Get-Item { [pscustomobject]@{ PSPath = 'Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\audit' } }
        Mock New-ItemProperty { }
        Mock Get-Process { [pscustomobject]@{ Name = 'a.exe'; Id = 1; Path = 'C:\missing\a.exe'; PriorityClass = 'Idle' } }
        Mock Start-Sleep { }
        Mock Get-WinEvent { }
        Mock Write-Warning { }
    }

    It 'restores creation <Creation> and termination <Termination>, under -ErrorAction <Preference>' -ForEach @(
        @{ Creation = 1; Termination = 1; Preference = 'Stop' }
        @{ Creation = 0; Termination = 0; Preference = 'Continue' }
        @{ Creation = 3; Termination = 0; Preference = 'Stop' }
        @{ Creation = 2; Termination = 1; Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference
        $global:AuditPolicy = @{ $script:ProcessCreation = $Creation; $script:ProcessTermination = $Termination }
        Mock Start-Sleep { $script:DuringCapture = @($global:AuditPolicy[$script:ProcessCreation], $global:AuditPolicy[$script:ProcessTermination]) }
        $null = Invoke-WmiActivityTrace -Confirm:$false
        $script:DuringCapture | Should -Be @(($Creation -bor 1), ($Termination -bor 1))
        $global:AuditPolicy[$script:ProcessCreation] | Should -Be $Creation
        $global:AuditPolicy[$script:ProcessTermination] | Should -Be $Termination
    }

    It 'changes no auditing when the settings cannot be read, under -ErrorAction <Preference>' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'Continue' }
    ) {
        $ErrorActionPreference = $Preference
        $global:AuditPolicy = @{ $script:ProcessCreation = 1; $script:ProcessTermination = 0 }
        $global:AuditBackupExit = 5
        $null = Invoke-WmiActivityTrace -Confirm:$false
        @($global:AuditCalls | Where-Object { $_ -like 'auditpol.exe /set*' }) | Should -BeNullOrEmpty
        Should -Invoke Write-Warning -Times 2 -Exactly -ParameterFilter { $Message -like '*audit setting could not be read*' }
    }
}

Describe 'Get-WMIActivityTrace refusals outside a try' {
    It 'starts no trace when Install-PSResource is missing, under SilentlyContinue (<Mode>) at the top level of <Call>' -ForEach @(
        @{ Mode = 'Parameter'; Call = 'Enable-WmiActivityTrace' }
        @{ Mode = 'Preference'; Call = 'Enable-WmiActivityTrace' }
        @{ Mode = 'Parameter'; Call = 'Invoke-WmiActivityTrace' }
        @{ Mode = 'Preference'; Call = 'Invoke-WmiActivityTrace' }
    ) {
        # Pester runs each test inside a try, where any throw stops; a console run has no try, so
        # the call runs at the top level of a child process. The stand-ins record what is reached.
        $child = Join-Path -Path $TestDrive -ChildPath 'silent.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script, $Mode, $Call)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
$global:reached = [System.Collections.Generic.List[string]]::new()
function Get-Command { }
function Get-Process { [pscustomobject]@{ Name = 'a.exe'; Id = 1; Path = 'C:\missing\a.exe'; PriorityClass = 'Idle' } }
function Install-PSResource { $global:reached.Add('install') }
function Add-Type { $global:reached.Add('Add-Type') }
function Get-AuditSuccessSetting { $global:reached.Add('read'); @{} }
function wevtutil { $global:reached.Add('wevtutil') }
function auditpol.exe { $global:reached.Add('auditpol') }
function Get-Item { $global:reached.Add('Get-Item') }
function Start-Sleep { $global:reached.Add('sleep') }
function Get-WinEvent { $global:reached.Add('Get-WinEvent') }
$common = @{ ErrorAction = 'SilentlyContinue' }
if ($Mode -eq 'Preference') { $ErrorActionPreference = 'SilentlyContinue'; $common = @{} }
$Error.Clear()
if ($Call -eq 'Enable-WmiActivityTrace') { Enable-WmiActivityTrace -LogName 'Trace' @common } else { Invoke-WmiActivityTrace -Confirm:$false @common }
$message = if ($Error.Count -gt 0) { $Error[0].Exception.Message } else { '' }
"$($global:reached -join ',')|$message"
'@
        $shell = (Get-Process -Id $PID).Path
        $lines = @(& $shell -NoProfile -NonInteractive -File $child -Helpers "$PSScriptRoot/../TestHelpers.psm1" -Script $script:ScriptPath -Mode $Mode -Call $Call 2>$null)
        $lines.Count | Should -Be 1
        $lines[0] | Should -BeLike '|*Install-PSResource is not available*'
    }
}
