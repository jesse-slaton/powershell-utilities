#Requires -Version 7.0

<#
.SYNOPSIS
    Reports violations of the layout half of STANDARDS.md.

.DESCRIPTION
    Checks every tracked PowerShell file against the rules in STANDARDS.md (2, 3, 4, 5, 6, 7, 8,
    9, 10, 11, 12 and 13):

    - PSAvoidTrailingWhitespace, PSUseConsistentIndentation, PSUseConsistentWhitespace,
      PSPlaceOpenBrace, PSPlaceCloseBrace and PSUseApprovedVerbs, run through the pinned
      PSScriptAnalyzer with PSScriptAnalyzerSettings.psd1;
    - a run of more than one blank line, which no stock analyzer rule covers;
    - a CRLF line ending, and a missing final newline;
    - the output, alias, error, ShouldProcess, header, legacy API, module management, branching,
      file-name, strict-mode and casing rules no stock analyzer rule covers;
    - comment-based help graded below Complete, using Measure-HelpCoverage.ps1, which is the one
      implementation of the help standard.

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

$script:AnalyzerRules = @(
    # Layout (rules 2 and 10, #152).
    'PSAvoidTrailingWhitespace'
    'PSUseConsistentIndentation'
    'PSUseConsistentWhitespace'
    'PSPlaceOpenBrace'
    'PSPlaceCloseBrace'
    'PSUseApprovedVerbs'
    # Output, aliases, errors and ShouldProcess (rules 3, 6, 7 and 8, #153).
    'PSAvoidUsingWriteHost'
    'PSAvoidUsingCmdletAliases'
    'PSAvoidUsingPositionalParameters'
    'PSAvoidUsingEmptyCatchBlock'
    'PSUseShouldProcessForStateChangingFunctions'
    # Legacy APIs (rule 4, #154).
    'PSAvoidUsingInvokeExpression'
    # Casing (rule 11, #155).
    'PSUseCorrectCasing'
)

# Rules that apply outside Tests/ only (STANDARDS.md, "Analyzer rules", #396): a mock needs the
# parameter names of the real command, and a test shares variables between its blocks.
$script:AnalyzerRulesOutsideTests = @(
    'PSUseDeclaredVarsMoreThanAssignments'
    'PSAvoidAssignmentToAutomaticVariable'
    'PSShouldProcess'
    'PSUseSingularNouns'
    'PSAvoidUsingComputerNameHardcoded'
    'PSAvoidGlobalVars'
)

