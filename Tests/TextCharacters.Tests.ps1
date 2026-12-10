#Requires -Version 5.1
Set-StrictMode -Version 3.0
# Emoji and search-hostile character check (#193). Every tracked text file must stay findable
# with Ctrl+F, grep and findstr: no emoji, no zero-width or bidirectional controls, no no-break
# space, no byte order mark after the start, and no typographic quotes or dashes outside Markdown
# prose. The emoji ranges are vendored from Unicode's emoji-data.txt in Tests/EmojiData.psd1.

BeforeAll {
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
    $script:RepositoryRoot = Get-RepoRoot

    function New-CharacterScanRepository {
        param(
            [Parameter(Mandatory)]
            [string]$Name,

            [Parameter(Mandatory)]
            [hashtable]$Files
        )

        $repository = Join-Path -Path $TestDrive -ChildPath $Name
        New-Item -ItemType Directory -Path $repository -Force | Out-Null
        $utf8 = New-Object System.Text.UTF8Encoding -ArgumentList $false, $false
        foreach ($relative in $Files.Keys) {
            $target = Join-Path -Path $repository -ChildPath $relative
            New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
            [System.IO.File]::WriteAllText($target, $Files[$relative], $utf8)
        }
        & git -C $repository init --quiet
        & git -C $repository add --all
        $repository
    }
}

Describe 'Tracked files contain no emoji or search-hostile characters' {
    It 'finds tracked files to check' {
        $raw = & git -C $script:RepositoryRoot ls-files -z
        $LASTEXITCODE | Should -Be 0
        @(($raw -join '') -split "`0" | Where-Object { $_ }).Count |
            Should -BeGreaterThan 0 -Because 'git ls-files returned no files, so the character check checked nothing'
    }

    It 'has no rejected character in any tracked text file' {
        $findings = @(Get-RejectedTextCharacter -RepositoryRoot $script:RepositoryRoot)

        $hint = 'Replace the character with ASCII (or a \uXXXX escape), or list a vendored path in .emoji-allow.toml.'
        $message = "$($findings.Count) character(s) break the searchability rule; $hint"
        @($findings | ForEach-Object { $_.Message }) | Should -BeNullOrEmpty -Because $message
    }
}

