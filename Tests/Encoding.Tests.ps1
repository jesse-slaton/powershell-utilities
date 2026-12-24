#Requires -Version 7.0
# Encoding checks for tracked files. Reads raw bytes only and never loads or runs a script.
# Two rules, the same two the Gitleaks workflow (.github/workflows/gitleaks.yml) enforces:
#   1. No tracked file of any type may start with a UTF-16 byte order mark (FF FE or FE FF).
#      Files whose working-tree-encoding attribute is set are skipped because Git converts them
#      between the working tree and the repository (a .reg export is stored as UTF-8 and checked
#      out as UTF-16LE-BOM).
#   2. Every tracked .ps1, .psm1 and .psd1 must be valid UTF-8, never UTF-16 (UTF-16 files are
#      invisible to byte-based secret scanners such as gitleaks), with no control character other
#      than tab, LF, FF and CR. A UTF-8 BOM is allowed but not required. The control-character and
#      decode checks reject UTF-16 with or without a BOM: ASCII text in UTF-16 has NUL bytes, and
#      other BOM-less UTF-16 is either invalid UTF-8 or holds control bytes (U+0101 is the bytes
#      01 01). Issue #108; the BOM requirement went with Windows PowerShell 5.1 (#145).
# This test is the fast local check. The workflow enforces both rules on every commit of a pull
# request or push, reading the stored blobs from the base checkout, so re-encoding a file in a
# later commit does not clear it.

