#Requires -Version 5.1
<#
.SYNOPSIS
    Shared helpers for the Pester suite. Nothing here runs a script under test.
#>

Set-StrictMode -Version 3.0

$script:RepoRoot = Split-Path -Parent $PSScriptRoot

function Get-RepoRoot {
    <#
    .SYNOPSIS
        Returns the repository root folder.
    #>
    $script:RepoRoot
}

function Get-TrackedScript {
    <#
    .SYNOPSIS
        Lists every .ps1 and .psm1 under Scripts/ and Modules/ as FileInfo objects.

    .DESCRIPTION
        Uses `git ls-files` when git is available so untracked scratch files are ignored,
        and falls back to a recursive directory listing otherwise. Test files
        (*.Tests.ps1) are excluded.
    #>
    [CmdletBinding()]
    param()

    $paths = $null
    # git may not be installed; the else below falls back to a directory listing.
    if (Get-Command git -ErrorAction SilentlyContinue) {
        $paths = & git -C $script:RepoRoot ls-files -- 'Scripts' 'Modules' 2>$null
        if ($LASTEXITCODE -ne 0) { $paths = $null }
    }

    if ($paths) {
        $paths |
            Where-Object { $_ -match '\.psm?1$' -and $_ -notmatch '\.Tests\.ps1$' } |
            ForEach-Object { Get-Item -LiteralPath (Join-Path -Path $script:RepoRoot -ChildPath $_) }
    } else {
        # A missing Scripts/ or Modules/ folder yields nothing, the fallback's expected case.
        Get-ChildItem -Path (Join-Path -Path $script:RepoRoot -ChildPath 'Scripts'), (Join-Path -Path $script:RepoRoot -ChildPath 'Modules') -Recurse -File -Include '*.ps1', '*.psm1' -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notlike '*.Tests.ps1' }
    }
}

function Resolve-ScriptUnderTest {
    <#
    .SYNOPSIS
        Maps a test file or script name to the script it covers under Scripts/<Category>/ or Modules/.

    .PARAMETER Name
        A test file path or name (Foo.Tests.ps1), or a bare script name (Foo).

    .PARAMETER Category
        Folder that holds the script, relative to the repository root, such as
        'Scripts/Network' or 'Modules'. A bare category name such as 'Network' means
        'Scripts/Network'. Use it when more than one tracked script has the same name.

    .EXAMPLE
        $scriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath

    .EXAMPLE
        $scriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath -Category ActiveDirectory
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [string]$Category
    )

    $baseName = [System.IO.Path]::GetFileName($Name) -replace '\.Tests\.ps1$', '' -replace '\.psm?1$', ''
    $found = @(Get-TrackedScript | Where-Object { [System.IO.Path]::GetFileNameWithoutExtension($_.Name) -eq $baseName })

    if ($Category) {
        $folder = $Category.Trim('/', '\') -replace '\\', '/'
        if ($folder -notmatch '^(Scripts|Modules)(/|$)') { $folder = "Scripts/$folder" }
        $found = @($found | Where-Object {
                $relative = $_.FullName.Substring($script:RepoRoot.Length + 1) -replace '\\', '/'
                $relative -like "$folder/*"
            })
    }

    $where = if ($Category) { "under '$Category'" } else { 'under Scripts/ or Modules/' }
    if ($found.Count -eq 0) { throw "No script named '$baseName' $where." }
    if ($found.Count -gt 1) { throw "More than one script named '$baseName': $($found.FullName -join ', '). Pass -Category to choose one." }
    $found[0].FullName
}

