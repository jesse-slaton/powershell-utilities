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

Describe 'Move-Shortcut' {
    It 'moves a file over an old one, and keeps the old one when there is nothing to move' {
        $old = Join-Path -Path $TestDrive -ChildPath 'old.lnk'
        $new = Join-Path -Path $TestDrive -ChildPath 'new.lnk'
        Set-Content -LiteralPath $old -Value 'old'
        { Move-Shortcut -Path $new -Destination $old } | Should -Throw
        Get-Content -LiteralPath $old | Should -Be 'old'
        Set-Content -LiteralPath $new -Value 'new'
        Move-Shortcut -Path $new -Destination $old
        Get-Content -LiteralPath $old | Should -Be 'new'
        Test-Path -LiteralPath $new | Should -BeFalse
    }
}

Describe 'Install-DistributionListShortcut' {
    BeforeEach {
        $script:SavedPublic = $env:PUBLIC
        $script:SavedProgramData = $env:ProgramData
        $env:PUBLIC = 'C:\Users\Public'
        $env:ProgramData = 'C:\ProgramData'

        # Every shortcut CreateShortcut hands out is recorded in Created, by its temporary path. Save is a script
        # method so a test can make it throw; no file is written and no COM object is created.
        $script:Shortcuts = [ordered]@{}
        $script:Created = [ordered]@{}
        $script:FailSavePath = $null
        $shell = [pscustomobject]@{}
        $shell | Add-Member -MemberType ScriptMethod -Name CreateShortcut -Value {
            param ($Path)
            $shortcut = [pscustomobject]@{ Path = $Path; TargetPath = $null; Arguments = $null; IconLocation = $null; Saved = $false }
            $shortcut | Add-Member -MemberType ScriptMethod -Name Save -Value {
                if ($script:FailSavePath -and $this.Path.StartsWith("$script:FailSavePath\")) { throw "cannot save $($this.Path)" }
                $this.Saved = $true
            }
            $script:Created[$Path] = $shortcut
            $shortcut
        }
        # The shortcut counts as replaced only when it is moved to its real name.
        Mock Move-Shortcut { $script:Shortcuts[$Destination] = $script:Created[$Path] }
        Mock New-Object { $shell }.GetNewClosure() -ParameterFilter { $ComObject -eq 'WScript.Shell' }
        Mock Remove-Item { }
    }

    AfterEach {
        $env:PUBLIC = $script:SavedPublic
        $env:ProgramData = $script:SavedProgramData
    }

    It 'deletes the old DSQuery shortcuts from the desktop and the Start Menu, and nothing else' {
        $null = Install-DistributionListShortcut
        foreach ($path in 'C:\Users\Public\Desktop\DSQuery.lnk', 'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\DSQuery.lnk') {
            Should -Invoke Remove-Item -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq $path -and $Force }
        }
        Should -Invoke Remove-Item -Times 2 -Exactly
    }

    It 'saves each new shortcut beside the old one, under another name, and moves it over the old one' {
        $null = Install-DistributionListShortcut
        @($script:Created.Keys)[0] | Should -Match '^C:\\Users\\Public\\Desktop\\[0-9a-f-]{36}\.lnk$'
        @($script:Created.Keys)[1] | Should -Match '^C:\\ProgramData\\Microsoft\\Windows\\Start Menu\\Programs\\[0-9a-f-]{36}\.lnk$'
        Should -Invoke Move-Shortcut -Times 2 -Exactly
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
        $script:FailSavePath = 'C:\Users\Public\Desktop'
        $output = @(Install-DistributionListShortcut -ErrorAction Continue 2>&1)
        $failure = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $failure.Count | Should -Be 1
        $failure[0] | Should -BeOfType [System.Management.Automation.ErrorRecord]
        $failure[0].Exception.Message | Should -BeLike "The shortcut 'C:\Users\Public\Desktop\Manage Distribution Lists.lnk' could not be replaced.*cannot save*"
        @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }) | Should -BeNullOrEmpty
        @($script:Shortcuts.Keys) | Should -Be 'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Manage Distribution Lists.lnk'
        # The old shortcut stays in the folder that got no new one.
        Should -Invoke Remove-Item -Times 1 -Exactly
        Should -Invoke Remove-Item -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq 'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\DSQuery.lnk' }
    }

    It 'writes the save failure to the error stream when the Start Menu shortcut fails, and still creates the desktop one' {
        $script:FailSavePath = 'C:\ProgramData\Microsoft\Windows\Start Menu\Programs'
        $output = @(Install-DistributionListShortcut -ErrorAction Continue 2>&1)
        $failure = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $failure.Count | Should -Be 1
        $failure[0] | Should -BeOfType [System.Management.Automation.ErrorRecord]
        @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] }) | Should -BeNullOrEmpty
        @($script:Shortcuts.Keys) | Should -Be 'C:\Users\Public\Desktop\Manage Distribution Lists.lnk'
    }

    It 'says nothing about an old shortcut that is not there' {
        # A separate runspace with the real file commands: a mock would not show which error they write.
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
function Move-Shortcut { }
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

    It 'deletes the DSQuery shortcuts only after both new ones are in place' {
        $script:Order = [System.Collections.Generic.List[string]]::new()
        Mock Remove-Item { $script:Order.Add("$($LiteralPath.Split('\')[-1]) with $($script:Shortcuts.Count) in place") }
        $null = Install-DistributionListShortcut
        $script:Order -join ',' | Should -Be 'DSQuery.lnk with 2 in place,DSQuery.lnk with 2 in place'
    }

    It 'keeps the old files and leaves no temporary one when a new shortcut cannot be <Step>' -ForEach @(
        @{ Step = 'saved' }
        @{ Step = 'moved' }
    ) {
        # Real files: the folder is real, and only the COM object is a stand-in.
        $env:PUBLIC = Join-Path -Path $TestDrive -ChildPath "public-$Step"
        $env:ProgramData = Join-Path -Path $TestDrive -ChildPath "data-$Step"
        $desktop = New-Item -ItemType Directory -Path (Join-Path -Path $env:PUBLIC -ChildPath 'Desktop')
        foreach ($name in 'Manage Distribution Lists.lnk', 'DSQuery.lnk') { Set-Content -LiteralPath (Join-Path -Path $desktop -ChildPath $name) -Value 'old' }
        $child = Join-Path -Path $TestDrive -ChildPath 'failure.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script, $Step)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function New-Object {
    [CmdletBinding()] param($ComObject)
    [pscustomobject]@{} | Add-Member -MemberType ScriptMethod -Name CreateShortcut -PassThru -Value {
        param ($Path)
        [pscustomobject]@{ Path = $Path.Replace('\', '/'); TargetPath = ''; Arguments = ''; IconLocation = '' } |
            Add-Member -PassThru -MemberType ScriptMethod -Name Save -Value {
                Set-Content -LiteralPath $this.Path -Value 'new'
                if ($Step -eq 'saved') { throw 'cannot be saved' }
            }
    }
}
if ($Step -eq 'moved') { function Move-Shortcut { throw 'cannot be moved' } }
Install-DistributionListShortcut -ErrorAction Stop
'@
        $output = (& (Get-Process -Id $PID).Path -NoProfile -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath $Step *>&1) -join "`n"
        $LASTEXITCODE | Should -Not -Be 0
        $output | Should -Match "cannot be $Step"
        (Get-ChildItem -LiteralPath $desktop | Sort-Object -Property Name).Name | Should -Be @('DSQuery.lnk', 'Manage Distribution Lists.lnk')
        Get-Content -LiteralPath (Join-Path -Path $desktop -ChildPath 'Manage Distribution Lists.lnk') | Should -Be 'old'
    }

    It 'does not delete the new shortcuts again when they are named DSQuery' {
        $null = Install-DistributionListShortcut -ShortcutName 'DSQuery'
        Should -Invoke Remove-Item -Times 0 -Exactly
        $script:Shortcuts.Count | Should -Be 2
    }

    It 'stops at a shortcut that cannot be deleted with -ErrorAction Stop, with both new ones in place' {
        Mock Remove-Item { throw [System.UnauthorizedAccessException]::new('access denied') }
        { Install-DistributionListShortcut -ErrorAction Stop } | Should -Throw '*access denied*'
        Should -Invoke Remove-Item -Times 1 -Exactly
        $script:Shortcuts.Count | Should -Be 2
    }

    It 'reports an old shortcut that cannot be deleted, and still handles the others' {
        Mock Remove-Item { if ($LiteralPath -eq 'C:\Users\Public\Desktop\DSQuery.lnk') { throw [System.UnauthorizedAccessException]::new('access denied') } }
        $output = @(Install-DistributionListShortcut -ErrorAction Continue 2>&1)
        $output.Count | Should -Be 1
        $output[0] | Should -BeOfType [System.Management.Automation.ErrorRecord]
        "$($output[0])" | Should -Match 'access denied'
        Should -Invoke Remove-Item -Times 2 -Exactly
        $script:Shortcuts.Count | Should -Be 2
    }

    It 'deletes nothing when the shortcuts cannot be created' {
        Mock New-Object { throw 'no Windows Script Host' } -ParameterFilter { $ComObject -eq 'WScript.Shell' }
        { Install-DistributionListShortcut } | Should -Throw '*no Windows Script Host*'
        Should -Invoke Remove-Item -Times 0 -Exactly
    }

    It 'stops the run at a failed save with -ErrorAction Stop, deletes nothing, and has <Placed> new shortcuts in place' -ForEach @(
        @{ Path = 'C:\Users\Public\Desktop'; Placed = 0 }
        @{ Path = 'C:\ProgramData\Microsoft\Windows\Start Menu\Programs'; Placed = 1 }
    ) {
        $script:FailSavePath = $Path
        { Install-DistributionListShortcut -ErrorAction Stop } | Should -Throw '*cannot save*'
        $script:Shortcuts.Count | Should -Be $Placed
        Should -Invoke Remove-Item -Times 0 -Exactly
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
        @{ Answer = 'Y'; Expected = 'save,move,save,move,remove,remove' }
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
            [Console]::WriteLine('SAVE')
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
function Move-Shortcut { [Console]::WriteLine('MOVE') }
Install-DistributionListShortcut -Confirm
'@
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $output = @($Answer, 'N', 'N', 'N', 'N' | & $shell -NoProfile -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath) -join "`n"
        # Only the first answer can be yes, so a second prompt would drop a call from this list.
        ([regex]::Matches($output, '(REMOVE|MOVE|SAVE)') | ForEach-Object { $_.Groups[1].Value }) -join ',' | Should -Be $Expected
    }
}

Describe 'Install-DistributionListShortcut -Confirm without a console' {
    It 'changes nothing when the confirmation cannot be asked, with -ErrorAction <Action>' -ForEach @(
        @{ Action = 'Continue'; Reported = $true }
        @{ Action = 'Stop'; Reported = $true }
        @{ Action = 'SilentlyContinue'; Reported = $false }
        @{ Action = 'Ignore'; Reported = $false }
    ) {
        # A non-interactive child cannot prompt, so ShouldProcess throws before the COM object is created.
        $child = Join-Path -Path $TestDrive -ChildPath 'unpromptable.ps1'
        $marker = Join-Path -Path $TestDrive -ChildPath 'changes.txt'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script, $Marker, $Action)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function New-Object { Add-Content -LiteralPath $Marker -Value 'New-Object' -Confirm:$false; throw 'stub' }
Install-DistributionListShortcut -Confirm -ErrorAction $Action
'@
        $output = (& (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath $marker $Action *>&1) -join "`n"
        Test-Path -LiteralPath $marker | Should -BeFalse
        $LASTEXITCODE -ne 0 | Should -Be $Reported
        $output -match 'NonInteractive' | Should -Be $Reported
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
        # The script's own Move-Shortcut cannot be mocked from here, so the stand-in saves real files.
        $env:PUBLIC = Join-Path -Path $TestDrive -ChildPath 'public'
        $env:ProgramData = Join-Path -Path $TestDrive -ChildPath 'data'
        $script:NewFiles = "$env:PUBLIC\Desktop\Manage Distribution Lists.lnk", "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Manage Distribution Lists.lnk"
        foreach ($file in $script:NewFiles) {
            $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
            [IO.File]::Delete($file)
        }
        Mock Remove-Item { }
        $shell = [pscustomobject]@{}
        $shell | Add-Member -MemberType ScriptMethod -Name CreateShortcut -Value {
            param ($Path)
            $shortcut = [pscustomobject]@{ Path = $Path; TargetPath = $null; Arguments = $null; IconLocation = $null }
            $shortcut | Add-Member -MemberType ScriptMethod -Name Save -Value { [IO.File]::WriteAllText($this.Path, 'new') }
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
        @($script:NewFiles | Where-Object { [IO.File]::Exists($_) }).Count | Should -Be 2
        Should -Invoke Remove-Item -Times 2 -Exactly
        Should -Invoke New-Object -Times 1 -Exactly -ParameterFilter { $ComObject -eq 'WScript.Shell' }
    }

    It 'changes nothing under -WhatIf' {
        $null = & $script:LocalCopy -WhatIf
        @($script:NewFiles | Where-Object { [IO.File]::Exists($_) }).Count | Should -Be 0
        Should -Invoke Remove-Item -Times 0 -Exactly
        Should -Invoke New-Object -Times 0 -Exactly
    }

    It 'lets no command ask again under -Confirm, which is answered once' {
        $null = & $script:LocalCopy
        Should -Invoke Remove-Item -Times 2 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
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
        "$($script:Top[-1].Clauses[0].Item2.Statements)" | Should -BeExactly 'try { Install-DistributionListShortcut } catch { $PSCmdlet.ThrowTerminatingError($_) }'
    }
}

Describe 'A refusal stops the whole script under SilentlyContinue (#346)' {
    BeforeAll {
        # A throw outside a try does not stop a script under -ErrorAction SilentlyContinue, so a
        # Pester test (which runs inside a try) cannot prove the guard. Run the whole script at the
        # top level of a non-interactive child process; stand-ins make the refusal happen on any
        # platform and print a marker when the code after the refusal runs.
        $script:Shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    }

    It 'stops at the refusal and reports it (SilentlyContinue by <_>)' -ForEach @('Parameter', 'Preference') {
        $mode = $_
        $arguments = '-Confirm:$false'
        $setup = @'
function global:New-Object { throw 'Stand-in: WScript.Shell is not available.' }
function global:Test-Path {
    param([string]$LiteralPath, [string]$Path)
    if ($LiteralPath -like '*.lnk') { [Console]::Out.WriteLine('CARRIED-ON'); return $false }
    Microsoft.PowerShell.Management\Test-Path @PSBoundParameters
}
'@
        $refusal = 'Stand-in: WScript\.Shell is not available'
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $root
        $scriptPath = $script:ScriptPath -replace "'", "''"
        $call = if ($mode -eq 'Parameter') {
            "& '$scriptPath' $arguments -ErrorAction SilentlyContinue"
        } else {
            "`$ErrorActionPreference = 'SilentlyContinue'`n& '$scriptPath' $arguments"
        }
        # No try around the call: inside one, a throw would always stop and the test would prove nothing.
        $child = Join-Path -Path $root -ChildPath 'child.ps1'
        Set-Content -LiteralPath $child -Value @"
$setup
`$Error.Clear()
$call
[Console]::Out.WriteLine("ERROR:`$(`$Error[0])")
"@
        $ErrorActionPreference = 'Continue'
        $output = @(& $script:Shell -NoProfile -NonInteractive -File $child 2>&1) -join "`n"

        $output | Should -Not -Match 'CARRIED-ON'
        # The refusal is the last error: nothing ran after it to add another.
        $output | Should -Match "(?m)^ERROR:.*($refusal)"
    }
}
