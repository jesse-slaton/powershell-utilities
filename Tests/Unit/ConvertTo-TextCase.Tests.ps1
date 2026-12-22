Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

Describe 'ConvertTo-TextCase' {
    It 'converts <Case> case from mixed input' -ForEach @(
        @{ Case = 'Proper'; Text = 'JOHN smith-JONES'; Expected = 'John Smith-Jones' }
        @{ Case = 'Title'; Text = 'hello world'; Expected = 'Hello World' }
        @{ Case = 'Upper'; Text = 'Hello_World fooBar'; Expected = 'HELLO_WORLD FOOBAR' }
        @{ Case = 'Lower'; Text = 'Hello_World HTTPServer'; Expected = 'hello_world httpserver' }
        @{ Case = 'Sentence'; Text = 'hELLO there. how ARE you? fine! ok'; Expected = 'Hello there. How are you? Fine! Ok' }
        @{ Case = 'Camel'; Text = 'first name-last_name'; Expected = 'firstNameLastName' }
        @{ Case = 'Camel'; Text = 'HTTPServer'; Expected = 'httpServer' }
        @{ Case = 'Camel'; Text = 'alreadyCamelCase'; Expected = 'alreadyCamelCase' }
        @{ Case = 'Pascal'; Text = 'first name-last_name'; Expected = 'FirstNameLastName' }
        @{ Case = 'Pascal'; Text = 'parseHTTPResponse'; Expected = 'ParseHttpResponse' }
        @{ Case = 'Snake'; Text = 'Hello World-foo bar'; Expected = 'hello_world_foo_bar' }
        @{ Case = 'Snake'; Text = 'HTTPServer'; Expected = 'http_server' }
        @{ Case = 'Snake'; Text = 'myBase64Value'; Expected = 'my_base64_value' }
        @{ Case = 'Kebab'; Text = 'Hello_World foo'; Expected = 'hello-world-foo' }
        @{ Case = 'Kebab'; Text = 'parseHTTPResponse'; Expected = 'parse-http-response' }
        @{ Case = 'Snake'; Text = 'version2beta'; Expected = 'version2beta' }
        @{ Case = 'Snake'; Text = 'Base64Value'; Expected = 'base64_value' }
        @{ Case = 'Snake'; Text = 'sha256sum'; Expected = 'sha256sum' }
        @{ Case = 'Snake'; Text = "`u{6771}`u{4EAC}2024 plan"; Expected = "`u{6771}`u{4EAC}2024_plan" }
        @{ Case = 'Snake'; Text = "cafe`u{0301} bar"; Expected = "cafe`u{0301}_bar" }
        @{ Case = 'Snake'; Text = "`u{01C5}uro sign"; Expected = "`u{01C6}uro_sign" }
        @{ Case = 'Pascal'; Text = "`u{01C6}uro sign"; Expected = "`u{01C5}uroSign" }
        @{ Case = 'Kebab'; Text = "ma`u{00F1}anaTomorrow"; Expected = "ma`u{00F1}ana-tomorrow" }
        @{ Case = 'Sentence'; Text = '"HELLO." hOW ARE YOU? (yes.) no'; Expected = '"Hello." How are you? (Yes.) No' }
        @{ Case = 'Snake'; Text = "`u{20000} plan"; Expected = "`u{20000}_plan" }
        @{ Case = 'Kebab'; Text = "foo`u{10400}`u{10428}r"; Expected = "foo-`u{10428}`u{10428}r" }
        @{ Case = 'Snake'; Text = "hello`u{1F600}world"; Expected = 'hello_world' }
        @{ Case = 'Sentence'; Text = "hi. `u{10428}ELLO"; Expected = "Hi. `u{10400}ello" }
        @{ Case = 'Sentence'; Text = 'THE PRICE IS 1.5 DOLLARS.'; Expected = 'The price is 1.5 dollars.' }
        @{ Case = 'Sentence'; Text = "`u{1F600} HELLO. `u{1F600} WORLD"; Expected = "`u{1F600} Hello. `u{1F600} World" }
        @{ Case = 'Sentence'; Text = "REALLY?! `u{1F600}`u{10428}ELLO"; Expected = "Really?! `u{1F600}`u{10400}ello" }
        @{ Case = 'Sentence'; Text = "A$([char]0xD800) B. C"; Expected = "A$([char]0xD800) b. C" }
    ) {
        ConvertTo-TextCase -InputObject $Text -Case $Case | Should -BeExactly $Expected
    }

    It 'defaults to Proper' {
        ConvertTo-TextCase -InputObject 'JOHN SMITH' | Should -BeExactly 'John Smith'
    }

    It 'takes the text and case positionally' {
        ConvertTo-TextCase -InputObject 'hello world' -Case Snake | Should -BeExactly 'hello_world'
    }

    It 'converts each piped value' {
        $result = @('first one', 'SECOND_ONE', 'thirdOne' | ConvertTo-TextCase -Case Kebab)
        $result | Should -HaveCount 3
        $result | Should -BeExactly @('first-one', 'second-one', 'third-one')
    }

    It 'returns a string and an empty string for an empty string' {
        ConvertTo-TextCase -InputObject 'abc' | Should -BeOfType [string]
        ConvertTo-TextCase -InputObject '' -Case Camel | Should -BeExactly ''
    }

    It 'converts non-string input by its string form' {
        ConvertTo-TextCase -InputObject 42 -Case Snake | Should -BeExactly '42'
    }

    It 'does not change the variable it was given' {
        $original = 'JOHN SMITH'
        $null = ConvertTo-TextCase -InputObject $original -Case Lower
        $original | Should -BeExactly 'JOHN SMITH'
    }

    It 'uses the casing rules of -Culture' {
        if (-not (Test-CultureData -Name 'tr-TR')) {
            Set-ItResult -Skipped -Because 'this host has no tr-TR culture data (globalization-invariant mode)'
            return
        }
        ConvertTo-TextCase -InputObject 'i' -Case Upper -Culture 'tr-TR' | Should -BeExactly ([string][char]0x0130)
        ConvertTo-TextCase -InputObject 'i' -Case Upper -Culture 'en-US' | Should -BeExactly 'I'
    }

    It 'rejects an unknown case and a null input' {
        { ConvertTo-TextCase -InputObject 'a' -Case Bogus } | Should -Throw
        { ConvertTo-TextCase -InputObject $null } | Should -Throw -ExceptionType ([System.Management.Automation.ParameterBindingException])
    }

    It 'does not load the Microsoft.VisualBasic assembly' {
        (Get-Item -Path Function:\ConvertTo-TextCase).ScriptBlock.ToString() | Should -Not -Match 'VisualBasic'
    }
}

