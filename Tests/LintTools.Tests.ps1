#Requires -Version 7.0
Set-StrictMode -Version 3.0
# Lint tool pin checks. Reads the pinned versions and never runs a tool. The CI text-check job
# refuses to run when its pins differ from .lint-tools.toml; this catches the same drift locally.

BeforeAll {
    $script:RepoRoot = Split-Path -Parent -Path $PSScriptRoot

    function Get-RepoText {
        param ([Parameter(Mandatory)][string]$Path)
        [System.IO.File]::ReadAllText((Join-Path -Path $script:RepoRoot -ChildPath $Path))
    }

    $script:LintTools = Get-RepoText -Path '.lint-tools.toml'
    $script:Workflow = Get-RepoText -Path '.github/workflows/test.yml'
    $script:PackageJson = Get-RepoText -Path 'Tools/Lint/package.json' | ConvertFrom-Json -AsHashtable
    $script:PackageLock = Get-RepoText -Path 'Tools/Lint/package-lock.json' | ConvertFrom-Json -AsHashtable

    function Get-ToolPin {
        # Same pattern as Get-LintPin in Tools/Hooks/GitHooks.psm1, so CRLF line endings (a Windows
        # checkout), spacing and a trailing comment parse the same way in the hook and here.
        param ([Parameter(Mandatory)][string]$Text, [Parameter(Mandatory)][string]$Tool)
        [regex]::Match($Text, '(?m)^\s*' + [regex]::Escape($Tool) + '\s*=\s*"([^"]+)"').Groups[1].Value
    }

    $script:TyposPin = Get-ToolPin -Text $script:LintTools -Tool 'typos'
    $script:MarkdownlintPin = Get-ToolPin -Text $script:LintTools -Tool 'markdownlint-cli2'
}

Describe 'Lint tool pins' {
    It 'has a typos pin in .lint-tools.toml' {
        $script:TyposPin | Should -Match '^\d+\.\d+\.\d+$'
    }

    It 'pins the same typos version in the workflow as .lint-tools.toml' {
        $workflowPin = [regex]::Match($script:Workflow, '(?m)^\s+TYPOS_VERSION: (\S+)\s*$').Groups[1].Value
        $workflowPin | Should -Be $script:TyposPin
    }

    It 'reads a pin from CRLF text with free spacing and a trailing comment' {
        Get-ToolPin -Text "# header`r`ntypos=`"1.2.3`"  # pinned`r`nmarkdownlint-cli2 = `"4.5.6`"`r`n" -Tool 'typos' | Should -Be '1.2.3'
        Get-ToolPin -Text "typos = `"1.2.3`"`r`n  markdownlint-cli2=`"4.5.6`" # pinned`r`n" -Tool 'markdownlint-cli2' | Should -Be '4.5.6'
    }

    It 'has a well-formed SHA-256 for typos in the workflow (the value itself is checked by sha256sum in CI)' {
        $checksum = [regex]::Match($script:Workflow, '(?m)^\s+TYPOS_SHA256: ([0-9a-f]{64})\s*$').Groups[1].Value
        $checksum | Should -Match '^[0-9a-f]{64}$'
    }

    It 'pins the same markdownlint-cli2 version in .lint-tools.toml and Tools/Lint/package.json' {
        $script:PackageJson['devDependencies']['markdownlint-cli2'] | Should -Be $script:MarkdownlintPin
    }

    It 'locks the same markdownlint-cli2 version in Tools/Lint/package-lock.json' {
        $rootPin = $script:PackageLock['packages']['']['devDependencies']['markdownlint-cli2']
        $installedPin = $script:PackageLock['packages']['node_modules/markdownlint-cli2']['version']
        $rootPin | Should -Be $script:MarkdownlintPin
        $installedPin | Should -Be $script:MarkdownlintPin
    }
}
