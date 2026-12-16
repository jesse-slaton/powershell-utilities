#Requires -Version 7.0
Set-StrictMode -Version 3.0
# Behavior tests for Modules/SearchableLog. The module is imported (it only defines functions and
# holds no state until Initialize-LogSession), and every file write goes to $TestDrive.

BeforeAll {
    $repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    Import-Module (Join-Path -Path $repoRoot -ChildPath 'Tests/TestHelpers.psm1') -Force
    # SupportPath first, so SearchableLog's own import reuses this instance and the mocks below reach it.
    Import-Module (Join-Path -Path $repoRoot -ChildPath 'Modules/SupportPath/SupportPath.psd1') -Force
    Import-Module (Join-Path -Path $repoRoot -ChildPath 'Modules/SearchableLog/SearchableLog.psd1') -Force

    function New-LogTestDirectory {
        $directory = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $directory
        $directory
    }
}

AfterAll {
    Close-LogSession
    # A failed earlier import leaves nothing to remove; that is not an error here.
    Remove-Module -Name SearchableLog -Force -ErrorAction SilentlyContinue
    Remove-Module -Name SupportPath -Force -ErrorAction SilentlyContinue # same: nothing to remove when the import failed
}

Describe 'Format-LogText' {
    It 'keeps ASCII text unchanged' {
        Format-LogText -Text 'plain ASCII 123 - ok' | Should -Be 'plain ASCII 123 - ok'
    }

    It 'maps <Name> to <Expected>' -ForEach @(
        @{ Name = 'a right single quote'; Text = "don$([char]0x2019)t"; Expected = "don't" }
        @{ Name = 'a left single quote'; Text = "$([char]0x2018)quoted$([char]0x2019)"; Expected = "'quoted'" }
        @{ Name = 'a left double quote'; Text = "$([char]0x201C)x"; Expected = '"x' }
        @{ Name = 'a right double quote'; Text = "x$([char]0x201D)"; Expected = 'x"' }
        @{ Name = 'an en dash'; Text = "1$([char]0x2013)2"; Expected = '1-2' }
        @{ Name = 'an em dash'; Text = "a$([char]0x2014)b"; Expected = 'a-b' }
        @{ Name = 'a no-break space'; Text = "a$([char]0x00A0)b"; Expected = 'a b' }
        @{ Name = 'a zero-width space'; Text = "a$([char]0x200B)b"; Expected = 'ab' }
        @{ Name = 'a zero-width joiner'; Text = "a$([char]0x200D)b"; Expected = 'ab' }
        @{ Name = 'a word joiner'; Text = "a$([char]0x2060)b"; Expected = 'ab' }
        @{ Name = 'a right-to-left override'; Text = "a$([char]0x202E)b"; Expected = 'ab' }
        @{ Name = 'a left-to-right isolate'; Text = "a$([char]0x2066)b"; Expected = 'ab' }
        @{ Name = 'a byte-order mark'; Text = "a$([char]0xFEFF)b"; Expected = 'ab' }
        @{ Name = 'a tab'; Text = "a`tb"; Expected = "a`tb" }
    ) {
        Format-LogText -Text $Text | Should -Be $Expected
    }

    It 'escapes a non-ASCII character as \uXXXX' {
        Format-LogText -Text ('cafe' + [char]0x00E9) | Should -Be 'cafe\u00E9'
    }

    It 'escapes an emoji as \UXXXXXXXX' {
        Format-LogText -Text ('a ' + [char]::ConvertFromUtf32(0x1F600) + ' b') | Should -Be 'a \U0001F600 b'
    }

    It 'escapes a control character so the result stays one line' {
        Format-LogText -Text "a`r`nb" | Should -Be 'a\u000D\u000Ab'
    }

    It 'returns an empty string for empty input' {
        Format-LogText -Text '' | Should -Be ''
    }

    It 'returns only ASCII for a mixed message' {
        $mixed = "It$([char]0x2019)s $([char]::ConvertFromUtf32(0x1F600)) and $([char]0x00E9)"
        Format-LogText -Text $mixed | Should -Match '^[\x00-\x7F]*$'
    }
}