# The comment-based help grading lives in Measure-HelpCoverage.ps1, the one implementation of the
# help standard, so the gate dot-sources it instead of restating the rules (#156).
$script:HelpAnalyzerPath = Join-Path -Path (Split-Path -Parent $PSScriptRoot) -ChildPath 'Measure-HelpCoverage.ps1'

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

    $settings = Join-Path -Path $RepositoryRoot -ChildPath 'PSScriptAnalyzerSettings.psd1'

    # The analyzer walks the directory, so filter its findings to the tracked files: an untracked
    # scratch script must not fail the gate, and a tracked one must not escape it.
    $tracked = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($relative in Get-TrackedPowerShellFile -RepositoryRoot $RepositoryRoot) {
        $null = $tracked.Add(($relative -replace '\\', '/'))
    }

    $analyzer = @(Invoke-ScriptAnalyzer -Path $RepositoryRoot -Recurse -Settings $settings -IncludeRule ($script:AnalyzerRules + $script:AnalyzerRulesOutsideTests))
    foreach ($finding in $analyzer) {
        $relative = $finding.ScriptPath.Substring($RepositoryRoot.Length).TrimStart('\', '/') -replace '\\', '/'
        if (-not $tracked.Contains($relative)) {
            continue
        }
        if ($relative -like 'Tests/Fixtures/*') {
            continue
        }
        # STANDARDS.md exempts all of Tests/** from rule 8, which covers the ShouldProcess and
        # header checks; the analyzer rule for functions is part of rule 8 too.
        if ($relative -like 'Tests/*' -and $finding.RuleName -in (@('PSUseShouldProcessForStateChangingFunctions') + $script:AnalyzerRulesOutsideTests)) {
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
    Get-HeaderViolation -RepositoryRoot $RepositoryRoot
    Get-AstViolation -RepositoryRoot $RepositoryRoot
    Get-LegacyViolation -RepositoryRoot $RepositoryRoot
    Get-BranchingViolation -RepositoryRoot $RepositoryRoot
    Get-NamingViolation -RepositoryRoot $RepositoryRoot
    Get-HelpViolation -RepositoryRoot $RepositoryRoot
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
        $full = Join-Path -Path $RepositoryRoot -ChildPath $relative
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

function Get-AstViolation {
    <#
    .SYNOPSIS
        Reports the rules the stock analyzer cannot express (STANDARDS.md rules 6, 7 and 8):
        more than one positional argument per command, SilentlyContinue or Ignore without a
        comment, a Sensor or Package script without a top-level exit, and a script that changes
        state at top level without SupportsShouldProcess.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $RepositoryRoot
    )

    $silentParameter = '^(ea|erroraction|wa|warningaction|infa|informationaction|proga|progressaction)'
    $preferenceName = 'ErrorAction', 'WarningAction', 'InformationAction', 'ProgressAction'
    $preferenceAlias = 'ea', 'wa', 'infa', 'proga'
    $isSilentParameter = {
        param([string] $Name)

        if ($preferenceAlias -contains $Name) {
            return $true
        }
        @($preferenceName | Where-Object { $_ -like "$Name*" }).Count -gt 0
    }
    $silentValue = '^(SilentlyContinue|Ignore|0|4)$',
    '::(SilentlyContinue|Ignore)$',
    '\.(SilentlyContinue|Ignore)$'
    $stateChanging = '^(Remove|Set|Stop|New|Restart|Disable|Enable|Update|Install|Uninstall|Start|Clear|Add|Move|Copy|Rename|Reset|Repair|Register|Unregister)-'
    # Verbs that usually change state have exceptions that create an object or wait in-process.
    $notStateChanging = '^(New-Object|New-TimeSpan|New-Guid|Add-Member|Add-Type|Update-FormatData|Update-TypeData|Start-Sleep|Set-StrictMode|Set-PSDebug)$'

    # Whether a named parameter is a switch decides if the element after it is its value or a
    # positional argument. The AST alone cannot tell; the command metadata can.
    $commandCache = @{}
    $switchCache = @{}
    $getCommandMetadata = {
        param([string] $CommandName)

        if ([string]::IsNullOrWhiteSpace($CommandName)) {
            return $null
        }
        if (-not $commandCache.ContainsKey($CommandName)) {
            # A command that is not loaded is not an error; the caller falls back to the AST.
            $commandCache[$CommandName] = Get-Command -Name $CommandName -ErrorAction SilentlyContinue
        }
        $commandCache[$CommandName]
    }

    $bareName = {
        param([string] $Name)

        # A module-qualified call is written Module\Command.
        if ($Name -match '\\') { ($Name -split '\\')[-1] } else { $Name }
    }

    $scopeOf = {
        param($Node)

        $parent = $Node.Parent
        while ($parent) {
            if ($parent -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                return $parent
            }
            $parent = $parent.Parent
        }
        $null
    }

    $isPowerShellCommand = {
        param([string] $CommandName)

        $CommandName = & $bareName $CommandName

        # The Pester DSL takes positional arguments that cannot be named.
        if ($CommandName -in 'Describe', 'Context', 'It', 'BeforeAll', 'AfterAll', 'BeforeEach', 'AfterEach', 'InModuleScope', 'Mock') {
            return $false
        }

        $metadata = & $getCommandMetadata $CommandName
        if ($metadata) {
            # An application is a native tool (git -C dir add); everything else is PowerShell.
            return ($metadata.CommandType.ToString() -ne 'Application')
        }

        # Not loaded in this session: a script-local function is Verb-Noun with an approved verb,
        # while git-lfs and similar native tools are not.
        if ($CommandName -match '^([^-]+)-') {
            return [bool](Get-Verb -Verb $Matches[1] -ErrorAction SilentlyContinue) # an unapproved verb returns nothing, which is the answer
        }
        $false
    }

    $isSwitchParameter = {
        param([string] $CommandName, [string] $ParameterName)

        $CommandName = & $bareName $CommandName
        $key = "$CommandName/$ParameterName"
        if (-not $switchCache.ContainsKey($key)) {
            $switch = $false
            $metadata = & $getCommandMetadata $CommandName
            if ($metadata) {
                $parameter = $null
                if ($metadata.Parameters.ContainsKey($ParameterName)) {
                    $parameter = $metadata.Parameters[$ParameterName]
                } else {
                    # The script may use an alias (-fo) or an unambiguous prefix (-ForceA).
                    $candidate = @($metadata.Parameters.Values | Where-Object {
                            $_.Aliases -contains $ParameterName -or $_.Name -like "$ParameterName*"
                        })
                    if ($candidate.Count -eq 1) {
                        $parameter = $candidate[0]
                    }
                }
                if ($parameter) {
                    $switch = [bool]$parameter.SwitchParameter
                }
            }
            if (-not $metadata -and $localSwitch.ContainsKey($CommandName)) {
                $switch = @($localSwitch[$CommandName] | Where-Object { $_ -eq $ParameterName }).Count -gt 0
            }
            $switchCache[$key] = $switch
        }
        $switchCache[$key]
    }

    foreach ($relative in Get-TrackedPowerShellFile -RepositoryRoot $RepositoryRoot) {
        $normalized = $relative -replace '\\', '/'
        if ($normalized -like 'Tests/Fixtures/*') {
            continue
        }

        $full = Join-Path -Path $RepositoryRoot -ChildPath $relative
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($full, [ref]$tokens, [ref]$errors)

        $localSwitch = @{}
        foreach ($function in $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
            $switchParameter = @()
            if ($function.Body.ParamBlock) {
                foreach ($parameter in $function.Body.ParamBlock.Parameters) {
                    if (@($parameter.Attributes | Where-Object { $_.TypeName.Name -eq 'switch' }).Count -gt 0) {
                        $switchParameter += $parameter.Name.VariablePath.UserPath
                    }
                }
            }
            $localSwitch[$function.Name] = $switchParameter
        }

        # The cache is keyed by command and parameter only; a switch declared in one file must
        # not decide the meaning of a call in another.
        $switchCache.Clear()

        $commentLine = [System.Collections.Generic.HashSet[int]]::new()
        foreach ($token in $tokens) {
            if ($token.Kind.ToString() -eq 'Comment') {
                $null = $commentLine.Add($token.Extent.EndLineNumber)
            }
        }

        $hasComment = {
            param([int] $Line)
            $commentLine.Contains($Line) -or $commentLine.Contains($Line - 1)
        }

        $command = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true)
        foreach ($node in $command) {
            # Only PowerShell commands: a native tool (git -C dir add) and the Pester DSL
            # (Describe 'name' { }) take positional arguments that cannot be named.
            if (-not (& $isPowerShellCommand $node.GetCommandName())) {
                continue
            }

            $elements = @($node.CommandElements)
            $positional = 0
            for ($index = 1; $index -lt $elements.Count; $index++) {
                $candidate = $elements[$index]
                if ($candidate -is [System.Management.Automation.Language.CommandParameterAst]) {
                    # A named parameter's value is the next element unless the -Name:value form
                    # attached it. A switch takes no value, so the next element stays positional.
                    $value = $candidate.Argument
                    if (-not $value -and $index + 1 -lt $elements.Count -and
                        $elements[$index + 1] -isnot [System.Management.Automation.Language.CommandParameterAst] -and
                        -not (& $isSwitchParameter $node.GetCommandName() $candidate.ParameterName)) {
                        $value = $elements[$index + 1]
                        $index++
                    }

                    if ((& $isSilentParameter $candidate.ParameterName) -and $null -ne $value) {
                        $text = $value.Extent.Text.Trim("'", '"')
                        if ($text.Trim('(', ')', ' ', "'", '"') -match ($silentValue -join '|') -and -not (& $hasComment $candidate.Extent.StartLineNumber)) {
                            [pscustomobject]@{
                                Path    = $normalized
                                Line    = $candidate.Extent.StartLineNumber
                                Rule    = 'SilentPreference'
                                Message = "-$($candidate.ParameterName) $text without a comment on the same or previous line"
                            }
                        }
                    }
                    continue
                }

                if ($candidate -is [System.Management.Automation.Language.VariableExpressionAst] -and $candidate.Splatted) {
                    # A hashtable splat binds names; an array splat supplies positional values.
                    $splatScope = & $scopeOf $candidate
                    $assigned = @($ast.FindAll({ param($inner)
                                $inner -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                                $inner.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
                                $inner.Left.VariablePath.UserPath -eq $candidate.VariablePath.UserPath -and
                                $inner.Extent.EndOffset -le $candidate.Extent.StartOffset
                            }, $true) | Where-Object { (& $scopeOf $_) -eq $splatScope } |
                            Sort-Object { $_.Extent.StartOffset })
                    $last = $assigned | Select-Object -Last 1
                    if ($last) {
                        $array = if ($last.Right -is [System.Management.Automation.Language.CommandExpressionAst]) { $last.Right.Expression } else { $last.Right }
                        if ($array -is [System.Management.Automation.Language.ArrayLiteralAst]) {
                            $positional += @($array.Elements).Count
                        } elseif ($array -is [System.Management.Automation.Language.ArrayExpressionAst]) {
                            # @('a', 'b') parses as one statement whose pipeline is the literal.
                            $statements = @($array.SubExpression.Statements)
                            $count = $statements.Count
                            if ($count -eq 1 -and $statements[0] -is [System.Management.Automation.Language.PipelineAst]) {
                                $pipeline = $statements[0]
                                if ($pipeline.PipelineElements.Count -eq 1 -and
                                    $pipeline.PipelineElements[0] -is [System.Management.Automation.Language.CommandExpressionAst]) {
                                    $literal = $pipeline.PipelineElements[0].Expression
                                    if ($literal -is [System.Management.Automation.Language.ArrayLiteralAst]) {
                                        $count = @($literal.Elements).Count
                                    }
                                }
                            }
                            $positional += $count
                        }
                    }
                    continue
                }

                $positional++
            }

            if ($positional -gt 1) {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = $node.Extent.StartLineNumber
                    Rule    = 'PositionalArgument'
                    Message = "more than one positional argument in '$($node.GetCommandName())'"
                }
            }
        }

        foreach ($splat in $ast.FindAll({ param($node)
                    $node -is [System.Management.Automation.Language.VariableExpressionAst] -and $node.Splatted
                }, $true)) {
            $name = $splat.VariablePath.UserPath
            $splatScope = & $scopeOf $splat
            $assigned = @($ast.FindAll({ param($node)
                        $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                        $node.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
                        $node.Left.VariablePath.UserPath -eq $name -and
                        $node.Extent.EndOffset -le $splat.Extent.StartOffset
                    }, $true) | Where-Object { (& $scopeOf $_) -eq $splatScope } |
                    Sort-Object { $_.Extent.StartLineNumber })
            $node = $assigned | Select-Object -Last 1
            if (-not $node) {
                continue
            }

            $table = if ($node.Right -is [System.Management.Automation.Language.CommandExpressionAst]) { $node.Right.Expression } else { $node.Right }
            if ($table -isnot [System.Management.Automation.Language.HashtableAst]) {
                continue
            }
            foreach ($pair in $table.KeyValuePairs) {
                $key = $pair.Item1.Extent.Text.Trim("'", '"')
                if (-not (& $isSilentParameter $key)) {
                    continue
                }
                $value = $pair.Item2.Extent.Text.Trim("'", '"')
                $commented = (& $hasComment $splat.Extent.StartLineNumber) -or (& $hasComment $pair.Item1.Extent.StartLineNumber)
                if ($value.Trim('(', ')', ' ', "'", '"') -match ($silentValue -join '|') -and -not $commented) {
                    [pscustomobject]@{
                        Path    = $normalized
                        Line    = $pair.Item1.Extent.StartLineNumber
                        Rule    = 'SilentPreference'
                        Message = "splat `$$name sets $key $value without a comment on the same or previous line"
                    }
                }
            }
        }

        foreach ($node in $ast.FindAll({ param($inner)
                    $inner -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                    $inner.Left -is [System.Management.Automation.Language.IndexExpressionAst] -and
                    $inner.Left.Target -is [System.Management.Automation.Language.VariableExpressionAst] -and
                    $inner.Left.Target.VariablePath.UserPath -match '(^|:)PSDefaultParameterValues$'
                }, $true)) {
            $key = $node.Left.Index.Extent.Text.Trim("'", '"')
            $suffix = if ($key -match ':(.*)$') { $Matches[1] } else { $key }
            if ((& $isSilentParameter $suffix)) {
                $value = $node.Right.Extent.Text.Trim("'", '"')
                if ($value.Trim('(', ')', ' ', "'", '"') -match ($silentValue -join '|') -and -not (& $hasComment $node.Extent.StartLineNumber)) {
                    [pscustomobject]@{
                        Path    = $normalized
                        Line    = $node.Extent.StartLineNumber
                        Rule    = 'SilentPreference'
                        Message = "PSDefaultParameterValues sets $key $value without a comment on the same or previous line"
                    }
                }
            }
        }

        foreach ($node in $ast.FindAll({ param($inner)
                    $inner -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                    $inner.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
                    $inner.Left.VariablePath.UserPath -match '(^|:)PSDefaultParameterValues$'
                }, $true)) {
            $table = if ($node.Right -is [System.Management.Automation.Language.CommandExpressionAst]) { $node.Right.Expression } else { $node.Right }
            if ($table -isnot [System.Management.Automation.Language.HashtableAst]) {
                continue
            }
            foreach ($pair in $table.KeyValuePairs) {
                $key = $pair.Item1.Extent.Text.Trim("'", '"')
                $suffix = if ($key -match ':(.*)$') { $Matches[1] } else { $key }
                if ((& $isSilentParameter $suffix)) {
                    $value = $pair.Item2.Extent.Text.Trim("'", '"')
                    if ($value.Trim('(', ')', ' ', "'", '"') -match ($silentValue -join '|') -and -not (& $hasComment $pair.Item1.Extent.StartLineNumber)) {
                        [pscustomobject]@{
                            Path    = $normalized
                            Line    = $node.Extent.StartLineNumber
                            Rule    = 'SilentPreference'
                            Message = "PSDefaultParameterValues sets $key $value without a comment on the same or previous line"
                        }
                    }
                }
            }
        }

        $assignment = $ast.FindAll({ param($node)
                $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                $node.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
                $node.Left.VariablePath.UserPath -match '^(ErrorAction|Warning|Information|Progress)Preference$'
            }, $true)
        foreach ($node in $assignment) {
            $value = $node.Right.Extent.Text.Trim("'", '"')
            if ($value.Trim('(', ')', ' ', "'", '"') -match ($silentValue -join '|') -and -not (& $hasComment $node.Extent.StartLineNumber)) {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = $node.Extent.StartLineNumber
                    Rule    = 'SilentPreference'
                    Message = "`$$($node.Left.VariablePath.UserPath) = $value without a comment on the same or previous line"
                }
            }
        }

        if ($normalized -match '-(Sensor|Package)\.ps1$') {
            # A begin-only script has no EndBlock, and a bare exit has no pipeline: neither
            # carries an exit code.
            $last = $null
            if ($ast.EndBlock) {
                $last = @($ast.EndBlock.Statements) | Select-Object -Last 1
            }
            $hasExit = $false
            if ($last -and $last -is [System.Management.Automation.Language.ExitStatementAst] -and $null -ne $last.Pipeline) {
                $hasExit = $true
            }
            if (-not $hasExit) {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = 1
                    Rule    = 'MissingExit'
                    Message = 'a Sensor or Package script must end with a top-level exit'
                }
            }
        }

        if ($normalized -match '\.ps1$' -and $normalized -notlike 'Tests/*') {
            $supports = $false
            if ($ast.ParamBlock) {
                $supports = @($ast.ParamBlock.Attributes | Where-Object {
                        $_.TypeName.Name -eq 'CmdletBinding' -and
                        @($_.NamedArguments | Where-Object {
                                $_.ArgumentName -eq 'SupportsShouldProcess' -and
                                ($null -eq $_.Argument -or $_.Argument.Extent.Text -match '^(\$true|SupportsShouldProcess)$')
                            }).Count -gt 0
                    }).Count -gt 0
            }
            if (-not $supports) {
                $inFunction = {
                    param($Node)

                    $parent = $Node.Parent
                    while ($parent) {
                        if ($parent -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                            return $true
                        }
                        $parent = $parent.Parent
                    }
                    $false
                }

                # Top-level code can live in a begin, process or end block; all three run at
                # script scope, so all three are scanned.
                $topLevel = @()
                foreach ($block in @($ast.BeginBlock, $ast.ProcessBlock, $ast.EndBlock)) {
                    if ($block) {
                        $topLevel += $block.Statements
                    }
                }

                $changesState = $topLevel | Where-Object {
                    if ($_ -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                        return $false
                    }
                    @($_.FindAll({ param($inner)
                                $inner -is [System.Management.Automation.Language.CommandAst] -and
                                (& $bareName $inner.GetCommandName()) -match $stateChanging -and
                                (& $bareName $inner.GetCommandName()) -notmatch $notStateChanging -and
                                -not (& $inFunction $inner)
                            }, $true)).Count -gt 0
                } | Select-Object -First 1
                if ($changesState) {
                    [pscustomobject]@{
                        Path    = $normalized
                        Line    = $changesState.Extent.StartLineNumber
                        Rule    = 'ScriptShouldProcess'
                        Message = 'top-level state change without [CmdletBinding(SupportsShouldProcess)]'
                    }
                }
            }
        }
    }
}

