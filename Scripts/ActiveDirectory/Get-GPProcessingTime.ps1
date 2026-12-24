#Requires -Version 7.0

function Get-GPProcessingTime {
    <#
.Synopsis
   Get Group Policy Processing time from the Group Policy event log on local and remote computers
.DESCRIPTION
   The Get-GPProcessingTime cmdlet gets Group Policy processing time for the user and computer related
   Group Policies that are processed on the specified computer(s).

   The last user and computer Group Policy processing event is used.

   With no target parameter it reads this computer's log, without remoting. With
   -ComputerName (WinRM, or SSH with -SSHTransport), -HostName (SSH) or -Session it sends
   itself to each target through Invoke-ScriptOnTarget (Modules/RemoteTarget), reads and
   parses the target's own log there, and returns one row per target with PSComputerName
   set. Over WinRM it uses the PowerShell.7 endpoint unless -ConfigurationName names another.

   Remote reads used to go over the Event Log RPC service (Get-WinEvent -ComputerName) after
   a ping; they now go over PowerShell remoting, so a target needs WinRM (TCP 5985, or 5986
   with -UseSSL) or SSH (TCP 22) open instead of the Event Log RPC ports, and need not answer
   ping. A target that cannot be reached is now an error for that target, not the old
   "Client <name> is NOT reachable, skipping" line on the output stream, and the other
   targets still run; -ErrorAction Stop makes it stop the run.
.EXAMPLE
   Get-GPProcessingTime -ComputerName TestClient1,TestClient2,TestClient3

   Lists additional details of the Group Policy processing duration information

    Cmp_PrincipalSamName         Cmp_PolicyElaspedTimeInSeconds      Usr_PolicyElaspedTimeInSeconds
    --------------------         ------------------------------      ------------------------------
    CORP\TestClient1$               1                                   2
    CORP\TestClient2$               2                                   2
    CORP\TestClient3$               12                                  49

.EXAMPLE
    Get-GPProcessingTime -ComputerName TestClient1 -ShowDetails

    Cmp_ID                         : 8004
    Cmp_EventTypeDescription       : Successful computer manual refresh event
    Cmp_Message                    : Completed manual processing of policy for computer CORP\TestClient1$ in 1
                                     seconds.
    Cmp_TimeCreated                : 8/1/2014 8:13:40 PM
    Cmp_ActivityID                 : e872d44e-1b89-434a-bf79-b1875ec810cf
    Cmp_PolicyElaspedTimeInSeconds : 1
    Cmp_PrincipalSamName           : CORP\TestClient1$
    Cmp_BandwidthInkbps            : 185508
    Cmp_IsSlowLink                 : false
    Cmp_DomainController           : dc01.corp.com
    Usr_ID                         : 8001
    Usr_EventTypeDescription       : Successful user end event
    Usr_Message                    : Completed user logon policy processing for CORP\User1 in 2 seconds.
    Usr_TimeCreated                : 7/30/2014 4:55:42 PM
    Usr_ActivityID                 : 43ca8a03-2b98-4e92-8613-aad67990bca3
    Usr_PolicyElaspedTimeInSeconds : 2
    Usr_PrincipalSamName           : CORP\User1
    Usr_BandwidthInkbps            : 1200750
    Usr_IsSlowLink                 : false
    Usr_DomainController           : dc01.corp.com

.EXAMPLE
    Get-GPProcessingTime

    Reads this computer's log, without remoting.

.EXAMPLE
    Get-ADComputer -Filter 'Name -like "TestClient*"' | Get-GPProcessingTime -Credential (Get-Credential)

    Reads every matching computer over WinRM, one session each, and returns one row per
    computer. Piped objects bind by their ComputerName, Name or DNSHostName property.

.EXAMPLE
    Get-GPProcessingTime -HostName admin@TestClient1 -KeyFilePath ~/.ssh/id_ed25519 -ShowDetails

    Reads TestClient1 over SSH. Needs PowerShell 7 here and on TestClient1.

.EXAMPLE
    $session = New-PSSession -ComputerName TestClient1 -ConfigurationName PowerShell.7
    Get-GPProcessingTime -Session $session

    Reads TestClient1 in a session you opened, and leaves it open.

.PARAMETER ComputerName
    The computers to read over WinRM, or over SSH with -SSHTransport: a NetBIOS name, an IP
    address or a fully qualified domain name. Without it (and without -HostName or -Session)
    this computer is read, without remoting. Accepts pipeline input by value and by property
    name (ComputerName, Name or DNSHostName, so Get-ADComputer output binds); every piped name
    is read in one call. The old names -Computer, -host and -ipaddress still work as aliases.

    This now uses PowerShell remoting, not the Event Log RPC service: the target must accept
    a WinRM session (or SSH with -SSHTransport), and need not answer ping.
.PARAMETER ShowDetails
    The ShowDetails switch is optional, when set, additional Group Policy processing information is listed
    such as the type of the Group Policy processing event (periodic, manual) the Activity ID
    Network Bandwidth and the domain controller being contacted.

.PARAMETER Credential
    The account for the WinRM connection. Defaults to the current user.

.PARAMETER Port
    The port for the WinRM or SSH connection. Defaults to the transport's default port.

.PARAMETER UseSSL
    Connects over WinRM with HTTPS.

.PARAMETER ConfigurationName
    The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7,
    the endpoint that Enable-PSRemoting creates when it runs in PowerShell 7, because
    this function needs PowerShell 7 and the WinRM default is Windows PowerShell 5.1.

.PARAMETER HostName
    The computers to read over SSH. Each may be written user@host.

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

.NOTES
    Requires Windows and read access to the Microsoft-Windows-GroupPolicy/Operational event log
    on each target (local admin or Event Log Readers on remote computers).
    The current thread culture is set to en-US while events are read, and then set back,
    also on a remote target.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and allow WinRM through its
    firewall. SSH needs the powershell SSH subsystem configured on the target. A target that
    cannot be reached writes an error; it is no longer reported on the output stream.

.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/ActiveDirectory/Get-GPProcessingTime/
.LINK
    http://technet.microsoft.com/library/cc749336.aspx

#>
    [CmdletBinding(DefaultParameterSetName = 'Local')]
    param(
        [Parameter(Mandatory, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'ComputerName')]
        [Parameter(Mandatory, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'SSHComputerName')]
        [Alias("Computer", "ipaddress", "host", "Name", "DNSHostName")]
        [ValidateNotNullOrEmpty()]
        [String[]]$ComputerName,
        [switch]$ShowDetails,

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

    begin {
        # Here, not at the top of the file: dot-sourcing must not turn strict mode on for the caller.
        Set-StrictMode -Version 3.0
        # Collected across every pipeline record and emitted once in the end block.
        $gpprocessresult = @()
        # The target names piped or given, read once in the end block over one set of sessions.
        $targets = [System.Collections.Generic.List[string]]::new()
        # User Event IDs
        $ugeventcodes = @{
            "8001" = "Successful user end event";
            "8003" = "Successful user network change event";
            "8005" = "Successful user manual refresh event";
            "8007" = "Successful user periodic refresh event";
            "7001" = "Error during user end event";
            "7003" = "Error during user network change event";
            "7005" = "Error during user manual refresh event";
            "7007" = "Error during user periodic refresh event";
            "6001" = "Warnings during user end event";
            "6003" = "Warnings during  user network change event";
            "6005" = "Warnings during  user manual refresh event";
            "6007" = "Warnings during  user periodic refresh event";
        }

        # Computer Event IDs
        $cgeventcodes = @{
            "8000" = "Successful computer end event";
            "8002" = "Successful computer network change event";
            "8004" = "Successful computer manual refresh event";
            "8006" = "Successful computer periodic refresh event";
            "7000" = "Error duing computer end event";
            "7002" = "Error during computer network change event";
            "7004" = "Error during computer manual refresh event";
            "7006" = "Error during computer periodic refresh event";
            "6000" = "Warnings during computer end event";
            "6002" = "Warnings during computer network change event";
            "6004" = "Warnings during  computer manual refresh event";
            "6006" = "Warnings during  computer periodic refresh event";
        }
    }
    process {
        # No target parameter means this computer, read without remoting.
        $names = if ($PSCmdlet.ParameterSetName -eq 'Local') { @([Environment]::MachineName) } else { $ComputerName }

        foreach ($comp in $names) {
            # Reset the per-computer values so a later computer never reports an earlier one's.
            $udcname = $null
            $uBandwidthInkbps = $null
            $uIsSlowLink = $null
            $cdcname = $null
            $cBandwidthInkbps = $null
            $cIsSlowLink = $null
            $ueventXML = $null
            $ceventXML = $null
            if ($PSCmdlet.ParameterSetName -eq 'Local') {
                # The events are read under en-US, because under another culture Get-WinEvent can
                # return an empty Message; the row is then built from what was read. The finally
                # block gives the caller's culture back, also when a read fails or the pipeline is
                # stopped.
                $orgCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
                [System.Threading.Thread]::CurrentThread.CurrentCulture = New-Object -TypeName System.Globalization.CultureInfo -ArgumentList 'en-US'
                try {
                    # variable that holds all user related event IDs
                    $ueventids = $ugeventcodes.Keys
                    # Get last user GP processing event
                    $uevent = Get-WinEvent -filterHashTable @{
                        Providername = "Microsoft-Windows-GroupPolicy"
                        ID = $($ueventids)
                    } -ErrorAction SilentlyContinue | Select-Object -First 1 # no event is an error; the row then shows empty values

                    # variable that holds all computer related IDs
                    $ceventids = $cgeventcodes.Keys
                    # Get last computer GP processing event
                    $cevent = Get-WinEvent -filterHashTable @{
                        Providername = "Microsoft-Windows-GroupPolicy"
                        ID = $($ceventids)
                    } -ErrorAction SilentlyContinue | Select-Object -First 1 # no event is an error; the row then shows empty values

                    if (-not ([string]::IsNullOrEmpty($uevent))) {
                        # create a variable that holds the user event details
                        $ueventXML = [xml]$uevent.ToXml()

                        # Retrieve Event with EventID 5308 to get the domain controller name used when processing the user
                        $query = ' <QueryList><Query Id="0" Path="Application"><Select Path="Microsoft-Windows-GroupPolicy/Operational">*[System/Correlation/@ActivityID="{CorrelationID}"] and *[System[(EventID="5308")]] </Select></Query></QueryList>'
                        $filterXml = $query.Replace("CorrelationID", $uevent.ActivityID)
                        $udc = Get-WinEvent -FilterXml $filterXml -ErrorAction SilentlyContinue | Select-Object -First 1 # no event is an error; the field then stays empty
                        if (-not ([string]::IsNullOrEmpty($udc))) {
                            $udcevent = [xml]$udc.ToXml()
                            $udcname = $udcevent.event.EventData.Data[0]."#Text"
                        }

                        # Retrieve Event with EventID 5314 to get network information when processing user
                        $query = ' <QueryList><Query Id="0" Path="Application"><Select Path="Microsoft-Windows-GroupPolicy/Operational">*[System/Correlation/@ActivityID="{CorrelationID}"] and *[System[(EventID="5314")]] </Select></Query></QueryList>'
                        $filterXml = $query.Replace("CorrelationID", $uevent.ActivityID)
                        $unw = Get-WinEvent -FilterXml $filterXml -ErrorAction SilentlyContinue | Select-Object -First 1 # no event is an error; the field then stays empty
                        if (-not ([string]::IsNullOrEmpty($unw))) {
                            $unwevent = [xml]$unw.ToXml()
                            $uBandwidthInkbps = $unwevent.event.EventData.Data[0]."#Text"
                            $uIsSlowLink = $unwevent.event.EventData.Data[1]."#Text"
                        }
                    }

                    if (-not ([string]::IsNullOrEmpty($cevent))) {
                        # create a variable that holds the computer event details
                        $ceventXML = [xml]$cevent.ToXml()

                        # Retrieve Event with EventID 5308 to get the domain controller name when processing the computer
                        $query = ' <QueryList><Query Id="0" Path="Application"><Select Path="Microsoft-Windows-GroupPolicy/Operational">*[System/Correlation/@ActivityID="{CorrelationID}"] and *[System[(EventID="5308")]] </Select></Query></QueryList>'
                        $filterXml = $query.Replace("CorrelationID", $cevent.ActivityID)
                        $cdc = Get-WinEvent -FilterXml $filterXml -ErrorAction SilentlyContinue | Select-Object -First 1 # no event is an error; the field then stays empty
                        if (-not ([string]::IsNullOrEmpty($cdc))) {
                            $cdcevent = [xml]$cdc.ToXml()
                            $cdcname = $cdcevent.event.EventData.Data[0]."#Text"
                        }

                        # Retrieve Event with EventID 5314 to get network information when processing computer
                        $query = ' <QueryList><Query Id="0" Path="Application"><Select Path="Microsoft-Windows-GroupPolicy/Operational">*[System/Correlation/@ActivityID="{CorrelationID}"] and *[System[(EventID="5314")]] </Select></Query></QueryList>'
                        $filterXml = $query.Replace("CorrelationID", $cevent.ActivityID)
                        $cnw = Get-WinEvent -FilterXml $filterXml -ErrorAction SilentlyContinue | Select-Object -First 1 # no event is an error; the field then stays empty
                        if (-not ([string]::IsNullOrEmpty($cnw))) {
                            $cnwevent = [xml]$cnw.ToXml()
                            $cBandwidthInkbps = $cnwevent.event.EventData.Data[0]."#Text"
                            $cIsSlowLink = $cnwevent.event.EventData.Data[1]."#Text"
                        }
                    }
                } finally {
                    [System.Threading.Thread]::CurrentThread.CurrentCulture = $orgCulture
                }

                $object = New-Object -TypeName PSObject
                $object | Add-Member -MemberType NoteProperty -Name Cmp_ID -Value $(if ($cevent) { $cevent.Id })
                $object | Add-Member -MemberType NoteProperty -Name Cmp_EventTypeDescription -Value $cgeventcodes["$(if ($cevent) { $cevent.Id })"]
                $object | Add-Member -MemberType NoteProperty -Name Cmp_Message -Value $(if ($cevent) { $cevent.Message })
                $object | Add-Member -MemberType NoteProperty -Name Cmp_TimeCreated -Value $(if ($cevent) { $cevent.TimeCreated })
                $object | Add-Member -MemberType NoteProperty -Name Cmp_ActivityID -Value $(if ($cevent) { $cevent.ActivityId })
                $object | Add-Member -MemberType NoteProperty -Name Cmp_PolicyElaspedTimeInSeconds -Value $(if ([string]::IsNullOrEmpty($cevent)) {} else { $ceventXML.Event.EventData.Data[0].'#text' })
                $object | Add-Member -MemberType NoteProperty -Name Cmp_PrincipalSamName -Value $(if ([string]::IsNullOrEmpty($cevent)) {} else { $ceventXML.Event.EventData.Data[2].'#text' })
                $object | Add-Member -MemberType NoteProperty -Name Cmp_BandwidthInkbps -Value $cBandwidthInkbps
                $object | Add-Member -MemberType NoteProperty -Name Cmp_IsSlowLink -Value $cIsSlowLink
                $object | Add-Member -MemberType NoteProperty -Name Cmp_DomainController -Value $cdcname

                $object | Add-Member -MemberType NoteProperty -Name Usr_ID -Value $(if ($uevent) { $uevent.Id })
                $object | Add-Member -MemberType NoteProperty -Name Usr_EventTypeDescription -Value $ugeventcodes["$(if ($uevent) { $uevent.Id })"]
                $object | Add-Member -MemberType NoteProperty -Name Usr_Message -Value $(if ($uevent) { $uevent.Message })
                $object | Add-Member -MemberType NoteProperty -Name Usr_TimeCreated -Value $(if ($uevent) { $uevent.TimeCreated })
                $object | Add-Member -MemberType NoteProperty -Name Usr_ActivityID -Value $(if ($uevent) { $uevent.ActivityId })
                $object | Add-Member -MemberType NoteProperty -Name Usr_PolicyElaspedTimeInSeconds -Value $(if ([string]::IsNullOrEmpty($uevent)) {} else { $ueventXML.Event.EventData.Data[0].'#text' })
                $object | Add-Member -MemberType NoteProperty -Name Usr_PrincipalSamName -Value $(if ([string]::IsNullOrEmpty($uevent)) {} else { $ueventXML.Event.EventData.Data[2].'#text' })
                $object | Add-Member -MemberType NoteProperty -Name Usr_BandwidthInkbps -Value $uBandwidthInkbps
                $object | Add-Member -MemberType NoteProperty -Name Usr_IsSlowLink -Value $uIsSlowLink
                $object | Add-Member -MemberType NoteProperty -Name Usr_DomainController -Value $udcname
                $gpprocessresult += $object
            } else {
                $targets.Add($comp)
            }
        }
    }

    end {
        if ($PSCmdlet.ParameterSetName -ne 'Local') {
            if ($PSCmdlet.ParameterSetName -in 'ComputerName', 'SSHComputerName') {
                # Nothing piped opens no session.
                if ($targets.Count -eq 0) { return }
                # $PSBoundParameters holds only the last piped record's names.
                $PSBoundParameters['ComputerName'] = $targets.ToArray()
            }
            if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
                # This function requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
                # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
                $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
            }
            # The target receives the function as text and, called with no target parameter, takes
            # its local path there: it reads its own log and parses the event XML before the rows
            # are serialized, so they come back flat with PSComputerName.
            $probe = [scriptblock]::Create(@"
param([hashtable]`$Arguments)
Set-StrictMode -Version 3.0
function Get-GPProcessingTime {${function:Get-GPProcessingTime}}
Get-GPProcessingTime @Arguments
"@)
            $arguments = @{}
            # A plain bool, because a SwitchParameter does not survive the trip to the target as one.
            if ($PSBoundParameters.ContainsKey('ShowDetails')) { $arguments['ShowDetails'] = [bool]$ShowDetails }
            # The target has its own information preference, which may differ in a reused session.
            $arguments['InformationAction'] = "$InformationPreference"
            # $PSScriptRoot in a function is the folder of the file that defines it.
            Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
            # A module does not see this function's error preference, so it is passed on: an
            # unreachable target then stops the run only when the caller asked for that.
            Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
            return
        }
        if ($ShowDetails.IsPresent -eq $false)
        { $gpprocessresult | Select-Object -Property Cmp_PrincipalSamName, Cmp_PolicyElaspedTimeInSeconds, Usr_PolicyElaspedTimeInSeconds }
        else
        { $gpprocessresult }
    }
}
