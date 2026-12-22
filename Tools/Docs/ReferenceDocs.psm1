using namespace System.Collections.Generic
using namespace System.Management.Automation.Language

# Reference page generator for the documentation site (issue #293). Help is read from the parsed
# source with Parser::ParseFile and GetHelpContent(): no scanned file is imported, dot-sourced or
# run. Every repository-specific value comes from the config file (Read-ReferenceDocConfig), so
# another repository can reuse this module unchanged. Build-ReferenceDocs.ps1 is the entry point.

Set-StrictMode -Version 3.0

$script:NavBegin = '# reference-nav:begin'
$script:NavEnd = '# reference-nav:end'
$script:ConfigKeys = @('ScriptRoot', 'ModuleRoot', 'PublicDir', 'DocsDir', 'ReferenceDir', 'NavFile', 'SourceUrl', 'SiteUrl')

function Get-OrdinalSorted {
    # Culture-independent order (case-insensitive, ties broken by case), so every machine writes
    # the same files in the same order.
    param([object[]]$InputObject, [string]$Property)
    $items = [object[]]@($InputObject | Where-Object { $null -ne $_ })
    $keys = [string[]]@($items | ForEach-Object {
            $key = if ($Property) { [string]$_.$Property } else { [string]$_ }
            $key.ToUpperInvariant() + [char]0 + $key
        })
    [Array]::Sort([Array]$keys, [Array]$items, [Collections.IComparer][StringComparer]::Ordinal)
    $items
}

function Get-AttributeName {
    param([AttributeBaseAst]$Attribute)
    $Attribute.TypeName.Name -replace '^.*\.', '' -replace 'Attribute$', ''
}

function Get-NamedArgument {
    # Value of a named attribute argument; $true when written bare, as in [Parameter(Mandatory)].
    param([AttributeAst]$Attribute, [string]$Name)
    foreach ($argument in @($Attribute.NamedArguments | Where-Object { $_.ArgumentName -eq $Name })) {
        if ($argument.ExpressionOmitted) { return $true }
        try { return $argument.Argument.SafeGetValue() } catch { return $argument.Argument.Extent.Text }
    }
    $null
}

function Get-ParameterModel {
    param([ParameterAst[]]$Parameter, [bool]$PositionalBinding)
    $models = @(foreach ($item in @($Parameter | Where-Object { $_ })) {
            $type = 'object'
            $aliases = @()
            $accepted = @()
            $sets = @()
            foreach ($attribute in $item.Attributes) {
                if ($attribute -is [TypeConstraintAst]) {
                    $type = $attribute.TypeName.FullName
                    continue
                }
                switch (Get-AttributeName -Attribute $attribute) {
                    'Parameter' {
                        $pipeline = @()
                        if (Get-NamedArgument -Attribute $attribute -Name 'ValueFromPipeline') { $pipeline += 'ByValue' }
                        if (Get-NamedArgument -Attribute $attribute -Name 'ValueFromPipelineByPropertyName') { $pipeline += 'ByPropertyName' }
                        $set = [string](Get-NamedArgument -Attribute $attribute -Name 'ParameterSetName')
                        $sets += [pscustomobject]@{
                            Set = if ($set -eq '__AllParameterSets') { '' } else { $set }
                            Mandatory = [bool](Get-NamedArgument -Attribute $attribute -Name 'Mandatory')
                            Position = Get-NamedArgument -Attribute $attribute -Name 'Position'
                            Pipeline = $pipeline
                        }
                    }
                    'Alias' { $aliases += @($attribute.PositionalArguments | ForEach-Object { $_.SafeGetValue() }) }
                    'ValidateSet' { $accepted += @($attribute.PositionalArguments | ForEach-Object { $_.SafeGetValue() }) }
                    default { }
                }
            }
            if ($sets.Count -eq 0) { $sets = @([pscustomobject]@{ Set = ''; Mandatory = $false; Position = $null; Pipeline = @() }) }
            [pscustomobject]@{
                Name = $item.Name.VariablePath.UserPath
                Type = $type
                IsSwitch = $type -match '^(System\.Management\.Automation\.)?Switch(Parameter)?$'
                Default = if ($item.DefaultValue) { $item.DefaultValue.Extent.Text -replace '\s+', ' ' } else { $null }
                Aliases = @($aliases | ForEach-Object { [string]$_ })
                Accepted = @($accepted | ForEach-Object { [string]$_ })
                Sets = $sets
            }
        })
    # PowerShell numbers the parameters in declaration order (switches excepted) only when none
    # declares a Position or a ParameterSetName.
    $explicit = @($models | ForEach-Object { $_.Sets } | Where-Object { $null -ne $_.Position -or $_.Set })
    if ($PositionalBinding -and $explicit.Count -eq 0) {
        $position = 0
        foreach ($model in @($models | Where-Object { -not $_.IsSwitch })) { $model.Sets[0].Position = $position++ }
    }
    $models
}

function Get-CommandModel {
    param([string]$Name, [string]$Kind, [Ast]$Ast)
    $block = if ($Ast -is [FunctionDefinitionAst]) { $Ast.Body.ParamBlock } else { $Ast.ParamBlock }
    $parameters = if ($block) { $block.Parameters } elseif ($Ast -is [FunctionDefinitionAst]) { $Ast.Parameters } else { @() }
    $attributes = if ($block) { @($block.Attributes) } else { @() }
    $binding = @($attributes | Where-Object { (Get-AttributeName -Attribute $_) -eq 'CmdletBinding' }) | Select-Object -First 1
    $parameterAttributes = @($parameters | Where-Object { $_ } | ForEach-Object { $_.Attributes } |
            Where-Object { $_ -is [AttributeAst] -and (Get-AttributeName -Attribute $_) -eq 'Parameter' })
    $positional = -not ($binding -and $false -eq (Get-NamedArgument -Attribute $binding -Name 'PositionalBinding'))
    [pscustomobject]@{
        Name = $Name
        Kind = $Kind
        Help = $Ast.GetHelpContent()
        Parameters = @(Get-ParameterModel -Parameter $parameters -PositionalBinding $positional)
        Aliases = @($attributes | Where-Object { (Get-AttributeName -Attribute $_) -eq 'Alias' } |
                ForEach-Object { $_.PositionalArguments | ForEach-Object { [string]$_.SafeGetValue() } })
        Advanced = [bool]$binding -or $parameterAttributes.Count -gt 0
        ShouldProcess = [bool]($binding -and (Get-NamedArgument -Attribute $binding -Name 'SupportsShouldProcess'))
        DefaultSet = if ($binding) { [string](Get-NamedArgument -Attribute $binding -Name 'DefaultParameterSetName') } else { '' }
    }
}

function Test-Synopsis {
    param([object]$Help)
    $Help -and -not [string]::IsNullOrWhiteSpace($Help.Synopsis)
}

function Read-ParsedFile {
    param([string]$Path, [string]$Relative, [List[string]]$Problem, [ref]$Tokens)
    $parsedTokens = $null
    $parseErrors = $null
    $ast = [Parser]::ParseFile($Path, [ref]$parsedTokens, [ref]$parseErrors)
    if ($parseErrors) {
        $Problem.Add("${Relative}: parse error: $($parseErrors[0].Message)")
        return $null
    }
    if ($Tokens) { $Tokens.Value = $parsedTokens }
    $ast
}

