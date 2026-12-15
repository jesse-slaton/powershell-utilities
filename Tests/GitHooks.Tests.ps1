#Requires -Version 5.1
Set-StrictMode -Version 3.0
# Tests for the repository git hooks (issue #242). Every test works in a throwaway repository
# under $TestDrive with an isolated global git config, so no hook is ever installed into a real
# repository and the user's own global hooks never run. The hooks are run by a child pwsh.

BeforeAll {
    $script:SourceRoot = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath '..')).ProviderPath
    # A missing interpreter is reported by the throw below.
    if (-not (Get-Command -Name pwsh -CommandType Application -ErrorAction SilentlyContinue)) {
        throw 'pwsh (PowerShell 7) must be on PATH: the git hooks run under it.'
    }
    # A missing git is reported by the throw below.
    if (-not (Get-Command -Name git -CommandType Application -ErrorAction SilentlyContinue)) {
        throw 'git must be on PATH.'
    }

    # Isolate git: an empty global config and no system config. The real global core.hooksPath
    # (and its credential scan) must not run for the throwaway repositories.
    $script:SavedEnv = @{
        GIT_CONFIG_GLOBAL = $env:GIT_CONFIG_GLOBAL
        GIT_CONFIG_NOSYSTEM = $env:GIT_CONFIG_NOSYSTEM
        TYPOS_BIN = $env:TYPOS_BIN
        MARKDOWNLINT_CLI2_BIN = $env:MARKDOWNLINT_CLI2_BIN
        PROSE_TOOLING_DIR = $env:PROSE_TOOLING_DIR
        PROSE_TOOLING_PYTHON = $env:PROSE_TOOLING_PYTHON
        STUB_PROSE_EXIT = $env:STUB_PROSE_EXIT
        PSU_HOOK_NO_PATH_LOOKUP = $env:PSU_HOOK_NO_PATH_LOOKUP
        PROSE_LINT_SERVER = $env:PROSE_LINT_SERVER
        HTTP_PROXY = $env:HTTP_PROXY
        PSU_HOOK_TEST_BARRIER = $env:PSU_HOOK_TEST_BARRIER
        PSU_HOOK_TEST_LOCK_BARRIER = $env:PSU_HOOK_TEST_LOCK_BARRIER
        PSU_HOOK_TEST_SIDECAR_BARRIER = $env:PSU_HOOK_TEST_SIDECAR_BARRIER
        PSU_HOOK_TEST_MODE_BARRIER = $env:PSU_HOOK_TEST_MODE_BARRIER
    }
    $script:GlobalConfig = Join-Path -Path $TestDrive -ChildPath 'global.gitconfig'
    Set-Content -LiteralPath $script:GlobalConfig -Value '' -Encoding ascii
    $env:GIT_CONFIG_GLOBAL = $script:GlobalConfig
    $env:GIT_CONFIG_NOSYSTEM = '1'

    $script:RepoCounter = 0

    # Stand-ins for typos, markdownlint-cli2 and the prose-tooling Python, so the tests run the same
    # on CI runners that have none of them. They are PowerShell scripts: the hook runs them with the
    # call operator, which works for a .ps1 on Windows and macOS alike. The stub typos flags the
    # word 'MISSPELLED' in each file named by --file-list; the stub markdownlint flags a line reading
    # 'BROKEN-MD' in any .md file under the current directory; the stub Python exits with
    # $env:STUB_PROSE_EXIT (default 0) and records its arguments beside itself.
    $script:StubDir = Join-Path -Path $TestDrive -ChildPath 'stubs'
    [void](New-Item -ItemType Directory -Path $script:StubDir)
    [System.IO.File]::WriteAllText((Join-Path -Path $script:StubDir -ChildPath 'typos.ps1'), @'
if ($args -contains '--version') { 'typos-cli 1.53.0'; exit 0 }
if ($env:OS -ne 'Windows_NT') {
    $modeText = & stat -c '%a' . 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $modeText) { $modeText = & stat -f '%Lp' . 2>$null }
    if ($modeText) { [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot 'typos-tree-mode.txt'), [string]@($modeText)[0]) }
}
$list = $args[[array]::IndexOf($args, '--file-list') + 1]
[System.IO.File]::WriteAllText((Join-Path $PSScriptRoot 'typos-args.txt'), ($args -join '|'))
[System.IO.File]::WriteAllText((Join-Path $PSScriptRoot 'typos-list.txt'), [System.IO.File]::ReadAllText($list))
$cfg = Join-Path (Get-Location).Path '.typos.toml'
if (Test-Path -LiteralPath $cfg) { [System.IO.File]::WriteAllText((Join-Path $PSScriptRoot 'typos-config.txt'), [System.IO.File]::ReadAllText($cfg)) }
$bad = $false
foreach ($f in [System.IO.File]::ReadAllLines($list)) {
    if ($f -eq '-') { '-:1:1: error: stdin is not a path'; exit 2 }
    if ($f -and ([System.IO.File]::ReadAllText((Join-Path (Get-Location).Path $f)) -match 'MISSPELLED')) { "${f}:1:1: error: MISSPELLED flagged"; $bad = $true }
}
if ($bad) { exit 2 }
exit 0
'@)
    [System.IO.File]::WriteAllText((Join-Path -Path $script:StubDir -ChildPath 'markdownlint.ps1'), @'
if ($args -contains '--version') { 'markdownlint-cli2 v0.18.1 (markdownlint v0.38.0)'; exit 0 }
$bad = $false
[System.IO.File]::WriteAllText((Join-Path $PSScriptRoot 'mdl-args.txt'), ($args -join '|'))
[System.IO.File]::WriteAllText((Join-Path $PSScriptRoot 'mdl-config.txt'), [string](Test-Path -LiteralPath '.markdownlint-cli2.jsonc'))
# Honour the glob case-sensitively, as the real tool does: '**/*.md' means a lowercase extension only.
$ext = ($args[0] -replace '^\*\*/\*\.', '')
foreach ($f in (Get-ChildItem -Path . -Recurse -File | Where-Object { $_.Name -cmatch ('\.' + $ext + '$') })) {
    if ((Get-Content -LiteralPath $f.FullName -Raw) -match '(?m)^BROKEN-MD') { ($f.FullName.Substring((Get-Location).Path.Length + 1) -replace '\\', '/') + ':1 MD000/stub broken markdown'; $bad = $true }
}
if ($bad) { exit 1 }
exit 0
'@)
    [System.IO.File]::WriteAllText((Join-Path -Path $script:StubDir -ChildPath 'python.ps1'), @'
[System.IO.File]::WriteAllText((Join-Path $PSScriptRoot 'prose-args.txt'), ($args -join '|'))
[System.IO.File]::WriteAllText((Join-Path $PSScriptRoot 'prose-env.txt'), (('HTTP_PROXY', 'HTTPS_PROXY', 'ALL_PROXY', 'http_proxy', 'NO_PROXY') | ForEach-Object { "$_=" + [System.Environment]::GetEnvironmentVariable($_) }) -join '|')
'prose stub output'
if ($env:STUB_PROSE_EXIT) { exit ([int]$env:STUB_PROSE_EXIT) }
exit 0
'@)
    $script:FakeProse = Join-Path -Path $TestDrive -ChildPath 'prose-tooling'
    [void](New-Item -ItemType Directory -Path (Join-Path -Path $script:FakeProse -ChildPath 'bin'))
    [System.IO.File]::WriteAllText((Join-Path -Path $script:FakeProse -ChildPath 'bin/prose_check.py'), "# stub client`n")

    function script:Use-StubTools {
        # Points the hook at the stubs (all three present). Individual tests then remove one.
        $env:TYPOS_BIN = Join-Path -Path $script:StubDir -ChildPath 'typos.ps1'
        $env:MARKDOWNLINT_CLI2_BIN = Join-Path -Path $script:StubDir -ChildPath 'markdownlint.ps1'
        $env:PROSE_TOOLING_DIR = $script:FakeProse
        $env:PROSE_TOOLING_PYTHON = Join-Path -Path $script:StubDir -ChildPath 'python.ps1'
        $env:STUB_PROSE_EXIT = $null
        $env:PROSE_LINT_SERVER = $null
        foreach ($f in 'prose-args.txt', 'prose-env.txt', 'typos-args.txt', 'typos-list.txt', 'typos-config.txt', 'typos-tree-mode.txt', 'mdl-args.txt', 'mdl-config.txt') {
            if (Test-Path -LiteralPath (Join-Path -Path $script:StubDir -ChildPath $f)) { Remove-Item -LiteralPath (Join-Path -Path $script:StubDir -ChildPath $f) }
        }
    }
    # Default for every test: nothing real is ever reached. All three checks are absent.
    $env:PSU_HOOK_NO_PATH_LOOKUP = '1'
    $env:PSU_HOOK_TEST_BARRIER = $null
    $env:PSU_HOOK_TEST_LOCK_BARRIER = $null
    $env:PSU_HOOK_TEST_SIDECAR_BARRIER = $null
    $env:PSU_HOOK_TEST_MODE_BARRIER = $null
    $env:TYPOS_BIN = $null
    $env:MARKDOWNLINT_CLI2_BIN = $null
    $env:PROSE_TOOLING_DIR = $null
    $env:PROSE_TOOLING_PYTHON = $null
    # The hook and the clients it starts read these; a value from the developer's shell must not
    # leak in. Saved as name/value pairs (a hashtable would merge HTTP_PROXY with http_proxy on
    # macOS and Linux) and restored in AfterAll.
    $script:SavedAmbient = foreach ($n in 'PROSE_LINT_SERVER', 'PROSE_LINT_BACKEND', 'HTTP_PROXY', 'HTTPS_PROXY', 'ALL_PROXY', 'http_proxy', 'https_proxy', 'all_proxy', 'NO_PROXY', 'no_proxy') {
        [pscustomobject]@{ Name = $n; Value = [System.Environment]::GetEnvironmentVariable($n) }
        [System.Environment]::SetEnvironmentVariable($n, $null)
    }

    function script:ConvertTo-CleanText {
        # Windows PowerShell 5.1 turns native stderr into error records when the caller's
        # ErrorActionPreference is Stop (CI sets it), which would fail the test instead of
        # returning the exit code, and any ANSI escape that reaches Pester's XML report breaks
        # the report writer. Both are handled at the boundary: run with Continue, strip escapes.
        param ([object[]]$Lines)
        (($Lines | ForEach-Object { "$_" }) -join "`n") -replace "`e\[[0-9;]*[A-Za-z]", ''
    }

    function script:Invoke-Native {
        # Runs a native command with a local Continue preference so stderr cannot terminate the
        # test, and returns its exit code and cleaned text. -InputText is piped to stdin when given.
        param ([string]$Command, [string[]]$Arguments, [string]$InputText = $null)
        $saved = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            if ($null -ne $InputText) {
                $out = $InputText | & $Command @Arguments 2>&1
            } else {
                $out = & $Command @Arguments 2>&1
            }
            $code = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $saved
        }
        [pscustomobject]@{ Code = $code; Text = (ConvertTo-CleanText $out) }
    }

    function script:Set-Executable {
        # File.SetUnixFileMode arrived in .NET 7; PowerShell 7.2 runs on .NET 6 and needs chmod,
        # as Tools/Install-GitHooks.ps1 does for the hook shims.
        param ([string]$Path)
        $unixModeType = 'System.IO.UnixFileMode' -as [type]
        if ($unixModeType) {
            $mode = [System.Enum]::Parse($unixModeType, 'UserRead, UserWrite, UserExecute')
            [System.IO.File]::SetUnixFileMode($Path, $mode)
        } else {
            & chmod '755' $Path
            if ($LASTEXITCODE -ne 0) { throw "chmod 755 failed on $Path" }
        }
    }

    function script:Invoke-Git {
        param ([string]$Repo, [string[]]$GitArgs)
        Invoke-Native -Command 'git' -Arguments (@('-C', $Repo) + $GitArgs)
    }

    function script:New-HookHardLink {
        # Creates a hard link, or returns $false where the platform or filesystem refuses one.
        # New-Item supports HardLink on Windows and on Unix in PowerShell 7; Windows PowerShell
        # 5.1 falls back to mklink /H, which needs no elevation for a hard link.
        param ([string]$Path, [string]$Target)
        try {
            [void](New-Item -ItemType HardLink -Path $Path -Target $Target -ErrorAction Stop)
            return $true
        } catch {
            if ($env:OS -eq 'Windows_NT') {
                $r = Invoke-Native -Command 'cmd' -Arguments @('/c', 'mklink', '/H', $Path, $Target)
                if ($r.Code -eq 0) { return $true }
            }
            return $false
        }
    }

    function script:Get-HookUnixMode {
        # Reads a file's permission bits with stat, which needs no PowerShell 7 API. GNU first
        # (Linux), then the BSD form macOS uses; $null when neither works.
        param ([string]$Path)
        $modeText = & stat '-c' '%a' $Path 2>$null
        if ($LASTEXITCODE -ne 0 -or -not $modeText) { $modeText = & stat '-f' '%Lp' $Path 2>$null }
        if ($LASTEXITCODE -ne 0 -or -not $modeText) { return $null }
        [string]@($modeText)[0]
    }

    function script:New-HookRepo {
        param ([string]$SourceRoot = $script:SourceRoot)
        $script:RepoCounter++
        $repo = Join-Path -Path $TestDrive -ChildPath "repo$($script:RepoCounter)"
        [void](New-Item -ItemType Directory -Path $repo)
        [void](Invoke-Git -Repo $repo -GitArgs @('init', '-q'))
        [void](Invoke-Git -Repo $repo -GitArgs @('config', 'user.email', 'test@example.invalid'))
        [void](Invoke-Git -Repo $repo -GitArgs @('config', 'user.name', 'Hook Test'))
        [void](New-Item -ItemType Directory -Path (Join-Path -Path $repo -ChildPath 'Tests'))
        Copy-Item -LiteralPath (Join-Path -Path $SourceRoot -ChildPath 'Tools') -Destination $repo -Recurse
        # A developer's `npm ci --prefix Tools/Lint` leaves a real markdownlint-cli2 there, which the
        # hook prefers over the stubs and over "not installed"; the throwaway repo must not have it.
        $nodeModules = Join-Path -Path $repo -ChildPath 'Tools/Lint/node_modules'
        if (Test-Path -LiteralPath $nodeModules) { Remove-Item -LiteralPath $nodeModules -Recurse -Force }
        foreach ($f in 'TestHelpers.psm1', 'Install-TestDependencies.ps1', 'EmojiData.psd1') {
            Copy-Item -LiteralPath (Join-Path -Path $SourceRoot -ChildPath "Tests/$f") -Destination (Join-Path -Path $repo -ChildPath 'Tests')
        }
        $repo
    }

    function script:Install-Hooks {
        param ([string]$Repo, [string[]]$Extra = @())
        Invoke-Native -Command 'pwsh' -Arguments (@('-NoProfile', '-File', (Join-Path -Path $Repo -ChildPath 'Tools/Install-GitHooks.ps1')) + $Extra)
    }

    function script:Complete-FixOutput {
        # -Fix rewrites in place on Windows; on macOS and Linux it writes <file>.formatted and
        # leaves the file alone. Move that output into place, as the user is told to.
        param ([string]$Repo, [string]$Name)
        if ($env:OS -eq 'Windows_NT') { return }
        $path = Join-Path -Path $Repo -ChildPath $Name
        Move-Item -LiteralPath "$path.formatted" -Destination $path -Force
    }

    function script:Invoke-FixCommand {
        # Runs the printed fix command from the repository top, as a user would.
        param ([string]$Repo)
        Push-Location -LiteralPath $Repo
        try { Invoke-Native -Command 'pwsh' -Arguments @('-NoProfile', '-File', 'Tools/Hooks/Invoke-PreCommit.ps1', '-Fix') }
        finally { Pop-Location }
    }

    function script:Start-FixJob {
        # Starts -Fix in the background with the test barrier set, so a test can race the index or
        # working copy between the hook's checks and its write.
        param ([string]$Repo, [string]$Barrier = '', [string]$LockBarrier = '', [string]$SidecarBarrier = '', [string]$ModeBarrier = '')
        Start-Job -ScriptBlock {
            param ($JobRepo, $JobBarrier, $JobLockBarrier, $JobSidecarBarrier, $JobModeBarrier)
            $ErrorActionPreference = 'Continue'
            if ($JobBarrier) { $env:PSU_HOOK_TEST_BARRIER = $JobBarrier }
            if ($JobLockBarrier) { $env:PSU_HOOK_TEST_LOCK_BARRIER = $JobLockBarrier }
            if ($JobSidecarBarrier) { $env:PSU_HOOK_TEST_SIDECAR_BARRIER = $JobSidecarBarrier }
            if ($JobModeBarrier) { $env:PSU_HOOK_TEST_MODE_BARRIER = $JobModeBarrier }
            Set-Location -LiteralPath $JobRepo
            $out = & pwsh -NoProfile -File 'Tools/Hooks/Invoke-PreCommit.ps1' '-Fix' 2>&1
            $code = $LASTEXITCODE
            [pscustomobject]@{ Code = $code; Text = (($out | ForEach-Object { "$_" }) -join "`n") }
        } -ArgumentList @($Repo, $Barrier, $LockBarrier, $SidecarBarrier, $ModeBarrier)
    }

    function script:Wait-HookBarrier {
        param ([string]$Barrier, [object]$Job)
        $deadline = [DateTime]::UtcNow.AddSeconds(30)
        while (-not (Test-Path -LiteralPath "$Barrier.ready") -and [DateTime]::UtcNow -lt $deadline) {
            if ($Job.State -ne 'Running' -and $Job.State -ne 'NotStarted') { break }
            Start-Sleep -Milliseconds 50
        }
    }

    function script:Write-RepoFile {
        param ([string]$Repo, [string]$Name, [byte[]]$Bytes)
        $path = Join-Path -Path $Repo -ChildPath $Name
        [void](New-Item -ItemType Directory -Path (Split-Path $path -Parent) -Force)
        [System.IO.File]::WriteAllBytes($path, $Bytes)
    }

    function script:ConvertTo-Bytes {
        param ([string]$Text, [bool]$Bom = $false)
        $enc = New-Object System.Text.UTF8Encoding -ArgumentList $Bom
        $body = $enc.GetBytes($Text)
        if ($Bom) { [byte[]]@(0xEF, 0xBB, 0xBF) + $body } else { $body }
    }

    $script:BadFormat = "function Get-Thing{`nWrite-Output 1`n}`n"
    $script:GoodFormat = "function Get-Thing {`n    Write-Output 1`n}`n"
}

