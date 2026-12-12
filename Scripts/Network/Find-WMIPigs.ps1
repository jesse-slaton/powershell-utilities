<#
.SYNOPSIS
    Records five seconds of WMI activity, matches it to the processes that made each call,
    and writes the result to a CSV file and a JSON file.

.DESCRIPTION
    Changes system state when run. In order, the script:

    - Disables and re-enables the Microsoft-Windows-WMI-Activity/Trace log, which clears it.
    - Sets processcreationincludecmdline_enabled = 1 (DWORD) under
      HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System\Audit, so process
      creation events record the command line (only if the Audit key already exists). This
      value is left in place.
    - Enables success auditing for the "Process Creation" and "Process Termination"
      subcategories with auditpol.exe.
    - Waits 5 seconds, then disables the WMI trace log and disables success auditing for
      both subcategories. Earlier settings are not restored: auditing ends up disabled
      even if it was enabled before the script ran.

    It then reads WMI-Activity event 11 and Security events 4688 and 4689 from the last two
    hours, joins them on process ID with the bundled Join-Object function (every WMI
    operation is kept, with Security-log details where a match exists), and reports the
    time, process, WMI namespace and query, operation start, stop and elapsed time, command
    line and parent process. The same rows are written to two files with the same base name:
    C:\DesktopSupportTools\WMIUsage-<COMPUTERNAME>_<yyyy-MM-dd_HH-mm>.csv and
    C:\DesktopSupportTools\WMIUsage-<COMPUTERNAME>_<yyyy-MM-dd_HH-mm>.json. The rows are
    not written to the pipeline. The only pipeline output is the New-ItemProperty result for
    the registry value and the status lines printed by the four auditpol.exe calls.

.EXAMPLE
    .\Find-WMIPigs.ps1

    Run from an elevated PowerShell session while the suspected WMI-heavy process is busy.
    Writes the CSV and JSON files under C:\DesktopSupportTools.

.NOTES
    Requires Windows and an elevated session (it writes HKLM, runs auditpol.exe and
    wevtutil, and reads the Security log). C:\DesktopSupportTools must already exist, or
    the CSV and JSON exports fail. Only WMI calls made during the 5-second window are captured,
    because the trace log is cleared at the start. Process names for WMI calls without a
    matching Security event come from Get-Process, so a process that has exited shows no
    name. Join-Object is third-party code (see its own help for the source).
#>

[CmdletBinding()]
param ()