function Test-InstallModuleFallback {
    <#
    .SYNOPSIS
        True when an Install-Module call is the intended DisaStig fallback behind a positive Install-PSResource availability check.

    .DESCRIPTION
        STANDARDS.md rule 5 allows Install-Module (PowerShellGet v2) only as the fallback installer in
        Windows PowerShell 5.1 code, where PSResourceGet is the primary and the legacy cmdlet runs
        only when Install-PSResource is absent. The exception applies only inside
        Invoke-StigModuleInstall in Modules/DisaStig/Private/Install-StigModule.ps1. Starting at the
        call, it walks outward through enclosing if/elseif statements; an earlier clause condition
        must be the single positive availability check Get-Command -Name Install-PSResource. Unrelated
        inner branches are skipped so an outer qualifying fallback still applies.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.CommandAst]$Command,

        [string]$Path
    )

    if ($Path -ne 'Modules/DisaStig/Private/Install-StigModule.ps1') { return $false }
    $owner = $Command.Parent
    while ($null -ne $owner -and $owner -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) {
        $owner = $owner.Parent
    }
    if ($null -eq $owner -or $owner.Name -ne 'Invoke-StigModuleInstall') { return $false }

    $isPositiveAvailability = {
        param($Condition)
        while ($Condition -is [System.Management.Automation.Language.ParenExpressionAst]) {
            $Condition = $Condition.Pipeline
        }
        if ($Condition -isnot [System.Management.Automation.Language.PipelineAst]) { return $false }
        $elements = @($Condition.PipelineElements)
        if ($elements.Count -ne 1) { return $false }
        $ast = $elements[0]
        if ($ast -isnot [System.Management.Automation.Language.CommandAst]) { return $false }
        if ($ast.GetCommandName() -ne 'Get-Command') { return $false }
        $commandElements = @($ast.CommandElements)
        for ($index = 0; $index -lt $commandElements.Count; $index++) {
            $element = $commandElements[$index]
            if ($element -is [System.Management.Automation.Language.CommandParameterAst] -and $element.ParameterName -eq 'Name') {
                # Windows PowerShell 5.1 attaches the argument; PowerShell 7 keeps it as the next element.
                $argument = $element.Argument
                if ($null -eq $argument -and $index + 1 -lt $commandElements.Count) { $argument = $commandElements[$index + 1] }
                if ($null -ne $argument -and $argument -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $argument.Value -eq 'Install-PSResource') {
                    return $true
                }
            }
        }
        return $false
    }
    $getCondition = {
        param($Clause)
        if ($Clause.PSObject.Properties['Condition']) { return $Clause.Condition }
        if ($Clause.PSObject.Properties['Item1']) { return $Clause.Item1 }
        return $null
    }
    $getBody = {
        param($Clause)
        if ($Clause.PSObject.Properties['StatementBlock']) { return $Clause.StatementBlock }
        if ($Clause.PSObject.Properties['Item2']) { return $Clause.Item2 }
        return $null
    }

    $offset = $Command.Extent.StartOffset
    $node = $Command.Parent
    while ($null -ne $node) {
        if ($node -is [System.Management.Automation.Language.IfStatementAst]) {
            $clauses = @($node.Clauses)
            $matched = -1
            for ($index = 0; $index -lt $clauses.Count; $index++) {
                $body = & $getBody $clauses[$index]
                if ($null -ne $body -and $offset -ge $body.Extent.StartOffset -and $offset -le $body.Extent.EndOffset) {
                    $matched = $index
                    break
                }
            }
            if ($matched -eq 0) {
                if (& $isPositiveAvailability (& $getCondition $clauses[0])) { return $false }
            } elseif ($matched -gt 0) {
                for ($index = 0; $index -lt $matched; $index++) {
                    if (& $isPositiveAvailability (& $getCondition $clauses[$index])) { return $true }
                }
            } elseif ($null -ne $node.ElseClause -and $offset -ge $node.ElseClause.Extent.StartOffset -and $offset -le $node.ElseClause.Extent.EndOffset) {
                foreach ($clause in $clauses) {
                    if (& $isPositiveAvailability (& $getCondition $clause)) { return $true }
                }
            }
        }
        $node = $node.Parent
    }
    return $false
}

