#Requires -Version 7.0

<#
.SYNOPSIS
    Defines Reset-AclInheritance, a function that removes explicit ACEs and re-enables inheritance on this computer or on remote targets.

.DESCRIPTION
    Running the script only defines Reset-AclInheritance and its helper; dot-source it
    (. .\Reset-AclInheritance.ps1) to make the function available, then call it.
    Dot-sourcing changes nothing else in the calling scope: strict mode is set inside the
    function.

    Reset-AclInheritance takes -Path, one or more file, folder or registry paths, also from
    the pipeline by value and by property name (FullName or PSPath). For each one it removes
    every explicit ACE, re-enables inheritance and repeats that for everything below a
    folder or key. Supports -WhatIf and -Confirm.

    It also takes the target parameters of Invoke-Command: -ComputerName (WinRM, or SSH with
    -SSHTransport), -HostName (SSH) and -Session, with -Credential, -Port, -UseSSL,
    -ConfigurationName, -UserName, -KeyFilePath, -Subsystem and -ThrottleLimit. With a target,
    -Path names paths on the target and must be fully qualified, and all the paths, piped
    or given, are reset on each target in one connection. Its full help is shown by
    Get-Help Reset-AclInheritance after dot-sourcing.

.EXAMPLE
    . .\Reset-AclInheritance.ps1
    Reset-AclInheritance -Path 'C:\temp' -WhatIf

    Defines the function, then shows what resetting C:\temp and its contents would change.

.EXAMPLE
    . .\Reset-AclInheritance.ps1
    'D:\Share', 'D:\Data' | Reset-AclInheritance -ComputerName FS01

    Defines the function, then resets both folders on FS01 over WinRM.

.NOTES
    Requires administrator rights on the computer whose ACLs change.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Reset-AclInheritance/
#>

