#Requires -Version 7.0

<#
.SYNOPSIS
    Records WMI activity for a configurable number of seconds, matches it to the processes
    that made each call, and writes the result to a CSV file and a JSON file.

.DESCRIPTION
    Changes system state when run. In order, the script:

    - Disables and re-enables the Microsoft-Windows-WMI-Activity/Trace log, which clears it.
    - Sets processcreationincludecmdline_enabled = 1 (DWORD) under
      HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System\Audit, so process
      creation events record the command line (only if the Audit key already exists). This
      value is left in place.
    - Enables success auditing for the "Process Creation" subcategory with auditpol.exe.
    - Waits the number of seconds given by -DurationSeconds (5 by default), then disables the
      WMI trace log and disables success auditing for that subcategory. The earlier setting is
      not restored: auditing ends up disabled even if it was enabled before the script ran.

    It then reads WMI-Activity event 11 and Security event 4688 from the last two hours,
    matches them on process ID (case-insensitively) and reports the time, process, WMI
    namespace and query, operation start, stop and elapsed time, command line and parent
    process. Every WMI operation is kept, with Security-log details where a match exists; a
    WMI operation that matches more than one Security event produces one row per match. The
    same rows are written to two files with the same base name:
    <output folder>\WMIUsage-<COMPUTERNAME>_<yyyy-MM-dd_HH-mm>.csv and
    <output folder>\WMIUsage-<COMPUTERNAME>_<yyyy-MM-dd_HH-mm>.json. The output folder is
    -OutputPath, else the machine SUPPORT_PATH variable, else the user's temp folder (the machine
    TEMP when running as SYSTEM); it is created when it does not exist. The rows are
    not written to the pipeline. The only pipeline output is the New-ItemProperty result for
    the registry value and the status lines printed by the two auditpol.exe calls.

    Supports -WhatIf and -Confirm: the whole capture is one confirmed operation. Under -WhatIf,
    or when the prompt is declined, nothing is changed, read or written.

.PARAMETER DurationSeconds
    Number of seconds to capture WMI activity, from 1 to 3600. Defaults to 5.

.PARAMETER OutputPath
    Folder that receives the CSV and JSON files. When blank, the machine SUPPORT_PATH variable
    is used, else the user's temp folder (the machine TEMP when running as SYSTEM). Created
    when it does not exist.

.EXAMPLE
    .\Find-WMIPigs.ps1

    Run from an elevated PowerShell session while the suspected WMI-heavy process is busy.
    Writes the CSV and JSON files under the machine SUPPORT_PATH folder, or the temp folder
    when that variable is not set.

.EXAMPLE
    .\Find-WMIPigs.ps1 -DurationSeconds 30 -OutputPath 'D:\Reports'

    Records 30 seconds of WMI activity instead of the default 5 seconds, then writes the CSV
    and JSON files under D:\Reports.

.NOTES
    Requires Windows and an elevated session (it writes HKLM, runs auditpol.exe and
    wevtutil, and reads the Security log). Only WMI calls made during the capture window set by
    -DurationSeconds are captured, because the trace log is cleared at the start. Process
    names for WMI calls without a matching Security event come from Get-Process, so a
    process that has exited shows no name.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Network/Find-WMIPigs/
#>

[CmdletBinding(SupportsShouldProcess)]
param (
    [ValidateRange(1, 3600)]
    [int]$DurationSeconds = 5,

    [string]$OutputPath
)

Set-StrictMode -Version 3.0

Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/SupportPath/SupportPath.psd1') -ErrorAction Stop

function Start-WmiTrace {
    <#
    .SYNOPSIS
        Clears and enables the WMI trace log and turns on process creation auditing.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [Parameter(Mandatory)]
        [string]$LogName
    )

    # A non-interactive -Confirm makes ShouldProcess throw; end the run with an error instead of tracing anyway.
    $proceed = $false
    try {
        $proceed = $PSCmdlet.ShouldProcess($LogName, 'Clear and enable the trace log and enable process creation auditing')
    } catch {
        throw
    }
    if (-not $proceed) { return }

    #Enable WMI Tracing Log
    wevtutil set-log "$LogName" /enabled:false
    Write-Output y | wevtutil set-log "$LogName" /enabled:true /quiet:true #Note that this will clear the WMI Tracing Log

    #enable audit process tracking in the security event log
    $auditKey = 'hklm:\software\microsoft\windows\currentversion\policies\system\audit'
    Get-Item -Path $auditKey | New-ItemProperty -Name processcreationincludecmdline_enabled -Value 1 -PropertyType dword -Force
    auditpol.exe /set /subcategory:"process creation" /success:enable
}