# The comment-based help above describes this script, not the function below.
function Join-Object {
    <#
    .SYNOPSIS
        Join data from two sets of objects based on a common value

    .DESCRIPTION
        Join data from two sets of objects based on a common value

        For more details, see the accompanying blog post:
            http://ramblingcookiemonster.github.io/Join-Object/

        For even more details,  see the original code and discussions that this borrows from:
            Dave Wyatt's Join-Object - http://powershell.org/wp/forums/topic/merging-very-large-collections
            Lucio Silveira's Join-Object - http://blogs.msdn.com/b/powershell/archive/2012/07/13/join-object.aspx

    .PARAMETER Left
        'Left' collection of objects to join.  You can use the pipeline for Left.

        The objects in this collection should be consistent.
        We look at the properties on the first object for a baseline.

    .PARAMETER Right
        'Right' collection of objects to join.

        The objects in this collection should be consistent.
        We look at the properties on the first object for a baseline.

    .PARAMETER LeftJoinProperty
        Property on Left collection objects that we match up with RightJoinProperty on the Right collection

    .PARAMETER RightJoinProperty
        Property on Right collection objects that we match up with LeftJoinProperty on the Left collection

    .PARAMETER LeftProperties
        One or more properties to keep from Left.  Default is to keep all Left properties (*).

        Each property can:
            - Be a plain property name like "Name"
            - Contain wildcards like "*"
            - Be a hashtable like @{Name="Product Name";Expression={$_.Name}}.
                 Name is the output property name
                 Expression is the property value ($_ as the current object)

                 Alternatively, use the Suffix or Prefix parameter to avoid collisions
                 Each property using this hashtable syntax will be excluded from suffixes and prefixes

    .PARAMETER RightProperties
        One or more properties to keep from Right.  Default is to keep all Right properties (*).

        Each property can:
            - Be a plain property name like "Name"
            - Contain wildcards like "*"
            - Be a hashtable like @{Name="Product Name";Expression={$_.Name}}.
                 Name is the output property name
                 Expression is the property value ($_ as the current object)

                 Alternatively, use the Suffix or Prefix parameter to avoid collisions
                 Each property using this hashtable syntax will be excluded from suffixes and prefixes

    .PARAMETER Prefix
        If specified, prepend Right object property names with this prefix to avoid collisions

        Example:
            Property Name                   = 'Name'
            Suffix                          = 'j_'
            Resulting Joined Property Name  = 'j_Name'

    .PARAMETER Suffix
        If specified, append Right object property names with this suffix to avoid collisions

        Example:
            Property Name                   = 'Name'
            Suffix                          = '_j'
            Resulting Joined Property Name  = 'Name_j'

    .PARAMETER Type
        Type of join.  Default is AllInLeft.

        AllInLeft will have all elements from Left at least once in the output, and might appear more than once
          if the where clause is true for more than one element in right, Left elements with matches in Right are
          preceded by elements with no matches.
          SQL equivalent: outer left join (or simply left join)

        AllInRight is similar to AllInLeft.

        OnlyIfInBoth will cause all elements from Left to be placed in the output, only if there is at least one
          match in Right.
          SQL equivalent: inner join (or simply join)

        AllInBoth will have all entries in right and left in the output. Specifically, it will have all entries
          in right with at least one match in left, followed by all entries in Right with no matches in left,
          followed by all entries in Left with no matches in Right.
          SQL equivalent: full join

    .EXAMPLE
        #
        #Define some input data.

        $l = 1..5 | Foreach-Object {
            [pscustomobject]@{
                Name = "jsmith$_"
                Birthday = (Get-Date).adddays(-1)
            }
        }

        $r = 4..7 | Foreach-Object{
            [pscustomobject]@{
                Department = "Department $_"
                Name = "Department $_"
                Manager = "jsmith$_"
            }
        }

        #We have a name and Birthday for each manager, how do we find their department, using an inner join?
        Join-Object -Left $l -Right $r -LeftJoinProperty Name -RightJoinProperty Manager -Type OnlyIfInBoth -RightProperties Department

            # Name    Birthday             Department
            # ----    --------             ----------
            # jsmith4 4/14/2015 3:27:22 PM Department 4
            # jsmith5 4/14/2015 3:27:22 PM Department 5

    .EXAMPLE
        #
        #Define some input data.

        $l = 1..5 | Foreach-Object {
            [pscustomobject]@{
                Name = "jsmith$_"
                Birthday = (Get-Date).adddays(-1)
            }
        }

        $r = 4..7 | Foreach-Object{
            [pscustomobject]@{
                Department = "Department $_"
                Name = "Department $_"
                Manager = "jsmith$_"
            }
        }

        #We have a name and Birthday for each manager, how do we find all related department data, even if there are conflicting properties?
        $l | Join-Object -Right $r -LeftJoinProperty Name -RightJoinProperty Manager -Type AllInLeft -Prefix j_

            # Name    Birthday             j_Department j_Name       j_Manager
            # ----    --------             ------------ ------       ---------
            # jsmith1 4/14/2015 3:27:22 PM
            # jsmith2 4/14/2015 3:27:22 PM
            # jsmith3 4/14/2015 3:27:22 PM
            # jsmith4 4/14/2015 3:27:22 PM Department 4 Department 4 jsmith4
            # jsmith5 4/14/2015 3:27:22 PM Department 5 Department 5 jsmith5

    .EXAMPLE
        #
        #Hey!  You know how to script right?  Can you merge these two CSVs, where Path1's IP is equal to Path2's IP_ADDRESS?

        #Get CSV data
        $s1 = Import-CSV $Path1
        $s2 = Import-CSV $Path2

        #Merge the data, using a full outer join to avoid omitting anything, and export it
        Join-Object -Left $s1 -Right $s2 -LeftJoinProperty IP_ADDRESS -RightJoinProperty IP -Prefix 'j_' -Type AllInBoth |
            Export-CSV $MergePath -NoTypeInformation

    .EXAMPLE
        #
        # "Hey Warren, we need to match up SSNs to Active Directory users, and check if they are enabled or not.
        #  I'll e-mail you an unencrypted CSV with all the SSNs from gmail, what could go wrong?"

        # Import some SSNs.
        $SSNs = Import-CSV -Path D:\SSNs.csv

        #Get AD users, and match up by a common value, samaccountname in this case:
        Get-ADUser -Filter "samaccountname -like 'wframe*'" |
            Join-Object -LeftJoinProperty samaccountname -Right $SSNs `
                        -RightJoinProperty samaccountname -RightProperties ssn `
                        -LeftProperties samaccountname, enabled, objectclass

    .NOTES
        This borrows from:
            Dave Wyatt's Join-Object - http://powershell.org/wp/forums/topic/merging-very-large-collections/
            Lucio Silveira's Join-Object - http://blogs.msdn.com/b/powershell/archive/2012/07/13/join-object.aspx

        Changes:
            Always display full set of properties
            Display properties in order (left first, right second)
            If specified, add suffix or prefix to right object property names to avoid collisions
            Use a hashtable rather than ordereddictionary (avoid case sensitivity)

    .LINK
        http://ramblingcookiemonster.github.io/Join-Object/

    .FUNCTIONALITY
        PowerShell Language

    #>
    [CmdletBinding()]
    Param
    (
        [Parameter(Mandatory = $true,
            ValueFromPipeLine = $true)]
        [object[]] $Left,

        # List to join with $Left
        [Parameter(Mandatory = $true)]
        [object[]] $Right,

        [Parameter(Mandatory = $true)]
        [string] $LeftJoinProperty,

        [Parameter(Mandatory = $true)]
        [string] $RightJoinProperty,

        [object[]]$LeftProperties = '*',

        # Properties from $Right we want in the output.
        # Like LeftProperties, each can be a plain name, wildcard or hashtable. See the LeftProperties comments.
        [object[]]$RightProperties = '*',

        [validateset( 'AllInLeft', 'OnlyIfInBoth', 'AllInBoth', 'AllInRight')]
        [Parameter(Mandatory = $false)]
        [string]$Type = 'AllInLeft',

        [string]$Prefix,
        [string]$Suffix
    )
    Begin {
        function AddItemProperties($item, $properties, $hash) {
            if ($null -eq $item) {
                return
            }

            foreach ($property in $properties) {
                $propertyHash = $property -as [hashtable]
                if ($null -ne $propertyHash) {
                    $hashName = $propertyHash["name"] -as [string]
                    $expression = $propertyHash["expression"] -as [scriptblock]

                    $expressionValue = $expression.Invoke($item)[0]

                    $hash[$hashName] = $expressionValue
                } else {
                    foreach ($itemProperty in $item.psobject.Properties) {
                        if ($itemProperty.Name -like $property) {
                            $hash[$itemProperty.Name] = $itemProperty.Value
                        }
                    }
                }
            }
        }

        function TranslateProperties {
            [cmdletbinding()]
            param(
                [object[]]$Properties,
                [psobject]$RealObject,
                [string]$Side)

            foreach ($Prop in $Properties) {
                $propertyHash = $Prop -as [hashtable]
                if ($null -ne $propertyHash) {
                    $hashName = $propertyHash["name"] -as [string]
                    $expression = $propertyHash["expression"] -as [scriptblock]

                    $ScriptString = $expression.tostring()
                    if ($ScriptString -notmatch 'param\(') {
                        Write-Verbose "Property '$HashName'`: Adding param(`$_) to scriptblock '$ScriptString'"
                        $Expression = [ScriptBlock]::Create("param(`$_)`n $ScriptString")
                    }

                    $Output = @{Name = $HashName; Expression = $Expression }
                    Write-Verbose "Found $Side property hash with name $($Output.Name), expression:`n$($Output.Expression | out-string)"
                    $Output
                } else {
                    foreach ($ThisProp in $RealObject.psobject.Properties) {
                        if ($ThisProp.Name -like $Prop) {
                            Write-Verbose "Found $Side property '$($ThisProp.Name)'"
                            $ThisProp.Name
                        }
                    }
                }
            }
        }

        function WriteJoinObjectOutput($leftItem, $rightItem, $leftProperties, $rightProperties) {
            $properties = @{ }

            AddItemProperties $leftItem $leftProperties $properties
            AddItemProperties $rightItem $rightProperties $properties

            New-Object psobject -Property $properties
        }

        #Translate variations on calculated properties.  Doing this once shouldn't affect perf too much.
        foreach ($Prop in @($LeftProperties + $RightProperties)) {
            if ($Prop -as [hashtable]) {
                foreach ($variation in ('n', 'label', 'l')) {
                    if (-not $Prop.ContainsKey('Name') ) {
                        if ($Prop.ContainsKey($variation) ) {
                            $Prop.Add('Name', $Prop[$Variation])
                        }
                    }
                }
                if (-not $Prop.ContainsKey('Name') -or $Prop['Name'] -like $null ) {
                    Throw "Property is missing a name`n. This should be in calculated property format, with a Name and an Expression:`n@{Name='Something';Expression={`$_.Something}}`nAffected property:`n$($Prop | out-string)"
                }

                if (-not $Prop.ContainsKey('Expression') ) {
                    if ($Prop.ContainsKey('E') ) {
                        $Prop.Add('Expression', $Prop['E'])
                    }
                }

                if (-not $Prop.ContainsKey('Expression') -or $Prop['Expression'] -like $null ) {
                    Throw "Property is missing an expression`n. This should be in calculated property format, with a Name and an Expression:`n@{Name='Something';Expression={`$_.Something}}`nAffected property:`n$($Prop | out-string)"
                }
            }
        }

        $leftHash = @{ }
        $rightHash = @{ }

        # Hashtable keys can't be null; we'll use any old object reference as a placeholder if needed.
        $nullKey = New-Object psobject

        $bound = $PSBoundParameters.keys -contains "InputObject"
        if (-not $bound) {
            [System.Collections.ArrayList]$LeftData = @()
        }
    }
    Process {
        #We pull all the data for comparison later, no streaming
        if ($bound) {
            $LeftData = $Left
        } Else {
            foreach ($Object in $Left) {
                [void]$LeftData.add($Object)
            }
        }
    }
    End {
        foreach ($item in $Right) {
            $key = $item.$RightJoinProperty

            if ($null -eq $key) {
                $key = $nullKey
            }

            $bucket = $rightHash[$key]

            if ($null -eq $bucket) {
                $bucket = New-Object System.Collections.ArrayList
                $rightHash.Add($key, $bucket)
            }

            $null = $bucket.Add($item)
        }

        foreach ($item in $LeftData) {
            $key = $item.$LeftJoinProperty

            if ($null -eq $key) {
                $key = $nullKey
            }

            $bucket = $leftHash[$key]

            if ($null -eq $bucket) {
                $bucket = New-Object System.Collections.ArrayList
                $leftHash.Add($key, $bucket)
            }

            $null = $bucket.Add($item)
        }

        $LeftProperties = TranslateProperties -Properties $LeftProperties -Side 'Left' -RealObject $LeftData[0]
        $RightProperties = TranslateProperties -Properties $RightProperties -Side 'Right' -RealObject $Right[0]

        #I prefer ordered output. Left properties first.
        [string[]]$AllProps = $LeftProperties

        #Handle prefixes, suffixes, and building AllProps with Name only
        $RightProperties = foreach ($RightProp in $RightProperties) {
            if (-not ($RightProp -as [Hashtable])) {
                Write-Verbose "Transforming property $RightProp to $Prefix$RightProp$Suffix"
                @{
                    Name       = "$Prefix$RightProp$Suffix"
                    Expression = [scriptblock]::create("param(`$_) `$_.'$RightProp'")
                }
                $AllProps += "$Prefix$RightProp$Suffix"
            } else {
                Write-Verbose "Skipping transformation of calculated property with name $($RightProp.Name), expression:`n$($RightProp.Expression | out-string)"
                $AllProps += [string]$RightProp["Name"]
                $RightProp
            }
        }

        $AllProps = $AllProps | Select-Object -Unique

        Write-Verbose "Combined set of properties: $($AllProps -join ', ')"

        foreach ( $entry in $leftHash.GetEnumerator() ) {
            $key = $entry.Key
            $leftBucket = $entry.Value

            $rightBucket = $rightHash[$key]

            if ($null -eq $rightBucket) {
                if ($Type -eq 'AllInLeft' -or $Type -eq 'AllInBoth') {
                    foreach ($leftItem in $leftBucket) {
                        WriteJoinObjectOutput $leftItem $null $LeftProperties $RightProperties | Select-Object $AllProps
                    }
                }
            } else {
                foreach ($leftItem in $leftBucket) {
                    foreach ($rightItem in $rightBucket) {
                        WriteJoinObjectOutput $leftItem $rightItem $LeftProperties $RightProperties | Select-Object $AllProps
                    }
                }
            }
        }

        if ($Type -eq 'AllInRight' -or $Type -eq 'AllInBoth') {
            foreach ($entry in $rightHash.GetEnumerator()) {
                $key = $entry.Key
                $rightBucket = $entry.Value

                $leftBucket = $leftHash[$key]

                if ($null -eq $leftBucket) {
                    foreach ($rightItem in $rightBucket) {
                        WriteJoinObjectOutput $null $rightItem $LeftProperties $RightProperties | Select-Object $AllProps
                    }
                }
            }
        }
    }
}

