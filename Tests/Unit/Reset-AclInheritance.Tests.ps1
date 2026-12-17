Set-StrictMode -Version 3.0
BeforeDiscovery {
    $script:OnWindows = $env:OS -eq 'Windows_NT'
}
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-Acl -Parameter LiteralPath
    Register-CommandStub -Name Set-Acl -Parameter LiteralPath, AclObject -Switch Confirm
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    function New-TestDescriptor {
        param(
            [bool]$Protected = $true,
            [object[]]$Aces = @(),
            [object[]]$UnremovableAces = @(),
            [bool]$LeaveSynchronizeRule = $false
        )

        $aceList = [System.Collections.Generic.List[object]]::new()
        foreach ($ace in $Aces) { $aceList.Add($ace) }
        $descriptor = [pscustomobject]@{
            AreAccessRulesProtected = $Protected
            Aces                    = $aceList
            UnremovableAces         = @($UnremovableAces)
            LeaveSynchronizeRule    = $LeaveSynchronizeRule
            RemovedAces             = [System.Collections.Generic.List[object]]::new()
            ProtectionChanged       = $false
            ProtectionArgs          = @()
        }
        $descriptor | Add-Member -MemberType ScriptMethod -Name SetAccessRuleProtection -Value {
            param($isProtected, $preserveInheritance)
            $this.ProtectionChanged = $true
            $this.ProtectionArgs = @($isProtected, $preserveInheritance)
        }
        $descriptor | Add-Member -MemberType ScriptMethod -Name GetAccessRules -Value {
            param($includeExplicit, $includeInherited, $targetType)
            , @($this.Aces)
        }
        $descriptor | Add-Member -MemberType ScriptMethod -Name RemoveAccessRuleSpecific -Value {
            param($rule)
            $this.RemovedAces.Add($rule)
            foreach ($unremovable in $this.UnremovableAces) {
                if ([object]::ReferenceEquals($unremovable, $rule)) { return }
            }
            for ($index = $this.Aces.Count - 1; $index -ge 0; $index--) {
                if ([object]::ReferenceEquals($this.Aces[$index], $rule)) {
                    $this.Aces.RemoveAt($index)
                    break
                }
            }
        }
        $descriptor | Add-Member -MemberType ScriptMethod -Name RemoveAccessRule -Value {
            param($rule)
            $this.RemovedAces.Add($rule)
            if ($this.LeaveSynchronizeRule) {
                for ($index = 0; $index -lt $this.Aces.Count; $index++) {
                    if ([object]::ReferenceEquals($this.Aces[$index], $rule)) {
                        $this.Aces[$index] = [pscustomobject]@{
                            IdentityReference = $rule.IdentityReference
                            AccessControlType = $rule.AccessControlType
                            FileSystemRights  = [System.Security.AccessControl.FileSystemRights]::Synchronize
                        }
                        break
                    }
                }
                return $true
            }
            for ($index = $this.Aces.Count - 1; $index -ge 0; $index--) {
                if ([object]::ReferenceEquals($this.Aces[$index], $rule)) {
                    $this.Aces.RemoveAt($index)
                    break
                }
            }
            return $true
        }
        $descriptor
    }
}

AfterAll {
    Remove-CommandStub -Name Get-Acl, Set-Acl
}

