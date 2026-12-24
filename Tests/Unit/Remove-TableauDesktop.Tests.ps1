Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

Describe 'Remove-TableauDesktop' {
    It 'URL-decodes the uninstaller path' {
        Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }

        Remove-TableauDesktop -UninstallString 'C%3A%5CProgram%20Files%5CTableau%5Cuninstall.exe'

        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'C:\Program Files\Tableau\uninstall.exe' }
    }

    It 'removes a trailing " /modify" from the uninstaller path' {
        Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }

        Remove-TableauDesktop -UninstallString 'C:\Program Files\Tableau\uninstall.exe /modify'

        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'C:\Program Files\Tableau\uninstall.exe' }
    }

    It 'starts the uninstaller silently with /uninstall /quiet, hidden, and waits' {
        Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }

        Remove-TableauDesktop -UninstallString 'C:\Program Files\Tableau\uninstall.exe'

        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
            $ArgumentList -eq '/uninstall /quiet' -and $WindowStyle -eq 'Hidden' -and $Wait -and $PassThru
        }
    }

    It 'accepts the uninstaller positionally' {
        Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }

        Remove-TableauDesktop 'C:\Program Files\Tableau\uninstall.exe'

        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { $FilePath -eq 'C:\Program Files\Tableau\uninstall.exe' }
    }

    It 'reports success and no error for exit code <Code>' -TestCases @(
        @{ Code = 0 }
        @{ Code = 1605 }
        @{ Code = 3010 }
    ) {
        Mock Start-Process { [pscustomobject]@{ ExitCode = $Code } }

        $result = Remove-TableauDesktop -UninstallString 'C:\Program Files\Tableau\uninstall.exe' -ErrorVariable errorRecords 2>$null

        $result | Should -Be 'Removed Tableau Desktop'
        $errorRecords.Count | Should -Be 0
    }

    It 'reports one error for a non-success exit code' {
        Mock Start-Process { [pscustomobject]@{ ExitCode = 1618 } }

        Remove-TableauDesktop -UninstallString 'C:\Program Files\Tableau\uninstall.exe' -ErrorVariable errorRecords 2>$null

        $errorRecords.Count | Should -Be 1
        $errorRecords[0].Exception.Message | Should -Be 'The Tableau Desktop uninstaller failed with exit code 1618.'
    }

    It 'reports one error when Start-Process returns no process' {
        Mock Start-Process { }

        Remove-TableauDesktop -UninstallString 'C:\Program Files\Tableau\uninstall.exe' -ErrorVariable errorRecords 2>$null

        $errorRecords.Count | Should -Be 1
        $errorRecords[0].Exception.Message | Should -Be 'The Tableau Desktop uninstaller could not be started.'
    }

    It 'reports why the uninstaller could not be started' {
        Mock Start-Process { throw 'file not found' }

        Remove-TableauDesktop -UninstallString 'C:\missing.exe' -ErrorVariable errorRecords 2>$null

        $errorRecords[-1].Exception.Message | Should -Be 'The Tableau Desktop uninstaller could not be started. file not found'
    }

    It 'still reports the failure once when the caller sets ErrorActionPreference to Stop: <Case>' -TestCases @(
        @{ Case = 'failing exit code'; Start = { [pscustomobject]@{ ExitCode = 1618 } }; Message = 'The Tableau Desktop uninstaller failed with exit code 1618.' }
        @{ Case = 'failed start'; Start = { throw 'file not found' }; Message = 'The Tableau Desktop uninstaller could not be started. file not found' }
    ) {
        $ErrorActionPreference = 'Stop'
        Mock Start-Process $Start

        Remove-TableauDesktop -UninstallString 'C:\x.exe' -ErrorVariable errorRecords 2>$null

        # A terminating error that was caught still lands in the caller's error variable under
        # $ErrorActionPreference = 'Stop', so count only the function's own failure report.
        @($errorRecords | Where-Object { $_.Exception.Message -eq $Message }).Count | Should -Be 1
    }

    It 'changes nothing under -WhatIf' {
        Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }

        Remove-TableauDesktop -UninstallString 'C:\Program Files\Tableau\uninstall.exe' -WhatIf *> $null

        Should -Invoke Start-Process -Times 0 -Exactly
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