function Start-WmiTrace {
    <#
    .SYNOPSIS
        Clears and enables the WMI trace log and turns on process creation and termination auditing.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [Parameter(Mandatory)]
        [string]$LogName
    )

    # A non-interactive -Confirm makes ShouldProcess throw; stop instead of tracing anyway.
    try {
        $proceed = $PSCmdlet.ShouldProcess($LogName, 'Clear and enable the trace log and enable process creation and termination auditing')
    } catch {
        Write-Error -ErrorRecord $_
        return
    }
    if (-not $proceed) { return }

    #Enable WMI Tracing Log
    wevtutil set-log "$LogName" /enabled:false
    Write-Output y | wevtutil set-log "$LogName" /enabled:true /quiet:true #Note that this will clear the WMI Tracing Log

    #enable audit process tracking in the security event log
    $auditKey = 'hklm:\software\microsoft\windows\currentversion\policies\system\audit'
    Get-Item $auditKey | New-ItemProperty -Name processcreationincludecmdline_enabled -Value 1 -PropertyType dword -Force
    auditpol.exe /set /subcategory:"process creation" /success:enable
    auditpol.exe /set /subcategory:"process termination" /success:enable
}

function Stop-WmiTrace {
    <#
    .SYNOPSIS
        Disables the WMI trace log and turns off process creation and termination auditing.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [Parameter(Mandatory)]
        [string]$LogName
    )

    # A non-interactive -Confirm makes ShouldProcess throw; stop instead of leaving auditing on.
    try {
        $proceed = $PSCmdlet.ShouldProcess($LogName, 'Disable the trace log and process creation and termination auditing')
    } catch {
        Write-Error -ErrorRecord $_
        return
    }
    if (-not $proceed) { return }

    wevtutil set-log "$LogName" /enabled:false
    auditpol.exe /set /subcategory:"process creation" /success:disable
    auditpol.exe /set /subcategory:"process termination" /success:disable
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
    [string]$processName = try { (Get-Process -Id $clientProcessId -ErrorAction Stop).Path | Split-Path -Leaf -Resolve } catch { }
    [DateTime]$operationStartTime = $xmlEntry.System.TimeCreated.SystemTime
    # The attributes are strings; add them as numbers, or "10" + "5" becomes "105".
    [Int64]$operationCpuTicks = [Int64]$xmlEntry.System.Execution.KernelTime + [Int64]$xmlEntry.System.Execution.UserTime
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
        Turns one Security event 4688 or 4689 into a record with the process ID, name, parent and command line.

    .PARAMETER AuditEvent
        An event object with TimeCreated and a ToXml() method, as Get-WinEvent returns.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [object]$AuditEvent
    )

    $xmlEvent = ([xml]$AuditEvent.ToXml()).Event
    $dateTime = ($AuditEvent.TimeCreated | Get-Date -Format g)
    [string]$hexPid = ($xmlEvent.EventData.Data | Where-Object { $_.Name -eq 'NewProcessId' } | Select-Object '#text').'#text'
    [string]$processId = if ($hexPid.Length -gt 1) { [System.Convert]::ToInt64($hexPid, 16) }
    [string]$process = ($xmlEvent.EventData.Data | Where-Object { $_.Name -eq 'NewProcessName' } | Select-Object '#text').'#text'
    [string]$processName = if ($process) { try { $process | Split-Path -Leaf -Resolve -ErrorAction Stop } catch { $process } }
    [string]$parentProcessName = ($xmlEvent.EventData.Data | Where-Object { $_.Name -eq 'ParentProcessName' } | Select-Object '#text').'#text'
    [string]$rawCommandLine = ($xmlEvent.EventData.Data | Where-Object { $_.Name -eq 'CommandLine' } | Select-Object '#text').'#text'

    [PSCustomObject] @{
        TimeCreated       = $dateTime
        ProcessID         = $processId
        ProcessName       = $processName
        ParentProcessName = $parentProcessName
        CommandLine       = $rawCommandLine
    }
}

