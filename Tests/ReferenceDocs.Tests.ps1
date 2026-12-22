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
            'Scripts/Tools/HeaderLib.ps1'   = @"
#Requires -Version 7.0

<#
.SYNOPSIS
    A function library with the standard header.
#>
[CmdletBinding()]
param ()

Set-StrictMode -Version 3.0

function Get-HeaderThing {
    <#
    .SYNOPSIS
        Gets a header thing.
    #>
    param()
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
            'docs/reference/scripts/Tools/HeaderLib.md'
            'docs/reference/scripts/Tools/Lib.md'
        )
        $script:Marker | Should -Not -Exist
        @(Get-ReferenceDocDrift -Config $script:Config -Output $script:Output) | Should -BeNullOrEmpty
    }

    It 'does not treat a header-only file with no functions as a function library' {
        $result = InModuleScope ReferenceDocs {
            $tokens = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseInput("#Requires -Version 7.0`n[CmdletBinding()]`nparam()`nSet-StrictMode -Version 3.0`n", [ref]$tokens, [ref]$null)
            Test-IsFunctionLibrary -Ast $ast -Tokens $tokens
        }
        $result | Should -BeFalse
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
        $script:Output.Pages['docs/reference/scripts/Tools/HeaderLib.md'] | Should -Match '(?m)^## Function Get-HeaderThing$'
        $script:Output.Pages['docs/reference/scripts/Tools/HeaderLib.md'] | Should -Match '(?m)^Get-HeaderThing$'
    }

    It 'rewrites only the marked nav block, with valid TOML entries' {
        $nav = Get-Content -LiteralPath (Join-Path -Path $script:Config.Root -ChildPath 'site.toml') -Raw
        $nav | Should -Match ([regex]::Escape('  { "Home" = "index.md" },'))
        $nav | Should -Match ([regex]::Escape('{ "Get-Thing" = "reference/scripts/Tools/Get-Thing.md" },'))
        $nav | Should -Match '(?s)# reference-nav:begin.*"Get-Demo".*# reference-nav:end\n\]'
    }
}

