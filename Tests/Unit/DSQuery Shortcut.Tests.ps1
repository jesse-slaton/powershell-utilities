Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    # New-Object has no -ComObject off Windows, and Pester cannot mock a parameter the real
    # command lacks. A function of the same name wins command lookup, so no COM object is ever
    # created on any OS. Anything but -ComObject is passed to the real cmdlet, because Pester and
    # the test code itself still use New-Object. It is removed in AfterAll.
    function global:New-Object {
        [CmdletBinding()]
        param ([Parameter(Position = 0)] $TypeName, [Parameter(Position = 1)] $ArgumentList, $ComObject, $Property)
        if ($ComObject) { throw 'New-Object -ComObject is a test shadow; Mock it before calling it.' }
        $forward = @{}
        foreach ($key in $PSBoundParameters.Keys) { $forward[$key] = $PSBoundParameters[$key] }
        Microsoft.PowerShell.Utility\New-Object @forward
    }
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll {
    Remove-Item -LiteralPath 'Function:\New-Object' -ErrorAction Stop
}

Describe 'Install-DistributionListShortcut' {
    BeforeEach {
        $script:SavedPublic = $env:PUBLIC
        $script:SavedProgramData = $env:ProgramData
        $env:PUBLIC = 'C:\Users\Public'
        $env:ProgramData = 'C:\ProgramData'

        # Every shortcut CreateShortcut hands out is recorded here by path. Save is a script
        # method so a test can make it throw; no file is written and no COM object is created.
        $script:Shortcuts = [ordered]@{}
        $script:FailSavePath = $null
        $shell = [pscustomobject]@{}
        $shell | Add-Member -MemberType ScriptMethod -Name CreateShortcut -Value {
            param ($Path)
            $shortcut = [pscustomobject]@{ Path = $Path; TargetPath = $null; Arguments = $null; IconLocation = $null; Saved = $false }
            $shortcut | Add-Member -MemberType ScriptMethod -Name Save -Value {
                if ($script:FailSavePath -eq $this.Path) { throw "cannot save $($this.Path)" }
                $this.Saved = $true
            }
            $script:Shortcuts[$Path] = $shortcut
            $shortcut
        }
        Mock New-Object { $shell }.GetNewClosure() -ParameterFilter { $ComObject -eq 'WScript.Shell' }
        Mock Remove-Item { }
    }

    AfterEach {
        $env:PUBLIC = $script:SavedPublic
        $env:ProgramData = $script:SavedProgramData
    }

    It 'removes the old Manage Distribution Lists and DSQuery shortcuts from the desktop and the Start Menu' {
        $null = Install-DistributionListShortcut
        $expected = @(
            'C:\Users\Public\Desktop\Manage Distribution Lists.lnk'
            'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Manage Distribution Lists.lnk'
            'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\DSQuery.lnk'
            'C:\Users\Public\Desktop\DSQuery.lnk'
        )
        foreach ($path in $expected) {
            Should -Invoke Remove-Item -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $path -and $Force }
        }
        Should -Invoke Remove-Item -Times 4 -Exactly
    }

    It 'creates the shortcut on the Public desktop and in the all-users Start Menu' {
        $null = Install-DistributionListShortcut
        @($script:Shortcuts.Keys) | Should -Be @(
            'C:\Users\Public\Desktop\Manage Distribution Lists.lnk'
            'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Manage Distribution Lists.lnk'
        )
    }

    It 'points both shortcuts at rundll32 opening the Active Directory Find dialog, with icon 74' {
        $null = Install-DistributionListShortcut
        foreach ($shortcut in $script:Shortcuts.Values) {
            $shortcut.TargetPath | Should -BeExactly '%SYSTEMROOT%\System32\rundll32.exe'
            $shortcut.Arguments | Should -BeExactly ' dsquery,OpenQueryWindow'
            $shortcut.IconLocation | Should -BeExactly 'c:\windows\system32\imageres.dll,74'
            $shortcut.Saved | Should -BeTrue
        }
    }

    It 'honours the name, program, arguments and icon parameters' {
        $null = Install-DistributionListShortcut -ShortcutName 'Find Groups' -Program 'C:\x\tool.exe' -Arguments '/a' -Icon 'C:\x\tool.exe,0'
        @($script:Shortcuts.Keys) | Should -Be @(
            'C:\Users\Public\Desktop\Find Groups.lnk'
            'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Find Groups.lnk'
        )
        $script:Shortcuts.Values[0].TargetPath | Should -BeExactly 'C:\x\tool.exe'
        $script:Shortcuts.Values[0].Arguments | Should -BeExactly '/a'
        $script:Shortcuts.Values[0].IconLocation | Should -BeExactly 'C:\x\tool.exe,0'
    }

    It 'produces no output when both shortcuts save' {
        Install-DistributionListShortcut | Should -BeNullOrEmpty
    }

    It 'writes the save failure to the error stream when the desktop shortcut fails, and still creates the Start Menu one' {
        $script:FailSavePath = 'C:\Users\Public\Desktop\Manage Distribution Lists.lnk'
        $output = @(Install-DistributionListShortcut -ErrorAction Continue 2>&1)
        $failure = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $failure.Count | Should -Be 1
        $failure[0] | Should -BeOfType [System.Management.Automation.ErrorRecord]
        $failure[0].Exception.Message | Should -BeLike '*cannot save*Manage Distribution Lists.lnk*'
        @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }) | Should -BeNullOrEmpty
        $script:Shortcuts.Values[1].Saved | Should -BeTrue
    }

    It 'writes the save failure to the error stream when the Start Menu shortcut fails, and still creates the desktop one' {
        $script:FailSavePath = 'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Manage Distribution Lists.lnk'
        $output = @(Install-DistributionListShortcut -ErrorAction Continue 2>&1)
        $failure = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $failure.Count | Should -Be 1
        $failure[0] | Should -BeOfType [System.Management.Automation.ErrorRecord]
        @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }) | Should -BeNullOrEmpty
        $script:Shortcuts.Values[0].Saved | Should -BeTrue
    }

    It 'says nothing about an old shortcut that is not there' {
        # A separate runspace with the real Remove-Item: a mock would not show which error it writes.
        $env:PUBLIC = Join-Path -Path $TestDrive -ChildPath 'absent-public'
        $env:ProgramData = Join-Path -Path $TestDrive -ChildPath 'absent-data'
        $shell = [powershell]::Create()
        try {
            $null = $shell.AddScript(@'
param($Helpers, $Script)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function New-Object {
    [CmdletBinding()] param($ComObject)
    $shortcut = [pscustomobject]@{ TargetPath = ''; Arguments = ''; IconLocation = '' } | Add-Member -MemberType ScriptMethod -Name Save -Value { $global:Saves++ } -PassThru
    [pscustomobject]@{} | Add-Member -MemberType ScriptMethod -Name CreateShortcut -Value { $shortcut }.GetNewClosure() -PassThru
}
$global:Saves = 0
Install-DistributionListShortcut
"saves $global:Saves"
'@).AddArgument("$PSScriptRoot/../TestHelpers.psm1").AddArgument($script:ScriptPath)
            $shell.Invoke() | Should -Be 'saves 2'
            "$($shell.Streams.Error)" | Should -BeNullOrEmpty
        } finally {
            $shell.Dispose()
        }
    }

    It 'replaces one shortcut at a time and deletes the DSQuery ones last' {
        $script:Order = [System.Collections.Generic.List[string]]::new()
        Mock Remove-Item { $script:Order.Add("$($LiteralPath.Split('\')[-1]) with $(@($script:Shortcuts.Values | Where-Object { $_.Saved }).Count) saved") }
        $null = Install-DistributionListShortcut
        $script:Order -join ',' | Should -Be 'Manage Distribution Lists.lnk with 0 saved,Manage Distribution Lists.lnk with 1 saved,DSQuery.lnk with 2 saved,DSQuery.lnk with 2 saved'
    }

    It 'does not delete the new shortcuts again when they are named DSQuery' {
        $null = Install-DistributionListShortcut -ShortcutName 'DSQuery'
        Should -Invoke Remove-Item -Times 2 -Exactly
        @($script:Shortcuts.Values | Where-Object { $_.Saved }).Count | Should -Be 2
    }

    It 'stops at a shortcut that cannot be deleted with -ErrorAction Stop, after saving <Saved>' -ForEach @(
        @{ Path = 'C:\Users\Public\Desktop\Manage Distribution Lists.lnk'; Saved = 0 }
        @{ Path = 'C:\Users\Public\Desktop\DSQuery.lnk'; Saved = 2 }
    ) {
        $locked = $Path
        Mock Remove-Item { if ($LiteralPath -eq $locked) { throw [System.UnauthorizedAccessException]::new('access denied') } }
        { Install-DistributionListShortcut -ErrorAction Stop } | Should -Throw '*access denied*'
        @($script:Shortcuts.Values | Where-Object { $_.Saved }).Count | Should -Be $Saved
    }

    It 'reports an old shortcut that cannot be deleted, and still handles the others' {
        Mock Remove-Item { if ($LiteralPath -eq 'C:\Users\Public\Desktop\DSQuery.lnk') { throw [System.UnauthorizedAccessException]::new('access denied') } }
        $output = @(Install-DistributionListShortcut -ErrorAction Continue 2>&1)
        $output.Count | Should -Be 1
        $output[0] | Should -BeOfType [System.Management.Automation.ErrorRecord]
        "$($output[0])" | Should -Match 'access denied'
        Should -Invoke Remove-Item -Times 4 -Exactly
        @($script:Shortcuts.Values | Where-Object { $_.Saved }).Count | Should -Be 2
    }

    It 'deletes nothing when the shortcuts cannot be created' {
        Mock New-Object { throw 'no Windows Script Host' } -ParameterFilter { $ComObject -eq 'WScript.Shell' }
        { Install-DistributionListShortcut } | Should -Throw '*no Windows Script Host*'
        Should -Invoke Remove-Item -Times 0 -Exactly
    }

    It 'stops the run at a failed save with -ErrorAction Stop, after saving <Saved>' -ForEach @(
        @{ Path = 'C:\Users\Public\Desktop\Manage Distribution Lists.lnk'; Saved = 0 }
        @{ Path = 'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Manage Distribution Lists.lnk'; Saved = 1 }
    ) {
        $script:FailSavePath = $Path
        { Install-DistributionListShortcut -ErrorAction Stop } | Should -Throw '*cannot save*'
        @($script:Shortcuts.Values | Where-Object { $_.Saved }).Count | Should -Be $Saved
        Should -Invoke Remove-Item -Times ($Saved + 1) -Exactly
    }

    It 'keeps the shortcut parameters bindable by position, in order' {
        # A parameter set or an explicit Position would change how callers bind these, so it is pinned.
        $isEntry = { param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Install-DistributionListShortcut' }
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $function = @($ast.FindAll($isEntry, $false))[0]
        $function.Body.ParamBlock.Parameters.Name.VariablePath.UserPath | Should -Be @('Program', 'Arguments', 'Icon', 'ShortcutName')
        $hasParameterAttribute = $false
        foreach ($parameter in $function.Body.ParamBlock.Parameters) {
            foreach ($attribute in $parameter.Attributes) {
                if ($attribute -is [System.Management.Automation.Language.AttributeAst] -and $attribute.TypeName.Name -eq 'Parameter') {
                    $hasParameterAttribute = $true
                }
            }
        }
        $hasParameterAttribute | Should -BeFalse
    }

    It 'binds the program by position and the rest by name' {
        $null = Install-DistributionListShortcut 'C:\x\tool.exe' -ShortcutName 'Find Groups' -Arguments '/a' -Icon 'C:\x\tool.exe,0'
        @($script:Shortcuts.Keys) | Should -Be @(
            'C:\Users\Public\Desktop\Find Groups.lnk'
            'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Find Groups.lnk'
        )
        $script:Shortcuts.Values[0].TargetPath | Should -BeExactly 'C:\x\tool.exe'
        $script:Shortcuts.Values[0].Arguments | Should -BeExactly '/a'
        $script:Shortcuts.Values[0].IconLocation | Should -BeExactly 'C:\x\tool.exe,0'
    }

    It 'deletes and writes nothing under -WhatIf' {
        $null = Install-DistributionListShortcut -WhatIf *> $null
        Should -Invoke Remove-Item -Times 0 -Exactly
        Should -Invoke New-Object -Times 0 -Exactly
        @($script:Shortcuts.Keys).Count | Should -Be 0
    }

    It 'asks once under -Confirm, and the answer <Answer> gives: <Expected>' -ForEach @(
        @{ Answer = 'N'; Expected = '' }
        @{ Answer = 'Y'; Expected = 'remove,save,remove,save,remove,remove' }
    ) {
        # A child process reads the answer from standard input, so the real prompt is used.
        # The stand-ins support ShouldProcess, so a missing -Confirm:$false would ask again.
        $child = Join-Path -Path $TestDrive -ChildPath 'confirm.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
$env:PUBLIC = 'C:\Users\Public'
$env:ProgramData = 'C:\ProgramData'
function New-Object {
    [CmdletBinding()]
    param ($ComObject)
    if ($ComObject -ne 'WScript.Shell') { throw "unexpected New-Object $ComObject in the test" }
    $shell = [pscustomobject]@{}
    $shell | Add-Member -MemberType ScriptMethod -Name CreateShortcut -Value {
        param ($Path)
        $shortcut = [pscustomobject]@{ Path = $Path; TargetPath = $null; Arguments = $null; IconLocation = $null; Saved = $false }
        $shortcut | Add-Member -MemberType ScriptMethod -Name Save -Value {
            $this.Saved = $true
            'SAVE'
        }
        $shortcut
    }
    $shell
}
function Remove-Item {
    [CmdletBinding(SupportsShouldProcess)]
    param ($LiteralPath, [switch]$Force)
    if ($PSCmdlet.ShouldProcess($LiteralPath)) { 'REMOVE' }
}
Install-DistributionListShortcut -Confirm
'@
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $output = @($Answer, 'N', 'N', 'N', 'N' | & $shell -NoProfile -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath) -join "`n"
        # Only the first answer can be yes, so a second prompt would drop a call from this list.
        ([regex]::Matches($output, '(REMOVE|SAVE)') | ForEach-Object { $_.Groups[1].Value }) -join ',' | Should -Be $Expected
    }
}

Describe 'DSQuery Shortcut.ps1 in a local run' {
    BeforeAll {
        # A copy with no Modules folder beside it: importing the module would fail.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        $script:LocalCopy = Join-Path -Path $TestDrive -ChildPath 'DSQuery Shortcut.ps1'
    }

    BeforeEach {
        $script:SavedPublic = $env:PUBLIC
        $script:SavedProgramData = $env:ProgramData
        $env:PUBLIC = 'C:\Users\Public'
        $env:ProgramData = 'C:\ProgramData'
        Mock Remove-Item { }
        $shell = [pscustomobject]@{}
        $shell | Add-Member -MemberType ScriptMethod -Name CreateShortcut -Value {
            param ($Path)
            $shortcut = [pscustomobject]@{ Path = $Path; TargetPath = $null; Arguments = $null; IconLocation = $null; Saved = $false }
            $shortcut | Add-Member -MemberType ScriptMethod -Name Save -Value { $this.Saved = $true }
            $shortcut
        }
        Mock New-Object { $shell }.GetNewClosure() -ParameterFilter { $ComObject -eq 'WScript.Shell' }
    }

    AfterEach {
        $env:PUBLIC = $script:SavedPublic
        $env:ProgramData = $script:SavedProgramData
    }

    It 'makes the change with no target, without the RemoteTarget module' {
        $null = & $script:LocalCopy
        Should -Invoke Remove-Item -Times 4 -Exactly
        Should -Invoke New-Object -Times 1 -Exactly -ParameterFilter { $ComObject -eq 'WScript.Shell' }
    }

    It 'changes nothing under -WhatIf' {
        $null = & $script:LocalCopy -WhatIf
        Should -Invoke Remove-Item -Times 0 -Exactly
        Should -Invoke New-Object -Times 0 -Exactly
    }

    It 'lets no command ask again under -Confirm, which is answered once' {
        $null = & $script:LocalCopy
        Should -Invoke Remove-Item -Times 4 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
    }
}

Describe 'DSQuery Shortcut.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Ast = $ast
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'supports -WhatIf and runs Install-DistributionListShortcut with its defaults in a local run' {
        "$($script:Ast.ParamBlock.Attributes)" | Should -Match 'SupportsShouldProcess'
        "$($script:Top[-1].Clauses[0].Item1)" | Should -BeExactly '$PSCmdlet.ParameterSetName -eq ''Local'''
        "$($script:Top[-1].Clauses[0].Item2.Statements)" | Should -BeExactly 'Install-DistributionListShortcut'
    }
}