function ConvertTo-WmiUsageRow {
    <#
    .SYNOPSIS
        Projects joined WMI and Security records onto the report columns written to the CSV and JSON files.

    .PARAMETER CombinedObject
        Output of Join-Object over the WMI records (left) and Security records (right, prefixed sec_).
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$CombinedObject
    )

    $CombinedObject | Select-Object -Property @(
        @{Name = 'Time Created'; Expression = { $_.sec_TimeCreated.ToString() } },
        @{Name = 'Process ID'; Expression = { $_.ProcessID } },
        @{Name = 'Process Name'; Expression = { if ($_.Sec_ProcessName.Length -ge 1) { $_.Sec_ProcessName } else { $_.ProcessName } } },
        'Operation',
        @{Name = 'WMI Namespace'; Expression = { $_.Namespace } },
        @{Name = 'WMI Query'; Expression = { $_.Query } },
        @{Name = 'WMI Operation Start Time'; Expression = { $_.OperationStartTime } },
        @{Name = 'WMI Operation Stop Time'; Expression = { $_.OperationStopTime } },
        @{Name = 'WMI Operation Elapsed Time (ms)'; Expression = { $_.OperationElapsedTime } },
        @{Name = 'Command Line'; Expression = { $_.sec_CommandLine } },
        @{Name = 'Parent Process Name'; Expression = { $_.sec_ParentProcessName } }
    )
}