Describe 'Default parameter set syntax' {
    BeforeAll {
        function New-SyntaxFixture {
            param([string]$Name, [string]$Body)
            $config = New-FixtureRepo -Name $Name
            $path = Join-Path -Path $config.Root -ChildPath 'Scripts/Tools/Get-Syntax.ps1'
            Set-Content -LiteralPath $path -Value ("#Requires -Version 7.0`n`n<#`n.SYNOPSIS`n    Shows parameter sets.`n#>`n" + $Body)
            $config
        }
        function Get-SyntaxPage {
            param([hashtable]$Config)
            (Get-FixtureOutput -Config $Config).Pages['docs/reference/scripts/Tools/Get-Syntax.md']
        }
        function Get-SyntaxFence {
            param([string]$Page)
            [regex]::Match($Page, '(?s)## Syntax\n\n(```powershell\n.*?\n```)').Groups[1].Value
        }
    }

    It 'prints a declared default set first when no parameter names it' {
        $config = New-SyntaxFixture -Name 'default-no-params' -Body @'
[CmdletBinding(DefaultParameterSetName = 'Local')]
param(
    [Parameter(Mandatory, ParameterSetName = 'Alpha')]
    [string]$Alpha,

    [Parameter(Mandatory, ParameterSetName = 'Beta')]
    [string]$Beta
)
'@
        $page = Get-SyntaxPage -Config $config
        $expected = @(
            '```powershell'
            'Get-Syntax.ps1 [<CommonParameters>]'
            'Get-Syntax.ps1 -Alpha <string> [<CommonParameters>]'
            'Get-Syntax.ps1 -Beta <string> [<CommonParameters>]'
            '```'
        ) -join "`n"
        Get-SyntaxFence -Page $page | Should -BeExactly $expected
        $page | Should -Match ([regex]::Escape('- Parameter sets: Alpha'))
        $page | Should -Not -Match ([regex]::Escape('- Parameter sets: Local'))
    }

    It 'prints a declared default set that has parameters before the other sets' {
        $config = New-SyntaxFixture -Name 'default-with-params' -Body @'
[CmdletBinding(DefaultParameterSetName = 'Primary')]
param(
    [Parameter(Mandatory, ParameterSetName = 'Primary')]
    [string]$Name,

    [Parameter(Mandatory, ParameterSetName = 'Alpha')]
    [string]$Code
)
'@
        $page = Get-SyntaxPage -Config $config
        $expected = @(
            '```powershell'
            'Get-Syntax.ps1 -Name <string> [<CommonParameters>]'
            'Get-Syntax.ps1 -Code <string> [<CommonParameters>]'
            '```'
        ) -join "`n"
        Get-SyntaxFence -Page $page | Should -BeExactly $expected
    }

    It 'keeps one syntax line when there is no declared default' {
        $config = New-SyntaxFixture -Name 'no-default' -Body @'
[CmdletBinding()]
param(
    [Parameter(Mandatory, ParameterSetName = 'Alpha')]
    [string]$Name
)
'@
        $page = Get-SyntaxPage -Config $config
        $expected = @(
            '```powershell'
            'Get-Syntax.ps1 -Name <string> [<CommonParameters>]'
            '```'
        ) -join "`n"
        Get-SyntaxFence -Page $page | Should -BeExactly $expected
    }

    It 'treats set names that differ only in case as separate sets, as PowerShell does' {
        $config = New-SyntaxFixture -Name 'default-case' -Body @'
[CmdletBinding(DefaultParameterSetName = 'ById')]
param(
    [Parameter(Mandatory, ParameterSetName = 'byid')]
    [int]$Id,

    [Parameter(Mandatory, ParameterSetName = 'BYID')]
    [string]$Name
)
'@
        $page = Get-SyntaxPage -Config $config
        $expected = @(
            '```powershell'
            'Get-Syntax.ps1 [<CommonParameters>]'
            'Get-Syntax.ps1 -Name <string> [<CommonParameters>]'
            'Get-Syntax.ps1 -Id <int> [<CommonParameters>]'
            '```'
        ) -join "`n"
        Get-SyntaxFence -Page $page | Should -BeExactly $expected
    }

    It 'prints one line when the default is the only set' {
        $config = New-SyntaxFixture -Name 'default-only' -Body @'
[CmdletBinding(DefaultParameterSetName = 'Local')]
param(
    [string]$Name
)
'@
        $expected = @(
            '```powershell'
            'Get-Syntax.ps1 [[-Name] <string>] [<CommonParameters>]'
            '```'
        ) -join "`n"
        Get-SyntaxFence -Page (Get-SyntaxPage -Config $config) | Should -BeExactly $expected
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
        $intermediate = Join-Path -Path $folder -ChildPath ([IO.Path]::GetRandomFileName())
        Move-Item -LiteralPath (Join-Path -Path $folder -ChildPath 'Get-Thing.md') -Destination $intermediate
        Move-Item -LiteralPath $intermediate -Destination (Join-Path -Path $folder -ChildPath 'get-thing.md')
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

Describe 'Help link check and fix' {
    BeforeAll {
        $script:Site = 'https://example.test/docs/'
        function New-LinkFixture {
            param([string]$Name)
            $root = Join-Path -Path $TestDrive -ChildPath $Name
            $help = { param($Extra) "<#`n.SYNOPSIS`n    Does it.`n$Extra#>`n" }
            $files = @{
                '.reference-docs.psd1'                = "@{ ScriptRoot = 'Scripts'; ModuleRoot = 'Modules'; DocsDir = 'docs'; ReferenceDir = 'reference'; NavFile = 'site.toml'; SiteUrl = '$($script:Site)' }"
                'site.toml'                           = "nav = [`n  # reference-nav:begin`n  # reference-nav:end`n]`n"
                'Scripts/Tools/None.ps1'              = (& $help '') + "param()`n"
                'Scripts/Tools/Wrong.ps1'             = (& $help ".LINK`n    https://other.test/page`n") + "param()`n"
                'Scripts/Tools/Stale.ps1'             = (& $help ".LINK`n    $($script:Site)reference/scripts/Tools/OldName/`n.LINK`n    Get-Other`n") + "param()`n"
                'Scripts/Tools/Later.ps1'             = (& $help ".LINK`n    Get-Other`n.LINK`n    $($script:Site)reference/scripts/Tools/Later/`n") + "param()`n"
                'Scripts/Tools/Good.ps1'              = (& $help ".LINK`n    $($script:Site)reference/scripts/Tools/Good/`n.LINK`n    Get-Other`n") + "param()`n"
                'Scripts/Tools/Lib.ps1'               = "function Get-One {`n    <#`n    .SYNOPSIS`n        One.`n    #>`n    param()`n}`nfunction Get-Two {`n    <#`n    .SYNOPSIS`n        Two.`n    .LINK`n        Get-One`n    #>`n    param()`n}`n"
                'Modules/Demo/Demo.psd1'              = "@{ RootModule = 'Demo.psm1'; ModuleVersion = '1.0.0'; FunctionsToExport = @('Get-Demo') }"
                'Modules/Demo/Demo.psm1'              = ''
                'Modules/Demo/Public/Get-Demo.ps1'    = "function Get-Demo {`n    <#`n    .SYNOPSIS`n        Demo.`n    .LINK`n        Get-One`n    #>`n    param()`n}`n"
            }
            foreach ($relative in $files.Keys) {
                $path = Join-Path -Path $root -ChildPath $relative
                $null = New-Item -ItemType Directory -Path (Split-Path -Path $path -Parent) -Force
                [IO.File]::WriteAllText($path, $files[$relative], [Text.UTF8Encoding]::new($false))
            }
            Read-ReferenceDocConfig -Path (Join-Path -Path $root -ChildPath '.reference-docs.psd1')
        }
        function Get-LinkFinding {
            param([hashtable]$Config)
            @(Get-ReferenceDocLinkFinding -Model (Get-ReferenceDocModel -Config $Config) -Config $Config | ForEach-Object { "$($_.Name)" })
        }
    }

    It 'builds each page URL from SiteUrl, the reference folder and the page path' {
        $config = New-LinkFixture -Name 'url'
        Get-ReferenceDocUrl -Config $config -Page 'scripts/Tools/None.md' | Should -BeExactly 'https://example.test/docs/reference/scripts/Tools/None/'
        Get-ReferenceDocUrl -Config $config -Page 'modules/Demo/Get-Demo.md' | Should -BeExactly 'https://example.test/docs/reference/modules/Demo/Get-Demo/'
    }

    It 'fails the check for a missing, wrong, stale or later link, and for every function of a library' {
        $config = New-LinkFixture -Name 'findings'
        Get-LinkFinding -Config $config | Should -Be @('Later', 'Get-One', 'Get-Two', 'None', 'Stale', 'Wrong', 'Get-Demo')
    }

    It 'passes without SiteUrl, so the check is off for a repository that sets none' {
        $config = New-FixtureRepo -Name 'nosite'
        @(Get-ReferenceDocLinkFinding -Model (Get-ReferenceDocModel -Config $config) -Config $config) | Should -BeNullOrEmpty
    }

    It 'fixes them, keeps the other .LINK entries after the page URL, and a second run changes nothing' {
        $config = New-LinkFixture -Name 'fix'
        $model = Get-ReferenceDocModel -Config $config
        @(Repair-ReferenceDocLink -Model $model -Config $config).Count | Should -Be 6
        Get-LinkFinding -Config $config | Should -BeNullOrEmpty
        $tools = Join-Path -Path $config.Root -ChildPath 'Scripts/Tools'
        $stale = [IO.File]::ReadAllText((Join-Path -Path $tools -ChildPath 'Stale.ps1'))
        $stale | Should -Match ([regex]::Escape(".LINK`n    https://example.test/docs/reference/scripts/Tools/Stale/`n.LINK`n    Get-Other`n"))
        $stale | Should -Not -Match 'OldName'
        [IO.File]::ReadAllText((Join-Path -Path $tools -ChildPath 'Wrong.ps1')) |
            Should -Match ([regex]::Escape(".LINK`n    https://example.test/docs/reference/scripts/Tools/Wrong/`n.LINK`n    https://other.test/page`n"))
        $later = [IO.File]::ReadAllText((Join-Path -Path $tools -ChildPath 'Later.ps1'))
        ([regex]::Matches($later, 'Tools/Later/')).Count | Should -Be 1
        $later | Should -Match ([regex]::Escape(".LINK`n    https://example.test/docs/reference/scripts/Tools/Later/`n.LINK`n    Get-Other`n"))
        $lib = [IO.File]::ReadAllText((Join-Path -Path $tools -ChildPath 'Lib.ps1'))
        ([regex]::Matches($lib, [regex]::Escape('https://example.test/docs/reference/scripts/Tools/Lib/'))).Count | Should -Be 2
        $lib | Should -Match ([regex]::Escape("    .LINK`n        https://example.test/docs/reference/scripts/Tools/Lib/`n    .LINK`n        Get-One`n"))
        $before = @(Get-ChildItem -LiteralPath $config.Root -Recurse -File -Filter '*.ps1' | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName).Hash })
        @(Repair-ReferenceDocLink -Model (Get-ReferenceDocModel -Config $config) -Config $config) | Should -BeNullOrEmpty
        @(Get-ChildItem -LiteralPath $config.Root -Recurse -File -Filter '*.ps1' | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName).Hash }) | Should -Be $before
    }

    It 'drops an empty .LINK before .NOTES without moving the note text into the new link' {
        $config = New-LinkFixture -Name 'emptylink'
        $path = Join-Path -Path $config.Root -ChildPath 'Scripts/Tools/None.ps1'
        [IO.File]::WriteAllText($path, "<#`n.SYNOPSIS`n    Does it.`n.LINK`n`n`n`n.NOTES`n    Keep this note.`n#>`nparam()`n", [Text.UTF8Encoding]::new($false))
        $null = Repair-ReferenceDocLink -Model (Get-ReferenceDocModel -Config $config) -Config $config
        $text = [IO.File]::ReadAllText($path)
        $text | Should -Match ([regex]::Escape(".NOTES`n    Keep this note.`n"))
        $text | Should -Match ([regex]::Escape(".LINK`n    https://example.test/docs/reference/scripts/Tools/None/`n#>"))
        Get-LinkFinding -Config $config | Should -Not -Contain 'None'
    }

    It 'keeps a UTF-8 BOM and CRLF line endings' {
        $config = New-LinkFixture -Name 'bytes'
        $path = Join-Path -Path $config.Root -ChildPath 'Scripts/Tools/None.ps1'
        $crlf = [IO.File]::ReadAllText($path).Replace("`n", "`r`n")
        [IO.File]::WriteAllBytes($path, [byte[]](0xEF, 0xBB, 0xBF) + [Text.UTF8Encoding]::new($false).GetBytes($crlf))
        $null = Repair-ReferenceDocLink -Model (Get-ReferenceDocModel -Config $config) -Config $config
        $bytes = [IO.File]::ReadAllBytes($path)
        $bytes[0..2] | Should -Be @(0xEF, 0xBB, 0xBF)
        $text = [Text.UTF8Encoding]::new($false).GetString($bytes, 3, $bytes.Length - 3)
        $text | Should -Match ([regex]::Escape(".LINK`r`n    https://example.test/docs/reference/scripts/Tools/None/`r`n#>"))
        $text -replace "`r`n", '' | Should -Not -Match "`n"
    }

    It 'does not change files under -WhatIf' {
        $config = New-LinkFixture -Name 'whatif'
        $path = Join-Path -Path $config.Root -ChildPath 'Scripts/Tools/None.ps1'
        $before = [IO.File]::ReadAllText($path)
        $null = Repair-ReferenceDocLink -Model (Get-ReferenceDocModel -Config $config) -Config $config -WhatIf *> $null
        [IO.File]::ReadAllText($path) | Should -BeExactly $before
    }

    It 'makes the generator -Check exit 1 until -FixLinks is run, and -Check with -FixLinks is refused' {
        $config = New-LinkFixture -Name 'cli-links'
        $configPath = Join-Path -Path $config.Root -ChildPath '.reference-docs.psd1'
        $hostPath = (Get-Process -Id $PID).Path
        $ErrorActionPreference = 'Continue'
        $null = & $hostPath -NoProfile -File $script:Generator -ConfigPath $configPath 2>&1
        $output = & $hostPath -NoProfile -File $script:Generator -ConfigPath $configPath -Check 2>&1
        $LASTEXITCODE | Should -Be 1
        ($output -join "`n") | Should -Match ([regex]::Escape("link: Scripts/Tools/None.ps1: None first .LINK is '', expected 'https://example.test/docs/reference/scripts/Tools/None/'"))
        $null = & $hostPath -NoProfile -File $script:Generator -ConfigPath $configPath -Check -FixLinks 2>&1
        $LASTEXITCODE | Should -Be 2
        $null = & $hostPath -NoProfile -File $script:Generator -ConfigPath $configPath -FixLinks 2>&1
        $LASTEXITCODE | Should -Be 0
        $null = & $hostPath -NoProfile -File $script:Generator -ConfigPath $configPath -Check 2>&1
        $LASTEXITCODE | Should -Be 0
    }

    It 'is satisfied by every documented command in this repository' {
        $config = Read-ReferenceDocConfig -Path (Join-Path -Path $script:RepoRoot -ChildPath '.reference-docs.psd1')
        @(Get-ReferenceDocLinkFinding -Model (Get-ReferenceDocModel -Config $config) -Config $config | ForEach-Object { "$($_.Path): $($_.Name)" }) | Should -BeNullOrEmpty
    }
}

