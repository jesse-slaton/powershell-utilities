#Requires -Version 5.1

<#
.SYNOPSIS
    Reports violations of the layout half of STANDARDS.md.

.DESCRIPTION
    Checks every tracked PowerShell file against the layout rules (STANDARDS.md rules 2,
    10 and 12):

    - PSAvoidTrailingWhitespace, PSUseConsistentIndentation, PSUseConsistentWhitespace,
      PSPlaceOpenBrace, PSPlaceCloseBrace and PSUseApprovedVerbs, run through the pinned
      PSScriptAnalyzer with PSScriptAnalyzerSettings.psd1;
    - a run of more than one blank line, which no stock analyzer rule covers;
    - a CRLF line ending, and a missing final newline.

    Tests/Fixtures/ is exempt: a fixture exists to be flagged.

    Violations already present in Tests/StandardsBaseline.psd1 are reported as known, and the
    script fails on a violation the baseline does not list and on a listed entry that no
    longer occurs, so the baseline can only shrink.

    The Pester suite (Tests/Standards.Tests.ps1) and the CI analyzer job both call this script,
    so there is one implementation of the standard.

.PARAMETER Path
    Repository root. Defaults to the parent directory of this script.

.PARAMETER Known
    Report the known (baselined) violations too. Off by default: they are expected.

.EXAMPLE
    ./Tests/Test-PowerShellStandards.ps1

    Exits 1 when the tree violates the standard, listing the violations that are not in the
    baseline.

.OUTPUTS
    PSCustomObject per violation, with the path, rule name, line and message. The exit code is
    1 when any violation is not in the baseline, and 0 otherwise.

.NOTES
    Added by #152. Part of #151.
#>
[CmdletBinding()]
param(
    [string] $Path = (Split-Path -Parent $PSScriptRoot),

    [switch] $Known
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'

$script:LayoutRules = @(
    'PSAvoidTrailingWhitespace'
    'PSUseConsistentIndentation'
    'PSUseConsistentWhitespace'
    'PSPlaceOpenBrace'
    'PSPlaceCloseBrace'
    'PSUseApprovedVerbs'
)

function Get-TrackedPowerShellFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $RepositoryRoot
    )

    # :(icase) so a file saved as Foo.PS1 is tracked too; a plain *.ps1 pathspec is case-sensitive
    # and would let such a file bypass every check. Tests/Encoding.Tests.ps1 uses the same form.
    $lines = & git -C $RepositoryRoot ls-files -z ':(icase)*.ps1' ':(icase)*.psm1' ':(icase)*.psd1'
    if ($LASTEXITCODE -ne 0) {
        throw "git ls-files failed in $RepositoryRoot"
    }

    # Fixtures are included: rule 12 (line endings, final newline) applies to them, and the
    # callers exempt them from the rules they exist to violate.
    $lines -split "`0" |
        Where-Object { $_ } |
        ForEach-Object { $_ -replace '/', [System.IO.Path]::DirectorySeparatorChar }
}

function Get-LayoutViolation {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $RepositoryRoot
    )

    # The gate's results must match CI, which installs 1.23.0. Re-importing that module after
    # another version is loaded fails on duplicate assembly and type data, so refuse instead of
    # silently analyzing with a different version: run the gate in a fresh process.
    $loaded = Get-Module -Name PSScriptAnalyzer
    if (-not $loaded) {
        Import-Module PSScriptAnalyzer -RequiredVersion 1.23.0 -ErrorAction Stop
    } elseif ($loaded.Version -ne [version]'1.23.0') {
        throw ("PSScriptAnalyzer {0} is already loaded; the gate pins 1.23.0. " +
            'Run Tests/Test-PowerShellStandards.ps1 in a fresh process.') -f $loaded.Version
    }

    $settings = Join-Path $RepositoryRoot 'PSScriptAnalyzerSettings.psd1'

    # The analyzer walks the directory, so filter its findings to the tracked files: an untracked
    # scratch script must not fail the gate, and a tracked one must not escape it.
    $tracked = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($relative in Get-TrackedPowerShellFile -RepositoryRoot $RepositoryRoot) {
        $null = $tracked.Add(($relative -replace '\\', '/'))
    }

    $analyzer = @(Invoke-ScriptAnalyzer -Path $RepositoryRoot -Recurse -Settings $settings -IncludeRule $script:LayoutRules)
    foreach ($finding in $analyzer) {
        $relative = $finding.ScriptPath.Substring($RepositoryRoot.Length).TrimStart('\', '/') -replace '\\', '/'
        if (-not $tracked.Contains($relative)) {
            continue
        }
        if ($relative -like 'Tests/Fixtures/*') {
            continue
        }
        [pscustomobject]@{
            Path    = $relative -replace '\\', '/'
            Line    = $finding.Line
            Rule    = $finding.RuleName
            Message = $finding.Message
        }
    }

    Get-WhitespaceViolation -RepositoryRoot $RepositoryRoot
}

