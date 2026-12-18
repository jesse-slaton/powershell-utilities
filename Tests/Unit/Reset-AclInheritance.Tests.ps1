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
    It 'previews every path and child under -WhatIf' {
        $ace = [pscustomobject]@{
            IdentityReference = [pscustomobject]@{ Value = 'Everyone' }
            AccessControlType = [System.Security.AccessControl.AccessControlType]::Allow
            FileSystemRights  = [System.Security.AccessControl.FileSystemRights]::FullControl
        }
        Mock Get-Acl { New-TestDescriptor -Protected $true -Aces @($ace) }
        Mock Test-Path {
            if ($PathType -eq 'Container') { return $LiteralPath -eq 'C:\Data' }
            return $LiteralPath -in 'C:\Data', 'C:\Data\child.txt', 'C:\Other'
        }
        Mock Get-ChildItem { [pscustomobject]@{ FullName = 'C:\Data\child.txt' } } -ParameterFilter { $LiteralPath -eq 'C:\Data' }

        Reset-AclInheritance -Path 'C:\Data', 'C:\Other' -WhatIf

        # A return after a declined ShouldProcess would end the walk at C:\Data.
        foreach ($expected in 'C:\Data', 'C:\Data\child.txt', 'C:\Other') {
            Should -Invoke Write-Verbose -Times 1 -Exactly -ParameterFilter { $Message -eq "What if: Setting new security descriptor for item at '$expected'" }
        }
        Should -Invoke Write-SecurityDescriptor -Times 0 -Exactly
    }

    It 'goes on to the children when an item cannot be read' {
        $ace = [pscustomobject]@{
            IdentityReference = [pscustomobject]@{ Value = 'Everyone' }
            AccessControlType = [System.Security.AccessControl.AccessControlType]::Allow
            FileSystemRights  = [System.Security.AccessControl.FileSystemRights]::FullControl
        }
        # Get-Acl writes its own error and returns nothing for an item it cannot read.
        Mock Get-Acl { } -ParameterFilter { $LiteralPath -eq 'C:\temp' }
        Mock Get-Acl { New-TestDescriptor -Protected $true -Aces @($ace) } -ParameterFilter { $LiteralPath -eq 'C:\temp\child.txt' }
        Mock Test-Path {
            if ($PathType -eq 'Container') { return $LiteralPath -eq 'C:\temp' }
            return $true
        }
        Mock Get-ChildItem { [pscustomobject]@{ FullName = 'C:\temp\child.txt' } } -ParameterFilter { $LiteralPath -eq 'C:\temp' }

        # SilentlyContinue keeps a Stop-mode run going; the errors are still collected and checked.
        Reset-AclInheritance -Path 'C:\temp' -ErrorAction SilentlyContinue -ErrorVariable failures

        $failures | Should -HaveCount 0
        Should -Invoke Write-SecurityDescriptor -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\temp\child.txt' }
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

Describe 'Reset-AclInheritance.ps1' {
    It 'only defines its functions, and runs nothing else' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
        $top.Count | Should -Be 0
        & $script:ScriptPath | Should -BeNullOrEmpty
    }

    It 'leaves strict mode off in the scope that dot-sources it, and turns it on in the function' {
        # A child process, because this test file itself runs under strict mode. The stand-in
        # for Test-Path runs in the function's scope, so it sees the function's strict mode.
        $child = Join-Path -Path $TestDrive -ChildPath 'dotsource.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Path)
. $Path
function Test-Path { try { $null = $neverSet; $script:inside = 'off' } catch { $script:inside = 'on' }; $false }
$script:inside = 'not run'
Reset-AclInheritance -Path 'C:\Data' 2>$null # the missing path is not under test
if ($neverSet) { 'set' } else { "caller off, function $script:inside" }
'@
        $output = & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File $child -Path $script:ScriptPath
        "$output" | Should -BeExactly 'caller off, function on'
    }
}

Describe 'Reset-AclInheritance positions' {
    It 'keeps -Path at position 0 in every parameter set, and no target parameter has a position' {
        foreach ($set in (Get-Command -Name Reset-AclInheritance).ParameterSets) {
            @($set.Parameters | Where-Object { $_.Position -ge 0 } | ForEach-Object -MemberName Name) | Should -Be @('Path')
        }
    }

    It 'binds a path by position in a local run' {
        Mock Test-Path { $false }
        Mock Write-Error { }
        # Called through a variable, which is how a positional call is written in a test here.
        $command = 'Reset-AclInheritance'
        & $command 'C:\missing'
        Should -Invoke Write-Error -Times 1 -Exactly -ParameterFilter { $Message -eq "The object at 'C:\missing' does not exist" }
    }
}

