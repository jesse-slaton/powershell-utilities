#Requires -Version 7.0

<#
.SYNOPSIS
    Records WMI activity for a configurable number of seconds, matches it to the processes
    that made each call, and writes the result to a CSV file, a JSON file and the pipeline.

.DESCRIPTION
    Changes system state when run. In order, the script:

    - Disables and re-enables the Microsoft-Windows-WMI-Activity/Trace log, which clears it.
    - Sets processcreationincludecmdline_enabled = 1 (DWORD) under
      HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System\Audit, so process
      creation events record the command line (only if the Audit key already exists). This
      value is left in place.
    - Enables success auditing for the "Process Creation" subcategory with auditpol.exe, unless
      it is already on. The setting is read first, before the trace log is touched, from an
      auditpol.exe /backup file (its numeric setting value and subcategory GUID, which do not
      change with the display language); the temporary file is deleted afterwards. When the
      setting cannot be read, the script writes a warning naming the subcategory and leaves it
      as it is, so the report may lack Security-log details.
    - Waits the number of seconds given by -DurationSeconds (5 by default), then disables the
      WMI trace log and, only when this run turned it on, success auditing for that
      subcategory. Auditing that was already on before the run stays on.

    It then reads WMI-Activity event 11 and Security event 4688 from the last two hours,
    matches them on process ID (case-insensitively) and reports the time, process, WMI
    namespace and query, operation start, stop and elapsed time, command line and parent
    process. Every WMI operation is kept, with Security-log details where a match exists; a
    WMI operation that matches more than one Security event produces one row per match. The
    same rows are written to two files with the same base name:
    <output folder>\WMIUsage-<COMPUTERNAME>_<yyyy-MM-dd_HH-mm>.csv and
    <output folder>\WMIUsage-<COMPUTERNAME>_<yyyy-MM-dd_HH-mm>.json. The output folder is
    -OutputPath, else the machine SUPPORT_PATH variable, else the user's temp folder (the machine
    TEMP when running as SYSTEM); it is created when it does not exist. The rows are also
    written to the pipeline, one object per row. The incidental output that used to leak (the
    New-ItemProperty result and the status lines printed by wevtutil and auditpol.exe) is kept
    off the pipeline and written through Write-Verbose instead.

    Supports -WhatIf and -Confirm: the whole capture is one confirmed operation. Under -WhatIf,
    or when the prompt is declined, nothing is changed, read or written. Once the trace starts,
    the trace log, and process creation auditing when this run turned it on, are turned off
    again even when the capture fails or is stopped. A capture window with no WMI activity is not an error: it writes one warning,
    writes empty CSV and JSON files, and returns no rows.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same functions on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget), which sends the SupportPath module into the session so
    Resolve-SupportPath exists there. Each target blocks for -DurationSeconds while it
    captures, and -ThrottleLimit caps how many targets run at once; targets beyond the limit run
    in later waves, each capturing its own window, so the run takes about
    ceil(targets / ThrottleLimit) x DurationSeconds. A target that cannot be
    reached writes an error and the others still run. An error that would stop a local run is
    written as an error for that target; -ErrorAction Stop makes it stop the run. -WhatIf and
    -Confirm apply to each target: the preview or question names the target. The report rows
    are also written to the pipeline from a remote target, and each remote row carries
    PSComputerName set to the target.

.PARAMETER DurationSeconds
    Number of seconds to capture WMI activity, from 1 to 3600. Defaults to 5.

.PARAMETER OutputPath
    Folder that receives the CSV and JSON files. When blank, the machine SUPPORT_PATH variable
    is used, else the user's temp folder (the machine TEMP when running as SYSTEM). Created
    when it does not exist. With a remote target it must be a local full path on the target,
    such as D:\Reports; a UNC path cannot be reached from a remote session. Omit it (or pass an
    empty string) to use the target's SUPPORT_PATH or temp folder.

.PARAMETER ComputerName
    The computers to change over WinRM, or over SSH with -SSHTransport.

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
    The computers to change over SSH. Each may be written user@host.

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
    The most targets to connect to and run on at once. Defaults to 32.

.OUTPUTS
    PSCustomObject

    One object per report row, with these properties: Time Created, Process ID, Process Name,
    Operation, WMI Namespace, WMI Query, WMI Operation Start Time, WMI Operation Stop Time,
    WMI Operation Elapsed Time (ms), Command Line and Parent Process Name. With a remote
    target, each row also has PSComputerName set to the target.

.EXAMPLE
    .\Find-WMIPigs.ps1

    Run from an elevated PowerShell session while the suspected WMI-heavy process is busy.
    Writes the CSV and JSON files under the machine SUPPORT_PATH folder, or the temp folder
    when that variable is not set, and writes the report rows to the pipeline.