Describe 'Reference overview table order and markers' {
    BeforeAll {
        function New-OverviewFixture {
            # Scripts in two categories and two modules, with names chosen so a global name sort
            # would put Beta/Get-Apple before Alpha/Get-Zebra, and a command-first module sort
            # would put Xyz/Get-Abc before Abc/Get-Zed. Category-then-name (and module-then-name)
            # ordering keeps each of those later, so the assertions distinguish the two orders.
            $root = Join-Path -Path $TestDrive -ChildPath 'overview'
            $script = @'
#Requires -Version 7.0

<#
.SYNOPSIS
    Does it.
#>
param()
'@
            $files = @{
                '.reference-docs.psd1'           = "@{ ScriptRoot = 'Scripts'; ModuleRoot = 'Modules'; DocsDir = 'docs'; ReferenceDir = 'reference'; NavFile = 'site.toml' }"
                'site.toml'                      = "nav = [`n  # reference-nav:begin`n  # reference-nav:end`n]`n"
                'Scripts/Alpha/Get-Zebra.ps1'    = $script
                'Scripts/Alpha/Get-Apple.ps1'    = $script
                'Scripts/Beta/Get-Apple.ps1'     = $script
                'Modules/Abc/Abc.psd1'           = "@{ RootModule = 'Abc.psm1'; ModuleVersion = '1.0.0'; Description = 'Abc.'; FunctionsToExport = @('Get-Zed', 'Get-Abc') }"
                'Modules/Abc/Abc.psm1'           = ''
                'Modules/Abc/Public/Get-Zed.ps1' = @'
function Get-Zed {
    <#
    .SYNOPSIS
        Zed.
    #>
    param()
}
'@
                'Modules/Abc/Public/Get-Abc.ps1' = @'
function Get-Abc {
    <#
    .SYNOPSIS
        Abc.
    #>
    param()
}
'@
                'Modules/Xyz/Xyz.psd1'           = "@{ RootModule = 'Xyz.psm1'; ModuleVersion = '1.0.0'; Description = 'Xyz.'; FunctionsToExport = @('Get-Abc') }"
                'Modules/Xyz/Xyz.psm1'           = ''
                'Modules/Xyz/Public/Get-Abc.ps1' = @'
function Get-Abc {
    <#
    .SYNOPSIS
        Abc.
    #>
    param()
}
'@
            }
            foreach ($relative in $files.Keys) {
                $path = Join-Path -Path $root -ChildPath $relative
                $null = New-Item -ItemType Directory -Path (Split-Path -Path $path -Parent) -Force
                Set-Content -LiteralPath $path -Value $files[$relative] -NoNewline
            }
            Read-ReferenceDocConfig -Path (Join-Path -Path $root -ChildPath '.reference-docs.psd1')
        }
    }

    It 'orders scripts category-then-name and marks the Category filter column' {
        $index = (Get-FixtureOutput -Config (New-OverviewFixture)).Pages['docs/reference/index.md']
        $index | Should -Match ([regex]::Escape('| Script | Category {: data-filter-column="Category" } | Synopsis |'))
        $pages = [regex]::Matches($index, '\[[^\]]+\]\((scripts/[^)]+\.md)\)') | ForEach-Object { $_.Groups[1].Value }
        $pages | Should -Be @('scripts/Alpha/Get-Apple.md', 'scripts/Alpha/Get-Zebra.md', 'scripts/Beta/Get-Apple.md')
    }

    It 'orders module commands module-then-name and marks only the Module filter column' {
        $output = Get-FixtureOutput -Config (New-OverviewFixture)
        $index = $output.Pages['docs/reference/index.md']
        $index | Should -Match ([regex]::Escape('| Command | Module {: data-filter-column="Module" } | Synopsis |'))
        $pages = @([regex]::Matches($index, '\[[^\]]+\]\((modules/[^)]+\.md)\)') | ForEach-Object { $_.Groups[1].Value } |
                Where-Object { $_ -notmatch '/index\.md$' })
        $pages | Should -Be @('modules/Abc/Get-Abc.md', 'modules/Abc/Get-Zed.md', 'modules/Xyz/Get-Abc.md')
        # A module's own Commands table stays plain: it carries no filter-column marker.
        $output.Pages['docs/reference/modules/Abc/index.md'] | Should -Not -Match 'data-filter-column'
    }
}
