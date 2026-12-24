# Tests

Pester 5 suite. Running it never executes a script under test.

## Running

```powershell
./Tests/Install-TestDependencies.ps1   # installs pinned Pester 5.6.1, PSScriptAnalyzer 1.23.0 and InvokeBuild 5.14.23
Invoke-Build Test                      # the whole suite, as CI runs it
```

The tasks live in `.build.ps1` at the repository root, and CI calls the same tasks:

| Task | What it runs |
| --- | --- |
| `Invoke-Build Deps` | The installer above, then `npm ci --prefix Tools/Lint` for the locked Markdown linter (skipped without npm) |
| `Invoke-Build Test` | Pester in a fresh `pwsh` with the pinned modules under the default Continue error preference, as CI runs it. `-Shard <name>` runs one CI shard plus `Shards.Tests.ps1`, `-TestPath` runs chosen files, `-TestResult` writes `test-results.xml`, `-Coverage` writes `coverage.xml`, and `-Edition Desktop` runs the PowerSTIG and SettingsBackup tests in Windows PowerShell 5.1 |
| `Invoke-Build Lint` | The static checks of the pre-push gate (below) |
| `Invoke-Build Full` | `Lint`, then `Test` (the default task) |
| `Invoke-Build Docs` | Regenerates the reference pages |
| `Invoke-Build Standards`, `Invoke-Build Analyze` | The layout gate, and the informational analyzer report, of the CI analyzer job |

The Pester pins are read from the parameter defaults of `Install-TestDependencies.ps1`, so they live
in one place. Dot-sourcing the installer (`. ./Tests/Install-TestDependencies.ps1`) also imports the
pinned modules into your session, for a plain `Invoke-Pester`.