function Stop-WmiTrace {
    <#
    .SYNOPSIS
        Disables the WMI trace log and turns off process creation auditing.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [Parameter(Mandatory)]
        [string]$LogName
    )

    # A non-interactive -Confirm makes ShouldProcess throw; end the run with an error instead of leaving auditing on.
    $proceed = $false
    try {
        $proceed = $PSCmdlet.ShouldProcess($LogName, 'Disable the trace log and process creation auditing')
    } catch {
        throw
    }
    if (-not $proceed) { return }

    wevtutil set-log "$LogName" /enabled:false
    auditpol.exe /set /subcategory:"process creation" /success:disable
}

function ConvertFrom-WmiActivityEvent {
    <#
    .SYNOPSIS
        Turns one WMI-Activity event 11 into a record with the client process, operation, namespace, query and timing.

    .PARAMETER Entry
        An event object with a ToXml() method, as Get-WinEvent returns.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [object]$Entry
    )

    $xmlEntry = ([xml]$Entry.ToXml()).Event
    [string]$clientProcessId = $xmlEntry.UserData.Operation_New.ClientProcessId

    # Cache process names by process ID so repeated events share one lookup, and a process
    # that has already exited is remembered as empty instead of throwing again.
    if (Test-Path -LiteralPath 'variable:script:WmiProcessNameCache') {
        $processCache = $script:WmiProcessNameCache
    } else {
        $processCache = @{}
        $script:WmiProcessNameCache = $processCache
    }
    [string]$processName = ''
    if ($processCache.ContainsKey($clientProcessId)) {
        $processName = $processCache[$clientProcessId]
    } else {
        try {
            $processName = (Get-Process -Id $clientProcessId -ErrorAction Stop).Path | Split-Path -Leaf -Resolve
        } catch {
            $processName = ''
        }
        $processCache[$clientProcessId] = $processName
    }

    [DateTime]$operationStartTime = $xmlEntry.System.TimeCreated.SystemTime
    # The attributes are strings; add them as numbers, or "10" + "5" becomes "105". Some events
    # have no KernelTime or UserTime: GetAttribute returns '' (0) where a property read would
    # throw under strict mode.
    $execution = $xmlEntry.System.Execution
    [Int64]$operationCpuTicks = [Int64]$execution.GetAttribute('KernelTime') + [Int64]$execution.GetAttribute('UserTime')
    $operationStopTime = $operationStartTime.AddTicks($operationCpuTicks)
    $operationElapsedTime = ($operationStopTime - $operationStartTime).TotalMilliseconds
    [string]$operation = $xmlEntry.UserData.Operation_New.Operation
    [string]$wmiNamespace = if ($operation -match 'ExecQuery') { $operation -replace '.* - (.*) : (.*)', '$1' }
    [string]$wmiQuery = if ($operation -match 'ExecQuery') { $operation -replace '.* - (.*) : (.*)', '$2' }
    [PSCustomObject] @{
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

function ConvertFrom-ProcessAuditEvent {
    <#
    .SYNOPSIS
        Turns one Security event 4688 into a record with the process ID, name, parent and command line.

    .PARAMETER AuditEvent
        An event object with TimeCreated and a ToXml() method, as Get-WinEvent returns.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [object]$AuditEvent
    )

    $xmlEvent = ([xml]$AuditEvent.ToXml()).Event
    $eventData = @{}
    foreach ($node in $xmlEvent.EventData.Data) {
        $eventData[$node.Name] = $node.InnerText
    }
    [string]$hexPid = $eventData['NewProcessId']
    [string]$processId = if ($hexPid.Length -gt 1) { [System.Convert]::ToInt64($hexPid, 16) } else { '' }
    [string]$process = $eventData['NewProcessName']
    [string]$processName = if ($process) {
        if ([System.IO.File]::Exists($process)) {
            [System.IO.Path]::GetFileName($process)
        } else {
            $process
        }
    } else {
        ''
    }
    [string]$parentProcessName = $eventData['ParentProcessName']
    [string]$rawCommandLine = $eventData['CommandLine']

    [PSCustomObject] @{
        TimeCreated       = $AuditEvent.TimeCreated.ToString('g')
        ProcessID         = $processId
        ProcessName       = $processName
        ParentProcessName = $parentProcessName
        CommandLine       = $rawCommandLine
    }
}