function Get-LegacyViolation {
    <#
    .SYNOPSIS
        Reports the rule 4 and rule 5 violations a parser can see: banned legacy APIs, an
        Invoke-Expression without a justification, PowerShellGet v2 outside the Desktop guard,
        and a service-point TLS assignment outside it.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $RepositoryRoot
    )

    $replacement = @{
        'Get-WmiObject'      = 'Get-CimInstance'
        'Remove-WmiObject'   = 'Remove-CimInstance'
        'Set-WmiInstance'    = 'Set-CimInstance'
        'Invoke-WmiMethod'   = 'Invoke-CimMethod'
        'Register-WmiEvent'  = 'Register-CimIndicationEvent'
        'wmic'               = 'Get-CimInstance'
        'reg.exe'            = 'Get-ItemProperty or Set-ItemProperty'
        'net.exe'            = 'Get-SmbShare and related cmdlets'
    }

    foreach ($relative in Get-TrackedPowerShellFile -RepositoryRoot $RepositoryRoot) {
        $normalized = $relative -replace '\\', '/'
        if ($normalized -like 'Tests/Fixtures/*') {
            continue
        }

        $full = Join-Path -Path $RepositoryRoot -ChildPath $relative
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($full, [ref]$tokens, [ref]$errors)

        $commentLine = [System.Collections.Generic.HashSet[int]]::new()
        foreach ($token in $tokens) {
            if ($token.Kind.ToString() -eq 'Comment') {
                $null = $commentLine.Add($token.Extent.EndLineNumber)
            }
        }

        foreach ($command in $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true)) {
            $name = $command.GetCommandName()
            if (-not $name) {
                continue
            }
            $name = if ($name -match '\\') { ($name -split '\\')[-1] } else { $name }

            if ($replacement.ContainsKey($name)) {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = $command.Extent.StartLineNumber
                    Rule    = 'LegacyApi'
                    Message = "$name is banned; use $($replacement[$name])"
                }
            }

            if ($name -eq 'New-Object') {
                $typeName = $null
                for ($index = 1; $index -lt $command.CommandElements.Count; $index++) {
                    $element = $command.CommandElements[$index]
                    if ($element -is [System.Management.Automation.Language.CommandParameterAst] -and
                        $element.ParameterName -match '^(TypeName|Type)$') {
                        if ($element.Argument) {
                            $typeName = $element.Argument.Extent.Text.Trim("'", '"')
                        } elseif ($index + 1 -lt $command.CommandElements.Count) {
                            $typeName = $command.CommandElements[$index + 1].Extent.Text.Trim("'", '"')
                        }
                    }
                }
                if (-not $typeName -and $command.CommandElements.Count -gt 1) {
                    $typeName = $command.CommandElements[1].Extent.Text.Trim("'", '"')
                }
                if ($typeName -match 'WebClient|HttpWebRequest') {
                    [pscustomobject]@{
                        Path    = $normalized
                        Line    = $command.Extent.StartLineNumber
                        Rule    = 'LegacyApi'
                        Message = "New-Object $typeName is superseded; use Invoke-RestMethod or Invoke-WebRequest"
                    }
                }
                $pipeline = $command.Parent
                $addsMember = $false
                if ($pipeline -is [System.Management.Automation.Language.PipelineAst]) {
                    $addsMember = @($pipeline.PipelineElements | Where-Object {
                            $_ -is [System.Management.Automation.Language.CommandAst] -and
                            $_.GetCommandName() -eq 'Add-Member'
                        }).Count -gt 0
                }
                if ($typeName -match '^PSObject$|^PSCustomObject$' -and $addsMember) {
                    [pscustomobject]@{
                        Path    = $normalized
                        Line    = $command.Extent.StartLineNumber
                        Rule    = 'LegacyApi'
                        Message = 'New-Object PSObject with Add-Member is banned; use a [pscustomobject] literal'
                    }
                }
            }

            if ($name -eq 'Invoke-Expression' -and -not (Test-InvokeExpressionJustified -Node $command)) {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = $command.Extent.StartLineNumber
                    Rule    = 'LegacyApi'
                    Message = 'Invoke-Expression needs a SuppressMessage attribute with a non-empty Justification'
                }
            }

            if ($name -match '^(Find-Module|Update-Module)$') {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = $command.Extent.StartLineNumber
                    Rule    = 'PowerShellGetV2'
                    Message = "$name is PowerShellGet v2; use Install-PSResource"
                }
            }

            if ($name -eq 'Install-Module' -and -not (Test-InstallModuleFallback -Command $command -Path $normalized)) {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = $command.Extent.StartLineNumber
                    Rule    = 'PowerShellGetV2'
                    Message = 'Install-Module is PowerShellGet v2; use Install-PSResource'
                }
            }

            if ($name -match '^(Install-PackageProvider|Register-PSRepository)$') {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = $command.Extent.StartLineNumber
                    Rule    = 'PowerShellGetV2'
                    Message = "$name bootstraps package management and is banned"
                }
            }
        }

        foreach ($type in $ast.FindAll({ param($node)
                    $node -is [System.Management.Automation.Language.TypeExpressionAst] -or
                    $node -is [System.Management.Automation.Language.TypeConstraintAst]
                }, $true)) {
            $typeName = $type.TypeName.Name
            if ($typeName -match '^(wmi|wmiclass|wmisearcher)$') {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = $type.Extent.StartLineNumber
                    Rule    = 'LegacyApi'
                    Message = "[$typeName] is banned; use the CIM cmdlets"
                }
            }
            if ($typeName -match '^(System\.Net\.WebClient|Net\.WebClient|System\.Net\.HttpWebRequest|Net\.HttpWebRequest)$') {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = $type.Extent.StartLineNumber
                    Rule    = 'LegacyApi'
                    Message = "[$typeName] is superseded; use Invoke-RestMethod or Invoke-WebRequest"
                }
            }
        }

        foreach ($node in $ast.FindAll({ param($inner)
                    $inner -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
                    $inner.Member -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $inner.Member.Value -eq 'LoadWithPartialName'
                }, $true)) {
            [pscustomobject]@{
                Path    = $normalized
                Line    = $node.Extent.StartLineNumber
                Rule    = 'LegacyApi'
                Message = '[Reflection.Assembly]::LoadWithPartialName is banned; use Add-Type -AssemblyName'
            }
        }

        foreach ($node in $ast.FindAll({ param($inner)
                    $inner -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                    $inner.Left -is [System.Management.Automation.Language.MemberExpressionAst] -and
                    $inner.Left.Expression -is [System.Management.Automation.Language.TypeExpressionAst] -and
                    $inner.Left.Expression.TypeName.Name -match 'ServicePointManager' -and
                    $inner.Left.Member -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $inner.Left.Member.Value -eq 'SecurityProtocol'
                }, $true)) {
            [pscustomobject]@{
                Path    = $normalized
                Line    = $node.Extent.StartLineNumber
                Rule    = 'TlsAssignment'
                Message = 'a process-wide TLS change'
            }
        }
    }
}

