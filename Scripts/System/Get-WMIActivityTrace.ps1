#Requires -Version 7.0

<#
.SYNOPSIS
    Captures WMI activity for 3 minutes and reports which processes ran which WMI operations.

.DESCRIPTION
    On a local run, installs the Join-Object module from the PowerShell Gallery
    (Install-PSResource, on every run); a remote target must already have it. It
    compiles a small C# helper for process I/O priority. Then:
    - Clears and enables the Microsoft-Windows-WMI-Activity/Trace event log (disabling
      and re-enabling it clears it).
    - Sets ProcessCreationIncludeCmdLine_Enabled = 1 under
      HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System\Audit and enables
      success auditing for the Process Creation and Process Termination subcategories,
      each only when it is not already on.
    - Waits 180 seconds.
    - Disables the trace log, and success auditing for each subcategory this run turned
      on. The command-line registry value is left set.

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

    Audit policy for process creation and termination is restored to what the script
    found: a subcategory whose success auditing was already on stays on. The settings
    are read before the trace log is touched, from an auditpol.exe /backup file (its
    numeric setting value and subcategory GUID, which do not change with the display
    language); the temporary file is deleted afterwards. A subcategory whose setting
    cannot be read is left as it is, with a warning naming it, so the report may lack
    its Security-log details. Once the trace starts, the trace log and the auditing this
    run turned on are turned off again even when the run fails or is stopped during the
    wait; a run that failed before turning auditing on leaves auditing as it was. A
    wevtutil or auditpol.exe command that exits nonzero writes an error naming the
    command. A capture with no WMI activity writes one warning and returns nothing.

    Supports -WhatIf and -Confirm: the whole trace is one confirmed operation, and
    nothing runs when it is skipped.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same functions on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget). Join-Object must already be on each target: a remote run never
    installs it, and a target without it refuses with an error before it changes the trace
    log or auditing. A target returns its records ungrouped, each with PSComputerName set to
    the target, and this computer groups the records of all targets by Operation, so the
    output has the same shape as a local run with every record intact (a grouped object
    loses its records when it crosses a remoting session). A target that cannot be reached
    or fails writes an error and the others still run; -ErrorAction Stop makes it stop the
    run. -WhatIf and -Confirm apply to each target, and the preview or question names it.

.PARAMETER ComputerName
    The computers to trace over WinRM, or over SSH with -SSHTransport.

.PARAMETER Credential
    The account for the WinRM connection. Defaults to the current user.

.PARAMETER Port
    The port for the WinRM or SSH connection. Defaults to the transport's default port.

.PARAMETER UseSSL
    Connects over WinRM with HTTPS.

.PARAMETER ConfigurationName
    The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7,
    the endpoint that Enable-PSRemoting creates when it runs in PowerShell 7, because
    this script needs PowerShell 7 and the WinRM default is Windows PowerShell 5.1.

.PARAMETER HostName
    The computers to trace over SSH. Each may be written user@host.

.PARAMETER SSHTransport
    With -ComputerName, connects over SSH instead of WinRM.

.PARAMETER UserName
    The account for the SSH connection. Defaults to the current user.

.PARAMETER KeyFilePath
    The private key file for the SSH connection.

.PARAMETER Subsystem
    The SSH subsystem that hosts PowerShell on the target. Defaults to powershell.

.PARAMETER Session
    Sessions you opened with New-PSSession. They are used as they are and left open.

.PARAMETER ThrottleLimit
    The most targets to connect to and trace at once. Defaults to 32.

.EXAMPLE
    .\Get-WMIActivityTrace.ps1

    Records WMI activity for 3 minutes and outputs the operations grouped by type.

.EXAMPLE
    .\Get-WMIActivityTrace.ps1 | ForEach-Object Group | Export-Csv .\WMIUsage.csv -NoTypeInformation

    Saves the individual records to a CSV file.