AfterAll {
    foreach ($e in $script:SavedAmbient) { [System.Environment]::SetEnvironmentVariable($e.Name, $e.Value) }
    foreach ($key in $script:SavedEnv.Keys) {
        # The variable may already be absent; that is the state being restored.
        if ($null -eq $script:SavedEnv[$key]) { Remove-Item -LiteralPath "Env:$key" -ErrorAction SilentlyContinue }
        else { Set-Item -Path "Env:$key" -Value $script:SavedEnv[$key] }
    }
}

Describe 'Install-GitHooks.ps1' {
    It 'installs an executable pre-commit shim in the git common dir' {
        $repo = New-HookRepo
        $r = Install-Hooks $repo
        $r.Code | Should -Be 0
        foreach ($name in 'pre-commit') {
            $hook = Join-Path -Path $repo -ChildPath ".git/hooks/$name"
            Test-Path -LiteralPath $hook | Should -BeTrue
            $text = [System.IO.File]::ReadAllText($hook)
            $text | Should -Match 'powershell-utilities hook shim'
            $text | Should -Not -Match "`r"
            $text | Should -Match 'Tools/Hooks/Invoke-PreCommit\.ps1'
            if ($env:OS -ne 'Windows_NT' -and $PSVersionTable.PSEdition -eq 'Core') {
                $check = Invoke-Native -Command 'sh' -Arguments @('-c', 'test -x "$1"', 'sh', $hook)
                $check.Code | Should -Be 0
            }
        }
    }

    It 'is idempotent on a managed shim' {
        $repo = New-HookRepo
        (Install-Hooks $repo).Code | Should -Be 0
        $before = [System.IO.File]::ReadAllText((Join-Path -Path $repo -ChildPath '.git/hooks/pre-commit'))
        (Install-Hooks $repo).Code | Should -Be 0
        [System.IO.File]::ReadAllText((Join-Path -Path $repo -ChildPath '.git/hooks/pre-commit')) | Should -Be $before
    }

    It 'treats an empty existing hook as existing, not as absent' {
        $repo = New-HookRepo
        $hook = Join-Path -Path $repo -ChildPath '.git/hooks/pre-commit'
        [System.IO.File]::WriteAllText($hook, '')
        $r = Install-Hooks $repo
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'already exists'
        [System.IO.File]::ReadAllText($hook) | Should -Be ''
    }

    It 'refuses an unmanaged hook, and -Force backs it up' {
        $repo = New-HookRepo
        $hook = Join-Path -Path $repo -ChildPath '.git/hooks/pre-commit'
        [System.IO.File]::WriteAllText($hook, "#!/bin/sh`nexit 0`n")
        $r = Install-Hooks $repo
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'already exists'
        [System.IO.File]::ReadAllText($hook) | Should -Be "#!/bin/sh`nexit 0`n"
        (Install-Hooks -Repo $repo -Extra @('-Force')).Code | Should -Be 0
        $backups = @(Get-ChildItem -LiteralPath (Join-Path -Path $repo -ChildPath '.git/hooks') -Filter 'pre-commit.bak-*')
        $backups.Count | Should -Be 1
        [System.IO.File]::ReadAllText($backups[0].FullName) | Should -Be "#!/bin/sh`nexit 0`n"
        [System.IO.File]::ReadAllText($hook) | Should -Match 'powershell-utilities hook shim'
    }

    It '-Force with confirmation declined leaves the original hook untouched' {
        $repo = New-HookRepo
        $hook = Join-Path -Path $repo -ChildPath '.git/hooks/pre-commit'
        [System.IO.File]::WriteAllText($hook, "#!/bin/sh`nexit 0`n")
        $installer = Join-Path -Path $repo -ChildPath 'Tools/Install-GitHooks.ps1'
        $r = Invoke-Native -Command 'pwsh' -Arguments @('-NoProfile', '-File', $installer, '-Force', '-Confirm') -InputText "n`n"
        $r.Code | Should -Be 0
        [System.IO.File]::ReadAllText($hook) | Should -Be "#!/bin/sh`nexit 0`n"
        @(Get-ChildItem -LiteralPath (Join-Path -Path $repo -ChildPath '.git/hooks') -Filter 'pre-commit.bak-*').Count | Should -Be 0
        @(Get-ChildItem -LiteralPath (Join-Path -Path $repo -ChildPath '.git/hooks') -Filter 'pre-commit.new-*').Count | Should -Be 0
    }

    It '-Force confirms backup and replacement as one operation' {
        $repo = New-HookRepo
        $hook = Join-Path -Path $repo -ChildPath '.git/hooks/pre-commit'
        [System.IO.File]::WriteAllText($hook, "#!/bin/sh`nexit 0`n")
        $installer = Join-Path -Path $repo -ChildPath 'Tools/Install-GitHooks.ps1'
        # Accept the one prompt, then answer no to anything else: a nested cmdlet prompt (for the
        # folder, the backup copy or the cleanup) would take one of these and skip the backup.
        $r = Invoke-Native -Command 'pwsh' -Arguments @('-NoProfile', '-File', $installer, '-Force', '-Confirm') -InputText ("y`n" + ("n`n" * 6))
        $r.Code | Should -Be 0
        # Windows does not write the prompt to redirected output; there the outcome checks
        # below catch a second prompt, because it would take one of the "n" answers.
        if ($env:OS -ne 'Windows_NT') {
            ([regex]::Matches($r.Text, 'Are you sure you want to perform this action\?')).Count | Should -Be 1
        }
        [System.IO.File]::ReadAllText($hook) | Should -Match 'powershell-utilities hook shim'
        $backups = @(Get-ChildItem -LiteralPath (Join-Path -Path $repo -ChildPath '.git/hooks') -Filter 'pre-commit.bak-*')
        $backups.Count | Should -Be 1
        [System.IO.File]::ReadAllText($backups[0].FullName) | Should -Be "#!/bin/sh`nexit 0`n"
    }

    It 'skips with a notice in a checkout that predates the hook script' {
        $repo = New-HookRepo
        (Install-Hooks $repo).Code | Should -Be 0
        Remove-Item -LiteralPath (Join-Path -Path $repo -ChildPath 'Tools/Hooks/Invoke-PreCommit.ps1')
        Write-RepoFile -Repo $repo -Name 'a.txt' -Bytes (ConvertTo-Bytes "plain`n")
        [void](Invoke-Git -Repo $repo -GitArgs @('add', 'a.txt'))
        $r = Invoke-Git -Repo $repo -GitArgs @('commit', '-q', '-m', 'old checkout')
        $r.Code | Should -Be 0
        $r.Text | Should -Match 'predates the hook'
    }

    It 'installs when native command errors are errors and core.hooksPath is unset' {
        $repo = New-HookRepo
        $installer = Join-Path -Path $repo -ChildPath 'Tools/Install-GitHooks.ps1'
        $escaped = $installer.Replace("'", "''")
        $command = "`$PSNativeCommandUseErrorActionPreference = `$true; & '$escaped'"
        $r = Invoke-Native -Command 'pwsh' -Arguments @('-NoProfile', '-Command', $command)
        $r.Code | Should -Be 0
        Test-Path -LiteralPath (Join-Path -Path $repo -ChildPath '.git/hooks/pre-commit') | Should -BeTrue
    }

    It '-Uninstall -Confirm asks once and removes the shim' {
        $repo = New-HookRepo
        (Install-Hooks $repo).Code | Should -Be 0
        $hook = Join-Path -Path $repo -ChildPath '.git/hooks/pre-commit'
        $installer = Join-Path -Path $repo -ChildPath 'Tools/Install-GitHooks.ps1'
        # Accept the one prompt; a second prompt from a nested cmdlet would take the "n".
        $r = Invoke-Native -Command 'pwsh' -Arguments @('-NoProfile', '-File', $installer, '-Uninstall', '-Confirm') -InputText ("y`n" + ("n`n" * 3))
        $r.Code | Should -Be 0
        # Windows does not write the prompt to redirected output; there the outcome checks
        # below catch a second prompt, because it would take one of the "n" answers.
        if ($env:OS -ne 'Windows_NT') {
            ([regex]::Matches($r.Text, 'Are you sure you want to perform this action\?')).Count | Should -Be 1
        }
        Test-Path -LiteralPath $hook | Should -BeFalse
        $r.Text | Should -Match 'Removed'
    }

    It '-Uninstall removes a managed shim and leaves an unmanaged hook alone' {
        $repo = New-HookRepo
        (Install-Hooks $repo).Code | Should -Be 0
        (Install-Hooks -Repo $repo -Extra @('-Uninstall')).Code | Should -Be 0
        Test-Path -LiteralPath (Join-Path -Path $repo -ChildPath '.git/hooks/pre-commit') | Should -BeFalse
        $hook = Join-Path -Path $repo -ChildPath '.git/hooks/pre-commit'
        [System.IO.File]::WriteAllText($hook, "#!/bin/sh`nexit 0`n")
        (Install-Hooks -Repo $repo -Extra @('-Uninstall')).Code | Should -Be 0
        Test-Path -LiteralPath $hook | Should -BeTrue
    }

    It '-WhatIf writes nothing' {
        $repo = New-HookRepo
        (Install-Hooks -Repo $repo -Extra @('-WhatIf')).Code | Should -Be 0
        Test-Path -LiteralPath (Join-Path -Path $repo -ChildPath '.git/hooks/pre-commit') | Should -BeFalse
    }

    It 'installs into the common dir when run from a linked worktree checkout' {
        $repo = New-HookRepo
        [void](Invoke-Git -Repo $repo -GitArgs @('add', '-A'))
        (Invoke-Git -Repo $repo -GitArgs @('commit', '-q', '-m', 'seed')).Code | Should -Be 0
        $wt = Join-Path -Path $TestDrive -ChildPath 'linked-wt'
        (Invoke-Git -Repo $repo -GitArgs @('worktree', 'add', '-q', $wt, '-b', 'wt-branch')).Code | Should -Be 0
        (Install-Hooks $wt).Code | Should -Be 0
        Test-Path -LiteralPath (Join-Path -Path $repo -ChildPath '.git/hooks/pre-commit') | Should -BeTrue
    }

    It 'never writes git config (static check of every git config call)' {
        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path -Path $script:SourceRoot -ChildPath 'Tools/Install-GitHooks.ps1'), [ref]$tokens, [ref]$errors)
        $calls = $ast.FindAll({
                param ($n)
                $n -is [System.Management.Automation.Language.CommandAst] -and
                $n.GetCommandName() -eq 'git' -and
                ($n.CommandElements.Extent.Text -contains 'config')
            }, $true)
        @($calls).Count | Should -BeGreaterThan 0
        foreach ($call in $calls) { $call.Extent.Text | Should -Match '--get\b' }
    }

    Context 'core.hooksPath is left untouched' {
        It 'is unchanged when no hooksPath is set' {
            $repo = New-HookRepo
            $before = (Invoke-Git -Repo $repo -GitArgs @('config', '--show-origin', '--get-all', 'core.hooksPath')).Text
            $beforeLocal = (Invoke-Git -Repo $repo -GitArgs @('config', '--local', '--list')).Text
            (Install-Hooks $repo).Code | Should -Be 0
            (Invoke-Git -Repo $repo -GitArgs @('config', '--show-origin', '--get-all', 'core.hooksPath')).Text | Should -Be $before
            (Invoke-Git -Repo $repo -GitArgs @('config', '--local', '--list')).Text | Should -Be $beforeLocal
            (Invoke-Git -Repo $repo -GitArgs @('config', '--local', '--get', 'core.hooksPath')).Code | Should -Not -Be 0
        }

        It 'is unchanged with a global hooksPath, and the repo hook still runs through its chain' {
            $repo = New-HookRepo
            $globalHooks = Join-Path -Path $TestDrive -ChildPath 'global-hooks'
            [void](New-Item -ItemType Directory -Path $globalHooks)
            $stub = Join-Path -Path $globalHooks -ChildPath 'pre-commit'
            [System.IO.File]::WriteAllText($stub, "#!/bin/sh`nh=`"`$(git rev-parse --git-common-dir)/hooks/pre-commit`"`n[ -x `"`$h`" ] && exec `"`$h`" `"`$@`"`nexit 0`n")
            if ($env:OS -ne 'Windows_NT' -and $PSVersionTable.PSEdition -eq 'Core') {
                Set-Executable -Path $stub
            }
            $hooksPathValue = $globalHooks -replace '\\', '/'
            Set-Content -LiteralPath $script:GlobalConfig -Value "[core]`n`thooksPath = $hooksPathValue" -Encoding ascii
            try {
                $before = (Invoke-Git -Repo $repo -GitArgs @('config', '--show-origin', '--get-all', 'core.hooksPath')).Text
                $before | Should -Match 'global-hooks'
                $beforeLocal = (Invoke-Git -Repo $repo -GitArgs @('config', '--local', '--list')).Text
                $r = Install-Hooks $repo
                $r.Code | Should -Be 0
                $r.Text | Should -Match 'core\.hooksPath is set'
                $r.Text | Should -Match 'git configuration is unchanged'
                (Invoke-Git -Repo $repo -GitArgs @('config', '--show-origin', '--get-all', 'core.hooksPath')).Text | Should -Be $before
                (Invoke-Git -Repo $repo -GitArgs @('config', '--local', '--list')).Text | Should -Be $beforeLocal

                Write-RepoFile -Repo $repo -Name 'bad.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
                [void](Invoke-Git -Repo $repo -GitArgs @('add', 'bad.ps1'))
                (Invoke-Git -Repo $repo -GitArgs @('commit', '-q', '-m', 'bad')).Code | Should -Not -Be 0
            } finally {
                Set-Content -LiteralPath $script:GlobalConfig -Value '' -Encoding ascii
            }
        }
    }
}

