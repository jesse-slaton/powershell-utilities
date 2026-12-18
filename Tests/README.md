# Tests

Pester 5 suite. Running it never executes a script under test.

## Running

```powershell
. ./Tests/Install-TestDependencies.ps1   # installs and imports pinned Pester 5.6.1 and PSScriptAnalyzer 1.23.0
Invoke-Pester ./Tests
```

The installer uses `Install-PSResource` (PSResourceGet, built into PowerShell 7.4 and later).
PowerShell 7.0 to 7.3 need the `Microsoft.PowerShell.PSResourceGet` module installed first; there is
no `Install-Module` fallback (#145).

### On macOS or Linux

The suite runs under PowerShell 7 (`pwsh`) off Windows too. From the repository root:

```sh
pwsh -NoProfile -c '. ./Tests/Install-TestDependencies.ps1; Invoke-Pester ./Tests -Output Detailed'
```

Windows-only commands (`Get-CimInstance`, `Get-WinEvent`, the BitLocker and ActiveDirectory
cmdlets) do not exist there, so a behavior test stubs them with `Register-CommandStub` before
mocking them (below). A test that needs real Windows behavior, not a mock, goes in its own `Describe`
with `-Skip:(-not $script:onWindows)`, set in `BeforeDiscovery` as described in the root README.

### Pre-push gate

`.gates.toml` at the repository root defines the local gate for the orchestrate gate-runner:
the whole Pester suite (exits non-zero on any failed test), `typos` over the whole tree
(`.typos.toml`), `markdownlint-cli2` over all Markdown (`**/*.[mM][dD]`, `.markdownlint-cli2.jsonc`),
and `actionlint` over the workflows. The `pwsh`, `typos` and `actionlint` steps are skipped when
their tool is not on `PATH`. The Markdown step runs the locked copy that
`npm ci --prefix Tools/Lint` installs in `Tools/Lint/node_modules/.bin`, as CI does, and is skipped
when that copy is missing; a global `markdownlint-cli2` is not used. CI always runs the spelling
and Markdown checks at the versions in `.lint-tools.toml`.

### Coverage

CI writes JaCoCo line coverage of `Scripts/` and `Modules/` to `coverage.xml` in the
`test-results-powershell-7-rest` artifact. Only the `rest` shard measures it: the `git-hooks`
and `standards` tests run fixture repositories, never that code. To get the same locally:

```powershell
$config = New-PesterConfiguration
$config.Run.Path = './Tests'
$config.CodeCoverage.Enabled = $true
$config.CodeCoverage.Path = @('./Scripts', './Modules')
$config.CodeCoverage.OutputFormat = 'JaCoCo'
$config.CodeCoverage.OutputPath = 'coverage.xml'
Invoke-Pester -Configuration $config
```

Functions loaded with `Get-ScriptFunctionDefinition` keep the script's path and line numbers,
so their coverage is reported against the real script.

### PowerShell 7 compatibility

`PSScriptAnalyzerSettings.psd1` at the repository root enables `PSUseCompatibleSyntax`,
`PSUseCompatibleCommands` and `PSUseCompatibleTypes` against the PowerShell 7 on Windows profile, so
7.x problems show up on any OS. CI reports the findings in an informational step; the comment at the
top of the settings file shows the local command.

## Layout

| File | Purpose |
| --- | --- |
| `Smoke.Tests.ps1` | For every tracked `.ps1`/`.psm1` under `Scripts/` and `Modules/`: parses with no syntax errors, and has no PSScriptAnalyzer `Error`-severity findings. The file list comes from `git ls-files`, so new scripts are covered automatically. |
| `RemoteTargetScripts.Tests.ps1` | Fails when a script in its table that changes remote targets opens or closes sessions wrongly, does not send `-WhatIf` or `-Confirm` to the target, does not name the target in the preview, or leaves out a function it needs there. |
| `RemoteTargetFunctions.Tests.ps1` | The same checks for functions that take the target parameters themselves, in files that only define functions: fails when a function in its table opens or closes sessions wrongly, sends arguments that are not its own, sends piped input in more than one call, does not send `-WhatIf` or `-Confirm`, imports the RemoteTarget module without a target, leaves out a function it needs on the target, or sends text that does not run under strict mode. |
| `Repository.Tests.ps1` | Fails when a `Tests/Unit/<Name>.Tests.ps1` has no matching script or module, or when a file in `Tests/` is missing from this table. |
| `Modules.Tests.ps1` | For every `Modules/<Name>/`: follows the module layout standard in the root README, passes `Test-ModuleManifest`, imports, and exports exactly what its manifest declares. |
| `ConfirmCannotAsk.Tests.ps1` | Fails when a script in its table makes its change although a non-interactive `-Confirm` could not ask, with any of the four `-ErrorAction` values. |
| `Encoding.Tests.ps1` | Every tracked `.ps1`, `.psm1` and `.psd1` is valid UTF-8 (never UTF-16), with no stray control characters. Reads bytes only. |
| `Standards.Tests.ps1` | Runs the layout rules over the tree and proves each rule still flags a bad fixture and accepts a clean one. Calls `Test-PowerShellStandards.ps1`. |
| `Test-PowerShellStandards.ps1` | The layout gate (STANDARDS rules 2, 10 and 12): the PSScriptAnalyzer rules plus the blank-line-run, CRLF and final-newline checks, compared with `StandardsBaseline.psd1` in both directions. Also run by the CI analyzer job. |
| `StandardsBaseline.psd1` | The layout violations that predate the gate, one entry per file and rule. The gate fails on an unlisted violation and on a stale entry, so it only shrinks. |
| `NestedHelpersBaseline.psd1` | Known functions nested inside other functions that the help coverage scan does not grade, one `EnclosingFunction/NestedFunction` entry per definition. New nested helpers fail the scan until moved to `Private/`, and an entry that matches nothing fails it as stale. |
| `PatternPolicy.Tests.ps1` | Tests for `Tools/Test-ScriptPatterns.ps1`: every rule (failing and passing fixture), suppression with and without a reason, the TOML subset, glob matching and the shrinking baseline. Parses fixtures, never runs them. |
| `Shards.Tests.ps1` | Shard coverage check for the PowerShell 7 Pester CI job: every test file is in exactly one list in `shards.psd1`, the workflow matrix matches the shard names, and each check has a planted fixture. Runs in every shard and is not listed in `shards.psd1`. |
| `shards.psd1` | Shard names and explicit test path lists the PowerShell 7 Pester CI job passes to `Invoke-Pester`. Data only. |
| `TextCharacters.Tests.ps1` | Every tracked text file is free of emoji, zero-width and bidirectional controls, no-break spaces, stray byte-order marks, and typographic quotes or dashes outside Markdown prose. Emoji ranges come from `EmojiData.psd1`; `.emoji-allow.toml` lists vendored exceptions. |
| `EmojiData.psd1` | Unicode emoji ranges vendored from `emoji-data.txt` 17.0, with the source URL and version. Data only. |
| `ReferenceDocs.Tests.ps1` | Tests for the reference page generator in `Tools/Docs/` against fixture repositories in `$TestDrive` that are only parsed: page output, escaping, syntax lines, the nav block, the drift check and its exit codes, and the first-`.LINK` check and its `-FixLinks` fix. Also checks that every `.EXAMPLE` in this repository passes only parameters its command declares. |
| `Analyze-HelpCoverage.Tests.ps1` | Tests for the root `Analyze-HelpCoverage.ps1` help-coverage report, against fixture scripts written to `$TestDrive` and only parsed. |
| `Install-TestDependencies.ps1` | Installs and imports the pinned Pester and PSScriptAnalyzer versions (see Running). |
| `Install-TestDependencies.Tests.ps1` | Tests for the installer, with the install commands mocked. |
| `GitHooks.Tests.ps1` | Tests for the pre-commit hook, its installer and the shared hook helpers, in throwaway repositories under `$TestDrive`. |
| `LintTools.Tests.ps1` | Checks that `.lint-tools.toml`, the CI `text-check` job and `Tools/Lint/package.json` plus `package-lock.json` pin the same typos and markdownlint-cli2 versions. |
| `TestHelpers.psm1` | Shared helpers: `Resolve-ScriptUnderTest`, `Get-ScriptFunctionDefinition`, `Register-CommandStub`, `Remove-CommandStub`, `Get-TrackedScript`, `Get-PowerShellEncodingProblem`, `Get-RejectedTextCharacter`. |
| `TestHelpers.Tests.ps1` | Self-tests for the helpers, including proof that coverage of AST-loaded functions maps to the original file and lines. |
| `Fixtures/` | Sample scripts the self-tests load. Never run them. |
| `Unit/<Name>.Tests.ps1` | Behavior tests for one script or module, named after it (`Unit/MsiTools.Tests.ps1` covers `Modules/MsiTools`). Add each new test file to the `rest` list in `shards.psd1`, or `Shards.Tests.ps1` fails. |

## Writing a behavior test

Never dot-source or call a script under test directly. Many scripts change machine state at
top level (registry, network adapters, services). Load only its functions from the AST:

```powershell
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    . (Get-ScriptFunctionDefinition -Path (Resolve-ScriptUnderTest -Name $PSCommandPath))
}

Describe 'Get-Something' {
    It 'returns one object per adapter' {
        Mock Get-CimInstance { @([pscustomobject]@{ Index = 1 }, [pscustomobject]@{ Index = 2 }) }
        (Get-Something).Count | Should -Be 2
    }
}
```

### Stubbing Windows-only commands

`Mock` needs the command to exist. `Register-CommandStub` defines a global placeholder for each
named command that `Get-Command` cannot find, and leaves real commands alone, so on Windows the
test mocks the real cmdlet. Call it before loading the functions:

```powershell
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-CimInstance -Parameter ClassName, Filter, ComputerName
    Register-CommandStub -Name Get-BitLockerVolume -Parameter MountPoint
    . (Get-ScriptFunctionDefinition -Path (Resolve-ScriptUnderTest -Name $PSCommandPath))
}

AfterAll {
    Remove-CommandStub -Name Get-CimInstance, Get-BitLockerVolume
}

It 'reads only network adapters' {
    Mock Get-CimInstance { @() } -ParameterFilter { $ClassName -eq 'Win32_NetworkAdapter' }
    # ...
}
```

- Declare every parameter the code passes by name or that a `-ParameterFilter` reads; Pester
  copies the stub's parameters into the mock. `-Parameter` declares value parameters, bound by
  position in the order given; `-Switch` declares switches. Other arguments are accepted and ignored.
- A stub that runs without a mock throws, so a missing `Mock` fails the test instead of returning nothing.
- Registering the same name again replaces an earlier stub (never a real command) with the new parameters.
- For a command that takes pipeline input, name that parameter: `-Parameter Identity -PipelineParameter Identity`
  lets `'bob' | Remove-ADUser` reach the mock. Common parameter names (`Verbose`, `ErrorAction`, ...) are rejected.
- Stubs are global and outlive the file. Remove them in `AfterAll` with `Remove-CommandStub` (it only ever
  removes stubs), so a later file cannot pass only because this one stubbed a command it forgot to stub.

When two tracked scripts share a name, pass the folder: `Resolve-ScriptUnderTest -Name $PSCommandPath -Category ActiveDirectory`.

The exception: a script that takes remote targets may be called (`& $script:ScriptPath -ComputerName ...`)
to test how it opens sessions and what it sends. Mock `New-PSSession`, `Get-PSSession`, `Remove-PSSession`,
`Test-SshRemotingSupport` and `Invoke-Command` with `-ModuleName RemoteTarget` first, or replace
`Invoke-ScriptOnTarget`, so nothing connects and nothing runs on a target. Call a script without a target
only when every system call it makes is mocked and it writes nothing outside `$TestDrive`.

If a script keeps its logic in top-level code, the minimal refactor is to move that logic into a
function and call it from the bottom of the script. The test then loads the function as above.

Rules:

- Mock every registry, CIM/WMI, network, service and process call. Confine file effects to `$TestDrive`.
- A test that is not written yet is marked pending with `Set-ItResult -Pending -Because '...'`, never `$true | Should -Be $true`.
- Tests that need a vendor agent or Windows-only COM class go in their own `Describe` with
  `-Skip:(-not $script:onWindows)`, where `$script:onWindows = $env:OS -eq 'Windows_NT'` is set in
  `BeforeDiscovery` (Pester 5 `-Skip` takes no reason; see the root README).