function Get-WhitespaceViolation {
    <#
    .SYNOPSIS
        Reports the layout violations no stock analyzer rule covers: a CR line ending, a
        missing final newline, and a run of more than one blank line.

    .DESCRIPTION
        A run of blank lines is a rule 10 violation, so Tests/Fixtures/ is exempt from it, since
        a fixture exists to be flagged. The line-ending and final-newline checks are rule 12,
        which STANDARDS.md applies to fixtures too, so those run on every tracked file.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $RepositoryRoot
    )

    foreach ($relative in Get-TrackedPowerShellFile -RepositoryRoot $RepositoryRoot) {
        $full = Join-Path $RepositoryRoot $relative
        $bytes = [System.IO.File]::ReadAllBytes($full)
        $text = [System.Text.Encoding]::UTF8.GetString($bytes)
        # Compare the character, not with StartsWith([char]0xFEFF): on Windows PowerShell 5.1
        # that overload compares culture-sensitively, U+FEFF is ignorable, and every string
        # "starts with" it, which silently dropped the first character of every file.
        if ($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) {
            $text = $text.Substring(1)
        }

        $normalized = $relative -replace '\\', '/'

        if ($text.Contains([char]13)) {
            [pscustomobject]@{
                Path    = $normalized
                Line    = 0
                Rule    = 'LineEnding'
                Message = 'CR line ending; PowerShell files are stored with LF only'
            }
        }
        if (-not $text.EndsWith("`n")) {
            [pscustomobject]@{
                Path    = $normalized
                Line    = 0
                Rule    = 'FinalNewline'
                Message = 'no final newline'
            }
        }

        if ($normalized -like 'Tests/Fixtures/*') {
            # Rule 12 only for fixtures; rule 10 is what they exist to violate.
            continue
        }

        # A file that ends with a newline splits into a trailing empty field; that field is the
        # terminator, not a blank line, and counting it would reject a permitted single blank
        # line before EOF.
        $line = @($text -split "`n")
        if ($line.Count -gt 1 -and $line[-1] -eq '') {
            $line = @($line[0..($line.Count - 2)])
        }

        # Here-string lines are string content, not layout, so they are excluded from the
        # blank-line check. The parser decides where a here-string starts and ends: a line
        # pattern cannot tell a comment that ends in @' from a real opener, or a content line
        # that looks like a closing delimiter from the real one.
        $tokens = $null
        $parseErrors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$tokens, [ref]$parseErrors)
        $stringLine = [System.Collections.Generic.HashSet[int]]::new()
        foreach ($token in $tokens) {
            if ($token.Kind.ToString() -notin 'HereStringLiteral', 'HereStringExpandable') {
                continue
            }
            if ($token.Text -notmatch '^@("|'')') {
                continue
            }
            # Windows PowerShell 5.1 starts a here-string at an @-quote at the end of a comment
            # line, which PowerShell 7 does not. A comment line cannot open one, so skip a token
            # whose opener line is a comment; a real opener may follow an assignment.
            if ($token.Extent.StartLineNumber -gt $line.Count) {
                continue
            }
            $openLine = $line[$token.Extent.StartLineNumber - 1]
            if ($openLine.TrimStart().StartsWith('#')) {
                continue
            }
            for ($lineNo = $token.Extent.StartLineNumber; $lineNo -le $token.Extent.EndLineNumber; $lineNo++) {
                $null = $stringLine.Add($lineNo)
            }
        }

        $lineNumber = 0
        $blankRun = 0
        foreach ($current in $line) {
            $lineNumber++
            if ($stringLine.Contains($lineNumber)) {
                continue
            }
            if ([string]::IsNullOrWhiteSpace($current)) {
                $blankRun++
                if ($blankRun -eq 2) {
                    [pscustomobject]@{
                        Path    = $normalized
                        Line    = $lineNumber
                        Rule    = 'BlankLineRun'
                        Message = 'more than one consecutive blank line'
                    }
                }
            } else {
                $blankRun = 0
            }
        }
    }
}