function Test-IsFunctionLibrary {
    <#
    .SYNOPSIS
        Returns $true when a script only defines functions, or has the standard header and only functions.
    #>
    param([ScriptBlockAst]$Ast, [object[]]$Tokens)

    if ($Ast.BeginBlock -or $Ast.ProcessBlock -or $Ast.DynamicParamBlock) { return $false }
    $statements = @(if ($Ast.EndBlock) { $Ast.EndBlock.Statements })
    if ($statements.Count -eq 0) { return $false }
    if (@($statements | Where-Object { $_ -is [FunctionDefinitionAst] }).Count -eq 0) { return $false }
    $nonFunctions = @($statements | Where-Object { $_ -isnot [FunctionDefinitionAst] })
    if ($nonFunctions.Count -eq 0) { return -not $Ast.ParamBlock }
    # A header-only library: #Requires -Version 7.0, an empty param() block, top-level
    # Set-StrictMode -Version 3.0, and nothing else but function definitions.
    if ($nonFunctions.Count -ne 1 -or $nonFunctions[0] -isnot [PipelineAst]) { return $false }
    $strict = @($nonFunctions[0].PipelineElements | Where-Object {
            $_ -is [CommandAst] -and $_.GetCommandName() -eq 'Set-StrictMode' -and
            $_.Extent.Text -match '-Version\s+3\.0'
        })
    if ($strict.Count -eq 0) { return $false }
    if (-not $Ast.ParamBlock -or @($Ast.ParamBlock.Parameters).Count -gt 0) { return $false }
    $firstLine = $statements[0].Extent.StartLineNumber
    @($Tokens | Where-Object {
            $_.Kind.ToString() -eq 'Comment' -and $_.Text -match '^#Requires\s+-Version\s+7\.0(\s|$)' -and
            $_.Extent.StartLineNumber -lt $firstLine
        }).Count -gt 0
}

function Get-TopLevelFunction {
    param([ScriptBlockAst]$Ast)
    if (-not $Ast.EndBlock) { return }
    $Ast.EndBlock.Statements | Where-Object { $_ -is [FunctionDefinitionAst] } |
        ForEach-Object { Get-CommandModel -Name $_.Name -Kind 'Function' -Ast $_ }
}

function ConvertTo-PageName {
    # Page file names keep the command name; anything outside [A-Za-z0-9._-] becomes '-', so a
    # page URL is <site_url><ReferenceDir>/<page path without .md>/.
    param([string]$Name)
    $Name -replace '[^A-Za-z0-9._-]', '-'
}

function Read-ReferenceDocConfig {
    <#
    .SYNOPSIS
        Reads the generator settings file; paths in it are relative to the file's folder.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $file = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
    $data = Import-PowerShellDataFile -LiteralPath $file
    $unknown = @($data.Keys | Where-Object { $script:ConfigKeys -notcontains $_ })
    if ($unknown) { throw "${file}: unknown setting(s) $($unknown -join ', ')." }
    foreach ($key in 'DocsDir', 'ReferenceDir', 'NavFile') {
        if (-not $data[$key]) { throw "${file}: $key is required." }
    }
    $config = @{ Root = Split-Path -Path $file -Parent; ScriptRoot = ''; ModuleRoot = ''; PublicDir = 'Public'; SourceUrl = ''; SiteUrl = '' }
    foreach ($key in $data.Keys) {
        if ($key -in 'SourceUrl', 'SiteUrl') { $config[$key] = if ($data[$key]) { ([string]$data[$key]).TrimEnd('/') + '/' } else { '' }; continue }
        # Path settings are normalized (separators, '.' segments) so page keys match the paths
        # read back from disk; '..' is refused because every path must stay under the root.
        $segments = @(([string]$data[$key]) -split '[\\/]' | Where-Object { $_ -and $_ -ne '.' })
        if ($segments -contains '..') { throw "${file}: $key must stay inside the settings file's folder; '..' is not allowed." }
        $config[$key] = $segments -join '/'
    }
    # A mistyped source root would give an empty model, and a sync would then delete every
    # committed page, so a named root must be an existing folder.
    foreach ($key in 'ScriptRoot', 'ModuleRoot') {
        if ($config[$key] -and -not (Test-Path -LiteralPath (Join-Path -Path $config.Root -ChildPath $config[$key]) -PathType Container)) {
            throw "${file}: $key '$($config[$key])' is not a folder under $($config.Root)."
        }
    }
    $config
}

function Get-ReferenceDocModel {
    <#
    .SYNOPSIS
        Parses every script and exported module function the config names, without running any.
    .DESCRIPTION
        Throws one error listing every file that does not parse, has no .SYNOPSIS, or (for a
        module) exports a function its Public folder does not define. Weak help is returned in
        Warnings.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Config)
    $problems = [List[string]]::new()
    $warnings = [List[string]]::new()
    $scripts = [List[object]]::new()
    $modules = [List[object]]::new()
    $scriptRoot = Join-Path -Path $Config.Root -ChildPath $Config.ScriptRoot
    if ($Config.ScriptRoot -and (Test-Path -LiteralPath $scriptRoot)) {
        foreach ($file in Get-ChildItem -LiteralPath $scriptRoot -Recurse -File -Filter '*.ps1') {
            $relative = [IO.Path]::GetRelativePath($Config.Root, $file.FullName) -replace '\\', '/'
            $tokens = $null
            $ast = Read-ParsedFile -Path $file.FullName -Relative $relative -Problem $problems -Tokens ([ref]$tokens)
            if (-not $ast) { continue }
            $category = [IO.Path]::GetRelativePath($scriptRoot, $file.DirectoryName) -replace '\\', '/' -replace '^\.$', ''
            $command = Get-CommandModel -Name $file.Name -Kind 'Script' -Ast $ast
            $fileFunctions = @(Get-TopLevelFunction -Ast $ast)
            $statements = @(if ($ast.EndBlock) { $ast.EndBlock.Statements })
            # A function library (only function definitions, or the standard header then only
            # function definitions) documents its functions.
            $isLibrary = Test-IsFunctionLibrary -Ast $ast -Tokens $tokens
            $functions = @()
            if ($isLibrary) {
                $functions = @($fileFunctions | Where-Object { Test-Synopsis -Help $_.Help })
                foreach ($function in @($fileFunctions | Where-Object { -not (Test-Synopsis -Help $_.Help) })) {
                    $message = "${relative}: function $($function.Name) has no .SYNOPSIS"
                    if (Test-Synopsis -Help $command.Help) { $warnings.Add("$message; left off its page.") } else { $problems.Add("$message.") }
                }
            } elseif (-not (Test-Synopsis -Help $command.Help)) {
                $problems.Add("${relative}: no .SYNOPSIS in the script's comment-based help.")
                continue
            }
            $page = 'scripts/' + $(if ($category) { "$category/" }) + (ConvertTo-PageName -Name $file.BaseName) + '.md'
            $scripts.Add([pscustomobject]@{
                    Name = $file.BaseName; Path = $relative; Category = $category; Page = $page
                    Command = $command; Functions = $functions; FileFunctions = $fileFunctions
                })
        }
    }
    $moduleRoot = Join-Path -Path $Config.Root -ChildPath $Config.ModuleRoot
    if ($Config.ModuleRoot -and (Test-Path -LiteralPath $moduleRoot)) {
        foreach ($folder in Get-ChildItem -LiteralPath $moduleRoot -Directory) {
            $manifestPath = Join-Path -Path $folder.FullName -ChildPath "$($folder.Name).psd1"
            $manifestRelative = [IO.Path]::GetRelativePath($Config.Root, $manifestPath) -replace '\\', '/'
            if (-not (Test-Path -LiteralPath $manifestPath)) {
                $warnings.Add("${manifestRelative}: no module manifest; module skipped.")
                continue
            }
            $manifest = Import-PowerShellDataFile -LiteralPath $manifestPath
            $definitions = @{}
            $publicPath = Join-Path -Path $folder.FullName -ChildPath $Config.PublicDir
            if (Test-Path -LiteralPath $publicPath) {
                foreach ($file in Get-ChildItem -LiteralPath $publicPath -Recurse -File -Filter '*.ps1') {
                    $relative = [IO.Path]::GetRelativePath($Config.Root, $file.FullName) -replace '\\', '/'
                    $ast = Read-ParsedFile -Path $file.FullName -Relative $relative -Problem $problems
                    if (-not $ast) { continue }
                    $fileFunctions = @(Get-TopLevelFunction -Ast $ast)
                    foreach ($function in $fileFunctions) {
                        $definitions[$function.Name] = [pscustomobject]@{ Command = $function; Path = $relative; FileFunctions = $fileFunctions }
                    }
                }
            }
            $exportedAliases = @($manifest['AliasesToExport'] | Where-Object { $_ })
            $functions = @(foreach ($name in @(Get-OrdinalSorted -InputObject @($manifest['FunctionsToExport']))) {
                    if ($name -match '[*?]') {
                        $problems.Add("${manifestRelative}: FunctionsToExport must list names, not '$name'.")
                    } elseif (-not $definitions.ContainsKey($name)) {
                        $problems.Add("${manifestRelative}: exported function $name is not defined in $($Config.PublicDir)/.")
                    } elseif (-not (Test-Synopsis -Help $definitions[$name].Command.Help)) {
                        $problems.Add("$($definitions[$name].Path): exported function $name has no .SYNOPSIS.")
                    } else {
                        $definition = $definitions[$name]
                        $definition.Command.Aliases = @($definition.Command.Aliases | Where-Object { $exportedAliases -contains $_ })
                        $definition | Add-Member -NotePropertyName Page -NotePropertyValue "modules/$(ConvertTo-PageName -Name $folder.Name)/$(ConvertTo-PageName -Name $name).md" -PassThru
                    }
                })
            $modules.Add([pscustomobject]@{
                    Name = $folder.Name; Path = $manifestRelative; Manifest = $manifest
                    Page = "modules/$(ConvertTo-PageName -Name $folder.Name)/index.md"; Functions = $functions
                })
        }
    }
    $documented = @(foreach ($script in $scripts) {
            [pscustomobject]@{ Path = $script.Path; Command = $script.Command }
            $script.Functions | ForEach-Object { [pscustomobject]@{ Path = $script.Path; Command = $_ } }
        }) + @($modules | ForEach-Object { $_.Functions })
    foreach ($item in @($documented | Where-Object { $_.Command.Help })) {
        $declared = @($item.Command.Parameters | ForEach-Object { $_.Name.ToUpperInvariant() })
        foreach ($parameter in $item.Command.Parameters) {
            if (-not $item.Command.Help.Parameters.ContainsKey($parameter.Name.ToUpperInvariant())) {
                $warnings.Add("$($item.Path): $($item.Command.Name) has no .PARAMETER help for -$($parameter.Name).")
            }
        }
        foreach ($key in @($item.Command.Help.Parameters.Keys | Where-Object { $declared -notcontains $_ })) {
            $warnings.Add("$($item.Path): $($item.Command.Name) documents -$key, which it does not declare.")
        }
    }
    if ($problems.Count -gt 0) { throw ("Reference generation failed:`n" + ($problems -join "`n")) }
    [pscustomobject]@{
        Scripts = @(Get-OrdinalSorted -InputObject $scripts -Property 'Path')
        Modules = @(Get-OrdinalSorted -InputObject $modules -Property 'Name')
        Warnings = @($warnings)
    }
}