Describe 'pre-commit hook' {
    BeforeEach {
        $script:Repo = New-HookRepo
        (Install-Hooks $script:Repo).Code | Should -Be 0
    }

    It 'refuses a misformatted staged file, prints the fix and bypass lines once, and passes after the fix' {
        Write-RepoFile -Repo $script:Repo -Name 'Scripts/General/Foo.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Scripts/General/Foo.ps1'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'add foo')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'Scripts/General/Foo\.ps1: formatting differs'
        ([regex]::Matches($r.Text, 'Invoke-PreCommit\.ps1 -Fix')).Count | Should -Be 1
        ([regex]::Matches($r.Text, 'git commit --no-verify')).Count | Should -Be 1

        $fix = Invoke-FixCommand $script:Repo
        $LASTEXITCODE | Should -Be 0
        $fooPath = Join-Path -Path $script:Repo -ChildPath 'Scripts/General/Foo.ps1'
        if ($env:OS -eq 'Windows_NT') {
            ($fix -join "`n") | Should -Match 'reformatted Scripts/General/Foo\.ps1'
        } else {
            ($fix -join "`n") | Should -Match 'wrote the formatted Scripts/General/Foo\.ps1 to Scripts/General/Foo\.ps1\.formatted'
            [System.IO.File]::ReadAllText($fooPath) | Should -Be $script:BadFormat
            [System.IO.File]::ReadAllText("$fooPath.formatted") | Should -Be $script:GoodFormat
        }
        Complete-FixOutput -Repo $script:Repo -Name 'Scripts/General/Foo.ps1'
        [System.IO.File]::ReadAllText($fooPath) | Should -Be $script:GoodFormat
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Scripts/General/Foo.ps1'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'add foo')).Code | Should -Be 0
    }

    It 'accepts an empty staged PowerShell file' {
        Write-RepoFile -Repo $script:Repo -Name 'Empty.ps1' -Bytes ([byte[]]@())
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Empty.ps1'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'empty file')).Code | Should -Be 0
    }

    It '-Fix exits 1 when a staged file is missing from the working tree' {
        Write-RepoFile -Repo $script:Repo -Name 'Gone.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Gone.ps1'))
        Remove-Item -LiteralPath (Join-Path -Path $script:Repo -ChildPath 'Gone.ps1')
        $fix = Invoke-FixCommand $script:Repo
        $fix.Code | Should -Be 1
        $fix.Text | Should -Match 'missing from the working tree'
    }

    It 'passes a clean staged file' {
        Write-RepoFile -Repo $script:Repo -Name 'Scripts/General/Foo.ps1' -Bytes (ConvertTo-Bytes $script:GoodFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Scripts/General/Foo.ps1'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'add foo')).Code | Should -Be 0
    }

    It 'reports mixed line endings as a finding instead of failing the hook' {
        $mixed = "function Get-Thing {`r`n    Write-Output 1`n}`r`n"
        Write-RepoFile -Repo $script:Repo -Name 'Mixed.ps1' -Bytes (ConvertTo-Bytes $mixed)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Mixed.ps1'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'mixed')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'Mixed\.ps1: mixed line endings'
        $r.Text | Should -Not -Match 'hook failed'
    }

    It 'reports mixed line endings in a whitespace-only file' {
        Write-RepoFile -Repo $script:Repo -Name 'Blank.ps1' -Bytes (ConvertTo-Bytes "`r`n`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Blank.ps1'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'blank')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'Blank\.ps1: mixed line endings \(CRLF and LF\)'
    }

    It 'keeps a trailing space in the checkout path' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'a Windows path cannot end in a space'; return }
        $repo = New-HookRepo
        $spaced = "$repo "
        Move-Item -LiteralPath $repo -Destination $spaced
        (Install-Hooks $spaced).Code | Should -Be 0
        Write-RepoFile -Repo $spaced -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:GoodFormat)
        [void](Invoke-Git -Repo $spaced -GitArgs @('add', 'Foo.ps1'))
        (Invoke-Git -Repo $spaced -GitArgs @('commit', '-q', '-m', 'spaced')).Code | Should -Be 0
    }

    It 'skips symlinks and submodules named like PowerShell files' {
        Write-RepoFile -Repo $script:Repo -Name 'clean.ps1' -Bytes (ConvertTo-Bytes $script:GoodFormat)
        $badBytes = [byte[]]@(0xC3, 0x28)
        $badPath = Join-Path -Path $script:Repo -ChildPath 'badblob.bin'
        [System.IO.File]::WriteAllBytes($badPath, $badBytes)
        $badSha = (Invoke-Git -Repo $script:Repo -GitArgs @('hash-object', '-w', 'badblob.bin')).Text.Trim()
        Remove-Item -LiteralPath $badPath
        $subSha = (Invoke-Git -Repo $script:Repo -GitArgs @('hash-object', '-w', 'clean.ps1')).Text.Trim()
        $addLink = Invoke-Git -Repo $script:Repo -GitArgs @('update-index', '--add', '--cacheinfo', "120000,$badSha,link.ps1")
        $addLink.Code | Should -Be 0
        $addSub = Invoke-Git -Repo $script:Repo -GitArgs @('update-index', '--add', '--cacheinfo', "160000,$subSha,vendor.ps1")
        $addSub.Code | Should -Be 0
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'clean.ps1'))
        $modes = (Invoke-Git -Repo $script:Repo -GitArgs @('ls-files', '--stage', '--', 'link.ps1', 'vendor.ps1', 'clean.ps1')).Text
        $modes | Should -Match '(?m)^120000 [0-9a-f]+ 0\tlink\.ps1'
        $modes | Should -Match '(?m)^160000 [0-9a-f]+ 0\tvendor\.ps1'
        $modes | Should -Match '(?m)^100644 [0-9a-f]+ 0\tclean\.ps1'
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'modes')).Code | Should -Be 0
    }

    It 'passes without checking when only non-PowerShell files are staged' {
        Write-RepoFile -Repo $script:Repo -Name 'notes.md' -Bytes (ConvertTo-Bytes "# notes`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'notes.md'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'notes')).Code | Should -Be 0
    }

    It 'refuses a staged UTF-16LE file with the encoding helper reason' {
        $bytes = [byte[]]@(0xFF, 0xFE) + [System.Text.Encoding]::Unicode.GetBytes($script:GoodFormat)
        Write-RepoFile -Repo $script:Repo -Name 'u16.ps1' -Bytes $bytes
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'u16.ps1'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'u16')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'u16\.ps1: encoding: UTF-16LE byte order mark'
    }

    It 'accepts BOM-less non-ASCII UTF-8 and the same text with a BOM' {
        $text = "function Get-Thing {`n    Write-Output 'caf$([char]0xE9)'`n}`n"
        Write-RepoFile -Repo $script:Repo -Name 'nobom.ps1' -Bytes (ConvertTo-Bytes -Text $text -Bom $false)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'nobom.ps1'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'nobom')).Code | Should -Be 0

        Write-RepoFile -Repo $script:Repo -Name 'nobom.ps1' -Bytes (ConvertTo-Bytes -Text $text -Bom $true)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'nobom.ps1'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'bom')).Code | Should -Be 0
    }

    It 'refuses a staged file that is not valid UTF-8' {
        $bytes = [byte[]]@(0x66, 0x6F, 0x72, 0x65, 0x61, 0x63, 0x68, 0x20, 0x7B, 0x20, 0xC3, 0x28, 0x20, 0x7D, 0x0A)
        Write-RepoFile -Repo $script:Repo -Name 'invalid.ps1' -Bytes $bytes
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'invalid.ps1'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'invalid')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'invalid\.ps1: encoding: not valid UTF-8'
    }

    It 'judges the staged content, not the working tree' {
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:GoodFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'staged is clean')).Code | Should -Be 0
    }

    It '-Fix refuses a file whose working copy differs from the staged one' {
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes ($script:BadFormat + "# more`n"))
        $fix = Invoke-FixCommand $script:Repo
        $fix.Code | Should -Be 1
        $fix.Text | Should -Match 'unstaged changes'
        $fix.Text | Should -Match 'git commit --no-verify'
        [System.IO.File]::ReadAllText((Join-Path -Path $script:Repo -ChildPath 'Foo.ps1')) | Should -Be ($script:BadFormat + "# more`n")
    }

    It '-Fix stops when the staged blob changes during the run' {
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $barrier = Join-Path -Path $TestDrive -ChildPath ('barrier-' + [guid]::NewGuid().ToString('N'))
        $job = Start-FixJob -Repo $script:Repo -Barrier $barrier
        $result = $null
        try {
            Wait-HookBarrier -Barrier $barrier -Job $job
            Test-Path -LiteralPath "$barrier.ready" | Should -BeTrue
            $newFormat = "function Get-Other{`nWrite-Output 2`n}`n"
            Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $newFormat)
            [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
            [System.IO.File]::WriteAllText("$barrier.go", '')
            Wait-Job -Job $job -Timeout 30 | Out-Null
            $result = Receive-Job -Job $job
        } finally {
            if ($job.State -eq 'Running' -or $job.State -eq 'NotStarted') { Stop-Job -Job $job }
            Remove-Job -Job $job -Force
        }
        $result.Code | Should -Be 1
        $result.Text | Should -Match 'staged content changed'
        $result.Text | Should -Match 're-run'
        [System.IO.File]::ReadAllText((Join-Path -Path $script:Repo -ChildPath 'Foo.ps1')) | Should -Be $newFormat
    }

    It '-Fix does not write a sidecar when the staged blob changes before the sidecar is created on macOS and Linux' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'Windows rewrites the file in place and writes no .formatted file'; return }
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $barrier = Join-Path -Path $TestDrive -ChildPath ('sidecar-barrier-' + [guid]::NewGuid().ToString('N'))
        $job = Start-FixJob -Repo $script:Repo -SidecarBarrier $barrier
        $result = $null
        try {
            Wait-HookBarrier -Barrier $barrier -Job $job
            Test-Path -LiteralPath "$barrier.ready" | Should -BeTrue
            $newFormat = "function Get-Other{`nWrite-Output 2`n}`n"
            Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $newFormat)
            [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
            [System.IO.File]::WriteAllText("$barrier.go", '')
            Wait-Job -Job $job -Timeout 30 | Out-Null
            $result = Receive-Job -Job $job
        } finally {
            if ($job.State -eq 'Running' -or $job.State -eq 'NotStarted') { Stop-Job -Job $job }
            Remove-Job -Job $job -Force
        }
        $result.Code | Should -Be 1
        $result.Text | Should -Match 'staged content changed'
        $result.Text | Should -Match 're-run'
        Test-Path -LiteralPath (Join-Path -Path $script:Repo -ChildPath 'Foo.ps1.formatted') | Should -BeFalse
        [System.IO.File]::ReadAllText((Join-Path -Path $script:Repo -ChildPath 'Foo.ps1')) | Should -Be $newFormat
    }

    It '-Fix does not rewrite a Windows file when the staged blob changes after the lock is taken' {
        if ($env:OS -ne 'Windows_NT') { Set-ItResult -Skipped -Because 'only Windows -Fix rewrites the working file in place'; return }
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $barrier = Join-Path -Path $TestDrive -ChildPath ('lock-barrier-' + [guid]::NewGuid().ToString('N'))
        $job = Start-FixJob -Repo $script:Repo -LockBarrier $barrier
        $result = $null
        try {
            Wait-HookBarrier -Barrier $barrier -Job $job
            Test-Path -LiteralPath "$barrier.ready" | Should -BeTrue
            $newFormat = "function Get-Other{`nWrite-Output 2`n}`n"
            $newBlob = Join-Path -Path $TestDrive -ChildPath ('blob-' + [guid]::NewGuid().ToString('N') + '.txt')
            [System.IO.File]::WriteAllBytes($newBlob, (ConvertTo-Bytes $newFormat))
            $newSha = (Invoke-Git -Repo $script:Repo -GitArgs @('hash-object', '-w', $newBlob)).Text.Trim()
            (Invoke-Git -Repo $script:Repo -GitArgs @('update-index', '--cacheinfo', "100644,$newSha,Foo.ps1")).Code | Should -Be 0
            [System.IO.File]::WriteAllText("$barrier.go", '')
            Wait-Job -Job $job -Timeout 30 | Out-Null
            $result = Receive-Job -Job $job
        } finally {
            if ($job.State -eq 'Running' -or $job.State -eq 'NotStarted') { Stop-Job -Job $job }
            Remove-Job -Job $job -Force
        }
        $result.Code | Should -Be 1
        $result.Text | Should -Match 'staged content changed'
        $result.Text | Should -Match 're-run'
        [System.IO.File]::ReadAllText((Join-Path -Path $script:Repo -ChildPath 'Foo.ps1')) | Should -Be $script:BadFormat
    }

    It '-Fix does not overwrite a working-copy edit saved during the run' {
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $barrier = Join-Path -Path $TestDrive -ChildPath ('barrier-' + [guid]::NewGuid().ToString('N'))
        $job = Start-FixJob -Repo $script:Repo -Barrier $barrier
        $result = $null
        $edited = "# concurrent edit`n"
        try {
            Wait-HookBarrier -Barrier $barrier -Job $job
            Test-Path -LiteralPath "$barrier.ready" | Should -BeTrue
            Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $edited)
            [System.IO.File]::WriteAllText("$barrier.go", '')
            Wait-Job -Job $job -Timeout 30 | Out-Null
            $result = Receive-Job -Job $job
        } finally {
            if ($job.State -eq 'Running' -or $job.State -eq 'NotStarted') { Stop-Job -Job $job }
            Remove-Job -Job $job -Force
        }
        $result.Code | Should -Be 1
        $result.Text | Should -Match 'Foo\.ps1'
        $result.Text | Should -Match 'changed during -Fix'
        $result.Text | Should -Match 're-run'
        [System.IO.File]::ReadAllText((Join-Path -Path $script:Repo -ChildPath 'Foo.ps1')) | Should -Be $edited
        Test-Path -LiteralPath (Join-Path -Path $script:Repo -ChildPath 'Foo.ps1.formatted') | Should -BeFalse
    }

    It '-Fix refuses an existing .formatted path, even a link to the file, on macOS and Linux' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'Windows rewrites the file in place and writes no .formatted file'; return }
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $path = Join-Path -Path $script:Repo -ChildPath 'Foo.ps1'
        # A link named Foo.ps1.formatted that points at Foo.ps1: following it would truncate the file.
        [void](New-Item -ItemType SymbolicLink -Path "$path.formatted" -Target $path)
        $fix = Invoke-FixCommand $script:Repo
        $fix.Code | Should -Be 1
        $fix.Text | Should -Match 'Foo\.ps1\.formatted already exists'
        [System.IO.File]::ReadAllText($path) | Should -Be $script:BadFormat
    }

    It '-Fix refuses a working-tree path under a symbolic link on macOS and Linux' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'Windows rewrites the file in place and writes no .formatted file'; return }
        Write-RepoFile -Repo $script:Repo -Name 'link/Foo.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'link/Foo.ps1'))
        # Replace the staged regular file's directory with a link to a directory outside the
        # repository: $workPath.formatted would then be created out there.
        $outside = Join-Path -Path $TestDrive -ChildPath ('outside-dir-' + [guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $outside)
        [System.IO.File]::WriteAllBytes((Join-Path -Path $outside -ChildPath 'Foo.ps1'), (ConvertTo-Bytes $script:BadFormat))
        $link = Join-Path -Path $script:Repo -ChildPath 'link'
        Remove-Item -LiteralPath $link -Recurse -Force
        try { [void](New-Item -ItemType SymbolicLink -Path $link -Target $outside) }
        catch { Set-ItResult -Skipped -Because "symbolic links cannot be created on this platform: $($_.Exception.Message)"; return }
        $fix = Invoke-FixCommand $script:Repo
        $fix.Code | Should -Be 1
        $fix.Text | Should -Match 'Foo\.ps1 is a symbolic link, junction or other reparse point \(or sits under one\); -Fix will not rewrite it\.'
        Test-Path -LiteralPath (Join-Path -Path $outside -ChildPath 'Foo.ps1.formatted') | Should -BeFalse
        [System.IO.File]::ReadAllText((Join-Path -Path $outside -ChildPath 'Foo.ps1')) | Should -Be $script:BadFormat
    }

    It '-Fix keeps the Unix executable bit on the .formatted sidecar' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'Windows rewrites the file in place and writes no .formatted file'; return }
        Write-RepoFile -Repo $script:Repo -Name 'Run.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        $path = Join-Path -Path $script:Repo -ChildPath 'Run.ps1'
        & chmod '755' $path
        $LASTEXITCODE | Should -Be 0
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Run.ps1'))
        $fix = Invoke-FixCommand $script:Repo
        $fix.Code | Should -Be 0 -Because $fix.Text
        Test-Path -LiteralPath "$path.formatted" | Should -BeTrue
        Get-HookUnixMode -Path "$path.formatted" | Should -Be '755'
    }

    It '-Fix leaves the sidecar and refuses the file, instead of deleting it by path, when the source mode cannot be read' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'Windows rewrites the file in place and writes no .formatted file'; return }
        Write-RepoFile -Repo $script:Repo -Name 'Run.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        $path = Join-Path -Path $script:Repo -ChildPath 'Run.ps1'
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Run.ps1'))
        $barrier = Join-Path -Path $TestDrive -ChildPath ('mode-barrier-' + [guid]::NewGuid().ToString('N'))
        $job = Start-FixJob -Repo $script:Repo -ModeBarrier $barrier
        $result = $null
        try {
            Wait-HookBarrier -Barrier $barrier -Job $job
            # Remove the source so reading its mode fails after the sidecar is written.
            Remove-Item -LiteralPath $path
            [System.IO.File]::WriteAllText("$barrier.go", '')
            Wait-Job -Job $job -Timeout 30 | Out-Null
            $result = Receive-Job -Job $job
        } finally {
            if ($job.State -eq 'Running' -or $job.State -eq 'NotStarted') { Stop-Job -Job $job }
            Remove-Job -Job $job -Force
        }
        $result.Code | Should -Be 1 -Because $result.Text
        $result.Text | Should -Match 'could not preserve the Unix mode on Run\.ps1\.formatted'
        $result.Text | Should -Match 'Delete Run\.ps1\.formatted, then re-run -Fix\.'
        Test-Path -LiteralPath "$path.formatted" | Should -BeTrue
    }

    It '-Fix sets the sidecar mode through its handle, so a link swapped in for the sidecar is not followed' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'Windows rewrites the file in place and writes no .formatted file'; return }
        if (-not ('System.IO.UnixFileMode' -as [type])) { Set-ItResult -Skipped -Because 'this runtime has no handle-based mode change'; return }
        Write-RepoFile -Repo $script:Repo -Name 'Run.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        $path = Join-Path -Path $script:Repo -ChildPath 'Run.ps1'
        & chmod '755' $path
        $LASTEXITCODE | Should -Be 0
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Run.ps1'))
        $outside = Join-Path -Path $TestDrive -ChildPath ('outside-' + [guid]::NewGuid().ToString('N') + '.txt')
        [System.IO.File]::WriteAllText($outside, 'outside')
        & chmod '600' $outside
        $LASTEXITCODE | Should -Be 0
        $barrier = Join-Path -Path $TestDrive -ChildPath ('mode-barrier-' + [guid]::NewGuid().ToString('N'))
        $job = Start-FixJob -Repo $script:Repo -ModeBarrier $barrier
        $result = $null
        try {
            Wait-HookBarrier -Barrier $barrier -Job $job
            Test-Path -LiteralPath "$barrier.ready" | Should -BeTrue
            # Replace the sidecar path with a link to a file outside the repository.
            Remove-Item -LiteralPath "$path.formatted"
            [void](New-Item -ItemType SymbolicLink -Path "$path.formatted" -Target $outside)
            [System.IO.File]::WriteAllText("$barrier.go", '')
            Wait-Job -Job $job -Timeout 30 | Out-Null
            $result = Receive-Job -Job $job
        } finally {
            if ($job.State -eq 'Running' -or $job.State -eq 'NotStarted') { Stop-Job -Job $job }
            Remove-Job -Job $job -Force
        }
        $result.Code | Should -Be 0 -Because $result.Text
        Get-HookUnixMode -Path $outside | Should -Be '600'
    }

    It '-Fix refuses a working-tree path that is a symbolic link on Windows' {
        if ($env:OS -ne 'Windows_NT') { Set-ItResult -Skipped -Because 'only Windows -Fix rewrites the working file in place'; return }
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $outside = Join-Path -Path $TestDrive -ChildPath ('outside-' + [guid]::NewGuid().ToString('N') + '.ps1')
        [System.IO.File]::WriteAllBytes($outside, (ConvertTo-Bytes $script:BadFormat))
        $path = Join-Path -Path $script:Repo -ChildPath 'Foo.ps1'
        Remove-Item -LiteralPath $path
        try { [void](New-Item -ItemType SymbolicLink -Path $path -Target $outside) }
        catch { Set-ItResult -Skipped -Because "symbolic links cannot be created on this platform: $($_.Exception.Message)"; return }
        $fix = Invoke-FixCommand $script:Repo
        $fix.Code | Should -Be 1
        $fix.Text | Should -Match 'Foo\.ps1 is a symbolic link, junction or other reparse point \(or sits under one\); -Fix will not rewrite it\. Fix it by hand, then re-run\.'
        [System.IO.File]::ReadAllBytes($outside) | Should -Be (ConvertTo-Bytes $script:BadFormat)
    }

    It '-Fix refuses a hard-linked working file on Windows' {
        if ($env:OS -ne 'Windows_NT') { Set-ItResult -Skipped -Because 'the Unix -Fix path writes a sidecar and never rewrites the original file'; return }
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $outside = Join-Path -Path $TestDrive -ChildPath ('outside-' + [guid]::NewGuid().ToString('N') + '.ps1')
        [System.IO.File]::WriteAllBytes($outside, (ConvertTo-Bytes $script:BadFormat))
        $path = Join-Path -Path $script:Repo -ChildPath 'Foo.ps1'
        Remove-Item -LiteralPath $path
        if (-not (New-HookHardLink -Path $path -Target $outside)) {
            Set-ItResult -Skipped -Because 'hard links cannot be created on this platform or filesystem'; return
        }
        $fix = Invoke-FixCommand $script:Repo
        $fix.Code | Should -Be 1
        $fix.Text | Should -Match 'hard-linked'
        [System.IO.File]::ReadAllBytes($outside) | Should -Be (ConvertTo-Bytes $script:BadFormat)
    }

    It '-Fix refuses a staged PowerShell path containing a backslash on Unix' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'a backslash is a path separator on Windows'; return }
        $name = 'Bad\File.ps1'
        $path = [System.IO.Path]::Combine($script:Repo, $name)
        [System.IO.File]::WriteAllBytes($path, (ConvertTo-Bytes $script:BadFormat))
        $add = Invoke-Git -Repo $script:Repo -GitArgs @('add', '--', $name)
        $add.Code | Should -Be 0
        $fix = Invoke-FixCommand $script:Repo
        $fix.Code | Should -Be 1
        $fix.Text | Should -Match 'backslash'
        [System.IO.File]::ReadAllText($path) | Should -Be $script:BadFormat
    }

    It '-Fix exits 1 when a problem it cannot repair remains' {
        # A UTF-16LE file is an encoding problem: -Fix rewrites formatting only.
        $bytes = [byte[]]@(0xFF, 0xFE) + [System.Text.Encoding]::Unicode.GetBytes($script:GoodFormat)
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes $bytes
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $fix = Invoke-FixCommand $script:Repo
        $fix.Code | Should -Be 1
        $fix.Text | Should -Match 'cannot repair'
        $fix.Text | Should -Match 'encoding'
    }

    It 'fails loudly when the pinned analyzer version cannot be found' {
        $deps = Join-Path -Path $script:Repo -ChildPath 'Tests/Install-TestDependencies.ps1'
        $text = [System.IO.File]::ReadAllText($deps) -replace "\[version\]\`$ScriptAnalyzerVersion = '[0-9.]+'", "[version]`$ScriptAnalyzerVersion = '0.0.1'"
        [System.IO.File]::WriteAllText($deps, $text)
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:GoodFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'x')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'PSScriptAnalyzer 0\.0\.1 is not installed'
    }
}

