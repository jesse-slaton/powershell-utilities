#Requires -Version 7.0

<#
.SYNOPSIS
    Tests the computer's secure channel to its domain when domain controller SRV records resolve.

.DESCRIPTION
    Looks up the _ldap._tcp.dc._msdcs SRV records for the domain named by -DomainName, or
    for the domain the computer is joined to when -DomainName is not given.
    If any record resolves, runs nltest /sc_verify:<domain> and outputs True when the
    secure channel and trust verification both succeed, False when nltest runs but reports
    any error status (such as ERROR_ACCESS_DENIED from the domain controller), or False
    when nltest fails with a broken trust (ERROR_NO_LOGON_SERVERS, ERROR_NO_TRUST_LSA_SECRET,
    ERROR_NO_TRUST_SAM_ACCOUNT, ERROR_TRUSTED_DOMAIN_FAILURE or
    ERROR_TRUSTED_RELATIONSHIP_FAILURE). If nothing resolves, outputs the string
    "Unable to resolve domain controller addresses."

    Any other nltest result (for example access denied when not run as administrator,
    or an unknown domain) is a terminating error that quotes the nltest output, so a
    failure to check is never reported as True or False.

    Never repairs the channel (no /sc_reset). Changes nothing.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same functions on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget) and writes one result per
    target, with PSComputerName set to the target. A target that cannot be
    reached writes an error and the others still run.
    An error that would stop a local run is written as an error for that target;
    -ErrorAction Stop makes it stop the run.

.PARAMETER DomainName
    DNS name of the domain to check, such as corp.contoso.com. Defaults to the domain the
    checked computer is joined to, so each remote target uses its own; without -DomainName
    a computer that is not joined to a domain gives an error.

.PARAMETER ComputerName
    The computers to check over WinRM, or over SSH with -SSHTransport.

.PARAMETER Credential
    The account for the WinRM connection. Defaults to the current user.

.PARAMETER Port
    The port for the WinRM or SSH connection. Defaults to the transport's default port.

.PARAMETER UseSSL
    Connects over WinRM with HTTPS.

.PARAMETER ConfigurationName
    The WinRM session configuration (endpoint) on the target. Defaults to the WinRM
    default, which is Windows PowerShell 5.1.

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
    .\Test-DomainSecureChannel.ps1

    Checks the secure channel to the domain this computer is joined to.

.EXAMPLE
    .\Test-DomainSecureChannel.ps1 -DomainName corp.contoso.com

    Outputs True when the secure channel is healthy, False when it is broken, or the
    resolution message when no domain controller is found.

.EXAMPLE
    .\Test-DomainSecureChannel.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)

    Checks PC01 and PC02 over WinRM.

.EXAMPLE
    .\Test-DomainSecureChannel.ps1 -HostName admin@server01 -KeyFilePath ~/.ssh/id_ed25519

    Checks server01 over SSH. Needs PowerShell 7 here and on server01.

.NOTES
    Runs on PowerShell 7 on the initiating computer. Requires a domain-joined computer,
    DNS access to the domain and administrator rights (nltest /sc_verify needs them).
    Uses nltest.exe instead of Test-ComputerSecureChannel, which PowerShell 7 does not
    have. Resolve-DnsName needs the DnsClient module (Windows 8 / Server 2012 or later).

    Remote targets need Windows PowerShell 5.1 or PowerShell 7, with the repository's
    Modules folder next to Scripts. Over WinRM, each target needs PowerShell remoting
    enabled (Enable-PSRemoting); the default endpoint (Windows PowerShell 5.1) is enough.
    Use an account that is an administrator on the target, because nltest /sc_verify needs
    it. SSH needs PowerShell 7 on both ends, with the powershell SSH subsystem configured
    on the target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/Network/Test-DomainSecureChannel/
#>
[CmdletBinding(DefaultParameterSetName = 'Local')]
param (
    [Parameter(Position = 0)]
    [ValidatePattern('^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)*$')]
    [string]$DomainName,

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

function Get-TargetDomainName {
    <#
    .SYNOPSIS
        Returns -DomainName when given, else the DNS domain the computer is joined to, or throws when it is not joined.

    .PARAMETER DomainName
        Domain name given on the command line, if any.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [string]$DomainName
    )
    if ($DomainName) { return $DomainName }
    $system = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    if (-not $system.PartOfDomain) {
        throw "This computer is not joined to a domain (workgroup '$($system.Domain)'). Use -DomainName to name the domain to check."
    }
    if ("$($system.Domain)" -notmatch '^[A-Za-z0-9][A-Za-z0-9.-]*$') {
        throw "The joined domain '$($system.Domain)' is not a DNS domain name. Use -DomainName to name the domain to check."
    }
    $system.Domain
}