Describe 'The character check' {
    It 'flags <Name> in a tracked file' -ForEach @(
        @{ Name = 'an emoji'; Text = "a $([char]::ConvertFromUtf32(0x1F600)) b"; Label = 'emoji' }
        @{ Name = 'an emoji-style selector'; Text = "a $([char]::ConvertFromUtf32(0x1F600))$([char]0xFE0F) b"; Label = 'emoji-style selector' }
        @{ Name = 'a skin-tone modifier'; Text = "a $([char]::ConvertFromUtf32(0x1F44D))$([char]::ConvertFromUtf32(0x1F3FD)) b"; Label = 'skin-tone modifier' }
        @{ Name = 'a regional indicator'; Text = "a $([char]::ConvertFromUtf32(0x1F1FA))$([char]::ConvertFromUtf32(0x1F1F8)) b"; Label = 'regional indicator' }
        @{ Name = 'a zero-width space'; Text = "a$([char]0x200B)b"; Label = 'zero-width character' }
        @{ Name = 'a zero-width joiner sequence'; Text = "$([char]::ConvertFromUtf32(0x1F468))$([char]0x200D)$([char]::ConvertFromUtf32(0x1F469))"; Label = 'emoji' }
        @{ Name = 'a no-break space'; Text = "a$([char]0x00A0)b"; Label = 'no-break space' }
        @{ Name = 'a bidirectional control'; Text = "a$([char]0x202E)b"; Label = 'bidirectional control' }
        @{ Name = 'a status glyph'; Text = "$([char]0x2713) done"; Label = 'status glyph' }
        @{ Name = 'a typographic quote'; Text = "don$([char]0x2019)t"; Label = 'typographic quote' }
        @{ Name = 'a typographic dash'; Text = "a $([char]0x2014) b"; Label = 'typographic dash' }
        @{ Name = 'a byte-order mark after the start'; Text = "a$([char]0xFEFF)b"; Label = 'byte-order mark' }
    ) {
        $repository = New-CharacterScanRepository -Name ('reject-' + [guid]::NewGuid()) -Files @{ 'sample.ps1' = "ok`n$Text`n" }

        $finding = @(Get-RejectedTextCharacter -RepositoryRoot $repository)

        $finding.Name | Should -Contain $Label
        $finding[0].Message | Should -Match '^sample\.ps1:2:\d+ U\+[0-9A-F]{4,6} '
    }

    It 'allows typographic quotes and dashes in Markdown prose' {
        $repository = New-CharacterScanRepository -Name 'markdown-allowed' -Files @{
            'README.md' = "It$([char]0x2019)s a range, $([char]0x201C)quoted$([char]0x201D) and a dash $([char]0x2014) here.`n"
        }

        @(Get-RejectedTextCharacter -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }

    It 'still flags an emoji in Markdown prose' {
        $repository = New-CharacterScanRepository -Name 'markdown-emoji' -Files @{
            'README.md' = "text $([char]::ConvertFromUtf32(0x1F600))`n"
        }

        @(Get-RejectedTextCharacter -RepositoryRoot $repository).Name | Should -Contain 'emoji'
    }

    It 'allows a leading byte-order mark' {
        $repository = New-CharacterScanRepository -Name 'leading-bom' -Files @{ 'README.md' = "text`n" }
        $bom = New-Object System.Text.UTF8Encoding -ArgumentList $true
        [System.IO.File]::WriteAllText((Join-Path -Path $repository -ChildPath 'README.md'), "text`n", $bom)
        & git -C $repository add --all

        @(Get-RejectedTextCharacter -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }

    It 'decodes a UTF-16 file instead of skipping it' {
        $repository = New-CharacterScanRepository -Name 'utf16' -Files @{ 'sample.txt' = "text`n" }
        $text = "text $([char]::ConvertFromUtf32(0x1F600))`n"
        [System.IO.File]::WriteAllBytes((Join-Path -Path $repository -ChildPath 'sample.txt'), [System.Text.Encoding]::Unicode.GetPreamble() + [System.Text.Encoding]::Unicode.GetBytes($text))
        & git -C $repository add --all

        @(Get-RejectedTextCharacter -RepositoryRoot $repository).Name | Should -Contain 'emoji'
    }

    It 'skips a binary file whose NUL byte comes late' {
        $repository = New-CharacterScanRepository -Name 'binary-late' -Files @{ 'sample.bin' = 'placeholder' }
        $bytes = [System.Array]::CreateInstance([byte], 9000)
        for ($index = 0; $index -lt $bytes.Length; $index++) { $bytes[$index] = 0x61 }
        $bytes[8999] = 0x00
        [System.IO.File]::WriteAllBytes((Join-Path -Path $repository -ChildPath 'sample.bin'), $bytes)
        & git -C $repository add --all

        @(Get-RejectedTextCharacter -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }

    It 'skips a binary file' {
        $repository = New-CharacterScanRepository -Name 'binary' -Files @{ 'sample.bin' = 'placeholder' }
        [System.IO.File]::WriteAllBytes((Join-Path -Path $repository -ChildPath 'sample.bin'), [byte[]](0x89, 0x50, 0x4E, 0x47, 0x00, 0x1F, 0x60, 0x00))
        & git -C $repository add --all

        @(Get-RejectedTextCharacter -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }

    It 'ignores a file that is not tracked' {
        $repository = New-CharacterScanRepository -Name 'untracked' -Files @{ 'README.md' = "text`n" }
        $utf8 = New-Object System.Text.UTF8Encoding -ArgumentList $false, $false
        [System.IO.File]::WriteAllText((Join-Path -Path $repository -ChildPath 'scratch.ps1'), "a $([char]::ConvertFromUtf32(0x1F600)) b`n", $utf8)

        @(Get-RejectedTextCharacter -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }

    It 'honors the exclude list in .emoji-allow.toml' {
        $repository = New-CharacterScanRepository -Name 'excluded' -Files @{
            '.emoji-allow.toml' = "exclude = [`n    'vendor/*',`n]`n"
            'vendor/lib.ps1'     = "a $([char]::ConvertFromUtf32(0x1F600)) b`n"
            'app.ps1'            = "a $([char]::ConvertFromUtf32(0x1F600)) b`n"
        }

        $finding = @(Get-RejectedTextCharacter -RepositoryRoot $repository)

        $finding.Path | Should -Not -Contain 'vendor/lib.ps1'
        $finding.Path | Should -Contain 'app.ps1'
    }

    It 'accepts an empty exclude list' {
        $repository = New-CharacterScanRepository -Name 'empty-allow' -Files @{
            '.emoji-allow.toml' = "exclude = []`n"
            'app.ps1'            = "plain`n"
        }

        @(Get-RejectedTextCharacter -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }

    It 'accepts a trailing comma and a comment after the array' {
        $repository = New-CharacterScanRepository -Name 'trailing-comma' -Files @{
            '.emoji-allow.toml' = "exclude = [`n    'vendor/*',`n]`n# done`n"
            'vendor/lib.ps1'     = "a $([char]::ConvertFromUtf32(0x1F600)) b`n"
        }

        @(Get-RejectedTextCharacter -RepositoryRoot $repository) | Should -BeNullOrEmpty
    }

    It 'fails loudly on <Name>' -ForEach @(
        @{ Name = 'a missing closing bracket'; Text = "exclude = [ `n    'vendor/*'`n" }
        @{ Name = 'an unquoted entry'; Text = "exclude = [ vendor/* ]`n" }
        @{ Name = 'a missing comma'; Text = "exclude = [ 'a' 'b' ]`n" }
        @{ Name = 'a mismatched quote'; Text = "exclude = [ 'a ]`n" }
        @{ Name = 'content after the array'; Text = "exclude = [ 'a' ]`nextra = 1`n" }
        @{ Name = 'a second exclude key'; Text = "exclude = [ 'a' ]`nexclude = [ 'b' ]`n" }
    ) {
        $repository = New-CharacterScanRepository -Name ('bad-allow-' + [guid]::NewGuid()) -Files @{
            '.emoji-allow.toml' = $Text
        }

        { Get-RejectedTextCharacter -RepositoryRoot $repository } | Should -Throw
    }

    It 'fails loudly when a tracked file does not resolve' {
        $repository = New-CharacterScanRepository -Name 'vanished' -Files @{ 'sample.ps1' = "plain`n" }
        Remove-Item -LiteralPath (Join-Path -Path $repository -ChildPath 'sample.ps1') -Force

        { Get-RejectedTextCharacter -RepositoryRoot $repository } | Should -Throw '*does not resolve*'
    }
}
