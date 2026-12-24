#Requires -Version 7.0

<#
.SYNOPSIS
    Creates the support folder and its compressed logs folder and publishes both as machine environment variables.

.DESCRIPTION
    Creates the support folder and the logs folder, compresses the logs folder with NTFS
    compression, and sets two machine-scope environment variables: SUPPORT_PATH (the support
    folder) and SUPPORT_LOGS_PATH (the logs folder). Other scripts read them with
    Resolve-SupportPath (Modules/SupportPath) instead of hardcoding an output folder.

    Support folder: -Path, else the existing machine SUPPORT_PATH, else
    %ProgramData%\Support (normally C:\ProgramData\Support).

    Logs folder: -LogsPath, else the existing machine SUPPORT_LOGS_PATH when neither -Path nor
    -LogsPath is given, else Logs under the support folder. So running the script again with no
    arguments keeps the location it set earlier. Running it with -Path alone puts the logs folder
    back at <Path>\Logs; an old custom logs folder is neither moved nor deleted.

    Relative paths are resolved against the current location; with a remote target, -Path and
    -LogsPath name folders on the target and must be full paths such as D:\Support. A path that
    is not a file system path, is blank, or names an existing file is refused. A folder that
    already exists is kept and its contents are not touched. The logs folder is compressed even when it already exists,
    unless it is already compressed.

    Setting machine variables needs an elevated session. The script checks that before it
    changes anything and stops with an error when the session is not elevated, so it never
    leaves the folders half set up. The variables are written only after both folders are ready;
    if the second write fails, the first is put back.

    Programs that are already running keep the environment they started with. A long-running
    service such as the Tanium client sees the new variables after it restarts.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same functions on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget). A target that cannot be reached writes an error and the others
    still run.
    An error that would stop a local run is written as an error for that target;
    -ErrorAction Stop makes it stop the run.
    -WhatIf and -Confirm apply to each target: the preview or question names the target.

.PARAMETER Path
    The support folder. Defaults to the existing machine SUPPORT_PATH, else %ProgramData%\Support.

.PARAMETER LogsPath
    The logs folder. Defaults to the existing machine SUPPORT_LOGS_PATH when -Path is also
    omitted, else Logs under the support folder.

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

.EXAMPLE
    .\Initialize-SupportPath.ps1

    Sets up %ProgramData%\Support (or the folder the machine SUPPORT_PATH already names) and its
    Logs folder, and publishes both variables. Run it from an elevated console.

.EXAMPLE
    .\Initialize-SupportPath.ps1 -Path D:\Support -LogsPath D:\SupportLogs

    Uses D:\Support and D:\SupportLogs and sets SUPPORT_PATH and SUPPORT_LOGS_PATH to them.

.EXAMPLE
    .\Initialize-SupportPath.ps1 -Path D:\Support -WhatIf

    Shows what would be created, compressed and set without changing anything.

.EXAMPLE
    .\Initialize-SupportPath.ps1 -ComputerName PC01, PC02 -Credential (Get-Credential)

    Sets up the folders and variables on PC01 and PC02 over WinRM.

.EXAMPLE
    .\Initialize-SupportPath.ps1 -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf

    Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7
    here and on PC01.

.NOTES
    Author: Jesse Slaton
    Date: 2023-04-20

    Windows only, and the logs folder must be on an NTFS volume. The contract for the two
    variables and the temp folder fallback is in STANDARDS.md ("Output folders").

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/Initialize-SupportPath/
#>