.EXAMPLE
    .\Get-WMIActivityTrace.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)

    Records 3 minutes of WMI activity on PC01 and PC02 at the same time, over WinRM on their
    PowerShell.7 endpoint, and outputs the records of both grouped by operation; each record
    has PSComputerName set to its target.

.NOTES
    Requires administrator rights (wevtutil, auditpol, the Security log and HKLM) on the
    computer it traces. A local run also needs internet access to the PowerShell Gallery
    for Join-Object and PSResourceGet (PowerShell 7.4+, or the
    Microsoft.PowerShell.PSResourceGet module on 7.0-7.3). It changes the audit policy and
    clears the WMI-Activity/Trace log of the computer it traces: this computer on a local
    run, each target on a remote run, which needs no gallery access.

    Remote targets need PowerShell 7 and an account that is an administrator there. Over
    WinRM, run Enable-PSRemoting in PowerShell 7 on the target, which registers the
    PowerShell.7 endpoint; SSH needs the powershell SSH subsystem on the target. Install
    Join-Object on each target first, for example with
    Install-PSResource -Name Join-Object -Repository PSGallery run there in PowerShell 7
    (#323 tracks installing prerequisites on targets). Each target waits its own 180 seconds;
    targets run in parallel up to -ThrottleLimit, and targets beyond it run in later waves.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Get-WMIActivityTrace/
#>

[CmdletBinding(DefaultParameterSetName = 'Local', SupportsShouldProcess = $true)]
param (
    [Parameter(Mandatory, ParameterSetName = 'ComputerName')]
    [Parameter(Mandatory, ParameterSetName = 'SSHComputerName')]
    [ValidateNotNullOrEmpty()]
    [string[]]$ComputerName,

    [Parameter(ParameterSetName = 'ComputerName')]
    [pscredential]$Credential,

    [Parameter(ParameterSetName = 'ComputerName')]
    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateRange(1, 65535)]
    [int]$Port,

    [Parameter(ParameterSetName = 'ComputerName')]
    [switch]$UseSSL,

    [Parameter(ParameterSetName = 'ComputerName')]
    [ValidateNotNullOrEmpty()]
    [string]$ConfigurationName,

    [Parameter(Mandatory, ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string[]]$HostName,

    [Parameter(Mandatory, ParameterSetName = 'SSHComputerName')]
    [switch]$SSHTransport,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$UserName,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$KeyFilePath,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$Subsystem,

    [Parameter(Mandatory, ParameterSetName = 'Session')]
    [ValidateNotNullOrEmpty()]
    [System.Management.Automation.Runspaces.PSSession[]]$Session,

    [Parameter(ParameterSetName = 'ComputerName')]
    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [Parameter(ParameterSetName = 'Session')]
    [ValidateRange(1, 2147483647)]
    [int]$ThrottleLimit
)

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

function Get-AuditSuccessSetting {
    <#
    .SYNOPSIS
        Reads whether success auditing is on for each audit subcategory GUID, from an auditpol.exe backup.

    .DESCRIPTION
        Returns a hashtable keyed by GUID: $true when success auditing is on, $false when off, and
        no key when the setting cannot be read. It goes by the GUID and the numeric Setting Value
        (0 none, 1 success, 2 failure, 3 both), which no display language translates. A valid
        backup without the subcategory means no auditing. The temporary file is deleted in a finally.

    .PARAMETER SubcategoryGuid
        The audit subcategory GUIDs to read, with braces.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory)]
        [string[]]$SubcategoryGuid
    )

    $settings = @{}
    $backupFile = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath "auditpol-$([guid]::NewGuid().ToString('N')).csv"
    try {
        $backupResult = auditpol.exe /backup /file:"$backupFile" 2>&1
        Write-Verbose "auditpol.exe: $($backupResult -join ' ')"
        if ($LASTEXITCODE -ne 0) {
            Write-Verbose "auditpol.exe /backup failed ($LASTEXITCODE)."
            return $settings
        }
        $rows = @(Import-Csv -LiteralPath $backupFile -ErrorAction Stop)
        $columns = @(if ($rows.Count -gt 0) { $rows[0].PSObject.Properties.Name })
        if ($columns -notcontains 'Subcategory GUID' -or $columns -notcontains 'Setting Value') {
            Write-Verbose 'The auditpol.exe backup has no Subcategory GUID and Setting Value columns.'
            return $settings
        }
        foreach ($guid in $SubcategoryGuid) {
            $values = @($rows | Where-Object { $_.'Subcategory GUID' -eq $guid } | ForEach-Object { "$($_.'Setting Value')".Trim() } | Select-Object -Unique)
            if ($values.Count -eq 0) {
                $settings[$guid] = $false
                continue
            }
            $value = 0
            if ($values.Count -eq 1 -and [int]::TryParse($values[0], [System.Globalization.NumberStyles]::None, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$value) -and $value -le 3) {
                $settings[$guid] = ($value -band 1) -eq 1
            } else {
                Write-Verbose "The auditpol.exe backup has an unreadable setting for $guid`: $($values -join ', ')"
            }
        }
    } catch {
        Write-Verbose "The auditpol.exe backup could not be read: $($_.Exception.Message)"
    } finally {
        if (Test-Path -LiteralPath $backupFile) {
            try {
                Remove-Item -LiteralPath $backupFile -Force -WhatIf:$false -Confirm:$false -ErrorAction Stop
            } catch {
                Write-Warning "The temporary audit policy backup '$backupFile' could not be deleted: $($_.Exception.Message)"
            }
        }
    }
    $settings
}