Describe 'Set-ProperCase' {
    It 'converts to proper case' -ForEach @(
        @{ Text = 'JOHN SMITH'; Expected = 'John Smith' }
        @{ Text = 'hello world'; Expected = 'Hello World' }
        @{ Text = 'mIxEd cAsE wOrDs'; Expected = 'Mixed Case Words' }
        @{ Text = 'route 66 east'; Expected = 'Route 66 East' }
    ) {
        Set-ProperCase -InputString $Text | Should -BeExactly $Expected
    }

    It 'takes the text positionally' {
        Set-ProperCase 'JOHN SMITH' | Should -BeExactly 'John Smith'
    }

    It 'converts each piped value' {
        $result = @('first one', 'SECOND ONE' | Set-ProperCase)
        $result | Should -BeExactly @('First One', 'Second One')
    }

    It 'has a mandatory InputString that accepts pipeline input' {
        $attribute = (Get-Command -Name Set-ProperCase).Parameters['InputString'].Attributes |
            Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] }
        $attribute.Mandatory | Should -BeTrue
        $attribute.ValueFromPipeline | Should -BeTrue
    }

    It 'rejects a null InputString' {
        { Set-ProperCase -InputString $null } | Should -Throw -ExceptionType ([System.Management.Automation.ParameterBindingException])
    }

    It 'is a thin wrapper that calls ConvertTo-TextCase -Case Proper' {
        $ast = (Get-Item -Path Function:\Set-ProperCase).ScriptBlock.Ast
        $calls = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true))
        $calls | Should -HaveCount 1
        "$($calls[0])" | Should -BeExactly 'ConvertTo-TextCase -InputObject $InputString -Case Proper'
    }
}

Describe 'ConvertTo-TextCase.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] -and "$_" -ne 'Set-StrictMode -Version 3.0' })
        $script:Functions = @($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] }).Name
    }

    It 'only defines ConvertTo-TextCase and Set-ProperCase and runs nothing else' {
        $script:Top | Should -BeNullOrEmpty
        $script:Functions | Should -BeExactly @('ConvertTo-TextCase', 'Set-ProperCase')
    }
}