function Get-ScriptFunctionDefinition {
    <#
    .SYNOPSIS
        Returns a script block that defines a script's top-level functions without running the rest of the script.

    .DESCRIPTION
        Parses the file with the PowerShell AST and keeps only its top-level function
        definitions. Dot-source the result in BeforeAll to test those functions while
        never executing the script's top-level code (which may change registry, network
        adapters, services, or files).

        The returned script block is built from copies of the original AST nodes, so
        every function keeps the script's file path and line numbers. Pester
        CodeCoverage pointed at the script path therefore reports hits on the real
        lines, and error messages and stack traces name the real file.

    .PARAMETER Path
        Path of the .ps1 or .psm1 file.

    .PARAMETER Name
        Only include these function names. Defaults to every top-level function.

    .EXAMPLE
        BeforeAll {
            Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
            . (Get-ScriptFunctionDefinition -Path (Resolve-ScriptUnderTest -Name $PSCommandPath))
        }

    .NOTES
        Dot-source the result (the leading '. '), or the functions are defined in a
        child scope and vanish when it returns.
    #>
    [CmdletBinding()]
    [OutputType([scriptblock])]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [string[]]$Name
    )

    $resolvedPath = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($resolvedPath, [ref]$tokens, [ref]$errors)
    if ($errors.Count -gt 0) { throw "Cannot parse '$resolvedPath': $($errors[0].Message)" }

    $functions = @($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false))
    if ($Name) { $functions = @($functions | Where-Object { $Name -contains $_.Name }) }
    if ($functions.Count -eq 0) { throw "No matching top-level functions in '$resolvedPath'." }

    # Wrap copies of the function statements in a new script block AST. Copy() keeps each
    # node's extent, so every function it defines reports the original File and line
    # numbers. The wrapper's own extent comes from parsing just the function text (under
    # the same file name), never the whole file, so the result's ToString() holds no
    # top-level code: re-parsing it (Start-Job, [scriptblock]::Create) only defines functions.
    $functionText = ($functions | ForEach-Object { $_.Extent.Text }) -join [Environment]::NewLine
    $wrapperExtent = [System.Management.Automation.Language.Parser]::ParseInput($functionText, $resolvedPath, [ref]$tokens, [ref]$errors).Extent
    $statements = New-Object 'System.Collections.Generic.List[System.Management.Automation.Language.StatementAst]'
    foreach ($function in $functions) { $statements.Add($function.Copy()) }
    $traps = New-Object 'System.Collections.Generic.List[System.Management.Automation.Language.TrapStatementAst]'
    $block = New-Object System.Management.Automation.Language.StatementBlockAst -ArgumentList $wrapperExtent, $statements, $traps
    $wrapper = New-Object System.Management.Automation.Language.ScriptBlockAst -ArgumentList $wrapperExtent, $null, $block, $false
    $wrapper.GetScriptBlock()
}

# Text every stub's body contains; it tells a stub from a real command, even after
# this module is re-imported with -Force.
$script:StubMarker = 'is a test stub from Register-CommandStub'

