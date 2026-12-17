#Requires -Version 7.0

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

    .PARAMETER Path
    One or more paths to the files or folders to reset. This parameter is mandatory.
    Supports both file system paths and registry paths. Accepts pipeline input by value and
    by property name; objects such as Get-ChildItem output bind through FullName or PSPath.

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

    .NOTES
    Author: System Administrator
    Purpose: ACL management and security remediation
    Requires: Administrator privileges, SeBackupPrivilege and SeRestorePrivilege recommended
    Similar to: icacls.exe <Path> /reset /t

    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Reset-AclInheritance/
    .LINK
    Get-Acl
    Set-Acl
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('FullName', 'PSPath')]
        [String[]]$Path
    )

    process {
        foreach ($targetPath in $Path) {
            if (-not (Test-Path -LiteralPath $targetPath)) {
                Write-Error -ErrorAction Continue -Message "The object at '$targetPath' does not exist"
                continue
            }

            Write-Verbose -Message "Getting security descriptor for item at '$targetPath'"
            $security_descriptor = Get-Acl -LiteralPath $targetPath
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
                try {
                    if ($PSCmdlet.ShouldProcess($targetPath, "Persisting new security descriptor that has been reset")) {
                        Write-Verbose -Message "Setting new security descriptor for item at '$targetPath'"
                        Write-SecurityDescriptor -Path $targetPath -AclObject $security_descriptor
                    } else {
                        Write-Verbose -Message "What if: Setting new security descriptor for item at '$targetPath'"
                    }
                } catch {
                    # A non-interactive -Confirm cannot prompt; end the run with an error and change nothing.
                    throw
                }
            } else {
                Write-Verbose -Message "No changes required to the security descriptor for item at '$targetPath'"
            }

            if (Test-Path -LiteralPath $targetPath -PathType Container) {
                Get-ChildItem -LiteralPath $targetPath | ForEach-Object {
                    $childPath = if ($null -ne $_.PSObject.Properties['FullName']) { $_.FullName } else { $_.PSPath }
                    Reset-AclInheritance -Path $childPath
                }
            }
        }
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