function Get-FenceText {
    param([string[]]$Line, [string]$Language)
    $longest = (@($Line | ForEach-Object { [regex]::Matches($_, '`+') } | ForEach-Object { $_.Length }) + 0 | Measure-Object -Maximum).Maximum
    $fence = '`' * [Math]::Max(3, $longest + 1)
    (@("$fence$Language") + @($Line) + @($fence)) -join "`n"
}

function Format-CodeSpan {
    param([string]$Text)
    $longest = (@([regex]::Matches($Text, '`+') | ForEach-Object { $_.Length }) + 0 | Measure-Object -Maximum).Maximum
    $fence = '`' * ($longest + 1)
    if ($longest) { "$fence $Text $fence" } else { "$fence$Text$fence" }
}

function ConvertTo-MarkdownInline {
    # Help text as literal Markdown. Zensical turns on arithmatex, caret, tilde, mark, keys and
    # smartsymbols, so their markers are escaped too. '\(' starts inline math, so parentheses stay
    # as they are and only (c), (r) and (tm) are broken up. URLs and e-mail addresses become links.
    param([AllowEmptyString()][string]$Text)
    $pattern = '((?:https?|ftp)://[^\s<>"]*[^\s<>".,;:!?''")\]]|\bwww\.[\w-]+(?:\.[\w-]+)+(?:/[^\s<>"]*[^\s<>".,;:!?''")\]])?|[\w.+-]+@[\w-]+(?:\.[\w-]+)+)'
    $parts = [regex]::Split($Text, $pattern)
    $converted = for ($index = 0; $index -lt $parts.Count; $index++) {
        if ($index % 2) {
            if ($parts[$index] -like 'www.*') { "[$($parts[$index] -replace '([\\`*_\[\]])', '\$1')](https://$($parts[$index]))" } else { "<$($parts[$index])>" }
            continue
        }
        $parts[$index] -replace '&(?=#?\w+;)', '&amp;' -replace '<', '&lt;' -replace '>', '&gt;' -replace '([\\`*_\[\]{}$~^=+|#])', '\$1' -replace '\((c|r|tm)\)', '&#40;$1)'
    }
    $converted -join ''
}

function ConvertTo-MarkdownBlock {
    # Help text to Markdown blocks: a prose paragraph is joined into one escaped line; a paragraph
    # with indented, list-like or column-aligned lines keeps its layout in a text fence.
    param([AllowNull()][AllowEmptyString()][string]$Text)
    $lines = @(($Text -replace "`t", '    ') -split '\r?\n' | ForEach-Object { $_.TrimEnd() })
    $indents = @($lines | Where-Object { $_ } | ForEach-Object { $_.Length - $_.TrimStart().Length })
    if ($indents.Count -eq 0) { return }
    $common = ($indents | Measure-Object -Minimum).Minimum
    $paragraph = [List[string]]::new()
    foreach ($line in @($lines) + @('')) {
        if ($line) {
            $paragraph.Add($line.Substring($common))
            continue
        }
        if ($paragraph.Count -eq 0) { continue }
        $structured = @($paragraph | Where-Object { $_ -match '^(\s|[-*+]\s|\d+[.)]\s|[-=_*]{3,}$)|\S\s{3,}\S' }).Count -gt 0
        if ($structured) { Get-FenceText -Line $paragraph -Language 'text' } else { ConvertTo-MarkdownInline -Text ($paragraph -join ' ') }
        $paragraph.Clear()
    }
}

function Get-OneLine {
    param([AllowNull()][string]$Text)
    ConvertTo-MarkdownInline -Text (([string]$Text).Trim() -replace '\s+', ' ')
}

function Get-RelativeLink {
    param([string]$From, [string]$To)
    [IO.Path]::GetRelativePath((Split-Path -Path "/$From" -Parent), "/$To") -replace '\\', '/'
}

function Get-SyntaxLine {
    param([pscustomobject]$Command)
    $sets = @(Get-OrdinalSorted -InputObject @($Command.Parameters | ForEach-Object { $_.Sets | ForEach-Object { $_.Set } } | Where-Object { $_ } | Select-Object -Unique))
    # DefaultParameterSetName names a set even when no parameter does, as the Local path of a
    # remote-target script. PowerShell compares set names with case, so 'ById' and 'byid' are two sets.
    if ($Command.DefaultSet) {
        $sets = @($Command.DefaultSet) + @($sets | Where-Object { $_ -cne $Command.DefaultSet })
    }
    if ($sets.Count -eq 0) { $sets = @('') }
    foreach ($set in $sets) {
        $rows = @(foreach ($parameter in $Command.Parameters) {
                $entry = @($parameter.Sets | Where-Object { $_.Set -ceq $set -or -not $_.Set }) | Select-Object -First 1
                if ($entry) { [pscustomobject]@{ Parameter = $parameter; Entry = $entry } }
            })
        $ordered = @($rows | Where-Object { $null -ne $_.Entry.Position } | Sort-Object -Property { [int]$_.Entry.Position }) +
        @($rows | Where-Object { $null -eq $_.Entry.Position })
        $tokens = @(foreach ($row in $ordered) {
                $text = "-$($row.Parameter.Name)"
                if ($null -ne $row.Entry.Position) { $text = "[$text]" }
                if (-not $row.Parameter.IsSwitch) { $text += " <$($row.Parameter.Type)>" }
                if (-not $row.Entry.Mandatory) { $text = "[$text]" }
                $text
            })
        if ($Command.ShouldProcess) { $tokens += '[-WhatIf]', '[-Confirm]' }
        if ($Command.Advanced) { $tokens += '[<CommonParameters>]' }
        (@($Command.Name) + $tokens) -join ' '
    }
}

