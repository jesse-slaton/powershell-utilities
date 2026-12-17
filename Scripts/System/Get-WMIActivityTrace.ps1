#Requires -Version 7.0

<#
.SYNOPSIS
    Captures WMI activity for 3 minutes and reports which processes ran which WMI operations.

.DESCRIPTION
    Installs the Join-Object module from the PowerShell Gallery (Install-PSResource,
    on every run) and compiles a small C# helper for process I/O priority. Then:
    - Clears and enables the Microsoft-Windows-WMI-Activity/Trace event log (disabling
      and re-enabling it clears it).
    - Sets ProcessCreationIncludeCmdLine_Enabled = 1 under
      HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System\Audit and enables
      success auditing for the Process Creation and Process Termination subcategories.
    - Waits 180 seconds.
    - Disables the trace log and both audit subcategories. The command-line registry
      value is left set.

    It then reads event ID 11 from the trace log and events 4688/4689 from the Security
    log (from two hours before the start), maps process IDs to names using the running
    processes and the 4688 events, and joins each WMI operation to the security events
    by process ID with Join-Object. The process list is taken before and after the
    trace, so a process that exited in between is still named; when a process ID is in
    both lists, the later one wins. Output is the joined records grouped by Operation
    (Group-Object), with Computer Name, Time Created, Process ID, ProcessName,
    Operation, WMI Namespace, WMI Query, operation start/stop/elapsed time, Command Line
    and Parent Process Name. Namespace and query are filled only for ExecQuery
    operations.

    Audit policy for process creation and termination is set to disabled at the end
    even if it was enabled before the script ran.

    Supports -WhatIf and -Confirm: the whole trace is one confirmed operation, and
    nothing runs when it is skipped.

.EXAMPLE
    .\Get-WMIActivityTrace.ps1

    Records WMI activity for 3 minutes and outputs the operations grouped by type.

.EXAMPLE
    .\Get-WMIActivityTrace.ps1 | ForEach-Object Group | Export-Csv .\WMIUsage.csv -NoTypeInformation

    Saves the individual records to a CSV file.

.NOTES
    Requires administrator rights (wevtutil, auditpol, the Security log and HKLM),
    internet access to the PowerShell Gallery for Join-Object, and PSResourceGet
    (PowerShell 7.4+, or the Microsoft.PowerShell.PSResourceGet module on 7.0-7.3).
    Changes the local audit policy and clears the WMI-Activity/Trace log.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Get-WMIActivityTrace/
#>

[CmdletBinding(SupportsShouldProcess)]
param()

Set-StrictMode -Version 3.0

function Get-EventDataValue {
    <#
    .SYNOPSIS
        Returns the text of one Data element under a Security event's EventData, or an empty string when it is absent.

    .PARAMETER Event
        The Event element of a Security event's XML.

    .PARAMETER Name
        Name of the Data element to read.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Event,

        [Parameter(Mandatory)]
        [string]$Name
    )

    $eventData = $Event.EventData
    if ($null -eq $eventData) { return '' }
    foreach ($data in $eventData.Data) {
        if ($data.Name -eq $Name) {
            return [string]$data.InnerText
        }
    }
    ''
}

function Get-ProcessFileName {
    <#
    .SYNOPSIS
        Returns the file name of a process's executable, falling back to its Name when the path cannot be resolved.

    .PARAMETER Process
        A process object with Path and Name properties.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Process
    )

    try {
        $Process.Path | Split-Path -Leaf -Resolve -ErrorAction Stop
    } catch {
        $Process.Name
    }
}