function Invoke-NltestScVerify {
    <#
    .SYNOPSIS
        Runs nltest /sc_verify:<domain> and returns its exit code and output lines.

    .PARAMETER DomainName
        DNS name of the domain.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$DomainName
    )
    $nltestOutput = & nltest.exe "/sc_verify:$DomainName" 2>&1
    [pscustomobject]@{
        ExitCode = $LASTEXITCODE
        Output   = @($nltestOutput | ForEach-Object { "$_" })
    }
}

function ConvertFrom-NltestScVerify {
    <#
    .SYNOPSIS
        Turns nltest /sc_verify output into True (healthy), False (broken trust), or a terminating error.

    .DESCRIPTION
        Reads every "<decimal> 0x<hex> <NAME>" status in the output; nltest prints these the
        same way in every display language. When the exit code is 0, True if every status is
        0 and False if any is not (such as ERROR_ACCESS_DENIED from the domain controller).
        When nltest fails, False if a status is one of the codes that mean the trust is
        broken. Anything else throws, quoting the output.

    .PARAMETER ExitCode
        nltest's exit code.

    .PARAMETER Output
        nltest's output lines.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param (
        [Parameter(Mandatory)]
        [int]$ExitCode,

        [AllowEmptyCollection()]
        [string[]]$Output = @()
    )
    # ERROR_NO_LOGON_SERVERS, ERROR_NO_TRUST_LSA_SECRET, ERROR_NO_TRUST_SAM_ACCOUNT,
    # ERROR_TRUSTED_DOMAIN_FAILURE, ERROR_TRUSTED_RELATIONSHIP_FAILURE.
    $brokenTrust = 1311, 1786, 1787, 1788, 1789
    $text = $Output -join [Environment]::NewLine
    $statuses = @([regex]::Matches($text, '(?<code>\d+)\s+0x[0-9A-Fa-f]+\s+[A-Za-z][A-Za-z0-9_]*') |
            ForEach-Object { [int64]$_.Groups['code'].Value })

    if ($statuses.Count -eq 0) {
        throw "nltest /sc_verify printed no status (exit code $ExitCode): $text"
    }
    # Exit code 0 means nltest asked the domain controller; any nonzero status is a bad channel.
    if ($ExitCode -eq 0) {
        return -not ($statuses | Where-Object { $_ -ne 0 })
    }
    if ($statuses | Where-Object { $brokenTrust -contains $_ }) {
        return $false
    }
    throw "nltest /sc_verify could not check the secure channel (exit code $ExitCode): $text"
}

function Test-DomainSecureChannel {
    <#
    .SYNOPSIS
        Outputs True or False for the secure channel to a domain, or a message when no domain controller resolves.

    .PARAMETER DomainName
        DNS name of the domain.
    #>
    [CmdletBinding()]
    [OutputType([bool], [string])]
    param (
        [Parameter(Mandatory)]
        [string]$DomainName
    )
    # -ErrorAction SilentlyContinue: a name that does not resolve is an answer, reported below.
    $records = @(Resolve-DnsName -Name "_ldap._tcp.dc._msdcs.$DomainName" -Type SRV -ErrorAction SilentlyContinue |
            Where-Object { $_.Type -eq 'SRV' })
    if ($records.Count -eq 0) {
        return 'Unable to resolve domain controller addresses.'
    }
    $result = Invoke-NltestScVerify -DomainName $DomainName
    ConvertFrom-NltestScVerify -ExitCode $result.ExitCode -Output $result.Output
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    # In a try, so that a refusal in the function ends the run: outside a try, a throw does not
    # stop a script or function run with -ErrorAction SilentlyContinue, and the run carries on.
    try { Test-DomainSecureChannel -DomainName (Get-TargetDomainName -DomainName $DomainName) } catch { $PSCmdlet.ThrowTerminatingError($_) }
} else {
    # The target receives the functions as text, so it needs nothing that exists only here.
    $probe = [scriptblock]::Create(@"
param([string]`$DomainName)
Set-StrictMode -Version 3.0
function Get-TargetDomainName {${function:Get-TargetDomainName}}
function Invoke-NltestScVerify {${function:Invoke-NltestScVerify}}
function ConvertFrom-NltestScVerify {${function:ConvertFrom-NltestScVerify}}
function Test-DomainSecureChannel {${function:Test-DomainSecureChannel}}
Test-DomainSecureChannel -DomainName (Get-TargetDomainName -DomainName `$DomainName)
"@)
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $DomainName -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