# The comment-based help above describes this script, not the function below.
Function Reset-AclInheritance {
    <#
    .SYNOPSIS
    Resets all non-inherited ACEs and re-enables inheritance on an object's ACL.

    .DESCRIPTION
    This function removes all non-inherited Access Control Entries (ACEs) from a file or folder's
    Access Control List (ACL) and re-enables inheritance. If the target is a container (folder),
    the function will recursively apply these changes to all child objects. This is equivalent to
    running 'icacls.exe /reset /t' but using PowerShell .NET classes for better error handling
    and integration. Accepts paths from the pipeline by value and by property name (FullName or
    PSPath), so Get-ChildItem output can be piped in.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or
    -Session it runs the same functions on each target through Invoke-ScriptOnTarget
    (Modules/RemoteTarget). -Path then names paths on the target: each must be a full drive
    path such as C:\Data, a registry path such as HKLM:\Software\Example, or a
    provider-qualified path such as Registry::HKEY_LOCAL_MACHINE\Software\Example, and
    anything else is refused before any connection is made. Paths piped in are collected and
    sent together, so every target is reached once. A target that cannot be reached writes
    an error and the others still run.
    An error that would stop a local run is written as an error for that target;
    -ErrorAction Stop makes it stop the run. A missing path is the one difference: here it is
    reported and the run goes on, but with a target and -ErrorAction Stop it ends that
    target's run, and the paths the target has already reset stay reset.
    -WhatIf, -Confirm and -Verbose apply on each target: the preview or question names the
    target.

    .PARAMETER Path
    One or more paths to the files or folders to reset. This parameter is mandatory.
    Supports both file system paths and registry paths. Accepts pipeline input by value and
    by property name; objects such as Get-ChildItem output bind through FullName or PSPath.
    With a remote target, a fully qualified path on the target.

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

    .INPUTS
    System.String
    System.IO.FileInfo
    Paths, or objects with FullName or PSPath properties, such as Get-ChildItem output.

    .EXAMPLE
    Reset-AclInheritance -Path "C:\temp"

    Resets ACL inheritance for the C:\temp folder and all its contents.

    .EXAMPLE
    Reset-AclInheritance -Path "C:\MyFile.txt" -Verbose

    Resets ACL inheritance for a single file with detailed progress output.

    .EXAMPLE
    Reset-AclInheritance -Path "C:\SecureFolder" -WhatIf

    Shows what would happen if you reset the ACL without actually making changes.

    .EXAMPLE
    'C:\temp', 'C:\SecureFolder' | Reset-AclInheritance

    Resets ACL inheritance for both folders.

    .EXAMPLE
    Reset-AclInheritance -Path 'D:\Share' -ComputerName FS01, FS02 -Credential (Get-Credential)

    Resets D:\Share and its contents on FS01 and FS02 over WinRM.

    .EXAMPLE
    Reset-AclInheritance -Path 'HKLM:\Software\Contoso' -HostName admin@FS01 -KeyFilePath ~/.ssh/id_ed25519 -WhatIf

    Shows what would change under the key on FS01, over SSH, and changes nothing. Needs
    PowerShell 7 here and on FS01.

    .NOTES
    Author: System Administrator
    Purpose: ACL management and security remediation
    Requires: Administrator privileges, SeBackupPrivilege and SeRestorePrivilege recommended
    Similar to: icacls.exe <Path> /reset /t

    Remote targets need the repository's Modules folder next to Scripts on this computer,
    and PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on
    the target, which registers the PowerShell.7 endpoint, and use an account that is an
    administrator on the target. SSH needs the powershell SSH subsystem configured on the
    target.

    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Reset-AclInheritance/
    .LINK
    Get-Acl
    Set-Acl
    #>
    [CmdletBinding(DefaultParameterSetName = 'Local', SupportsShouldProcess = $true)]
    param(
        # Declared for each set by name: declared once for all sets, PowerShell cannot choose
        # between the ComputerName and SSHComputerName sets while it waits for piped input.
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'Local')]
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'ComputerName')]
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'SSHComputerName')]
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'HostName')]
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, ParameterSetName = 'Session')]
        [Alias('FullName', 'PSPath')]
        [String[]]$Path,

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
        # With a target, the paths are collected here and sent in one call from the end block.
        $remotePaths = [System.Collections.Generic.List[string]]::new()
        $processRuns = 0
    }

    process {
        if ($PSCmdlet.ParameterSetName -ne 'Local') {
            $processRuns++
            foreach ($targetPath in $Path) {
                # On a target, a relative path would resolve against the connecting user's own folder.
                if ($targetPath -notmatch '^(?:[A-Za-z]:[\\/]|HK(?:LM|CU):[\\/]|(?:[\w.]+\\)?(?:FileSystem::[A-Za-z]:[\\/]|Registry::HKEY_\w+(?:[\\/]|$)))') {
                    $message = "With a remote target, -Path must be a full path on the target, such as C:\Data, HKLM:\Software\Example or Registry::HKEY_LOCAL_MACHINE\Software\Example, not '$targetPath'."
                    # Not throw: a plain throw does not end a function run with -ErrorAction SilentlyContinue.
                    $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                            [System.ArgumentException]::new($message), 'RemotePathNotQualified', [System.Management.Automation.ErrorCategory]::InvalidArgument, $targetPath))
                }
                $remotePaths.Add($targetPath)
            }
            return
        }
        foreach ($targetPath in $Path) {
            if (-not (Test-Path -LiteralPath $targetPath)) {
                # Here a missing path is reported and the run goes on. On a target, -ErrorAction Stop ends
                # the run there, so the target resets no more paths after the caller has stopped.
                $missingAction = 'Continue'
                if ($ErrorActionPreference -eq 'Stop' -and (Test-Path -LiteralPath 'Variable:PSSenderInfo')) { $missingAction = 'Stop' }
                Write-Error -ErrorAction $missingAction -Message "The object at '$targetPath' does not exist"
                continue
            }

            Write-Verbose -Message "Getting security descriptor for item at '$targetPath'"
            $security_descriptor = Get-Acl -LiteralPath $targetPath
            # Get-Acl has already written why it could not read the item; go on to its children.
            if ($null -ne $security_descriptor) {
                $changed = $false

                if ($security_descriptor.AreAccessRulesProtected) {
                    Write-Verbose -Message "Object at '$targetPath' has disabled inheritance, re-enabling it"
                    $security_descriptor.SetAccessRuleProtection($false, $false)
                    $changed = $true
                }

                $acls = @($security_descriptor.GetAccessRules($true, $false, [System.Security.Principal.NTAccount]))
                foreach ($ace in $acls) {
                    $rights = if ($null -ne $ace.PSObject.Properties['FileSystemRights']) {
                        $ace.FileSystemRights
                    } elseif ($null -ne $ace.PSObject.Properties['RegistryRights']) {
                        $ace.RegistryRights
                    } else {
                        $ace.AccessMask
                    }
                    $ace_string = "$($ace.IdentityReference.Value): $($ace.AccessControlType.ToString()) ($($rights.ToString()))"
                    Write-Verbose -Message "Removing non-inherited ACE at '$targetPath' - $ace_string"
                    $security_descriptor.RemoveAccessRuleSpecific($ace)
                }

                $remainingAcls = @($security_descriptor.GetAccessRules($true, $false, [System.Security.Principal.NTAccount]))
                foreach ($ace in $remainingAcls) {
                    $rights = if ($null -ne $ace.PSObject.Properties['FileSystemRights']) {
                        $ace.FileSystemRights
                    } elseif ($null -ne $ace.PSObject.Properties['RegistryRights']) {
                        $ace.RegistryRights
                    } else {
                        $ace.AccessMask
                    }
                    $aceString = "$($ace.IdentityReference.Value): $($ace.AccessControlType.ToString()) ($($rights.ToString()))"
                    Write-Error -ErrorAction Continue -Message "Failed to remove non-inherited ACE at '$targetPath' - $aceString"
                }
                if ($acls.Count -gt $remainingAcls.Count) {
                    $changed = $true
                }

                if ($changed) {
                    # With several remote targets, the preview and the question have to say which one they mean.
                    $changeTarget = $targetPath
                    if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $changeTarget += " on $([Environment]::MachineName)" }
                    try {
                        if ($PSCmdlet.ShouldProcess($changeTarget, "Persisting new security descriptor that has been reset")) {
                            Write-Verbose -Message "Setting new security descriptor for item at '$targetPath'"
                            Write-SecurityDescriptor -Path $targetPath -AclObject $security_descriptor
                        } else {
                            Write-Verbose -Message "What if: Setting new security descriptor for item at '$targetPath'"
                        }
                    } catch {
                        # A non-interactive -Confirm cannot ask, so ShouldProcess throws. The write sits inside the
                        # if, so nothing changes either way. With -ErrorAction SilentlyContinue or Ignore this throw
                        # is skipped and the walk goes on, still writing nothing (Tests/ConfirmCannotAsk.Tests.ps1).
                        # Not the $approved and return form: return would end the walk at this item, and -WhatIf
                        # would no longer preview the children.
                        throw
                    }
                } else {
                    Write-Verbose -Message "No changes required to the security descriptor for item at '$targetPath'"
                }
            }

            if (Test-Path -LiteralPath $targetPath -PathType Container) {
                Get-ChildItem -LiteralPath $targetPath | ForEach-Object {
                    $childPath = if ($null -ne $_.PSObject.Properties['FullName']) { $_.FullName } else { $_.PSPath }
                    Reset-AclInheritance -Path $childPath
                }
            }
        }
    }

    end {
        # Nothing piped means nothing to reset, so no session is opened.
        if ($PSCmdlet.ParameterSetName -eq 'Local' -or $processRuns -eq 0) {
            return
        }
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
function Reset-AclInheritance {${function:Reset-AclInheritance}}
function Write-SecurityDescriptor {${function:Write-SecurityDescriptor}}
Reset-AclInheritance @Arguments
"@)
        # The target does not see -WhatIf, -Confirm or the preferences behind them, so the values in
        # effect here are sent. Like a local run, it asks when $ConfirmPreference is Medium or lower.
        $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = "$ConfirmPreference" -in 'Low', 'Medium'; Path = $remotePaths.ToArray() }
        # The preference in effect, given as -Verbose or set in the caller's scope.
        if ($VerbosePreference -eq 'Continue') { $arguments['Verbose'] = $true }
        # The target starts with Continue: without Stop there, it would go on resetting paths after the
        # caller has stopped on its first error.
        if ($ErrorActionPreference -eq 'Stop') { $arguments['ErrorAction'] = 'Stop' }
        # The target has its own information preference, which may be Ignore in a reused session, so
        # the caller's is sent when it was given or is Ignore; Invoke-ScriptOnTarget does not pass it on.
        if ($PSBoundParameters.ContainsKey('InformationAction') -or $InformationPreference -eq 'Ignore') { $arguments['InformationAction'] = "$InformationPreference" }
        # $PSScriptRoot in a function is the folder of the file that defines it.
        Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
        # A module does not see this function's error or verbose preference, so they are passed
        # on: an unreachable target then stops the run only when the caller asked for that, and
        # the target's verbose lines are shown when the caller asked for them.
        Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference -Verbose:($VerbosePreference -eq 'Continue')
    }
}