function Get-PerSetText {
    param([object[]]$Sets, [scriptblock]$Value)
    $values = @($Sets | ForEach-Object { [string](& $Value $_) })
    if (@($values | Select-Object -Unique).Count -le 1) { return $values[0] }
    (@(for ($index = 0; $index -lt $Sets.Count; $index++) { "$($values[$index]) in $($Sets[$index].Set)" })) -join ', '
}

function Get-CommandSection {
    # The Markdown blocks for one command. Level is the heading level of its sections; Suffix keeps
    # headings unique when a page documents several commands.
    param([pscustomobject]$Command, [int]$Level, [string]$Suffix, [string]$Page, [hashtable]$Links, [string]$OwnUrl)
    $heading = '#' * $Level
    $help = $Command.Help
    if ($help.Description) { "$heading Description$Suffix"; ConvertTo-MarkdownBlock -Text $help.Description }
    "$heading Syntax$Suffix"
    Get-FenceText -Line @(Get-SyntaxLine -Command $Command) -Language 'powershell'
    $declared = @($Command.Parameters | ForEach-Object { $_.Name.ToUpperInvariant() })
    $undeclared = @($help.Parameters.Keys | Where-Object { $declared -notcontains $_ } | Sort-Object)
    if ($Command.Parameters.Count + $undeclared.Count -gt 0) { "$heading Parameters$Suffix" }
    foreach ($parameter in $Command.Parameters) {
        "$heading# -$($parameter.Name)$Suffix"
        $text = $help.Parameters[$parameter.Name.ToUpperInvariant()]
        if ($text) { ConvertTo-MarkdownBlock -Text $text } else { 'No help text.' }
        $facts = @(
            "- Type: $(Format-CodeSpan -Text $parameter.Type)"
            "- Mandatory: $(Get-PerSetText -Sets $parameter.Sets -Value { if ($args[0].Mandatory) { 'Yes' } else { 'No' } })"
            "- Position: $(Get-PerSetText -Sets $parameter.Sets -Value { if ($null -ne $args[0].Position) { $args[0].Position } else { 'Named' } })"
            "- Default value: $(if ($parameter.Default) { Format-CodeSpan -Text $parameter.Default } else { 'None' })"
            "- Pipeline input: $(Get-PerSetText -Sets $parameter.Sets -Value { if ($args[0].Pipeline) { $args[0].Pipeline -join ', ' } else { 'No' } })"
        )
        if ($parameter.Aliases) { $facts += "- Aliases: $(@($parameter.Aliases | ForEach-Object { Format-CodeSpan -Text $_ }) -join ', ')" }
        if ($parameter.Accepted) { $facts += "- Accepted values: $(@($parameter.Accepted | ForEach-Object { Format-CodeSpan -Text $_ }) -join ', ')" }
        $named = @($parameter.Sets | Where-Object { $_.Set } | ForEach-Object { $_.Set })
        if ($named) { $facts += "- Parameter sets: $($named -join ', ')" }
        $facts -join "`n"
    }
    foreach ($key in $undeclared) {
        "$heading# -$key$Suffix"
        ConvertTo-MarkdownBlock -Text $help.Parameters[$key]
        'Documented in the help but not declared in the param block.'
    }
    foreach ($field in 'Inputs', 'Outputs') {
        if (@($help.$field).Count -eq 0) { continue }
        "$heading $field$Suffix"
        foreach ($entry in $help.$field) { ConvertTo-MarkdownBlock -Text $entry }
    }
    if (@($help.Examples).Count -gt 0) { "$heading Examples$Suffix" }
    $number = 0
    foreach ($example in $help.Examples) {
        $parts = Split-Example -Text $example
        "$heading# Example $((++$number))$Suffix"
        if ($parts.Code.Count -gt 0) { Get-FenceText -Line $parts.Code -Language 'powershell' }
        ConvertTo-MarkdownBlock -Text $parts.Remarks
    }
    if ($help.Notes) { "$heading Notes$Suffix"; ConvertTo-MarkdownBlock -Text $help.Notes }
    # The first .LINK is the page's own URL (for Get-Help -Online); the page does not link to itself.
    $related = @($help.Links | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -cne $OwnUrl })
    if ($related.Count -gt 0) {
        "$heading Related links$Suffix"
        @(foreach ($link in $related) {
                if ($link -match '^\w+://\S+$') { "- <$link>" }
                elseif ($Links.ContainsKey($link)) { "- [$(Get-OneLine -Text $link)]($(Get-RelativeLink -From $Page -To $Links[$link]))" }
                else { "- $(Get-OneLine -Text $link)" }
            }) -join "`n"
    }
}

function Split-Example {
    # The code is the first run of non-blank lines, as Get-Help reads it; the rest is remarks.
    param([AllowEmptyString()][string]$Text)
    $lines = @(($Text -replace "`t", '    ') -split '\r?\n' | ForEach-Object { $_.TrimEnd() })
    $start = 0
    while ($start -lt $lines.Count -and -not $lines[$start]) { $start++ }
    $end = $start
    while ($end -lt $lines.Count -and $lines[$end]) { $end++ }
    $code = @(if ($end -gt $start) { $lines[$start..($end - 1)] })
    $indent = ($code | ForEach-Object { $_.Length - $_.TrimStart().Length } | Measure-Object -Minimum).Minimum
    [pscustomobject]@{
        Code = @($code | ForEach-Object { $_.Substring([int]$indent) })
        Remarks = (@($lines | Select-Object -Skip $end) -join "`n")
    }
}

function Get-SourceLine {
    param([string]$Label, [string]$Path, [hashtable]$Config)
    $span = Format-CodeSpan -Text $Path
    if ($Config.SourceUrl) { "${Label}: [$span]($($Config.SourceUrl)$(($Path -split '/' | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'))" } else { "${Label}: $span" }
}