function Register-CommandStub {
    <#
    .SYNOPSIS
        Defines a placeholder for a command that does not exist on this machine, so Pester can Mock it.

    .DESCRIPTION
        Pester's Mock needs the mocked command to exist. Windows-only commands such as
        Get-CimInstance, Get-WinEvent, or the BitLocker and ActiveDirectory cmdlets do
        not exist on macOS or Linux. For each name that Get-Command cannot find, this
        defines a global function with the given parameters. A command that really
        exists is never replaced, so on Windows the test mocks the real command.

        Pester copies the stub's parameters into the mock, so declare every parameter a
        test passes or names in a -ParameterFilter. Parameters bind by position in the
        order given, like most cmdlets bind their first parameter. Any other arguments
        are accepted and ignored.

        The stub throws when it runs, so a call that was not mocked fails loudly instead
        of returning nothing. Calling this again for a command it stubbed earlier
        replaces that stub with the new parameter list.

    .PARAMETER Name
        Command names to stub, such as Get-CimInstance.

    .PARAMETER Parameter
        Value parameters the stub declares, such as ClassName, Filter, ComputerName.

    .PARAMETER Switch
        Switch parameters the stub declares, such as Force or Recurse.

    .PARAMETER PipelineParameter
        One of the -Parameter names that takes pipeline input by value, as Identity
        does for Remove-ADUser. Without it, piped input does not bind
        and the mock is never called.

    .EXAMPLE
        Register-CommandStub -Name Remove-ADUser -Parameter Identity -PipelineParameter Identity

        'bob' | Remove-ADUser then reaches Mock Remove-ADUser with $Identity set to 'bob'.

    .EXAMPLE
        BeforeAll {
            Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
            Register-CommandStub -Name Get-CimInstance -Parameter ClassName, Filter, ComputerName
            . (Get-ScriptFunctionDefinition -Path (Resolve-ScriptUnderTest -Name $PSCommandPath))
        }

        It 'reads the adapters' {
            Mock Get-CimInstance { @() } -ParameterFilter { $ClassName -eq 'Win32_NetworkAdapter' }
        }

    .NOTES
        Stubs are global and outlive the test file, so a later file could pass only
        because an earlier one stubbed a command for it. Register every stub a file needs
        in its own BeforeAll, and remove them in AfterAll with Remove-CommandStub. Stubs
        only ever exist on machines that lack the real command. Common parameter names
        (Verbose, ErrorAction, ...) are rejected because [CmdletBinding()] adds them.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]]$Name,

        [string[]]$Parameter = @(),

        [string[]]$Switch = @(),

        [string]$PipelineParameter
    )

    $identifier = '^[A-Za-z_][A-Za-z0-9_]*$'
    # Spelled out rather than [PSCmdlet]::CommonParameters, which the 5.1 analyzer profile
    # cannot confirm. ProgressAction is PowerShell 7.4+.
    $reserved = 'Verbose', 'Debug', 'ErrorAction', 'WarningAction', 'InformationAction', 'ProgressAction',
    'ErrorVariable', 'WarningVariable', 'InformationVariable', 'OutVariable', 'OutBuffer', 'PipelineVariable',
    'StubRemainingArguments'
    foreach ($paramName in @($Parameter) + @($Switch)) {
        if ($paramName -notmatch $identifier) { throw "Invalid parameter name '$paramName'." }
        if ($reserved -contains $paramName) { throw "Parameter name '$paramName' is a common parameter; the stub already has it." }
    }
    if ($PipelineParameter -and $Parameter -notcontains $PipelineParameter) {
        throw "PipelineParameter '$PipelineParameter' must also be listed in -Parameter."
    }

    foreach ($commandName in $Name) {
        if ($commandName -notmatch '^[A-Za-z][A-Za-z0-9_-]*$') { throw "Invalid command name '$commandName'." }

        # A command that is not yet defined is the normal case for a stub.
        $existing = Get-Command -Name $commandName -ErrorAction SilentlyContinue
        $isStub = $existing -and $existing.CommandType -eq 'Function' -and $existing.Definition -like "*$script:StubMarker*"
        if ($existing -and -not $isStub) {
            Write-Verbose "$commandName exists; not stubbing it."
            continue
        }

        $declarations = @(foreach ($p in $Parameter) {
                if ($p -eq $PipelineParameter) { "[Parameter(ValueFromPipeline = `$true)] `$$p" } else { "[Parameter()] `$$p" }
            })
        $declarations += foreach ($s in $Switch) { "[Parameter()] [switch] `$$s" }
        $declarations += '[Parameter(ValueFromRemainingArguments = $true)] $StubRemainingArguments'
        $body = "[CmdletBinding()] param($($declarations -join ', ')) throw ""'$commandName' $script:StubMarker; Mock it before calling it."""

        Set-Item -Path "Function:\global:$commandName" -Value ([scriptblock]::Create($body))
        Write-Verbose "Stubbed $commandName."
    }
}

