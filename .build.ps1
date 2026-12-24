#Requires -Version 7.0

<#
.SYNOPSIS
    Invoke-Build tasks for this repository: install the pinned tools, lint, test and build the
    reference pages. CI calls the same tasks.

.DESCRIPTION
    The one entry point for the checks a contributor runs and CI runs (#319). Run it from any
    folder in the repository with Invoke-Build, which Tests/Install-TestDependencies.ps1
    installs at its pinned version:

    - Deps: installs the pinned Pester, PSScriptAnalyzer and InvokeBuild modules, and the locked
      markdownlint-cli2 (npm ci --prefix Tools/Lint) when npm is installed.
    - Lint: the static checks of the push gate in .gates.toml (Patterns, Typos, Markdown,
      ReferenceDocs, DocsNav, Actionlint). Each one is also a task of its own.
    - Test: the Pester suite in a fresh PowerShell process, with the pinned Pester and
      PSScriptAnalyzer under the default Continue error preference, as CI runs it. A failed
      test still makes the task exit non-zero.
    - Docs: regenerates the reference pages from comment-based help.
    - Full (the default): Lint, then Test.
    - Standards and Analyze: the layout gate and the informational analyzer report of the CI
      analyzer job.

    Lint skips a step whose tool is not installed (typos, actionlint, Python, the locked
    markdownlint-cli2) with a warning, as the push gate does; -RequireTools makes a missing tool
    fail instead, which is how CI runs it. The strict documentation site build stays in the Docs
    workflow, because it needs the hashed Python environment.

    The tasks use the Invoke-Build words task and exec, which take positional arguments the way
    the Pester DSL does.

.PARAMETER Shard
    Test runs one shard of Tests/shards.psd1, plus Tests/Shards.Tests.ps1, as the PowerShell 7
    CI matrix does. Empty runs the whole suite.

.PARAMETER TestPath
    Test runs these test files instead of the whole suite or a shard.

.PARAMETER Edition
    Core (the default) runs Pester in the PowerShell 7 that runs this build. Desktop runs the
    PowerSTIG script and SettingsBackup tests in Windows PowerShell 5.1
    (powershell.exe), as the CI 5.1 job does; Windows only.

.PARAMETER TestResult
    Test writes JUnit results to test-results.xml.

.PARAMETER Coverage
    Test writes JaCoCo line coverage of Scripts/ and Modules/ to coverage.xml.

.PARAMETER BaselineBase
    Patterns reads the pattern baseline from this commit as well, as the CI pattern check does
    for a pull request.

.PARAMETER RequireTools
    A Lint step whose tool is missing fails instead of being skipped.

.EXAMPLE
    Invoke-Build Full

    Runs the static checks, then the whole Pester suite.

.EXAMPLE
    Invoke-Build Test -Shard rest -TestResult -Coverage

    Runs the rest shard with JUnit results and coverage, as the CI rest shard does.

.EXAMPLE
    Invoke-Build Test -TestPath ./Tests/Install-TestDependencies.Tests.ps1

    Runs one test file.

.NOTES
    Run ./Tests/Install-TestDependencies.ps1 once first to get InvokeBuild itself; after that,
    Invoke-Build Deps keeps every pinned tool current.
#>
[CmdletBinding()]
param(
    [string]$Shard = '',
    [string[]]$TestPath = @(),
    [ValidateSet('Core', 'Desktop')]
    [string]$Edition = 'Core',
    [switch]$TestResult,
    [switch]$Coverage,
    [string]$BaselineBase = '',
    [switch]$RequireTools
)

Set-StrictMode -Version 3.0

# The PowerShell 7 that runs this build. The checks run in child processes of it, so a script
# that ends with exit cannot end the build, and the Pester run starts from a clean session.
# Resolve from $PSHOME so PowerShell 7.0 and 7.1 work too (Environment.ProcessPath needs .NET 6).
$pwshPath = Join-Path -Path $PSHOME -ChildPath $(if ($IsWindows) { 'pwsh.exe' } else { 'pwsh' })

# The Windows PowerShell 5.1 job runs only these files (#145); the rest of the suite is
# PowerShell 7 only.
$desktopTestPath = @('./Tests/Unit/Invoke-PowerStigAudit.Tests.ps1', './Tests/Unit/Set-DisaStigSettings.Tests.ps1', './Tests/Unit/SettingsBackup.Tests.ps1')

function Get-PinnedModuleVersion {
    <#
    .SYNOPSIS
        Reads a pinned version from the default of a parameter of Tests/Install-TestDependencies.ps1,
        so the pins live in one place.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ParameterName)

    $path = Join-Path -Path $BuildRoot -ChildPath 'Tests/Install-TestDependencies.ps1'
    $tokens = $null
    $errors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
    $parameter = @($ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq $ParameterName })
    if ($parameter.Count -ne 1 -or $parameter[0].DefaultValue -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) {
        throw "Cannot read the pinned $ParameterName default from $path."
    }
    [string]$parameter[0].DefaultValue.Value
}