function ConvertTo-ReferenceDocPage {
    <#
    .SYNOPSIS
        Renders the model as Markdown pages (keyed by path from the repository root) and nav lines.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][pscustomobject]$Model, [Parameter(Mandatory)][hashtable]$Config)
    $base = "$($Config.DocsDir)/$($Config.ReferenceDir)"
    $marker = '<!-- Generated from the comment-based help in {0}. Edit the help there, not this page. -->'
    $links = @{}
    foreach ($script in $Model.Scripts) {
        $links[$script.Command.Name] = $script.Page
        foreach ($function in $script.Functions) { $links[$function.Name] = $script.Page }
    }
    foreach ($function in @($Model.Modules | ForEach-Object { $_.Functions })) { $links[$function.Command.Name] = $function.Page }
    $pages = [ordered]@{}
    # Two sources can map to one page (DSQuery Shortcut.ps1 and DSQuery-Shortcut.ps1, or names
    # that differ only in case on a case-insensitive file system); one would silently overwrite
    # the other, so every collision is collected and the run stops.
    $owners = [Dictionary[string, string]]::new([StringComparer]::OrdinalIgnoreCase)
    $collisions = [List[string]]::new()
    $addPage = {
        param([string]$Key, [string]$Source, [object[]]$Blocks)
        if ($owners.ContainsKey($Key)) { $collisions.Add("$Key would be written by both $($owners[$Key]) and $Source.") ; return }
        $owners[$Key] = $Source
        $pages[$Key] = $Blocks
    }
    foreach ($script in $Model.Scripts) {
        $names = @($script.Functions | ForEach-Object { Format-CodeSpan -Text $_.Name }) -join ', '
        $blocks = @("# $(Get-OneLine -Text $script.Name)", ($marker -f $script.Path))
        $blocks += if (Test-Synopsis -Help $script.Command.Help) { Get-OneLine -Text $script.Command.Help.Synopsis } else { "A function library: dot-source it to define $names." }
        $blocks += Get-SourceLine -Label 'Script' -Path $script.Path -Config $Config
        if ($script.Command.Help) { $blocks += Get-CommandSection -Command $script.Command -Level 2 -Page $script.Page -Links $links -OwnUrl (Get-ReferenceDocUrl -Config $Config -Page $script.Page) }
        foreach ($function in $script.Functions) {
            $blocks += "## Function $($function.Name)", (Get-OneLine -Text $function.Help.Synopsis)
            $blocks += Get-CommandSection -Command $function -Level 3 -Suffix " ($($function.Name))" -Page $script.Page -Links $links -OwnUrl (Get-ReferenceDocUrl -Config $Config -Page $script.Page)
        }
        & $addPage "$base/$($script.Page)" $script.Path $blocks
    }
    foreach ($module in $Model.Modules) {
        $manifest = $module.Manifest
        $facts = @("Version $($manifest['ModuleVersion'])")
        if ($manifest['PowerShellVersion']) { $facts += "PowerShell $($manifest['PowerShellVersion']) or later" }
        if ($manifest['CompatiblePSEditions']) { $facts += "editions: $(@($manifest['CompatiblePSEditions']) -join ', ')" }
        $blocks = @("# $(Get-OneLine -Text $module.Name)", ($marker -f $module.Path), (Get-OneLine -Text $manifest['Description']))
        $blocks += (Get-SourceLine -Label 'Manifest' -Path $module.Path -Config $Config) + ". $($facts -join ', ')."
        $blocks += '## Commands', ((@('| Command | Synopsis |', '| --- | --- |') + @($module.Functions | ForEach-Object {
                        "| [$($_.Command.Name)]($(Split-Path -Path $_.Page -Leaf)) | $(Get-OneLine -Text $_.Command.Help.Synopsis) |"
                    })) -join "`n")
        $aliasRows = @($module.Functions | ForEach-Object { $function = $_; $_.Command.Aliases | ForEach-Object { "| $(Format-CodeSpan -Text $_) | [$($function.Command.Name)]($(Split-Path -Path $function.Page -Leaf)) |" } })
        if ($aliasRows) { $blocks += '## Aliases', ((@('| Alias | Command |', '| --- | --- |') + $aliasRows) -join "`n") }
        & $addPage "$base/$($module.Page)" $module.Path $blocks
        foreach ($function in $module.Functions) {
            $command = $function.Command
            $blocks = @("# $(Get-OneLine -Text $command.Name)", ($marker -f $function.Path), (Get-OneLine -Text $command.Help.Synopsis))
            $blocks += "Module: [$(Get-OneLine -Text $module.Name)](index.md). " + (Get-SourceLine -Label 'Source' -Path $function.Path -Config $Config)
            if ($command.Aliases) { $blocks += "Aliases: $(@($command.Aliases | ForEach-Object { Format-CodeSpan -Text $_ }) -join ', ')." }
            $blocks += Get-CommandSection -Command $command -Level 2 -Page $function.Page -Links $links -OwnUrl (Get-ReferenceDocUrl -Config $Config -Page $function.Page)
            & $addPage "$base/$($function.Page)" "$($function.Path) ($($command.Name))" $blocks
        }
    }
    $index = @('# Reference', ($marker -f 'the source'),
        'One page per script and per exported module function, generated from the comment-based help in the source. To change a page, edit the help and regenerate the pages.')
    if ($Model.Scripts) {
        # The Category header carries an attr_list marker (data-filter-column) that tables.js uses
        # to opt the table in and to build its checkbox filter; the other tables stay plain.
        $index += '## Scripts', ((@('| Script | Category {: data-filter-column="Category" } | Synopsis |', '| --- | --- | --- |') + @($Model.Scripts | ForEach-Object {
                        $synopsis = if (Test-Synopsis -Help $_.Command.Help) { $_.Command.Help.Synopsis } else { "Defines $(@($_.Functions.Name) -join ', ')." }
                        "| [$(Get-OneLine -Text $_.Name)]($($_.Page)) | $(Get-OneLine -Text $_.Category) | $(Get-OneLine -Text $synopsis) |"
                    })) -join "`n")
    }
    if ($Model.Modules) {
        # One row per exported command, in module-then-command order, so the Module column is a
        # useful checkbox filter. Each command links to its page and each module to its overview.
        $moduleRows = @(foreach ($module in $Model.Modules) {
                foreach ($function in $module.Functions) {
                    "| [$(Get-OneLine -Text $function.Command.Name)]($($function.Page)) | [$(Get-OneLine -Text $module.Name)]($($module.Page)) | $(Get-OneLine -Text $function.Command.Help.Synopsis) |"
                }
            })
        $index += '## Modules', ((@('| Command | Module {: data-filter-column="Module" } | Synopsis |', '| --- | --- | --- |') + $moduleRows) -join "`n")
    }
    & $addPage "$base/index.md" 'the reference index' $index
    if ($collisions.Count -gt 0) { throw ("Reference generation failed:`n" + ($collisions -join "`n")) }
    $sorted = [ordered]@{}
    foreach ($key in @(Get-OrdinalSorted -InputObject @($pages.Keys))) { $sorted[$key] = (@($pages[$key] | Where-Object { $_ }) -join "`n`n") + "`n" }
    [pscustomobject]@{ Pages = $sorted; Nav = @(Get-NavLine -Model $Model -Config $Config) }
}

function Get-ReferenceDocUrl {
    <#
    .SYNOPSIS
        The public URL of a page: SiteUrl, the reference folder, the page path without .md, and a
        trailing slash, as Zensical builds it (reference/scripts/FileSystem/Test-JsonFile/).
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Config, [Parameter(Mandatory)][string]$Page)
    if (-not $Config.SiteUrl) { return '' }
    $segments = @("$($Config.ReferenceDir)/$($Page -replace '\.md$', '')" -split '/' | ForEach-Object { [uri]::EscapeDataString($_) })
    $Config.SiteUrl + ($segments -join '/') + '/'
}

function Get-ReferenceDocLinkTarget {
    # Every command whose help must start with its page URL: each script with help, and each
    # documented function (of a function library, or exported by a module). A library's functions
    # are documented on the library's page, so the script and its functions share that URL; the
    # page has no stable per-function anchors, so none is added.
    param([pscustomobject]$Model, [hashtable]$Config)
    if (-not $Config.SiteUrl) { return }
    foreach ($script in $Model.Scripts) {
        if (Test-Synopsis -Help $script.Command.Help) {
            [pscustomobject]@{ Name = $script.Name; Path = $script.Path; Function = ''; Command = $script.Command; Expected = Get-ReferenceDocUrl -Config $Config -Page $script.Page }
        }
        foreach ($function in $script.Functions) {
            [pscustomobject]@{ Name = $function.Name; Path = $script.Path; Function = $function.Name; Command = $function; Expected = Get-ReferenceDocUrl -Config $Config -Page $script.Page }
        }
    }
    foreach ($function in @($Model.Modules | ForEach-Object { $_.Functions })) {
        [pscustomobject]@{ Name = $function.Command.Name; Path = $function.Path; Function = $function.Command.Name; Command = $function.Command; Expected = Get-ReferenceDocUrl -Config $Config -Page $function.Page }
    }
}

function Get-ReferenceDocLinkFinding {
    <#
    .SYNOPSIS
        Lists each documented command whose first .LINK is not its page URL.
    .DESCRIPTION
        Returns Path, Name, Actual (empty when the help has no .LINK) and Expected. Nothing is
        returned when the settings file has no SiteUrl.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][pscustomobject]$Model, [Parameter(Mandatory)][hashtable]$Config)
    foreach ($target in @(Get-ReferenceDocLinkTarget -Model $Model -Config $Config)) {
        $first = @($target.Command.Help.Links | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ }) | Select-Object -First 1
        if ($first -cne $target.Expected) {
            [pscustomobject]@{ Path = $target.Path; Name = $target.Name; Actual = [string]$first; Expected = $target.Expected }
        }
    }
}