function Remove-CommandStub {
    <#
    .SYNOPSIS
        Removes stubs made by Register-CommandStub, never a real command.

    .DESCRIPTION
        Deletes each global function whose body carries the Register-CommandStub marker.
        Call it in AfterAll so a file's stubs do not leak into the files that run after it.

    .PARAMETER Name
        Stub names to remove. Defaults to every stub in the session.

    .EXAMPLE
        AfterAll {
            Remove-CommandStub -Name Get-CimInstance
        }
    #>
    [CmdletBinding()]
    param(
        [string[]]$Name
    )

    $stubs = @(Get-ChildItem -Path Function:\ | Where-Object { $_.Definition -like "*$script:StubMarker*" })
    if ($Name) { $stubs = @($stubs | Where-Object { $Name -contains $_.Name }) }
    foreach ($stub in $stubs) {
        # Unqualified on purpose: Remove-Item ignores a 'global:' qualifier on the
        # Function: drive and removes nothing. This module defines no function with a
        # stub's name, so the lookup reaches the global stub.
        Remove-Item -LiteralPath "Function:\$($stub.Name)"
        Write-Verbose "Removed stub $($stub.Name)."
    }
}

function New-SupportPathEnvironmentMock {
    <#
    .SYNOPSIS
        Returns a Mock body for Read-EnvironmentVariable that answers with fixed values.

    .DESCRIPTION
        Use it for scripts that call Resolve-SupportPath: the SupportPath module's environment read
        is replaced, so no real machine variable is read or set. The values are written into the
        returned script block as text, because a mock body that reads a test variable cannot see it
        while the script under test is running. Pass the result to Mock with -ModuleName SupportPath.

    .PARAMETER Temp
        The user's TEMP (process scope).

    .PARAMETER MachineTemp
        The machine-scope TEMP, used when the process runs as SYSTEM.

    .PARAMETER SupportPath
        The machine-scope SUPPORT_PATH. Leave out for not set.

    .PARAMETER SupportLogsPath
        The machine-scope SUPPORT_LOGS_PATH. Leave out for not set.

    .EXAMPLE
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp $TestDrive -SupportPath 'D:\Support')
    #>
    [CmdletBinding()]
    [OutputType([scriptblock])]
    param(
        [string]$Temp,
        [string]$MachineTemp,
        [string]$SupportPath,
        [string]$SupportLogsPath
    )

    $answers = [ordered]@{
        'Process/TEMP'              = $Temp
        'Machine/TEMP'              = $MachineTemp
        'Machine/SUPPORT_PATH'      = $SupportPath
        'Machine/SUPPORT_LOGS_PATH' = $SupportLogsPath
    }
    $cases = foreach ($key in $answers.Keys) {
        if ($answers[$key]) { "'$key' { '$($answers[$key].Replace("'", "''"))' }" }
    }
    [scriptblock]::Create("switch (`"`$Target/`$Name`") { $($cases -join ' ') default { `$null } }")
}

function Get-PowerShellEncodingProblem {
    <#
    .SYNOPSIS
        Returns why a PowerShell file's bytes break the repo's encoding rule, or nothing if they pass.

    .DESCRIPTION
        The rule (issue #108): no UTF-16, valid UTF-8 only, and no control character other than
        tab, LF, FF and CR (DEL and the C1 controls U+007F to U+009F are rejected too). A byte
        order mark is allowed but not required; PowerShell 7 reads BOM-less UTF-8, and Windows
        PowerShell 5.1 is no longer supported (#145).

        Every check runs on the decoded string with regular expressions rather than a loop over
        the bytes: an interpreted per-byte loop over the whole repo took over 100 s on Windows
        PowerShell 5.1 (issue #126).

    .PARAMETER Bytes
        The file's raw bytes.

    .EXAMPLE
        Get-PowerShellEncodingProblem -Bytes ([System.IO.File]::ReadAllBytes($path))
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [byte[]]$Bytes
    )
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFF -and $Bytes[1] -eq 0xFE) { return 'UTF-16LE byte order mark' }
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFE -and $Bytes[1] -eq 0xFF) { return 'UTF-16BE byte order mark' }

    # Strict decoder: throws on invalid UTF-8 instead of substituting U+FFFD.
    $strictUtf8 = New-Object System.Text.UTF8Encoding -ArgumentList $false, $true
    try { $text = $strictUtf8.GetString($Bytes) } catch [System.Text.DecoderFallbackException] { return 'not valid UTF-8 (UTF-16 without a byte order mark?)' }

    # A byte below 0x20 or equal to 0x7F is never part of a multi-byte UTF-8 sequence, so matching
    # the decoded text finds every such byte. NUL is the usual sign of BOM-less UTF-16. The range
    # \x7F-\x9F adds DEL and the C1 controls (U+0080 to U+009F, bytes C2 80 to C2 9F in UTF-8);
    # .NET regex reads \xNN as the UTF-16 code unit U+00NN.
    if ($text -match '[\x00-\x08\x0B\x0E-\x1F\x7F-\x9F]') {
        return 'control character other than tab, LF, FF or CR (UTF-16 without a byte order mark?)'
    }
}