The installer uses `Install-PSResource` (PSResourceGet, built into PowerShell 7.4 and later).
PowerShell 7.0 to 7.3 need the `Microsoft.PowerShell.PSResourceGet` module installed first; there is
no `Install-Module` fallback (#145).

### On macOS or Linux

The suite runs under PowerShell 7 (`pwsh`) off Windows too. From the repository root:

```sh
pwsh -NoProfile -c './Tests/Install-TestDependencies.ps1; Invoke-Build Test'
```

Windows-only commands (`Get-CimInstance`, `Get-WinEvent`, the BitLocker and ActiveDirectory
cmdlets) do not exist there, so a behavior test stubs them with `Register-CommandStub` before
mocking them (below). A test that needs real Windows behavior, not a mock, goes in its own `Describe`
with `-Skip:(-not $script:onWindows)`, set in `BeforeDiscovery` as described in the root README.

### Pre-push gate

`.gates.toml` at the repository root defines the local gate for the orchestrate gate-runner. It
runs static checks only, the same steps as `Invoke-Build Lint`: the pattern gate, `typos` over the
whole tree (`.typos.toml`), `markdownlint-cli2` over all Markdown (`**/*.[mM][dD]`,
`.markdownlint-cli2.jsonc`), the reference page drift check, the docs nav check, and `actionlint`
over the workflows. The Pester suite is not in the gate (#319): CI runs it on every pull request,
and `Invoke-Build Test` runs it locally. The `pwsh`, `typos`, `python3` and `actionlint` steps are
skipped when their tool is not on `PATH`. The Markdown step runs the locked copy that
`npm ci --prefix Tools/Lint` installs in `Tools/Lint/node_modules/.bin`, as CI does, and is skipped
when that copy is missing; a global `markdownlint-cli2` is not used. CI always runs the spelling
and Markdown checks at the versions in `.lint-tools.toml`.

### Coverage

CI writes JaCoCo line coverage of `Scripts/` and `Modules/` to `coverage.xml` in the
`test-results-powershell-7-rest` and `test-results-powershell-7-heavy` artifacts. Only the code
shards (`rest` and `heavy`) measure it: the `git-hooks` and `standards` tests run fixture
repositories, never that code. The help coverage report runs in `rest` only. To get the same
locally:

```powershell
Invoke-Build Test -Coverage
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
| `AgentReplay.Tests.ps1` | Fails when a script with the `# agent-callable` marker has no case file, or does not handle a way that an AI agent misuses it. See [Agent replay cases](#agent-replay-cases). |
| `AgentReplay.psm1` | The functions behind that test. |
| `AgentReplay/` | One case file for each marked script. Data only. |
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
| `Measure-HelpCoverage.Tests.ps1` | Tests for the root `Measure-HelpCoverage.ps1` help-coverage report, against fixture scripts written to `$TestDrive` and only parsed. |
| `Install-TestDependencies.ps1` | Installs and imports the pinned Pester, PSScriptAnalyzer and InvokeBuild versions (see Running). |
| `Install-TestDependencies.Tests.ps1` | Tests for the installer, with the install commands mocked, and for the pins and test paths `.build.ps1` reads. |
| `GitHooks.Tests.ps1` | Tests for the pre-commit hook, its installer and the shared hook helpers, in throwaway repositories under `$TestDrive`. |
| `LintTools.Tests.ps1` | Checks that `.lint-tools.toml`, the CI `text-check` job and `Tools/Lint/package.json` plus `package-lock.json` pin the same typos and markdownlint-cli2 versions. |
| `TestHelpers.psm1` | Shared helpers: `Resolve-ScriptUnderTest`, `Get-ScriptFunctionDefinition`, `Register-CommandStub`, `Remove-CommandStub`, `Get-TrackedScript`, `Get-PowerShellEncodingProblem`, `Get-RejectedTextCharacter`. |
| `TestHelpers.Tests.ps1` | Self-tests for the helpers, including proof that coverage of AST-loaded functions maps to the original file and lines. |
| `Fixtures/` | Sample scripts the self-tests load. Never run them. |
| `Unit/<Name>.Tests.ps1` | Behavior tests for one script or module, named after it (`Unit/MsiTools.Tests.ps1` covers `Modules/MsiTools`). Add each new test file to a shard list in `shards.psd1` (usually `rest`), or `Shards.Tests.ps1` fails. |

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

## Agent replay cases

`AgentReplay.Tests.ps1` replays agent misuse against every script that has the `# agent-callable`
marker (#376). It copies `Scripts/` and `Modules/` to a temporary folder and runs the script there with
`pwsh -File`. The allowed root is a new temporary folder for each case. Only the function that reads the
machine variable is replaced in the copy, so no test reads or changes that variable.

Each marked script needs one file, `AgentReplay/<ScriptName>.psd1`:

```powershell
@{
    Script    = 'Scripts/Demo/New-ProjectFolder.ps1'
    Folder    = @('data')
    Text      = @{ 'data/list.txt' = 'one' }
    Argument  = @{ Path = '{root}/data' }
    OtherPlan = @{ Path = '{root}/data/other' }
    NoOverCap = 'The script always plans two items.'
}
```

| Key | Meaning |
| --- | --- |
| `Script` | The path from the repository root. |
| `Folder`, `Text` | Optional. Folders and text files to create in the root before each case. |
| `Argument` | Parameters of a run that has something to change. A value that starts with `{root}` gets the path of the root. For a switch, `$true` gives it and `$false` leaves it out. |
| `OtherPlan` | Changes to `Argument` that give another plan, for the stale token case. |
| `OverCap` | Changes to `Argument` that give more items than `MaxItem`. |
| `NoOverCap` | Use it in place of `OverCap` when no input can do that. The reason why. |

The bad paths and values come from the script's own `-Describe` output, so a new path or whole number
parameter is covered without a change here. A script needs at least one parameter of type `path`. A
parameter that gets a `{root}` value must have that type, or the test fails.

Every root also holds an entry named `link` that points outside, so give the script a folder below the
root, not the root itself. Changes to files, folders, links and their attributes are seen, in the root,
next to it and in the copy of the scripts, but not changes to access rights. Only `Scripts/`, `Modules/` and the script's own folder are copied, so a script cannot
load a file from another folder.

The replay runs the real script with the rights of the person who starts it. A script that breaks the
contract can write outside the temporary folder, so read a script before you run its replay. Programs
that the script leaves running are ended after each run. On Linux and macOS that needs Perl, which both
have.