Describe 'Format-StatusMark' {
    It 'returns the ASCII word with -Ascii for <Status>' -ForEach @(
        @{ Status = 'Ok'; Expected = '[OK]' }
        @{ Status = 'Fail'; Expected = '[FAIL]' }
        @{ Status = 'Warn'; Expected = '[WARN]' }
    ) {
        Format-StatusMark -Status $Status -Ascii | Should -Be $Expected
    }

    It 'returns the glyph at an interactive console for <Status>' -ForEach @(
        @{ Status = 'Ok'; Expected = [string][char]0x2713 }
        @{ Status = 'Fail'; Expected = [string][char]0x2717 }
        @{ Status = 'Warn'; Expected = '!' }
    ) {
        InModuleScope SearchableLog -Parameters @{ Status = $Status; Expected = $Expected } {
            Mock Test-InteractiveConsole { $true }
            # Capture first: piping the call itself would make PipelineLength 2 and force ASCII.
            $mark = Format-StatusMark -Status $Status
            $mark | Should -Be $Expected
        }
    }

    It 'returns the ASCII word when the console is not interactive' {
        InModuleScope SearchableLog {
            Mock Test-InteractiveConsole { $false }
            $mark = Format-StatusMark -Status Ok
            $mark | Should -Be '[OK]'
        }
    }

    It 'returns the ASCII word when the mark is piped' {
        InModuleScope SearchableLog {
            Mock Test-InteractiveConsole { $true }
            $mark = Format-StatusMark -Status Ok | ForEach-Object { $_ }
            $mark | Should -Be '[OK]'
        }
    }

    It 'uses the ASCII word when NO_GLYPHS is set' {
        $previous = $env:NO_GLYPHS
        try {
            $env:NO_GLYPHS = '1'
            Format-StatusMark -Status Ok | Should -Be '[OK]'
        } finally {
            $env:NO_GLYPHS = $previous
        }
    }
}

Describe 'Initialize-LogSession validates the source' {
    AfterEach {
        Close-LogSession
    }

    It 'rejects <Name> as Source' -ForEach @(
        @{ Name = 'a parent traversal'; Source = '../evil' }
        @{ Name = 'a path separator'; Source = 'a/b' }
        @{ Name = 'a backslash'; Source = 'a\b' }
        @{ Name = 'a newline'; Source = "a`nb" }
        @{ Name = 'a non-ASCII name'; Source = "caf$([char]0x00E9)" }
        @{ Name = 'a trailing dot'; Source = 'probe.' }
        @{ Name = 'a device name'; Source = 'CON' }
        @{ Name = 'a device name with an extension'; Source = 'CON.txt' }
        @{ Name = 'a printer device with an extension'; Source = 'PRN.log' }
        @{ Name = 'a serial device with an extension'; Source = 'COM1.backup' }
        @{ Name = 'a device name in lower case'; Source = 'nul.txt' }
    ) {
        { Initialize-LogSession -Source $Source -Directory $TestDrive } | Should -Throw
    }

    It 'accepts a leaf name' {
        { Initialize-LogSession -Source 'Get-Probe_1.2' -Directory $TestDrive } | Should -Not -Throw
    }
}