function Export-WmiUsageReport {
    <#
    .SYNOPSIS
        Writes the report rows to C:\DesktopSupportTools\WMIUsage-<COMPUTERNAME>_<LogStartTime>.csv and .json.

    .PARAMETER CombinedObject
        Output of Join-Object over the WMI records (left) and Security records (right, prefixed sec_).

    .PARAMETER LogStartTime
        Start time of the capture, formatted yyyy-MM-dd_HH-mm.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$CombinedObject,

        [Parameter(Mandatory)]
        [string]$LogStartTime
    )

    $rows = @(ConvertTo-WmiUsageRow -CombinedObject $CombinedObject)
    $rows | Export-Csv -Path ("C:\DesktopSupportTools\WMIUsage-$env:COMPUTERNAME $LogStartTime.csv").Replace(' ', '_') -NoTypeInformation -Force
    $rows | ConvertTo-Json | Out-File -FilePath ("C:\DesktopSupportTools\WMIUsage-$env:COMPUTERNAME $LogStartTime.json").Replace(' ', '_')
}

$StartTime = Get-Date
$LogStartTime = Get-Date $StartTime -Format 'yyyy-MM-dd_HH-mm'
$WMITracingLog = 'Microsoft-Windows-WMI-Activity/Trace'
Start-WmiTrace -LogName $WMITracingLog

Start-Sleep -Seconds 5

Stop-WmiTrace -LogName $WMITracingLog

$WMIEventLog = Get-WinEvent -FilterHashtable @{Logname = $WMITracingLog; StartTime = $StartTime.AddHours(-2); ID = 11 } -Oldest
$SecurityEventLog = Get-WinEvent -FilterHashtable @{Logname = 'Security'; StartTime = $StartTime.AddHours(-2); ID = 4688, 4689 } -Oldest

$WMIObjects = @($WMIEventLog | ForEach-Object { ConvertFrom-WmiActivityEvent -Entry $_ })
$SecurityObjects = @($SecurityEventLog | ForEach-Object { ConvertFrom-ProcessAuditEvent -AuditEvent $_ })

$JoinParams = @{
    Left              = $WMIObjects
    Right             = $SecurityObjects
    LeftJoinProperty  = 'ProcessID'
    RightJoinProperty = 'ProcessID'
    LeftProperties    = '*'
    RightProperties   = '*'
    Prefix            = 'sec_'
    Type              = 'AllInLeft'
}

$CombinedObject = Join-Object @JoinParams

Export-WmiUsageReport -CombinedObject $CombinedObject -LogStartTime $LogStartTime