function Enable-WmiActivityTrace {
    <#
    .SYNOPSIS
        Installs the Join-Object module, clears and enables the WMI trace log and turns on process auditing.

    .PARAMETER LogName
        Name of the WMI trace log to clear and enable.

    .PARAMETER Changed
        A hashtable that receives a TraceLog, a ProcessCreation and a ProcessTermination key, each
        set just before that change is made, so the cleanup undoes only what this run started. An
        audit subcategory whose success auditing was already on, or whose setting could not be
        read, is not turned on and gets no key.

    .PARAMETER SkipJoinObjectInstall
        Does not install Join-Object. A remote target must already have it.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$LogName,

        [hashtable]$Changed = @{},

        [switch]$SkipJoinObjectInstall
    )

    # The ShouldProcess gate in Invoke-WmiActivityTrace already answered -Confirm, so the
    # commands below that support ShouldProcess pass -Confirm:$false to avoid asking again.
    if (-not $SkipJoinObjectInstall) {
        # Install-PSResource is absent on PowerShell 7.0-7.3; check before any state change below.
        # ThrowTerminatingError, not throw: under -ErrorAction SilentlyContinue a plain throw outside
        # a try goes on to the next statement and the trace would start anyway.
        if (-not (Get-Command -Name Install-PSResource -ErrorAction SilentlyContinue)) {
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                    [System.InvalidOperationException]::new('Install-PSResource is not available. Install the Microsoft.PowerShell.PSResourceGet module or upgrade to PowerShell 7.4 or later.'),
                    'InstallPSResourceNotAvailable', [System.Management.Automation.ErrorCategory]::NotInstalled, 'Install-PSResource'))
        }
        Install-PSResource -Name Join-Object -Repository PSGallery -TrustRepository -AcceptLicense -Confirm:$false
    }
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

    # The audit settings are read before any trace change. A subcategory whose success auditing is
    # already on is left on, and one whose setting cannot be read is neither turned on now nor
    # turned off at the end. The GUIDs name the subcategories in every display language.
    $subcategories = [ordered]@{
        ProcessCreation    = @{ Guid = '{0CCE922B-69AE-11D9-BED3-505054503030}'; Name = 'Process Creation' }
        ProcessTermination = @{ Guid = '{0CCE922C-69AE-11D9-BED3-505054503030}'; Name = 'Process Termination' }
    }
    $auditSettings = Get-AuditSuccessSetting -SubcategoryGuid @($subcategories.Values | ForEach-Object { $_.Guid })
    $toEnable = [System.Collections.Generic.List[string]]::new()
    foreach ($key in $subcategories.Keys) {
        $subcategory = $subcategories[$key]
        if (-not $auditSettings.ContainsKey($subcategory.Guid)) {
            Write-Warning "The $($subcategory.Name) audit setting could not be read, so it is left as it is. The report has no Security-log details from it unless that auditing is already on."
        } elseif ($auditSettings[$subcategory.Guid]) {
            Write-Verbose "$($subcategory.Name) success auditing is already on; it is left on."
        } else {
            $toEnable.Add($key)
        }
    }

    # Each native command's output goes to Write-Verbose; a nonzero exit code is a
    # non-terminating error naming the command, which -ErrorAction Stop turns into a stop.
    $result = wevtutil set-log "$LogName" /enabled:false 2>&1
    Write-Verbose "wevtutil: $($result -join ' ')"
    if ($LASTEXITCODE -ne 0) { Write-Error "wevtutil set-log failed ($LASTEXITCODE): $($result -join ' ')" }
    $Changed['TraceLog'] = $true
    $result = Write-Output y | wevtutil set-log "$LogName" /enabled:true /quiet:true 2>&1
    Write-Verbose "wevtutil: $($result -join ' ')"
    if ($LASTEXITCODE -ne 0) { Write-Error "wevtutil set-log failed ($LASTEXITCODE): $($result -join ' ')" }

    $auditKey = 'hklm:\software\microsoft\windows\currentversion\policies\system\audit'
    Get-Item $auditKey | New-ItemProperty -Name processcreationincludecmdline_enabled -Value 1 -PropertyType dword -Force -Confirm:$false | Out-Null
    foreach ($key in $toEnable) {
        $Changed[$key] = $true
        $result = auditpol.exe /set /subcategory:"$($subcategories[$key].Guid)" /success:enable 2>&1
        Write-Verbose "auditpol.exe: $($result -join ' ')"
        if ($LASTEXITCODE -ne 0) { Write-Error "auditpol.exe failed ($LASTEXITCODE): $($result -join ' ')" }
    }
}