Describe 'Reset-AclInheritance' {
    BeforeEach {
        Mock Write-Verbose { }
        Mock Write-Error { }
        Mock Write-SecurityDescriptor { }
    }

    It 're-enables inheritance, removes explicit ACEs, and persists the reset descriptor' {
        $ace = [pscustomobject]@{
            IdentityReference = [pscustomobject]@{ Value = 'Everyone' }
            AccessControlType = [System.Security.AccessControl.AccessControlType]::Allow
            FileSystemRights  = [System.Security.AccessControl.FileSystemRights]::FullControl
        }
        $descriptor = New-TestDescriptor -Protected $true -Aces @($ace)
        Mock Get-Acl { $descriptor }
        Mock Test-Path { $true }
        Mock Get-ChildItem { }

        Reset-AclInheritance -Path 'C:\temp'

        $descriptor.ProtectionChanged | Should -BeTrue
        $descriptor.ProtectionArgs | Should -Be @($false, $false)
        $descriptor.RemovedAces.Count | Should -Be 1
        Should -Invoke Write-SecurityDescriptor -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\temp' }
    }

    It 'reads the rights from RegistryRights when the rule has no FileSystemRights' {
        $ace = [pscustomobject]@{
            IdentityReference = [pscustomobject]@{ Value = 'Everyone' }
            AccessControlType = [System.Security.AccessControl.AccessControlType]::Allow
            RegistryRights    = [System.Security.AccessControl.RegistryRights]::FullControl
        }
        $descriptor = New-TestDescriptor -Protected $false -Aces @($ace)
        Mock Get-Acl { $descriptor }
        Mock Test-Path { $true }
        Mock Get-ChildItem { }

        Reset-AclInheritance -Path 'HKLM:\SOFTWARE\Example'

        $descriptor.RemovedAces.Count | Should -Be 1
        Should -Invoke Write-Error -Times 0 -Exactly
        Should -Invoke Write-Verbose -Times 1 -Exactly -ParameterFilter { $Message -like '*Everyone: Allow (FullControl)' }
    }

    It 'writes nothing when the ACL is already inherited and has no explicit ACEs' {
        $descriptor = New-TestDescriptor -Protected $false -Aces @()
        Mock Get-Acl { $descriptor }
        Mock Test-Path { $true }
        Mock Get-ChildItem { }

        Reset-AclInheritance -Path 'C:\temp'

        $descriptor.ProtectionChanged | Should -BeFalse
        $descriptor.RemovedAces.Count | Should -Be 0
        Should -Invoke Write-SecurityDescriptor -Times 0 -Exactly
    }

    It 'writes an error and persists nothing when a rule is left behind' {
        $ace = [pscustomobject]@{
            IdentityReference = [pscustomobject]@{ Value = 'Everyone' }
            AccessControlType = [System.Security.AccessControl.AccessControlType]::Allow
            FileSystemRights  = [System.Security.AccessControl.FileSystemRights]::FullControl
        }
        $descriptor = New-TestDescriptor -Protected $false -Aces @($ace) -UnremovableAces @($ace)
        Mock Get-Acl { $descriptor }
        Mock Test-Path { $true }
        Mock Get-ChildItem { }

        Reset-AclInheritance -Path 'C:\temp'

        Should -Invoke Write-Error -Times 1 -Exactly -ParameterFilter {
            $Message -eq "Failed to remove non-inherited ACE at 'C:\temp' - Everyone: Allow (FullControl)"
        }
        Should -Invoke Write-SecurityDescriptor -Times 0 -Exactly
    }

    It 'writes one error per rule left behind and persists the successful removals' {
        $removedAce = [pscustomobject]@{
            IdentityReference = [pscustomobject]@{ Value = 'Everyone' }
            AccessControlType = [System.Security.AccessControl.AccessControlType]::Allow
            FileSystemRights  = [System.Security.AccessControl.FileSystemRights]::FullControl
        }
        $leftModifyAce = [pscustomobject]@{
            IdentityReference = [pscustomobject]@{ Value = 'Everyone' }
            AccessControlType = [System.Security.AccessControl.AccessControlType]::Allow
            FileSystemRights  = [System.Security.AccessControl.FileSystemRights]::Modify
        }
        $leftReadAce = [pscustomobject]@{
            IdentityReference = [pscustomobject]@{ Value = 'Everyone' }
            AccessControlType = [System.Security.AccessControl.AccessControlType]::Allow
            FileSystemRights  = [System.Security.AccessControl.FileSystemRights]::ReadAndExecute
        }
        $descriptor = New-TestDescriptor -Protected $false -Aces @($removedAce, $leftModifyAce, $leftReadAce) -UnremovableAces @($leftModifyAce, $leftReadAce)
        Mock Get-Acl { $descriptor }
        Mock Test-Path { $true }
        Mock Get-ChildItem { }

        Reset-AclInheritance -Path 'C:\temp'

        Should -Invoke Write-Error -Times 2 -Exactly
        Should -Invoke Write-Error -Times 1 -Exactly -ParameterFilter { $Message -like '*Allow (Modify)*' }
        Should -Invoke Write-Error -Times 1 -Exactly -ParameterFilter { $Message -like '*Allow (ReadAndExecute)*' }
        $descriptor.Aces.Count | Should -Be 2
        Should -Invoke Write-SecurityDescriptor -Times 1 -Exactly
    }

    It 'removes the matching entry exactly when RemoveAccessRule would leave a Synchronize-only rule' {
        $ace = [pscustomobject]@{
            IdentityReference = [pscustomobject]@{ Value = 'Everyone' }
            AccessControlType = [System.Security.AccessControl.AccessControlType]::Allow
            FileSystemRights  = [System.Security.AccessControl.FileSystemRights]::FullControl
        }
        $descriptor = New-TestDescriptor -Protected $true -Aces @($ace) -LeaveSynchronizeRule $true
        Mock Get-Acl { $descriptor }
        Mock Test-Path { $true }
        Mock Get-ChildItem { }

        Reset-AclInheritance -Path 'C:\temp'

        $descriptor.Aces.Count | Should -Be 0
        Should -Invoke Write-Error -Times 0 -Exactly
        Should -Invoke Write-SecurityDescriptor -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\temp' }
    }

    It 'recurses into file system children by FullName' {
        $descriptor = New-TestDescriptor -Protected $true -Aces @()
        Mock Get-Acl { $descriptor }
        Mock Test-Path {
            if ($PathType -eq 'Container') { return $LiteralPath -eq 'C:\temp' }
            return $LiteralPath -in 'C:\temp', 'C:\temp\child.txt'
        }
        Mock Get-ChildItem { [pscustomobject]@{ FullName = 'C:\temp\child.txt' } }

        Reset-AclInheritance -Path 'C:\temp'

        Should -Invoke Write-SecurityDescriptor -Times 2 -Exactly
        Should -Invoke Write-SecurityDescriptor -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\temp\child.txt' }
    }

    It 'recurses a registry child by PSPath when it has no FullName' {
        $descriptor = New-TestDescriptor -Protected $true -Aces @()
        Mock Get-Acl { $descriptor }
        Mock Test-Path {
            if ($PathType -eq 'Container') { return $LiteralPath -eq 'HKLM:\SOFTWARE\Example' }
            return $LiteralPath -in 'HKLM:\SOFTWARE\Example', 'HKLM:\SOFTWARE\Example\Child'
        }
        Mock Get-ChildItem { [pscustomobject]@{ PSPath = 'HKLM:\SOFTWARE\Example\Child' } }

        Reset-AclInheritance -Path 'HKLM:\SOFTWARE\Example'

        Should -Invoke Write-SecurityDescriptor -Times 2 -Exactly
        Should -Invoke Write-SecurityDescriptor -Times 1 -Exactly -ParameterFilter { $Path -eq 'HKLM:\SOFTWARE\Example\Child' }
    }

    It 'writes an error for a missing path' {
        Mock Get-Acl { throw 'should not be reached' }
        Mock Test-Path { $false }
        Mock Get-ChildItem { }

        Reset-AclInheritance -Path 'C:\missing'

        Should -Invoke Write-Error -Times 1 -Exactly -ParameterFilter { $Message -eq "The object at 'C:\missing' does not exist" }
        Should -Invoke Write-SecurityDescriptor -Times 0 -Exactly
    }

    It 'handles each path piped as a string' {
        $descriptors = @{
            'C:\first'  = New-TestDescriptor -Protected $true -Aces @()
            'C:\second' = New-TestDescriptor -Protected $true -Aces @()
        }
        Mock Get-Acl { $descriptors[$LiteralPath] }
        Mock Test-Path { $true }
        Mock Get-ChildItem { }
        $paths = @('C:\first', 'C:\second')

        $paths | Reset-AclInheritance

        Should -Invoke Write-SecurityDescriptor -Times 2 -Exactly
        Should -Invoke Write-SecurityDescriptor -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\first' }
        Should -Invoke Write-SecurityDescriptor -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\second' }
    }

    It 'handles each FileInfo object piped from Get-ChildItem' {
        $directory = Join-Path -Path $TestDrive -ChildPath 'piped-files'
        $null = New-Item -ItemType Directory -Path $directory
        $first = Join-Path -Path $directory -ChildPath 'first.txt'
        $second = Join-Path -Path $directory -ChildPath 'second.txt'
        [System.IO.File]::WriteAllText($first, 'a')
        [System.IO.File]::WriteAllText($second, 'b')
        $descriptors = @{
            $first  = New-TestDescriptor -Protected $true -Aces @()
            $second = New-TestDescriptor -Protected $true -Aces @()
        }
        $files = @(Get-ChildItem -LiteralPath $directory -Filter '*.txt' | Sort-Object Name)
        Mock Get-Acl { $descriptors[$LiteralPath] }
        Mock Get-ChildItem { }

        $files | Reset-AclInheritance

        Should -Invoke Write-SecurityDescriptor -Times 2 -Exactly
        Should -Invoke Write-SecurityDescriptor -Times 1 -Exactly -ParameterFilter { $Path -eq $first }
        Should -Invoke Write-SecurityDescriptor -Times 1 -Exactly -ParameterFilter { $Path -eq $second }
    }

    It 'binds paths from FullName and PSPath properties' {
        $descriptors = @{
            'C:\fullname' = New-TestDescriptor -Protected $true -Aces @()
            'C:\pspath'   = New-TestDescriptor -Protected $true -Aces @()
        }
        Mock Get-Acl { $descriptors[$LiteralPath] }
        Mock Test-Path { $true }
        Mock Get-ChildItem { }
        $piped = @([pscustomobject]@{ FullName = 'C:\fullname' }, [pscustomobject]@{ PSPath = 'C:\pspath' })

        $piped | Reset-AclInheritance

        Should -Invoke Write-SecurityDescriptor -Times 2 -Exactly
        Should -Invoke Write-SecurityDescriptor -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\fullname' }
        Should -Invoke Write-SecurityDescriptor -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\pspath' }
    }

    It 'writes nothing under -WhatIf, including for children' {
        $ace = [pscustomobject]@{
            IdentityReference = [pscustomobject]@{ Value = 'Everyone' }
            AccessControlType = [System.Security.AccessControl.AccessControlType]::Allow
            FileSystemRights  = [System.Security.AccessControl.FileSystemRights]::FullControl
        }
        $descriptor = New-TestDescriptor -Protected $true -Aces @($ace)
        Mock Get-Acl { $descriptor }
        Mock Test-Path {
            if ($PathType -eq 'Container') { return $LiteralPath -eq 'C:\temp' }
            return $LiteralPath -in 'C:\temp', 'C:\temp\child.txt'
        }
        Mock Get-ChildItem { [pscustomobject]@{ FullName = 'C:\temp\child.txt' } }

        Reset-AclInheritance -Path 'C:\temp' -WhatIf

        Should -Invoke Write-SecurityDescriptor -Times 0 -Exactly
    }
}