.EXAMPLE
    .\Find-WMIPigs.ps1 -DurationSeconds 30 -OutputPath 'D:\Reports'

    Records 30 seconds of WMI activity instead of the default 5 seconds, then writes the CSV
    and JSON files under D:\Reports and the report rows to the pipeline.

.EXAMPLE
    .\Find-WMIPigs.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential) -OutputPath 'D:\Reports'

    Captures 5 seconds of WMI activity on PC01 and PC02 over WinRM, on their PowerShell.7
    endpoint, and writes each report row to the pipeline with PSComputerName set to the
    target. Each target writes its own CSV and JSON files under D:\Reports on that target.

.NOTES
    Requires Windows and an elevated session on each computer it runs on (it writes HKLM, runs
    auditpol.exe and wevtutil, and reads the Security log). Only WMI calls made during the
    capture window set by -DurationSeconds are captured, because the trace log is cleared at
    the start. Process names for WMI calls without a matching Security event come from
    Get-Process, so a process that has exited shows no name.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Network/Find-WMIPigs/
#>

[CmdletBinding(DefaultParameterSetName = 'Local', SupportsShouldProcess = $true)]
param (
    [Parameter(Position = 0)]
    [ValidateRange(1, 3600)]
    [int]$DurationSeconds = 5,

    [Parameter(Position = 1)]
    [string]$OutputPath,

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

function Start-WmiTrace {
    <#
    .SYNOPSIS
        Clears and enables the WMI trace log and turns on process creation auditing.

    .PARAMETER Changed
        A hashtable that receives a TraceLog and an Auditing key, each set just before that change
        is made, so the cleanup undoes only what this run started.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [Parameter(Mandatory)]
        [string]$LogName,

        [hashtable]$Changed = @{}
    )

    # A non-interactive -Confirm makes ShouldProcess throw; end the run with an error instead of tracing anyway.
    $proceed = $false
    try {
        $proceed = $PSCmdlet.ShouldProcess($LogName, 'Clear and enable the trace log and enable process creation auditing')
    } catch {
        throw
    }
    if (-not $proceed) { return }

    # The setting is read before any change. Auditing that was already on is left on, and a setting
    # that cannot be read is neither turned on now nor turned off at the end.
    $processCreation = '{0CCE922B-69AE-11D9-BED3-505054503030}'
    $auditSettings = Get-AuditSuccessSetting -SubcategoryGuid $processCreation
    $enableAuditing = $false
    if (-not $auditSettings.ContainsKey($processCreation)) {
        Write-Warning "The Process Creation audit setting could not be read, so it is left as it is. The report has no Security-log details unless that auditing is already on."
    } elseif ($auditSettings[$processCreation]) {
        Write-Verbose 'Process Creation success auditing is already on; it is left on.'
    } else {
        $enableAuditing = $true
    }

    #Enable WMI Tracing Log
    $traceResult = wevtutil set-log "$LogName" /enabled:false 2>&1
    Write-Verbose "wevtutil: $($traceResult -join ' ')"
    if ($LASTEXITCODE -ne 0) { Write-Error "wevtutil set-log failed ($LASTEXITCODE): $($traceResult -join ' ')" }

    $Changed['TraceLog'] = $true
    $traceResult = Write-Output y | wevtutil set-log "$LogName" /enabled:true /quiet:true 2>&1 #Note that this will clear the WMI Tracing Log
    Write-Verbose "wevtutil: $($traceResult -join ' ')"
    if ($LASTEXITCODE -ne 0) { Write-Error "wevtutil set-log failed ($LASTEXITCODE): $($traceResult -join ' ')" }

    #enable audit process tracking in the security event log
    $auditKey = 'hklm:\software\microsoft\windows\currentversion\policies\system\audit'
    $registryResult = Get-Item -Path $auditKey | New-ItemProperty -Name processcreationincludecmdline_enabled -Value 1 -PropertyType dword -Force
    Write-Verbose "New-ItemProperty: $registryResult"
    if ($enableAuditing) {
        # The GUID names the subcategory in every display language.
        $Changed['Auditing'] = $true
        $auditResult = auditpol.exe /set /subcategory:"$processCreation" /success:enable 2>&1
        Write-Verbose "auditpol.exe: $($auditResult -join ' ')"
        if ($LASTEXITCODE -ne 0) { Write-Error "auditpol.exe failed ($LASTEXITCODE): $($auditResult -join ' ')" }
    }
}

