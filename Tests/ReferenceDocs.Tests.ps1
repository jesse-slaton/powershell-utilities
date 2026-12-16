#Requires -Version 7.0
# Tests for Tools/Docs/ReferenceDocs.psm1 and Build-ReferenceDocs.ps1 (issue #293). The fixture
# repositories under $TestDrive hold scripts and a module whose top-level code writes a marker
# file, so the tests can prove the generator only parses them. The last block checks the real
# repository: every .EXAMPLE passes only parameters its command declares.

Set-StrictMode -Version 3.0

BeforeAll {
    $script:RepoRoot = Split-Path -Path $PSScriptRoot -Parent
    $script:Generator = Join-Path -Path $script:RepoRoot -ChildPath 'Tools/Docs/Build-ReferenceDocs.ps1'
    Import-Module -Name (Join-Path -Path $script:RepoRoot -ChildPath 'Tools/Docs/ReferenceDocs.psm1') -Force
    $script:Marker = Join-Path -Path $TestDrive -ChildPath 'executed.txt'

    function New-FixtureRepo {
        param([string]$Name)
        $root = Join-Path -Path $TestDrive -ChildPath $Name
        $runs = "Set-Content -LiteralPath '$($script:Marker)' -Value 'ran'"
        $files = @{
            '.reference-docs.psd1'          = "@{ ScriptRoot = 'Scripts'; ModuleRoot = 'Modules'; DocsDir = 'docs'; ReferenceDir = 'reference'; NavFile = 'site.toml' }"
            'site.toml'                     = "nav = [`n  { `"Home`" = `"index.md`" },`n  # reference-nav:begin`n  # reference-nav:end`n]`n"
            'Scripts/Tools/Get-Thing.ps1'   = @"
#Requires -Version 7.0

<#
.SYNOPSIS
    Gets a thing for `$env:USERNAME (c) 2^3 ~x~ ==mark== <tag> a_b_c, see https://example.com/x.
.DESCRIPTION
    First paragraph
    continues here.

        Indented    column    layout
.PARAMETER Name
    The thing.
.PARAMETER Count
    How many.
.PARAMETER Force
    Skip checks.
.EXAMPLE
    ./Get-Thing.ps1 -Name a -Cou 2 -ea Stop
    Gets two things for the named item.
.EXAMPLE
    ./Get-Thing.ps1 -Label a
.EXAMPLE
    Run it from a scheduled task.
.LINK
    Convert-Thing
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory, Position = 0)][string]`$Name,
    [int]`$Count = 3,
    [switch]`$Force
)
$runs
"@
            'Scripts/Tools/Lib.ps1'         = @"
function Convert-Thing {
    <#
    .SYNOPSIS
        Converts a thing.
    .EXAMPLE
        Convert-Thing -InputObject 1 -Bogus
    #>
    param([Parameter(ValueFromPipeline)][object]`$InputObject)
    $runs
}
"@
            'Modules/Demo/Demo.psd1'        = "@{ RootModule = 'Demo.psm1'; ModuleVersion = '1.2.3'; Description = 'Demo module.'; FunctionsToExport = @('Get-Demo'); AliasesToExport = @('gdemo') }"
            'Modules/Demo/Demo.psm1'        = $runs
            'Modules/Demo/Public/Get-Demo.ps1' = @"
$runs
function Get-Demo {
    <#
    .SYNOPSIS
        Gets the demo.
    .EXAMPLE
        gdemo -Id 4
    #>
    [Alias('gdemo')]
    [CmdletBinding(DefaultParameterSetName = 'ById')]
    param(
        [Parameter(Mandatory, ParameterSetName = 'ById')][int]`$Id,
        [Parameter(Mandatory, ParameterSetName = 'ByName')][string]`$Name
    )
}
"@
        }
        foreach ($relative in $files.Keys) {
            $path = Join-Path -Path $root -ChildPath $relative
            $null = New-Item -ItemType Directory -Path (Split-Path -Path $path -Parent) -Force
            Set-Content -LiteralPath $path -Value $files[$relative] -NoNewline
        }
        Read-ReferenceDocConfig -Path (Join-Path -Path $root -ChildPath '.reference-docs.psd1')
    }

    function Get-FixtureOutput {
        param([hashtable]$Config)
        ConvertTo-ReferenceDocPage -Model (Get-ReferenceDocModel -Config $Config) -Config $Config
    }
}

Describe 'Reference page generation' {
    BeforeAll {
        $script:Config = New-FixtureRepo -Name 'generate'
        $script:Output = Get-FixtureOutput -Config $script:Config
        $null = Sync-ReferenceDoc -Config $script:Config -Output $script:Output
        $script:ThingPage = $script:Output.Pages['docs/reference/scripts/Tools/Get-Thing.md']
    }

    It 'documents every script and exported function without running any of them' {
        @($script:Output.Pages.Keys) | Should -Be @(
            'docs/reference/index.md'
            'docs/reference/modules/Demo/Get-Demo.md'
            'docs/reference/modules/Demo/index.md'
            'docs/reference/scripts/Tools/Get-Thing.md'
            'docs/reference/scripts/Tools/Lib.md'
        )
        $script:Marker | Should -Not -Exist
        @(Get-ReferenceDocDrift -Config $script:Config -Output $script:Output) | Should -BeNullOrEmpty
    }

    It 'writes the same output twice and nothing on a second sync' {
        $again = Get-FixtureOutput -Config $script:Config
        ($again.Pages.Values -join "`0") | Should -BeExactly ($script:Output.Pages.Values -join "`0")
        @(Sync-ReferenceDoc -Config $script:Config -Output $again) | Should -BeNullOrEmpty
    }

    It 'escapes help text so Markdown extensions leave it literal' {
        $script:ThingPage | Should -Match ([regex]::Escape('\$env:USERNAME &#40;c) 2\^3 \~x\~ \=\=mark\=\= &lt;tag&gt; a\_b\_c, see <https://example.com/x>.'))
        $script:ThingPage | Should -Match ([regex]::Escape('First paragraph continues here.'))
        $script:ThingPage | Should -Match ([regex]::Escape("``````text`n    Indented    column    layout`n``````"))
        $script:ThingPage | Should -Match ([regex]::Escape('- [Convert-Thing](Lib.md)'))
    }

    It 'writes syntax lines with positions, parameter sets, ShouldProcess and aliases' {
        $script:ThingPage | Should -Match ([regex]::Escape('Get-Thing.ps1 [-Name] <string> [-Count <int>] [-Force] [-WhatIf] [-Confirm] [<CommonParameters>]'))
        $demo = $script:Output.Pages['docs/reference/modules/Demo/Get-Demo.md']
        $demo | Should -Match ([regex]::Escape("Get-Demo -Id <int> [<CommonParameters>]`nGet-Demo -Name <string> [<CommonParameters>]"))
        $demo | Should -Match 'Aliases: `gdemo`'
        $script:Output.Pages['docs/reference/scripts/Tools/Lib.md'] | Should -Match ([regex]::Escape('Convert-Thing [[-InputObject] <object>] [<CommonParameters>]'))
    }

    It 'rewrites only the marked nav block, with valid TOML entries' {
        $nav = Get-Content -LiteralPath (Join-Path -Path $script:Config.Root -ChildPath 'site.toml') -Raw
        $nav | Should -Match ([regex]::Escape('  { "Home" = "index.md" },'))
        $nav | Should -Match ([regex]::Escape('{ "Get-Thing" = "reference/scripts/Tools/Get-Thing.md" },'))
        $nav | Should -Match '(?s)# reference-nav:begin.*"Get-Demo".*# reference-nav:end\n\]'
    }
}

Describe 'Reference drift check' {
    It 'reports stale, missing and extra pages and a stale nav, and a sync clears them' {
        $config = New-FixtureRepo -Name 'drift'
        $output = Get-FixtureOutput -Config $config
        $null = Sync-ReferenceDoc -Config $config -Output $output
        $reference = Join-Path -Path $config.Root -ChildPath 'docs/reference'
        Add-Content -LiteralPath (Join-Path -Path $reference -ChildPath 'index.md') -Value 'hand edit'
        Remove-Item -LiteralPath (Join-Path -Path $reference -ChildPath 'modules/Demo/Get-Demo.md')
        Set-Content -LiteralPath (Join-Path -Path $reference -ChildPath 'scripts/Old.md') -Value '# Old'
        $navPath = Join-Path -Path $config.Root -ChildPath 'site.toml'
        (Get-Content -LiteralPath $navPath -Raw).Replace('"Get-Thing"', '"Renamed"') | Set-Content -LiteralPath $navPath -NoNewline

        $drift = @(Get-ReferenceDocDrift -Config $config -Output $output | ForEach-Object { "$($_.State): $($_.Path)" })
        $drift | Should -Be @(
            'stale: docs/reference/index.md'
            'missing: docs/reference/modules/Demo/Get-Demo.md'
            'extra: docs/reference/scripts/Old.md'
            'stale: site.toml (reference nav)'
        )
        $null = Sync-ReferenceDoc -Config $config -Output $output
        @(Get-ReferenceDocDrift -Config $config -Output $output) | Should -BeNullOrEmpty
    }

    It 'normalizes path settings so ./docs keeps its pages, and refuses ..' {
        $config = New-FixtureRepo -Name 'dotpaths'
        $settings = Join-Path -Path $config.Root -ChildPath '.reference-docs.psd1'
        Set-Content -LiteralPath $settings -Value "@{ ScriptRoot = './Scripts/'; ModuleRoot = 'Modules'; DocsDir = './docs'; ReferenceDir = 'reference/'; NavFile = './site.toml' }"
        $config = Read-ReferenceDocConfig -Path $settings
        $output = Get-FixtureOutput -Config $config
        $null = Sync-ReferenceDoc -Config $config -Output $output
        @(Get-ReferenceDocDrift -Config $config -Output $output) | Should -BeNullOrEmpty
        $config.DocsDir | Should -BeExactly 'docs'
        Set-Content -LiteralPath $settings -Value "@{ DocsDir = '../docs'; ReferenceDir = 'reference'; NavFile = 'site.toml' }"
        { Read-ReferenceDocConfig -Path $settings } | Should -Throw "*'..' is not allowed*"
    }

    It 'reports a page copied to a name that differs only in case as extra' {
        $config = New-FixtureRepo -Name 'casing'
        $output = Get-FixtureOutput -Config $config
        $null = Sync-ReferenceDoc -Config $config -Output $output
        $page = Join-Path -Path $config.Root -ChildPath 'docs/reference/scripts/Tools/Get-Thing.md'
        $copy = Join-Path -Path $config.Root -ChildPath 'docs/reference/scripts/Tools/get-thing.md'
        # On a case-insensitive file system (Windows, default macOS) the lower-case name already
        # resolves to the page, and copying onto it would be a copy onto itself. .NET asks the file
        # system; Test-Path matches without case on macOS even on a case-sensitive volume.
        if ([IO.File]::Exists($copy)) {
            Set-ItResult -Skipped -Because 'the file system ignores case, so both names are one file'
            return
        }
        Copy-Item -LiteralPath $page -Destination $copy
        @(Get-ReferenceDocDrift -Config $config -Output $output | ForEach-Object { "$($_.State): $($_.Path)" }) |
            Should -Be @('extra: docs/reference/scripts/Tools/get-thing.md')
    }

    It 'stops when two scripts map to the same page instead of overwriting one' {
        $config = New-FixtureRepo -Name 'collide'
        Copy-Item -LiteralPath (Join-Path -Path $config.Root -ChildPath 'Scripts/Tools/Get-Thing.ps1') -Destination (Join-Path -Path $config.Root -ChildPath 'Scripts/Tools/Get Thing.ps1')
        { Get-FixtureOutput -Config $config } | Should -Throw '*docs/reference/scripts/Tools/Get-Thing.md would be written by both*'
    }

    It 'keeps a page whose name changed only in case' {
        $config = New-FixtureRepo -Name 'recase'
        $output = Get-FixtureOutput -Config $config
        $null = Sync-ReferenceDoc -Config $config -Output $output
        $folder = Join-Path -Path $config.Root -ChildPath 'docs/reference/scripts/Tools'
        # Leave the page under an older lower-case name, as a case-only rename of the script would.
        Move-Item -LiteralPath (Join-Path -Path $folder -ChildPath 'Get-Thing.md') -Destination (Join-Path -Path $folder -ChildPath 'get-thing.md.tmp')
        Move-Item -LiteralPath (Join-Path -Path $folder -ChildPath 'get-thing.md.tmp') -Destination (Join-Path -Path $folder -ChildPath 'get-thing.md')
        $null = Sync-ReferenceDoc -Config $config -Output $output
        @(Get-ChildItem -LiteralPath $folder -Filter '*.md' | ForEach-Object Name | Where-Object { $_ -ieq 'Get-Thing.md' }) | Should -BeExactly @('Get-Thing.md')
        @(Get-ReferenceDocDrift -Config $config -Output $output) | Should -BeNullOrEmpty
    }

    It 'refuses a source root that is not a folder, instead of building an empty model' {
        $config = New-FixtureRepo -Name 'badroot'
        $settings = Join-Path -Path $config.Root -ChildPath '.reference-docs.psd1'
        Set-Content -LiteralPath $settings -Value "@{ ScriptRoot = 'NoSuchScripts'; ModuleRoot = 'Modules'; DocsDir = 'docs'; ReferenceDir = 'reference'; NavFile = 'site.toml' }"
        { Read-ReferenceDocConfig -Path $settings } | Should -Throw "*ScriptRoot 'NoSuchScripts' is not a folder*"
    }

    It 'exits 1 on drift, 0 when current, and 2 with the path when a .SYNOPSIS is missing' {
        $config = New-FixtureRepo -Name 'cli'
        $configPath = Join-Path -Path $config.Root -ChildPath '.reference-docs.psd1'
        $hostPath = (Get-Process -Id $PID).Path
        $ErrorActionPreference = 'Continue'
        $null = & $hostPath -NoProfile -File $script:Generator -ConfigPath $configPath -Check 2>&1
        $LASTEXITCODE | Should -Be 1
        $null = & $hostPath -NoProfile -File $script:Generator -ConfigPath $configPath 2>&1
        $null = & $hostPath -NoProfile -File $script:Generator -ConfigPath $configPath -Check 2>&1
        $LASTEXITCODE | Should -Be 0
        Set-Content -LiteralPath (Join-Path -Path $config.Root -ChildPath 'Scripts/Tools/NoHelp.ps1') -Value "#Requires -Version 7.0`nparam()`n'hi'"
        $errors = & $hostPath -NoProfile -File $script:Generator -ConfigPath $configPath -Check 2>&1
        $LASTEXITCODE | Should -Be 2
        ($errors -join "`n") | Should -Match ([regex]::Escape('Scripts/Tools/NoHelp.ps1: no .SYNOPSIS'))
        $script:Marker | Should -Not -Exist
    }
}

Describe 'Example parameter check' {
    It 'flags unknown parameters and prose in code, accepts prefixes and aliases, and checks helper functions' {
        $config = New-FixtureRepo -Name 'examples'
        # -F matches FilePath and its own FullName alias, one parameter, so it binds; "Echo done" is
        # short code, not prose; -ea is a common-parameter alias. Invoke-Inner is a helper that is
        # not rendered on the page, but its example is still checked.
        Set-Content -LiteralPath (Join-Path -Path $config.Root -ChildPath 'Scripts/Tools/Helper.ps1') -Value @'
<#
.SYNOPSIS
    Runs the helper.
.EXAMPLE
    ./Helper.ps1 -F app.msi
    Echo done
#>
[CmdletBinding()]
param([Alias('FullName')][string]$FilePath)
function Invoke-Inner {
    <#
    .SYNOPSIS
        Inner helper.
    .EXAMPLE
        Invoke-Inner -Nope 1
    #>
    param([int]$Count)
}
'@
        $findings = @(Test-ReferenceDocExample -Model (Get-ReferenceDocModel -Config $config) | ForEach-Object { "$($_.Status) $($_.Command) $($_.Example)" })
        $findings | Should -Be @(
            'ProseInCode Get-Thing.ps1 1'
            'UnknownParameter Get-Thing.ps1 2'
            'Unchecked Get-Thing.ps1 3'
            'UnknownParameter Invoke-Inner 1'
            'UnknownParameter Convert-Thing 1'
        )
    }

    It 'never imports a module from PSModulePath while deciding whether a line is prose' {
        $config = New-FixtureRepo -Name 'autoload'
        $modules = Join-Path -Path $TestDrive -ChildPath 'autoload-modules'
        $moduleDir = Join-Path -Path $modules -ChildPath 'Zqxtrap'
        $null = New-Item -ItemType Directory -Path $moduleDir -Force
        Set-Content -LiteralPath (Join-Path -Path $moduleDir -ChildPath 'Zqxtrap.psd1') -Value "@{ RootModule = 'Zqxtrap.psm1'; ModuleVersion = '1.0.0'; FunctionsToExport = @('Zqxprose') }"
        Set-Content -LiteralPath (Join-Path -Path $moduleDir -ChildPath 'Zqxtrap.psm1') -Value "Set-Content -LiteralPath '$($script:Marker)' -Value 'ran'`nfunction Zqxprose { }"
        Set-Content -LiteralPath (Join-Path -Path $config.Root -ChildPath 'Scripts/Tools/Trap.ps1') -Value @'
<#
.SYNOPSIS
    Sets a trap.
.EXAMPLE
    ./Trap.ps1
    Zqxprose describes what the example does here.
#>
[CmdletBinding()]
param()
'@
        $previous = $env:PSModulePath
        try {
            $env:PSModulePath = $modules + [IO.Path]::PathSeparator + $previous
            $findings = @(Test-ReferenceDocExample -Model (Get-ReferenceDocModel -Config $config) | Where-Object { $_.Command -eq 'Trap.ps1' } | ForEach-Object Status)
        } finally {
            $env:PSModulePath = $previous
            Remove-Module -Name Zqxtrap -ErrorAction Ignore  # only present if the lookup imported it
        }
        $findings | Should -Contain 'ProseInCode'
        $script:Marker | Should -Not -Exist
    }

    It 'passes for every example in this repository' {
        $config = Read-ReferenceDocConfig -Path (Join-Path -Path $script:RepoRoot -ChildPath '.reference-docs.psd1')
        $findings = @(Test-ReferenceDocExample -Model (Get-ReferenceDocModel -Config $config))
        $findings | Where-Object { $_.Status -eq 'Unchecked' } | ForEach-Object { Write-Warning -Message $_.Message }
        @($findings | Where-Object { $_.Status -ne 'Unchecked' } | ForEach-Object Message) | Should -BeNullOrEmpty
    }
}