Describe 'Reset-AclInheritance on a real Windows folder' -Skip:(-not $script:OnWindows) {
    It 'removes every explicit ACE and re-enables inheritance in one run' {
        $folder = Join-Path -Path $TestDrive -ChildPath 'acl-reset'
        $null = [System.IO.Directory]::CreateDirectory($folder)
        try {
            # The two Authenticated Users (AU) entries are the pair a folder gets from the root of C:. With
            # RemoveAccessRule they left one entry that granted only Synchronize. $TestDrive does not
            # inherit them, so they are set here.
            $acl = Get-Acl -LiteralPath $folder
            $acl.SetSecurityDescriptorSddlForm(
                'D:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;;0x1301bf;;;AU)(A;OICIIO;SDGXGWGR;;;AU)(A;OICI;FA;;;WD)',
                [System.Security.AccessControl.AccessControlSections]::Access)
            Set-Acl -LiteralPath $folder -AclObject $acl

            $before = Get-Acl -LiteralPath $folder
            $before.AreAccessRulesProtected | Should -BeTrue
            @($before.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier])).Count | Should -Be 5

            Reset-AclInheritance -Path $folder -Confirm:$false

            $after = Get-Acl -LiteralPath $folder
            $after.AreAccessRulesProtected | Should -BeFalse
            @($after.GetAccessRules($true, $false, [System.Security.Principal.SecurityIdentifier])).Count | Should -Be 0
        } finally {
            # Restore full control before cleanup so the folder can always be deleted, even if the reset failed.
            if ([System.IO.Directory]::Exists($folder)) {
                $restoreAcl = Get-Acl -LiteralPath $folder
                $restoreAcl.SetAccessRuleProtection($false, $true)
                $restoreRule = [System.Security.AccessControl.FileSystemAccessRule]::new(
                    [System.Security.Principal.WindowsIdentity]::GetCurrent().User,
                    [System.Security.AccessControl.FileSystemRights]::FullControl,
                    [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit',
                    [System.Security.AccessControl.PropagationFlags]::None,
                    [System.Security.AccessControl.AccessControlType]::Allow)
                $restoreAcl.AddAccessRule($restoreRule)
                Set-Acl -LiteralPath $folder -AclObject $restoreAcl
                Remove-Item -LiteralPath $folder -Recurse -Force
            }
        }
    }
}

Describe 'Write-SecurityDescriptor' {
    It 'does not let Set-Acl prompt again' {
        Mock Get-Item { [pscustomobject]@{ PSPath = 'p' } }
        Mock Set-Acl { } -RemoveParameterType AclObject

        Write-SecurityDescriptor -Path 'C:\temp' -AclObject 'descriptor'

        Should -Invoke Set-Acl -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters.ContainsKey('Confirm') -and -not $PesterBoundParameters['Confirm'] }
    }

    It 'writes through the provider-qualified path, which Set-Acl needs for a registry key' {
        $providerPath = 'Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Example'
        Mock Get-Item { [pscustomobject]@{ PSPath = $providerPath } } -ParameterFilter { $LiteralPath -eq 'HKLM:\SOFTWARE\Example' }
        Mock Set-Acl { } -RemoveParameterType AclObject

        Write-SecurityDescriptor -Path 'HKLM:\SOFTWARE\Example' -AclObject 'descriptor'

        Should -Invoke Set-Acl -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $providerPath -and $AclObject -eq 'descriptor' }
    }
}