function Get-Utf16ByteOrderMark {
    <#
    .SYNOPSIS
        Returns 'UTF-16LE' or 'UTF-16BE' when the bytes start with that byte order mark, otherwise nothing.

    .DESCRIPTION
        Only the first two bytes matter, so a caller may pass just those (read with a FileStream)
        instead of a whole file. A UTF-8 BOM (EF BB BF), an empty array and a single byte are not
        UTF-16.

    .PARAMETER Bytes
        The file's first bytes (at least two to get a verdict).

    .EXAMPLE
        Get-Utf16ByteOrderMark -Bytes ([byte[]](0xFF, 0xFE))
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [byte[]]$Bytes
    )
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFF -and $Bytes[1] -eq 0xFE) { return 'UTF-16LE' }
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFE -and $Bytes[1] -eq 0xFF) { return 'UTF-16BE' }
}

function Get-RejectedCharacterName {
    <#
    .SYNOPSIS
        Names the rule that rejects a Unicode code point, or returns nothing when it is allowed.

    .DESCRIPTION
        The rule is issue #193: a file, log or generated artifact must stay findable with Ctrl+F,
        grep and findstr, so emoji and look-alike or invisible characters are rejected in every
        tracked file, and typographic quotes and dashes are rejected everywhere except Markdown
        prose. The emoji ranges are vendored in EmojiData.psd1 from Unicode's emoji-data.txt.

        The order of the checks only decides the label: a skin-tone modifier, a regional indicator
        and a status glyph are also emoji or pictographic, so the narrower rule is named first.

    .PARAMETER CodePoint
        The code point to classify.

    .PARAMETER AllowTypography
        Allow typographic quotes and dashes, which Markdown prose may keep.

    .EXAMPLE
        Get-RejectedCharacterName -CodePoint 0x1F600
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [int]$CodePoint,

        [switch]$AllowTypography
    )

    if ($CodePoint -eq 0xFE0F) { return 'emoji-style selector' }
    if ($CodePoint -ge 0x1F3FB -and $CodePoint -le 0x1F3FF) { return 'skin-tone modifier' }
    if ($CodePoint -ge 0x1F1E6 -and $CodePoint -le 0x1F1FF) { return 'regional indicator' }
    if ($CodePoint -ge 0xE0001 -and $CodePoint -le 0xE007F) { return 'emoji tag' }
    if ($CodePoint -eq 0x2713 -or $CodePoint -eq 0x2714 -or $CodePoint -eq 0x2717 -or $CodePoint -eq 0x2718) {
        return 'status glyph'
    }

    $emoji = $script:EmojiData
    foreach ($range in @($emoji.EmojiPresentation) + @($emoji.ExtendedPictographic) + @($emoji.EmojiModifier)) {
        if ($CodePoint -ge $range[0] -and $CodePoint -le $range[1]) { return 'emoji' }
    }

    if ($CodePoint -ge 0x200B -and $CodePoint -le 0x200D) { return 'zero-width character' }
    if ($CodePoint -eq 0x2060) { return 'zero-width character' }
    if ($CodePoint -eq 0xFEFF) { return 'byte-order mark' }
    if ($CodePoint -eq 0x00A0) { return 'no-break space' }
    if (($CodePoint -ge 0x202A -and $CodePoint -le 0x202E) -or ($CodePoint -ge 0x2066 -and $CodePoint -le 0x2069)) {
        return 'bidirectional control'
    }

    if (-not $AllowTypography) {
        if ($CodePoint -eq 0x2018 -or $CodePoint -eq 0x2019 -or $CodePoint -eq 0x201C -or $CodePoint -eq 0x201D) {
            return 'typographic quote'
        }
        if ($CodePoint -eq 0x2013 -or $CodePoint -eq 0x2014) { return 'typographic dash' }
    }
}