Describe 'Initialize-LogSession default folder' {
    BeforeEach {
        $script:Temp = New-LogTestDirectory
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp)
        Mock Test-SystemIdentity -ModuleName SupportPath { $false }
    }

    AfterEach {
        Close-LogSession
    }

    It 'logs to the machine SUPPORT_LOGS_PATH, with no Logs folder added, when no folder is given' {
        $machine = Join-Path -Path $TestDrive -ChildPath 'machine-logs'
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp -SupportLogsPath $machine)
        $session = Initialize-LogSession -Source 'Get-Probe'

        $session.Path | Should -Be (Join-Path -Path $machine -ChildPath 'Get-Probe.log')
        Test-Path -LiteralPath $machine -PathType Container | Should -BeTrue
    }

    It 'falls back to the user TEMP when the machine variable is not set' {
        $session = Initialize-LogSession -Source 'Get-Probe'

        $session.Path | Should -Be (Join-Path -Path $script:Temp -ChildPath 'Get-Probe.log')
    }

    It 'falls back to the machine TEMP, not the process TEMP, under SYSTEM' {
        $machineTemp = Join-Path -Path $TestDrive -ChildPath 'machine-temp'
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp -MachineTemp $machineTemp)
        Mock Test-SystemIdentity -ModuleName SupportPath { $true }
        $session = Initialize-LogSession -Source 'Get-Probe'

        $session.Path | Should -Be (Join-Path -Path $machineTemp -ChildPath 'Get-Probe.log')
    }

    It 'never writes under the current directory' {
        $cwd = New-LogTestDirectory
        Push-Location -LiteralPath $cwd
        try {
            $null = Initialize-LogSession -Source 'Get-Probe'
        } finally {
            Pop-Location
        }

        Test-Path -LiteralPath (Join-Path -Path $cwd -ChildPath 'Logs') | Should -BeFalse
    }

    It 'warns once and logs to the streams only when no logs folder can be found' {
        Mock Read-EnvironmentVariable -ModuleName SupportPath { $null }
        $output = @(Initialize-LogSession -Source 'Get-Probe' 3>&1)
        $warnings = @($output | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
        $session = @($output | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] })[0]

        $warnings | Should -HaveCount 1
        $warnings[0].Message | Should -BeLike '*streams only*'
        $session.Path | Should -BeNullOrEmpty
        $logged = @(Write-Log -Message 'still here' 6>&1 3>&1)
        @($logged | Where-Object { $_ -is [System.Management.Automation.WarningRecord] }) | Should -BeNullOrEmpty
        "$($logged | Where-Object { $_ -is [System.Management.Automation.InformationRecord] })" | Should -BeLike '*still here*'
    }

    It 'warns once, without throwing, when the machine logs folder is on a drive that does not exist' {
        $missing = 'NoSuchDrive:\Logs'
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp -SupportLogsPath $missing)
        $output = @(Initialize-LogSession -Source 'Get-Probe' -ErrorAction Stop 3>&1)
        $warnings = @($output | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
        $session = @($output | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] })[0]

        $warnings | Should -HaveCount 1
        $warnings[0].Message | Should -BeLike '*NoSuchDrive*'
        $session.Path | Should -BeLike 'NoSuchDrive:\Logs*Get-Probe.log'
    }

    It 'lets -Path win over the machine variable' {
        $explicit = Join-Path -Path $script:Temp -ChildPath 'explicit.log'
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $script:Temp -SupportLogsPath (Join-Path -Path $TestDrive -ChildPath 'machine-logs'))

        (Initialize-LogSession -Source 'Get-Probe' -Path $explicit).Path | Should -Be $explicit
    }
}