function Get-BranchingViolation {
    <#
    .SYNOPSIS
        Reports the rule 13 violations: an if/elseif chain of three or more -eq tests on one
        variable, a switch without default, a missing break or continue in an overlapping
        switch case, and duplicate constant labels.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $RepositoryRoot
    )

    foreach ($relative in Get-TrackedPowerShellFile -RepositoryRoot $RepositoryRoot) {
        $normalized = $relative -replace '\\', '/'
        if ($normalized -like 'Tests/Fixtures/*') {
            continue
        }

        $full = Join-Path -Path $RepositoryRoot -ChildPath $relative
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($full, [ref]$tokens, [ref]$errors)

        $fallthrough = [System.Collections.Generic.HashSet[int]]::new()
        foreach ($token in $tokens) {
            if ($token.Kind.ToString() -eq 'Comment' -and $token.Text -match '#\s*switch-fallthrough:\s*\S') {
                $null = $fallthrough.Add($token.Extent.EndLineNumber)
            }
        }

        foreach ($statement in $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.IfStatementAst] }, $true)) {
            if ($statement.Parent -is [System.Management.Automation.Language.IfStatementAst]) {
                continue
            }

            # An if/elseif chain is one IfStatementAst whose Clauses hold every branch condition.
            # A condition that combines several comparisons with -and/-or is not a chain.
            $comparison = @{}
            foreach ($clause in $statement.Clauses) {
                $condition = $clause.Item1
                if ($condition -is [System.Management.Automation.Language.PipelineAst] -and
                    $condition.PipelineElements.Count -eq 1 -and
                    $condition.PipelineElements[0] -is [System.Management.Automation.Language.CommandExpressionAst]) {
                    $condition = $condition.PipelineElements[0].Expression
                }
                if ($condition -isnot [System.Management.Automation.Language.BinaryExpressionAst] -or
                    $condition.Operator.ToString() -ne 'Ieq' -or
                    $condition.Left -isnot [System.Management.Automation.Language.VariableExpressionAst]) {
                    continue
                }
                if ($condition.Right -isnot [System.Management.Automation.Language.StringConstantExpressionAst] -and
                    $condition.Right -isnot [System.Management.Automation.Language.ConstantExpressionAst]) {
                    continue
                }
                $name = $condition.Left.VariablePath.UserPath
                if (-not $comparison.ContainsKey($name)) {
                    $comparison[$name] = 0
                }
                $comparison[$name]++
            }

            foreach ($name in $comparison.Keys) {
                if ($comparison[$name] -ge 3) {
                    [pscustomobject]@{
                        Path    = $normalized
                        Line    = $statement.Extent.StartLineNumber
                        Rule    = 'IfChain'
                        Message = "three or more -eq tests on `$$name; use switch"
                    }
                }
            }
        }

        $clauseItem = {
            param($Clause)
            if ($Clause.PSObject.Properties.Name -contains 'Item1') { $Clause.Item1 } else { $Clause.Item }
        }
        $clauseBody = {
            param($Clause)
            if ($Clause.PSObject.Properties.Name -contains 'Item2') { $Clause.Item2 } else { $Clause.Body }
        }

        foreach ($statement in $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.SwitchStatementAst] }, $true)) {
            $clauses = @($statement.Clauses)

            # PowerShell 7 names it Default; Windows PowerShell 5.1 named it DefaultClause.
            $defaultProperty = $statement.PSObject.Properties['Default']
            if (-not $defaultProperty) {
                $defaultProperty = $statement.PSObject.Properties['DefaultClause']
            }
            $hasDefault = $defaultProperty -and $null -ne $defaultProperty.Value
            if (-not $hasDefault) {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = $statement.Extent.StartLineNumber
                    Rule    = 'SwitchNoDefault'
                    Message = 'switch without a default clause'
                }
            }

            $labels = [System.Collections.Generic.List[string]]::new()
            foreach ($clause in $clauses) {
                $item = & $clauseItem $clause
                if ($null -eq $item) {
                    continue
                }
                if ($item -is [System.Management.Automation.Language.StringConstantExpressionAst] -or
                    $item -is [System.Management.Automation.Language.ConstantExpressionAst]) {
                    # The switch compares by value, case-insensitively unless -CaseSensitive.
                    $label = [string]$item.Value
                    if ($statement.Flags.ToString() -notmatch 'CaseSensitive|Regex|Wildcard') {
                        $label = $label.ToLowerInvariant()
                    }
                    if ($labels -ccontains $label) {
                        [pscustomobject]@{
                            Path    = $normalized
                            Line    = $item.Extent.StartLineNumber
                            Rule    = 'SwitchDuplicateLabel'
                            Message = "duplicate case label $label"
                        }
                    }
                    $labels.Add($label)
                }
            }

            $overlapping = $statement.Flags.ToString() -match 'Regex|Wildcard'
            if (-not $overlapping) {
                $overlapping = @($clauses | Where-Object {
                        (& $clauseItem $_) -is [System.Management.Automation.Language.ScriptBlockExpressionAst]
                    }).Count -gt 0
            }
            if (-not $overlapping) {
                continue
            }

            foreach ($clause in $clauses) {
                $labelItem = & $clauseItem $clause
                if ($null -eq $labelItem) {
                    continue
                }
                $block = & $clauseBody $clause
                $body = @($block.Statements)
                $clauseLine = $labelItem.Extent.StartLineNumber
                $last = $body | Select-Object -Last 1
                $ends = $false
                if ($last -is [System.Management.Automation.Language.BreakStatementAst] -or $last -is [System.Management.Automation.Language.ContinueStatementAst]) {
                    $ends = $true
                }
                $commented = $fallthrough.Contains($clauseLine) -or $fallthrough.Contains($clauseLine - 1)
                if (-not $ends -and -not $commented) {
                    [pscustomobject]@{
                        Path    = $normalized
                        Line    = $clauseLine
                        Rule    = 'SwitchCaseFallthrough'
                        Message = 'an overlapping switch case must end with break or continue, or carry a # switch-fallthrough reason'
                    }
                }
            }
        }
    }
}