function Get-TextFileContent {
    <#
    .SYNOPSIS
        Decodes a text file for the character scan, or returns nothing when it is binary.

    .DESCRIPTION
        A UTF-16 byte order mark is decoded, not skipped, so a UTF-16 file cannot hide an emoji
        from the scan. A file with a NUL byte and no UTF-16 mark is binary and returns nothing.
        A leading byte order mark is stripped; anywhere else it stays in the text and is rejected
        by the caller.

    .PARAMETER Path
        Full path of the file.

    .EXAMPLE
        Get-TextFileContent -Path ./README.md
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$Path
    )

    $bytes = [System.IO.File]::ReadAllBytes($Path)
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        return [System.Text.Encoding]::Unicode.GetString($bytes, 2, $bytes.Length - 2)
    }
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
        return [System.Text.Encoding]::BigEndianUnicode.GetString($bytes, 2, $bytes.Length - 2)
    }

    # [Array]::IndexOf scans the whole array in .NET; an interpreted per-byte loop over the repo
    # is far too slow on Windows PowerShell 5.1 (see Get-PowerShellEncodingProblem). The whole
    # file is checked: a NUL after the first few kilobytes still means binary.
    if ([Array]::IndexOf($bytes, [byte]0) -ge 0) { return }

    $offset = if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) { 3 } else { 0 }
    $utf8 = New-Object System.Text.UTF8Encoding -ArgumentList $false, $false
    $utf8.GetString($bytes, $offset, $bytes.Length - $offset)
}

function Get-EmojiExcludePattern {
    <#
    .SYNOPSIS
        Reads the path globs that `.emoji-allow.toml` excludes from the character check.

    .DESCRIPTION
        The file holds one `exclude = [ "glob", ... ]` array. A file with an `exclude` key that
        does not parse is an error, not an empty list: silently scanning an excluded vendor tree,
        or silently exempting everything, would both hide the problem.

    .PARAMETER RepositoryRoot
        Repository root that holds `.emoji-allow.toml`.

    .EXAMPLE
        Get-EmojiExcludePattern -RepositoryRoot .
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$RepositoryRoot
    )

    $file = Join-Path -Path $RepositoryRoot -ChildPath '.emoji-allow.toml'
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { return @() }

    # Comments are removed before the grammar check, but a # inside a quoted path is content.
    $lines = foreach ($line in ([System.IO.File]::ReadAllText($file) -split "`r?`n")) {
        $inSingle = $false
        $inDouble = $false
        $cut = $line.Length
        for ($index = 0; $index -lt $line.Length; $index++) {
            $character = $line[$index]
            if ($character -eq [char]0x27 -and -not $inDouble) {
                $inSingle = -not $inSingle
            } elseif ($character -eq [char]0x22 -and -not $inSingle) {
                $inDouble = -not $inDouble
            } elseif ($character -eq [char]0x23 -and -not $inSingle -and -not $inDouble) {
                $cut = $index
                break
            }
        }
        $line.Substring(0, $cut).Trim()
    }
    $content = (@($lines) | Where-Object { $_ }) -join "`n"

    # Fail closed: one array, quoted paths separated by commas, nothing else in the file.
    $array = [regex]::Match($content, '(?s)^exclude\s*=\s*\[(.*)\]\s*$')
    if (-not $array.Success) {
        throw "$file must hold exactly one exclude = [ ... ] array and nothing else."
    }

    $body = $array.Groups[1].Value
    $quoted = '(?:"[^"\r\n]*"|''[^''\r\n]*'')'
    $grammar = '^\s*(?:' + $quoted + '\s*(?:,\s*' + $quoted + '\s*)*,?)?$'
    if ($body -notmatch $grammar) {
        throw "$file has an exclude entry that is not a quoted path."
    }

    @([regex]::Matches($body, $quoted) | ForEach-Object { $_.Value.Trim('"', "'") })
}