Describe 'Write-Log and the session' {
    AfterEach {
        Close-LogSession
    }

    It 'throws when no session has started' {
        Close-LogSession
        { Write-Log -Message 'orphan' } | Should -Throw '*Initialize-LogSession*'
    }

    It 'writes one entry in the documented layout' {
        $directory = New-LogTestDirectory
        $session = Initialize-LogSession -Source 'Get-Probe' -Directory $directory

        Write-Log -Message 'started' -Level Info

        $lines = @(Get-Content -LiteralPath $session.Path)
        $lines.Count | Should -Be 1
        $lines[0] | Should -Match '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}[+-]\d{2}:\d{2} \[INFO\] Get-Probe started$'
    }

    It 'splits a multi-line message into one entry per line and skips blank lines' {
        $directory = New-LogTestDirectory
        $session = Initialize-LogSession -Source 'Get-Probe' -Directory $directory

        Write-Log -Message "first`n`nsecond" -Level Info

        $lines = @(Get-Content -LiteralPath $session.Path)
        $lines.Count | Should -Be 2
        $lines[0] | Should -Match ' first$'
        $lines[1] | Should -Match ' second$'
    }

    It 'sanitizes the message in the file' {
        $directory = New-LogTestDirectory
        $session = Initialize-LogSession -Source 'Get-Probe' -Directory $directory

        Write-Log -Message ("don$([char]0x2019)t " + [char]::ConvertFromUtf32(0x1F600)) -Level Info

        (Get-Content -LiteralPath $session.Path) | Should -Match "don't \\U0001F600"
    }

    It 'drops a level below the session minimum' {
        $directory = New-LogTestDirectory
        $session = Initialize-LogSession -Source 'Get-Probe' -Directory $directory -MinimumLevel Info

        Write-Log -Message 'debug detail' -Level Debug
        Write-Log -Message 'warning detail' -Level Warn

        $lines = @(Get-Content -LiteralPath $session.Path)
        $lines.Count | Should -Be 1
        $lines[0] | Should -Match '\[WARN\]'
    }

    It 'writes pure ASCII with no byte order mark' {
        $directory = New-LogTestDirectory
        $session = Initialize-LogSession -Source 'Get-Probe' -Directory $directory

        Write-Log -Message ("cafe" + [char]0x00E9) -Level Info

        $bytes = [System.IO.File]::ReadAllBytes($session.Path)
        @($bytes | Where-Object { $_ -gt 0x7F }) | Should -BeNullOrEmpty
        ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeFalse
    }

    It 'defaults to a Logs folder under the given directory' {
        $directory = New-LogTestDirectory
        $session = Initialize-LogSession -Source 'Get-Probe' -Directory $directory

        $session.Path | Should -Be (Join-Path -Path (Join-Path -Path $directory -ChildPath 'Logs') -ChildPath 'Get-Probe.log')
    }

    It 'rotates to a single backup at the size cap' {
        $directory = New-LogTestDirectory
        $session = Initialize-LogSession -Source 'Get-Probe' -Directory $directory -MaxBytes 100

        foreach ($index in 1..6) {
            Write-Log -Message ('entry number {0} with some padding to reach the cap' -f $index) -Level Info
        }

        Test-Path -LiteralPath ('{0}.1' -f $session.Path) -PathType Leaf | Should -BeTrue
        @(Get-Content -LiteralPath $session.Path).Count | Should -BeGreaterThan 0
    }

    It 'warns once and keeps running when the log cannot be written' {
        $directory = New-LogTestDirectory
        $blocked = Join-Path -Path $directory -ChildPath 'blocked'
        $null = New-Item -ItemType Directory -Path $blocked
        $session = Initialize-LogSession -Source 'Get-Probe' -Path $blocked

        $warnings = @()
        $warnings += Write-Log -Message 'first' -Level Info 3>&1
        $warnings += Write-Log -Message 'second' -Level Info 3>&1

        @($warnings | Where-Object { $_ -is [System.Management.Automation.WarningRecord] }).Count | Should -Be 1
    }

    It 'writes a warning entry to the warning stream' {
        $directory = New-LogTestDirectory
        $null = Initialize-LogSession -Source 'Get-Probe' -Directory $directory

        $warnings = @(Write-Log -Message 'disk low' -Level Warn 3>&1)

        @($warnings | Where-Object { $_ -is [System.Management.Automation.WarningRecord] }).Count | Should -Be 1
    }

    It 'warns once when the log folder cannot be created' {
        $logPath = Join-Path -Path (Join-Path -Path $TestDrive -ChildPath 'missing') -ChildPath 'Logs/Get-Probe.log'

        $warnings = InModuleScope SearchableLog -Parameters @{ LogPath = $logPath } {
            Mock New-Item { throw 'denied' }
            Initialize-LogSession -Source 'Get-Probe' -Path $LogPath 3>&1
        }

        @($warnings | Where-Object { $_ -is [System.Management.Automation.WarningRecord] }).Count | Should -Be 1
        @($warnings | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] }) | Should -Not -BeNullOrEmpty
        $writeWarnings = @(Write-Log -Message 'after failure' -Level Info 3>&1)
        @($writeWarnings | Where-Object { $_ -is [System.Management.Automation.WarningRecord] }).Count | Should -Be 0
    }

    It 'warns once and still appends when rotation fails' {
        $directory = New-LogTestDirectory
        $session = Initialize-LogSession -Source 'Get-Probe' -Directory $directory -MaxBytes 1
        Write-Log -Message 'first' -Level Info

        # The backup cannot be removed, so rotation fails before the move.
        $backup = '{0}.1' -f $session.Path
        Set-Content -LiteralPath $backup -Value 'old'

        $warnings = InModuleScope SearchableLog {
            Mock Remove-Item { throw 'denied' }
            Write-Log -Message 'second' -Level Info 3>&1
        }

        @($warnings | Where-Object { $_ -is [System.Management.Automation.WarningRecord] }).Count | Should -Be 1
        (@(Get-Content -LiteralPath $session.Path) -join "`n") | Should -Match 'second'
    }

    It 'clears the session on Close-LogSession' {
        $directory = New-LogTestDirectory
        $null = Initialize-LogSession -Source 'Get-Probe' -Directory $directory
        Close-LogSession

        { Write-Log -Message 'after stop' } | Should -Throw '*Initialize-LogSession*'
    }
}
