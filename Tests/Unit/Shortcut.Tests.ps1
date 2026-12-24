#Requires -Version 7.0
# Invoke-ShortcutShellLink is mocked, so the tests run on any system. The tests that need the real shell are Windows only.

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
        @{ Name = 'a name without .lnk'; Child = 'tool.txt'; ErrorId = 'NotLnkPath' }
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

Describe 'Set-Shortcut' {
    BeforeEach {
        $script:Folder = New-TestFolder
        $script:First = Join-Path -Path $script:Folder -ChildPath 'first[1].lnk'
        $script:Second = Join-Path -Path $script:Folder -ChildPath 'second.lnk'
        [System.IO.File]::WriteAllText($script:First, 'old')
        [System.IO.File]::WriteAllText($script:Second, 'old')
        $script:Written = [System.Collections.Generic.List[object]]::new()
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith {
            if ($Operation -eq 'Read') { return New-Link }
            $script:Written.Add(@{ Operation = $Operation; Path = $Path; NewPath = $NewPath; Link = $Link })
            [System.IO.File]::WriteAllText($NewPath, 'new')
        }
    }

    It 'saves to a new file in the same folder, then replaces the old one' {
        Set-Shortcut -LiteralPath $script:First -Arguments '-b' | Should -BeNullOrEmpty
        $script:Written.Count | Should -Be 1
        $script:Written[0].Operation | Should -BeExactly 'Change'
        $script:Written[0].Path | Should -BeExactly $script:First
        Split-Path -Path $script:Written[0].NewPath -Parent | Should -BeExactly $script:Folder
        Split-Path -Path $script:Written[0].NewPath -Leaf | Should -Match '^\w{8}\.\w{3}\.lnk$' # short, for long folder paths
        [System.IO.File]::ReadAllText($script:First) | Should -BeExactly 'new'
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 2
    }

    It 'passes on only <Name>' -ForEach @(
        @{ Name = 'TargetPath'; Value = '%TEMP%\a.exe'; Key = 'TargetPath'; Expected = '%TEMP%\a.exe' }
        @{ Name = 'Arguments'; Value = ''; Key = 'Arguments'; Expected = '' }
        @{ Name = 'WorkingDirectory'; Value = ''; Key = 'WorkingDirectory'; Expected = '' }
        @{ Name = 'Description'; Value = ''; Key = 'Description'; Expected = '' }
        @{ Name = 'IconPath'; Value = ''; Key = 'IconPath'; Expected = '' }
        @{ Name = 'IconIndex'; Value = 0; Key = 'IconIndex'; Expected = 0 }
        @{ Name = 'WindowStyle'; Value = 'Normal'; Key = 'ShowCommand'; Expected = 1 }
        @{ Name = 'WindowStyle'; Value = 'Minimized'; Key = 'ShowCommand'; Expected = 7 }
        @{ Name = 'Hotkey'; Value = ''; Key = 'HotkeyCode'; Expected = 0 }
        @{ Name = 'Hotkey'; Value = 'Ctrl+Alt+F'; Key = 'HotkeyCode'; Expected = 0x0646 }
    ) {
        $change = @{ $Name = $Value }
        Set-Shortcut -LiteralPath $script:First @change
        @($script:Written[0].Link.Keys) -join ',' | Should -BeExactly $Key
        $script:Written[0].Link[$Key] | Should -BeExactly $Expected
    }

    It 'takes paths, files and Get-Shortcut output from the pipeline' {
        $script:First, $script:Second | Set-Shortcut -Arguments 'a'
        Get-Item -LiteralPath $script:Second | Set-Shortcut -Arguments 'a'
        [pscustomobject]@{ Path = $script:First } | Set-Shortcut -Arguments 'a'
        Get-Shortcut -LiteralPath $script:Second | Set-Shortcut -Arguments 'a'
        [pscustomobject]@{ FullName = $script:First } | Set-Shortcut -Arguments 'a'
        $script:Written.Path | Should -Be @($script:First, $script:Second, $script:Second, $script:First, $script:Second, $script:First)
        @($script:Written.Link.Keys | Sort-Object -Unique) | Should -Be @('Arguments') # nothing else binds from the object
    }

    It 'returns the changed shortcut with -PassThru' {
        $result = @(Set-Shortcut -LiteralPath $script:First, $script:Second -Arguments 'a' -PassThru)
        $result.Path | Should -Be @($script:First, $script:Second)
        $result[0].Hotkey | Should -BeExactly ''
    }

    It 'stops without a value parameter before any file is read' {
        { Set-Shortcut -LiteralPath $script:First -PassThru } | Should -Throw -ErrorId 'NothingToChange,Set-Shortcut'
        Should -Invoke -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -Times 0 -Exactly
    }

    It 'refuses <Name> before any file is touched' -ForEach @(
        @{ Name = 'a bad hot key'; Change = @{ Hotkey = 'Shift+A' }; ErrorId = 'InvalidHotkey' }
        @{ Name = 'an empty target'; Change = @{ TargetPath = '' }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'a NUL character'; Change = @{ TargetPath = "a$([char]0)b" }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'long arguments'; Change = @{ Arguments = 'x' * 32768 }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'a long description'; Change = @{ Description = 'x' * 261 }; ErrorId = 'InvalidShortcutValue' }
    ) {
        { $script:First, $script:Second | Set-Shortcut @Change } | Should -Throw -ErrorId "$ErrorId,Set-Shortcut"
        Should -Invoke -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -Times 0 -Exactly
    }

    It 'reports <Name> by name and changes the next file' -ForEach @(
        @{ Name = 'a missing file'; Bad = 'none.lnk'; ErrorId = 'ShortcutNotFound' }
        @{ Name = 'an unknown drive'; Bad = 'nodrive:\a.lnk'; ErrorId = 'ShortcutNotFound' }
        @{ Name = 'a path outside the file system'; Bad = 'Variable:\second.lnk'; ErrorId = 'ShortcutNotFound' }
    ) {
        $path = if ($Bad -like '*:*') { $Bad } else { Join-Path -Path $script:Folder -ChildPath $Bad }
        Push-Location -LiteralPath $script:Folder
        $before = [System.IO.Directory]::GetCurrentDirectory()
        try {
            [System.IO.Directory]::SetCurrentDirectory($script:Folder) # where a provider path without its drive would point
            Set-Shortcut -LiteralPath $path, $script:First -Arguments 'a' -ErrorAction Continue -ErrorVariable problems 2>$null
        } finally {
            [System.IO.Directory]::SetCurrentDirectory($before)
            Pop-Location
        }
        $script:Written.Path | Should -Be @($script:First)
        # A caught resolve failure is in the list too, so pick the errors of the command.
        $reported = @($problems | Where-Object { $_.FullyQualifiedErrorId -like '*,Set-Shortcut' })
        $reported.FullyQualifiedErrorId | Should -Be @("$ErrorId,Set-Shortcut")
        "$($reported[0])" | Should -BeLike "*$($Bad.Split('\')[0])*"
        { Set-Shortcut -LiteralPath $path -Arguments 'a' -ErrorAction Stop } | Should -Throw -ErrorId "$ErrorId,Set-Shortcut"
    }

    It 'keeps the old file, reports <Name> and changes the next one' -ForEach @(
        @{ Name = 'a file that is not a shortcut'; Failure = [System.FormatException]::new('Unspecified error'); ErrorId = 'ShortcutReadFailed'; Expected = 'is not a shortcut' }
        @{ Name = 'a failed save'; Failure = [System.IO.IOException]::new('disk full'); ErrorId = 'ShortcutSaveFailed'; Expected = 'Cannot change*disk full' }
    ) {
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith {
            [System.IO.File]::WriteAllText($NewPath, 'new')
            if ($Path -like '*first*') { throw $Failure }
        }
        Set-Shortcut -LiteralPath $script:First, $script:Second -Arguments 'a' -ErrorAction Continue -ErrorVariable problems 2>$null
        $reported = @($problems | Where-Object { $_.FullyQualifiedErrorId -eq "$ErrorId,Set-Shortcut" })
        $reported.Count | Should -Be 1
        "$($reported[0])" | Should -BeLike "*$Expected*"
        "$($reported[0])" | Should -BeLike "*$($script:First.Replace('[', '?').Replace(']', '?'))*"
        [System.IO.File]::ReadAllText($script:First) | Should -BeExactly 'old'
        [System.IO.File]::ReadAllText($script:Second) | Should -BeExactly 'new'
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 2
    }

    It 'refuses a symbolic link, also with -WhatIf, and changes the next file' {
        $link = Join-Path -Path $script:Folder -ChildPath 'link.lnk'
        $null = New-Item -Path $script:Folder -Name 'link.lnk' -ItemType SymbolicLink -Target $script:Second -ErrorAction Stop
        { Set-Shortcut -LiteralPath $link -Arguments 'a' -WhatIf -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutIsLink,Set-Shortcut'
        # The error is checked above. This run shows that the next file is still changed.
        Set-Shortcut -LiteralPath $link, $script:First -Arguments 'a' -ErrorAction SilentlyContinue
        $script:Written.Path | Should -Be @($script:First)
        [System.IO.File]::ReadAllText($script:Second) | Should -BeExactly 'old'
        (Get-Item -LiteralPath $link).LinkType | Should -Be 'SymbolicLink'
    }

    It 'keeps the old file when it cannot be replaced' {
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith { } # no new file to move
        { Set-Shortcut -LiteralPath $script:First -Arguments 'a' -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutSaveFailed,Set-Shortcut'
        [System.IO.File]::ReadAllText($script:First) | Should -BeExactly 'old'
    }

    It 'keeps the new file, and names it, when the old one is gone after a failure' {
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith {
            [System.IO.File]::WriteAllText($NewPath, 'new')
            [System.IO.File]::Delete($Path)
        }
        $problem = { Set-Shortcut -LiteralPath $script:First -Arguments 'a' -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutSaveFailed,Set-Shortcut' -PassThru
        $kept = @(Get-ChildItem -LiteralPath $script:Folder | Where-Object { $_.Name -ne 'second.lnk' })
        $kept.Count | Should -Be 1
        [System.IO.File]::ReadAllText($kept[0].FullName) | Should -BeExactly 'new'
        "$problem".Contains("is in '$($kept[0].FullName)'") | Should -BeTrue -Because "$problem"
    }

    It 'names a temporary file that it cannot delete' {
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith {
            $script:Temporary = $NewPath
            $null = [System.IO.Directory]::CreateDirectory($NewPath) # File.Delete fails on a folder
            throw 'disk full'
        }
        $failure = { Set-Shortcut -LiteralPath $script:First -Arguments 'a' -ErrorAction Stop } | Should -Throw -PassThru
        "$failure" | Should -BeLike "*disk full*$(Split-Path -Path $script:Temporary -Leaf)*"
    }

    It 'changes nothing with -WhatIf' {
        Set-Shortcut -LiteralPath $script:First -Arguments 'a' -PassThru -WhatIf | Should -BeNullOrEmpty
        Should -Invoke -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -Times 0 -Exactly
    }
}

Describe 'Remove-Shortcut' {
    BeforeEach {
        $script:Folder = New-TestFolder
        $script:First = Join-Path -Path $script:Folder -ChildPath 'first[1].lnk'
        $script:Second = Join-Path -Path $script:Folder -ChildPath 'second.lnk'
        [System.IO.File]::WriteAllText($script:First, 'old')
        [System.IO.File]::WriteAllText($script:Second, 'old')
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith { New-Link }
    }

    It 'deletes only the given file, writes nothing and only reads the shortcut' {
        Remove-Shortcut -LiteralPath $script:First | Should -BeNullOrEmpty
        Get-ChildItem -LiteralPath $script:Folder -Name | Should -Be 'second.lnk'
        Should -Invoke -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -Times 1 -Exactly -ParameterFilter { $Operation -eq 'Read' }
        Should -Invoke -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -Times 1 -Exactly
    }

    It 'takes <Name> from the pipeline' -ForEach @(
        @{ Name = 'paths'; Get = { $script:First, $script:Second } }
        @{ Name = 'files'; Get = { Get-ChildItem -LiteralPath $script:Folder } }
        @{ Name = 'Get-Shortcut output'; Get = { Get-Shortcut -LiteralPath $script:First, $script:Second } }
    ) {
        & $Get | Remove-Shortcut
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 0
    }

    It 'keeps and reports a file that <Name>, then deletes the next one' -ForEach @(
        @{ Name = 'is not a shortcut'; Failure = [System.FormatException]::new('Unspecified error'); Expected = '*first*is not a shortcut*' }
        @{ Name = 'cannot be read'; Failure = [System.IO.IOException]::new('in use'); Expected = 'Cannot read*first*in use' }
    ) {
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith { if ($Path -like '*first*') { throw $Failure } }
        Remove-Shortcut -LiteralPath $script:First, $script:Second -ErrorAction Continue -ErrorVariable problems 2>$null
        $reported = @($problems | Where-Object { $_.FullyQualifiedErrorId -eq 'ShortcutReadFailed,Remove-Shortcut' })
        $reported.Count | Should -Be 1
        "$($reported[0])" | Should -BeLike $Expected
        @(Get-ChildItem -LiteralPath $script:Folder -Name) | Should -Be @('first[1].lnk')
        { Remove-Shortcut -LiteralPath $script:First -WhatIf -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutReadFailed,Remove-Shortcut'
    }

    It 'reports <Name> and deletes the next file' -ForEach @(
        @{ Name = 'a missing file'; Bad = 'none.lnk' }, @{ Name = 'an unknown drive'; Bad = 'nodrive:\a.lnk' }
        @{ Name = 'a path outside the file system'; Bad = 'Variable:\second.lnk' }
    ) {
        $path = if ($Bad -like '*:*') { $Bad } else { Join-Path -Path $script:Folder -ChildPath $Bad }
        Remove-Shortcut -LiteralPath $path, $script:First -ErrorAction Continue -ErrorVariable problems 2>$null
        @($problems | Where-Object { $_.FullyQualifiedErrorId -eq 'ShortcutNotFound,Remove-Shortcut' }).Count | Should -Be 1
        @(Get-ChildItem -LiteralPath $script:Folder -Name) | Should -Be @('second.lnk')
    }

    It 'resolves a relative path against the current location' {
        $said = Join-Path -Path $script:Folder -ChildPath 'second.lnk'
        Push-Location -LiteralPath $script:Folder
        try { Remove-Shortcut -LiteralPath 'second.lnk' -ErrorAction Stop } finally { Pop-Location }
        Should -Invoke -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -Times 1 -Exactly -ParameterFilter { $Path -eq $said }
        @(Get-ChildItem -LiteralPath $script:Folder -Name) | Should -Be @('first[1].lnk')
    }

    It 'refuses a symbolic link and keeps the link and its target' {
        $link = Join-Path -Path $script:Folder -ChildPath 'link.lnk'
        $null = New-Item -Path $script:Folder -Name 'link.lnk' -ItemType SymbolicLink -Target $script:Second -ErrorAction Stop
        { Remove-Shortcut -LiteralPath $link -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutIsLink,Remove-Shortcut'
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 3
    }

    # Windows does not let the stand-in replace the file; the read-only test below covers it there.
    It 'reports a file that cannot be deleted' -Skip:$IsWindows {
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith {
            [System.IO.File]::Delete($Path)
            $null = [System.IO.Directory]::CreateDirectory($Path) # File.Delete fails on a folder
        }
        $failure = { Remove-Shortcut -LiteralPath $script:First -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutRemoveFailed,Remove-Shortcut' -PassThru
        "$failure" | Should -BeLike 'Cannot delete*first*'
    }

    It 'deletes nothing with -WhatIf' {
        Remove-Shortcut -LiteralPath $script:First, $script:Second -WhatIf
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 2
    }
}

Describe 'The shortcut commands at top level of a non-interactive run' {
    # Pester runs each test inside try, which hides whether an error really ends the function,
    # so these run a child whose stand-in records every save.
    BeforeAll {
        $script:Child = Join-Path -Path $TestDrive -ChildPath 'child.ps1'
        Set-Content -LiteralPath $script:Child -Value @'
param($Manifest, $Folder, $Case, $Action)
Import-Module -Name $Manifest
& (Get-Module -Name Shortcut) {
    function script:Invoke-ShortcutShellLink {
        param($Operation, $Path, $NewPath, $Link)
        [System.IO.File]::AppendAllText((Join-Path -Path (Split-Path -Path $Path) -ChildPath 'calls'), "$Operation ")
        if ($Operation -eq 'Read') { return }
        [System.IO.File]::WriteAllText($(if ($NewPath) { $NewPath } else { $Path }), 'partial')
        if ($env:SHORTCUT_FAIL) { throw 'disk full' }
    }
}
$link = Join-Path -Path $Folder -ChildPath 'a.lnk'
$common = @{ TargetPath = 'a.exe'; PassThru = $true; ErrorAction = $Action }
switch ($Case) {
    'Confirm' { New-Shortcut -LiteralPath $link -Force -Confirm @common }
    'SetConfirm' {
        $link, $link | Set-Shortcut -Arguments 'b' -Confirm -PassThru -ErrorAction $Action -ErrorVariable seen
        # One failure can add several records, so compare with the count for a single file.
        Set-Shortcut -LiteralPath $link -Arguments 'b' -Confirm -ErrorAction $Action -ErrorVariable once
        "records: two files $($seen.Count), one file $($once.Count)"
    }
    'RemoveConfirm' { $link, $link | Remove-Shortcut -Confirm -ErrorAction $Action }
    'RemoveAsk' { Remove-Shortcut -LiteralPath $link -Confirm -ErrorAction $Action }
    'RemoveWhatIf' { Remove-Shortcut -LiteralPath $link -WhatIf }
    'SetWhatIf' { Set-Shortcut -LiteralPath $link -Arguments 'b' -Hotkey 'Ctrl+A' -WhatIf }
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

    It 'stops Set-Shortcut at a -Confirm that cannot be asked, with -ErrorAction <Action>' -ForEach @(
        @{ Action = 'Continue'; Reported = $true }, @{ Action = 'Stop'; Reported = $true }
        @{ Action = 'SilentlyContinue'; Reported = $false }, @{ Action = 'Ignore'; Reported = $false }
    ) {
        $run = Invoke-Child -Case 'SetConfirm' -Action $Action
        $run.Files | Should -BeExactly 'a.lnk' -Because $run.Output
        $run.Old | Should -BeExactly 'old'
        $run.Code -ne 0 | Should -Be $Reported -Because $run.Output
        $run.Output -match 'NonInteractive' | Should -Be $Reported -Because $run.Output
        # Silenced, the script goes on. One failed question for two files: the second was not asked.
        if (-not $Reported) { $run.Output | Should -Match 'records: two files ([1-9]\d*), one file \1$' }
    }

    It 'stops Remove-Shortcut at a -Confirm that cannot be asked, with -ErrorAction <Action>' -ForEach @(
        @{ Action = 'Continue'; Reported = $true }, @{ Action = 'Stop'; Reported = $true }
        @{ Action = 'SilentlyContinue'; Reported = $false }, @{ Action = 'Ignore'; Reported = $false }
    ) {
        $run = Invoke-Child -Case 'RemoveConfirm' -Action $Action
        $run.Old | Should -BeExactly 'old' -Because $run.Output
        $run.Code -ne 0 | Should -Be $Reported -Because $run.Output
        $run.Output -match 'NonInteractive' | Should -Be $Reported -Because $run.Output
        $run.Calls | Should -BeExactly 'Read ' # the second file was not even read
    }

    It 'lets no program change the file while Remove-Shortcut waits for the answer <Answer>' -ForEach @{ Answer = 'Y'; Kept = $false }, @{ Answer = 'N'; Kept = $true } {
        $folder = New-TestFolder
        $link = Join-Path -Path $folder -ChildPath 'a.lnk'
        [System.IO.File]::WriteAllText($link, 'old')
        $start = [System.Diagnostics.ProcessStartInfo]::new((Get-Process -Id $PID).Path)
        foreach ($argument in '-NoProfile', '-File', $script:Child, $script:Manifest, $folder, 'RemoveAsk', 'Stop') { $start.ArgumentList.Add($argument) }
        $start.RedirectStandardInput = $start.RedirectStandardOutput = $true
        $child = [System.Diagnostics.Process]::Start($start)
        try {
            # On Windows the question does not reach the redirected output, so wait for the read just before it.
            $clock = [System.Diagnostics.Stopwatch]::StartNew()
            while (-not [System.IO.File]::Exists((Join-Path -Path $folder -ChildPath 'calls')) -and $clock.Elapsed.TotalSeconds -lt 60) {
                Start-Sleep -Milliseconds 100
            }
            $child.WaitForExit(1000) | Should -BeFalse -Because 'it waits for the answer'
            { [System.IO.File]::Open($link, 'Open', 'ReadWrite', 'None').Dispose() } | Should -Throw -ErrorId 'IOException'
            $child.StandardInput.WriteLine($Answer)
            $child.StandardInput.Close()
            $null = $child.StandardOutput.ReadToEnd()
            $child.WaitForExit(60000) | Should -BeTrue
        } finally {
            if (-not $child.HasExited) { $child.Kill() }
            $child.Dispose()
        }
        [System.IO.File]::Exists($link) | Should -Be $Kept
    }

    It 'says that Remove-Shortcut deletes in the -WhatIf text' {
        (Invoke-Child -Case 'RemoveWhatIf' -Action 'Stop').Output | Should -BeLike '*"Delete the shortcut"*a.lnk*'
    }

    It 'says what Set-Shortcut changes in the -WhatIf text' {
        (Invoke-Child -Case 'SetWhatIf' -Action 'Stop').Output | Should -BeLike '*"Change Arguments, Hotkey of the shortcut"*a.lnk*'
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
    It 'refuses an empty file, which Windows would load as a shortcut' {
        $empty = Join-Path -Path (New-TestFolder) -ChildPath 'empty.txt'
        [System.IO.File]::WriteAllText($empty, '')
        { Get-Shortcut -LiteralPath $empty -ErrorAction Stop } | Should -Throw -ExpectedMessage '*is not a shortcut*file is empty*'
        { Set-Shortcut -LiteralPath $empty -Arguments 'a' -ErrorAction Stop } | Should -Throw -ExpectedMessage '*is not a shortcut*file is empty*'
        { Remove-Shortcut -LiteralPath $empty -ErrorAction Stop } | Should -Throw -ExpectedMessage '*is not a shortcut*file is empty*'
        [System.IO.File]::Exists($empty) | Should -BeTrue
    }

    It 'compiles once and is not defined again' {
        InModuleScope -ModuleName Shortcut {
            # Compiles on any system; reading fails where there is no shell or no file.
            { Invoke-ShortcutShellLink -Operation Read -Path (Join-Path -Path $TestDrive -ChildPath 'none.lnk') } | Should -Throw
            'PowerShellUtilities.Shortcut.ShellLinkV2' -as [type] | Should -Not -BeNullOrEmpty
            Mock -CommandName Add-Type
            { Invoke-ShortcutShellLink -Operation Read -Path (Join-Path -Path $TestDrive -ChildPath 'none.lnk') } | Should -Throw
            Should -Invoke -CommandName Add-Type -Times 0 -Exactly
        }
    }
}

Describe 'Internet shortcuts (.url)' {
    BeforeAll {
        $script:Cafe = "https://example.com/caf$([char]0xE9)"
        $script:Japanese = "https://example.com/$([char]0x65E5)?a=1&b=2"
    }

    BeforeEach {
        $script:Url = Join-Path -Path (New-TestFolder) -ChildPath 'site[1].url'
    }

    It 'writes ASCII text as ASCII' {
        New-Shortcut -LiteralPath $script:Url -TargetPath 'https://example.com/a?b=c%20d;e=f#g' | Should -BeNullOrEmpty
        [System.Text.Encoding]::GetEncoding(28591).GetString([System.IO.File]::ReadAllBytes($script:Url)) | Should -BeExactly "[InternetShortcut]`r`nURL=https://example.com/a?b=c%20d;e=f#g`r`n"
        @(Get-ChildItem -LiteralPath (Split-Path -Path $script:Url)).Count | Should -Be 1
    }

    It 'writes other text as UTF-16 with a byte order mark' {
        New-Shortcut -LiteralPath $script:Url -TargetPath $script:Japanese
        $bytes = [System.IO.File]::ReadAllBytes($script:Url)
        $bytes[0, 1] | Should -Be @(0xFF, 0xFE)
        [System.Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2) | Should -BeExactly "[InternetShortcut]`r`nURL=$($script:Japanese)`r`n"
    }

    It 'reads back what it wrote, and leaves the other values null' {
        $icon = "C:\$([char]0x65E5)\a.ico"
        $result = New-Shortcut -LiteralPath $script:Url -TargetPath $script:Cafe -IconPath $icon -IconIndex -5 -PassThru
        $result.Path | Should -BeExactly $script:Url
        $result.TargetPath, $result.IconPath, $result.IconIndex | Should -Be @($script:Cafe, $icon, -5)
        foreach ($name in 'Arguments', 'WorkingDirectory', 'Description', 'WindowStyle', 'Hotkey') { $null -eq $result.$name | Should -BeTrue -Because $name }
    }

    It 'accepts a scheme in capitals and stores it as written' {
        (New-Shortcut -LiteralPath $script:Url -TargetPath 'HTTPS://example.com/' -PassThru).TargetPath | Should -BeExactly 'HTTPS://example.com/'
    }

    It 'writes the icon number also without an icon path' {
        (New-Shortcut -LiteralPath $script:Url -TargetPath 'https://example.com/' -IconIndex 3 -PassThru).IconIndex | Should -Be 3
    }

    It 'writes icon number 0 with an icon path' {
        New-Shortcut -LiteralPath $script:Url -TargetPath 'https://example.com/' -IconPath 'a.ico'
        [System.IO.File]::ReadAllLines($script:Url) | Should -Be @('[InternetShortcut]', 'URL=https://example.com/', 'IconFile=a.ico', 'IconIndex=0')
    }

    It 'refuses half of a character pair, which would be replaced' {
        { New-Shortcut -LiteralPath $script:Url -TargetPath "https://example.com/$([char]0xD83D)" } | Should -Throw -ErrorId 'ShortcutSaveFailed,New-Shortcut'
        @(Get-ChildItem -LiteralPath (Split-Path -Path $script:Url)).Count | Should -Be 0
    }

    It 'reads a long line of spaces at once' {
        [System.IO.File]::WriteAllText($script:Url, "[InternetShortcut]`n$(' ' * 3000)`na=b$(' ' * 3000)c`nURL=https://a.example/")
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        (Get-Shortcut -LiteralPath $script:Url -ErrorAction Stop).TargetPath | Should -BeExactly 'https://a.example/'
        $clock.Elapsed.TotalSeconds | Should -BeLessThan 5
    }

    It 'reads ANSI text with the code page of the system' -Skip:(-not $IsWindows) {
        # Byte 0x80 is the euro sign in code page 1252. Other code pages give it another meaning, so ask the system.
        $icon = [System.Text.Encoding]::ASCII.GetBytes('C:\') + [byte]0x80 + [System.Text.Encoding]::ASCII.GetBytes('.ico')
        [System.IO.File]::WriteAllBytes($script:Url, [byte[]]([System.Text.Encoding]::ASCII.GetBytes("[InternetShortcut]`nURL=https://a.example/`nIconFile=") + $icon))
        (Get-Shortcut -LiteralPath $script:Url -ErrorAction Stop).IconPath | Should -BeExactly ([System.Text.Encoding]::GetEncoding(0).GetString([byte[]]$icon))
    }

    It 'changes <Name> and keeps every other line' -ForEach @(
        @{ Name = 'the address'; Change = @{ TargetPath = 'https://b.example/' }; Line = 3; Text = 'URL=https://b.example/' }
        @{ Name = 'the icon path'; Change = @{ IconPath = 'b.ico' }; Line = 5; Text = 'IconFile=b.ico' }
        @{ Name = 'the icon number'; Change = @{ IconIndex = 0 }; Line = 4; Text = 'IconIndex=0' }
    ) {
        $lines = '; note', '[InternetShortcut]', 'IDList=', 'URL=https://a.example/', 'IconIndex=3', 'IconFile=C:\a.ico', 'HotKey=833', 'URL=https://second.example/', '[Other]', 'URL=x', 'word'
        [System.IO.File]::WriteAllText($script:Url, $lines -join "`r`n")
        Set-Shortcut -LiteralPath $script:Url @Change -ErrorAction Stop | Should -BeNullOrEmpty
        $lines[$Line] = $Text
        [System.IO.File]::ReadAllText($script:Url) | Should -BeExactly ($lines -join "`r`n")
        @(Get-ChildItem -LiteralPath (Split-Path -Path $script:Url)).Count | Should -Be 1
    }

    It 'adds a line that is not there, and removes one with an empty text' {
        New-Shortcut -LiteralPath $script:Url -TargetPath 'https://a.example/'
        Set-Shortcut -LiteralPath $script:Url -IconPath 'a.ico' -ErrorAction Stop
        [System.IO.File]::ReadAllLines($script:Url) | Should -Be @('[InternetShortcut]', 'IconFile=a.ico', 'URL=https://a.example/')
        (Set-Shortcut -LiteralPath $script:Url -IconPath '' -PassThru -ErrorAction Stop).IconPath | Should -BeExactly ''
        [System.IO.File]::ReadAllLines($script:Url) | Should -Be @('[InternetShortcut]', 'URL=https://a.example/')
    }

    It 'changes only the first section, and forgets the location of the old target' {
        [System.IO.File]::WriteAllText($script:Url, "[InternetShortcut]`nIDList=old`nURL=https://a.example/`n[InternetShortcut]`nURL=https://second.example/")
        Set-Shortcut -LiteralPath $script:Url -TargetPath 'https://b.example/' -ErrorAction Stop
        [System.IO.File]::ReadAllLines($script:Url) | Should -Be @('[InternetShortcut]', 'IDList=', 'URL=https://b.example/', '[InternetShortcut]', 'URL=https://second.example/')
    }

    It 'keeps the bytes of other lines' {
        $other = [byte[]](0x3B, 0xE9, 0xC3, 0xA9, 0x0D, 0x0A) # a comment that is neither UTF-8 nor text in every code page
        [System.IO.File]::WriteAllBytes($script:Url, [byte[]]($other + [System.Text.Encoding]::ASCII.GetBytes("[InternetShortcut]`r`nURL=https://a.example/")))
        Set-Shortcut -LiteralPath $script:Url -IconIndex 2 -ErrorAction Stop
        [System.IO.File]::ReadAllBytes($script:Url)[0..5] | Should -Be $other
    }

    It 'keeps UTF-16, the last line break and the text outside ASCII when the icon number changes' {
        $text = "[InternetShortcut]`r`nURL=$($script:Japanese)`r`nIconIndex={0}`r`n"
        [System.IO.File]::WriteAllText($script:Url, ($text -f 1), [System.Text.Encoding]::Unicode)
        $expected = [byte[]]([System.Text.Encoding]::Unicode.GetPreamble() + [System.Text.Encoding]::Unicode.GetBytes(($text -f 2)))
        Set-Shortcut -LiteralPath $script:Url -IconIndex 2 -ErrorAction Stop
        [System.IO.File]::ReadAllBytes($script:Url) | Should -Be $expected
    }

    It 'finds a section and a name with spaces, other letter case and quotes, as the reader does' {
        [System.IO.File]::WriteAllText($script:Url, "  [internetshortcut] x`r`n url = `"https://a.example/`"`r`n")
        Set-Shortcut -LiteralPath $script:Url -TargetPath 'https://b.example/' -ErrorAction Stop
        [System.IO.File]::ReadAllText($script:Url) | Should -BeExactly "  [internetshortcut] x`r`nurl=https://b.example/`r`n"
    }

    It 'changes the address that is read when byte <Byte> stands before a section or a name' -ForEach @{ Byte = 0x85 }, @{ Byte = 0xA0 } {
        # Both bytes are white space in Latin-1. In code page 1252 the first one is an ellipsis.
        $latin = [System.Text.Encoding]::GetEncoding(28591)
        $odd = [char]$Byte
        [System.IO.File]::WriteAllText($script:Url, "${odd}[InternetShortcut]`r`nURL=https://no.example/`r`n[InternetShortcut]`r`n${odd}URL=https://no.example/`r`nURL=https://a.example/", $latin)
        (Get-Shortcut -LiteralPath $script:Url -ErrorAction Stop).TargetPath | Should -BeExactly 'https://a.example/'
        (Set-Shortcut -LiteralPath $script:Url -TargetPath 'https://b.example/' -PassThru -ErrorAction Stop).TargetPath | Should -BeExactly 'https://b.example/'
        [System.IO.File]::ReadAllText($script:Url, $latin) | Should -BeExactly "${odd}[InternetShortcut]`r`nURL=https://no.example/`r`n[InternetShortcut]`r`n${odd}URL=https://no.example/`r`nURL=https://b.example/"
    }

    It 'keeps the other text when a new value moves the file to UTF-16' {
        $ansi = [System.Text.Encoding]::GetEncoding(0)
        $note = $ansi.GetString($ansi.GetBytes("; caf$([char]0xE9)"))
        [System.IO.File]::WriteAllText($script:Url, "$note`r`n[InternetShortcut]`r`nURL=https://a.example/", $ansi)
        Set-Shortcut -LiteralPath $script:Url -TargetPath $script:Japanese -ErrorAction Stop
        [System.IO.File]::ReadAllText($script:Url) | Should -BeExactly "$note`r`n[InternetShortcut]`r`nURL=$($script:Japanese)"
    }

    It 'removes every icon path line with an empty text' {
        [System.IO.File]::WriteAllText($script:Url, "[InternetShortcut]`r`nIconFile=a.ico`r`nURL=https://a.example/`r`nIconFile=b.ico")
        (Set-Shortcut -LiteralPath $script:Url -IconPath '' -PassThru -ErrorAction Stop).IconPath | Should -BeExactly ''
        [System.IO.File]::ReadAllLines($script:Url) | Should -Be @('[InternetShortcut]', 'URL=https://a.example/')
    }

    It 'ignores a UTF-7 copy that holds <Name>' -ForEach @{ Name = 'a line break'; Copy = 'https://z.example/+AA0ACg-IconFile+AD0-evil' }, @{ Name = 'no text'; Copy = '+' } {
        [System.IO.File]::WriteAllText($script:Url, "[InternetShortcut]`r`nURL=https://a.example/`r`n[InternetShortcut.A]`r`nURL=https://a.example/`r`n[InternetShortcut.W]`r`nURL=$Copy")
        $result = Set-Shortcut -LiteralPath $script:Url -IconIndex 1 -PassThru -ErrorAction Stop
        $result.TargetPath, $result.IconPath | Should -Be @('https://a.example/', '')
    }

    It 'changes <Name> of a file that Windows saved with text outside ANSI, and keeps the other text' -ForEach @(
        @{ Name = 'the address'; Change = @{ TargetPath = 'https://b.example/' } }, @{ Name = 'the icon'; Change = @{ IconPath = 'b.ico' } }
        @{ Name = 'the icon number'; Change = @{ IconIndex = 9 } }
    ) {
        $lines = '[InternetShortcut]', 'IconIndex=5', 'URL=https://example.com/??a=1&b=2', 'IconFile=C:\?\i.ico',
        '[InternetShortcut.A]', 'URL=https://example.com/??a=1&b=2', 'IconFile=C:\?\i.ico',
        '[InternetShortcut.W]', 'URL=https://example.com/+ZeU-?a+AD0-1+ACY-b+AD0-2', 'IconFile=C:+AFxl5QBc-i.ico'
        [System.IO.File]::WriteAllText($script:Url, $lines -join "`r`n")
        $expected = @{ TargetPath = $script:Japanese; IconPath = "C:\$([char]0x65E5)\i.ico"; IconIndex = 5 }
        foreach ($key in $Change.Keys) { $expected[$key] = $Change[$key] }
        $result = Set-Shortcut -LiteralPath $script:Url @Change -PassThru -ErrorAction Stop
        foreach ($key in $expected.Keys) { $result.$key | Should -BeExactly $expected[$key] -Because $key }
        [System.IO.File]::ReadAllText($script:Url) | Should -Not -Match '\+ZeU|\+AFx|/\?\?a' # no old copy is left
    }

    It 'keeps the file and reports it when -<Name> is given, then changes the next file' -ForEach @(
        @{ Name = 'Arguments'; Change = @{ Arguments = 'a' }; ErrorId = 'NotForUrlFile' }
        @{ Name = 'TargetPath'; Change = @{ TargetPath = 'C:\a.exe' }; ErrorId = 'InvalidShortcutValue' }
    ) {
        New-Shortcut -LiteralPath $script:Url -TargetPath 'https://a.example/'
        $before = [System.IO.File]::ReadAllBytes($script:Url)
        $link = Join-Path -Path (Split-Path -Path $script:Url) -ChildPath 'b.lnk'
        [System.IO.File]::WriteAllText($link, 'old')
        Mock -ModuleName Shortcut -CommandName Invoke-ShortcutShellLink -MockWith { [System.IO.File]::WriteAllText($NewPath, 'new') }
        { Set-Shortcut -LiteralPath $script:Url @Change -WhatIf -ErrorAction Stop } | Should -Throw -ErrorId "$ErrorId,Set-Shortcut"
        Set-Shortcut -LiteralPath $script:Url, $link @Change -ErrorAction Continue 2>$null
        [System.IO.File]::ReadAllBytes($script:Url) | Should -Be $before
        [System.IO.File]::ReadAllText($link) | Should -BeExactly 'new'
    }

    It 'does not change a file without an address' {
        [System.IO.File]::WriteAllText($script:Url, 'text')
        { Set-Shortcut -LiteralPath $script:Url -TargetPath 'https://a.example/' -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutReadFailed,Set-Shortcut'
        [System.IO.File]::ReadAllText($script:Url) | Should -BeExactly 'text'
    }

    It 'is deleted by Remove-Shortcut only when it has an address' {
        [System.IO.File]::WriteAllText($script:Url, "[InternetShortcut]`nIconIndex=1")
        { Remove-Shortcut -LiteralPath $script:Url -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutReadFailed,Remove-Shortcut'
        New-Shortcut -LiteralPath $script:Url -TargetPath 'https://a.example/' -Force
        Remove-Shortcut -LiteralPath $script:Url -ErrorAction Stop
        [System.IO.File]::Exists($script:Url) | Should -BeFalse
    }

    It 'refuses <Name> and writes no file' -ForEach @(
        @{ Name = 'an address without a scheme'; Change = @{ TargetPath = 'example.com' }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'a scheme with the Kelvin sign for K'; Change = @{ TargetPath = "$([char]0x212A)ttp://a.example/" }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'a file path'; Change = @{ TargetPath = 'C:\Windows\notepad.exe' }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'a line break in the address'; Change = @{ TargetPath = "https://a.example/`nIconFile=x" }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'a line break after the address'; Change = @{ TargetPath = "https://a.example/`n" }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'a space in the address'; Change = @{ TargetPath = 'https://a.example/b c' }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'a long address'; Change = @{ TargetPath = 'https://a.example/' + 'x' * 2066 }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'a line break in the icon path'; Change = @{ IconPath = "a.ico`r`nURL=x" }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'a carriage return in the icon path'; Change = @{ IconPath = "a.ico`rURL=x" }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'a control character in the address'; Change = @{ TargetPath = "https://a.example/$([char]1)" }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'quotes around the icon path'; Change = @{ IconPath = '"C:\a b\x.ico"' }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'a space after the icon path'; Change = @{ IconPath = 'x.ico ' }; ErrorId = 'InvalidShortcutValue' }
        @{ Name = 'arguments'; Change = @{ Arguments = '' }; ErrorId = 'NotForUrlFile' }
        @{ Name = 'a working directory'; Change = @{ WorkingDirectory = 'C:\' }; ErrorId = 'NotForUrlFile' }
        @{ Name = 'a description'; Change = @{ Description = 'a' }; ErrorId = 'NotForUrlFile' }
        @{ Name = 'a hot key'; Change = @{ Hotkey = 'Ctrl+A' }; ErrorId = 'NotForUrlFile' }
        @{ Name = 'a window style'; Change = @{ WindowStyle = 'Normal' }; ErrorId = 'NotForUrlFile' }
    ) {
        $values = @{ TargetPath = 'https://a.example/' }
        foreach ($key in $Change.Keys) { $values[$key] = $Change[$key] }
        { New-Shortcut -LiteralPath $script:Url @values } | Should -Throw -ErrorId "$ErrorId,New-Shortcut"
        [System.IO.File]::Exists($script:Url) | Should -BeFalse
    }

    # What Windows Server 2025 returned for the same text.
    It 'reads <Name> as Windows does' -ForEach @(
        @{ Name = 'other letter case'; Text = "[internetshortcut]`r`nurl=https://a.example/"; Expected = 'https://a.example/' }
        @{ Name = 'spaces'; Text = "[InternetShortcut]`n URL = https://a.example/ `n"; Expected = 'https://a.example/' }
        @{ Name = 'quotes'; Text = "[InternetShortcut]`nURL=`"https://a.example/`""; Expected = 'https://a.example/' }
        @{ Name = 'single quotes'; Text = "[InternetShortcut]`nURL='https://a.example/'"; Expected = 'https://a.example/' }
        @{ Name = 'a quote at one end'; Text = "[InternetShortcut]`nURL='https://a.example/`""; Expected = "'https://a.example/`"" }
        @{ Name = 'a second address'; Text = "[InternetShortcut]`nURL=https://a.example/`nURL=https://b.example/"; Expected = 'https://a.example/' }
        @{ Name = 'another section'; Text = "[Other]`nURL=https://b.example/`n[InternetShortcut]`nURL=https://a.example/"; Expected = 'https://a.example/' }
        @{ Name = 'a comment'; Text = "[InternetShortcut]`n;URL=https://b.example/`nURL=https://a.example/;x?a=b=c"; Expected = 'https://a.example/;x?a=b=c' }
        @{ Name = 'a UTF-7 copy without its ANSI copy'; Text = "[InternetShortcut]`nURL=https://a.example/`n[InternetShortcut.W]`nURL=https://b.example/caf+AOk-"; Expected = 'https://a.example/' }
        @{ Name = 'a UTF-7 copy of an address in other letter case'; Text = "[InternetShortcut]`nURL=https://a.example/?B`n[InternetShortcut.A]`nURL=https://a.example/?b`n[InternetShortcut.W]`nURL=https://a.example/+ZeU-b"; Expected = 'https://a.example/?B' }
        @{ Name = 'a UTF-7 copy of an older address'; Text = "[InternetShortcut]`nURL=https://a.example/`n[InternetShortcut.A]`nURL=https://b.example/?`n[InternetShortcut.W]`nURL=https://b.example/+ZeU-"; Expected = 'https://a.example/' }
    ) {
        [System.IO.File]::WriteAllText($script:Url, $Text)
        (Get-Shortcut -LiteralPath $script:Url -ErrorAction Stop).TargetPath | Should -BeExactly $Expected
    }

    It 'reads a file that Windows saved with an address and icon outside ANSI' {
        $lines = '[{000214A0-0000-0000-C000-000000000046}]', 'Prop3=19,11', '[InternetShortcut]', 'IDList=', 'IconIndex=5', 'URL=https://example.com/??a=1&b=2', 'IconFile=C:\?\i.ico',
        '[InternetShortcut.A]', 'URL=https://example.com/??a=1&b=2', 'IconFile=C:\?\i.ico',
        '[InternetShortcut.W]', 'URL=https://example.com/+ZeU-?a+AD0-1+ACY-b+AD0-2', 'IconFile=C:+AFxl5QBc-i.ico'
        [System.IO.File]::WriteAllText($script:Url, $lines -join "`r`n")
        $result = Get-Shortcut -LiteralPath $script:Url -ErrorAction Stop
        $result.TargetPath | Should -BeExactly $script:Japanese
        $result.IconPath, $result.IconIndex | Should -Be @("C:\$([char]0x65E5)\i.ico", 5)
    }

    It 'says that a file with <Name> is not a shortcut' -ForEach @(
        @{ Name = 'no text'; Text = '' }, @{ Name = 'other text'; Text = 'hello' }, @{ Name = 'no section'; Text = 'URL=https://a.example/' }
        @{ Name = 'an empty address'; Text = "[InternetShortcut]`nURL=`n" }
        @{ Name = 'the address in a second section'; Text = "[InternetShortcut]`nIconIndex=1`n[InternetShortcut]`nURL=https://a.example/" }
    ) {
        [System.IO.File]::WriteAllText($script:Url, $Text)
        { Get-Shortcut -LiteralPath $script:Url -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutReadFailed,Get-Shortcut' -ExpectedMessage '*is not a shortcut*no URL*'
    }

    It 'writes <Name> so that Windows reads it' -Skip:(-not $IsWindows) -ForEach @(
        @{ Name = 'an ASCII address'; Tail = 'a?b=c%20d;e=f#g' }, @{ Name = 'accents'; Tail = "caf$([char]0xE9)" }
        @{ Name = 'Japanese'; Tail = "$([char]0x65E5)?a=1&b=2" }, @{ Name = 'the longest address'; Tail = 'x' * (2083 - 'https://example.com/'.Length) }
    ) {
        if (-not ('PowerShellUtilities.Tests.UrlReader' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
namespace PowerShellUtilities.Tests {
    [ComImport, Guid("FBF23B40-E3F0-101B-8488-00AA003E56F8")] class InternetShortcut { }
    [ComImport, InterfaceType(ComInterfaceType.InterfaceIsIUnknown), Guid("CABB0DA0-DA57-11CF-9974-0020AFD79762")]
    interface IUniformResourceLocatorW {
        void SetURL([MarshalAs(UnmanagedType.LPWStr)] string url, uint flags);
        void GetURL([MarshalAs(UnmanagedType.LPWStr)] out string url);
    }
    public static class UrlReader {
        public static string Read(string file) {
            object shortcut = new InternetShortcut();
            ((IPersistFile)shortcut).Load(file, 0);
            string url;
            ((IUniformResourceLocatorW)shortcut).GetURL(out url);
            return url;
        }
    }
}
'@
        }
        New-Shortcut -LiteralPath $script:Url -TargetPath "https://example.com/$Tail"
        [PowerShellUtilities.Tests.UrlReader]::Read($script:Url) | Should -BeExactly "https://example.com/$Tail"
        # Another name, because Windows remembers what it read from this one.
        $second = Join-Path -Path (Split-Path -Path $script:Url) -ChildPath 'second.url'
        New-Shortcut -LiteralPath $second -TargetPath $script:Japanese -IconPath 'a.ico'
        Set-Shortcut -LiteralPath $second -TargetPath "https://example.com/$Tail"
        [PowerShellUtilities.Tests.UrlReader]::Read($second) | Should -BeExactly "https://example.com/$Tail"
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

Describe 'Remove-Shortcut with the real shell' -Skip:(-not $IsWindows) {
    BeforeEach {
        $script:Folder = New-TestFolder
        $script:Link = Join-Path -Path $script:Folder -ChildPath "caf$([char]0xE9) [1].lnk"
        $script:Target = Join-Path -Path $script:Folder -ChildPath 'target.txt'
        Set-Content -LiteralPath $script:Target -Value 'text'
        New-Shortcut -LiteralPath $script:Link -TargetPath $script:Target
    }

    It 'deletes the shortcut and keeps its target' {
        Remove-Shortcut -LiteralPath $script:Link -ErrorAction Stop
        @(Get-ChildItem -LiteralPath $script:Folder -Name) | Should -Be @('target.txt')
    }

    It 'keeps a text file, also one that is named .lnk' {
        $fake = Join-Path -Path $script:Folder -ChildPath 'fake.lnk'
        Set-Content -LiteralPath $fake -Value 'text'
        foreach ($path in $script:Target, $fake) {
            { Remove-Shortcut -LiteralPath $path -ErrorAction Stop } | Should -Throw -ExpectedMessage '*is not a shortcut*'
        }
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 3
    }

    It 'keeps a file of <Size> bytes' -ForEach @{ Size = 0 }, @{ Size = 1 }, @{ Size = 76 } {
        [System.IO.File]::WriteAllBytes($script:Link, [byte[]]@([System.IO.File]::ReadAllBytes($script:Link) | Select-Object -First $Size))
        { Remove-Shortcut -LiteralPath $script:Link -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutReadFailed,Remove-Shortcut'
        [System.IO.File]::Exists($script:Link) | Should -BeTrue
    }

    It 'keeps a read-only shortcut and says so' {
        [System.IO.File]::SetAttributes($script:Link, 'ReadOnly')
        try {
            { Remove-Shortcut -LiteralPath $script:Link -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutRemoveFailed,Remove-Shortcut'
            [System.IO.File]::Exists($script:Link) | Should -BeTrue
        } finally { [System.IO.File]::SetAttributes($script:Link, 'Normal') }
    }
}

Describe 'Set-Shortcut with the real shell' -Skip:(-not $IsWindows) {
    BeforeAll {
        $script:Full = @{
            TargetPath = '%SYSTEMROOT%\System32\rundll32.exe'; Arguments = "a $([char]0x65E5)"; WorkingDirectory = '%TEMP%'
            Description = "caf$([char]0xE9)"; IconPath = '%SYSTEMROOT%\System32\imageres.dll'; IconIndex = 74
            WindowStyle = 'Minimized'; Hotkey = 'Ctrl+Alt+F'
        }
        function Get-RawText {
            param($Path)
            # A text can start at an even or an odd byte.
            $bytes = [System.IO.File]::ReadAllBytes($Path)
            [System.Text.Encoding]::Unicode.GetString($bytes) + [System.Text.Encoding]::Unicode.GetString($bytes, 1, $bytes.Length - 1)
        }
    }

    BeforeEach {
        $script:Folder = New-TestFolder
        $script:Link = Join-Path -Path $script:Folder -ChildPath "caf$([char]0xE9) [1].lnk"
        $full = $script:Full
        New-Shortcut -LiteralPath $script:Link @full
    }

    It 'changes <Name> and keeps the rest' -ForEach @(
        @{ Name = 'TargetPath'; Value = '%SYSTEMROOT%\notepad.exe' }, @{ Name = 'Arguments'; Value = '-b' }
        @{ Name = 'WorkingDirectory'; Value = 'C:\Windows' }, @{ Name = 'Description'; Value = 'other' }
        @{ Name = 'IconPath'; Value = 'C:\Windows\System32\shell32.dll' }, @{ Name = 'IconIndex'; Value = 3 }
        @{ Name = 'WindowStyle'; Value = 'Maximized' }, @{ Name = 'Hotkey'; Value = 'Ctrl+Shift+F12' }
    ) {
        $change = @{ $Name = $Value }
        $result = Set-Shortcut -LiteralPath $script:Link @change -PassThru -ErrorAction Stop
        foreach ($key in $script:Full.Keys) {
            $expected = if ($key -eq $Name) { $Value } else { $script:Full[$key] }
            $result.$key | Should -BeExactly $expected -Because $key
        }
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 1
    }

    It 'clears a value with an empty string' {
        $result = Set-Shortcut -LiteralPath $script:Link -Arguments '' -WorkingDirectory '' -Description '' -IconPath '' -Hotkey '' -PassThru -ErrorAction Stop
        ($result.Arguments, $result.WorkingDirectory, $result.Description, $result.IconPath, $result.Hotkey) -join '' | Should -BeExactly ''
        $result.TargetPath | Should -BeExactly $script:Full.TargetPath
    }

    It 'keeps Run as administrator and the taskbar app ID' {
        $bytes = [System.IO.File]::ReadAllBytes($script:Link)
        $bytes[21] = $bytes[21] -bor 0x20 # LinkFlags bit 0x2000
        $text = [System.Text.Encoding]::Unicode.GetBytes("Contoso.App`0")
        $valueSize = 17 + $text.Length
        $storageSize = 24 + $valueSize + 4
        $store = [System.IO.MemoryStream]::new()
        $writer = [System.IO.BinaryWriter]::new($store)
        # PropertyStoreDataBlock with System.AppUserModel.ID (property 5, VT_LPWSTR), then the terminal block.
        # 2684354569 is 0xA0000009, which PowerShell 7.0 reads as a negative number.
        foreach ($number in ($storageSize + 12), 2684354569, $storageSize, 0x53505331) { $writer.Write([uint32]$number) }
        $writer.Write([guid]::new('9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3').ToByteArray())
        foreach ($number in $valueSize, 5) { $writer.Write([uint32]$number) }
        $writer.Write([byte]0)
        $writer.Write([uint32]31)
        $writer.Write([uint32]($text.Length / 2))
        $writer.Write($text)
        foreach ($number in 0, 0, 0) { $writer.Write([uint32]$number) }
        [System.IO.File]::WriteAllBytes($script:Link, [byte[]]($bytes[0..($bytes.Length - 5)] + $store.ToArray()))

        Set-Shortcut -LiteralPath $script:Link -Description 'changed' -TargetPath 'C:\Windows\notepad.exe' -ErrorAction Stop
        [System.IO.File]::ReadAllBytes($script:Link)[21] -band 0x20 | Should -Be 0x20
        Get-RawText -Path $script:Link | Should -BeLike '*Contoso.App*'
        $item = (New-Object -ComObject Shell.Application).NameSpace($script:Folder).ParseName((Split-Path -Path $script:Link -Leaf))
        $item.ExtendedProperty('System.AppUserModel.ID') | Should -BeExactly 'Contoso.App'
    }

    It 'keeps a hot key that -Hotkey would refuse (<Code>)' -ForEach @{ Code = 0x0141; Text = 'Shift+A' }, @{ Code = 0x0291; Text = 'Ctrl+0x91' } {
        $bytes = [System.IO.File]::ReadAllBytes($script:Link)
        [System.BitConverter]::GetBytes([uint16]$Code).CopyTo($bytes, 64)
        [System.IO.File]::WriteAllBytes($script:Link, $bytes)
        (Set-Shortcut -LiteralPath $script:Link -Arguments 'b' -PassThru -ErrorAction Stop).Hotkey | Should -BeExactly $Text
    }

    It 'changes a target with a variable to a plain path and back, stored as written' {
        foreach ($target in 'C:\Windows\notepad.exe', '%SYSTEMROOT%\regedit.exe', 'C:\Windows\explorer.exe') {
            (Set-Shortcut -LiteralPath $script:Link -TargetPath $target -PassThru -ErrorAction Stop).TargetPath | Should -BeExactly $target
        }
    }

    It 'keeps a description that names a missing text resource' {
        Set-Shortcut -LiteralPath $script:Link -Description '@%SystemRoot%\none.exe,-1021' -ErrorAction Stop
        $result = Set-Shortcut -LiteralPath $script:Link -Arguments 'b' -PassThru -ErrorAction Stop
        $result.Description | Should -BeNullOrEmpty
        Get-RawText -Path $script:Link | Should -BeLike '*none.exe,-1021*'
    }

    It 'keeps the permissions, the hidden attribute and the creation time' {
        $acl = Get-Acl -LiteralPath $script:Link
        $everyone = [System.Security.Principal.SecurityIdentifier]::new('S-1-1-0')
        $acl.AddAccessRule([System.Security.AccessControl.FileSystemAccessRule]::new($everyone, 'Read', 'Allow'))
        Set-Acl -LiteralPath $script:Link -AclObject $acl
        [System.IO.File]::SetCreationTimeUtc($script:Link, [datetime]::new(2020, 1, 2, 3, 4, 5, [System.DateTimeKind]::Utc))
        [System.IO.File]::SetAttributes($script:Link, 'Hidden, Archive')
        $before = (Get-Acl -LiteralPath $script:Link).Sddl
        Set-Shortcut -LiteralPath $script:Link -Arguments 'b' -ErrorAction Stop
        (Get-Acl -LiteralPath $script:Link).Sddl | Should -BeExactly $before
        [System.IO.File]::GetAttributes($script:Link).HasFlag([System.IO.FileAttributes]::Hidden) | Should -BeTrue
        [System.IO.File]::GetCreationTimeUtc($script:Link).Year | Should -Be 2020
    }

    It 'keeps the old file when <Name>' -ForEach @(
        @{ Name = 'it is locked'; Change = @{ Arguments = 'b' }; Lock = $true }
        @{ Name = 'it is read-only'; Change = @{ Arguments = 'b' }; Lock = $false; ReadOnly = $true }
        @{ Name = 'the target cannot be held'; Change = @{ TargetPath = 'https://example.com' }; Lock = $false }
    ) {
        $before = [System.IO.File]::ReadAllBytes($script:Link)
        [System.IO.File]::SetAttributes($script:Link, $(if ($_['ReadOnly']) { 'ReadOnly' } else { 'Normal' }))
        $handle = if ($Lock) { [System.IO.File]::Open($script:Link, 'Open', 'Read', 'Read') }
        try {
            { Set-Shortcut -LiteralPath $script:Link @Change -ErrorAction Stop } | Should -Throw -ErrorId 'ShortcutSaveFailed,Set-Shortcut'
        } finally {
            if ($handle) { $handle.Dispose() }
            [System.IO.File]::SetAttributes($script:Link, 'Normal')
        }
        [System.IO.File]::ReadAllBytes($script:Link) | Should -Be $before
        @(Get-ChildItem -LiteralPath $script:Folder).Count | Should -Be 1
    }

    It 'says that a text file is not a shortcut' {
        Set-Content -LiteralPath $script:Link -Value 'text'
        { Set-Shortcut -LiteralPath $script:Link -Arguments 'b' -ErrorAction Stop } | Should -Throw -ExpectedMessage '*is not a shortcut*'
    }
}