function Test-ExcludedPath {
    <#
    .SYNOPSIS
        True when a repository-relative path matches one of the exclude globs.

    .PARAMETER Path
        Repository-relative path, with forward slashes.

    .PARAMETER Pattern
        Glob from `.emoji-allow.toml`; `*` also matches `/`, as in PowerShell wildcards.

    .EXAMPLE
        Test-ExcludedPath -Path 'vendor/PSLogs/PSLogs.psm1' -Pattern @('vendor/*')
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$Path,

        [AllowEmptyCollection()]
        [string[]]$Pattern
    )

    foreach ($glob in $Pattern) {
        if ($Path -like $glob) { return $true }
    }
    $false
}

function Get-RejectedTextCharacter {
    <#
    .SYNOPSIS
        Finds emoji and search-hostile characters in every tracked text file.

    .DESCRIPTION
        Lists the tracked files with git, skips binaries (see Get-TextFileContent), and returns one
        object per rejected character with its path, line, column, code point and rule name.
        Typographic quotes and dashes are allowed in Markdown prose, and paths listed in
        `.emoji-allow.toml` are skipped. The scan is issue #193's check; a non-empty result fails
        Tests/TextCharacters.Tests.ps1.

    .PARAMETER RepositoryRoot
        Repository root to scan.

    .EXAMPLE
        Get-RejectedTextCharacter -RepositoryRoot .
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory)]
        [string]$RepositoryRoot
    )

    $root = (Resolve-Path -LiteralPath $RepositoryRoot -ErrorAction Stop).ProviderPath.TrimEnd('\', '/')
    $exclude = @(Get-EmojiExcludePattern -RepositoryRoot $root)

    $raw = & git -C $root ls-files -z
    if ($LASTEXITCODE -ne 0) { throw "git ls-files failed with exit code $LASTEXITCODE in '$root'." }

    foreach ($relative in @(($raw -join '') -split "`0" | Where-Object { $_ })) {
        $normalized = $relative -replace '\\', '/'
        if (Test-ExcludedPath -Path $normalized -Pattern $exclude) { continue }

        $full = Join-Path -Path $root -ChildPath $relative
        if (-not (Test-Path -LiteralPath $full -PathType Leaf)) {
            # git listed it, so it is tracked. A missing or garbled path must not be skipped: on
            # Windows PowerShell 5.1 a non-ASCII name can arrive garbled from git ls-files.
            throw "Tracked file '$relative' does not resolve under '$root'."
        }

        $text = Get-TextFileContent -Path $full
        if ($null -eq $text) { continue }

        $allowTypography = $normalized -match '\.(md|markdown)$'
        $lineNumber = 0
        foreach ($line in $text -split "`n") {
            $lineNumber++
            # Most lines are pure ASCII; skipping them keeps the scan quick on 5.1.
            if ($line -notmatch '[^\x00-\x7F]') { continue }

            $index = 0
            while ($index -lt $line.Length) {
                $codePoint = [char]::ConvertToUtf32($line, $index)
                $width = if ($codePoint -gt 0xFFFF) { 2 } else { 1 }
                $name = Get-RejectedCharacterName -CodePoint $codePoint -AllowTypography:$allowTypography
                if ($name) {
                    [pscustomobject]@{
                        Path      = $normalized
                        Line      = $lineNumber
                        Column    = $index + 1
                        CodePoint = $codePoint
                        Name      = $name
                        Message   = '{0}:{1}:{2} U+{3:X4} {4}' -f $normalized, $lineNumber, ($index + 1), $codePoint, $name
                    }
                }
                $index += $width
            }
        }
    }
}