function Disable-WmiActivityTrace {
    <#
    .SYNOPSIS
        Disables the WMI trace log, turns off process auditing and resets this process's priority.

    .PARAMETER LogName
        Name of the WMI trace log to disable.

    .PARAMETER Undo
        The changes to undo: TraceLog, ProcessCreation, ProcessTermination, or all three (the
        default). ProcessCreation and ProcessTermination turn off success auditing for that
        subcategory.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$LogName,

        [ValidateSet('TraceLog', 'ProcessCreation', 'ProcessTermination')]
        [string[]]$Undo = @('TraceLog', 'ProcessCreation', 'ProcessTermination')
    )

    # Every cleanup command runs before any failure is reported: a nonzero exit code and an
    # exception (a tool that cannot run) are both collected, so neither skips the rest or loses
    # an earlier failure. The failures are then written in order: under -ErrorAction Stop all but
    # the last are written without stopping, and the last one stops the run.
    $failures = [System.Collections.Generic.List[string]]::new()
    if ($Undo -contains 'TraceLog') {
        try {
            $result = wevtutil set-log "$LogName" /enabled:false 2>&1
            Write-Verbose "wevtutil: $($result -join ' ')"
            if ($LASTEXITCODE -ne 0) { $failures.Add("wevtutil set-log failed ($LASTEXITCODE): $($result -join ' ')") }
        } catch {
            $failures.Add("wevtutil set-log failed: $($_.Exception.Message)")
        }
    }
    $subcategoryGuids = [ordered]@{ ProcessCreation = '{0CCE922B-69AE-11D9-BED3-505054503030}'; ProcessTermination = '{0CCE922C-69AE-11D9-BED3-505054503030}' }
    foreach ($key in $subcategoryGuids.Keys) {
        if ($Undo -notcontains $key) { continue }
        try {
            $result = auditpol.exe /set /subcategory:"$($subcategoryGuids[$key])" /success:disable 2>&1
            Write-Verbose "auditpol.exe: $($result -join ' ')"
            if ($LASTEXITCODE -ne 0) { $failures.Add("auditpol.exe failed ($LASTEXITCODE): $($result -join ' ')") }
        } catch {
            $failures.Add("auditpol.exe failed: $($_.Exception.Message)")
        }
    }
    $earlierAction = if ($ErrorActionPreference -eq 'Stop') { 'Continue' } else { $ErrorActionPreference }
    for ($index = 0; $index -lt $failures.Count; $index++) {
        if ($index -lt $failures.Count - 1) { Write-Error $failures[$index] -ErrorAction $earlierAction } else { Write-Error $failures[$index] }
    }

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