function Get-ProcessNameTable {
    <#
    .SYNOPSIS
        Builds a process ID to file-name table from the before and after process snapshots.

    .DESCRIPTION
        Maps each string process ID to its executable's file name. The after snapshot is
        added first, so a process ID present in both snapshots keeps the after snapshot's
        name; the before snapshot then fills only the IDs that have already exited.

    .PARAMETER BeforeProcesses
        Processes captured before the trace (Get-Process output).

    .PARAMETER AfterProcesses
        Processes captured after the trace (Get-Process output).
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [object[]]$BeforeProcesses = @(),

        [AllowEmptyCollection()]
        [object[]]$AfterProcesses = @()
    )

    $table = @{}
    foreach ($process in $AfterProcesses) {
        if ($process.Name.Length -gt 0) {
            $table[[string]$process.Id] = Get-ProcessFileName -Process $process
        }
    }
    foreach ($process in $BeforeProcesses) {
        if ($process.Name.Length -gt 0 -and $process.Id -notin $table.Keys) {
            $table[[string]$process.Id] = Get-ProcessFileName -Process $process
        }
    }
    $table
}

function ConvertFrom-ProcessAuditEvent {
    <#
    .SYNOPSIS
        Turns one Security event 4688 or 4689 into a record with the process ID, name, parent and command line.

    .PARAMETER AuditEvent
        An event object with TimeCreated and a ToXml() method, as Get-WinEvent returns.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$AuditEvent
    )

    $xmlEvent = ([xml]$AuditEvent.ToXml()).Event
    $dateTime = ($AuditEvent.TimeCreated | Get-Date -Format g)
    $hexPid = Get-EventDataValue -Event $xmlEvent -Name 'NewProcessId'
    [string]$processId = if ($hexPid.Length -gt 1) { [System.Convert]::ToInt64($hexPid, 16) }
    $process = Get-EventDataValue -Event $xmlEvent -Name 'NewProcessName'
    [string]$processName = ''
    if ($process) {
        # The process image can be gone by the time the event is read; an unresolved name stays empty.
        $processName = $process | Split-Path -Leaf -Resolve -ErrorAction SilentlyContinue
    }
    $parentProcessName = Get-EventDataValue -Event $xmlEvent -Name 'ParentProcessName'
    $rawCommandLine = Get-EventDataValue -Event $xmlEvent -Name 'CommandLine'

    [pscustomobject]@{
        TimeCreated       = $dateTime
        ProcessID         = $processId
        ProcessName       = $processName
        ParentProcessName = $parentProcessName
        CommandLine       = $rawCommandLine
    }
}

function ConvertFrom-WmiActivityEvent {
    <#
    .SYNOPSIS
        Turns one WMI-Activity event 11 into a record with the client process, operation, namespace, query and timing.

    .PARAMETER Entry
        An event object with a ToXml() method, as Get-WinEvent returns.

    .PARAMETER ProcessNameTable
        Hashtable mapping string process IDs to process file names.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Entry,

        [Parameter(Mandatory)]
        [hashtable]$ProcessNameTable
    )

    $xmlEntry = ([xml]$Entry.ToXml()).Event
    [string]$clientProcessId = $xmlEntry.UserData.Operation_New.ClientProcessId
    [string]$processName = $ProcessNameTable[$clientProcessId]
    [DateTime]$operationStartTime = $xmlEntry.System.TimeCreated.SystemTime
    # The timing attributes are strings and may be absent; GetAttribute returns an empty string for a missing attribute.
    [Int64]$operationCpuTicks = [Int64]$xmlEntry.System.Execution.GetAttribute('KernelTime') + [Int64]$xmlEntry.System.Execution.GetAttribute('UserTime')
    $operationStopTime = $operationStartTime.AddTicks($operationCpuTicks)
    $operationElapsedTime = ($operationStopTime - $operationStartTime).TotalMilliseconds
    [string]$operation = $xmlEntry.UserData.Operation_New.Operation
    [string]$wmiNamespace = if ($operation -match 'ExecQuery') { $operation -replace '.* - (.*) : (.*)', '$1' }
    [string]$wmiQuery = if ($operation -match 'ExecQuery') { $operation -replace '.* - (.*) : (.*)', '$2' }

    [pscustomobject]@{
        ProcessID            = $clientProcessId
        ProcessName          = $processName
        OperationStartTime   = $operationStartTime
        OperationStopTime    = $operationStopTime
        OperationElapsedTime = $operationElapsedTime
        Operation            = $operation
        Namespace            = $wmiNamespace
        Query                = $wmiQuery
    }
}