function Stop-WmiTrace {
    <#
    .SYNOPSIS
        Disables the WMI trace log and turns off process creation auditing.

    .PARAMETER Undo
        The changes to undo: TraceLog, Auditing or both (the default).
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [Parameter(Mandatory)]
        [string]$LogName,

        [ValidateSet('TraceLog', 'Auditing')]
        [string[]]$Undo = @('TraceLog', 'Auditing')
    )

    # A non-interactive -Confirm makes ShouldProcess throw; end the run with an error instead of leaving auditing on.
    $proceed = $false
    try {
        $proceed = $PSCmdlet.ShouldProcess($LogName, 'Disable the trace log and process creation auditing')
    } catch {
        throw
    }
    if (-not $proceed) { return }

    # Auditing is turned off in a finally: under -ErrorAction Stop a failed trace-log command
    # throws, and auditing must still be turned off before that error ends the run.
    try {
        if ($Undo -contains 'TraceLog') {
            $traceResult = wevtutil set-log "$LogName" /enabled:false 2>&1
            Write-Verbose "wevtutil: $($traceResult -join ' ')"
            if ($LASTEXITCODE -ne 0) { Write-Error "wevtutil set-log failed ($LASTEXITCODE): $($traceResult -join ' ')" }
        }
    } finally {
        if ($Undo -contains 'Auditing') {
            $auditResult = auditpol.exe /set /subcategory:'{0CCE922B-69AE-11D9-BED3-505054503030}' /success:disable 2>&1
            Write-Verbose "auditpol.exe: $($auditResult -join ' ')"
            if ($LASTEXITCODE -ne 0) { Write-Error "auditpol.exe failed ($LASTEXITCODE): $($auditResult -join ' ')" }
        }
    }
}

