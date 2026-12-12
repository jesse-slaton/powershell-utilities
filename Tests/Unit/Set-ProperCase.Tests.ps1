Set-StrictMode -Version 3.0
BeforeDiscovery {
    # -Skip is read during discovery, before BeforeAll runs. Microsoft.VisualBasic's ProperCase
    # conversion is implemented with Windows locale tables; off Windows StrConv throws
    # "Operation is not supported on this platform", so its results can only be checked there.
    $script:OnWindows = $env:OS -eq 'Windows_NT'
}

BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

Describe 'Set-ProperCase conversion (Windows only)' -Skip:(-not $script:OnWindows) {
    It 'capitalizes each word and lower-cases the rest' -ForEach @(
        @{ Text = 'JOHN SMITH'; Expected = 'John Smith' }
        @{ Text = 'hello world'; Expected = 'Hello World' }
        @{ Text = 'mIxEd cAsE wOrDs'; Expected = 'Mixed Case Words' }
        @{ Text = 'John Smith'; Expected = 'John Smith' }
        @{ Text = 'route 66 east'; Expected = 'Route 66 East' }
    ) {
        Set-ProperCase -InputString $Text | Should -BeExactly $Expected
    }

    It 'returns a string' {
        Set-ProperCase -InputString 'abc' | Should -BeOfType [string]
    }

    It 'returns an empty string for an empty string' {
        Set-ProperCase -InputString '' | Should -BeExactly ''
    }

    It 'does not change the variable it was given' {
        $original = 'JOHN SMITH'
        $null = Set-ProperCase -InputString $original
        $original | Should -BeExactly 'JOHN SMITH'
    }

    It 'takes the text from the pipeline' {
        'hello world' | Set-ProperCase | Should -BeExactly 'Hello World'
    }

    It 'converts only the last piped value, because the function has no process block' {
        $result = @('first one', 'SECOND ONE' | Set-ProperCase)
        $result.Count | Should -Be 1
        $result[0] | Should -BeExactly 'Second One'
    }

    It 'takes the text positionally' {
        Set-ProperCase 'JOHN SMITH' | Should -BeExactly 'John Smith'
    }
}

Describe 'Set-ProperCase' {
    BeforeAll {
        $script:Command = Get-Command -Name Set-ProperCase
        $script:Parameter = $script:Command.Parameters['InputString']
    }

    It 'has a mandatory InputString that accepts pipeline input' {
        $attribute = $script:Parameter.Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] }
        $attribute.Mandatory | Should -BeTrue
        $attribute.ValueFromPipeline | Should -BeTrue
    }

    It 'rejects a null InputString' {
        { Set-ProperCase -InputString $null } | Should -Throw -ExceptionType ([System.Management.Automation.ParameterBindingException])
    }

    It 'loads the Microsoft.VisualBasic assembly, then converts with StrConv ProperCase and returns the result' {
        $function = (Get-Item -Path Function:\Set-ProperCase).ScriptBlock.Ast
        $calls = @($function.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true))
        "$($calls[0])" | Should -BeExactly 'Add-Type -AssemblyName Microsoft.VisualBasic'
        $invocations = @($function.FindAll({ param($node) $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true))
        $invocations.Count | Should -Be 1
        "$($invocations[0])" | Should -BeExactly "[Microsoft.VisualBasic.Strings]::StrConv(`$InputString, 'ProperCase')"
        "$($function.Body.EndBlock.Statements[-1])" | Should -BeExactly 'return $OutputString'
    }
}

Describe 'Set-ProperCase.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'only defines Set-ProperCase and runs nothing else' {
        $script:Top | Should -BeNullOrEmpty
    }
}