function Get-StandardsBaseline {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $RepositoryRoot
    )

    $file = Join-Path $RepositoryRoot 'Tests/StandardsBaseline.psd1'
    if (-not (Test-Path -LiteralPath $file)) {
        throw "Baseline not found: $file"
    }

    Import-PowerShellDataFile -LiteralPath $file
}

$repositoryRoot = (Resolve-Path -LiteralPath $Path).ProviderPath.TrimEnd('\', '/')

if ($MyInvocation.InvocationName -ne '.') {
    $violation = @(Get-LayoutViolation -RepositoryRoot $repositoryRoot)
    $baseline = Get-StandardsBaseline -RepositoryRoot $repositoryRoot

    # The baseline records how many times a file and rule pair occurs, not only that it occurs:
    # a second violation of the same rule in the same file is a new violation, and it must fail.
    $actual = @{}
    foreach ($finding in $violation) {
        $key = '{0}|{1}' -f $finding.Path, $finding.Rule
        if (-not $actual.ContainsKey($key)) { $actual[$key] = 0 }
        $actual[$key]++
    }

    $allowed = @{}
    foreach ($file in $baseline.Keys) {
        foreach ($rule in $baseline[$file].Keys) {
            $allowed['{0}|{1}' -f $file, $rule] = [int]$baseline[$file][$rule]
        }
    }

    $knownFinding = @()
    $unknown = @()
    foreach ($key in $actual.Keys) {
        $limit = if ($allowed.ContainsKey($key)) { $allowed[$key] } else { 0 }
        $seen = $actual[$key]
        $matching = @($violation | Where-Object { '{0}|{1}' -f $_.Path, $_.Rule -eq $key })
        if ($seen -le $limit) {
            $knownFinding += $matching
        } else {
            if ($limit -gt 0) {
                $knownFinding += $matching[0..($limit - 1)]
            }
            $unknown += $matching[$limit..($seen - 1)]
        }
    }

    $stale = foreach ($key in $allowed.Keys) {
        $seen = if ($actual.ContainsKey($key)) { $actual[$key] } else { 0 }
        if ($seen -lt $allowed[$key]) {
            '{0} (baseline {1}, found {2})' -f ($key -replace '\|', ' '), $allowed[$key], $seen
        }
    }

    if ($Known) {
        $knownFinding | ForEach-Object { '{0}:{1} {2}: {3}' -f $_.Path, $_.Line, $_.Rule, $_.Message }
    }

    if ($unknown.Count -gt 0) {
        $unknown | ForEach-Object { 'VIOLATION {0}:{1} {2}: {3}' -f $_.Path, $_.Line, $_.Rule, $_.Message }
        Write-Error ("$($unknown.Count) violation(s) beyond Tests/StandardsBaseline.psd1. " +
            'Fix them, or raise the count for that file and rule with a reason in the pull request.')
        exit 1
    }

    if (@($stale).Count -gt 0) {
        @($stale) | ForEach-Object { "STALE $_" }
        Write-Error ('Tests/StandardsBaseline.psd1 records more occurrences than the tree has. ' +
            'Lower or remove those entries: the baseline only shrinks.')
        exit 1
    }

    $checked = @(Get-TrackedPowerShellFile -RepositoryRoot $repositoryRoot).Count
    "Standards: {0} file(s) checked, {1} known violation(s), 0 new." -f $checked, $knownFinding.Count
    exit 0
}