function ConvertFrom-WmiActivityEvent {
    <#
    .SYNOPSIS
        Turns one WMI-Activity event 11 into a record with the client process, operation, namespace, query and timing.

    .PARAMETER Entry
        An event object with a ToXml() method, as Get-WinEvent returns.

    .PARAMETER ProcessNameCache
        A hashtable that caches process names by process ID for one capture run, so repeated
        events share one lookup and a process that has already exited is remembered as empty
        instead of throwing again. Invoke-WmiActivityCapture creates one per run and passes it.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [object]$Entry,

        [Parameter(Mandatory)]
        [hashtable]$ProcessNameCache
    )

    $xmlEntry = ([xml]$Entry.ToXml()).Event
    [string]$clientProcessId = $xmlEntry.UserData.Operation_New.ClientProcessId

    [string]$processName = ''
    if ($ProcessNameCache.ContainsKey($clientProcessId)) {
        $processName = $ProcessNameCache[$clientProcessId]
    } else {
        try {
            $processName = (Get-Process -Id $clientProcessId -ErrorAction Stop).Path | Split-Path -Leaf -Resolve
        } catch {
            $processName = ''
        }
        $ProcessNameCache[$clientProcessId] = $processName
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

function Invoke-WmiActivityCapture {
    <#
    .SYNOPSIS
        Captures WMI activity for -DurationSeconds and writes the report rows to the pipeline and to two files.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [ValidateRange(1, 3600)]
        [int]$DurationSeconds = 5,

        [string]$OutputPath
    )

    $startTime = Get-Date
    $logStartTime = Get-Date -Date $startTime -Format 'yyyy-MM-dd_HH-mm'
    $wmiTracingLog = 'Microsoft-Windows-WMI-Activity/Trace'
    # One cache per run: in a caller's -Session the wrapper runs at global scope, and a cache
    # there would outlive this run and name a later PID from an earlier owner.
    $processNameCache = @{}

    # With several remote targets, the preview and the question have to say which one they mean.
    $changeTarget = $env:COMPUTERNAME
    if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget += " on $([Environment]::MachineName)" }

    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($changeTarget, "Capture $DurationSeconds seconds of WMI activity and write the report")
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

    # -Confirm was answered above, so the nested calls pass -Confirm:$false. Stop-WmiTrace runs in
    # a finally so the log and auditing are turned off even when the capture fails or is stopped,
    # and it undoes only the changes Start-WmiTrace reached: auditing that an administrator had
    # already turned on stays on when this run failed before turning it on.
    $changed = @{}
    try {
        Start-WmiTrace -LogName $wmiTracingLog -Changed $changed -Confirm:$false
        Start-Sleep -Seconds $DurationSeconds
    } finally {
        if ($changed.Count -gt 0) {
            Stop-WmiTrace -LogName $wmiTracingLog -Undo @($changed.Keys) -Confirm:$false
        }
    }

    # An empty capture is not an error: Get-WinEvent reports "no events" with
    # NoMatchingEventsFound, which becomes zero events (and a warning) instead of terminating
    # under -ErrorAction Stop. Any other Get-WinEvent error still surfaces.
    $wmiEventLog = @()
    try {
        $wmiEventLog = @(Get-WinEvent -FilterHashtable @{Logname = $wmiTracingLog; StartTime = $startTime.AddHours(-2); ID = 11 } -Oldest -ErrorAction Stop)
    } catch {
        if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') {
            $wmiEventLog = @()
            Write-Warning 'No WMI activity was captured during the capture window, so the report is empty.'
        } else {
            throw
        }
    }

    $securityEventLog = @()
    try {
        $securityEventLog = @(Get-WinEvent -FilterHashtable @{Logname = 'Security'; StartTime = $startTime.AddHours(-2); ID = 4688 } -Oldest -ErrorAction Stop)
    } catch {
        if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') {
            $securityEventLog = @()
        } else {
            throw
        }
    }

    $wmiObjects = @($wmiEventLog | ForEach-Object { ConvertFrom-WmiActivityEvent -Entry $_ -ProcessNameCache $processNameCache })
    $securityObjects = @($securityEventLog | ForEach-Object { ConvertFrom-ProcessAuditEvent -AuditEvent $_ })

    $reportRows = @(ConvertTo-WmiUsageRow -WmiRecords $wmiObjects -SecurityRecords $securityObjects)

    Export-WmiUsageReport -OutputPath $outputFolder -Rows $reportRows -LogStartTime $logStartTime

    # The rows are also written to the pipeline (decision 4). Remote rows carry PSComputerName,
    # added by Invoke-Command on the way back.
    $reportRows
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    # The remote path sends SupportPath with -Module instead, so a target needs nothing installed.
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/SupportPath/SupportPath.psd1') -ErrorAction Stop
    Invoke-WmiActivityCapture @PSBoundParameters
} else {
    # On a target, the current location is the connecting user's own folder, so the output folder
    # must be a local full path there. A blank -OutputPath means "not given": the target's
    # Resolve-SupportPath fills it in.
    if ($PSBoundParameters.ContainsKey('OutputPath') -and -not [string]::IsNullOrWhiteSpace($PSBoundParameters['OutputPath']) -and $PSBoundParameters['OutputPath'] -notmatch '^[A-Za-z]:[\\/]') {
        # ThrowTerminatingError, not throw: under -ErrorAction SilentlyContinue a plain throw outside a
        # try goes on to the next statement, and the target would be reached with the refused path.
        $refusal = "With a remote target, -OutputPath must be a local full path on the target, such as D:\Reports (a UNC path cannot be reached from a remote session), not '$($PSBoundParameters['OutputPath'])'."
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.ArgumentException]::new($refusal), 'RemoteTargetArgumentRefused', [System.Management.Automation.ErrorCategory]::InvalidArgument, $null))
    }
    if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
        # This script requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
        # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
        $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
    }
    # The target receives the functions as text, so it needs nothing that exists only here. The
    # SupportPath module travels with -Module, so Resolve-SupportPath exists on the target.
    $probe = [scriptblock]::Create(@"
param([hashtable]`$Arguments)
Set-StrictMode -Version 3.0
function Get-AuditSuccessSetting {${function:Get-AuditSuccessSetting}}
function Start-WmiTrace {${function:Start-WmiTrace}}
function Stop-WmiTrace {${function:Stop-WmiTrace}}
function ConvertFrom-WmiActivityEvent {${function:ConvertFrom-WmiActivityEvent}}
function ConvertFrom-ProcessAuditEvent {${function:ConvertFrom-ProcessAuditEvent}}
function ConvertTo-WmiUsageRow {${function:ConvertTo-WmiUsageRow}}
function Export-WmiUsageReport {${function:Export-WmiUsageReport}}
function Invoke-WmiActivityCapture {${function:Invoke-WmiActivityCapture}}
Invoke-WmiActivityCapture @Arguments
"@)
    # The target does not see -WhatIf, -Confirm, -ErrorAction or the preferences behind them, so
    # the values in effect here are sent. Like a local run, it asks when $ConfirmPreference is
    # Medium or lower, and a failed trace or audit command stops it under -ErrorAction Stop.
    $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium'; ErrorAction = "$ErrorActionPreference" }
    foreach ($name in 'DurationSeconds', 'OutputPath') {
        if ($PSBoundParameters.ContainsKey($name)) { $arguments[$name] = $PSBoundParameters[$name] }
    }
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -Module (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/SupportPath/SupportPath.psd1') -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