[CmdletBinding(DefaultParameterSetName = 'Local', SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param (
    [Parameter(Position = 0)]
    [string]$Path,

    [Parameter(Position = 1)]
    [string]$LogsPath,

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

function Test-ElevatedSession {
    <#
    .SYNOPSIS
        Returns $true when the current process is an elevated Windows administrator session.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param ()

    if (-not $IsWindows) {
        return $false
    }
    $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [System.Security.Principal.WindowsPrincipal]::new($identity)
    $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-MachineVariable {
    <#
    .SYNOPSIS
        Returns a machine-scope environment variable, or $null when it is not set.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Name
    )

    [System.Environment]::GetEnvironmentVariable($Name, [System.EnvironmentVariableTarget]::Machine)
}

function Write-MachineVariable {
    <#
    .SYNOPSIS
        Sets a machine-scope environment variable; a $null value deletes it.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [AllowNull()]
        [string]$Value
    )

    [System.Environment]::SetEnvironmentVariable($Name, $Value, [System.EnvironmentVariableTarget]::Machine)
}

function Get-DefaultSupportRoot {
    <#
    .SYNOPSIS
        Returns %ProgramData%\Support, the support folder used when nothing else names one.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param ()

    $programData = [System.Environment]::GetFolderPath([System.Environment+SpecialFolder]::CommonApplicationData)
    if ([string]::IsNullOrWhiteSpace($programData)) {
        throw 'Cannot find the ProgramData folder, so there is no default support folder. Pass -Path.'
    }
    Join-Path -Path $programData -ChildPath 'Support'
}

function ConvertTo-FullPath {
    <#
    .SYNOPSIS
        Returns an absolute file system path, resolved against the current location.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Value,

        [Parameter(Mandatory = $true)]
        [string]$ParameterName
    )

    if ([string]::IsNullOrWhiteSpace($Value)) {
        throw "-$ParameterName must not be blank."
    }
    $provider = $null
    $drive = $null
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Value, [ref]$provider, [ref]$drive)
    if ($provider.Name -ne 'FileSystem') {
        throw "-$ParameterName must be a file system path, not a $($provider.Name) path: $Value"
    }
    $full
}

function Initialize-SupportFolder {
    <#
    .SYNOPSIS
        Creates a folder (and any missing parents) and keeps one that exists; refuses a file of that name.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (Test-Path -LiteralPath $Path -PathType Leaf) {
        throw "Cannot create the folder '$Path': a file with that name exists."
    }
    $null = [System.IO.Directory]::CreateDirectory($Path)
}