BeforeAll {
    $script:RepoRoot = Split-Path -Parent $PSScriptRoot
    # The per-file decisions live in Get-PowerShellEncodingProblem and Get-Utf16ByteOrderMark,
    # unit-tested in TestHelpers.Tests.ps1.
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force

    # No silent skip: without git there is no tracked-file list, so the check cannot run.
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        throw 'git is not on PATH. Tests/Encoding.Tests.ps1 needs git ls-files to list tracked files.'
    }

    # Runs git and returns its NUL-delimited output split into fields. The output is read from the
    # process stream as UTF-8, never through & git: PowerShell splits native output on newlines and
    # decodes it with the console code page, which would drop a newline or mangle a non-ASCII byte
    # in a tracked path. -InputRecord, when given, goes to git's stdin NUL-delimited.
    function Invoke-GitNulField {
        param(
            [Parameter(Mandatory)]
            [string] $RepositoryRoot,

            [Parameter(Mandatory)]
            [string[]] $Argument,

            [AllowEmptyCollection()]
            [string[]] $InputRecord
        )

        $utf8 = [System.Text.UTF8Encoding]::new($false)
        $startInfo = [System.Diagnostics.ProcessStartInfo]::new()
        $startInfo.FileName = 'git'
        $startInfo.WorkingDirectory = $RepositoryRoot
        $startInfo.RedirectStandardInput = $PSBoundParameters.ContainsKey('InputRecord')
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true
        $startInfo.StandardOutputEncoding = $utf8
        $startInfo.StandardErrorEncoding = $utf8
        $startInfo.UseShellExecute = $false
        foreach ($item in $Argument) { $startInfo.ArgumentList.Add($item) }

        $process = [System.Diagnostics.Process]::Start($startInfo)
        try {
            $outputTask = $process.StandardOutput.ReadToEndAsync()
            $errorTask = $process.StandardError.ReadToEndAsync()
            if ($startInfo.RedirectStandardInput) {
                $inputBytes = $utf8.GetBytes((@($InputRecord) -join "`0") + "`0")
                $process.StandardInput.BaseStream.Write($inputBytes, 0, $inputBytes.Length)
                $process.StandardInput.BaseStream.Flush()
                $process.StandardInput.Close()
            }
            $process.WaitForExit()
            $outputText = $outputTask.GetAwaiter().GetResult()
            $errorText = $errorTask.GetAwaiter().GetResult()
            if ($process.ExitCode -ne 0) {
                throw "git $($Argument -join ' ') failed with exit code $($process.ExitCode) in '$RepositoryRoot': $errorText"
            }
        } finally {
            $process.Dispose()
        }
        $outputText -split "`0"
    }

    # -z stops git quoting or escaping names with spaces or non-ASCII characters. :(icase) also
    # matches upper-case extensions such as .PS1.
    $script:TrackedFiles = @(Invoke-GitNulField -RepositoryRoot $script:RepoRoot -Argument @(
            'ls-files', '-z', '--', ':(icase)*.ps1', ':(icase)*.psm1', ':(icase)*.psd1'
        ) | Where-Object { $_ })

    function Get-TrackedEntry {
        param(
            [Parameter(Mandatory)]
            [string] $RepositoryRoot
        )

        foreach ($record in (Invoke-GitNulField -RepositoryRoot $RepositoryRoot -Argument @('ls-files', '-s', '-z') | Where-Object { $_ })) {
            $separator = $record.IndexOf("`t")
            if ($separator -lt 0) {
                throw "unexpected git ls-files -s record in '$RepositoryRoot': '$record'."
            }
            $fields = $record.Substring(0, $separator) -split ' '
            [pscustomobject]@{
                Mode  = $fields[0]
                Sha   = $fields[1]
                Stage = $fields[2]
                Path  = $record.Substring($separator + 1)
            }
        }
    }

    function Get-WorkingTreeEncoding {
        param(
            [Parameter(Mandatory)]
            [string] $RepositoryRoot,

            [Parameter(Mandatory)]
            [AllowEmptyCollection()]
            [string[]] $Path
        )

        $values = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::Ordinal)
        if ($Path.Count -eq 0) { return $values }

        # One git check-attr call for every path, with the paths NUL-delimited on stdin so names
        # with spaces, newlines or leading dashes need no quoting and no command-line limit.
        $fields = @(Invoke-GitNulField -RepositoryRoot $RepositoryRoot -Argument @('check-attr', '-z', '--stdin', 'working-tree-encoding') -InputRecord $Path)
        for ($index = 0; $index + 2 -lt $fields.Count; $index += 3) {
            $values[$fields[$index]] = $fields[$index + 2]
        }
        $values
    }

    function Get-Utf16BomOffender {
        param(
            [Parameter(Mandatory)]
            [string] $RepositoryRoot,

            [Parameter(Mandatory)]
            [AllowEmptyCollection()]
            [object[]] $Entry
        )

        $encoding = Get-WorkingTreeEncoding -RepositoryRoot $RepositoryRoot -Path @($Entry | ForEach-Object { $_.Path })
        foreach ($item in $Entry) {
            $relativePath = $item.Path
            # A tracked symlink's stored blob is its target path, not the bytes of the target file.
            if ($item.Mode -eq '120000') { continue }
            # A submodule (gitlink) is a commit pointer whose path is a directory; the workflow
            # skips it too.
            if ($item.Mode -eq '160000') { continue }
            # Git transforms working-tree-encoding files on checkout, so the working-tree bytes
            # intentionally differ from the stored blob the workflow scans (a .reg export).
            $encodingValue = $encoding[$relativePath]
            if ($encodingValue -and $encodingValue -ne 'unspecified' -and $encodingValue -ne 'unset') { continue }

            $fullPath = Join-Path -Path $RepositoryRoot -ChildPath $relativePath
            if (-not [System.IO.File]::Exists($fullPath)) {
                "$relativePath (tracked file is missing from the working tree)"
                continue
            }
            if ([System.IO.FileInfo]::new($fullPath).LinkTarget) {
                "$relativePath (tracked file is a symbolic link in the working tree)"
                continue
            }

            # Two bytes per file through a FileStream: ReadAllBytes over every file is slow.
            $head = [byte[]]::new(2)
            $read = 0
            $stream = [System.IO.File]::Open($fullPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
            try {
                while ($read -lt 2) {
                    $readCount = $stream.Read($head, $read, 2 - $read)
                    if ($readCount -le 0) { break }
                    $read += $readCount
                }
            } finally {
                $stream.Dispose()
            }
            $bytes = [byte[]]::new($read)
            [System.Array]::Copy($head, $bytes, $read)
            $kind = Get-Utf16ByteOrderMark -Bytes $bytes
            if ($kind) { "$relativePath ($kind byte order mark)" }
        }
    }

    $script:TrackedEntries = @(Get-TrackedEntry -RepositoryRoot $script:RepoRoot)
}