function Enable-WmiActivityTrace {
    <#
    .SYNOPSIS
        Installs the Join-Object module, clears and enables the WMI trace log and turns on process auditing.

    .PARAMETER LogName
        Name of the WMI trace log to clear and enable.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$LogName
    )

    # Install-PSResource is absent on PowerShell 7.0-7.3; check before any state change below.
    if (-not (Get-Command -Name Install-PSResource -ErrorAction SilentlyContinue)) {
        throw 'Install-PSResource is not available. Install the Microsoft.PowerShell.PSResourceGet module or upgrade to PowerShell 7.4 or later.'
    }
    # The ShouldProcess gate in Invoke-WmiActivityTrace already answered -Confirm, so the
    # commands below that support ShouldProcess pass -Confirm:$false to avoid asking again.
    Install-PSResource -Name Join-Object -Repository PSGallery -TrustRepository -AcceptLicense -Confirm:$false
    Add-Type @"
using System;
using System.Runtime.InteropServices;

namespace Utility
{
  public class PriorityHelper
  {
    [DllImport("kernel32.dll", CharSet=CharSet.Auto, SetLastError=true)]
    static extern bool SetPriorityClass(IntPtr handle, PriorityClass priorityClass);

    public enum PriorityClass : uint
    {
        ABOVE_NORMAL_PRIORITY_CLASS = 0x8000,
        BELOW_NORMAL_PRIORITY_CLASS = 0x4000,
        HIGH_PRIORITY_CLASS = 0x80,
        IDLE_PRIORITY_CLASS = 0x40,
        NORMAL_PRIORITY_CLASS = 0x20,
        PROCESS_MODE_BACKGROUND_BEGIN = 0x100000,// 'Windows Vista/2008 and higher
        PROCESS_MODE_BACKGROUND_END = 0x200000,//   'Windows Vista/2008 and higher
        REALTIME_PRIORITY_CLASS = 0x100
    }

    public static int SetBackgroundIoPriority ()
    {
        IntPtr id = System.Diagnostics.Process.GetCurrentProcess().Handle;
        if (SetPriorityClass(id, PriorityClass.PROCESS_MODE_BACKGROUND_BEGIN)) return (int) id;
        return -1;
    }
    public static int UnSetBackgroundIoPriority ()
    {
        IntPtr id = System.Diagnostics.Process.GetCurrentProcess().Handle;
        if (SetPriorityClass(id, PriorityClass.PROCESS_MODE_BACKGROUND_END)) return (int) id;
        return -2;
    }

  }
}
"@

    wevtutil set-log "$LogName" /enabled:false | Out-Null
    Write-Output y | wevtutil set-log "$LogName" /enabled:true /quiet:true | Out-Null

    $auditKey = 'hklm:\software\microsoft\windows\currentversion\policies\system\audit'
    Get-Item $auditKey | New-ItemProperty -Name processcreationincludecmdline_enabled -Value 1 -PropertyType dword -Force -Confirm:$false | Out-Null
    auditpol.exe /set /subcategory:"process creation" /success:enable | Out-Null
    auditpol.exe /set /subcategory:"process termination" /success:enable | Out-Null
}

function Disable-WmiActivityTrace {
    <#
    .SYNOPSIS
        Disables the WMI trace log, turns off process auditing and resets this process's priority.

    .PARAMETER LogName
        Name of the WMI trace log to disable.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$LogName
    )

    wevtutil set-log "$LogName" /enabled:false | Out-Null
    auditpol.exe /set /subcategory:"process creation" /success:disable | Out-Null
    auditpol.exe /set /subcategory:"process termination" /success:disable | Out-Null

    (Get-Process -Id $PID).PriorityClass = 'Normal'
    try {
        $result = [Utility.PriorityHelper]::UnSetBackgroundIoPriority()
        if ($result -eq -2) {
            throw 'Background IO priority could not be unset.'
        }
    } catch {
        # Best effort: a failed priority reset does not affect the trace report.
        Write-Verbose "Background IO priority was not unset: $($_.Exception.Message)"
    }
}