function Test-JoinObjectAvailable {
    <#
    .SYNOPSIS
        Returns $true when the gallery Join-Object command (the one with -LeftJoinProperty) can be found, loaded or installed, else $false.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    # A missing command is the expected "no" answer here, not an error to report. Another module's
    # Join-Object with different parameters would only fail after the trace, so it counts as missing.
    $commands = @(Get-Command -Name Join-Object -ErrorAction SilentlyContinue)
    @($commands | Where-Object { $_.Parameters.ContainsKey('LeftJoinProperty') }).Count -gt 0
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

    .PARAMETER OnTarget
        Set by the script's remote path only. Join-Object is not installed, a missing
        Join-Object is refused before any change, and the records are output ungrouped,
        because a grouped object loses its records when it is serialized back to the caller.
        A local run inside a job or a remote session does not set it, so it keeps the local
        behavior.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [switch]$OnTarget
    )

    # With several remote targets, the preview and the question have to say which one they mean.
    # $PSSenderInfo is set in any remoting session or job, so it only words the target here.
    $changeTarget = 'this computer'
    if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget += " on $([Environment]::MachineName)" }

    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($changeTarget, 'clear and enable the WMI trace log, enable process auditing, wait three minutes, disable them, then report the WMI operations')
    } catch {
        # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
        throw
    }
    # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end this run.
    if (-not $approved) { return }

    # Third-party modules are not installed on a remote target (#304 decision 3), so a target
    # without Join-Object refuses here, before the trace log or auditing is changed.
    if ($OnTarget -and -not (Test-JoinObjectAvailable)) {
        $message = "Join-Object is not available on $([Environment]::MachineName). A remote run does not install modules on the target: install it there first, for example with 'Install-PSResource -Name Join-Object -Repository PSGallery' in PowerShell 7 on the target (#323 tracks installing prerequisites on targets)."
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                [System.InvalidOperationException]::new($message), 'JoinObjectNotAvailable',
                [System.Management.Automation.ErrorCategory]::NotInstalled, 'Join-Object'))
    }

    $computerName = $env:COMPUTERNAME
    $startTime = Get-Date
    $wmiTracingLog = 'Microsoft-Windows-WMI-Activity/Trace'

    # Path is looked up when it is read and is lost once a process exits, so read it now.
    $beforeProcesses = Get-Process | Select-Object -Property Id, Name, Path

    # Disable-WmiActivityTrace runs in a finally so the log and auditing are turned off even
    # when the run fails or is stopped during the wait, and it undoes only the changes
    # Enable-WmiActivityTrace reached.
    # When the run is failing or stopped, a cleanup failure, written or thrown, is written without
    # stopping, so it does not replace the error that ended the run. After a full capture a
    # cleanup failure follows -ErrorAction as usual.
    $changed = @{}
    $completed = $false
    try {
        Enable-WmiActivityTrace -LogName $wmiTracingLog -Changed $changed -SkipJoinObjectInstall:$OnTarget
        Start-Sleep -Seconds 180
        $completed = $true
    } finally {
        if ($changed.Count -gt 0 -and $completed) {
            Disable-WmiActivityTrace -LogName $wmiTracingLog -Undo @($changed.Keys)
        } elseif ($changed.Count -gt 0) {
            $cleanupAction = if ($ErrorActionPreference -eq 'Stop') { 'Continue' } else { $ErrorActionPreference }
            try {
                Disable-WmiActivityTrace -LogName $wmiTracingLog -Undo @($changed.Keys) -ErrorAction $cleanupAction
            } catch {
                Write-Error -ErrorRecord $_ -ErrorAction $cleanupAction
            }
        }
    }
    # Reached without a full capture only when -ErrorAction SilentlyContinue or Ignore let the
    # error that ended it pass; the events of an earlier window are not reported.
    if (-not $completed) { return }

    $afterProcesses = Get-Process

    $processNameTable = Get-ProcessNameTable -BeforeProcesses $beforeProcesses -AfterProcesses $afterProcesses

    # An empty capture is not an error: Get-WinEvent reports "no events" with
    # NoMatchingEventsFound, which becomes a warning and no output, also under -ErrorAction Stop.
    # Any other Get-WinEvent error still surfaces.
    $wmiEventLog = @()
    try {
        $wmiEventLog = @(Get-WinEvent -FilterHashtable @{ Logname = $wmiTracingLog; ID = 11 } -Oldest -ErrorAction Stop)
    } catch {
        if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { throw }
    }
    if ($wmiEventLog.Count -eq 0) {
        Write-Warning 'No WMI activity was captured during the trace, so there is nothing to report.'
        return
    }
    $securityEventLog = @()
    try {
        $securityEventLog = @(Get-WinEvent -FilterHashtable @{ Logname = 'Security'; StartTime = $startTime.AddHours(-2); ID = 4688, 4689 } -Oldest -ErrorAction Stop)
    } catch {
        if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { throw }
    }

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

    $records = $combinedObject |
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
        )
    # A remote target returns the records themselves; the caller groups them.
    if ($OnTarget) { $records } else { $records | Group-Object -Property Operation }
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    Invoke-WmiActivityTrace @PSBoundParameters
} else {
    if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
        # This script requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
        # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
        $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
    }
    # The target receives the functions as text, so it needs nothing that exists only here. No
    # repo module is used, so nothing travels with -Module; Join-Object must be on the target.
    # -OnTarget is in the text, not in the arguments, so only this path can set it.
    $probe = [scriptblock]::Create(@"
param([hashtable]`$Arguments)
Set-StrictMode -Version 3.0
function Get-EventDataValue {${function:Get-EventDataValue}}
function Get-ProcessFileName {${function:Get-ProcessFileName}}
function Get-ProcessNameTable {${function:Get-ProcessNameTable}}
function ConvertFrom-ProcessAuditEvent {${function:ConvertFrom-ProcessAuditEvent}}
function ConvertFrom-WmiActivityEvent {${function:ConvertFrom-WmiActivityEvent}}
function Get-AuditSuccessSetting {${function:Get-AuditSuccessSetting}}
function Enable-WmiActivityTrace {${function:Enable-WmiActivityTrace}}
function Disable-WmiActivityTrace {${function:Disable-WmiActivityTrace}}
function Test-JoinObjectAvailable {${function:Test-JoinObjectAvailable}}
function Invoke-WmiActivityTrace {${function:Invoke-WmiActivityTrace}}
Invoke-WmiActivityTrace @Arguments -OnTarget
"@)
    # The target does not see -WhatIf, -Confirm, -ErrorAction or the preferences behind them, so
    # the values in effect here are sent. Like a local run, it asks when $ConfirmPreference is
    # Medium or lower, and a failed trace or audit command stops it under -ErrorAction Stop.
    $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium'; ErrorAction = "$ErrorActionPreference" }
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an unreachable
    # target then stops the run only when the caller asked for that. The targets return their
    # records ungrouped, and they are grouped here as a local run groups them.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference |
        Group-Object -Property Operation
}