Describe 'Tracked PowerShell files are UTF-8, not UTF-16' {
    It 'finds tracked PowerShell files to check' {
        $script:TrackedFiles.Count | Should -BeGreaterThan 0 -Because 'git ls-files returned no .ps1, .psm1 or .psd1 files, so the encoding check checked nothing'
    }

    It 'has only valid UTF-8 text, with no UTF-16 byte order mark or control byte, in any tracked .ps1, .psm1 or .psd1' {
        $offenders = foreach ($relativePath in $script:TrackedFiles) {
            $bytes = [System.IO.File]::ReadAllBytes((Join-Path -Path $script:RepoRoot -ChildPath $relativePath))
            $reason = Get-PowerShellEncodingProblem -Bytes $bytes
            if ($reason) { "$relativePath ($reason)" }
        }

        $message = 'these files must be re-saved as UTF-8, keeping their line endings (secret scanners cannot read UTF-16): ' + (@($offenders) -join '; ')
        @($offenders) | Should -BeNullOrEmpty -Because $message
    }
}

Describe 'No tracked file starts with a UTF-16 byte order mark' {
    It 'finds tracked files to check' {
        $script:TrackedEntries.Count | Should -BeGreaterThan 0 -Because 'git ls-files returned no files, so the byte order mark check checked nothing'
    }

    It 'has no UTF-16 byte order mark at the start of any tracked working-tree file' {
        $offenders = @(Get-Utf16BomOffender -RepositoryRoot $script:RepoRoot -Entry $script:TrackedEntries)
        $message = 'these tracked files must be re-saved as UTF-8 (secret scanners cannot read UTF-16 in any file type), or restored if missing from the working tree: ' + ($offenders -join '; ')
        $offenders | Should -BeNullOrEmpty -Because $message
    }
}