function ConvertTo-WmiUsageRow {
    <#
    .SYNOPSIS
        Joins WMI-Activity and Security process records on process ID and projects them onto the report columns.

    .DESCRIPTION
        Every WMI record is kept. A WMI record with no matching Security record produces one row
        with empty Security columns and $null Time Created; one with several matching Security
        records produces one row per match.

    .PARAMETER WmiRecords
        Records from ConvertFrom-WmiActivityEvent.

    .PARAMETER SecurityRecords
        Records from ConvertFrom-ProcessAuditEvent.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$WmiRecords,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$SecurityRecords
    )

    $index = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.List[object]]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($securityRecord in $SecurityRecords) {
        $key = [string]$securityRecord.ProcessID
        $bucket = $null
        if (-not $index.TryGetValue($key, [ref]$bucket)) {
            $bucket = [System.Collections.Generic.List[object]]::new()
            $index[$key] = $bucket
        }
        $bucket.Add($securityRecord)
    }

    $nullRight = [object[]]::new(1)
    foreach ($wmiRecord in $WmiRecords) {
        $bucket = $null
        if ($index.TryGetValue([string]$wmiRecord.ProcessID, [ref]$bucket)) {
            $securityMatches = $bucket
        } else {
            $securityMatches = $nullRight
        }
        foreach ($securityRecord in $securityMatches) {
            [pscustomobject] @{
                'Time Created'                    = if ($null -ne $securityRecord -and $null -ne $securityRecord.TimeCreated) { $securityRecord.TimeCreated.ToString() } else { $null }
                'Process ID'                      = $wmiRecord.ProcessID
                'Process Name'                    = if ($null -ne $securityRecord -and ([string]$securityRecord.ProcessName).Length -ge 1) { $securityRecord.ProcessName } else { $wmiRecord.ProcessName }
                'Operation'                       = $wmiRecord.Operation
                'WMI Namespace'                   = $wmiRecord.Namespace
                'WMI Query'                       = $wmiRecord.Query
                'WMI Operation Start Time'        = $wmiRecord.OperationStartTime
                'WMI Operation Stop Time'         = $wmiRecord.OperationStopTime
                'WMI Operation Elapsed Time (ms)' = $wmiRecord.OperationElapsedTime
                'Command Line'                    = if ($null -ne $securityRecord) { $securityRecord.CommandLine } else { $null }
                'Parent Process Name'             = if ($null -ne $securityRecord) { $securityRecord.ParentProcessName } else { $null }
            }
        }
    }
}

function Export-WmiUsageReport {
    <#
    .SYNOPSIS
        Writes the report rows to <OutputPath>\WMIUsage-<COMPUTERNAME>_<LogStartTime>.csv and .json.

    .PARAMETER OutputPath
        Folder that receives the two files. Must already exist.

    .PARAMETER Rows
        Report rows from ConvertTo-WmiUsageRow.

    .PARAMETER LogStartTime
        Start time of the capture, formatted yyyy-MM-dd_HH-mm.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$OutputPath,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Rows,

        [Parameter(Mandatory)]
        [string]$LogStartTime
    )

    # The script's ShouldProcess gate has already been answered; without these a -Confirm on
    # the script would prompt again for each file.
    $baseName = "WMIUsage-$env:COMPUTERNAME $LogStartTime".Replace(' ', '_')
    $Rows | Export-Csv -LiteralPath ([System.IO.Path]::Combine($OutputPath, "$baseName.csv")) -NoTypeInformation -Force -WhatIf:$false -Confirm:$false
    $Rows | ConvertTo-Json | Out-File -LiteralPath ([System.IO.Path]::Combine($OutputPath, "$baseName.json")) -WhatIf:$false -Confirm:$false
}

$startTime = Get-Date
$logStartTime = Get-Date -Date $startTime -Format 'yyyy-MM-dd_HH-mm'
$wmiTracingLog = 'Microsoft-Windows-WMI-Activity/Trace'

$approved = $false
try {
    $approved = $PSCmdlet.ShouldProcess($env:COMPUTERNAME, "Capture $DurationSeconds seconds of WMI activity and write the report")
} catch {
    # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
    throw
}
# Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end this run.
if (-not $approved) { return }

# The folder is chosen and created before the capture starts, so a bad folder fails before the
# trace log is cleared and auditing is changed.
$outputFolder = Resolve-SupportPath -Kind Support -Path $OutputPath
if (-not (Test-Path -LiteralPath $outputFolder -PathType Container)) {
    $null = New-Item -ItemType Directory -Path $outputFolder -Force -WhatIf:$false -Confirm:$false -ErrorAction Stop
}

# -Confirm was answered above, so the nested calls pass -Confirm:$false. Otherwise each would
# prompt again, and declining Stop-WmiTrace would leave the trace log and auditing on.
Start-WmiTrace -LogName $wmiTracingLog -Confirm:$false

Start-Sleep -Seconds $DurationSeconds

Stop-WmiTrace -LogName $wmiTracingLog -Confirm:$false

$wmiEventLog = Get-WinEvent -FilterHashtable @{Logname = $wmiTracingLog; StartTime = $startTime.AddHours(-2); ID = 11 } -Oldest
$securityEventLog = Get-WinEvent -FilterHashtable @{Logname = 'Security'; StartTime = $startTime.AddHours(-2); ID = 4688 } -Oldest

$wmiObjects = @($wmiEventLog | ForEach-Object { ConvertFrom-WmiActivityEvent -Entry $_ })
$securityObjects = @($securityEventLog | ForEach-Object { ConvertFrom-ProcessAuditEvent -AuditEvent $_ })

$reportRows = @(ConvertTo-WmiUsageRow -WmiRecords $wmiObjects -SecurityRecords $securityObjects)

Export-WmiUsageReport -OutputPath $outputFolder -Rows $reportRows -LogStartTime $logStartTime
