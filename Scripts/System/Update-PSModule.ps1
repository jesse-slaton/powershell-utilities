#Requires -Version 7.0

<#
.SYNOPSIS
    Defines Update-PSModule, a function that updates installed PowerShell Gallery modules and removes older versions, on this computer or on remote targets.

.DESCRIPTION
    Running the script only defines the Update-PSModule function (and the helpers it
    uses); dot-source it (. .\Update-PSModule.ps1) to make the function available, then
    call it. Dot-sourcing changes nothing else in the calling scope: strict mode is set
    inside the function.

    Update-PSModule returns with a warning unless the session is elevated. It lists the
    modules installed with PSResourceGet (Get-InstalledPSResource) that match -Name. For
    each one it compares the installed version with Find-PSResource and, when the gallery
    version is newer, runs Update-PSResource -Scope AllUsers -TrustRepository -AcceptLicense
    -Force. It then uninstalls every installed version except the most recently published
    one. At the end it lists the modules whose version changed. Progress goes to the
    information stream, which the console shows as it shows Write-Host output.

    Update-PSModule takes -Name (default '*', also by position and from the pipeline) and
    -AllowPrerelease, and the target parameters of Invoke-Command: -ComputerName (WinRM, or
    SSH with -SSHTransport), -HostName (SSH) and -Session, with -Credential, -Port, -UseSSL,
    -ConfigurationName, -UserName, -KeyFilePath, -Subsystem and -ThrottleLimit. With a
    target it sends itself to each one through Invoke-ScriptOnTarget (Modules/RemoteTarget)
    and runs there, elevation check included, with the names piped or given sent together.
    Its full help is shown by Get-Help Update-PSModule after dot-sourcing.
    The old name Update-Modules still works as an alias.

.EXAMPLE
    . .\Update-PSModule.ps1
    Update-PSModule

    Defines the function, then updates all installed gallery modules.

.EXAMPLE
    . .\Update-PSModule.ps1
    Update-PSModule -Name 'Az.*' -WhatIf

    Shows what would be updated and uninstalled for the Az modules without changing them.

.EXAMPLE
    . .\Update-PSModule.ps1
    Update-PSModule -ComputerName PC01, PC02 -WhatIf

    Shows what would be updated and uninstalled on PC01 and PC02, over WinRM.

.NOTES
    Update-PSModule requires administrator rights, Microsoft.PowerShell.PSResourceGet
    (built into PowerShell 7.4 and later; Get-InstalledPSResource, Find-PSResource,
    Update-PSResource, Uninstall-PSResource) and internet access to the PowerShell Gallery.
    Only modules installed with PSResourceGet are processed.

    Under pwsh, PSResourceGet works on the PowerShell 7 module folders, so it does not
    see or update modules installed for Windows PowerShell.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Update-PSModule/
#>

# The comment-based help above describes this script, not the function below.
function Test-IsAdministrator {
    <#
    .SYNOPSIS
        Returns whether the current session is elevated.

    .DESCRIPTION
        Wrapped in its own function so tests can mock it; the Windows principal check
        cannot run on a non-Windows host.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Update-PSModule/
    #>
    [CmdletBinding()]
    param ()

    Set-StrictMode -Version 3.0
    ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] 'Administrator')
}

function Write-ColoredInformation {
    <#
    .SYNOPSIS
        Writes a line in a color to the information stream, which the console shows as it shows Write-Host output.

    .DESCRIPTION
        Write-Host is banned by STANDARDS.md rule 3. This writes the kind of record Write-Host
        writes (a HostInformationMessage, shown even when $InformationPreference is
        SilentlyContinue), so the progress lines still reach the console in color, also from
        a remote target, and a caller can still capture them with 6>. Like Write-Host it keeps
        the console's background color, and -InformationAction Ignore silences it.

    .PARAMETER Message
        The text to write.

    .PARAMETER ForegroundColor
        The text color.

    .EXAMPLE
        Write-ColoredInformation -Message 'No modules found.' -ForegroundColor Gray

        Writes the line in gray.

    .NOTES
        Internal helper for Update-PSModule.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Update-PSModule/
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Message,

        [Parameter(Mandatory = $true)]
        [System.ConsoleColor]$ForegroundColor
    )

    Set-StrictMode -Version 3.0
    if ($InformationPreference -eq 'Ignore') { return }
    $data = [System.Management.Automation.HostInformationMessage]@{ Message = $Message; ForegroundColor = $ForegroundColor }
    # Without a background the record is drawn on black. Copy the console's, as Write-Host does
    # (-1, no color, on a host without a console background).
    $data.BackgroundColor = $Host.UI.RawUI.BackgroundColor
    Write-Information -MessageData $data -InformationAction Continue
}