Describe 'pre-commit reads its configuration from the index' {
    BeforeEach {
        $script:Repo = New-HookRepo
        (Install-Hooks $script:Repo).Code | Should -Be 0
    }

    It 'uses the staged analyzer pin, not an unstaged edit' {
        # Track the file (committed, so it is not itself a staged change to check), then edit it.
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Tests/Install-TestDependencies.ps1'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '--no-verify', '-m', 'deps')).Code | Should -Be 0
        $deps = Join-Path -Path $script:Repo -ChildPath 'Tests/Install-TestDependencies.ps1'
        $text = [System.IO.File]::ReadAllText($deps) -replace "\[version\]\`$ScriptAnalyzerVersion = '[0-9.]+'", "[version]`$ScriptAnalyzerVersion = '0.0.1'"
        [System.IO.File]::WriteAllText($deps, $text)
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:GoodFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'x')
        $r.Code | Should -Be 0 -Because $r.Text
        $r.Text | Should -Not -Match '0\.0\.1'
    }

    It 'treats a tracked analyzer pin file staged for deletion as missing' {
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Tests/Install-TestDependencies.ps1'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '--no-verify', '-m', 'deps')).Code | Should -Be 0
        # Staged for deletion, with the working copy kept: the commit has no pin file.
        (Invoke-Git -Repo $script:Repo -GitArgs @('rm', '-q', '--cached', 'Tests/Install-TestDependencies.ps1')).Code | Should -Be 0
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:GoodFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'x')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'Install-TestDependencies\.ps1 is missing'
    }

    It 'uses the staged analyzer settings, not an unstaged edit' {
        $settings = Join-Path -Path $script:Repo -ChildPath 'PSScriptAnalyzerSettings.psd1'
        [System.IO.File]::WriteAllText($settings, "@{ Severity = @('Error') }`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'PSScriptAnalyzerSettings.psd1'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '--no-verify', '-m', 'settings')).Code | Should -Be 0
        # An unstaged edit that is not even valid data must not be read.
        [System.IO.File]::WriteAllText($settings, "@{ this is not data`n")
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:GoodFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $before = @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Filter 'powershell-utilities-hook-*.psd1').Count
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'x')
        $r.Code | Should -Be 0 -Because $r.Text
        @(Get-ChildItem -LiteralPath ([System.IO.Path]::GetTempPath()) -Filter 'powershell-utilities-hook-*.psd1').Count | Should -Be $before
    }

    It 'rejects a staged symbolic-link configuration entry, naming the file' {
        Write-RepoFile -Repo $script:Repo -Name 'target.txt' -Bytes (ConvertTo-Bytes "link target`n")
        $sha = (Invoke-Git -Repo $script:Repo -GitArgs @('hash-object', '-w', 'target.txt')).Text.Trim()
        Remove-Item -LiteralPath (Join-Path -Path $script:Repo -ChildPath 'target.txt')
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('update-index', '--add', '--cacheinfo', "120000,$sha,PSScriptAnalyzerSettings.psd1"))
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:GoodFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'link config')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'PSScriptAnalyzerSettings\.psd1'
        $r.Text | Should -Match 'symbolic link'
        $r.Text | Should -Match 'not a regular file'
    }

    It 'rejects a staged submodule configuration entry, naming the file' {
        Write-RepoFile -Repo $script:Repo -Name 'seed.ps1' -Bytes (ConvertTo-Bytes $script:GoodFormat)
        $sha = (Invoke-Git -Repo $script:Repo -GitArgs @('hash-object', '-w', 'seed.ps1')).Text.Trim()
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('update-index', '--add', '--cacheinfo', "160000,$sha,PSScriptAnalyzerSettings.psd1"))
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:GoodFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'submodule config')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'PSScriptAnalyzerSettings\.psd1'
        $r.Text | Should -Match 'submodule'
        $r.Text | Should -Match 'not a regular file'
    }
}

