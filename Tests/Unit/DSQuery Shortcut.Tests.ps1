Set-StrictMode -Version 3.0
# New-Shortcut is mocked, so the tests run on any system. The Describe 'with the real shell' is Windows only.

BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:Manifest = Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/Shortcut/Shortcut.psd1'
    Import-Module -Name $script:Manifest -Force -ErrorAction Stop
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll { Remove-Module -Name Shortcut -Force -ErrorAction SilentlyContinue } # nothing to remove when the import failed

Describe 'Install-DistributionListShortcut' {
    BeforeEach {
        $script:SavedPublic = $env:PUBLIC
        $script:SavedProgramData = $env:ProgramData
        $env:PUBLIC = 'C:\Users\Public'
        $env:ProgramData = 'C:\ProgramData'

        # What New-Shortcut was asked to save, by path. A path under FailSavePath cannot be saved.
        $script:Shortcuts = [ordered]@{}
        $script:FailSavePath = $null
        Mock New-Shortcut {
            if ($script:FailSavePath -and $LiteralPath.StartsWith("$script:FailSavePath\")) { throw "cannot save $LiteralPath" }
            $script:Shortcuts[$LiteralPath] = @{} + $PesterBoundParameters
        }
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
            $shortcut.IconPath | Should -BeExactly 'c:\windows\system32\imageres.dll'
            $shortcut.IconIndex | Should -Be 74
        }
    }

    It 'replaces an existing shortcut without asking or previewing again' {
        # A global preference reaches the module; the script has already asked.
        $null = Install-DistributionListShortcut
        foreach ($shortcut in $script:Shortcuts.Values) {
            "$($shortcut.Force) $($shortcut.Confirm) $($shortcut.WhatIf) $($shortcut.ErrorAction)" | Should -BeExactly 'True False False Stop'
        }
    }

    It 'honours the name, program, arguments and icon parameters, by position and by name' {
        $null = Install-DistributionListShortcut 'C:\x\tool.exe' -ShortcutName 'Find Groups' -Arguments '/a' -Icon 'C:\x\tool.exe,2'
        @($script:Shortcuts.Keys) | Should -Be @(
            'C:\Users\Public\Desktop\Find Groups.lnk'
            'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Find Groups.lnk'
        )
        $first = @($script:Shortcuts.Values)[0]
        "$($first.TargetPath)|$($first.Arguments)|$($first.IconPath)|$($first.IconIndex)" | Should -BeExactly 'C:\x\tool.exe|/a|C:\x\tool.exe|2'
    }

    It 'splits icon <Icon> into <Path> and <Index>' -ForEach @(
        @{ Icon = 'C:\a,b\x.dll,-5'; Path = 'C:\a,b\x.dll'; Index = -5 }
        @{ Icon = 'C:\x\a.ico'; Path = 'C:\x\a.ico'; Index = 0 }
        @{ Icon = 'C:\a,b\a.ico'; Path = 'C:\a,b\a.ico'; Index = 0 }
        @{ Icon = 'a.dll, 3'; Path = 'a.dll'; Index = 3 }
    ) {
        $null = Install-DistributionListShortcut -Icon $Icon
        $first = @($script:Shortcuts.Values)[0]
        $first.IconPath | Should -BeExactly $Path
        $first.IconIndex | Should -Be $Index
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
function New-Shortcut {
    [CmdletBinding(SupportsShouldProcess)] param($LiteralPath, $TargetPath, $Arguments, $IconPath, $IconIndex, [switch]$Force)
    $global:Saves++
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

    It 'deletes the DSQuery shortcuts only after both new ones are in place' {
        $script:Order = [System.Collections.Generic.List[string]]::new()
        Mock Remove-Item { $script:Order.Add("$($LiteralPath.Split('\')[-1]) with $($script:Shortcuts.Count) in place") }
        $null = Install-DistributionListShortcut
        $script:Order -join ',' | Should -Be 'DSQuery.lnk with 2 in place,DSQuery.lnk with 2 in place'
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

    It 'deletes nothing when no shortcut can be created' {
        Mock New-Shortcut { throw 'no shell link' }
        $null = Install-DistributionListShortcut -ErrorAction SilentlyContinue # only what runs after the errors counts
        Should -Invoke New-Shortcut -Times 2 -Exactly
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

    It 'deletes and writes nothing under -WhatIf' {
        $null = Install-DistributionListShortcut -WhatIf *> $null
        Should -Invoke Remove-Item -Times 0 -Exactly
        Should -Invoke New-Shortcut -Times 0 -Exactly
    }

    It 'asks once under -Confirm, and the answer <Answer> gives: <Expected>' -ForEach @(
        @{ Answer = 'N'; Expected = '' }
        @{ Answer = 'Y'; Expected = 'save,save,remove,remove' }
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
function New-Shortcut {
    [CmdletBinding(SupportsShouldProcess)]
    param ($LiteralPath, $TargetPath, $Arguments, $IconPath, $IconIndex, [switch]$Force)
    if ($PSCmdlet.ShouldProcess($LiteralPath)) { [Console]::WriteLine('SAVE') }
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

Describe 'Install-DistributionListShortcut -Confirm without a console' {
    It 'changes nothing when the confirmation cannot be asked, with -ErrorAction <Action>' -ForEach @(
        @{ Action = 'Continue'; Reported = $true }
        @{ Action = 'Stop'; Reported = $true }
        @{ Action = 'SilentlyContinue'; Reported = $false }
        @{ Action = 'Ignore'; Reported = $false }
    ) {
        # A non-interactive child cannot prompt, so ShouldProcess throws before any shortcut is saved.
        $child = Join-Path -Path $TestDrive -ChildPath 'unpromptable.ps1'
        $marker = Join-Path -Path $TestDrive -ChildPath 'changes.txt'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script, $Marker, $Action)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function New-Shortcut { Add-Content -LiteralPath $Marker -Value 'New-Shortcut' -Confirm:$false; throw 'stub' }
Install-DistributionListShortcut -Confirm -ErrorAction $Action
'@
        $ErrorActionPreference = 'Continue' # PowerShell 7.0 would stop at the error text of the child
        $output = (& (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath $marker $Action *>&1) -join "`n"
        Test-Path -LiteralPath $marker | Should -BeFalse
        $LASTEXITCODE -ne 0 | Should -Be $Reported
        $output -match 'NonInteractive' | Should -Be $Reported
    }
}

Describe 'DSQuery Shortcut.ps1 in a local run' {
    BeforeAll {
        # A copy with only the Shortcut module beside it: importing RemoteTarget would fail.
        $root = Join-Path -Path $TestDrive -ChildPath 'repo'
        $folder = New-Item -ItemType Directory -Path (Join-Path -Path $root -ChildPath 'Scripts/General')
        $null = New-Item -ItemType Directory -Path (Join-Path -Path $root -ChildPath 'Modules')
        Copy-Item -LiteralPath $script:ScriptPath -Destination $folder
        Copy-Item -LiteralPath (Split-Path -Path $script:Manifest) -Destination (Join-Path -Path $root -ChildPath 'Modules') -Recurse
        $script:LocalCopy = Join-Path -Path $folder -ChildPath 'DSQuery Shortcut.ps1'
        # A second copy with no module at all.
        $bare = New-Item -ItemType Directory -Path (Join-Path -Path $TestDrive -ChildPath 'bare/Scripts/General')
        Copy-Item -LiteralPath $script:ScriptPath -Destination $bare
        $script:BareCopy = Join-Path -Path $bare -ChildPath 'DSQuery Shortcut.ps1'
    }

    BeforeEach {
        Mock New-Shortcut { }
        Mock Remove-Item { }
    }

    It 'makes the change with no target, without the RemoteTarget module' {
        $null = & $script:LocalCopy
        Should -Invoke New-Shortcut -Times 2 -Exactly
        Should -Invoke Remove-Item -Times 2 -Exactly
    }

    It 'changes nothing under -WhatIf' {
        $null = & $script:LocalCopy -WhatIf
        Should -Invoke New-Shortcut -Times 0 -Exactly
        Should -Invoke Remove-Item -Times 0 -Exactly
    }

    It 'lets no command ask again under -Confirm, which is answered once' {
        $null = & $script:LocalCopy
        Should -Invoke New-Shortcut -Times 2 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
        Should -Invoke Remove-Item -Times 2 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
    }

    It 'changes nothing when the Shortcut module cannot be loaded' {
        { & $script:BareCopy } | Should -Throw '*Shortcut.psd1*'
        Should -Invoke New-Shortcut -Times 0 -Exactly
        Should -Invoke Remove-Item -Times 0 -Exactly
    }
}

Describe 'DSQuery Shortcut.ps1 with the real shell' -Skip:(-not $IsWindows) {
    BeforeEach {
        $script:SavedPublic = $env:PUBLIC
        $script:SavedProgramData = $env:ProgramData
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid())
        $env:PUBLIC = Join-Path -Path $root -ChildPath 'public'
        $env:ProgramData = Join-Path -Path $root -ChildPath 'data'
        $script:Folders = (Join-Path -Path $env:PUBLIC -ChildPath 'Desktop'), (Join-Path -Path $env:ProgramData -ChildPath 'Microsoft\Windows\Start Menu\Programs')
        foreach ($folder in $script:Folders) {
            $null = New-Item -ItemType Directory -Path $folder
            Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'DSQuery.lnk') -Value 'old'
        }
    }

    AfterEach {
        $env:PUBLIC = $script:SavedPublic
        $env:ProgramData = $script:SavedProgramData
    }

    It 'leaves only the new shortcut, with the stored values, in both folders, run <How>' -ForEach @(
        @{ How = 'locally' }
        @{ How = 'as a target runs it, with the module built in memory' }
    ) {
        if ($How -eq 'locally') {
            & $script:ScriptPath | Should -BeNullOrEmpty
        } else {
            # A new process, so that no module is loaded, running the helper's wrapper as a target does.
            $child = Join-Path -Path $TestDrive -ChildPath 'target.ps1'
            Set-Content -LiteralPath $child -Value @'
param($Helper, $Manifest, $Script, $Helpers)
Import-Module $Helpers
$remote = Import-Module $Helper -PassThru
$payload = & $remote { Get-ScriptOnTargetModulePayload -Path $args[0] } $Manifest
$wrapper = & $remote { Get-ScriptOnTargetModuleWrapper }
$probe = "$(Get-ScriptFunctionDefinition -Path $Script)`nInstall-DistributionListShortcut"
& ([scriptblock]::Create($wrapper.ToString())) $payload $probe @()
'@
            $helper = Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1'
            $ErrorActionPreference = 'Continue'
            $output = & (Get-Process -Id $PID).Path -NoProfile -File $child $helper $script:Manifest $script:ScriptPath "$PSScriptRoot/../TestHelpers.psm1" *>&1
            $output | Should -BeNullOrEmpty
        }
        foreach ($folder in $script:Folders) {
            $files = @(Get-ChildItem -LiteralPath $folder -Force)
            $files.Name | Should -Be 'Manage Distribution Lists.lnk'
            $link = Get-Shortcut -LiteralPath $files[0].FullName
            $link.TargetPath | Should -BeExactly '%SYSTEMROOT%\System32\rundll32.exe'
            $link.Arguments | Should -BeExactly ' dsquery,OpenQueryWindow'
            $link.IconPath | Should -BeExactly 'c:\windows\system32\imageres.dll'
            $link.IconIndex | Should -Be 74
            "$($link.WorkingDirectory)|$($link.Description)|$($link.Hotkey)|$($link.WindowStyle)" | Should -BeExactly '|||Normal'
        }
    }

    It 'keeps both old shortcuts of a folder whose new one cannot be replaced' {
        $old = Join-Path -Path $script:Folders[0] -ChildPath 'Manage Distribution Lists.lnk'
        Set-Content -LiteralPath $old -Value 'old'
        $lock = [System.IO.File]::Open($old, 'Open', 'Read', 'None')
        try {
            $ErrorActionPreference = 'Continue'
            $output = @(& $script:ScriptPath -ErrorAction Continue 2>&1)
        } finally {
            $lock.Dispose()
        }
        $output.Count | Should -Be 1
        "$($output[0])" | Should -BeLike "The shortcut '*\Desktop\Manage Distribution Lists.lnk' could not be replaced.*"
        (Get-ChildItem -LiteralPath $script:Folders[0] -Force | Sort-Object -Property Name).Name | Should -Be @('DSQuery.lnk', 'Manage Distribution Lists.lnk')
        Get-Content -LiteralPath $old | Should -Be 'old'
        (Get-ChildItem -LiteralPath $script:Folders[1] -Force).Name | Should -Be 'Manage Distribution Lists.lnk'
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
        "$($script:Top[-1].Clauses[0].Item2.Statements)" -replace '\s+', ' ' | Should -BeExactly 'try { Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath ''../../Modules/Shortcut/Shortcut.psd1'') -ErrorAction Stop Install-DistributionListShortcut } catch { $PSCmdlet.ThrowTerminatingError($_) }'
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
function global:Import-Module { throw 'Stand-in: the Shortcut module cannot be loaded.' }
function global:New-Shortcut { [Console]::Out.WriteLine('CARRIED-ON') }
function global:Remove-Item { [Console]::Out.WriteLine('CARRIED-ON') }
'@
        $refusal = 'Stand-in: the Shortcut module cannot be loaded'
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