Describe 'The UTF-16 byte order mark check in a disposable repository' {
    BeforeEach {
        $script:ScratchRepository = Join-Path -Path $TestDrive -ChildPath ("bom-" + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:ScratchRepository
        & git -C $script:ScratchRepository init --quiet
        if ($LASTEXITCODE -ne 0) { throw 'git init failed for the disposable repository.' }
        [System.IO.File]::WriteAllText(
            (Join-Path -Path $script:ScratchRepository -ChildPath '.gitattributes'),
            "* text=auto`n*.reg working-tree-encoding=UTF-16LE-BOM eol=crlf`n",
            [System.Text.UTF8Encoding]::new($false)
        )
    }

    It 'skips a .reg file stored as UTF-8 but checked out as UTF-16LE-BOM' {
        $regPath = Join-Path -Path $script:ScratchRepository -ChildPath 'Export.reg'
        [System.IO.File]::WriteAllBytes($regPath, [byte[]](0xFF, 0xFE, 0x57, 0x00, 0x69, 0x00))
        & git -C $script:ScratchRepository add --all
        if ($LASTEXITCODE -ne 0) { throw 'git add failed for the disposable repository.' }

        Get-Utf16ByteOrderMark -Bytes ([System.IO.File]::ReadAllBytes($regPath)) | Should -Be 'UTF-16LE'
        $entries = @(Get-TrackedEntry -RepositoryRoot $script:ScratchRepository)
        @(Get-Utf16BomOffender -RepositoryRoot $script:ScratchRepository -Entry $entries) | Should -BeNullOrEmpty
    }

    It 'reports a tracked file that starts with a UTF-16 byte order mark' {
        $txtPath = Join-Path -Path $script:ScratchRepository -ChildPath 'notes.txt'
        [System.IO.File]::WriteAllBytes($txtPath, [byte[]](0xFF, 0xFE, 0x41, 0x00))
        & git -C $script:ScratchRepository add --all
        if ($LASTEXITCODE -ne 0) { throw 'git add failed for the disposable repository.' }

        $entries = @(Get-TrackedEntry -RepositoryRoot $script:ScratchRepository)
        $offenders = @(Get-Utf16BomOffender -RepositoryRoot $script:ScratchRepository -Entry $entries)
        $offenders | Should -Be @('notes.txt (UTF-16LE byte order mark)')
    }

    It 'skips a tracked symlink instead of following it' {
        $blob = 'target.txt' | & git -C $script:ScratchRepository hash-object -w --stdin
        if ($LASTEXITCODE -ne 0) { throw 'git hash-object failed for the disposable repository.' }
        & git -C $script:ScratchRepository update-index --add --cacheinfo 120000 $blob 'link.txt'
        if ($LASTEXITCODE -ne 0) { throw 'git update-index failed for the disposable repository.' }
        # A regular file with UTF-16 bytes at the symlink's path stands in for the link target so
        # the test runs on hosts where creating symlinks needs extra privileges.
        [System.IO.File]::WriteAllBytes((Join-Path -Path $script:ScratchRepository -ChildPath 'link.txt'), [byte[]](0xFF, 0xFE, 0x41, 0x00))

        $entries = @(Get-TrackedEntry -RepositoryRoot $script:ScratchRepository)
        @(Get-Utf16BomOffender -RepositoryRoot $script:ScratchRepository -Entry $entries) | Should -BeNullOrEmpty
    }

    It 'skips a submodule entry instead of reporting its directory as a missing file' {
        # A gitlink needs no object in this repository, so any commit id serves.
        & git -C $script:ScratchRepository update-index --add --cacheinfo 160000 ('1' * 40) 'vendor/lib'
        if ($LASTEXITCODE -ne 0) { throw 'git update-index failed for the disposable repository.' }
        $null = New-Item -ItemType Directory -Path (Join-Path -Path $script:ScratchRepository -ChildPath 'vendor/lib')

        $entries = @(Get-TrackedEntry -RepositoryRoot $script:ScratchRepository)
        $entries.Mode | Should -Contain '160000'
        @(Get-Utf16BomOffender -RepositoryRoot $script:ScratchRepository -Entry $entries) | Should -BeNullOrEmpty
    }

    It 'keeps a newline inside a tracked path' {
        $blob = 'text' | & git -C $script:ScratchRepository hash-object -w --stdin
        if ($LASTEXITCODE -ne 0) { throw 'git hash-object failed for the disposable repository.' }
        # Index entry only: Windows cannot create a file with a newline in its name, and Git for
        # Windows refuses such a path unless core.protectNTFS is off.
        & git -C $script:ScratchRepository -c core.protectNTFS=false update-index --add --cacheinfo 100644 $blob "notes`nutf16.txt"
        if ($LASTEXITCODE -ne 0) { throw 'git update-index failed for the disposable repository.' }

        $entries = @(Get-TrackedEntry -RepositoryRoot $script:ScratchRepository)
        $entries.Path | Should -Contain "notes`nutf16.txt"
        $offenders = @(Get-Utf16BomOffender -RepositoryRoot $script:ScratchRepository -Entry $entries)
        $offenders | Should -Be @("notes`nutf16.txt (tracked file is missing from the working tree)")
    }

    It 'reports a missing tracked file with a clear message' {
        $missingPath = Join-Path -Path $script:ScratchRepository -ChildPath 'missing.txt'
        [System.IO.File]::WriteAllText($missingPath, "text`n", [System.Text.UTF8Encoding]::new($false))
        & git -C $script:ScratchRepository add --all
        if ($LASTEXITCODE -ne 0) { throw 'git add failed for the disposable repository.' }
        Remove-Item -LiteralPath $missingPath

        $entries = @(Get-TrackedEntry -RepositoryRoot $script:ScratchRepository)
        $offenders = @(Get-Utf16BomOffender -RepositoryRoot $script:ScratchRepository -Entry $entries)
        $offenders | Should -Be @('missing.txt (tracked file is missing from the working tree)')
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

            $output = & git -C $script:RepoRoot check-attr -z $Attribute -- $Path
            if ($LASTEXITCODE -ne 0) {
                throw "git check-attr failed with exit code $LASTEXITCODE for '$Path'."
            }
            ($output -join "`n") -split "`0" | Select-Object -Index 2
        }
    }

    It 'stores and checks out <Path> with <Attribute> <Value>' -ForEach @(
        @{ Path = 'Scripts/Network/Get-DeviceLocationReport.ps1'; Attribute = 'eol'; Value = 'lf' }
        @{ Path = 'Scripts/Network/Get-DeviceLocationReport.ps1'; Attribute = 'text'; Value = 'set' }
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