Describe 'pre-commit encoding check does not depend on the test helpers' {
    BeforeEach {
        $script:Repo = New-HookRepo
        (Install-Hooks $script:Repo).Code | Should -Be 0
        # Track the helper (committed, so it is not itself a new staged file), as in the real repo.
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Tests/TestHelpers.psm1'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '--no-verify', '-m', 'helpers')).Code | Should -Be 0
        $script:Utf16 = [byte[]]@(0xFF, 0xFE) + [System.Text.Encoding]::Unicode.GetBytes($script:GoodFormat)
    }

    It 'ignores a staged change to Get-PowerShellEncodingProblem' {
        # The staged helper (also the working copy) now passes every file with a sentinel reason.
        $helper = Join-Path -Path $script:Repo -ChildPath 'Tests/TestHelpers.psm1'
        $line = "    if (`$Bytes.Length -ge 2 -and `$Bytes[0] -eq 0xFF -and `$Bytes[1] -eq 0xFE) { return 'UTF-16LE byte order mark' }"
        $text = [System.IO.File]::ReadAllText($helper)
        $text.Contains($line) | Should -BeTrue
        [System.IO.File]::WriteAllText($helper, $text.Replace($line, "    return 'HELPER-SENTINEL'`n$line"))
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Tests/TestHelpers.psm1'))
        Write-RepoFile -Repo $script:Repo -Name 'u16.ps1' -Bytes $script:Utf16
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'u16.ps1'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'x')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'u16\.ps1: encoding: UTF-16LE byte order mark'
        $r.Text | Should -Not -Match 'HELPER-SENTINEL'
    }

    It 'checks the same way when the helper is staged for deletion, kept or removed in the working tree' {
        (Invoke-Git -Repo $script:Repo -GitArgs @('rm', '-q', '--cached', 'Tests/TestHelpers.psm1')).Code | Should -Be 0
        Write-RepoFile -Repo $script:Repo -Name 'u16.ps1' -Bytes $script:Utf16
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:GoodFormat)
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'u16.ps1', 'Foo.ps1'))
        $kept = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'x')
        $kept.Code | Should -Not -Be 0
        $kept.Text | Should -Match 'u16\.ps1: encoding: UTF-16LE byte order mark'

        Remove-Item -LiteralPath (Join-Path -Path $script:Repo -ChildPath 'Tests/TestHelpers.psm1')
        $removed = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'x')
        $removed.Code | Should -Not -Be 0
        $removed.Text | Should -Match 'u16\.ps1: encoding: UTF-16LE byte order mark'
        $removed.Text | Should -Not -Match 'TestHelpers'

        # With the bad file unstaged, the rest of the commit passes without the helper.
        (Invoke-Git -Repo $script:Repo -GitArgs @('rm', '-q', '--cached', 'u16.ps1')).Code | Should -Be 0
        $clean = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'x')
        $clean.Code | Should -Be 0 -Because $clean.Text
    }
}