function Get-TestRunPath {
    <#
    .SYNOPSIS
        Returns the test files Test runs: -TestPath, the Desktop list, one shard plus
        Tests/Shards.Tests.ps1, or the whole Tests folder.
    #>
    [CmdletBinding()]
    param()

    if ($TestPath.Count -gt 0) {
        return $TestPath
    }
    if ($Edition -eq 'Desktop') {
        return $desktopTestPath
    }
    if (-not $Shard) {
        return @('./Tests')
    }
    $shardData = Import-PowerShellDataFile -Path (Join-Path -Path $BuildRoot -ChildPath 'Tests/shards.psd1')
    $match = @($shardData.Shards | Where-Object { $_.Name -eq $Shard })
    if ($match.Count -ne 1) {
        throw "Expected one shard named '$Shard' in Tests/shards.psd1, found $($match.Count)."
    }
    $paths = @($match[0].Paths)
    $missing = @($paths | Where-Object { -not (Test-Path -LiteralPath (Join-Path -Path $BuildRoot -ChildPath $_) -PathType Leaf) })
    if ($missing.Count -gt 0) {
        throw "Tests/shards.psd1 lists test files that do not exist: $($missing -join ', ')"
    }
    # Tests/Shards.Tests.ps1 runs in every shard, so it cannot fall out of CI by being left out
    # of Tests/shards.psd1 (it must not be listed there).
    @('./Tests/Shards.Tests.ps1') + $paths
}

function Invoke-PesterProcess {
    <#
    .SYNOPSIS
        Runs Pester in a child PowerShell 7 or Windows PowerShell 5.1 process with the given
        settings, and fails when a test fails or a listed file runs no tests.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Executable,
        [Parameter(Mandatory)][hashtable]$Setting
    )

    # Windows PowerShell 5.1 syntax only: Desktop runs this text in powershell.exe.
    $runner = {
        param([string]$SettingsPath)
        # Default Continue, not Stop: CI runs the suite this way, and Stop breaks the
        # Microsoft.PowerShell.Archive import under the invariant-globalization container.
        $settings = Get-Content -LiteralPath $SettingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($settings.ModulePath) {
            $env:PSModulePath = $settings.ModulePath + [System.IO.Path]::PathSeparator + $env:PSModulePath
        }
        Import-Module -Name Pester -RequiredVersion $settings.PesterVersion
        if ($settings.ScriptAnalyzerVersion) {
            Import-Module -Name PSScriptAnalyzer -RequiredVersion $settings.ScriptAnalyzerVersion
        }
        $config = New-PesterConfiguration
        $config.Run.Path = [string[]]$settings.Paths
        $config.Run.Exit = $false
        $config.Run.PassThru = $true
        $config.Output.Verbosity = $settings.Verbosity
        if ($settings.TestResult) {
            $config.TestResult.Enabled = $true
            $config.TestResult.OutputFormat = 'JUnitXml'
            $config.TestResult.OutputPath = 'test-results.xml'
        }
        if ($settings.Coverage) {
            $config.CodeCoverage.Enabled = $true
            $config.CodeCoverage.Path = @('./Scripts', './Modules')
            $config.CodeCoverage.OutputFormat = 'JaCoCo'
            $config.CodeCoverage.OutputPath = 'coverage.xml'
        }
        $result = Invoke-Pester -Configuration $config
        if ($settings.RequireTestsPerPath) {
            foreach ($path in $settings.Paths) {
                $container = @($result.Containers | Where-Object { $_.Item.FullName -like ('*' + (Split-Path -Leaf $path)) })
                if ($container.Count -eq 0 -or $container[0].TotalCount -eq 0) {
                    Write-Error "No tests ran in $path." -ErrorAction Continue
                    exit 1
                }
            }
        }
        if ($result.Result -ne 'Passed') {
            exit 1
        }
        exit 0
    }

    # The runner and its settings travel in files: a shard's path list can pass the length limit
    # of a command line, and -EncodedCommand would print the host output as CLIXML.
    $stem = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath "psu-pester-$PID-$([guid]::NewGuid().ToString('N'))"
    $settingsPath = "$stem.json"
    $runnerPath = "$stem.ps1"
    $policy = if ($IsWindows) { @('-ExecutionPolicy', 'Bypass') } else { @() }
    try {
        [System.IO.File]::WriteAllText($settingsPath, ($Setting | ConvertTo-Json -Depth 3))
        [System.IO.File]::WriteAllText($runnerPath, $runner.ToString())
        exec { & $Executable -NoProfile -NonInteractive @policy -File $runnerPath $settingsPath }
    } finally {
        [System.IO.File]::Delete($settingsPath)
        [System.IO.File]::Delete($runnerPath)
    }
}