function Get-HelpKeywordLine {
    param([string[]]$Line)
    $pattern = '^\s*\.(SYNOPSIS|DESCRIPTION|PARAMETER|EXAMPLE|INPUTS|OUTPUTS|NOTES|LINK|COMPONENT|ROLE|FUNCTIONALITY|FORWARDHELPTARGETNAME|FORWARDHELPCATEGORY|REMOTEHELPRUNSPACE|EXTERNALHELP)(?=\s|$)'
    @(for ($index = 0; $index -lt $Line.Count - 1; $index++) { if ($Line[$index] -match $pattern) { $index } })
}

function Get-HelpWithFirstLink {
    # Returns the help comment with Url as its first .LINK, or the same text when it already is.
    # Other .LINK sections stay, in order; a first link that is already a page URL of this site
    # (starts with Prefix) is replaced, and an empty .LINK section is dropped.
    param([string]$Comment, [string]$Url, [string]$Prefix, [string]$After)
    $eol = if ($Comment.Contains("`r`n")) { "`r`n" } else { "`n" }
    $lines = [List[string]]::new([string[]][regex]::Split($Comment, '(?<=\n)'))
    if ($lines.Count -lt 2) { throw 'a single-line help comment cannot be edited.' }
    $keywords = @(Get-HelpKeywordLine -Line $lines)
    $sections = @(foreach ($position in $keywords) {
            if ($lines[$position] -notmatch '^\s*\.LINK(?=\s|$)') { continue }
            $next = @($keywords | Where-Object { $_ -gt $position }) | Select-Object -First 1
            $end = if ($null -ne $next) { $next } else { $lines.Count - 1 }
            $body = @(for ($i = $position + 1; $i -lt $end; $i++) { $lines[$i].Trim() } ) -join ' '
            $inline = ($lines[$position] -replace '^\s*\.LINK', '').Trim()
            [pscustomobject]@{ Start = $position; End = $end; Value = "$inline $body".Trim(); Lines = @(for ($i = $position + 1; $i -lt $end; $i++) { if ($lines[$i].Trim()) { $lines[$i] } }) }
        })
    $filled = @($sections | Where-Object { $_.Value })
    if ($filled.Count -gt 0 -and $filled[0].Value -ceq $Url) { return $Comment }
    $indent = if ($keywords.Count -gt 0) { [regex]::Match($lines[$keywords[0]], '^\s*').Value } else { '' }
    $block = @("$indent.LINK$eol", "$indent    $Url$eol")
    if ($filled.Count -gt 0 -and $filled[0].Value.StartsWith($Prefix, [StringComparison]::Ordinal) -and $filled[0].Lines.Count -eq 1) {
        # A stale generated link is replaced in place.
        $first = $filled[0]
        $lines[$first.Start] = "$indent.LINK$eol"
        $lines.RemoveRange($first.Start + 1, $first.End - $first.Start - 1)
        $lines.Insert($first.Start + 1, "$indent    $Url$eol")
        return $lines -join ''
    }
    # Walk from the bottom so earlier line numbers stay valid: drop empty sections and the
    # expected link when it sits later as a section of its own, then insert before the first .LINK.
    # The insertion point is chosen in the original line numbers, then moved up once by the lines
    # of each dropped section above it.
    $drop = @($sections | Where-Object { -not $_.Value -or ($_.Value -ceq $Url -and $_.Lines.Count -eq 1) } | Sort-Object -Property Start -Descending)
    $dropped = @($drop | ForEach-Object { $_.Start })
    $remaining = @($sections | Where-Object { $dropped -notcontains $_.Start })
    $at = if ($remaining.Count -gt 0) { $remaining[0].Start } else { $lines.Count - 1 }
    # PowerShell reads line comments right after #> as part of the last section, so a new section
    # goes before the last keyword there instead of at the end.
    if ($remaining.Count -eq 0 -and $After -match '^[ \t]*(\r?\n)?[ \t]*#(?![>])' -and $keywords.Count -gt 0) { $at = $keywords[-1] }
    $at -= @($drop | Where-Object { $_.Start -lt $at } | ForEach-Object { $_.End - $_.Start } | Measure-Object -Sum).Sum
    foreach ($section in $drop) { $lines.RemoveRange($section.Start, $section.End - $section.Start) }
    $lines.InsertRange([int]$at, [string[]]$block)
    $lines -join ''
}

function Find-HelpComment {
    # The block comment that holds the help of a function, or of the script when Function is empty.
    # A function's help is inside its body, or in the comment right before it.
    param([string]$Text, [ScriptBlockAst]$Ast, [object[]]$Token, [string]$Function)
    $candidates = @($Token | Where-Object { $_.Kind -eq 'Comment' -and $_.Text.StartsWith('<#') -and $_.Text -match '(?im)^\s*\.SYNOPSIS\b' })
    $functions = @($Ast.FindAll({ $args[0] -is [FunctionDefinitionAst] }, $true))
    if ($Function) {
        $target = @($Ast.EndBlock.Statements | Where-Object { $_ -is [FunctionDefinitionAst] -and $_.Name -eq $Function }) | Select-Object -First 1
        if (-not $target) { return $null }
        $nested = @($functions | Where-Object { $_ -ne $target -and $_.Extent.StartOffset -gt $target.Extent.StartOffset -and $_.Extent.EndOffset -le $target.Extent.EndOffset })
        $inside = @($candidates | Where-Object {
                $c = $_
                $c.Extent.StartOffset -ge $target.Extent.StartOffset -and $c.Extent.EndOffset -le $target.Extent.EndOffset -and
                @($nested | Where-Object { $c.Extent.StartOffset -ge $_.Extent.StartOffset -and $c.Extent.EndOffset -le $_.Extent.EndOffset }).Count -eq 0
            })
        if ($inside) { return $inside[0] }
        return @($candidates | Where-Object {
                $_.Extent.EndOffset -le $target.Extent.StartOffset -and
                [string]::IsNullOrWhiteSpace($Text.Substring($_.Extent.EndOffset, $target.Extent.StartOffset - $_.Extent.EndOffset))
            }) | Select-Object -Last 1
    }
    @($candidates | Where-Object {
            $c = $_
            @($functions | Where-Object { $c.Extent.StartOffset -ge $_.Extent.StartOffset -and $c.Extent.EndOffset -le $_.Extent.EndOffset }).Count -eq 0
        }) | Select-Object -First 1
}

