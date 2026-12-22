Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}
Describe 'Get-PowerShellType' {
    It 'reports the branch of the running platform' {
        $expected = if ($IsLinux) { 'CoreLinux' } elseif ($IsMacOS) { 'CoreMacOS' } else { 'CoreWindows' }
        Get-PowerShellType | Should -Be $expected
    }
    It 'writes the edition, version and OS with -Verbose' {
        $messages = Get-PowerShellType -Verbose 4>&1 |
            Where-Object { $_ -is [System.Management.Automation.VerboseRecord] } |
            ForEach-Object Message
        $messages | Should -Match 'Core'
        $messages | Should -Match ([regex]::Escape($PSVersionTable.PSVersion.ToString()))
        $messages | Should -Match ([regex]::Escape($PSVersionTable.OS))
    }
    It 'outputs nothing when PSEdition is unknown or absent, even under strict mode' {
        $hadEdition = $PSVersionTable.ContainsKey('PSEdition')
        $savedEdition = if ($hadEdition) { $PSVersionTable['PSEdition'] } else { $null }
        try {
            $PSVersionTable['PSEdition'] = 'Unknown'
            & { Set-StrictMode -Version 3.0; Get-PowerShellType } | Should -BeNullOrEmpty
            $null = $PSVersionTable.Remove('PSEdition')
            & { Set-StrictMode -Version 3.0; Get-PowerShellType } | Should -BeNullOrEmpty
        } finally {
            if ($hadEdition) { $PSVersionTable['PSEdition'] = $savedEdition } else { $null = $PSVersionTable.Remove('PSEdition') }
        }
    }
    It 'sets strict mode inside Get-PowerShellType' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $function = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-PowerShellType' }, $true)
        $statements = @()
        foreach ($block in @($function.Body.BeginBlock, $function.Body.ProcessBlock, $function.Body.EndBlock)) {
            if ($block) { $statements += @($block.Statements) }
        }
        @($statements | Where-Object { $_.Extent.Text -match '^Set-StrictMode -Version 3\.0' }).Count | Should -Be 1
    }
}