Describe 'Remove-TableauDesktop.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'declares the uninstaller as a mandatory positional parameter of every parameter set' {
        $parameter = @($ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'UninstallString' })
        $parameter.Count | Should -Be 1
        $attributes = @($parameter[0].Attributes | Where-Object { $_.TypeName.Name -eq 'Parameter' })
        $attributes.Count | Should -Be 1
        @($attributes[0].NamedArguments | Where-Object { $_.ArgumentName -eq 'Position' })[0].Argument.Extent.Text | Should -Be '0'
        @($attributes[0].NamedArguments | Where-Object { $_.ArgumentName -eq 'Mandatory' }).Count | Should -Be 1
        # No ParameterSetName means the parameter belongs to every set, Local included.
        @($attributes[0].NamedArguments | Where-Object { $_.ArgumentName -eq 'ParameterSetName' }).Count | Should -Be 0
    }

    It 'runs Remove-TableauDesktop with the argument in a local run and counts its errors' {
        $tryAst = @($script:Top | Where-Object { $_ -is [System.Management.Automation.Language.TryStatementAst] })
        $tryAst.Count | Should -Be 1
        $local = @($tryAst[0].Body.Statements | Where-Object { $_ -is [System.Management.Automation.Language.IfStatementAst] })
        $local.Count | Should -Be 1
        "$($local[0].Clauses[0].Item1)" | Should -BeExactly '$PSCmdlet.ParameterSetName -eq ''Local'''
        "$($local[0].Clauses[0].Item2.Statements)" | Should -Match 'Remove-TableauDesktop -UninstallString \$UninstallString -ErrorVariable localErrors'
    }

    It 'sets $global:LASTEXITCODE before rethrowing, and ends with exit $exitCode' {
        "$($script:Top[-1])" | Should -BeExactly 'exit $exitCode'
        $catch = @($script:Top | Where-Object { $_ -is [System.Management.Automation.Language.TryStatementAst] })[0].CatchClauses[0]
        $catchText = "$($catch.Body.Statements)"
        $catchText | Should -Match '\$global:LASTEXITCODE = \$exitCode'
        $catchText | Should -Match 'throw'
    }
}

Describe 'Remove-TableauDesktop.ps1 exit code' {
    It 'is <Expected> and reports "<Error>" when <Case>' -ForEach @(
        @{ Case = 'the uninstall succeeded with exit code 0'; Exit = 0; StartThrows = $false; Expected = 0; Error = '' }
        @{ Case = 'the uninstall succeeded with exit code 1605'; Exit = 1605; StartThrows = $false; Expected = 0; Error = '' }
        @{ Case = 'the uninstall succeeded with exit code 3010'; Exit = 3010; StartThrows = $false; Expected = 0; Error = '' }
        @{ Case = 'the uninstaller failed'; Exit = 1618; StartThrows = $false; Expected = 1; Error = 'The Tableau Desktop uninstaller failed with exit code 1618.' }
        @{ Case = 'the uninstaller could not start'; Exit = 0; StartThrows = $true; Expected = 1; Error = 'The Tableau Desktop uninstaller could not be started. file not found' }
    ) {
        # A child process, as a pwsh -File caller would see it: Start-Process is a stand-in
        # function, and the exit code comes from the script's exit, not from a host call.
        # The child's values have unique names: called from inside the script, a stand-in
        # variable resolves through the script's scope first, where $exitCode would shadow
        # a $ExitCode.
        $child = Join-Path -Path $TestDrive -ChildPath 'exitcode.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Script, [int]$ChildExitCode, [switch]$ChildStartThrows)
function Start-Process {
    if ($ChildStartThrows) { throw 'file not found' }
    [pscustomobject]@{ ExitCode = $ChildExitCode }
}
$null = & $Script 'C:\Tableau\uninstall.exe'
$message = ''
if ($Error.Count -gt 0) { $message = $Error[0].Exception.Message }
"code $LASTEXITCODE error $message"
'@
        $output = & (Get-Process -Id $PID).Path -NoProfile -File $child $script:ScriptPath $Exit -ChildStartThrows:$StartThrows
        $output | Should -Be "code $Expected error $Error"
    }

    It 'is 0 under -WhatIf' {
        $child = Join-Path -Path $TestDrive -ChildPath 'whatif.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Script)
function Start-Process { [pscustomobject]@{ ExitCode = 1618 } }
$null = & $Script 'C:\Tableau\uninstall.exe' -WhatIf
"code $LASTEXITCODE"
'@
        $output = & (Get-Process -Id $PID).Path -NoProfile -File $child $script:ScriptPath
        # The WhatIf preview goes through the host, so it lands in the child's console output;
        # the exit code is the contract under test.
        @($output | Where-Object { $_ -like 'code *' }) | Should -Be @('code 0')
    }

    It 'is 1 when the caller sets $ErrorActionPreference to Stop' {
        $child = Join-Path -Path $TestDrive -ChildPath 'stop.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Script)
$ErrorActionPreference = 'Stop'
function Start-Process { [pscustomobject]@{ ExitCode = 1618 } }
$null = & $Script 'C:\Tableau\uninstall.exe'
"code $LASTEXITCODE"
'@
        $output = & (Get-Process -Id $PID).Path -NoProfile -File $child $script:ScriptPath
        $output | Should -Be 'code 1'
    }

    It 'is 1 when the caller passes -ErrorAction SilentlyContinue' {
        $child = Join-Path -Path $TestDrive -ChildPath 'silenced.ps1'
        Set-Content -LiteralPath $child -Value @'
param($Script)
function Start-Process { [pscustomobject]@{ ExitCode = 1618 } }
$null = & $Script 'C:\Tableau\uninstall.exe' -ErrorAction SilentlyContinue
"code $LASTEXITCODE"
'@
        $output = & (Get-Process -Id $PID).Path -NoProfile -File $child $script:ScriptPath
        $output | Should -Be 'code 1'
    }
}

