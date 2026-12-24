Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}
Describe 'Get-OfficeLanguagePackAction' {
    It 'returns <Expected> when the uninstall key exists is <Exists>' -ForEach @(
        @{ Exists = $true; Expected = 'Remove' }
        @{ Exists = $false; Expected = 'Add' }
    ) {
        Mock Test-Path { $Exists }
        Get-OfficeLanguagePackAction -Language 'fr-fr' | Should -Be $Expected
        Should -Invoke Test-Path -Times 1 -Exactly -ParameterFilter {
            $LiteralPath -eq ('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall' + [System.IO.Path]::DirectorySeparatorChar + 'O365ProPlusRetail - fr-fr')
        }
    }
}
Describe 'ConvertTo-OfficeLanguagePackConfigurationXml' {
    It 'builds a valid <Action> configuration' -ForEach @(
        @{ Action = 'Add' }
        @{ Action = 'Remove' }
    ) {
        [xml]$xml = ConvertTo-OfficeLanguagePackConfigurationXml -Action $Action -Language 'fr-fr'
        $node = $xml.SelectSingleNode("/Configuration/$Action")
        $node | Should -Not -BeNullOrEmpty
        $node.OfficeClientEdition | Should -Be '64'
        $node.SelectSingleNode('Product').ID | Should -Be 'LanguagePack'
        $node.SelectSingleNode('Product/Language').ID | Should -Be 'fr-fr'
        $node.SelectSingleNode('Property').Name | Should -Be 'FORCEAPPSHUTDOWN'
        $node.SelectSingleNode('Property').Value | Should -Be 'TRUE'
        $xml.SelectSingleNode('/Configuration/Display').Level | Should -Be 'Full'
        $xml.SelectSingleNode('/Configuration/Display').AcceptEULA | Should -Be 'True'
        $other = if ($Action -eq 'Add') { 'Remove' } else { 'Add' }
        $xml.SelectSingleNode("/Configuration/$other") | Should -BeNullOrEmpty
    }
}
Describe 'Invoke-OfficeLanguagePackSetup' {
    BeforeEach {
        $script:Directory = Join-Path -Path $TestDrive -ChildPath "Office Dir $([guid]::NewGuid())"
        $null = New-Item -ItemType Directory -Path $script:Directory -Force
        $script:ConfigPath = Join-Path -Path $script:Directory -ChildPath 'configure.xml'
        $script:SetupPath = Join-Path -Path $script:Directory -ChildPath 'setup.exe'
        Mock Start-Process {
            $script:Started = [pscustomobject]@{ FilePath = $FilePath; ArgumentList = $ArgumentList; Wait = $Wait; NoNewWindow = $NoNewWindow }
        }
        Push-Location -LiteralPath $script:Directory
    }
    AfterEach {
        Pop-Location
    }
    It 'writes a valid <Action> configure.xml and runs setup.exe with a quoted path' -ForEach @(
        @{ Exists = $false; Action = 'Add'; Language = 'fr-fr' }
        @{ Exists = $true; Action = 'Remove'; Language = 'de-de' }
    ) {
        Mock Test-Path { $Exists }
        Invoke-OfficeLanguagePackSetup -Language $Language
        [xml]$xml = Get-Content -LiteralPath $script:ConfigPath -Raw
        $xml.SelectSingleNode("/Configuration/$Action/Product/Language").ID | Should -Be $Language
        $xml.SelectSingleNode('/Configuration/Display').Level | Should -Be 'Full'
        $script:Started.FilePath | Should -Be $script:SetupPath
        $script:Started.ArgumentList | Should -Be "/configure `"$script:ConfigPath`""
        ($script:Started.Wait -and $script:Started.NoNewWindow) | Should -BeTrue
        $bytes = [System.IO.File]::ReadAllBytes($script:ConfigPath)
        $expected = [System.Text.Encoding]::UTF8.GetBytes('<Configuration>')
        $bytes[0..($expected.Length - 1)] | Should -Be $expected
    }
    It 'writes nothing and starts nothing under -WhatIf' {
        Mock Test-Path { $false }
        Invoke-OfficeLanguagePackSetup -Language 'fr-fr' -WhatIf
        [System.IO.File]::Exists($script:ConfigPath) | Should -BeFalse
        Should -Invoke Start-Process -Times 0 -Exactly
    }
}
Describe 'Test-ConsoleNeeded' {
    It 'is <Expected> with <Name>' -ForEach @(
        @{ Name = 'no switch'; Confirm = 'High'; WhatIf = $false; Expected = $false }
        @{ Name = 'prompts turned off'; Confirm = 'None'; WhatIf = $false; Expected = $false }
        @{ Name = '-Confirm'; Confirm = 'Low'; WhatIf = $false; Expected = $true }
        @{ Name = 'a Medium confirm preference'; Confirm = 'Medium'; WhatIf = $false; Expected = $true }
        @{ Name = '-WhatIf'; Confirm = 'High'; WhatIf = $true; Expected = $true }
    ) {
        # These switches stop Set-Variable from obeying the preference being set.
        Set-Variable -Name ConfirmPreference -Value $Confirm -WhatIf:$false -Confirm:$false
        Set-Variable -Name WhatIfPreference -Value $WhatIf -WhatIf:$false -Confirm:$false
        Test-ConsoleNeeded | Should -Be $Expected
    }
}
Describe 'Invoke-OfficeLanguagePackDialog.ps1' {
    It 'hides the console only when it is not needed' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $hide = @($ast.FindAll({ "$($args[0])" -match '^\[Console\.Window\]::ShowWindow\(' -and $args[0] -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true))
        $hide.Count | Should -Be 1
        $parent = $hide[0].Parent
        while ($parent -and $parent -isnot [System.Management.Automation.Language.IfStatementAst]) { $parent = $parent.Parent }
        "$($parent.Clauses[0].Item1)" | Should -Be '-not (Test-ConsoleNeeded)'
    }
    It 'calls the dialog function at the bottom' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
        "$($top[-1])" | Should -BeExactly 'try { Invoke-OfficeLanguagePackDialog } catch { $PSCmdlet.ThrowTerminatingError($_) }'
    }
}

Describe 'Invoke-OfficeLanguagePackSetup -Confirm without a console' {
    It 'exits nonzero and changes nothing when the confirmation cannot be asked' {
        # A non-interactive child cannot prompt, so ShouldProcess throws. The stand-ins record any change.
        $child = Join-Path -Path $TestDrive -ChildPath 'unpromptable.ps1'
        $marker = Join-Path -Path $TestDrive -ChildPath 'changes.txt'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script, $Marker)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function Get-OfficeLanguagePackAction { 'Add' }
function Out-File { Add-Content -LiteralPath $Marker -Value 'Out-File' -Confirm:$false }
function Start-Process { Add-Content -LiteralPath $Marker -Value 'Start-Process' -Confirm:$false }
Invoke-OfficeLanguagePackSetup -Language 'de-de' -Confirm
'@
        $shell = (Get-Process -Id $PID).Path
        $output = (& $shell -NoProfile -NonInteractive -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath $marker *>&1) -join "`n"
        $LASTEXITCODE | Should -Not -Be 0
        $output | Should -Match 'NonInteractive'
        Test-Path -LiteralPath $marker | Should -BeFalse
    }
}

