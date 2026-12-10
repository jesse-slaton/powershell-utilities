#Requires -Version 5.1
# Encoding check for tracked PowerShell files. Reads raw bytes only and never loads or runs a script.
# UTF-16 files are invisible to byte-based secret scanners (gitleaks and similar), so no tracked
# .ps1, .psm1 or .psd1 may be UTF-16. Every such file must be valid UTF-8 (with a BOM when Windows
# PowerShell 5.1 has to read non-ASCII text, which the test enforces) and hold no control character other than tab, LF, FF
# and CR. That rejects UTF-16 with or without a BOM: ASCII text in UTF-16 has NUL bytes, and other
# BOM-less UTF-16 is either invalid UTF-8 or holds control bytes (U+0101 is the bytes 01 01).
# Issue #108.

BeforeAll {
    $script:repoRoot = Split-Path -Parent $PSScriptRoot
    # The per-file decision lives in Get-PowerShellEncodingProblem, unit-tested in TestHelpers.Tests.ps1.
    Import-Module (Join-Path $PSScriptRoot 'TestHelpers.psm1') -Force

    # No silent skip: without git there is no tracked-file list, so the check cannot run.
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        throw 'git is not on PATH. Tests/Encoding.Tests.ps1 needs git ls-files to list tracked PowerShell files.'
    }

    # -z stops git quoting or escaping names with spaces or non-ASCII characters. Windows
    # PowerShell 5.1 still decodes native output with the console code page, so a non-ASCII name
    # can arrive garbled; ReadAllBytes then throws, which fails the test loudly rather than
    # skipping the file. :(icase) also matches upper-case extensions such as .PS1.
    $raw = & git -C $script:repoRoot ls-files -z -- ':(icase)*.ps1' ':(icase)*.psm1' ':(icase)*.psd1'
    if ($LASTEXITCODE -ne 0) {
        throw "git ls-files failed with exit code $LASTEXITCODE in '$($script:repoRoot)'."
    }
    $script:trackedFiles = @(($raw -join '') -split "`0" | Where-Object { $_ })
}

Describe 'Tracked PowerShell files are UTF-8, not UTF-16' {
    It 'finds tracked PowerShell files to check' {
        $script:trackedFiles.Count | Should -BeGreaterThan 0 -Because 'git ls-files returned no .ps1, .psm1 or .psd1 files, so the encoding check checked nothing'
    }

    It 'has only valid UTF-8 text, with no UTF-16 byte order mark or control byte, in any tracked .ps1, .psm1 or .psd1' {
        $offenders = foreach ($relativePath in $script:trackedFiles) {
            $bytes = [System.IO.File]::ReadAllBytes((Join-Path $script:repoRoot $relativePath))
            $reason = Get-PowerShellEncodingProblem -Bytes $bytes
            if ($reason) { "$relativePath ($reason)" }
        }

        $message = 'these files must be re-saved as UTF-8 with BOM, keeping their line endings (secret scanners cannot read UTF-16, and Windows PowerShell 5.1 misreads BOM-less non-ASCII UTF-8): ' + (@($offenders) -join '; ')
        @($offenders) | Should -BeNullOrEmpty -Because $message
    }
}

Describe 'Line endings are enforced by Git attributes' {
    BeforeAll {
        # The effective attribute, not the file text: git resolves the pattern that applies to the
        # path, so a rule moved or reordered in .gitattributes still has to produce the same answer.
        function Get-GitAttribute {
            param(
                [Parameter(Mandatory)]
                [string] $Path,

                [Parameter(Mandatory)]
                [string] $Attribute
            )

            $output = & git -C $script:repoRoot check-attr -z $Attribute -- $Path
            if ($LASTEXITCODE -ne 0) {
                throw "git check-attr failed with exit code $LASTEXITCODE for '$Path'."
            }
            ($output -join "`n") -split "`0" | Select-Object -Index 2
        }
    }

    It 'stores and checks out <Path> with <Attribute> <Value>' -ForEach @(
        @{ Path = 'Scripts/Network/GetLocation.ps1'; Attribute = 'eol'; Value = 'lf' }
        @{ Path = 'Scripts/Network/GetLocation.ps1'; Attribute = 'text'; Value = 'set' }
        @{ Path = 'Tests/Encoding.Tests.ps1'; Attribute = 'eol'; Value = 'lf' }
        @{ Path = 'Modules/ChromeProfile/ChromeProfile.psm1'; Attribute = 'eol'; Value = 'lf' }
        @{ Path = 'Modules/StorageHealth/StorageHealth.psd1'; Attribute = 'eol'; Value = 'lf' }
        @{ Path = 'README.md'; Attribute = 'text'; Value = 'auto' }
    ) {
        Get-GitAttribute -Path $Path -Attribute $Attribute | Should -Be $Value
    }

    It 'stores a .reg export as UTF-8 while the working tree keeps UTF-16LE' {
        # No .reg file is tracked yet; check-attr resolves the pattern for a path that would match.
        Get-GitAttribute -Path 'Export.reg' -Attribute 'working-tree-encoding' | Should -Be 'UTF-16LE-BOM'
        Get-GitAttribute -Path 'Export.reg' -Attribute 'eol' | Should -Be 'crlf'
    }
}