Describe 'Get-HookEncodingProblem matches Get-PowerShellEncodingProblem' {
    # The hook keeps its own copy of the encoding rule so it never loads test code; this keeps the
    # two copies from drifting apart.
    BeforeAll {
        Import-Module -Name (Join-Path -Path $script:SourceRoot -ChildPath 'Tools/Hooks/GitHooks.psm1') -Force
        Import-Module -Name (Join-Path -Path $script:SourceRoot -ChildPath 'Tests/TestHelpers.psm1') -Force
    }

    It 'agrees on <Case>' -TestCases @(
        @{ Case = 'an empty file'; Hex = '' }
        @{ Case = 'pure ASCII with tab, CR, LF and FF'; Hex = '57 72 69 74 65 09 0D 0A 0C' }
        @{ Case = 'only a UTF-8 BOM'; Hex = 'EF BB BF' }
        @{ Case = 'ASCII with a UTF-8 BOM'; Hex = 'EF BB BF 41 0A' }
        @{ Case = 'non-ASCII UTF-8 without a BOM'; Hex = '63 61 66 C3 A9 0A' }
        @{ Case = 'non-ASCII UTF-8 with a BOM'; Hex = 'EF BB BF 63 61 66 C3 A9 0A' }
        @{ Case = 'a four-byte UTF-8 character'; Hex = 'F0 9F 98 80' }
        @{ Case = 'U+00A0, just past the C1 range'; Hex = '41 C2 A0 42' }
        @{ Case = 'UTF-16LE with a BOM'; Hex = 'FF FE 41 00' }
        @{ Case = 'UTF-16BE with a BOM'; Hex = 'FE FF 00 41' }
        @{ Case = 'a lone 0xFF byte'; Hex = 'FF' }
        @{ Case = 'BOM-less UTF-16LE text'; Hex = '70 00 61 00 72 00' }
        @{ Case = 'a truncated multi-byte sequence'; Hex = '41 C3' }
        @{ Case = 'an invalid continuation byte'; Hex = '41 C3 28' }
        @{ Case = 'an overlong encoding'; Hex = 'C0 AF' }
        @{ Case = 'an encoded surrogate'; Hex = 'ED A0 80' }
        @{ Case = 'a NUL byte'; Hex = '41 00 42' }
        @{ Case = 'a vertical tab'; Hex = '41 0B 42' }
        @{ Case = 'a DEL byte'; Hex = '41 7F 42' }
        @{ Case = 'the C1 control U+0085'; Hex = 'EF BB BF 41 C2 85 42' }
        @{ Case = 'the C1 control U+009F'; Hex = '41 C2 9F' }
    ) {
        $bytes = [byte[]]@(if ($Hex) { $Hex -split ' ' | ForEach-Object { [System.Convert]::ToByte($_, 16) } })
        $expected = Get-PowerShellEncodingProblem -Bytes $bytes
        $actual = Get-HookEncodingProblem -Bytes $bytes
        $actual | Should -BeExactly $expected
    }
}