function Test-InvokeExpressionJustified {
    <#
    .SYNOPSIS
        Reports whether the enclosing function or script carries a SuppressMessage attribute
        with a non-empty Justification.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        $Node
    )

    $parent = $Node.Parent
    while ($parent) {
        if ($parent -is [System.Management.Automation.Language.FunctionDefinitionAst] -or
            $parent -is [System.Management.Automation.Language.ScriptBlockAst]) {
            $attributes = @()
            if ($parent -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                # A function carries its param block on the body, not on the definition node.
                if ($parent.Body.ParamBlock) {
                    $attributes += $parent.Body.ParamBlock.Attributes
                }
            } elseif ($parent.ParamBlock) {
                $attributes += $parent.ParamBlock.Attributes
            }
            foreach ($attribute in $attributes) {
                if ($attribute.TypeName.Name -notmatch 'SuppressMessageAttribute$') {
                    continue
                }
                $ruleName = @($attribute.PositionalArguments | Select-Object -First 1)
                $namesInvokeExpression = $false
                if ($ruleName.Count -gt 0 -and $ruleName[0] -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $ruleName[0].Value -eq 'PSAvoidUsingInvokeExpression') {
                    $namesInvokeExpression = $true
                }
                if (-not $namesInvokeExpression) {
                    continue
                }
                $justification = @($attribute.NamedArguments | Where-Object { $_.ArgumentName -eq 'Justification' })
                if ($justification.Count -gt 0 -and
                    $justification[0].Argument -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                    $justification[0].Argument.Value.Trim().Length -gt 0) {
                    return $true
                }
            }
        }
        $parent = $parent.Parent
    }
    $false
}

function Test-TopLevelStrictMode {
    <#
    .SYNOPSIS
        Returns $true when a parsed file calls Set-StrictMode -Version 3.0 at its top level.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.ScriptBlockAst] $Ast
    )

    if (-not $Ast.EndBlock) {
        return $false
    }
    $strict = @($Ast.EndBlock.Statements | Where-Object {
            $_ -is [System.Management.Automation.Language.PipelineAst] -and
            @($_.PipelineElements | Where-Object {
                    $_ -is [System.Management.Automation.Language.CommandAst] -and
                    $_.GetCommandName() -eq 'Set-StrictMode' -and
                    $_.Extent.Text -match '-Version\s+3\.0'
                }).Count -gt 0
        })
    $strict.Count -gt 0
}

function Test-FunctionStrictMode {
    <#
    .SYNOPSIS
        Returns $true when a function calls Set-StrictMode -Version 3.0 before it does anything else.
    .DESCRIPTION
        The call has to be the first statement of begin, or of the body when there are no blocks.
        process does not count, because it does not run without input. A dynamicparam block runs
        in a scope of its own before begin, so it needs the call too.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.ScriptBlockAst] $Body
    )

    if ($Body.ProcessBlock -and -not $Body.BeginBlock) { return $false }
    $main = if ($Body.BeginBlock) { $Body.BeginBlock } else { $Body.EndBlock }
    foreach ($block in @($main) + @($Body.DynamicParamBlock | Where-Object { $_ })) {
        $first = if ($block) { $block.Statements | Select-Object -First 1 }
        if ("$($first)" -notmatch '^Set-StrictMode\s+-Version\s+3\.0\s*$') { return $false }
    }
    $true
}

function Get-LibraryFunction {
    <#
    .SYNOPSIS
        Returns the functions of a script under Scripts/ that only defines functions, or nothing.
    .DESCRIPTION
        A user dot-sources such a file. A top-level param() or Set-StrictMode would change that
        user's session, so each function sets strict mode itself (rules 8 and 9, #395).
    #>
    [CmdletBinding()]
    [OutputType([System.Management.Automation.Language.FunctionDefinitionAst])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.Language.ScriptBlockAst] $Ast,

        [Parameter(Mandatory)]
        [string] $NormalizedPath
    )

    if ($NormalizedPath -notlike 'Scripts/*' -or $Ast.ParamBlock -or $Ast.BeginBlock -or $Ast.ProcessBlock -or $Ast.DynamicParamBlock -or -not $Ast.EndBlock) { return }
    # PowerShell 7.3 added the clean block, which also runs when the file is dot-sourced.
    $clean = $Ast.PSObject.Properties['CleanBlock']
    if ($clean -and $clean.Value) { return }
    $other = @($Ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    if ($other.Count -eq 0) { $Ast.EndBlock.Statements }
}

function Test-IsModuleFunctionFile {
    <#
    .SYNOPSIS
        Returns $true when a normalized path names a module function file: a .ps1 directly in a
        module's Public/ or Private/ folder, which the module's loader dot-sources (#262).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string] $NormalizedPath
    )

    $NormalizedPath -match '^Modules/[^/]+/(Public|Private)/[^/]+\.ps1$'
}

function Test-ModuleLoaderStrictMode {
    <#
    .SYNOPSIS
        Returns $true when the loader of the module holding a function file sets strict mode 3.0.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string] $RepositoryRoot,

        [Parameter(Mandatory)]
        [string] $NormalizedPath
    )

    if ($NormalizedPath -notmatch '^Modules/([^/]+)/(?:Public|Private)/[^/]+\.ps1$') {
        return $false
    }
    $loaderPath = Join-Path -Path $RepositoryRoot -ChildPath ("Modules/$($Matches[1])/$($Matches[1]).psm1")
    if (-not (Test-Path -LiteralPath $loaderPath -PathType Leaf)) {
        return $false
    }
    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($loaderPath, [ref]$tokens, [ref]$errors)
    Test-TopLevelStrictMode -Ast $ast
}

