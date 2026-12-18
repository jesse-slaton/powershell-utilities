#Requires -Version 7.0

<#
.SYNOPSIS
    Defines Test-VPNConnection, a function that checks for an active VPN connection on this computer or on remote targets.

.DESCRIPTION
    Running the script only defines the Test-VPNConnection function (and the helper it
    uses); dot-source it (. .\Test-VPNConnection.ps1) to make the function available, then
    call it. Dot-sourcing changes nothing else in the calling scope: strict mode is set inside
    the function.

    Test-VPNConnection returns $true when an IP-enabled, non-physical network adapter
    matches its criteria, and $false otherwise, also when the CIM query fails. The criteria
    are -NotMatchAdapterDescription, -LikeAdapterDescription, -LikeAdapterDNSDomain,
    -LikeAdapterDHCPServer and -LikeAdapterDefaultGateway, which also bind by position in
    that order; -DisplayNetworkAdapterTable writes the adapter tables. Read-only.

    It also takes the target parameters of Invoke-Command: -ComputerName (WinRM, or SSH with
    -SSHTransport), -HostName (SSH) and -Session, with -Credential, -Port, -UseSSL,
    -ConfigurationName, -UserName, -KeyFilePath, -Subsystem and -ThrottleLimit. With a target
    it sends itself to each one through Invoke-ScriptOnTarget (Modules/RemoteTarget), runs
    there with the criteria given, and returns one result per target with PSComputerName set.
    Over WinRM it uses the PowerShell.7 endpoint unless -ConfigurationName names another.
    Its full help is shown by Get-Help Test-VPNConnection after dot-sourcing.

.EXAMPLE
    . .\Test-VPNConnection.ps1
    Test-VPNConnection

    Defines the function, then checks this computer for an active VPN connection.

.EXAMPLE
    . .\Test-VPNConnection.ps1
    Test-VPNConnection -ComputerName PC01, PC02

    Defines the function, then checks PC01 and PC02 over WinRM.

.NOTES
    Requires Windows (Win32_NetworkAdapter and Win32_NetworkAdapterConfiguration through
    CIM) and PowerShell 7. No admin rights or modules needed for a local check. Remote
    targets need the repository's Modules folder next to Scripts on this computer.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/Test-VPNConnection/
#>

# The comment-based help above describes this script, not the function below.
function Write-ColoredInformation {
    <#
    .SYNOPSIS
        Writes a line in a color to the information stream, which the console shows as it shows Write-Host output.

    .DESCRIPTION
        Write-Host is banned by STANDARDS.md rule 3. This writes the kind of record Write-Host
        writes (a HostInformationMessage, shown even when $InformationPreference is
        SilentlyContinue), so the adapter tables still reach the console in color, also from
        a remote target, and a caller can still capture them with 6>. Like Write-Host it keeps
        the console's background color, and -InformationAction Ignore silences it.

    .PARAMETER Message
        The text to write.

    .PARAMETER ForegroundColor
        The text color.

    .EXAMPLE
        Write-ColoredInformation -Message 'All network adapters:' -ForegroundColor Magenta

        Writes the line in magenta.

    .NOTES
        Internal helper for Test-VPNConnection.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/Test-VPNConnection/
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Message,

        [Parameter(Mandatory = $true)]
        [System.ConsoleColor]$ForegroundColor
    )

    if ($InformationPreference -eq 'Ignore') { return }
    $data = [System.Management.Automation.HostInformationMessage]@{ Message = $Message; ForegroundColor = $ForegroundColor }
    # Without a background the record is drawn on black. Copy the console's, as Write-Host does
    # (-1, no color, on a host without a console background).
    $data.BackgroundColor = $Host.UI.RawUI.BackgroundColor
    Write-Information -MessageData $data -InformationAction Continue
}

function Test-VPNConnection {
    <#
.SYNOPSIS
    Check to see if there is an active VPN connection.

.DESCRIPTION
    Check to see if there is an active VPN connection by using the Win32_NetworkAdapter and the
     Win32_NetworkAdapterConfiguration WMI classes.
    Returns $true when an IP-enabled, non-physical adapter that is not excluded matches one of
     the Like* criteria (checked in precedence order), and $false otherwise or on a CIM error.
     Read-only.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same functions on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget) and writes one result per target, with PSComputerName set to
    the target. The criteria parameters are sent to each target. A target that cannot be
    reached writes an error and the others still run.
    An error that would stop a local run is written as an error for that target;
    -ErrorAction Stop makes it stop the run.