function Repair-ReferenceDocLink {
    <#
    .SYNOPSIS
        Makes each documented command's first .LINK its page URL, editing the source help in place.
    .DESCRIPTION
        Other .LINK entries stay (after the page URL). A first link that is already a page URL of
        this site is replaced. File encoding (UTF-8 with or without a BOM) and line endings are
        kept, and a file with nothing to change is not written. Returns one line per file changed.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][pscustomobject]$Model, [Parameter(Mandatory)][hashtable]$Config)
    $findings = @(Get-ReferenceDocLinkFinding -Model $Model -Config $Config)
    if ($findings.Count -eq 0) { return }
    $wanted = @($findings | ForEach-Object { "$($_.Path)|$($_.Name)" })
    $targets = @(Get-ReferenceDocLinkTarget -Model $Model -Config $Config | Where-Object { $wanted -contains "$($_.Path)|$($_.Name)" })
    $strict = [Text.UTF8Encoding]::new($false, $true)
    foreach ($group in @($targets | Group-Object -Property Path)) {
        $path = Join-Path -Path $Config.Root -ChildPath $group.Name
        $bytes = [IO.File]::ReadAllBytes($path)
        $bom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
        try { $text = $strict.GetString($bytes, [int]$bom * 3, $bytes.Length - [int]$bom * 3) } catch { throw "$($group.Name): not valid UTF-8; cannot edit its help." }
        $tokens = $null
        $parseErrors = $null
        $ast = [Parser]::ParseInput($text, [ref]$tokens, [ref]$parseErrors)
        if ($parseErrors) { throw "$($group.Name): parse error: $($parseErrors[0].Message)" }
        $edits = foreach ($target in $group.Group) {
            $comment = Find-HelpComment -Text $text -Ast $ast -Token $tokens -Function $target.Function
            if (-not $comment) { throw "$($group.Name): cannot find the block comment holding the help of $($target.Name); add its .LINK by hand." }
            [pscustomobject]@{ Start = $comment.Extent.StartOffset; End = $comment.Extent.EndOffset; Text = $comment.Text; Url = $target.Expected; After = $text.Substring($comment.Extent.EndOffset) }
        }
        $prefix = $Config.SiteUrl + $Config.ReferenceDir + '/'
        # Bottom first, so earlier offsets stay valid. A shared comment (a library's script help
        # and its first function) is edited once.
        foreach ($edit in @($edits | Sort-Object -Property Start -Descending -Unique)) {
            try { $changed = Get-HelpWithFirstLink -Comment $edit.Text -Url $edit.Url -Prefix $prefix -After $edit.After } catch { throw "$($group.Name): $($_.Exception.Message)" }
            $text = $text.Substring(0, $edit.Start) + $changed + $text.Substring($edit.End)
        }
        $output = [Text.UTF8Encoding]::new($false).GetBytes($text)
        if ($bom) { $output = [byte[]](0xEF, 0xBB, 0xBF) + $output }
        if ([Linq.Enumerable]::SequenceEqual([byte[]]$bytes, [byte[]]$output)) { continue }
        try {
            if ($PSCmdlet.ShouldProcess($group.Name, 'Set the first .LINK to the page URL')) { [IO.File]::WriteAllBytes($path, $output) }
        } catch {
            throw "Cannot update $($group.Name): $($_.Exception.Message)"
        }
        "fixed: $($group.Name)"
    }
}

function Get-NavLine {
    param([pscustomobject]$Model, [hashtable]$Config)
    $quote = { '"' + ($args[0] -replace '\\', '\\' -replace '"', '\"') + '"' }
    $entry = { param($indent, $title, $page) (' ' * $indent) + "{ $(& $quote $title) = $(& $quote "$($Config.ReferenceDir)/$page") }," }
    '  { "Reference" = ['
    & $entry 4 'Overview' 'index.md'
    if ($Model.Scripts) {
        '    { "Scripts" = ['
        foreach ($group in @($Model.Scripts | Group-Object -Property Category -CaseSensitive)) {
            $indent = 6
            if ($group.Name) { "      { $(& $quote $group.Name) = ["; $indent = 8 }
            foreach ($script in $group.Group) { & $entry $indent $script.Name $script.Page }
            if ($group.Name) { '      ] },' }
        }
        '    ] },'
    }
    if ($Model.Modules) {
        '    { "Modules" = ['
        foreach ($module in $Model.Modules) {
            "      { $(& $quote $module.Name) = ["
            & $entry 8 'Overview' $module.Page
            foreach ($function in $module.Functions) { & $entry 8 $function.Command.Name $function.Page }
            '      ] },'
        }
        '    ] },'
    }
    '  ] },'
}

function Get-NavSplit {
    # The nav file around the generated block: lines up to the begin marker, the block, and the rest.
    param([hashtable]$Config)
    $path = Join-Path -Path $Config.Root -ChildPath $Config.NavFile
    $lines = @([IO.File]::ReadAllText($path) -split '\r?\n')
    $begin = @(for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i].Trim().StartsWith($script:NavBegin)) { $i } })
    $end = @(for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i].Trim().StartsWith($script:NavEnd)) { $i } })
    if ($begin.Count -ne 1 -or $end.Count -ne 1 -or $end[0] -le $begin[0]) {
        throw "$($Config.NavFile): needs one '$script:NavBegin' line followed by one '$script:NavEnd' line."
    }
    [pscustomobject]@{
        Path = $path
        Before = @($lines[0..$begin[0]])
        Block = @(if ($end[0] - $begin[0] -gt 1) { $lines[($begin[0] + 1)..($end[0] - 1)] })
        After = @($lines[$end[0]..($lines.Count - 1)])
    }
}

function Get-ReferenceDocDrift {
    <#
    .SYNOPSIS
        Lists pages that are missing, stale or extra on disk, and a stale nav block.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][hashtable]$Config, [Parameter(Mandatory)][pscustomobject]$Output)
    $folder = Join-Path -Path $Config.Root -ChildPath "$($Config.DocsDir)/$($Config.ReferenceDir)"
    # Ordinal (case-sensitive) keys: on a case-sensitive file system, pages that differ only in
    # case are different files and must not collapse into one entry.
    $onDisk = [Dictionary[string, string]]::new([StringComparer]::Ordinal)
    $expected = [HashSet[string]]::new([string[]]@($Output.Pages.Keys), [StringComparer]::Ordinal)
    if (Test-Path -LiteralPath $folder) {
        foreach ($file in Get-ChildItem -LiteralPath $folder -Recurse -File -Filter '*.md') {
            $onDisk[([IO.Path]::GetRelativePath($Config.Root, $file.FullName) -replace '\\', '/')] = $file.FullName
        }
    }
    $drift = @(foreach ($key in $Output.Pages.Keys) {
            if (-not $onDisk.ContainsKey($key)) {
                [pscustomobject]@{ State = 'missing'; Path = $key }
            } elseif (([IO.File]::ReadAllText($onDisk[$key]) -replace "`r`n", "`n") -cne $Output.Pages[$key]) {
                [pscustomobject]@{ State = 'stale'; Path = $key }
            }
        })
    $drift += @(Get-OrdinalSorted -InputObject @($onDisk.Keys | Where-Object { -not $expected.Contains($_) }) |
            ForEach-Object { [pscustomobject]@{ State = 'extra'; Path = $_ } })
    if ((Get-NavSplit -Config $Config).Block -join "`n" -cne ($Output.Nav -join "`n")) {
        $drift += [pscustomobject]@{ State = 'stale'; Path = "$($Config.NavFile) (reference nav)" }
    }
    $drift
}

function Sync-ReferenceDoc {
    <#
    .SYNOPSIS
        Writes changed pages, removes extra ones and updates the nav block. Every file in the
        reference folder is generated, so an extra .md file there is deleted.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][hashtable]$Config, [Parameter(Mandatory)][pscustomobject]$Output)
    $encoding = [Text.UTF8Encoding]::new($false)
    $drift = @(Get-ReferenceDocDrift -Config $Config -Output $Output)
    # Deletions first: after a case-only rename on a case-insensitive file system the extra old
    # name and the missing new name are one physical file, so deleting after writing would
    # remove the page just written.
    foreach ($item in @($drift | Where-Object { $_.State -eq 'extra' }) + @($drift | Where-Object { $_.State -ne 'extra' })) {
        try {
            if ($item.State -eq 'extra') {
                $target = Join-Path -Path $Config.Root -ChildPath $item.Path
                if ($PSCmdlet.ShouldProcess($item.Path, 'Remove generated page')) { [IO.File]::Delete($target) }
            } elseif ($Output.Pages.Contains($item.Path)) {
                $target = Join-Path -Path $Config.Root -ChildPath $item.Path
                if ($PSCmdlet.ShouldProcess($item.Path, 'Write generated page')) {
                    $null = [IO.Directory]::CreateDirectory((Split-Path -Path $target -Parent))
                    [IO.File]::WriteAllText($target, $Output.Pages[$item.Path], $encoding)
                }
            } else {
                $split = Get-NavSplit -Config $Config
                if ($PSCmdlet.ShouldProcess($Config.NavFile, 'Update the reference nav')) {
                    [IO.File]::WriteAllText($split.Path, ((@($split.Before) + @($Output.Nav) + @($split.After)) -join "`n"), $encoding)
                }
            }
        } catch {
            throw "Cannot update $($item.Path): $($_.Exception.Message)"
        }
        "$($item.State): $($item.Path)"
    }
    $folder = Join-Path -Path $Config.Root -ChildPath "$($Config.DocsDir)/$($Config.ReferenceDir)"
    if (Test-Path -LiteralPath $folder) {
        $empty = @(Get-ChildItem -LiteralPath $folder -Recurse -Directory | Where-Object { -not (Get-ChildItem -LiteralPath $_.FullName -Recurse -File) } |
                Sort-Object -Property { $_.FullName.Length } -Descending)
        foreach ($directory in $empty) {
            try {
                if ($PSCmdlet.ShouldProcess($directory.FullName, 'Remove empty folder')) { [IO.Directory]::Delete($directory.FullName, $true) }
            } catch {
                throw "Cannot remove $($directory.FullName): $($_.Exception.Message)"
            }
        }
    }
}