function Get-NamingViolation {
    <#
    .SYNOPSIS
        Reports the rule 1, 1a, 9 and 11 violations a parser can see: a file name that is not
        Verb-Noun with an approved verb, a missing top-level strict mode, keyword case, parameter
        and local casing, and a local that shadows a parameter in another case.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $RepositoryRoot
    )

    $keyword = 'if', 'else', 'elseif', 'foreach', 'for', 'while', 'do', 'until', 'switch',
    'function', 'filter', 'param', 'return', 'try', 'catch', 'finally', 'throw', 'break',
    'continue', 'in', 'begin', 'process', 'end', 'trap', 'class', 'enum', 'using', 'workflow',
    'exit'
    $automatic = 'ErrorActionPreference', 'WarningPreference', 'InformationPreference',
    'ProgressPreference', 'PSVersionTable', 'PSScriptRoot', 'PSCmdlet', 'MyInvocation',
    'ExecutionContext', 'StackTrace', 'Matches', 'LASTEXITCODE', 'Host', 'PID', 'Pwd',
    'Home', 'Profile', 'ShellId', 'Args', 'Input', 'NestedPromptLevel', 'Error'

    foreach ($relative in Get-TrackedPowerShellFile -RepositoryRoot $RepositoryRoot) {
        $normalized = $relative -replace '\\', '/'
        if ($normalized -like 'Tests/Fixtures/*' -or $normalized -like '*.psd1') {
            # A psd1 is data, not a script: file-name, strict-mode and casing rules do not apply.
            continue
        }

        $full = Join-Path -Path $RepositoryRoot -ChildPath $relative
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($full, [ref]$tokens, [ref]$errors)

        # Rule 1: Verb-Noun, approved verb, -Sensor or -Package suffix only. Tests/ is exempt.
        if ($normalized -like '*.ps1' -and $normalized -notlike 'Tests/*') {
            $name = [System.IO.Path]::GetFileNameWithoutExtension($normalized)
            $base = $name -creplace '-(Sensor|Package)$', ''
            $shape = '^[A-Z][a-zA-Z0-9]*-[A-Z][a-zA-Z0-9]*$'
            # An unknown verb is not an error, it is the finding.
            $approved = if ($base -match '^([^-]+)-') { Get-Verb -Verb $Matches[1] -ErrorAction SilentlyContinue }
            # A Private/ file with several helpers has no single Verb-Noun name, and Invoke-Build
            # looks for .build.ps1 (#395).
            $isPrivate = $normalized -match '^Modules/[^/]+/Private/[^/]+$'
            $defined = @(if ($isPrivate -and $ast.EndBlock) {
                    $ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] }
                })
            $problem = if ($normalized -ceq '.build.ps1' -or ($defined.Count -gt 1 -and $base -cmatch '^[A-Z][a-zA-Z0-9]*$')) {
                $null
            } elseif ($defined.Count -eq 1 -and $defined[0].Name -cne $name) {
                "is not the name of its only function, '$($defined[0].Name)'"
            } elseif ($base -cnotmatch $shape) {
                'is not Verb-Noun'
            } elseif (-not $approved) {
                'does not start with an approved verb'
            }
            if ($problem) {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = 1
                    Rule    = 'FileName'
                    Message = "file name '$name' $problem"
                }
            }
        }

        # Rule 9: a top-level Set-StrictMode -Version 3.0. A Pester test file is exempt: Pester
        # runs BeforeAll and It in its own scopes, which a top-level line does not reach (#281).
        # A module function file is exempt only when its loader sets strict mode for the module
        # scope it dot-sources the file into (#262); otherwise its finding stays until the loader
        # is fixed in a later #262 part.
        $isFunctionFile = Test-IsModuleFunctionFile -NormalizedPath $normalized
        $strictExempt = $normalized -like '*.Tests.ps1' -or
            ($isFunctionFile -and (Test-ModuleLoaderStrictMode -RepositoryRoot $RepositoryRoot -NormalizedPath $normalized))
        $library = @(Get-LibraryFunction -Ast $ast -NormalizedPath $normalized)
        if ($library.Count -gt 0) {
            $loose = @($library | Where-Object { -not (Test-FunctionStrictMode -Body $_.Body) } | ForEach-Object { $_.Name })
            if ($loose.Count -gt 0) {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = 1
                    Rule    = 'MissingStrictMode'
                    Message = "no Set-StrictMode -Version 3.0 at the start of $($loose -join ', ')"
                }
            }
        } elseif (-not $strictExempt -and -not (Test-TopLevelStrictMode -Ast $ast)) {
            [pscustomobject]@{
                Path    = $normalized
                Line    = 1
                Rule    = 'MissingStrictMode'
                Message = 'no top-level Set-StrictMode -Version 3.0'
            }
        }

        # Rule 11: lower-case keywords.
        $keywordKind = 'If', 'Else', 'ElseIf', 'Foreach', 'For', 'While', 'Do', 'Until',
        'Switch', 'Function', 'Filter', 'Param', 'Return', 'Try', 'Catch', 'Finally',
        'Throw', 'Break', 'Continue', 'In', 'Begin', 'Process', 'End', 'Trap', 'Class',
        'Enum', 'Using', 'Exit'
        foreach ($token in $tokens) {
            $text = $token.Text
            $kind = $token.Kind.ToString()
            if ($keywordKind -contains $kind -and $keyword -contains $text.ToLowerInvariant() -and $text -cne $text.ToLowerInvariant()) {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = $token.Extent.StartLineNumber
                    Rule    = 'KeywordCase'
                    Message = "keyword '$text' is not lower-case"
                }
            }
        }

        # Rule 11: parameters belong to their own function (or to the script), so shadowing is
        # decided within a scope. Scriptblock parameters are usually short predicates and are
        # not held to PascalCase, but they are still not locals.
        $functionOf = {
            param($Node)

            $parent = $Node.Parent
            while ($parent) {
                if ($parent -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                    return $parent
                }
                $parent = $parent.Parent
            }
            $null
        }

        $parameterScope = @{}
        $blockParameter = @()
        $scriptBlockParameter = @($ast.ParamBlock)
        if ($ast.ParamBlock) {
            $parameterScope['__script__'] = @($ast.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
        }
        foreach ($function in $ast.FindAll({ param($node)
                    $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
                }, $true)) {
            if ($function.Body.ParamBlock) {
                $parameterScope[$function.Extent.StartOffset] = @($function.Body.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
            }
        }
        foreach ($block in $ast.FindAll({ param($node)
                    $node -is [System.Management.Automation.Language.ScriptBlockExpressionAst]
                }, $true)) {
            if ($block.ScriptBlock.ParamBlock) {
                $blockParameter += @{
                    Start = $block.Extent.StartOffset
                    End   = $block.Extent.EndOffset
                    Name  = @($block.ScriptBlock.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
                }
            }
        }

        foreach ($block in @($scriptBlockParameter) + @($ast.FindAll({ param($node)
                        $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
                    }, $true) | ForEach-Object { $_.Body.ParamBlock })) {
            if (-not $block) {
                continue
            }
            foreach ($parameter in $block.Parameters) {
                $name = $parameter.Name.VariablePath.UserPath
                if ($name -cnotmatch '^[A-Z][A-Za-z0-9]*$') {
                    [pscustomobject]@{
                        Path    = $normalized
                        Line    = $parameter.Extent.StartLineNumber
                        Rule    = 'ParameterCasing'
                        Message = "parameter `$$name is not PascalCase"
                    }
                }
            }
        }

        $binding = @()
        $binding += $ast.FindAll({ param($node)
                $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                $node.Left -is [System.Management.Automation.Language.VariableExpressionAst]
            }, $true) | ForEach-Object { @{ Node = $_; Name = $_.Left.VariablePath.UserPath } }
        $binding += $ast.FindAll({ param($node)
                $node -is [System.Management.Automation.Language.ForEachStatementAst]
            }, $true) | ForEach-Object { @{ Node = $_; Name = $_.Variable.VariablePath.UserPath } }

        foreach ($entry in $binding) {
            $name = $entry.Name
            $node = $entry.Node
            $isScope = $false
            if ($name -match '^(script|global|module):(.+)$') {
                $isScope = $true
                $name = $Matches[2]
            } elseif ($name -match '^(local|private):(.+)$') {
                # local: and private: are scope qualifiers, not providers: still a local.
                $name = $Matches[2]
            } elseif ($name -match '^[a-zA-Z]+:') {
                # env:, function:, variable: and other providers are not local variables.
                continue
            }
            if ($automatic -contains $name -or $name -match '^PS[A-Z]') {
                continue
            }
            $inBlockParameter = $false
            foreach ($block in $blockParameter) {
                if ($node.Extent.StartOffset -ge $block.Start -and $node.Extent.EndOffset -le $block.End) {
                    if ($block.Name -contains $name) {
                        $inBlockParameter = $true
                    }
                }
            }
            if ($inBlockParameter) {
                continue
            }

            $owner = & $functionOf $node
            $scopeKey = if ($owner) { $owner.Extent.StartOffset } else { '__script__' }
            $scopeParameters = @()
            if ($parameterScope.ContainsKey($scopeKey)) {
                $scopeParameters = $parameterScope[$scopeKey]
            }

            if (-not $isScope) {
                foreach ($parameter in $scopeParameters) {
                    if ($parameter -cne $name -and $parameter -ieq $name) {
                        [pscustomobject]@{
                            Path    = $normalized
                            Line    = $node.Extent.StartLineNumber
                            Rule    = 'ParameterShadow'
                            Message = "`$$name reuses parameter `$$parameter in another case"
                        }
                    }
                }
            }

            if ($isScope) {
                if ($name -cnotmatch '^[A-Z][A-Za-z0-9]*$') {
                    [pscustomobject]@{
                        Path    = $normalized
                        Line    = $node.Extent.StartLineNumber
                        Rule    = 'LocalCasing'
                        Message = "script-scope variable `$$name is not PascalCase"
                    }
                }
            } elseif ($name -cnotmatch '^[a-z][A-Za-z0-9]*$') {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = $node.Extent.StartLineNumber
                    Rule    = 'LocalCasing'
                    Message = "local `$$name is not camelCase"
                }
            }
        }
    }
}