Describe 'Reset-AclInheritance with a target' {
    BeforeAll {
        Import-Module (Join-Path -Path (Get-RepoRoot) -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
    }

    AfterAll {
        Remove-Module -Name RemoteTarget -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
    }

    BeforeEach {
        Mock Invoke-ScriptOnTarget { 'remote result' }
        Mock Test-Path { $true }
        Mock Get-Acl { throw 'read here' }
        Mock Get-ChildItem { throw 'listed here' }
        Mock Write-SecurityDescriptor { }
    }

    It 'reads and writes no ACL here' {
        Reset-AclInheritance -Path 'C:\Data' -ComputerName 'PC01' | Should -Be 'remote result'
        Should -Invoke Test-Path -Times 0 -Exactly
        Should -Invoke Get-Acl -Times 0 -Exactly
        Should -Invoke Get-ChildItem -Times 0 -Exactly
        Should -Invoke Write-SecurityDescriptor -Times 0 -Exactly
    }

    It 'sends <Value> as a path on the target' -ForEach @(
        @{ Value = 'C:\Data' }
        @{ Value = 'd:/data' }
        @{ Value = 'HKLM:\Software\Contoso' }
        @{ Value = 'HKCU:/Software/Contoso' }
        @{ Value = 'Registry::HKEY_LOCAL_MACHINE\Software\Contoso' }
        @{ Value = 'Microsoft.PowerShell.Core\FileSystem::C:\Data' }
    ) {
        $null = Reset-AclInheritance -Path $Value -HostName 'srv01'
        Should -Invoke Invoke-ScriptOnTarget -Times 1 -Exactly -ParameterFilter { @($ArgumentList[0].Path) -ceq @($Value) }
    }

    It 'refuses "<Value>" before it connects, even with -ErrorAction SilentlyContinue' -ForEach @(
        @{ Value = 'Data' }
        @{ Value = '.\Data' }
        @{ Value = '\Data' }
        @{ Value = 'C:Data' }
        @{ Value = '\\server\share\Data' }
        @{ Value = '~\Data' }
        @{ Value = 'HKLM:Software' }
        @{ Value = 'FileSystem::Data' }
        @{ Value = 'Registry::Software' }
    ) {
        { Reset-AclInheritance -Path $Value -ComputerName 'PC01' } | Should -Throw -ExpectedMessage "*must be a full path on the target*not '$Value'*"
        try {
            # SilentlyContinue is the case under test: a plain throw would not end the call with it.
            Reset-AclInheritance -Path $Value -ComputerName 'PC01' -ErrorAction SilentlyContinue
        } catch {
            $null = $_ # the refusal still ends the call; only the missing connection matters here
        }
        Should -Invoke Invoke-ScriptOnTarget -Times 0 -Exactly
    }

    It 'ends the call on a refused path under -ErrorAction SilentlyContinue, with no try around it' {
        # A child process, because a try anywhere above (Pester has one) makes any throw end the call.
        $child = Join-Path -Path $TestDrive -ChildPath 'refuse.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Path)
. $Path
function Import-Module { }
function Invoke-ScriptOnTarget { 'connected' }
Reset-AclInheritance -Path 'Data' -ComputerName 'PC01' -ErrorAction SilentlyContinue
'@
        $shell = (Get-Process -Id $PID).Path
        # The refusal itself goes to the error stream, which is not under test.
        (& $shell -NoProfile -File $child -Path $script:ScriptPath 2>$null) -join "`n" | Should -Not -Match 'connected'
    }

    It 'refuses a bad path piped after a good one, before it connects' {
        { 'C:\Data', 'Data' | Reset-AclInheritance -ComputerName 'PC01' } | Should -Throw -ExpectedMessage "*not 'Data'*"
        Should -Invoke Invoke-ScriptOnTarget -Times 0 -Exactly
    }

    It 'sends -Verbose to the target only when it was given, and shows the target''s verbose lines' {
        $null = Reset-AclInheritance -Path 'C:\Data' -ComputerName 'PC01' -Verbose 4>$null # the verbose lines are not under test
        Should -Invoke Invoke-ScriptOnTarget -Times 1 -Exactly -ParameterFilter { $ArgumentList[0].Verbose -eq $true -and $PesterBoundParameters['Verbose'] }
        $null = Reset-AclInheritance -Path 'C:\Data' -ComputerName 'PC01'
        Should -Invoke Invoke-ScriptOnTarget -Times 1 -Exactly -ParameterFilter { -not $ArgumentList[0].ContainsKey('Verbose') }
    }

    It 'sends -Verbose to the target when the caller''s verbose preference is Continue' {
        # The preference variable, set for this test only, not the -Verbose switch.
        Set-Variable -Name VerbosePreference -Value 'Continue'
        $null = Reset-AclInheritance -Path 'C:\Data' -ComputerName 'PC01' 4>$null # the verbose lines are not under test
        Should -Invoke Invoke-ScriptOnTarget -Times 1 -Exactly -ParameterFilter { $ArgumentList[0].Verbose -eq $true }
    }

    It 'sends -ErrorAction Stop to the target only when it is in effect' {
        $null = Reset-AclInheritance -Path 'C:\Data' -ComputerName 'PC01' -ErrorAction Stop
        Should -Invoke Invoke-ScriptOnTarget -Times 1 -Exactly -ParameterFilter { $ArgumentList[0].ErrorAction -eq 'Stop' }
        $null = Reset-AclInheritance -Path 'C:\Data' -ComputerName 'PC01' -ErrorAction Continue
        Should -Invoke Invoke-ScriptOnTarget -Times 1 -Exactly -ParameterFilter { -not $ArgumentList[0].ContainsKey('ErrorAction') }
    }
}

Describe 'Reset-AclInheritance running on a target' {
    BeforeEach {
        Mock Write-Verbose { }
        Mock Write-SecurityDescriptor { }
        Mock Get-ChildItem { }
        Mock Get-Acl { New-TestDescriptor -Protected $true }
    }

    It 'stops at a missing path under -ErrorAction Stop, and resets no later path' {
        Mock Test-Path { $LiteralPath -in 'Variable:PSSenderInfo', 'C:\Other' }

        { Reset-AclInheritance -Path 'C:\missing', 'C:\Other' -ErrorAction Stop } | Should -Throw -ExpectedMessage "*'C:\missing' does not exist*"
        Should -Invoke Write-SecurityDescriptor -Times 0 -Exactly
    }

    It 'goes on after a missing path here, even under -ErrorAction Stop' {
        Mock Test-Path { $LiteralPath -eq 'C:\Other' }

        Reset-AclInheritance -Path 'C:\missing', 'C:\Other' -ErrorAction Stop 2>$null

        Should -Invoke Write-SecurityDescriptor -Times 1 -Exactly -ParameterFilter { $Path -eq 'C:\Other' }
    }
}