function Test-ParameterName {
    param([pscustomobject]$Command, [string]$Name)
    # Each spelling (name or alias) maps to the parameter it binds, so a prefix that matches a
    # parameter and its own alias is not ambiguous, as PowerShell itself binds it.
    $spellings = @(foreach ($parameter in $Command.Parameters) {
            foreach ($spelling in @($parameter.Name) + @($parameter.Aliases)) { [pscustomobject]@{ Spelling = $spelling; Target = $parameter.Name } }
        })
    # Common and ShouldProcess parameters come with their aliases (-ea, -wi, -cf ...), read from
    # the types PowerShell itself binds them from.
    $types = @()
    if ($Command.Advanced) { $types += [System.Management.Automation.Internal.CommonParameters] }
    if ($Command.ShouldProcess) { $types += [System.Management.Automation.Internal.ShouldProcessParameters] }
    foreach ($property in @($types | ForEach-Object { $_.GetProperties() })) {
        $aliases = @($property.GetCustomAttributes([Alias], $true) | ForEach-Object { $_.AliasNames })
        foreach ($spelling in @($property.Name) + $aliases) { $spellings += [pscustomobject]@{ Spelling = $spelling; Target = $property.Name } }
    }
    if (@($spellings | Where-Object { $_.Spelling -eq $Name }).Count -gt 0) { return 'Ok' }
    $candidates = @($spellings | Where-Object { $_.Spelling.StartsWith($Name, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -ExpandProperty Target -Unique)
    switch ($candidates.Count) {
        0 { 'UnknownParameter' }
        1 { 'Ok' }
        default { 'AmbiguousParameter' }
    }
}

function Get-ExampleProseLine {
    # Get-Help treats an example's whole first paragraph as code, so a description with no blank
    # line before it lands in the code. Returns the index of the first line that starts after a
    # complete statement and reads as prose, or -1. Prose here is four or more words led by a
    # capitalized word that is not a command, so short code such as "Echo done" is left alone.
    param([AllowEmptyCollection()][string[]]$Code)
    for ($index = 1; $index -lt $Code.Count; $index++) {
        $tokens = $null
        $parseErrors = $null
        $null = [Parser]::ParseInput(($Code[0..($index - 1)] -join "`n"), [ref]$tokens, [ref]$parseErrors)
        if (@($parseErrors | Where-Object { $_.IncompleteInput }).Count -gt 0) { continue }
        if ($Code[$index] -cnotmatch '^\s*([A-Z][a-z]+)[:,]?\s+[A-Za-z]') { continue }
        $word = $Matches[1]
        if (@($Code[$index].Trim() -split '\s+').Count -lt 4) { continue }
        # Code, not prose: a pipeline or a variable, or a first word that is an alias or function
        # already defined in this session (Echo, Sort). Get-Command is not used: even with
        # autoloading off it imports a module from PSModulePath to resolve a name, running its code.
        if ($Code[$index] -match '[|$]') { continue }
        if ((Test-Path -LiteralPath "alias:$word") -or (Test-Path -LiteralPath "function:$word")) { continue }
        return $index
    }
    -1
}

function Test-ReferenceDocExample {
    <#
    .SYNOPSIS
        Checks that every parameter an .EXAMPLE passes to a documented command exists.
    .DESCRIPTION
        Parses the code of each example (never runs it) and checks every call to a command the
        model knows: the documented scripts and functions, their aliases, and the other functions
        in the same file. Returns UnknownParameter, AmbiguousParameter and ProseInCode findings,
        plus an Unchecked finding for an example that calls no known command.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][pscustomobject]$Model)
    $known = @{}
    $register = {
        param($key, $command)
        if ($known.ContainsKey($key) -and $known[$key] -ne $command) { $known[$key] = $null } else { $known[$key] = $command }
    }
    $items = [List[object]]::new()
    foreach ($script in $Model.Scripts) {
        & $register $script.Command.Name $script.Command
        $local = @{ $script.Command.Name = $script.Command }
        foreach ($function in $script.FileFunctions) { $local[$function.Name] = $function }
        if ($script.Command.Help) { $items.Add([pscustomobject]@{ Path = $script.Path; Command = $script.Command; Local = $local }) }
        foreach ($function in $script.Functions) { & $register $function.Name $function }
        # Every function with help is checked, not only those rendered on the page: a helper's
        # examples are still read by Get-Help.
        foreach ($function in @($script.FileFunctions | Where-Object { $_.Help })) {
            $items.Add([pscustomobject]@{ Path = $script.Path; Command = $function; Local = $local })
        }
    }
    foreach ($function in @($Model.Modules | ForEach-Object { $_.Functions })) {
        foreach ($name in @($function.Command.Name) + @($function.Command.Aliases)) { & $register $name $function.Command }
        $local = @{}
        foreach ($other in $function.FileFunctions) { $local[$other.Name] = $other }
        $local[$function.Command.Name] = $function.Command
        $items.Add([pscustomobject]@{ Path = $function.Path; Command = $function.Command; Local = $local })
    }
    foreach ($item in $items) {
        $number = 0
        foreach ($example in $item.Command.Help.Examples) {
            $number++
            $tokens = $null
            $parseErrors = $null
            $lines = @((Split-Example -Text $example).Code)
            $prose = Get-ExampleProseLine -Code $lines
            if ($prose -ge 0) {
                [pscustomobject]@{
                    Path = $item.Path; Command = $item.Command.Name; Example = $number; Status = 'ProseInCode'
                    Message = "$($item.Path): $($item.Command.Name) example $number has prose in its code paragraph ('$($lines[$prose].Trim())'); put a blank line between the command and its description."
                }
            }
            $code = $lines -join "`n"
            $ast = [Parser]::ParseInput($code, [ref]$tokens, [ref]$parseErrors)
            $checked = $false
            foreach ($call in $ast.FindAll({ param($node) $node -is [CommandAst] }, $true)) {
                $name = $call.GetCommandName()
                if (-not $name) { continue }
                $key = if ($name -match '\.ps1$') { ($name -split '[\\/]')[-1] } else { $name }
                $target = if ($item.Local.ContainsKey($key)) { $item.Local[$key] } elseif ($known.ContainsKey($key)) { $known[$key] } else { $null }
                if (-not $target) { continue }
                $checked = $true
                foreach ($element in @($call.CommandElements | Where-Object { $_ -is [CommandParameterAst] })) {
                    $status = Test-ParameterName -Command $target -Name $element.ParameterName
                    if ($status -ne 'Ok') {
                        [pscustomobject]@{
                            Path = $item.Path; Command = $item.Command.Name; Example = $number; Status = $status
                            Message = "$($item.Path): $($item.Command.Name) example $number passes -$($element.ParameterName), which $name does not have."
                        }
                    }
                }
            }
            if (-not $checked) {
                [pscustomobject]@{
                    Path = $item.Path; Command = $item.Command.Name; Example = $number; Status = 'Unchecked'
                    Message = "$($item.Path): $($item.Command.Name) example $number calls no documented command; not checked."
                }
            }
        }
    }
}

Export-ModuleMember -Function Read-ReferenceDocConfig, Get-ReferenceDocUrl, Get-ReferenceDocLinkFinding, Repair-ReferenceDocLink, Get-ReferenceDocModel, ConvertTo-ReferenceDocPage, Get-ReferenceDocDrift, Sync-ReferenceDoc, Test-ReferenceDocExample