function Write-SecurityDescriptor {
    <#
    .SYNOPSIS
    Writes a security descriptor back to a path through Set-Acl.

    .DESCRIPTION
    Wraps Set-Acl so tests can replace it with a plain object: the real Set-Acl -AclObject
    parameter is typed as System.Security.AccessControl.ObjectSecurity, which a fake
    descriptor does not bind to. Reset-AclInheritance has already confirmed the change, so
    this helper performs no ShouldProcess check of its own.

    .PARAMETER Path
    The path whose security descriptor is written.

    .PARAMETER AclObject
    The security descriptor to write.

    .EXAMPLE
    Write-SecurityDescriptor -Path 'C:\temp' -AclObject $descriptor

    Writes the descriptor to the C:\temp ACL.

    .EXAMPLE
    Write-SecurityDescriptor -Path 'HKLM:\Software\Example' -AclObject $descriptor

    Writes the descriptor to a registry key ACL.

    .NOTES
    Internal helper for Reset-AclInheritance.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Reset-AclInheritance/
    #>
    [CmdletBinding()]
    param(
        [string]$Path,
        $AclObject
    )
    # Set-Acl -LiteralPath fails on a drive-qualified registry path (HKLM:\...) with "The registry
    # key at the specified path does not exist"; the provider-qualified PSPath works for both.
    $providerPath = (Get-Item -LiteralPath $Path -Force).PSPath
    # The caller has confirmed the change, so Set-Acl must not prompt a second time.
    Set-Acl -LiteralPath $providerPath -AclObject $AclObject -Confirm:$false
}