Describe 'Remove-TableauDesktop.ps1 started with pwsh -File' {
    It 'exits 1 and says why when the uninstaller cannot start, without the RemoteTarget module' {
        # A copy with no Modules folder beside it: importing the module would fail.
        $localCopy = Join-Path -Path $TestDrive -ChildPath 'local.ps1'
        Copy-Item -LiteralPath $script:ScriptPath -Destination $localCopy
        $missing = Join-Path -Path $TestDrive -ChildPath 'no-such-uninstaller.exe'
        $output = (& (Get-Process -Id $PID).Path -NoProfile -File $localCopy $missing *>&1) -join "`n"
        $LASTEXITCODE | Should -Be 1
        $output | Should -Match 'could not be started'
    }
}

Describe 'Remove-TableauDesktop.ps1 exit code for targets' {
    It 'is <Expected> when <Case>' -ForEach @(
        @{ Case = 'every target worked'; Fail = $false; Action = 'SilentlyContinue'; Expected = 0 }
        @{ Case = 'a target failed'; Fail = $true; Action = 'SilentlyContinue'; Expected = 1 }
        @{ Case = 'a target failed and -ErrorAction is Ignore'; Fail = $true; Action = 'Ignore'; Expected = 1 }
    ) {
        Mock Import-Module { }
        $failTarget = $Fail
        function Invoke-ScriptOnTarget {
            [CmdletBinding()]
            param($ScriptBlock, $ArgumentList, $BoundParameters)
            $null = $ScriptBlock, $ArgumentList, $BoundParameters
            if ($failTarget) { Write-Error -Message 'cannot connect' }
        }
        & $script:ScriptPath -ComputerName 'PC01' -UninstallString 'C:\Tableau\uninstall.exe' -ErrorAction $Action # the exit code is the result here
        $LASTEXITCODE | Should -Be $Expected
    }

    It 'is 1, and the error still reaches the caller, when the RemoteTarget module is missing' {
        Mock Import-Module { throw 'module missing' } -ParameterFilter { $Name -like '*RemoteTarget.psd1' }
        $global:LASTEXITCODE = 0 # left over from an earlier command
        { & $script:ScriptPath -ComputerName 'PC01' -UninstallString 'C:\Tableau\uninstall.exe' } | Should -Throw '*module missing*'
        $LASTEXITCODE | Should -Be 1
    }
}

Describe 'Remove-TableauDesktop -Confirm without a console' {
    It 'changes nothing when the confirmation cannot be asked, with -ErrorAction <Action>' -ForEach @(
        @{ Action = 'Continue'; Reported = $true }
        @{ Action = 'Stop'; Reported = $true }
        @{ Action = 'SilentlyContinue'; Reported = $false }
        @{ Action = 'Ignore'; Reported = $false }
    ) {
        # A non-interactive child cannot prompt, so ShouldProcess throws. The stand-ins record any change.
        $child = Join-Path -Path $TestDrive -ChildPath 'unpromptable.ps1'
        $marker = Join-Path -Path $TestDrive -ChildPath 'changes.txt'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script, $Marker, $Action)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function Start-Process { Add-Content -LiteralPath $Marker -Value 'Start-Process' -Confirm:$false }
Remove-TableauDesktop -UninstallString 'C:\Tableau\uninstall.exe' -Confirm -ErrorAction $Action
'@
        $shell = (Get-Process -Id $PID).Path
        $output = (& $shell -NoProfile -NonInteractive -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath $marker $Action *>&1) -join "`n"
        Test-Path -LiteralPath $marker | Should -BeFalse
        $LASTEXITCODE -ne 0 | Should -Be $Reported
        $output -match 'NonInteractive' | Should -Be $Reported
    }
}