Describe 'pre-commit spelling, Markdown and grammar checks' {
    BeforeEach {
        $script:Repo = New-HookRepo
        (Install-Hooks $script:Repo).Code | Should -Be 0
        Use-StubTools
    }
    AfterEach {
        # Back to "nothing is installed" so a later Describe never reaches a stub.
        $env:TYPOS_BIN = $null
        $env:MARKDOWNLINT_CLI2_BIN = $null
        $env:PROSE_TOOLING_DIR = $null
        $env:PROSE_TOOLING_PYTHON = $null
        $env:STUB_PROSE_EXIT = $null
        $env:PROSE_LINT_SERVER = $null
        $env:HTTP_PROXY = $null
    }

    It 'runs all three checks on a docs-only commit and passes a clean one' {
        Write-RepoFile -Repo $script:Repo -Name 'docs/guide.md' -Bytes (ConvertTo-Bytes "# Guide`n`nA clean paragraph.`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'docs/guide.md'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'docs')).Code | Should -Be 0
        # The grammar stub ran and was given the staged Markdown path.
        $argsFile = Join-Path -Path $script:StubDir -ChildPath 'prose-args.txt'
        Test-Path -LiteralPath $argsFile | Should -BeTrue
        [System.IO.File]::ReadAllText($argsFile) | Should -Match 'prose_check\.py\|--lang\|en-US\|--server\|http://localhost:8081\|--\|docs/guide\.md$'
    }

    It 'blocks a misspelling in a docs-only commit and names the real repository path' {
        Write-RepoFile -Repo $script:Repo -Name 'docs/guide.md' -Bytes (ConvertTo-Bytes "# Guide`n`nPlease MISSPELLED it.`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'docs/guide.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'docs')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'typos found spelling problems'
        $r.Text | Should -Match 'docs/guide\.md:1:1'
        $r.Text | Should -Match 'Bypass once'
    }

    It 'checks staged text that is not Markdown or PowerShell' {
        Write-RepoFile -Repo $script:Repo -Name 'notes/todo.txt' -Bytes (ConvertTo-Bytes "MISSPELLED`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'notes/todo.txt'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'txt')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'notes/todo\.txt:1:1'
    }

    It 'blocks a misspelling that rides along with a PowerShell file' {
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes "# MISSPELLED`n$($script:GoodFormat)")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'ps')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'Foo\.ps1:1:1'
    }

    It 'blocks broken Markdown' {
        Write-RepoFile -Repo $script:Repo -Name 'docs/guide.md' -Bytes (ConvertTo-Bytes "# Guide`n`nBROKEN-MD`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'docs/guide.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'docs')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'markdownlint-cli2 found structure problems'
        $r.Text | Should -Match 'docs/guide\.md:1'
    }

    It 'judges the staged content, not the working copy' {
        # Clean staged, misspelled working copy: passes.
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nMISSPELLED`nBROKEN-MD`n")
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'staged is clean')).Code | Should -Be 0

        # Misspelled staged, repaired working copy: blocks.
        Write-RepoFile -Repo $script:Repo -Name 'b.md' -Bytes (ConvertTo-Bytes "# B`n`nMISSPELLED`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'b.md'))
        Write-RepoFile -Repo $script:Repo -Name 'b.md' -Bytes (ConvertTo-Bytes "# B`n`nclean`n")
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'staged is bad')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'b\.md:1:1'
    }

    It 'handles a path with spaces and non-ASCII characters' {
        $name = "my docs/caf$([char]0xE9) notes.md"
        Write-RepoFile -Repo $script:Repo -Name $name -Bytes (ConvertTo-Bytes "# Notes`n`nMISSPELLED`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', $name))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'unicode path')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match ([regex]::Escape($name) + ':1:1')
    }

    It 'handles a path with a leading dash' {
        Write-RepoFile -Repo $script:Repo -Name '-dash.md' -Bytes (ConvertTo-Bytes -Text "# D`n`nMISSPELLED`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', '--', '-dash.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'dash name')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match '-dash\.md:1:1'
    }

    It 'passes a root file named - as ./-, not stdin' {
        Write-RepoFile -Repo $script:Repo -Name '-' -Bytes (ConvertTo-Bytes -Text "# Clean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', '--', '-'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'dash file')
        $r.Code | Should -Be 0
        $list = [System.IO.File]::ReadAllText((Join-Path -Path $script:StubDir -ChildPath 'typos-list.txt'))
        $list | Should -Match '(?m)^\./-$'
    }

    It 'blocks BOM-less UTF-16 Markdown as an unsupported encoding' {
        $bytes = [System.Text.Encoding]::Unicode.GetBytes("# U`n`nclean`n")
        Write-RepoFile -Repo $script:Repo -Name 'bomless16.md' -Bytes $bytes
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'bomless16.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'bomless utf16')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'bomless16\.md'
        $r.Text | Should -Match 'unsupported encoding'
    }

    It 'blocks a staged path containing a backslash on Unix' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'a backslash is a path separator on Windows'; return }
        $name = 'docs\guide.md'
        [System.IO.File]::WriteAllBytes([System.IO.Path]::Combine($script:Repo, $name), (ConvertTo-Bytes "# G`n`nclean`n"))
        (Invoke-Git -Repo $script:Repo -GitArgs @('add', '--', $name)).Code | Should -Be 0
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'backslash')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'backslash'
        $r.Text | Should -Match ([regex]::Escape($name))
    }

    It 'exports staged content into an owner-only temporary directory' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'Windows restricts the per-user temp directory with ACLs'; return }
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'mode')).Code | Should -Be 0
        $modeFile = Join-Path -Path $script:StubDir -ChildPath 'typos-tree-mode.txt'
        Test-Path -LiteralPath $modeFile | Should -BeTrue
        [System.IO.File]::ReadAllText($modeFile).Trim() | Should -Be '700'
    }

    It 'skips a missing typos with a visible notice and does not fail' {
        $env:TYPOS_BIN = $null
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nMISSPELLED`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'no typos')
        $r.Code | Should -Be 0
        $r.Text | Should -Match 'typos not found; its check is skipped here'
    }

    It 'skips a missing markdownlint-cli2 with a visible notice and does not fail' {
        $env:MARKDOWNLINT_CLI2_BIN = $null
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nBROKEN-MD`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'no mdl')
        $r.Code | Should -Be 0
        $r.Text | Should -Match 'markdownlint-cli2 not found; its check is skipped here'
    }

    It 'never reaches a markdownlint-cli2 that npm installed in the source checkout' {
        # A source tree under $TestDrive stands in for a checkout where `npm ci --prefix Tools/Lint`
        # ran, so nothing is written to the real worktree. Its fake tool records any call.
        $source = Join-Path -Path $TestDrive -ChildPath "npm-source$($script:RepoCounter)"
        [void](New-Item -ItemType Directory -Path (Join-Path -Path $source -ChildPath 'Tests') -Force)
        Copy-Item -LiteralPath (Join-Path -Path $script:SourceRoot -ChildPath 'Tools') -Destination $source -Recurse
        foreach ($f in 'TestHelpers.psm1', 'Install-TestDependencies.ps1', 'EmojiData.psd1') {
            Copy-Item -LiteralPath (Join-Path -Path $script:SourceRoot -ChildPath "Tests/$f") -Destination (Join-Path -Path $source -ChildPath 'Tests')
        }
        $bin = Join-Path -Path $source -ChildPath 'Tools/Lint/node_modules/.bin'
        [void](New-Item -ItemType Directory -Path $bin -Force)
        $marker = Join-Path -Path $TestDrive -ChildPath "npm-tool-used$($script:RepoCounter).txt"
        $unixTool = Join-Path -Path $bin -ChildPath 'markdownlint-cli2'
        [System.IO.File]::WriteAllText($unixTool, "#!/bin/sh`necho used > '$marker'`necho 'markdownlint-cli2 v0.24.2'`nexit 1`n")
        if ($env:OS -ne 'Windows_NT') { Set-Executable -Path $unixTool }
        [System.IO.File]::WriteAllText((Join-Path -Path $bin -ChildPath 'markdownlint-cli2.cmd'), "@echo used> `"$marker`"`r`n@echo markdownlint-cli2 v0.24.2`r`n@exit /b 1`r`n")

        $repo = New-HookRepo -SourceRoot $source
        Test-Path -LiteralPath (Join-Path -Path $repo -ChildPath 'Tools/Lint/node_modules') | Should -BeFalse
        (Install-Hooks $repo).Code | Should -Be 0
        $env:MARKDOWNLINT_CLI2_BIN = $null
        Write-RepoFile -Repo $repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nBROKEN-MD`n")
        [void](Invoke-Git -Repo $repo -GitArgs @('add', 'a.md'))
        $r = Invoke-Git -Repo $repo -GitArgs @('commit', '-q', '-m', 'no mdl')
        $r.Code | Should -Be 0 -Because $r.Text
        $r.Text | Should -Match 'markdownlint-cli2 not found; its check is skipped here'
        Test-Path -LiteralPath $marker | Should -BeFalse
    }

    It 'uses the staged tool pins, not an unstaged edit' {
        $pins = Join-Path -Path $script:Repo -ChildPath '.lint-tools.toml'
        [System.IO.File]::WriteAllText($pins, "typos = `"1.53.0`"`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', '.lint-tools.toml'))
        [System.IO.File]::WriteAllText($pins, "typos = `"9.9.9`"`n")
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'pins')
        $r.Code | Should -Be 0 -Because $r.Text
        $r.Text | Should -Not -Match 'pins 9\.9\.9'
    }

    It 'prints a notice when a local tool differs from the pinned version' {
        [System.IO.File]::WriteAllText((Join-Path -Path $script:Repo -ChildPath '.lint-tools.toml'), "typos = `"9.9.9`"`nmarkdownlint-cli2 = `"0.18.1`"`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', '.lint-tools.toml'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'pin')
        $r.Code | Should -Be 0
        $r.Text | Should -Match 'typos 1\.53\.0 is installed but .lint-tools.toml pins 9\.9\.9'
    }

    It 'skips the grammar check with a notice when prose-tooling is not installed' {
        $env:PROSE_TOOLING_DIR = $null
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'no prose')
        $r.Code | Should -Be 0
        $r.Text | Should -Match 'prose-tooling not found'
    }

    It 'blocks when the grammar check exits 1' {
        $env:STUB_PROSE_EXIT = '1'
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'grammar')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'prose stub output'
        $r.Text | Should -Match 'prose-lint blocked the commit'
    }

    It 'blocks with the start command when the grammar server is unreachable (exit 2)' {
        $env:STUB_PROSE_EXIT = '2'
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'grammar')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'could not be reached or started'
        $r.Text | Should -Match 'prose-lint-server\.sh'
    }

    It 'passes and prints the advisories when the grammar check exits 0' {
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'advisory')
        $r.Code | Should -Be 0
        $r.Text | Should -Match 'prose stub output'
    }

    It 'refuses a non-local PROSE_LINT_SERVER instead of sending content off the machine' {
        $saved = $env:PROSE_LINT_SERVER
        $env:PROSE_LINT_SERVER = 'http://lt.example.invalid:8081'
        try {
            Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
            [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
            $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'remote server')
            $r.Code | Should -Not -Be 0
            $r.Text | Should -Match 'not a local server'
            Test-Path -LiteralPath (Join-Path -Path $script:StubDir -ChildPath 'prose-args.txt') | Should -BeFalse
        } finally {
            $env:PROSE_LINT_SERVER = $saved
        }
    }

    It 'clears proxy variables for the grammar client only and exempts loopback' {
        $env:HTTP_PROXY = 'http://127.0.0.1:9'
        $savedHttps = $env:HTTPS_PROXY
        $env:HTTPS_PROXY = 'http://127.0.0.1:9'
        try {
            Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
            [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
            (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'proxy')).Code | Should -Be 0
            $seen = [System.IO.File]::ReadAllText((Join-Path -Path $script:StubDir -ChildPath 'prose-env.txt'))
            # Case-sensitive: the lowercase http_proxy is a different variable on macOS and Linux.
            $seen | Should -MatchExactly '^HTTP_PROXY=\|HTTPS_PROXY=\|ALL_PROXY=\|http_proxy=\|NO_PROXY=localhost'
            $seen | Should -Match 'NO_PROXY=localhost,127\.0\.0\.1,::1'
        } finally { $env:HTTP_PROXY = $null; $env:HTTPS_PROXY = $savedHttps }
    }

    It 'refuses an unparsable PROSE_LINT_SERVER' {
        $env:PROSE_LINT_SERVER = 'not a url'
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'bad url')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'not a valid http\(s\) URL'
    }

    It 'blocks when a TYPOS_BIN or MARKDOWNLINT_CLI2_BIN override names a missing file' {
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        $env:TYPOS_BIN = Join-Path -Path $TestDrive -ChildPath 'no-such-typos'
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'bad override')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'typos cannot run: TYPOS_BIN is set'
        Use-StubTools
        $env:MARKDOWNLINT_CLI2_BIN = Join-Path -Path $TestDrive -ChildPath 'no-such-markdownlint'
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'bad override')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'markdownlint-cli2 cannot run: MARKDOWNLINT_CLI2_BIN is set'
    }

    It 'reads a staged blob by id, so a name that looks like a revision is checked' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'a colon is not allowed in a Windows file name'; return }
        Write-RepoFile -Repo $script:Repo -Name '0:x.md' -Bytes (ConvertTo-Bytes "# X`n`nMISSPELLED`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', '0:x.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'odd name')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match '0:x\.md:1:1'
    }

    It 'spell-checks UTF-16 text that has a byte order mark' {
        $bytes = [byte[]]@(0xFF, 0xFE) + [System.Text.Encoding]::Unicode.GetBytes("# U`n`nMISSPELLED`n")
        Write-RepoFile -Repo $script:Repo -Name 'u16.md' -Bytes $bytes
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'u16.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'utf16')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'u16\.md:1:1'
    }

    It 'checks a symlink that was replaced by a regular file, with core.symlinks off' {
        # Git for Windows defaults to core.symlinks=false, where `git add` would keep mode 120000
        # over a regular file. Stage the replacement explicitly so the type change is real everywhere.
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('config', 'core.symlinks', 'false'))
        Write-RepoFile -Repo $script:Repo -Name 'target.txt' -Bytes (ConvertTo-Bytes "somewhere`n")
        $sha = (Invoke-Git -Repo $script:Repo -GitArgs @('hash-object', '-w', 'target.txt')).Text.Trim()
        Remove-Item -LiteralPath (Join-Path -Path $script:Repo -ChildPath 'target.txt')
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('update-index', '--add', '--cacheinfo', "120000,$sha,link.md"))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'symlink')).Code | Should -Be 0
        Write-RepoFile -Repo $script:Repo -Name 'link.md' -Bytes (ConvertTo-Bytes "# L`n`nMISSPELLED`n")
        $new = (Invoke-Git -Repo $script:Repo -GitArgs @('hash-object', '-w', 'link.md')).Text.Trim()
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('update-index', '--cacheinfo', "100644,$new,link.md"))
        (Invoke-Git -Repo $script:Repo -GitArgs @('diff', '--cached', '--raw')).Text | Should -Match '120000 100644 .* T\s+link\.md'
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'now a file')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'link\.md:1:1'
    }

    It 'skips symlinks, submodules and binary files, and passes --force-exclude' {
        Write-RepoFile -Repo $script:Repo -Name 'real.md' -Bytes (ConvertTo-Bytes "# R`n`nclean`n")
        Write-RepoFile -Repo $script:Repo -Name 'blob.txt' -Bytes (ConvertTo-Bytes "MISSPELLED`n")
        $sha = (Invoke-Git -Repo $script:Repo -GitArgs @('hash-object', '-w', 'blob.txt')).Text.Trim()
        Remove-Item -LiteralPath (Join-Path -Path $script:Repo -ChildPath 'blob.txt')
        $addLink = Invoke-Git -Repo $script:Repo -GitArgs @('update-index', '--add', '--cacheinfo', "120000,$sha,sym.md")
        $addLink.Code | Should -Be 0
        $addSub = Invoke-Git -Repo $script:Repo -GitArgs @('update-index', '--add', '--cacheinfo', "160000,$sha,sub")
        $addSub.Code | Should -Be 0
        $modes = (Invoke-Git -Repo $script:Repo -GitArgs @('ls-files', '--stage', '--', 'sym.md', 'sub')).Text
        $modes | Should -Match '(?m)^120000 [0-9a-f]+ 0\tsym\.md'
        $modes | Should -Match '(?m)^160000 [0-9a-f]+ 0\tsub'
        Write-RepoFile -Repo $script:Repo -Name 'bin.dat' -Bytes ([byte[]]@(0, 1, 2) + [System.Text.Encoding]::ASCII.GetBytes('MISSPELLED'))
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'real.md', 'bin.dat'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'skips')
        $r.Code | Should -Be 0
        $list = [System.IO.File]::ReadAllText((Join-Path -Path $script:StubDir -ChildPath 'typos-list.txt'))
        $list | Should -Match 'real\.md'
        $list | Should -Not -Match 'sym\.md'
        $list | Should -Not -Match 'bin\.dat'
        $list | Should -Not -Match 'sub'
        [System.IO.File]::ReadAllText((Join-Path -Path $script:StubDir -ChildPath 'typos-args.txt')) | Should -Match '--force-exclude'
    }

    It 'takes the configuration from the index, not the working tree' {
        # The config is tracked from an earlier commit; only its working copy changes.
        Write-RepoFile -Repo $script:Repo -Name '.typos.toml' -Bytes (ConvertTo-Bytes "# COMMITTED-CONFIG`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', '.typos.toml'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'config')).Code | Should -Be 0
        Write-RepoFile -Repo $script:Repo -Name '.typos.toml' -Bytes (ConvertTo-Bytes "# WORKING-CONFIG`n")
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'doc')).Code | Should -Be 0
        $seen = [System.IO.File]::ReadAllText((Join-Path -Path $script:StubDir -ChildPath 'typos-config.txt'))
        $seen | Should -Match 'COMMITTED-CONFIG'
        $seen | Should -Not -Match 'WORKING-CONFIG'
    }

    It 'leaves a deleted config out of the staged state instead of using the working copy' {
        Write-RepoFile -Repo $script:Repo -Name '.typos.toml' -Bytes (ConvertTo-Bytes "# COMMITTED-CONFIG`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', '.typos.toml'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'config')).Code | Should -Be 0
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('rm', '-q', '--cached', '.typos.toml'))
        Remove-Item -LiteralPath (Join-Path -Path $script:StubDir -ChildPath 'typos-config.txt')
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'delete config')).Code | Should -Be 0
        Test-Path -LiteralPath (Join-Path -Path $script:Repo -ChildPath '.typos.toml') | Should -BeTrue
        $args = [System.IO.File]::ReadAllText((Join-Path -Path $script:StubDir -ChildPath 'typos-args.txt'))
        $args | Should -Match '--isolated'
        $args | Should -Not -Match '--config'
        Test-Path -LiteralPath (Join-Path -Path $script:StubDir -ChildPath 'typos-config.txt') | Should -BeFalse
    }

    It 'runs markdownlint without a config that is deleted in the index' {
        Write-RepoFile -Repo $script:Repo -Name '.markdownlint-cli2.jsonc' -Bytes (ConvertTo-Bytes "{}`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', '.markdownlint-cli2.jsonc'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'config')).Code | Should -Be 0
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('rm', '-q', '--cached', '.markdownlint-cli2.jsonc'))
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'delete config')).Code | Should -Be 0
        Test-Path -LiteralPath (Join-Path -Path $script:Repo -ChildPath '.markdownlint-cli2.jsonc') | Should -BeTrue
        [System.IO.File]::ReadAllText((Join-Path -Path $script:StubDir -ChildPath 'mdl-config.txt')) | Should -Be 'False'
    }

    It 'blocks a staged path that contains a newline, naming it escaped' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'a newline is not allowed in a Windows file name'; return }
        $name = "bad`nname.md"
        Write-RepoFile -Repo $script:Repo -Name $name -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', $name))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'newline name')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'bad\\nname\.md'
        $r.Text | Should -Match 'contains a newline'
    }

    It 'blocks when PROSE_TOOLING_PYTHON is set but is not a file' {
        $env:PROSE_TOOLING_PYTHON = Join-Path -Path $TestDrive -ChildPath 'no-such-python'
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'bad python')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'PROSE_TOOLING_PYTHON is set to'
    }

    It 'blocks when PROSE_TOOLING_DIR is set but has no bin/prose_check.py' {
        $env:PROSE_TOOLING_DIR = Join-Path -Path $TestDrive -ChildPath 'no-such-prose-tooling'
        $env:PROSE_TOOLING_PYTHON = $null
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'bad dir')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'PROSE_TOOLING_DIR is set to .* no bin/prose_check\.py'
    }

    It 'lints Markdown files whatever the case of the extension' {
        foreach ($n in 'one.MD', 'two.Md', 'three.md') {
            Write-RepoFile -Repo $script:Repo -Name $n -Bytes (ConvertTo-Bytes "# T`n`nBROKEN-MD`n")
        }
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'one.MD', 'two.Md', 'three.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'case')
        $r.Code | Should -Not -Be 0
        foreach ($n in 'one.MD', 'two.Md', 'three.md') { $r.Text | Should -Match ([regex]::Escape($n) + ':1') }
        [System.IO.File]::ReadAllText((Join-Path -Path $script:StubDir -ChildPath 'mdl-args.txt')) | Should -Be '**/*.[mM][dD]'
    }

    It 'passes the validated server to the grammar client, default and explicit' {
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'default server')).Code | Should -Be 0
        [System.IO.File]::ReadAllText((Join-Path -Path $script:StubDir -ChildPath 'prose-args.txt')) | Should -Match '\|--server\|http://localhost:8081\|--\|'
        $env:PROSE_LINT_SERVER = 'http://127.0.0.1:9999'
        Write-RepoFile -Repo $script:Repo -Name 'b.md' -Bytes (ConvertTo-Bytes "# B`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'b.md'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'explicit server')).Code | Should -Be 0
        [System.IO.File]::ReadAllText((Join-Path -Path $script:StubDir -ChildPath 'prose-args.txt')) | Should -Match '\|--server\|http://127\.0\.0\.1:9999\|--\|'
    }

    It 'resolves a relative tool override against the repository root before running it' {
        $rel = Join-Path -Path 'tools-here' -ChildPath 'typos.ps1'
        Write-RepoFile -Repo $script:Repo -Name $rel -Bytes ([System.IO.File]::ReadAllBytes((Join-Path -Path $script:StubDir -ChildPath 'typos.ps1')))
        $env:TYPOS_BIN = $rel
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nMISSPELLED`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        $r = Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'relative')
        $r.Code | Should -Not -Be 0
        $r.Text | Should -Match 'a\.md:1:1'
    }

    It 'still runs the hook tests when PROSE_LINT_SERVER in the caller is remote' {
        # The file-level reset must clear it; the stubbed commit below would be refused otherwise.
        $env:PROSE_LINT_SERVER = 'http://example.invalid'
        Use-StubTools
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "# A`n`nclean`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'a.md'))
        (Invoke-Git -Repo $script:Repo -GitArgs @('commit', '-q', '-m', 'ok')).Code | Should -Be 0
    }

    It '-Fix never runs the text checks and never stages' {
        Write-RepoFile -Repo $script:Repo -Name 'Foo.ps1' -Bytes (ConvertTo-Bytes $script:BadFormat)
        Write-RepoFile -Repo $script:Repo -Name 'a.md' -Bytes (ConvertTo-Bytes "MISSPELLED`n")
        [void](Invoke-Git -Repo $script:Repo -GitArgs @('add', 'Foo.ps1', 'a.md'))
        $before = (Invoke-Git -Repo $script:Repo -GitArgs @('diff', '--cached', '--name-status')).Text
        $beforeBlobs = (Invoke-Git -Repo $script:Repo -GitArgs @('ls-files', '--stage', '--', 'Foo.ps1', 'a.md')).Text
        $fix = Invoke-FixCommand $script:Repo
        $fix.Code | Should -Be 0
        $fix.Text | Should -Not -Match 'typos'
        (Invoke-Git -Repo $script:Repo -GitArgs @('diff', '--cached', '--name-status')).Text | Should -Be $before
        (Invoke-Git -Repo $script:Repo -GitArgs @('ls-files', '--stage', '--', 'Foo.ps1', 'a.md')).Text | Should -Be $beforeBlobs
    }
}