# Vendored emoji ranges, loaded once per session (#193).
$script:EmojiData = Import-PowerShellDataFile -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'EmojiData.psd1')

function Invoke-InCleanRunspace {
    <#
    .SYNOPSIS
        Runs script text in a new runspace, as a remote target does, and returns its output.

    .DESCRIPTION
        The runspace shares no functions, variables or modules with the test, so a script block
        that depends on something defined only on the calling computer fails. Any error the code
        writes is thrown.

    .PARAMETER Stub
        Code that defines stand-ins for the platform commands. It runs first.

    .PARAMETER Script
        The script text to run.

    .PARAMETER ArgumentList
        The arguments for the script text.
    #>
    [CmdletBinding()]
    param(
        [string]$Stub = '',
        [Parameter(Mandatory = $true)][string]$Script,
        [object[]]$ArgumentList = @()
    )
    $shell = [powershell]::Create()
    try {
        $null = $shell.AddScript($Stub).AddStatement().AddScript($Script)
        foreach ($argument in $ArgumentList) { $null = $shell.AddArgument($argument) }
        $output = @($shell.Invoke())
        if ($shell.Streams.Error.Count -gt 0) { throw $shell.Streams.Error[0] }
        $output
    } finally {
        $shell.Dispose()
    }
}

function Test-CultureData {
    <#
    .SYNOPSIS
        Tells whether this host can create a culture, so a culture test can skip where it cannot.

    .DESCRIPTION
        A host in globalization-invariant mode (for example a Linux container without ICU) has
        only the invariant culture, and creating any other culture throws
        CultureNotFoundException. With DOTNET_SYSTEM_GLOBALIZATION_PREDEFINED_CULTURES_ONLY=0 a
        named culture can be created there but has no data of its own (tr-TR uppercases i as
        I), so invariant mode itself is checked first. A test that switches to a named culture
        calls this first and skips with Set-ItResult when it returns $false. CI runners have
        ICU, so the tests still run there.

    .PARAMETER Name
        The culture name, for example 'fi-FI'.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Name
    )
    if ($Name -ne '') {
        # .NET has no public flag for invariant mode; the internal one is read, and a runtime
        # without it falls through to the construction check below.
        $mode = [System.Globalization.CultureInfo].Assembly.GetType('System.Globalization.GlobalizationMode')
        $invariant = if ($mode) { $mode.GetProperty('Invariant', [System.Reflection.BindingFlags]'NonPublic, Static') }
        if ($invariant -and $invariant.GetValue($null)) { return $false }
    }
    try {
        $null = [System.Globalization.CultureInfo]::GetCultureInfo($Name)
        $true
    } catch [System.Globalization.CultureNotFoundException] {
        $false
    } catch [System.Management.Automation.MethodInvocationException] {
        if ($_.Exception.InnerException -is [System.Globalization.CultureNotFoundException]) { return $false }
        throw
    }
}

Export-ModuleMember -Function Test-CultureData, Invoke-InCleanRunspace, New-SupportPathEnvironmentMock, Get-RepoRoot, Get-TrackedScript, Resolve-ScriptUnderTest, Get-ScriptFunctionDefinition, Register-CommandStub, Remove-CommandStub, Get-PowerShellEncodingProblem, Get-Utf16ByteOrderMark, Get-RejectedCharacterName, Get-TextFileContent, Get-EmojiExcludePattern, Test-ExcludedPath, Get-RejectedTextCharacter