function Get-HelpViolation {
    <#
    .SYNOPSIS
        Reports comment-based help graded below Complete (STANDARDS.md rule 8).

    .DESCRIPTION
        The grading rules live in Measure-HelpCoverage.ps1, so this check dot-sources that file
        rather than restating them; a dot-source only defines its functions. The scan covers
        Scripts/ and Modules/, which is the scope of the help standard, so Tests/** is never
        scanned. A file that is not tracked is skipped, because the scan walks the directories and
        an untracked scratch script must not fail the gate.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $RepositoryRoot
    )

    . $script:HelpAnalyzerPath

    $tracked = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($relative in Get-TrackedPowerShellFile -RepositoryRoot $RepositoryRoot) {
        $null = $tracked.Add(($relative -replace '\\', '/'))
    }

    $coverage = Get-HelpCoverage -RepoRoot $RepositoryRoot
    foreach ($item in $coverage.Items) {
        if ($item.Grade -eq 'Complete' -or -not $tracked.Contains($item.File)) {
            continue
        }
        $subject = if ($item.Function) { "function $($item.Function)" } else { 'script help' }
        [pscustomobject]@{
            Path    = $item.File
            Line    = 0
            Rule    = 'HelpGrade'
            Message = '{0} graded {1}; missing {2}' -f $subject, $item.Grade, ($item.Missing -join ', ')
        }
    }
    foreach ($nested in @($coverage.UngradedNestedHelpers)) {
        if (-not $tracked.Contains($nested.File)) {
            continue
        }
        [pscustomobject]@{
            Path    = $nested.File
            Line    = $nested.Line
            Rule    = 'HelpGrade'
            Message = "function $($nested.Function) is nested inside $($nested.EnclosingFunction) and is not graded; move it to Private/ or list it in Tests/NestedHelpersBaseline.psd1 as '$($nested.EnclosingFunction)/$($nested.Function)'"
        }
    }
    foreach ($stale in @($coverage.StaleNestedHelperEntries)) {
        [pscustomobject]@{
            Path    = 'Tests/NestedHelpersBaseline.psd1'
            Line    = 0
            Rule    = 'HelpGrade'
            Message = "entry '$($stale.Entry)' for $($stale.File) matches no nested helper; remove it"
        }
    }
}

function Get-HeaderViolation {
    <#
    .SYNOPSIS
        Reports the header rules (STANDARDS.md rule 8) that a parser can see: a #Requires
        line, [CmdletBinding()] and a param() block on every script. A module function file
        needs no param() block and no #Requires line (#262). A script that only defines
        functions needs no param() block (#395).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $RepositoryRoot
    )

    # Header allowances from STANDARDS.md rule 8: PowerShell 5.1 scripts need 5.1 + Desktop;
    # Tests/TestHelpers.psm1 needs only 5.1 so the 5.1 CI job can load it. Files of a 5.1 module
    # need only 5.1, because the manifest sets the edition and PowerShell 7 tests import it.
    $desktopOnlyScripts = @('Scripts/System/Invoke-PowerStigAudit.ps1', 'Scripts/System/Set-DisaStigSettings.ps1')
    $windowsPowerShell51Helpers = @('Tests/TestHelpers.psm1')

    foreach ($relative in Get-TrackedPowerShellFile -RepositoryRoot $RepositoryRoot) {
        $normalized = $relative -replace '\\', '/'
        $isDesktopOnly = $desktopOnlyScripts -contains $normalized
        $isHelper = $windowsPowerShell51Helpers -contains $normalized
        $isFunctionFile = Test-IsModuleFunctionFile -NormalizedPath $normalized
        if ($normalized -like 'Tests/*') {
            if (-not $isHelper) { continue }  # Tests/** exempt except the recorded helper.
        } elseif ($relative -notmatch '\.ps1$') { continue }

        $full = Join-Path -Path $RepositoryRoot -ChildPath $relative
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($full, [ref]$tokens, [ref]$errors)

        $firstStatement = $null
        foreach ($block in @($ast.BeginBlock, $ast.ProcessBlock, $ast.EndBlock)) {
            if ($block -and $block.Statements.Count -gt 0) {
                $firstStatement = $block.Statements[0].Extent.StartLineNumber
                break
            }
        }
        # An agent-callable script needs 7.4, because the AgentContract module does (#375). The
        # marker is the one that Tools/Test-ScriptPatterns.ps1 reads: a comment on its own line.
        $codeLine = @($tokens | Where-Object { $_.Kind.ToString() -notin 'Comment', 'NewLine', 'EndOfInput' } | ForEach-Object { $_.Extent.StartLineNumber })
        $isAgentCallable = @($tokens | Where-Object {
                $_.Kind.ToString() -eq 'Comment' -and $_.Text -match '^#\s*agent-callable\s*$' -and $codeLine -notcontains $_.Extent.StartLineNumber
            }).Count -gt 0
        $version = if ($isAgentCallable) { '7.4' } else { '7.0' }
        $requires = @($tokens | Where-Object {
                $_.Kind.ToString() -eq 'Comment' -and $_.Text -match "^#Requires\s+-Version\s+$([regex]::Escape($version))(\s|$)"
            } | Select-Object -First 1)
        $requiresInHeader = $requires.Count -gt 0 -and
            ($null -eq $firstStatement -or $requires[0].Extent.StartLineNumber -lt $firstStatement)
        $requires51 = @($tokens | Where-Object { $_.Kind.ToString() -eq 'Comment' -and $_.Text -match '^#Requires\s+-Version\s+5\.1(\s|$)' } | Select-Object -First 1)
        $requires51InHeader = $requires51.Count -gt 0 -and ($null -eq $firstStatement -or $requires51[0].Extent.StartLineNumber -lt $firstStatement)
        if ($isHelper) {
            if (-not $requires51InHeader) { [pscustomobject]@{ Path = $normalized; Line = 1; Rule = 'MissingRequires'; Message = 'no #Requires -Version 5.1 line' } }
            continue
        }
        if ($isDesktopOnly) {
            $requiresDesktop = @($tokens | Where-Object { $_.Kind.ToString() -eq 'Comment' -and $_.Text -match '^#Requires\s+-PSEdition\s+Desktop(\s|$)' } | Select-Object -First 1)
            $desktopInHeader = $requiresDesktop.Count -gt 0 -and ($null -eq $firstStatement -or $requiresDesktop[0].Extent.StartLineNumber -lt $firstStatement)
            $requiresInHeader = $requires51InHeader -and $desktopInHeader
            $requiresMessage = 'no #Requires -Version 5.1 and #Requires -PSEdition Desktop lines'
        } else { $requiresMessage = "no #Requires -Version $version line" }

        # A module function file carries no file-level header: its loader dot-sources it into the
        # module scope, and the module's version requirement is the manifest's (rule 8, #262).
        if ($isFunctionFile) {
            $requiresInHeader = $true
        }
        if (-not $requiresInHeader) { [pscustomobject]@{ Path = $normalized; Line = 1; Rule = 'MissingRequires'; Message = $requiresMessage } }

        $hasCmdletBinding = $false
        if ($ast.ParamBlock) {
            $hasCmdletBinding = @($ast.ParamBlock.Attributes |
                    Where-Object { $_.TypeName.Name -eq 'CmdletBinding' }).Count -gt 0
        }

        if (-not $ast.ParamBlock) {
            if (-not $isFunctionFile -and @(Get-LibraryFunction -Ast $ast -NormalizedPath $normalized).Count -eq 0) {
                [pscustomobject]@{
                    Path    = $normalized
                    Line    = 1
                    Rule    = 'MissingParamBlock'
                    Message = 'no param() block'
                }
            }
        } elseif (-not $hasCmdletBinding) {
            [pscustomobject]@{
                Path    = $normalized
                Line    = $ast.ParamBlock.Extent.StartLineNumber
                Rule    = 'MissingCmdletBinding'
                Message = 'no [CmdletBinding()] attribute'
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

    $file = Join-Path -Path $RepositoryRoot -ChildPath 'Tests/StandardsBaseline.psd1'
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