function Enable-FolderCompression {
    <#
    .SYNOPSIS
        Compresses a folder with NTFS compression through the Win32_Directory Compress method.
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    # Win32_Directory.Name has no trailing separator except on a drive root such as D:\, so a
    # path such as D:\SupportLogs\ would match no instance. Trim it, then put the root back.
    $name = $Path.TrimEnd('\', '/')
    if ($name -match '^[A-Za-z]:$') {
        $name += '\'
    }

    # WQL string escaping: double each backslash, then escape each single quote.
    $escaped = $name.Replace('\', '\\').Replace("'", "\'")
    $query = "Select * from Win32_Directory WHERE Name = '$escaped'"

    $directory = Get-CimInstance -Query $query -Namespace root/CIMV2 -ErrorAction Stop
    if ($null -eq $directory) {
        throw "Windows does not report '$Path' as a folder, so it cannot be compressed."
    }
    if ($directory.Compressed) {
        Write-Verbose "'$Path' is already compressed."
        return
    }
    # -Confirm was answered for the whole change in Initialize-SupportPath. Asking again here could
    # leave it half done.
    $result = Invoke-CimMethod -Query $query -Namespace root/CIMV2 -MethodName Compress -Confirm:$false -ErrorAction Stop
    if ($result.ReturnValue -ne 0) {
        throw "Compressing '$Path' failed with Win32_Directory.Compress return code $($result.ReturnValue). The volume must be NTFS."
    }
}

function Initialize-SupportPath {
    <#
    .SYNOPSIS
        Creates the support and logs folders, compresses the logs folder, and sets the machine SUPPORT_PATH and SUPPORT_LOGS_PATH variables.
    .PARAMETER Path
        The support folder, or empty to reuse the machine SUPPORT_PATH or use %ProgramData%\Support.
    .PARAMETER LogsPath
        The logs folder, or empty for the machine SUPPORT_LOGS_PATH (only when Path is also empty) or Logs under the support folder.
    .EXAMPLE
        Initialize-SupportPath -Path D:\Support
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
    param (
        [string]$Path,

        [string]$LogsPath
    )

    if (-not (Test-ElevatedSession)) {
        throw 'Setting the machine SUPPORT_PATH and SUPPORT_LOGS_PATH variables needs an elevated Windows session. Nothing was changed. Run PowerShell as administrator and try again.'
    }

    $pathGiven = $PSBoundParameters.ContainsKey('Path')
    $logsGiven = $PSBoundParameters.ContainsKey('LogsPath')
    $oldSupport = Get-MachineVariable -Name 'SUPPORT_PATH'
    $oldLogs = Get-MachineVariable -Name 'SUPPORT_LOGS_PATH'

    if ($pathGiven) {
        $supportValue = $Path
    } elseif (-not [string]::IsNullOrWhiteSpace($oldSupport)) {
        $supportValue = $oldSupport
    } else {
        $supportValue = Get-DefaultSupportRoot
    }
    $supportFolder = ConvertTo-FullPath -Value $supportValue -ParameterName 'Path'

    if ($logsGiven) {
        $logsFolder = ConvertTo-FullPath -Value $LogsPath -ParameterName 'LogsPath'
    } elseif (-not $pathGiven -and -not [string]::IsNullOrWhiteSpace($oldLogs)) {
        $logsFolder = ConvertTo-FullPath -Value $oldLogs -ParameterName 'LogsPath'
    } else {
        $logsFolder = [System.IO.Path]::Combine($supportFolder, 'Logs')
    }

    try {
        $action = "Create '$supportFolder' and '$logsFolder' (compressed), set SUPPORT_PATH and SUPPORT_LOGS_PATH"
        # With several remote targets, the preview and the question have to say which one they mean.
        $changeTarget = 'the machine environment'
        if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget += " on $([Environment]::MachineName)" }
        if (-not $PSCmdlet.ShouldProcess($changeTarget, $action)) {
            return
        }
        Initialize-SupportFolder -Path $supportFolder
        Initialize-SupportFolder -Path $logsFolder
        Enable-FolderCompression -Path $logsFolder

        Write-MachineVariable -Name 'SUPPORT_PATH' -Value $supportFolder
        try {
            Write-MachineVariable -Name 'SUPPORT_LOGS_PATH' -Value $logsFolder
        } catch {
            $writeFailure = $_
            try {
                Write-MachineVariable -Name 'SUPPORT_PATH' -Value $oldSupport
            } catch {
                throw "Setting SUPPORT_LOGS_PATH failed ($($writeFailure.Exception.Message)) and SUPPORT_PATH could not be put back to '$oldSupport': $($_.Exception.Message)"
            }
            throw $writeFailure
        }
        Write-Verbose "SUPPORT_PATH is '$supportFolder' and SUPPORT_LOGS_PATH is '$logsFolder'."
    } catch {
        throw "Could not set up the support folders: $($_.Exception.Message)"
    }
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    # In a try, so that a refusal in the function ends the run: outside a try, a throw does not
    # stop a script or function run with -ErrorAction SilentlyContinue, and the run carries on.
    try { Initialize-SupportPath @PSBoundParameters } catch { $PSCmdlet.ThrowTerminatingError($_) }
} else {
    foreach ($name in 'Path', 'LogsPath') {
        # On a target, the current location is the connecting user's own folder.
        if ($PSBoundParameters.ContainsKey($name) -and $PSBoundParameters[$name] -notmatch '^[A-Za-z]:[\\/]') {
            $message = "With a remote target, -$name must be a full path on the target, such as D:\Support, not '$($PSBoundParameters[$name])'."
            # Not throw: checked before any session opens, and a plain throw would not stop a run
            # with -ErrorAction SilentlyContinue, which would then connect with the refused path.
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                    [System.ArgumentException]::new($message), 'RemotePathNotQualified', [System.Management.Automation.ErrorCategory]::InvalidArgument, $PSBoundParameters[$name]))
        }
    }
    if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
        # This script requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
        # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
        $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
    }
    # The target receives the functions as text, so it needs nothing that exists only here.
    $probe = [scriptblock]::Create(@"
param([hashtable]`$Arguments)
Set-StrictMode -Version 3.0
function Test-ElevatedSession {${function:Test-ElevatedSession}}
function Get-MachineVariable {${function:Get-MachineVariable}}
function Write-MachineVariable {${function:Write-MachineVariable}}
function Get-DefaultSupportRoot {${function:Get-DefaultSupportRoot}}
function ConvertTo-FullPath {${function:ConvertTo-FullPath}}
function Initialize-SupportFolder {${function:Initialize-SupportFolder}}
function Enable-FolderCompression {${function:Enable-FolderCompression}}
function Initialize-SupportPath {${function:Initialize-SupportPath}}
Initialize-SupportPath @Arguments
"@)
    # The target does not see -WhatIf, -Confirm or the preferences behind them, so the values in
    # effect here are sent. Like a local run, it asks when $ConfirmPreference is Medium or lower.
    $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium' }
    foreach ($name in 'Path', 'LogsPath') {
        if ($PSBoundParameters.ContainsKey($name)) { $arguments[$name] = $PSBoundParameters[$name] }
    }
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