function Update-PSModule {
    <#
    .SYNOPSIS
        Updates installed PowerShell Gallery modules and removes their older versions.

    .DESCRIPTION
        Returns with a warning unless the session is elevated. Lists the modules installed
        with PSResourceGet that match -Name, runs Update-PSResource -Scope AllUsers when the
        gallery has a newer version, then uninstalls every installed version except the
        most recently published one. Ends by listing the modules whose version changed. Supports -WhatIf and -Confirm for
        each update and uninstall; the gallery version check still runs under -WhatIf.

        With no target parameter it runs on this computer. With -ComputerName, -HostName or
        -Session it runs the same functions on each target through Invoke-ScriptOnTarget
        (Modules/RemoteTarget), so the elevation check, the gallery lookups and the changes
        all happen on the target. Names piped in are collected and sent together, so every
        target is reached once (with -ComputerName and -SSHTransport, PowerShell does not
        accept piped names: use -HostName for that). A target that cannot be reached writes an error and the
        others still run.
        An error that would stop a local run is written as an error for that target;
        -ErrorAction Stop makes it stop the run.
        -WhatIf and -Confirm apply to each target: the preview or question names the target.

    .PARAMETER AllowPrerelease
        Passed to Update-PSResource as -Prerelease. Uninstall-PSResource receives
        -Prerelease only when the removed version is itself a prerelease. The version check
        uses Find-PSResource without -Prerelease, so an update runs only when a newer stable
        version exists.

    .PARAMETER Name
        Module name or wildcard to process. Default '*'. Accepts pipeline input by value
        and by property name; each piped name is processed in turn. With -ComputerName and
        -SSHTransport, give one name with -Name: to pipe names over SSH, use -HostName.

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
        this function needs PowerShell 7 and the WinRM default is Windows PowerShell 5.1.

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
        Update-PSModule -Name 'Az.*' -WhatIf

        Shows what would be updated and uninstalled for the Az modules without changing them.

    .EXAMPLE
        'Pester', 'PSScriptAnalyzer' | Update-PSModule -ComputerName PC01, PC02 -Credential (Get-Credential)

        Updates the two modules on PC01 and PC02 over WinRM, one connection to each.

    .EXAMPLE
        Update-PSModule -HostName admin@PC01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf

        Shows what would change on PC01, over SSH, and changes nothing. Needs PowerShell 7
        here and on PC01.

    .NOTES
        Remote targets need the repository's Modules folder next to Scripts on this computer,
        and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
        the target, which registers the PowerShell.7 endpoint, and use an account that is an
        administrator on the target. SSH needs the powershell SSH subsystem configured on the
        target. Each target needs internet access to the PowerShell Gallery.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Update-PSModule/
    #>
    [Alias('Update-Modules')] # the name before #398
    [CmdletBinding(DefaultParameterSetName = 'Local', SupportsShouldProcess)]
    param (
        [switch]$AllowPrerelease,

        # Declared for each set by name. -Name is optional, so PowerShell cannot choose between
        # the ComputerName and SSHComputerName sets while it waits for piped input unless only
        # one of them takes it: piped names go with -ComputerName over WinRM or with -HostName.
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName, ParameterSetName = 'Local')]
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName, ParameterSetName = 'ComputerName')]
        [Parameter(Position = 0, ParameterSetName = 'SSHComputerName')]
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName, ParameterSetName = 'HostName')]
        [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName, ParameterSetName = 'Session')]
        [string]$Name = '*',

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
        # With a target, the names are collected here and sent in one call from the end block.
        $remoteNames = [System.Collections.Generic.List[string]]::new()
        $processRuns = 0
    }

    process {
        if ($PSCmdlet.ParameterSetName -ne 'Local') {
            $processRuns++
            if ($PSBoundParameters.ContainsKey('Name')) { $remoteNames.Add($Name) }
            return
        }

        # Test admin privileges without using -Requires RunAsAdministrator,
        # which causes a nasty error message, if trying to load the function within a PS profile but without admin privileges
        if (-not (Test-IsAdministrator)) {
            Write-Warning ("Function {0} needs admin privileges. Break now." -f $MyInvocation.MyCommand)
            return
        }

        # PSResourceGet ships with PowerShell 7.4 and later; on older hosts it must be installed first.
        if (-not (Get-Command -Name Find-PSResource -ErrorAction SilentlyContinue)) {
            $missing = 'Update-PSModule requires the Microsoft.PowerShell.PSResourceGet module. Install it or upgrade to PowerShell 7.4 or later.'
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                    [System.Management.Automation.CommandNotFoundException]::new($missing),
                    'PSResourceGetMissing',
                    [System.Management.Automation.ErrorCategory]::ObjectNotFound,
                    'Microsoft.PowerShell.PSResourceGet'))
        }

        # Get all installed modules
        Write-ColoredInformation -Message 'Retrieving all installed modules ...' -ForegroundColor Green
        # No match is not an error here: the empty list is reported as "No modules found." below.
        # Get-InstalledPSResource returns every installed version, so keep the highest version of
        # each module. An array, so .Count also works on one module under strict mode.
        $currentModules = @(Get-InstalledPSResource -Name $Name -ErrorAction SilentlyContinue |
                Where-Object { $_.PSObject.Properties['Type'] -and $_.Type -eq 'Module' } |
                Group-Object -Property Name |
                ForEach-Object { $_.Group | Sort-Object -Property Version -Descending | Select-Object -First 1 } |
                Select-Object Name, Version |
                Sort-Object Name)

        if (-not $currentModules) {
            Write-ColoredInformation -Message 'No modules found.' -ForegroundColor Gray
            return
        } else {
            $modulesCount = $currentModules.Count
            $digitsLength = $modulesCount.ToString().Length
            Write-ColoredInformation -Message ('{0} modules found.' -f $modulesCount) -ForegroundColor Gray
        }

        # Show status of AllowPrerelease Switch
        Write-ColoredInformation -Message '' -ForegroundColor Gray
        if ($AllowPrerelease) {
            Write-ColoredInformation -Message 'Updating installed modules to the latest PreRelease version ...' -ForegroundColor Green
        } else {
            Write-ColoredInformation -Message 'Updating installed modules to the latest Production version ...' -ForegroundColor Green
        }

        # Loop through the installed modules and update them if a newer version is available
        $i = 0
        foreach ($module in $currentModules) {
            $i++
            $counter = ("[{0,$digitsLength}/{1,$digitsLength}]" -f $i, $modulesCount)
            $counterLength = $counter.Length
            # With several remote targets, the preview and the question have to say which one they mean.
            $changeTarget = $module.Name
            if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget += " on $([Environment]::MachineName)" }
            Write-ColoredInformation -Message ('{0} Checking for updated version of module {1} ...' -f $counter, $module.Name) -ForegroundColor Green
            try {
                $latest = Find-PSResource -Name $module.Name -ErrorAction Stop
                if ([version]$module.Version -lt [version]$latest.Version) {
                    if ($PSCmdlet.ShouldProcess($changeTarget, "Update to version $($latest.Version)")) {
                        Update-PSResource -Name $module.Name -Prerelease:$AllowPrerelease -AcceptLicense -Scope AllUsers -TrustRepository -Force:$True -ErrorAction Stop -WhatIf:$false -Confirm:$false
                    }
                }
            } catch {
                Write-ColoredInformation -Message ("{0,$counterLength} Error updating module {1}!" -f ' ', $module.Name) -ForegroundColor Red
            }

            # Retrieve newest version number and remove old(er) version(s) if any
            $allVersions = @(Get-InstalledPSResource -Name $module.Name |
                    Where-Object { $_.PSObject.Properties['Type'] -and $_.Type -eq 'Module' } |
                    Sort-Object PublishedDate -Descending)
            $mostRecentVersion = $allVersions[0].Version
            if ($allVersions.Count -gt 1 ) {
                foreach ($version in $allVersions) {
                    if ($version.Version -ne $mostRecentVersion) {
                        try {
                            if ($PSCmdlet.ShouldProcess($changeTarget, "Uninstall version $($version.Version)")) {
                                $isPrerelease = $false
                                $isPrereleaseProperty = $version.PSObject.Properties['IsPrerelease']
                                $prereleaseProperty = $version.PSObject.Properties['Prerelease']
                                if ($null -ne $isPrereleaseProperty -and $null -ne $isPrereleaseProperty.Value) {
                                    $isPrerelease = [bool]$isPrereleaseProperty.Value
                                } elseif ($null -ne $prereleaseProperty -and -not [string]::IsNullOrWhiteSpace([string]$prereleaseProperty.Value)) {
                                    $isPrerelease = $true
                                }
                                Write-ColoredInformation -Message ("{0,$counterLength} Uninstalling previous version {1} of module {2} ..." -f ' ', $version.Version, $module.Name) -ForegroundColor Gray
                                Uninstall-PSResource -Name $module.Name -Version $version.Version -ErrorAction Stop -Prerelease:$isPrerelease -WhatIf:$false -Confirm:$false
                            }
                        } catch {
                            Write-Warning ("{0,$counterLength} Error uninstalling previous version {1} of module {2}!" -f ' ', $version.Version, $module.Name)
                        }
                    }
                }
            }
        }

        # Get the new module versions for comparing them to to previous one if updated
        $newModules = @(Get-InstalledPSResource -Name $Name |
                Where-Object { $_.PSObject.Properties['Type'] -and $_.Type -eq 'Module' } |
                Group-Object -Property Name |
                ForEach-Object { $_.Group | Sort-Object -Property Version -Descending | Select-Object -First 1 } |
                Select-Object Name, Version |
                Sort-Object Name)
        if ($newModules) {
            Write-ColoredInformation -Message '' -ForegroundColor Gray
            Write-ColoredInformation -Message 'List of updated modules:' -ForegroundColor Green
            $noUpdatesFound = $true
            foreach ($module in $newModules) {
                $currentVersion = @($currentModules | Where-Object { $_.Name -eq $module.Name })
                if ($currentVersion.Count -eq 0) {
                    # An update can install a dependency that matches -Name but was not there before.
                    $noUpdatesFound = $false
                    Write-ColoredInformation -Message ('- Installed module {0} version {1}' -f $module.Name, $module.Version) -ForegroundColor Green
                } elseif ($currentVersion[0].Version -notlike $module.Version) {
                    $noUpdatesFound = $false
                    Write-ColoredInformation -Message ('- Updated module {0} from version {1} to {2}' -f $module.Name, $currentVersion[0].Version, $module.Version) -ForegroundColor Green
                }
            }

            if ($noUpdatesFound) {
                Write-ColoredInformation -Message 'No modules were updated.' -ForegroundColor Gray
            }
        }
    }

    end {
        # Nothing piped means nothing to update, so no session is opened.
        if ($PSCmdlet.ParameterSetName -eq 'Local' -or $processRuns -eq 0) {
            return
        }
        if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
            # This function requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
            # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
            $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
        }
        # The target receives the functions as text, so it needs nothing that exists only here.
        # Called with no target parameter, the function takes its local path there, and the names
        # are piped to it as they were here; with none, it gets its default '*'.
        $probe = [scriptblock]::Create(@"
param([hashtable]`$Arguments, [string[]]`$Name = '*')
Set-StrictMode -Version 3.0
function Test-IsAdministrator {${function:Test-IsAdministrator}}
function Write-ColoredInformation {${function:Write-ColoredInformation}}
function Update-PSModule {${function:Update-PSModule}}
`$Name | Update-PSModule @Arguments
"@)
        # The target does not see -WhatIf, -Confirm or the preferences behind them, so the values in
        # effect here are sent. Like a local run, it asks when $ConfirmPreference is Medium or lower.
        $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium' }
        # A plain bool, because a SwitchParameter does not survive the trip to the target as one.
        if ($PSBoundParameters.ContainsKey('AllowPrerelease')) { $arguments['AllowPrerelease'] = [bool]$AllowPrerelease }
        # The target has its own information preference, which may be Ignore in a reused session, so
        # the caller's is always sent; Invoke-ScriptOnTarget does not pass it on.
        $arguments['InformationAction'] = "$InformationPreference"
        # The target starts with Continue: without Stop there, it would go on updating modules after the
        # caller has stopped on its first error.
        if ($ErrorActionPreference -eq 'Stop') { $arguments['ErrorAction'] = 'Stop' }
        $argumentList = @($arguments)
        if ($remoteNames.Count -gt 0) { $argumentList += , $remoteNames.ToArray() }
        # $PSScriptRoot in a function is the folder of the file that defines it.
        Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
        # A module does not see this function's error preference, so it is passed on: an
        # unreachable target then stops the run only when the caller asked for that.
        Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $argumentList -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
    }
}