.PARAMETER NotMatchAdapterDescription
    Excludes on the network adapter description field using regex matching. Precedence order: 0.
    Following WAN Miniport adapters are used for Microsoft Remote Access based VPN
     so are not excluded by default: L2TP, SSTP, IKEv2, PPTP

.PARAMETER LikeAdapterDescription
    Matches on the network adapter description field using wild card matching. Precedence order: 1.

.PARAMETER LikeAdapterDNSDomain
    Matches on the network adapter DNS Domain field using wild card matching. Precedence order: 2.

.PARAMETER LikeAdapterDHCPServer
    Matches on the network adapter DHCP Server field using wild card matching. Precedence order: 3.

.PARAMETER LikeAdapterDefaultGateway
    Matches on the network adapter Default Gateway field using wild card matching. Precedence order: 4.

.PARAMETER DisplayNetworkAdapterTable
    Logs the full list of network adapters and also the filtered list of possible VPN connection
     network adapters. The tables go to the information stream, as Write-Host output does, so
     a remote target's tables are shown here too.

.PARAMETER ComputerName
    The computers to check over WinRM, or over SSH with -SSHTransport.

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
    The computers to check over SSH. Each may be written user@host.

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

.EXAMPLE
    Test-VPNConnection

.EXAMPLE
    Test-VPNConnection -LikeAdapterDNSDomain '*corp.contoso.com' -DisplayNetworkAdapterTable

    The LikeAdapterDescription defaults are still checked first. If none of them matches, an
     adapter matches only when its DNS domain ends in corp.contoso.com (the default '*.*'
     accepts any dotted domain). Writes the adapter tables to the host so the criteria can
     be tuned.

.EXAMPLE
    Test-VPNConnection -ComputerName PC01, PC02 -Credential (Get-Credential)

    Checks PC01 and PC02 over WinRM and returns one result for each.

.EXAMPLE
    Test-VPNConnection -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -LikeAdapterDescription '*wireguard*'

    Checks PC01 over SSH for a WireGuard adapter. Needs PowerShell 7 here and on PC01.

.NOTES
    Requires Windows (Win32_NetworkAdapter and Win32_NetworkAdapterConfiguration through CIM).
    No admin rights or modules needed. The script only defines Test-VPNConnection.
    $allNetworkAdapterConfigTable contains all criteria for detecting VPN connections.
    Try to choose criteria that:
      1) Uniquely identifies the network(s) of interest.
      2) Try not to rely on networking data that may change in future. For example, default gateways
         and DNS and DHCP addresses may change over time or there may be too many to match on.
         Try to use wildcard or regular expression matches if there is an available pattern
         to match multiple values on.

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint. SSH needs the powershell SSH
    subsystem configured on the target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/Test-VPNConnection/