function Invoke-OptionalTool {
    <#
    .SYNOPSIS
        Runs a native check when its tool is installed. A missing tool is skipped with a
        warning, or fails under -RequireTools.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Command,
        [Parameter(Mandatory)][scriptblock]$Run
    )

    if (-not $Command) {
        if ($RequireTools) {
            throw "$Name is not installed. Run Invoke-Build Deps, or install it (see docs/guides/contributing.md)."
        }
        Write-Warning "$Name is not installed; skipped."
        return
    }
    exec $Run
}

function Get-ToolPath {
    <#
    .SYNOPSIS
        Returns the path of the first of the named commands that exists, or an empty string.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$Name)

    foreach ($candidate in $Name) {
        # A missing tool is the expected case for an optional step, not an error.
        $command = Get-Command -Name $candidate -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($command) {
            return $command.Source
        }
    }
    ''
}

# Synopsis: Install the pinned Pester, PSScriptAnalyzer and InvokeBuild, and the locked markdownlint-cli2.
task Deps {
    exec { & $pwshPath -NoProfile -NonInteractive -File ./Tests/Install-TestDependencies.ps1 }
    $npmPath = Get-ToolPath -Name 'npm'
    Invoke-OptionalTool -Name 'npm (for the locked markdownlint-cli2)' -Command $npmPath -Run {
        & $npmPath ci --prefix Tools/Lint --ignore-scripts --no-audit --no-fund
    }
}

# Synopsis: The AST pattern rules in .pattern-gate.toml (Tools/Test-ScriptPatterns.ps1).
task Patterns {
    if ($BaselineBase) {
        exec { & $pwshPath -NoProfile -NonInteractive -File ./Tools/Test-ScriptPatterns.ps1 -BaselineBase $BaselineBase }
    } else {
        exec { & $pwshPath -NoProfile -NonInteractive -File ./Tools/Test-ScriptPatterns.ps1 }
    }
}

# Synopsis: Spelling in every text file (typos, .typos.toml).
task Typos {
    $typosPath = Get-ToolPath -Name 'typos'
    Invoke-OptionalTool -Name 'typos' -Command $typosPath -Run { & $typosPath --config .typos.toml --format brief }
}

# Synopsis: Markdown structure (the locked markdownlint-cli2, .markdownlint-cli2.jsonc).
task Markdown {
    # npm writes a .cmd shim on Windows; a global markdownlint-cli2 is never used, because it
    # bypasses the lock file.
    $shim = if ($IsWindows) { 'markdownlint-cli2.cmd' } else { 'markdownlint-cli2' }
    $markdownlintPath = Join-Path -Path $BuildRoot -ChildPath "Tools/Lint/node_modules/.bin/$shim"
    if (-not (Test-Path -LiteralPath $markdownlintPath -PathType Leaf)) {
        $markdownlintPath = ''
    }
    Invoke-OptionalTool -Name 'markdownlint-cli2 (npm ci --prefix Tools/Lint)' -Command $markdownlintPath -Run {
        & $markdownlintPath '**/*.[mM][dD]'
    }
}

# Synopsis: The reference pages match the comment-based help.
task ReferenceDocs {
    exec { & $pwshPath -NoProfile -NonInteractive -File ./Tools/Docs/Build-ReferenceDocs.ps1 -Check }
}

