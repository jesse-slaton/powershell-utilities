#Requires -Version 7.0
# Smoke tests for every tracked script and module under Scripts/ and Modules/.
# Files are parsed and analyzed only; nothing is dot-sourced or executed.

BeforeDiscovery {
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
    $repoRoot = Get-RepoRoot
    $script:Files = foreach ($file in Get-TrackedScript) {
        @{
            Path         = $file.FullName
            RelativePath = $file.FullName.Substring($repoRoot.Length + 1) -replace '\\', '/'
        }
    }
    $script:AnalyzerAvailable = [bool](Get-Module -ListAvailable -Name PSScriptAnalyzer)
}

Describe 'Smoke: <RelativePath>' -ForEach $script:Files {
    It 'parses with no syntax errors' {
        $tokens = $null
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errors)
        $errors | ForEach-Object { "line $($_.Extent.StartLineNumber): $($_.Message)" } | Should -BeNullOrEmpty
    }

    It 'has no PSScriptAnalyzer Error-severity findings' -Skip:(-not $script:AnalyzerAvailable) {
        $findings = Invoke-ScriptAnalyzer -Path $Path -Severity Error
        $findings | ForEach-Object { "line $($_.Line): $($_.RuleName): $($_.Message)" } | Should -BeNullOrEmpty
    }
}

Describe 'Pipeline input declarations' {
    BeforeAll {
        Import-Module (Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers.psm1') -Force
        $script:MissingProcess = @()
        foreach ($file in Get-TrackedScript) {
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
            if ($errors.Count -gt 0) { continue }
            $relative = $file.FullName.Substring((Get-RepoRoot).Length + 1) -replace '\\', '/'
            $definitions = @($ast.FindAll({ param($node)
                        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -or
                        ($node -is [System.Management.Automation.Language.ScriptBlockExpressionAst] -and $node.ScriptBlock.ParamBlock)
                    }, $true))
            foreach ($definition in $definitions) {
                $body = if ($definition -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $definition.Body } else { $definition.ScriptBlock }
                if (-not $body.ParamBlock) { continue }
                foreach ($parameter in $body.ParamBlock.Parameters) {
                    $pipeline = @($parameter.Attributes | Where-Object {
                            $_.TypeName.Name -eq 'Parameter' -and
                            @($_.NamedArguments | Where-Object {
                                    $_.ArgumentName -in 'ValueFromPipeline', 'ValueFromPipelineByPropertyName' -and
                                    ($null -eq $_.Argument -or $_.Argument.Extent.Text -ne '$false')
                                }).Count -gt 0
                        })
                    if ($pipeline.Count -gt 0 -and $null -eq $body.ProcessBlock) {
                        $name = if ($definition -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $definition.Name } else { 'scriptblock' }
                        $script:MissingProcess += "${relative}:$name parameter -$($parameter.Name.VariablePath.UserPath)"
                    }
                }
            }
        }
    }
    It 'has a process block for every parameter that accepts pipeline input' {
        $script:MissingProcess | Should -BeNullOrEmpty
    }
}