function Invoke-WmiActivityTrace {
    <#
    .SYNOPSIS
        Runs the whole WMI activity trace and reports the operations grouped by type.

    .DESCRIPTION
        Clears and enables the WMI trace log, enables process auditing, waits 180 seconds,
        disables both, then reads the events, resolves process names and joins and groups
        the result. Supports -WhatIf and -Confirm: the whole trace is one confirmed
        operation, and nothing runs when it is skipped.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param()

    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess('this computer', 'clear and enable the WMI trace log, enable process auditing, wait three minutes, disable them, then report the WMI operations')
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end this run.
    if (-not $approved) { return }

    $computerName = $env:COMPUTERNAME
    $startTime = Get-Date
    $wmiTracingLog = 'Microsoft-Windows-WMI-Activity/Trace'

    # Path is looked up when it is read and is lost once a process exits, so read it now.
    $beforeProcesses = Get-Process | Select-Object -Property Id, Name, Path

    Enable-WmiActivityTrace -LogName $wmiTracingLog
    Start-Sleep -Seconds 180
    Disable-WmiActivityTrace -LogName $wmiTracingLog

    $afterProcesses = Get-Process

    $processNameTable = Get-ProcessNameTable -BeforeProcesses $beforeProcesses -AfterProcesses $afterProcesses

    $wmiEventLog = Get-WinEvent -FilterHashtable @{ Logname = $wmiTracingLog; ID = 11 } -Oldest
    $securityEventLog = Get-WinEvent -FilterHashtable @{ Logname = 'Security'; StartTime = $startTime.AddHours(-2); ID = 4688, 4689 } -Oldest

    $securityObjects = @($securityEventLog | ForEach-Object { ConvertFrom-ProcessAuditEvent -AuditEvent $_ })
    foreach ($securityObject in $securityObjects) {
        if ($securityObject.ProcessName -and $securityObject.ProcessID -notin $processNameTable.Keys) {
            $processNameTable[$securityObject.ProcessID] = $securityObject.ProcessName
        }
    }

    $wmiObjects = @($wmiEventLog | ForEach-Object { ConvertFrom-WmiActivityEvent -Entry $_ -ProcessNameTable $processNameTable })

    $joinParams = @{
        Left              = $wmiObjects
        Right             = $securityObjects
        LeftJoinProperty  = 'ProcessID'
        RightJoinProperty = 'ProcessID'
        LeftProperties    = '*'
        RightProperties   = '*'
        Prefix            = 'sec_'
        Type              = 'AllInLeft'
    }

    $combinedObject = Join-Object @joinParams

    $combinedObject |
        Select-Object -Property @(
            @{Name = 'Computer Name'; Expression = { $computerName } },
            @{Name = 'Time Created'; Expression = { $_.sec_TimeCreated } },
            @{Name = 'Process ID'; Expression = { $_.ProcessID } },
            'ProcessName',
            'Operation',
            @{Name = 'WMI Namespace'; Expression = { $_.Namespace } },
            @{Name = 'WMI Query'; Expression = { $_.Query } },
            @{Name = 'WMI Operation Start Time'; Expression = { $_.OperationStartTime } },
            @{Name = 'WMI Operation Stop Time'; Expression = { $_.OperationStopTime } },
            @{Name = 'WMI Operation Elapsed Time (ms)'; Expression = { $_.OperationElapsedTime } },
            @{Name = 'Command Line'; Expression = { $_.sec_CommandLine } },
            @{Name = 'Parent Process Name'; Expression = { $_.sec_ParentProcessName } }
        ) |
        Group-Object -Property Operation
}

Invoke-WmiActivityTrace