# Synopsis: The docs nav check and its unit tests.
task DocsNav {
    $pythonPath = Get-ToolPath -Name 'python3', 'python'
    Invoke-OptionalTool -Name 'Python 3' -Command $pythonPath -Run { & $pythonPath -m unittest Tools/Docs/check_docs_nav.py }
    if ($pythonPath) {
        exec { & $pythonPath Tools/Docs/check_docs_nav.py }
    }
}

# Synopsis: The GitHub Actions workflow files (actionlint).
task Actionlint {
    $actionlintPath = Get-ToolPath -Name 'actionlint'
    Invoke-OptionalTool -Name 'actionlint' -Command $actionlintPath -Run { & $actionlintPath }
}

# Synopsis: The static checks of the push gate.
task Lint Patterns, Typos, Markdown, ReferenceDocs, DocsNav, Actionlint

# Synopsis: The Pester suite (or -Shard, -TestPath, -Edition Desktop), as CI runs it.
task Test {
    $setting = @{
        Paths                 = @(Get-TestRunPath)
        PesterVersion         = Get-PinnedModuleVersion -ParameterName 'PesterVersion'
        ScriptAnalyzerVersion = Get-PinnedModuleVersion -ParameterName 'ScriptAnalyzerVersion'
        Verbosity             = if ($Shard -or $TestPath.Count -gt 0 -or $Edition -eq 'Desktop') { 'Detailed' } else { 'Normal' }
        TestResult            = [bool]$TestResult
        Coverage              = [bool]$Coverage
        RequireTestsPerPath   = $false
        ModulePath            = ''
    }
    $executable = $pwshPath
    if ($Edition -eq 'Desktop') {
        if (-not $IsWindows) {
            throw 'Edition Desktop needs Windows PowerShell 5.1, which only exists on Windows.'
        }
        # The modules were installed by PowerShell 7 for the current user; Windows PowerShell
        # 5.1 does not search that folder on its own. PSScriptAnalyzer is not loaded there.
        $executable = 'powershell.exe'
        $setting.ScriptAnalyzerVersion = ''
        $setting.RequireTestsPerPath = $true
        $setting.ModulePath = Join-Path -Path ([System.Environment]::GetFolderPath('MyDocuments')) -ChildPath 'PowerShell\Modules'
    }
    Invoke-PesterProcess -Executable $executable -Setting $setting
}

# Synopsis: Regenerate the reference pages from comment-based help.
task Docs {
    exec { & $pwshPath -NoProfile -NonInteractive -File ./Tools/Docs/Build-ReferenceDocs.ps1 }
}

# Synopsis: The layout rules of STANDARDS.md against Tests/StandardsBaseline.psd1.
task Standards {
    exec { & $pwshPath -NoProfile -NonInteractive -File ./Tests/Test-PowerShellStandards.ps1 }
}

# Synopsis: PSScriptAnalyzer warnings and compatibility findings (informational; never fails on a finding).
task Analyze {
    $scriptAnalyzerVersion = Get-PinnedModuleVersion -ParameterName 'ScriptAnalyzerVersion'
    Import-Module -Name PSScriptAnalyzer -RequiredVersion $scriptAnalyzerVersion
    # The settings leave out the rules that are turned off. The enforced ones are in the Standards task.
    $warnings = @('./Scripts', './Modules', './Tools' | ForEach-Object { Invoke-ScriptAnalyzer -Path $_ -Recurse -Severity Warning -Settings ./PSScriptAnalyzerSettings.psd1 })
    "$($warnings.Count) warnings"
    $warnings | Sort-Object -Property ScriptName, Line | Format-Table -AutoSize -Property ScriptName, Line, RuleName, Message | Out-String -Width 400
    $rules = 'PSUseCompatibleSyntax', 'PSUseCompatibleCommands', 'PSUseCompatibleTypes'
    $compatibility = @('./Scripts', './Modules' | ForEach-Object { Invoke-ScriptAnalyzer -Path $_ -Recurse -Settings ./PSScriptAnalyzerSettings.psd1 -IncludeRule $rules })
    "$($compatibility.Count) compatibility findings"
    $compatibility | Sort-Object -Property ScriptName, Line | Format-Table -AutoSize -Property ScriptName, Line, RuleName, Message | Out-String -Width 400
}

# Synopsis: Lint, then Test.
task Full Lint, Test

# Synopsis: The default task: Full.
task . Full
