Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

Describe 'Remove-TableauDesktop' {
    It 'URL-decodes the uninstaller path' {
        Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }
        Mock Invoke-TableauDesktopFailure { }

        Remove-TableauDesktop -UninstallString 'C%3A%5CProgram%20Files%5CTableau%5Cuninstall.exe'

        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'C:\Program Files\Tableau\uninstall.exe' }
    }

    It 'removes a trailing " /modify" from the uninstaller path' {
        Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }
        Mock Invoke-TableauDesktopFailure { }

        Remove-TableauDesktop -UninstallString 'C:\Program Files\Tableau\uninstall.exe /modify'

        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'C:\Program Files\Tableau\uninstall.exe' }
    }

    It 'starts the uninstaller silently with /uninstall /quiet, hidden, and waits' {
        Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }
        Mock Invoke-TableauDesktopFailure { }

        Remove-TableauDesktop -UninstallString 'C:\Program Files\Tableau\uninstall.exe'

        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
            $ArgumentList -eq '/uninstall /quiet' -and $WindowStyle -eq 'Hidden' -and $Wait -and $PassThru
        }
    }

    It 'accepts the uninstaller positionally' {
        Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }
        Mock Invoke-TableauDesktopFailure { }

        Remove-TableauDesktop 'C:\Program Files\Tableau\uninstall.exe'

        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'C:\Program Files\Tableau\uninstall.exe' }
    }

    It 'reports success and no failure for exit code <Code>' -TestCases @(
        @{ Code = 0 }
        @{ Code = 1605 }
        @{ Code = 3010 }
    ) {
        Mock Start-Process { [pscustomobject]@{ ExitCode = $Code } }
        Mock Invoke-TableauDesktopFailure { }

        $result = Remove-TableauDesktop -UninstallString 'C:\Program Files\Tableau\uninstall.exe'

        $result | Should -Be 'Removed Tableau Desktop'
        Should -Invoke Invoke-TableauDesktopFailure -Times 0 -Exactly
    }

    It 'signals failure and reports it for a non-success exit code' {
        Mock Start-Process { [pscustomobject]@{ ExitCode = 1618 } }
        Mock Invoke-TableauDesktopFailure { }

        Remove-TableauDesktop -UninstallString 'C:\Program Files\Tableau\uninstall.exe' -ErrorVariable errorRecords 2>$null

        Should -Invoke Invoke-TableauDesktopFailure -Times 1 -Exactly
        $errorRecords.Count | Should -Be 1
        $errorRecords[0].Exception.Message | Should -Be 'The Tableau Desktop uninstaller failed with exit code 1618.'
    }

    It 'signals failure when Start-Process returns no process' {
        Mock Start-Process { }
        Mock Invoke-TableauDesktopFailure { }

        Remove-TableauDesktop -UninstallString 'C:\Program Files\Tableau\uninstall.exe' -ErrorVariable errorRecords 2>$null

        Should -Invoke Invoke-TableauDesktopFailure -Times 1 -Exactly
        $errorRecords.Count | Should -Be 1
        $errorRecords[0].Exception.Message | Should -Be 'The Tableau Desktop uninstaller could not be started.'
    }

    It 'reports why the uninstaller could not be started' {
        Mock Start-Process { throw 'file not found' }
        Mock Invoke-TableauDesktopFailure { }

        Remove-TableauDesktop -UninstallString 'C:\missing.exe' -ErrorVariable errorRecords 2>$null

        Should -Invoke Invoke-TableauDesktopFailure -Times 1 -Exactly
        $errorRecords[-1].Exception.Message | Should -Be 'The Tableau Desktop uninstaller could not be started. file not found'
    }

    It 'still signals failure when the caller sets ErrorActionPreference to Stop: <Case>' -TestCases @(
        @{ Case = 'failing exit code'; Start = { [pscustomobject]@{ ExitCode = 1618 } } }
        @{ Case = 'failed start'; Start = { throw 'file not found' } }
    ) {
        $ErrorActionPreference = 'Stop'
        Mock Start-Process $Start
        Mock Invoke-TableauDesktopFailure { }

        { Remove-TableauDesktop -UninstallString 'C:\x.exe' 2>$null } | Should -Not -Throw

        Should -Invoke Invoke-TableauDesktopFailure -Times 1 -Exactly
    }

    It 'changes nothing under -WhatIf' {
        Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }
        Mock Invoke-TableauDesktopFailure { }

        Remove-TableauDesktop -UninstallString 'C:\Program Files\Tableau\uninstall.exe' -WhatIf *> $null

        Should -Invoke Start-Process -Times 0 -Exactly
        Should -Invoke Invoke-TableauDesktopFailure -Times 0 -Exactly
    }
}

Describe 'Remove-TableauDesktop -Confirm' {
    It 'asks once under -Confirm, and the answer <Answer> gives: <Expected>' -ForEach @(
        @{ Answer = 'N'; Expected = '' }
        @{ Answer = 'Y'; Expected = 'start-process' }
    ) {
        $child = Join-Path -Path $TestDrive -ChildPath "confirm-$Answer.ps1"
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function Start-Process {
    [CmdletBinding(SupportsShouldProcess)]
    param($FilePath, $ArgumentList, $WindowStyle, [switch]$Wait, [switch]$PassThru)
    if ($PSCmdlet.ShouldProcess($FilePath)) {
        [Console]::WriteLine('CALL:start-process')
        [pscustomobject]@{ ExitCode = 0 }
    }
}
Remove-TableauDesktop -UninstallString 'C:\Program Files\Tableau\uninstall.exe' -Confirm
'@
        $shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        $output = @($Answer, 'N', 'N', 'N' | & $shell -NoProfile -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath) -join "`n"
        # Only the first answer can be yes, so a second prompt would drop a call from this list.
        ([regex]::Matches($output, 'CALL:([\w-]+)') | ForEach-Object { $_.Groups[1].Value }) -join ',' | Should -Be $Expected
    }
}

Describe 'RemoveTableauDesktop.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'declares the uninstaller as a positional parameter' {
        $parameter = @($ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'UninstallString' })
        $parameter.Count | Should -Be 1
        $position = @($parameter[0].Attributes |
                Where-Object { $_.TypeName.Name -eq 'Parameter' } |
                ForEach-Object { $_.NamedArguments } |
                Where-Object { $_.ArgumentName -eq 'Position' })
        $position[0].Argument.Extent.Text | Should -Be '0'
    }

    It 'ends by running Remove-TableauDesktop with the argument' {
        "$($script:Top[-1])" | Should -BeExactly 'Remove-TableauDesktop -UninstallString $UninstallString'
    }
}

Describe 'Remove-TableauDesktop -Confirm without a console' {
    It 'exits nonzero and changes nothing when the confirmation cannot be asked' {
        # A non-interactive child cannot prompt, so ShouldProcess throws. The stand-ins record any change.
        $child = Join-Path -Path $TestDrive -ChildPath 'unpromptable.ps1'
        $marker = Join-Path -Path $TestDrive -ChildPath 'changes.txt'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script, $Marker)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function Start-Process { Add-Content -LiteralPath $Marker -Value 'Start-Process' -Confirm:$false }
Remove-TableauDesktop -UninstallString 'C:\Tableau\uninstall.exe' -Confirm
'@
        $shell = (Get-Process -Id $PID).Path
        $output = (& $shell -NoProfile -NonInteractive -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath $marker *>&1) -join "`n"
        $LASTEXITCODE | Should -Not -Be 0
        $output | Should -Match 'NonInteractive'
        Test-Path -LiteralPath $marker | Should -BeFalse
    }
}