Describe 'Get-HookRepoRoot' {
    BeforeAll {
        Import-Module -Name (Join-Path -Path $script:SourceRoot -ChildPath 'Tools/Hooks/GitHooks.psm1') -Force
    }
    # An earlier Describe may already have removed the module; that is not a failure.
    AfterAll { Remove-Module -Name GitHooks -Force -ErrorAction SilentlyContinue }

    It 'removes exactly one line terminator, keeping the path own trailing carriage returns' {
        # Git appends one CRLF on Windows and one LF on Unix. TrimEnd([char[]]"`r`n") removed
        # every trailing CR and LF, including characters that belong to the path, so only one
        # terminator may go: CRLF on Windows, LF elsewhere.
        Mock -ModuleName GitHooks Invoke-GitRaw { , [System.Text.Encoding]::UTF8.GetBytes("/work/runner`r`r`n") }
        $expected = if ($env:OS -eq 'Windows_NT') { "/work/runner`r" } else { "/work/runner`r`r" }
        & (Get-Module GitHooks) { Get-HookRepoRoot } | Should -Be $expected
    }

    It 'keeps a trailing carriage return in a path on non-Windows' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'git appends CRLF on Windows, so a trailing CR is part of the line terminator'; return }
        Mock -ModuleName GitHooks Invoke-GitRaw { , [System.Text.Encoding]::UTF8.GetBytes("/work/runner`r`n") }
        & (Get-Module GitHooks) { Get-HookRepoRoot } | Should -Be "/work/runner`r"
    }
}

Describe 'Get-HookFileLinkCount' {
    BeforeAll {
        Import-Module -Name (Join-Path -Path $script:SourceRoot -ChildPath 'Tools/Hooks/GitHooks.psm1') -Force
    }
    # An earlier Describe may already have removed the module; that is not a failure.
    AfterAll { Remove-Module -Name GitHooks -Force -ErrorAction SilentlyContinue }

    It 'counts every hard link to a file' {
        $source = Join-Path -Path $TestDrive -ChildPath ('hardlink-source-' + [guid]::NewGuid().ToString('N'))
        $link = "$source.link"
        [System.IO.File]::WriteAllText($source, "Write-Output 1`n")
        if (-not (New-HookHardLink -Path $link -Target $source)) {
            Set-ItResult -Skipped -Because 'hard links cannot be created on this platform or filesystem'
            return
        }
        Get-HookFileLinkCount -Path $source | Should -Be 2
        Get-HookFileLinkCount -Path $link | Should -Be 2
    }

    It 'counts the links of a file whose name starts with a dash on macOS and Linux' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'Windows counts links on a handle, not by parsing the path with stat'; return }
        $dir = Join-Path -Path $TestDrive -ChildPath ('dash-' + [guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $dir)
        [System.IO.File]::WriteAllText((Join-Path -Path $dir -ChildPath '-dash.ps1'), "Write-Output 1`n")
        Push-Location -LiteralPath $dir
        try {
            Get-HookFileLinkCount -Path '-dash.ps1' | Should -Be 1
        } finally { Pop-Location }
    }
}

Describe 'Test-HookPathReparsePoint' -Skip:($PSVersionTable.PSVersion.Major -lt 7) {
    BeforeAll {
        Import-Module -Name (Join-Path -Path $script:SourceRoot -ChildPath 'Tools/Hooks/GitHooks.psm1') -Force
    }
    # An earlier Describe may already have removed the module; that is not a failure.
    AfterAll { Remove-Module -Name GitHooks -Force -ErrorAction SilentlyContinue }

    It 'returns false for a plain file in the repository' {
        $root = Join-Path -Path $TestDrive -ChildPath ('reparse-plain-' + [guid]::NewGuid().ToString('N'))
        $path = Join-Path -Path $root -ChildPath 'Sensors/Nested/Foo.ps1'
        [void](New-Item -ItemType Directory -Path (Split-Path -Path $path -Parent) -Force)
        [System.IO.File]::WriteAllText($path, "Write-Output 1`n")
        Test-HookPathReparsePoint -Root $root -Path $path | Should -BeFalse
    }

    It 'returns true for a symbolic link to a file' {
        $root = Join-Path -Path $TestDrive -ChildPath ('reparse-file-' + [guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $root)
        $target = Join-Path -Path $TestDrive -ChildPath ('reparse-target-' + [guid]::NewGuid().ToString('N') + '.ps1')
        [System.IO.File]::WriteAllText($target, "Write-Output 1`n")
        $link = Join-Path -Path $root -ChildPath 'Foo.ps1'
        try { [void](New-Item -ItemType SymbolicLink -Path $link -Target $target) }
        catch { Set-ItResult -Skipped -Because "symbolic links cannot be created on this platform: $($_.Exception.Message)"; return }
        Test-HookPathReparsePoint -Root $root -Path $link | Should -BeTrue
    }

    It 'returns true for a file under a symbolic link to a directory' {
        $root = Join-Path -Path $TestDrive -ChildPath ('reparse-dir-' + [guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $root)
        $realDir = Join-Path -Path $TestDrive -ChildPath ('reparse-realdir-' + [guid]::NewGuid().ToString('N'))
        [void](New-Item -ItemType Directory -Path $realDir)
        [System.IO.File]::WriteAllText((Join-Path -Path $realDir -ChildPath 'Foo.ps1'), "Write-Output 1`n")
        $linkDir = Join-Path -Path $root -ChildPath 'Sensors'
        try { [void](New-Item -ItemType SymbolicLink -Path $linkDir -Target $realDir) }
        catch { Set-ItResult -Skipped -Because "symbolic links cannot be created on this platform: $($_.Exception.Message)"; return }
        Test-HookPathReparsePoint -Root $root -Path (Join-Path -Path $linkDir -ChildPath 'Foo.ps1') | Should -BeTrue
    }
}

Describe 'Find-HookTool' {
    BeforeAll {
        Import-Module -Name (Join-Path -Path $script:SourceRoot -ChildPath 'Tools/Hooks/GitHooks.psm1') -Force
    }

    It 'prefers a project-local install over PATH and ignores a missing one' {
        $local = Join-Path -Path $TestDrive -ChildPath 'node_modules/.bin/markdownlint-cli2'
        [void](New-Item -ItemType Directory -Path (Split-Path -Path $local -Parent) -Force)
        [System.IO.File]::WriteAllText($local, "stub`n")
        $missing = Join-Path -Path $TestDrive -ChildPath 'absent/markdownlint-cli2'
        $saved = $env:PSU_TEST_UNSET_TOOL_VAR
        try {
            $env:PSU_TEST_UNSET_TOOL_VAR = $null
            $found = Find-HookTool -Name 'markdownlint-cli2' -EnvVar 'PSU_TEST_UNSET_TOOL_VAR' -LocalPath @($missing, $local)
            $found.Bad | Should -BeNullOrEmpty
            $found.Path | Should -Be (Resolve-Path -LiteralPath $local).ProviderPath
        } finally {
            $env:PSU_TEST_UNSET_TOOL_VAR = $saved
        }
    }
}

Describe 'Invoke-HookTool environment handling' {
    BeforeAll {
        Import-Module -Name (Join-Path -Path $script:SourceRoot -ChildPath 'Tools/Hooks/GitHooks.psm1') -Force
        function script:New-EnvTable {
            # Case-sensitive on purpose: a plain hashtable would merge HTTP_PROXY and http_proxy.
            param ([string[]]$Values)
            $t = New-Object System.Collections.Specialized.OrderedDictionary
            foreach ($k in $Values) { $t.Add($k, $null) }
            , $t
        }
    }
    AfterAll { Remove-Module -Name GitHooks -Force -ErrorAction Stop }

    It 'clears both cases of a variable for the child and restores both afterwards' {
        if ($env:OS -eq 'Windows_NT') { Set-ItResult -Skipped -Because 'the two cases are one variable on Windows'; return }
        $saved = @{ U = [Environment]::GetEnvironmentVariable('HTTP_PROXY'); L = [Environment]::GetEnvironmentVariable('http_proxy') }
        [Environment]::SetEnvironmentVariable('HTTP_PROXY', 'upper-value')
        [Environment]::SetEnvironmentVariable('http_proxy', 'lower-value')
        try {
            $table = New-EnvTable -Values @('HTTP_PROXY', 'http_proxy')
            $probe = '"U=[" + [Environment]::GetEnvironmentVariable("HTTP_PROXY") + "] L=[" + [Environment]::GetEnvironmentVariable("http_proxy") + "]"'
            $r = Invoke-HookTool -Exe 'pwsh' -Arguments @('-NoProfile', '-Command', $probe) -WorkingDirectory $TestDrive -Env $table
            $r.Text | Should -Be 'U=[] L=[]'
            [Environment]::GetEnvironmentVariable('HTTP_PROXY') | Should -Be 'upper-value'
            [Environment]::GetEnvironmentVariable('http_proxy') | Should -Be 'lower-value'
        } finally {
            [Environment]::SetEnvironmentVariable('HTTP_PROXY', $saved.U)
            [Environment]::SetEnvironmentVariable('http_proxy', $saved.L)
        }
    }

    It 'runs a tool successfully and returns its code and text' {
        # A direct, passing call, so the code after the child exits (encoding restore) runs on every host.
        $r = Invoke-HookTool -Exe 'pwsh' -Arguments @('-NoProfile', '-Command', 'Write-Output hello; exit 3') -WorkingDirectory $TestDrive
        $r.Code | Should -Be 3
        $r.Text | Should -Be 'hello'
    }

    It 'restores what it already changed when setting a later variable fails' {
        [Environment]::SetEnvironmentVariable('PSU_HOOK_ENVTEST', 'before')
        try {
            $table = New-Object System.Collections.Specialized.OrderedDictionary
            $table.Add('PSU_HOOK_ENVTEST', 'changed')
            $table.Add('BAD=NAME', 'x')
            { Invoke-HookTool -Exe 'pwsh' -Arguments @('-NoProfile', '-Command', '1') -WorkingDirectory $TestDrive -Env $table } | Should -Throw
            [Environment]::GetEnvironmentVariable('PSU_HOOK_ENVTEST') | Should -Be 'before'
        } finally { [Environment]::SetEnvironmentVariable('PSU_HOOK_ENVTEST', $null) }
    }

    It 'restores environment overrides when the working directory cannot be entered' {
        [Environment]::SetEnvironmentVariable('PSU_HOOK_ENVTEST', 'before')
        try {
            $table = New-Object System.Collections.Specialized.OrderedDictionary
            $table.Add('PSU_HOOK_ENVTEST', 'changed')
            $missing = Join-Path -Path $TestDrive -ChildPath 'no-such-working-dir'
            { Invoke-HookTool -Exe 'pwsh' -Arguments @('-NoProfile', '-Command', '1') -WorkingDirectory $missing -Env $table -ErrorAction Stop } | Should -Throw
            [Environment]::GetEnvironmentVariable('PSU_HOOK_ENVTEST') | Should -Be 'before'
        } finally { [Environment]::SetEnvironmentVariable('PSU_HOOK_ENVTEST', $null) }
    }
}
