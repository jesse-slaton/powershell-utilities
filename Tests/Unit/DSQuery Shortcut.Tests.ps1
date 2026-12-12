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

    It 'writes the error record to the output when the desktop shortcut fails to save, and still creates the Start Menu one' {
        $script:FailSavePath = 'C:\Users\Public\Desktop\Manage Distribution Lists.lnk'
        $output = @(Install-DistributionListShortcut)
        $output.Count | Should -Be 1
        $output[0] | Should -BeOfType [System.Management.Automation.ErrorRecord]
        $output[0].Exception.Message | Should -BeLike '*cannot save*Manage Distribution Lists.lnk*'
        $script:Shortcuts.Values[1].Saved | Should -BeTrue
    }

    It 'writes the error record when the Start Menu shortcut fails to save' {
        $script:FailSavePath = 'C:\ProgramData\Microsoft\Windows\Start Menu\Programs\Manage Distribution Lists.lnk'
        $output = @(Install-DistributionListShortcut)
        $output.Count | Should -Be 1
        $output[0] | Should -BeOfType [System.Management.Automation.ErrorRecord]
        $script:Shortcuts.Values[0].Saved | Should -BeTrue
    }
}

Describe 'DSQuery Shortcut.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'ends by running Install-DistributionListShortcut with its defaults' {
        "$($script:Top[-1])" | Should -BeExactly 'Install-DistributionListShortcut'
    }
}
