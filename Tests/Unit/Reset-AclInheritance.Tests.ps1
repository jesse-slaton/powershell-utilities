Set-StrictMode -Version 3.0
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
            [bool]$RemoveResult = $true
        )

        $descriptor = [pscustomobject]@{
            AreAccessRulesProtected = $Protected
            Aces                    = @($Aces)
            RemoveResult            = $RemoveResult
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
            , $this.Aces
        }
        $descriptor | Add-Member -MemberType ScriptMethod -Name RemoveAccessRule -Value {
            param($rule)
            $this.RemovedAces.Add($rule)
            $this.RemoveResult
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

    It 'writes an error and persists nothing when a RemoveAccessRule returns false' {
        $ace = [pscustomobject]@{
            IdentityReference = [pscustomobject]@{ Value = 'Everyone' }
            AccessControlType = [System.Security.AccessControl.AccessControlType]::Allow
            FileSystemRights  = [System.Security.AccessControl.FileSystemRights]::FullControl
        }
        $descriptor = New-TestDescriptor -Protected $false -Aces @($ace) -RemoveResult $false
        Mock Get-Acl { $descriptor }
        Mock Test-Path { $true }
        Mock Get-ChildItem { }

        Reset-AclInheritance -Path 'C:\temp'

        Should -Invoke Write-Error -Times 1 -Exactly
        Should -Invoke Write-SecurityDescriptor -Times 0 -Exactly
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