#>
    [CmdletBinding(DefaultParameterSetName = 'Local')]
    param (
        [Parameter(Mandatory = $false, Position = 0)]
        [ValidateNotNullorEmpty()]
        [string[]]$NotMatchAdapterDescription = ('^WAN Miniport \(PPPOE\)', '^WAN Miniport \(IPv6\)', '^WAN Miniport \(Network Monitor\)',
            '^WAN Miniport \(IP\)', '^Microsoft 6to4 Adapter', '^Microsoft Virtual WiFi Miniport Adapter',
            '^Microsoft WiFi Direct Virtual Adapter', '^Microsoft ISATAP Adapter', '^Direct Parallel',
            '^Microsoft Kernel Debug Network Adapter', '^Microsoft Teredo', '^Packet Scheduler Miniport',
            '^VMware Virtual', '^vmxnet', 'VirtualBox', '^Bluetooth Device', '^RAS Async Adapter', 'USB'),

        [Parameter(Mandatory = $false, Position = 1)]
        [ValidateNotNullorEmpty()]
        [string[]]$LikeAdapterDescription = ('*vpn*', '*juniper*', '*check point*', '*cisco anyconnect*'),

        [Parameter(Mandatory = $false, Position = 2)]
        [ValidateNotNullorEmpty()]
        [string[]]$LikeAdapterDNSDomain = ('*.*'),

        [Parameter(Mandatory = $false, Position = 3)]
        [ValidateNotNullorEmpty()]
        [string[]]$LikeAdapterDHCPServer,

        [Parameter(Mandatory = $false, Position = 4)]
        [ValidateNotNullorEmpty()]
        [string[]]$LikeAdapterDefaultGateway,

        [Parameter(Mandatory = $false)]
        [switch]$DisplayNetworkAdapterTable = $false,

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

    begin {
        # Here, not at the top of the file: dot-sourcing must not turn strict mode on for the caller.
        Set-StrictMode -Version 3.0
        # Read in the end block, so they must exist even when the CIM query fails first.
        [string]$vpnMatchUsing = ''
        [string]$allNetworkAdapterConfigTable = ''
        [string]$networkAdapterConfigTable = ''
        [string]$ipEnabledNetworkAdapterConfigTable = ''

        [scriptblock]$adapterDescriptionFilter = {
            [CmdletBinding()]
            param
            (
                [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
                $sbInputObject,

                [Parameter(Mandatory = $true, Position = 1)]
                [string[]]$sbNotMatchAdapterDescription
            )

            process {
                $sendToPipeline = $true
                foreach ($sbNotMatchDesc in $sbNotMatchAdapterDescription) {
                    if ($sbInputObject.Description -imatch $sbNotMatchDesc) {
                        $sendToPipeline = $false
                        break
                    }
                }

                if ($sendToPipeline) {
                    Write-Output $sbInputObject
                }
            }
        }
    }
    process {
        # With a target, the end block runs the check there; nothing is read here.
        if ($PSCmdlet.ParameterSetName -ne 'Local') {
            return
        }
        try {
            [psobject[]]$allNetworkAdapter = Get-CimInstance -ClassName Win32_NetworkAdapter -ErrorAction 'Stop' |
                Select-Object -Property DeviceID, PNPDeviceID, Manufacturer

            [psobject[]]$allNetworkAdapterConfigTemp = Get-CimInstance -ClassName Win32_NetworkAdapterConfiguration -ErrorAction 'Stop' |
                Select-Object -Property @{L = 'DeviceID'; E = { $_.Index } }, DNSDomain, DefaultIPGateway, DHCPServer, IPEnabled, PhysicalAdapter, Manufacturer, Description

            # Started empty here: strict mode refuses += on a variable that was never set.
            $allNetworkAdapterConfig = [System.Collections.Generic.List[psobject]]::new()
            foreach ($adapterConfig in $allNetworkAdapterConfigTemp) {
                foreach ($adapter in $allNetworkAdapter) {
                    if ($adapterConfig.DeviceID -eq $adapter.DeviceID) {
                        ## Note: We create our own custom PhysicalAdapter property b/c the one in the
                        ##       Win32_NetworkAdapter class is not accurate.
                        $adapterConfig.PhysicalAdapter = [boolean]($adapter.PNPDeviceID -imatch '^PCI\\')
                        $adapterConfig.Manufacturer = $adapter.Manufacturer
                        $allNetworkAdapterConfig.Add($adapterConfig)
                    }
                }
            }

            ## This table contains the major markers that might help user create the criteria for detecting VPN connections.
            $allNetworkAdapterConfigTable = $allNetworkAdapterConfig |
                Format-Table DNSDomain, DefaultIPGateway, DHCPServer, IPEnabled, PhysicalAdapter, Manufacturer, Description -AutoSize -Wrap | Out-String

            ## Sanitize list of Network Adapters by removing:
            ##  a) physical adapters
            ##  b) adapters which we know are not VPN connections
            [psobject[]]$networkAdapterConfig = $allNetworkAdapterConfig |
                Where-Object { -not ($_.PhysicalAdapter) } |
                ForEach-Object {
                    & $adapterDescriptionFilter -sbInputObject $_ -sbNotMatchAdapterDescription $NotMatchAdapterDescription
                }
            $networkAdapterConfigTable = $networkAdapterConfig |
                Format-Table DNSDomain, DefaultIPGateway, DHCPServer, IPEnabled, PhysicalAdapter, Manufacturer, Description -AutoSize -Wrap | Out-String

            ## Sanitize list of Network Adapters by removing:
            ##  a) adapters which are not connected (IP Enabled)
            $networkAdapterConfig = $networkAdapterConfig | Where-Object { $_.IpEnabled }
            $ipEnabledNetworkAdapterConfigTable = $networkAdapterConfig |
                Format-Table DNSDomain, DefaultIPGateway, DHCPServer, IPEnabled, PhysicalAdapter, Manufacturer, Description -AutoSize -Wrap | Out-String

            ## Discover VPN Network Adapter by using multiple search criteria.
            ## Search stops at the first match using below precedence order.
            $vpnMatchUsing = ''

            #  Precedence Order 1: Detect VPN connection based on key words in network adapter description field.
            if ($LikeAdapterDescription) {
                foreach ($likeDescription in $LikeAdapterDescription) {
                    if ([boolean]($networkAdapterConfig | Where-Object { ($_ | Select-Object -ExpandProperty Description) -ilike $likeDescription })) {
                        $vpnMatchUsing = 'VPN Network Adapter matched on search criteria in parameter [-LikeAdapterDescription]'
                        return $true
                    }
                }
            }

            #  Precedence Order 2: Detect VPN based on DNS domain (e.g.: contoso.com).
            if ($LikeAdapterDNSDomain) {
                foreach ($likeDNSDomain in $LikeAdapterDNSDomain) {
                    if ([boolean]($networkAdapterConfig | Where-Object { ($_ | Select-Object -ExpandProperty DNSDomain) -ilike $likeDNSDomain })) {
                        $vpnMatchUsing = 'VPN Network Adapter matched on search criteria in parameter [-LikeAdapterDNSDomain]'
                        return $true
                    }
                }
            }

            #  Precedence Order 3: Detect VPN connection based on the DHCP Server of the network adapter
            if ($LikeAdapterDHCPServer) {
                foreach ($likeDHCPServer in $LikeAdapterDHCPServer) {
                    if ([boolean]($networkAdapterConfig | Where-Object { ($_ | Select-Object -ExpandProperty DHCPServer) -ilike $likeDHCPServer })) {
                        $vpnMatchUsing = 'VPN Network Adapter matched on search criteria in parameter [-LikeAdapterDHCPServer]'
                        return $true
                    }
                }
            }

            #  Precedence Order 4: Detect VPN connection based on the default gateway for the network adapter.
            if ($LikeAdapterDefaultGateway) {
                foreach ($likeDefaultGateway in $LikeAdapterDefaultGateway) {
                    if ([boolean]($networkAdapterConfig | Where-Object { ($_ | Select-Object -ExpandProperty DefaultIPGateway) -ilike $likeDefaultGateway })) {
                        $vpnMatchUsing = 'VPN Network Adapter matched on search criteria in parameter [-LikeAdapterDefaultGateway]'
                        return $true
                    }
                }
            }
            return $false
        } catch {
            return $false
        }
    }
    end {
        if ($PSCmdlet.ParameterSetName -ne 'Local') {
            if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
                # This function requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
                # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
                $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
            }
            # The target receives the functions as text, so it needs nothing that exists only here.
            # Called with no target parameter, the function takes its local path there.
            $probe = [scriptblock]::Create(@"
param([hashtable]`$Arguments)
Set-StrictMode -Version 3.0
function Write-ColoredInformation {${function:Write-ColoredInformation}}
function Test-VPNConnection {${function:Test-VPNConnection}}
Test-VPNConnection @Arguments
"@)
            $arguments = @{}
            foreach ($name in 'NotMatchAdapterDescription', 'LikeAdapterDescription', 'LikeAdapterDNSDomain', 'LikeAdapterDHCPServer', 'LikeAdapterDefaultGateway') {
                if ($PSBoundParameters.ContainsKey($name)) { $arguments[$name] = $PSBoundParameters[$name] }
            }
            # A plain bool, because a SwitchParameter does not survive the trip to the target as one.
            if ($PSBoundParameters.ContainsKey('DisplayNetworkAdapterTable')) { $arguments['DisplayNetworkAdapterTable'] = [bool]$DisplayNetworkAdapterTable }
            # The target has its own information preference, which may be Ignore in a reused session, so
            # the caller's is sent when it was given or is Ignore; Invoke-ScriptOnTarget does not pass it on.
            if ($PSBoundParameters.ContainsKey('InformationAction') -or $InformationPreference -eq 'Ignore') { $arguments['InformationAction'] = "$InformationPreference" }
            # $PSScriptRoot in a function is the folder of the file that defines it.
            Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
            # A module does not see this function's error preference, so it is passed on: an
            # unreachable target then stops the run only when the caller asked for that.
            Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
            return
        }
        ## Display Network Adapter Tables
        if ($DisplayNetworkAdapterTable) {
            Write-ColoredInformation -Message "All network adapters: `n$allNetworkAdapterConfigTable" -ForegroundColor 'Magenta'
            Write-ColoredInformation -Message "Filtered to possible VPN network adapters: `n$networkAdapterConfigTable" -ForegroundColor 'Yellow'
            Write-ColoredInformation -Message "Filtered to possible VPN network adapters (IP Enabled): `n$ipEnabledNetworkAdapterConfigTable" -ForegroundColor 'Cyan'
            if (-not ([string]::IsNullOrEmpty($vpnMatchUsing))) {
                Write-ColoredInformation -Message "$vpnMatchUsing" -ForegroundColor 'White'
            }
        }
    }
}