Describe 'A refusal stops the whole script under SilentlyContinue (#346)' {
    BeforeAll {
        # A throw outside a try does not stop a script under -ErrorAction SilentlyContinue, so a
        # Pester test (which runs inside a try) cannot prove the guard. Run the whole script at the
        # top level of a non-interactive child process; stand-ins make the refusal happen on any
        # platform and print a marker when the code after the refusal runs.
        $script:Shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    }

    It 'stops at the refusal and reports it (SilentlyContinue by <_>)' -ForEach @('Parameter', 'Preference') {
        $mode = $_
        # A stand-in for the Windows Forms load in the dialog function the script calls at the
        # bottom. New-Object prints the marker if execution carries on past the throw.
        $setup = @'
function global:Add-Type { throw 'Stand-in: Windows Forms is not available.' }
function global:New-Object { [Console]::Out.WriteLine('CARRIED-ON') }
'@
        $refusal = 'Stand-in: Windows Forms is not available'
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $root
        # A copy with a marker line after the script's last statement: reaching it means the guard
        # did not stop the script.
        $copy = Join-Path -Path $root -ChildPath 'Invoke-OfficeLanguagePackDialog.ps1'
        [System.IO.File]::WriteAllText($copy, ([System.IO.File]::ReadAllText($script:ScriptPath) + "`n[Console]::Out.WriteLine('CARRIED-ON')`n"))
        $scriptPath = $copy -replace "'", "''"
        $arguments = '-Confirm'
        $call = if ($mode -eq 'Parameter') {
            "& '$scriptPath' $arguments -ErrorAction SilentlyContinue"
        } else {
            "`$ErrorActionPreference = 'SilentlyContinue'`n& '$scriptPath' $arguments"
        }
        # No try around the call: inside one, a throw would always stop and the test would prove nothing.
        $child = Join-Path -Path $root -ChildPath 'child.ps1'
        Set-Content -LiteralPath $child -Value @"
$setup
`$Error.Clear()
$call
[Console]::Out.WriteLine("ERROR:`$(`$Error[0])")
"@
        $ErrorActionPreference = 'Continue'
        $output = @(& $script:Shell -NoProfile -NonInteractive -File $child 2>&1) -join "`n"

        $output | Should -Not -Match 'CARRIED-ON'
        # The refusal is the last error: nothing ran after it to add another.
        $output | Should -Match "(?m)^ERROR:.*($refusal)"
    }
}
