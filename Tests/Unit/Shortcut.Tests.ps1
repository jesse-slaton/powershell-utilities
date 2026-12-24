#Requires -Version 7.0
# Invoke-ShortcutShellLink is mocked, so the tests run on any system. The last Describe is Windows only.

BeforeAll {
    $script:Manifest = Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/Shortcut/Shortcut.psd1'
    Import-Module -Name $script:Manifest -Force -ErrorAction Stop
    function New-Link {
        param($ShowCommand = 1, $HotkeyCode = 0, $TargetPath = '%SYSTEMROOT%\notepad.exe')
        [pscustomobject]@{
            TargetPath = $TargetPath; Arguments = '/a'; WorkingDirectory = '%TEMP%'; Description = 'text'
            IconPath = 'icons.dll'; IconIndex = 4; ShowCommand = $ShowCommand; HotkeyCode = $HotkeyCode
        }
    }
    function New-TestFolder {
        (New-Item -ItemType Directory -Path $TestDrive -Name ([guid]::NewGuid())).FullName
    }
}

AfterAll { Remove-Module -Name Shortcut -Force -ErrorAction SilentlyContinue } # nothing to remove when the import failed

Describe 'Get-Shortcut' {
    BeforeAll {
        $script:Folder = New-TestFolder
        $script:First = Join-Path -Path $script:Folder -ChildPath 'first[1].lnk'
        $script:Second = Join-Path -Path $script:Folder -ChildPath 'second.lnk'
        Set-Content -LiteralPath $script:First, $script:Second -Value 'x'
    }

    BeforeEach {
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith { New-Link -ShowCommand 3 -HotkeyCode 0x0646 }
    }

    It 'returns every property, with the target as stored' {
        $result = Get-Shortcut -LiteralPath $script:First
        $result.PSObject.Properties.Name -join ',' | Should -BeExactly 'Path,TargetPath,Arguments,WorkingDirectory,Description,IconPath,IconIndex,WindowStyle,Hotkey'
        $result.PSObject.Properties.Value -join ',' | Should -BeExactly "$($script:First),%SYSTEMROOT%\notepad.exe,/a,%TEMP%,text,icons.dll,4,Maximized,Ctrl+Alt+F"
    }

    It 'names show command <Command> <Style>' -ForEach @{ Command = 1; Style = 'Normal' }, @{ Command = 3; Style = 'Maximized' }, @{ Command = 7; Style = 'Minimized' } {
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith { New-Link -ShowCommand $Command }
        (Get-Shortcut -LiteralPath $script:First).WindowStyle | Should -BeExactly $Style
    }

    It 'writes hot key <Code> as text' -ForEach @(
        @{ Code = 0; Text = '' }, @{ Code = 0x017B; Text = 'Shift+F12' }, @{ Code = 0x0730; Text = 'Ctrl+Alt+Shift+0' }
        @{ Code = 0x0A2E; Text = 'Ctrl+Delete' }, @{ Code = 0x0291; Text = 'Ctrl+0x91' }
    ) {
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith { New-Link -HotkeyCode $Code }
        (Get-Shortcut -LiteralPath $script:First).Hotkey | Should -BeExactly $Text
    }

    It 'takes paths and files from the pipeline' {
        @($script:First, $script:Second | Get-Shortcut).Path | Should -Be @($script:First, $script:Second)
        @(Get-ChildItem -LiteralPath $script:Folder | Get-Shortcut).Count | Should -Be 2
        @([pscustomobject]@{ FullName = $script:Second } | Get-Shortcut).Path | Should -Be $script:Second
        (Get-Shortcut -LiteralPath $script:First | Get-Shortcut).Path | Should -Be $script:First
    }

    It 'resolves a relative path against the current location' {
        Push-Location -LiteralPath $script:Folder
        try { (Get-Shortcut -LiteralPath 'second.lnk').Path | Should -BeExactly $script:Second } finally { Pop-Location }
    }

    It 'reports a missing file by name and reads the next one' {
        $missing = Join-Path -Path $script:Folder -ChildPath 'none.lnk'
        $result = Get-Shortcut -LiteralPath $missing, $script:Second -ErrorAction Continue -ErrorVariable problems 2>$null
        $result.Path | Should -BeExactly $script:Second
        $problems.Count | Should -Be 1
        $problems[0].FullyQualifiedErrorId | Should -BeExactly 'ShortcutNotFound,Get-Shortcut'
        "$($problems[0])" | Should -BeLike "*$missing*"
        { Get-Shortcut -LiteralPath $missing, $script:Second -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutNotFound,Get-Shortcut'
        @(Get-Shortcut -LiteralPath $missing, $script:Second -ErrorAction SilentlyContinue 2>&1).Path | Should -Be @($script:Second) # no error record
    }

    It 'does not repeat the file before for a path that cannot be resolved' {
        $result = @(Get-Shortcut -LiteralPath $script:First, 'nodrive:\a.lnk', $script:Second -ErrorAction SilentlyContinue 2>$null) # only the output counts
        $result.Path | Should -Be @($script:First, $script:Second)
    }

    It 'reports <Name> by name and reads the next one' -ForEach @(
        @{ Name = 'a file that is not a shortcut'; Failure = [System.FormatException]::new('Unspecified error'); Expected = 'is not a shortcut' }
        @{ Name = 'a COM failure with its own message'; Failure = [System.Runtime.InteropServices.COMException]::new('Sharing violation'); Expected = 'Cannot read*Sharing violation' }
        @{ Name = 'a file that cannot be read'; Failure = [System.UnauthorizedAccessException]::new('Access denied'); Expected = 'Access denied' }
    ) {
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith {
            if ($Path -like '*first*') { throw $Failure }
            New-Link
        }
        $result = Get-Shortcut -LiteralPath $script:First, $script:Second -ErrorAction Continue -ErrorVariable problems 2>$null
        $result.Path | Should -BeExactly $script:Second
        @($problems | Where-Object { $_.FullyQualifiedErrorId -eq 'ShortcutReadFailed,Get-Shortcut' }).Count | Should -Be 1
        "$($problems[-1])" | Should -BeLike "*$Expected*"
        "$($problems[-1])" | Should -BeLike "*$($script:First.Replace('[', '?').Replace(']', '?'))*"
        { Get-Shortcut -LiteralPath $script:First -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutReadFailed,Get-Shortcut'
    }
}

Describe 'New-Shortcut' {
    BeforeEach {
        $script:Folder = New-TestFolder
        $script:Link = Join-Path -Path $script:Folder -ChildPath 'tool[1].lnk'
        $script:Written = $null
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith {
            if ($Operation -eq 'Read') { return New-Link }
            $script:Written = @{ Path = $Path; Link = $Link }
            [System.IO.File]::WriteAllText($Path, 'new')
        }
    }

    It 'saves every value to a new file in the same folder, then moves it into place' {
        $output = New-Shortcut -LiteralPath $script:Link -TargetPath '%SYSTEMROOT%\a.exe' -Arguments '-b' -WorkingDirectory 'w' -Description 'd' -IconPath 'i.ico' -IconIndex 7 -WindowStyle Minimized -Hotkey 'ctrl+alt+f'
        $output | Should -BeNullOrEmpty
        Split-Path -Path $script:Written.Path -Parent | Should -BeExactly $script:Folder
        Split-Path -Path $script:Written.Path -Leaf | Should -Match '^\w{8}\.\w{3}\.lnk$' # short, for long folder paths
        $script:Written.Path | Should -Not -Be $script:Link
        $values = $script:Written.Link
        ($values.TargetPath, $values.Arguments, $values.WorkingDirectory, $values.Description, $values.IconPath, $values.IconIndex, $values.ShowCommand, $values.HotkeyCode) -join ',' |
            Should -BeExactly '%SYSTEMROOT%\a.exe,-b,w,d,i.ico,7,7,1606'
        Get-Content -LiteralPath $script:Link -Raw | Should -BeExactly 'new'
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 1
    }

    It 'refuses a value that Windows would cut off: <Name>' -ForEach @(
        @{ Name = 'TargetPath'; Longest = 40000 }, @{ Name = 'Arguments'; Longest = 32767 }, @{ Name = 'WorkingDirectory'; Longest = 260 }
        @{ Name = 'Description'; Longest = 260 }, @{ Name = 'IconPath'; Longest = 260 }
    ) {
        $value = @{ TargetPath = 'a.exe' }
        $value[$Name] = 'x' * $Longest
        { New-Shortcut -LiteralPath $script:Link @value -WhatIf } | Should -Not -Throw
        foreach ($bad in @("a$([char]0)b") + @(if ($Name -ne 'TargetPath') { 'x' * ($Longest + 1) })) {
            $value[$Name] = $bad
            { New-Shortcut -LiteralPath $script:Link @value } | Should -Throw -ExpectedMessage '*NUL character*'
        }
        $script:Written | Should -BeNullOrEmpty
    }

    It 'writes window style <Style> as <Command>, and no hot key' -ForEach @{ Style = $null; Command = 1 }, @{ Style = 'Maximized'; Command = 3 } {
        $extra = if ($Style) { @{ WindowStyle = $Style } } else { @{} }
        New-Shortcut -LiteralPath $script:Link -TargetPath 'a.exe' @extra
        $script:Written.Link.ShowCommand | Should -Be $Command
        $script:Written.Link.HotkeyCode | Should -Be 0
    }

    It 'reads hot key <Text>' -ForEach @(
        @{ Text = 'Shift+F12'; Code = 0x017B }, @{ Text = 'Ctrl+Alt+Shift+0'; Code = 0x0730 }, @{ Text = 'ALT+delete'; Code = 0x042E }
        @{ Text = 'F1'; Code = 0x0070 }, @{ Text = 'F24'; Code = 0x0087 }, @{ Text = 'Ctrl+0x91'; Code = 0x0291 }
    ) {
        New-Shortcut -LiteralPath $script:Link -TargetPath 'a.exe' -Hotkey $Text
        $script:Written.Link.HotkeyCode | Should -Be $Code
    }

    It 'refuses hot key <Text>' -ForEach @(
        @{ Text = 'Ctrl+Alt' }, @{ Text = 'Win+F' }, @{ Text = 'Ctrl+65' }, @{ Text = 'Ctrl+' }, @{ Text = 'Ctrl+A+B' }
        @{ Text = 'F' }, @{ Text = 'Shift+A' }, @{ Text = '0x88' }, @{ Text = 'Ctrl+0x00' }
    ) {
        { New-Shortcut -LiteralPath $script:Link -TargetPath 'a.exe' -Hotkey $Text } |
            Should -Throw -ErrorId 'InvalidHotkey,New-Shortcut'
        Should -Invoke -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -Times 0 -Exactly
    }

    It 'refuses <Name>' -ForEach @(
        @{ Name = 'a name without .lnk'; Child = 'tool.url'; ErrorId = 'NotLnkPath' }
        @{ Name = 'a folder that does not exist'; Child = 'none/tool.lnk'; ErrorId = 'FolderNotFound' }
        @{ Name = 'a path outside the file system'; Child = 'Variable:\tool.lnk'; ErrorId = 'NotFileSystemPath' }
        @{ Name = 'a folder at the path, also with -Force'; Child = 'dir.lnk'; ErrorId = 'PathIsFolder' }
    ) {
        $null = New-Item -ItemType Directory -Path $script:Folder -Name 'dir.lnk'
        $path = if ($Child -like 'Variable:*') { $Child } else { Join-Path -Path $script:Folder -ChildPath $Child }
        { New-Shortcut -LiteralPath $path -TargetPath 'a.exe' -Force } | Should -Throw -ErrorId "$ErrorId,New-Shortcut"
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 1
    }

    It 'keeps an existing file without -Force, and replaces it with -Force' {
        Set-Content -LiteralPath $script:Link -Value 'old' -NoNewline
        { New-Shortcut -LiteralPath $script:Link -TargetPath 'a.exe' } | Should -Throw -ErrorId 'ShortcutExists,New-Shortcut'
        Get-Content -LiteralPath $script:Link -Raw | Should -BeExactly 'old'
        (New-Shortcut -LiteralPath $script:Link -TargetPath 'a.exe' -Force -PassThru).Path | Should -BeExactly $script:Link
        Get-Content -LiteralPath $script:Link -Raw | Should -BeExactly 'new'
    }

    It 'changes nothing with -WhatIf' {
        New-Shortcut -LiteralPath $script:Link -TargetPath 'a.exe' -PassThru -WhatIf | Should -BeNullOrEmpty
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 0
        Should -Invoke -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -Times 0 -Exactly
    }

    It 'keeps the old file and removes the new one when the save fails' {
        Set-Content -LiteralPath $script:Link -Value 'old' -NoNewline
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith {
            [System.IO.File]::WriteAllText($Path, 'partial')
            throw 'disk full'
        }
        { New-Shortcut -LiteralPath $script:Link -TargetPath 'a.exe' -Force } | Should -Throw -ErrorId 'ShortcutSaveFailed,New-Shortcut'
        Get-Content -LiteralPath $script:Link -Raw | Should -BeExactly 'old'
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 1
    }

    It 'names a temporary file that it cannot delete' {
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith {
            $script:Temporary = $Path
            $null = [System.IO.Directory]::CreateDirectory($Path) # File.Delete fails on a folder
            throw 'disk full'
        }
        $failure = { New-Shortcut -LiteralPath $script:Link -TargetPath 'a.exe' } | Should -Throw -ErrorId 'ShortcutSaveFailed,New-Shortcut' -PassThru
        "$failure" | Should -BeLike "*disk full*$(Split-Path -Path $script:Temporary -Leaf)*"
    }

    It 'does not replace a file that appears during the save without -Force' {
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith {
            [System.IO.File]::WriteAllText($Path, 'new')
            [System.IO.File]::WriteAllText($script:Link, 'other')
        }
        { New-Shortcut -LiteralPath $script:Link -TargetPath 'a.exe' } | Should -Throw -ErrorId 'ShortcutSaveFailed,New-Shortcut'
        Get-Content -LiteralPath $script:Link -Raw | Should -BeExactly 'other'
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 1 # the failed move left no new file
    }
}

Describe 'New-Shortcut at top level of a non-interactive run' {
    # Pester runs each test inside try, which hides whether an error really ends the function,
    # so these run a child whose stand-in records every save.
    BeforeAll {
        $script:Child = Join-Path -Path $TestDrive -ChildPath 'child.ps1'
        Set-Content -LiteralPath $script:Child -Value @'
param($Manifest, $Folder, $Case, $Action)
Import-Module -Name $Manifest
& (Get-Module -Name Shortcut) {
    function script:Invoke-ShortcutShellLink {
        param($Operation, $Path, $Link)
        [System.IO.File]::WriteAllText($Path, 'partial')
        [System.IO.File]::AppendAllText((Join-Path -Path (Split-Path -Path $Path) -ChildPath 'calls'), "$Operation ")
        if ($env:SHORTCUT_FAIL) { throw 'disk full' }
    }
}
$link = Join-Path -Path $Folder -ChildPath 'a.lnk'
$common = @{ TargetPath = 'a.exe'; PassThru = $true; ErrorAction = $Action }
switch ($Case) {
    'Confirm' { New-Shortcut -LiteralPath $link -Force -Confirm @common }
    'Drive' { New-Shortcut -LiteralPath 'nodrive:\a.lnk' @common }
    'Exists' { New-Shortcut -LiteralPath $link @common }
    'Create' { New-Shortcut -LiteralPath (Join-Path -Path $Folder -ChildPath 'b.lnk') -WhatIf @common }
    'Replace' { New-Shortcut -LiteralPath $link -Force -WhatIf @common }
    'SaveFails' { $env:SHORTCUT_FAIL = '1'; New-Shortcut -LiteralPath $link -Force @common }
    default { throw "Unknown case $Case." }
}
'@
        function Invoke-Child {
            param($Case, $Action)
            $folder = New-TestFolder
            Set-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'a.lnk') -Value 'old' -NoNewline
            $shell = (Get-Process -Id $PID).Path
            # On PowerShell 7.0 the child's stderr ends the test under Stop.
            $ErrorActionPreference = 'Continue'
            $output = (& $shell -NoProfile -NonInteractive -File $script:Child $script:Manifest $folder $Case $Action *>&1) -join "`n"
            [pscustomobject]@{
                Output = $output; Code = $LASTEXITCODE
                Old = Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'a.lnk') -Raw
                Files = @(Get-ChildItem -LiteralPath $folder -Name | Sort-Object) -join ','
                Calls = Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'calls') -Raw -ErrorAction Ignore  # no save, no file
            }
        }
    }

    It 'changes nothing when -Confirm cannot be asked, with -ErrorAction <Action>' -ForEach @(
        @{ Action = 'Continue'; Reported = $true }, @{ Action = 'Stop'; Reported = $true }
        @{ Action = 'SilentlyContinue'; Reported = $false }, @{ Action = 'Ignore'; Reported = $false }
    ) {
        $run = Invoke-Child -Case 'Confirm' -Action $Action
        $run.Files | Should -BeExactly 'a.lnk' -Because $run.Output
        $run.Old | Should -BeExactly 'old'
        $run.Code -ne 0 | Should -Be $Reported -Because $run.Output
        $run.Output -match 'NonInteractive' | Should -Be $Reported -Because $run.Output
    }

    It 'stops at the <Case> refusal with -ErrorAction SilentlyContinue' -ForEach @(
        @{ Case = 'Drive' }, @{ Case = 'Exists' }
    ) {
        $run = Invoke-Child -Case $Case -Action 'SilentlyContinue'
        $run.Files | Should -BeExactly 'a.lnk' -Because $run.Output
        $run.Old | Should -BeExactly 'old'
        if ($Case -eq 'Drive') { $run.Output | Should -Not -BeLike '*Cannot save*' }
    }

    It 'says <Verb> in the -WhatIf text' -ForEach @{ Case = 'Create'; Verb = 'Create a shortcut' }, @{ Case = 'Replace'; Verb = 'Replace the file with a shortcut' } {
        (Invoke-Child -Case $Case -Action 'Stop').Output | Should -BeLike "*`"$Verb to a.exe`"*"
    }

    It 'returns nothing after a failed save with -ErrorAction SilentlyContinue' {
        $run = Invoke-Child -Case 'SaveFails' -Action 'SilentlyContinue'
        $run.Files | Should -BeExactly 'a.lnk,calls' -Because $run.Output
        $run.Old | Should -BeExactly 'old'
        # One save and no read: -PassThru did not report the old shortcut as the new one.
        $run.Calls | Should -BeExactly 'Write '
    }
}

Describe 'The shell link code' {
    It 'compiles once and is not defined again' {
        InModuleScope -ModuleName Shortcut {
            # Compiles on any system; reading fails where there is no shell or no file.
            { Invoke-ShortcutShellLink -Operation Read -Path (Join-Path -Path $TestDrive -ChildPath 'none.lnk') } | Should -Throw
            'PowerShellUtilities.Shortcut.ShellLinkV1' -as [type] | Should -Not -BeNullOrEmpty
            Mock -CommandName Add-Type
            { Invoke-ShortcutShellLink -Operation Read -Path (Join-Path -Path $TestDrive -ChildPath 'none.lnk') } | Should -Throw
            Should -Invoke -CommandName Add-Type -Times 0 -Exactly
        }
    }
}

Describe 'Shortcut with the real shell' -Skip:(-not $IsWindows) {
    BeforeEach {
        $script:Folder = New-TestFolder
        $script:Link = Join-Path -Path $script:Folder -ChildPath "caf$([char]0xE9) $([char]0x65E5) [1].lnk"
        $script:Full = @{
            TargetPath = '%SYSTEMROOT%\System32\rundll32.exe'; Arguments = "dsquery,OpenQueryWindow $([char]0x65E5)"
            WorkingDirectory = '%TEMP%'; Description = "caf$([char]0xE9) $([char]0x65E5)"
            IconPath = 'C:\Windows\System32\imageres.dll'; IconIndex = 74; WindowStyle = 'Minimized'; Hotkey = 'Ctrl+Alt+F'
        }
    }
    It 'reads back every value it wrote' {
        $full = $script:Full
        $result = New-Shortcut -LiteralPath $script:Link @full -PassThru
        foreach ($name in $full.Keys) { $result.$name | Should -BeExactly $full[$name] -Because $name }
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 1
    }

    It 'keeps window style <Style> and leaves what was not given empty' -ForEach @{ Style = 'Normal' }, @{ Style = 'Maximized' }, @{ Style = 'Minimized' } {
        $result = New-Shortcut -LiteralPath $script:Link -TargetPath 'C:\Windows\notepad.exe' -WindowStyle $Style -PassThru
        $result.WindowStyle | Should -BeExactly $Style
        ($result.Arguments, $result.WorkingDirectory, $result.Description, $result.IconPath, $result.Hotkey) -join '' | Should -BeExactly ''
    }

    It 'replaces a shortcut with -Force and keeps it when the move fails' {
        New-Shortcut -LiteralPath $script:Link -TargetPath 'C:\Windows\notepad.exe'
        New-Shortcut -LiteralPath $script:Link -TargetPath 'C:\Windows\regedit.exe' -Force
        (Get-Shortcut -LiteralPath $script:Link).TargetPath | Should -BeExactly 'C:\Windows\regedit.exe'
        $lock = [System.IO.File]::Open($script:Link, 'Open', 'Read', 'Read')
        try {
            { New-Shortcut -LiteralPath $script:Link -TargetPath 'C:\Windows\explorer.exe' -Force } | Should -Throw -ErrorId 'ShortcutSaveFailed,New-Shortcut'
        } finally { $lock.Dispose() }
        (Get-Shortcut -LiteralPath $script:Link).TargetPath | Should -BeExactly 'C:\Windows\regedit.exe'
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 1
    }

    It 'reads a shortcut whose description names a missing text resource' {
        New-Shortcut -LiteralPath $script:Link -TargetPath 'C:\Windows\notepad.exe' -Description '@%SystemRoot%\none.exe,-1021'
        $result = Get-Shortcut -LiteralPath $script:Link -ErrorAction Stop
        $result.Description | Should -BeNullOrEmpty
        $result.TargetPath | Should -BeExactly 'C:\Windows\notepad.exe'
    }

    It 'saves nothing for a web address' {
        { New-Shortcut -LiteralPath $script:Link -TargetPath 'https://example.com' } | Should -Throw -ErrorId 'ShortcutSaveFailed,New-Shortcut'
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 0
    }

    It 'says that a text file is not a shortcut' {
        Set-Content -LiteralPath $script:Link -Value 'text'
        { Get-Shortcut -LiteralPath $script:Link -ErrorAction Stop } | Should -Throw -ExpectedMessage '*is not a shortcut*'
    }
}
