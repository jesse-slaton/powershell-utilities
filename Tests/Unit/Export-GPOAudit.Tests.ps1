Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    # Loaded here so the script's own import is a no-op and the environment mocks below apply to it.
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/SupportPath/SupportPath.psd1') -Force
    Register-CommandStub -Name Get-GPO -Switch All
    Register-CommandStub -Name Get-GPOReport -Parameter Guid, ReportType, Path
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
    $script:Guid1 = '11111111-1111-1111-1111-111111111111'
    $script:Guid2 = '22222222-2222-2222-2222-222222222222'
    $script:Guid3 = '33333333-3333-3333-3333-333333333333'
}

AfterAll {
    Remove-CommandStub -Name Get-GPO, Get-GPOReport
    Remove-Module -Name SupportPath -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
}

Describe 'Export-GPOAudit' {
    BeforeEach {
        $script:Output = [System.IO.Path]::Combine($TestDrive, 'gpo-export')
        $script:Reported = [System.Collections.Generic.List[object]]::new()
        Mock Get-GPO { @() }
        Mock Get-GPOReport {
            $script:Reported.Add([pscustomobject]@{ Guid = $Guid; ReportType = $ReportType; Path = $Path })
        }
    }

    It 'exports an HTML report by GPO id to the display name in OutputPath' {
        Mock Get-GPO {
            @(
                [pscustomobject]@{ Id = $script:Guid1; DisplayName = 'Default Domain Policy' }
                [pscustomobject]@{ Id = $script:Guid2; DisplayName = 'Workstation Policy' }
            )
        }

        Export-GPOAudit -OutputPath $script:Output

        $script:Reported.Count | Should -Be 2
        $script:Reported[0].Guid | Should -Be $script:Guid1
        $script:Reported[0].ReportType | Should -Be 'HTML'
        $script:Reported[0].Path | Should -Be ([System.IO.Path]::Combine($script:Output, 'Default Domain Policy.html'))
        $script:Reported[1].Guid | Should -Be $script:Guid2
        $script:Reported[1].Path | Should -Be ([System.IO.Path]::Combine($script:Output, 'Workstation Policy.html'))
    }

    It 'keeps the plain file name for an unchanged unique GPO name' {
        Mock Get-GPO { @([pscustomobject]@{ Id = $script:Guid1; DisplayName = 'Plain Name' }) }

        Export-GPOAudit -OutputPath $script:Output

        $script:Reported[0].Path | Should -BeExactly ([System.IO.Path]::Combine($script:Output, 'Plain Name.html'))
    }

    It 'requires OutputPath, so the function has no fixed folder' {
        (Get-Command Export-GPOAudit).Parameters['OutputPath'].Attributes.Where({ $_ -is [System.Management.Automation.ParameterAttribute] }).Mandatory | Should -BeTrue
    }

    It 'replaces every character invalid in Windows file names and appends the GPO id' {
        $invalidChars = @('<', '>', ':', '"', '/', '\', '|', '?', '*') + @(0..31 | ForEach-Object { [string][char]$_ })
        $gpos = @()
        $expected = @()
        for ($index = 0; $index -lt $invalidChars.Count; $index++) {
            $id = '00000000-0000-0000-0000-{0:D12}' -f ($index + 1)
            $gpos += [pscustomobject]@{ Id = $id; DisplayName = "C$index$($invalidChars[$index])" }
            $expected += [System.IO.Path]::Combine($script:Output, "C${index}_ {$id}.html")
        }
        Mock Get-GPO { $gpos }

        Export-GPOAudit -OutputPath $script:Output

        $script:Reported.Count | Should -Be $invalidChars.Count
        @($script:Reported.Path) | Should -Be $expected
    }

    It 'appends the GPO id when a name was changed even if it is otherwise unique' {
        Mock Get-GPO { @([pscustomobject]@{ Id = $script:Guid1; DisplayName = 'A:B' }) }

        Export-GPOAudit -OutputPath $script:Output

        $script:Reported[0].Path | Should -Be ([System.IO.Path]::Combine($script:Output, "A_B {$($script:Guid1)}.html"))
    }

    It 'appends the GPO id for duplicate names, ignoring case, and keeps a name that is still free' {
        Mock Get-GPO {
            @(
                [pscustomobject]@{ Id = $script:Guid1; DisplayName = 'Same' }
                [pscustomobject]@{ Id = $script:Guid2; DisplayName = 'Same' }
                [pscustomobject]@{ Id = $script:Guid3; DisplayName = 'SAME' }
                [pscustomobject]@{ Id = $script:Guid1; DisplayName = 'A:B' }
                [pscustomobject]@{ Id = $script:Guid2; DisplayName = 'A_B' }
            )
        }

        Export-GPOAudit -OutputPath $script:Output

        @($script:Reported.Path) | Should -Be @(
            [System.IO.Path]::Combine($script:Output, 'Same.html')
            [System.IO.Path]::Combine($script:Output, "Same {$($script:Guid2)}.html")
            [System.IO.Path]::Combine($script:Output, "SAME {$($script:Guid3)}.html")
            [System.IO.Path]::Combine($script:Output, "A_B {$($script:Guid1)}.html")
            [System.IO.Path]::Combine($script:Output, 'A_B.html')
        )
    }

    It 'prefixes a name Windows reserves for a device: <Name>' -ForEach @(
        @{ Name = 'CON' }
        @{ Name = 'CON.policy' }
        @{ Name = 'lpt1' }
        @{ Name = 'nul .x' }
    ) {
        Mock Get-GPO { @([pscustomobject]@{ Id = $script:Guid1; DisplayName = $Name }) }

        Export-GPOAudit -OutputPath $script:Output

        $script:Reported[0].Path | Should -BeExactly ([System.IO.Path]::Combine($script:Output, "_$Name {$($script:Guid1)}.html"))
    }

    It 'keeps a name that only starts like a device name: <Name>' -ForEach @(
        @{ Name = 'Console policy' }
        @{ Name = 'COM10' }
        @{ Name = 'COM0' }
        @{ Name = 'LPT0' }
        @{ Name = 'CON policy' }
    ) {
        Mock Get-GPO { @([pscustomobject]@{ Id = $script:Guid1; DisplayName = $Name }) }

        Export-GPOAudit -OutputPath $script:Output

        $script:Reported[0].Path | Should -BeExactly ([System.IO.Path]::Combine($script:Output, "$Name.html"))
    }

    It 'cuts long names to fit a Windows path, keeps the id and keeps them apart' {
        $long = 'x' * 255
        Mock Get-GPO {
            @(
                [pscustomobject]@{ Id = $script:Guid1; DisplayName = $long }
                [pscustomobject]@{ Id = $script:Guid2; DisplayName = $long }
            )
        }

        Export-GPOAudit -OutputPath $script:Output

        $script:Reported.Count | Should -Be 2
        $script:Reported[0].Path | Should -BeLike "*xxx {$($script:Guid1)}.html"
        $script:Reported[1].Path | Should -BeLike "*xxx {$($script:Guid2)}.html"
        foreach ($path in $script:Reported.Path) {
            $path.Length | Should -Be 259
        }
    }

    It 'cuts a name only when the path would be too long: <Length> characters' -ForEach @(
        @{ Length = 241; Cut = $false }
        @{ Length = 242; Cut = $true }
    ) {
        $name = 'x' * $Length
        Mock Get-GPO { @([pscustomobject]@{ Id = $script:Guid1; DisplayName = $name }) }

        Export-GPOAudit -OutputPath 'C:\GPOExport'

        $script:Reported[0].Path.EndsWith("{$($script:Guid1)}.html") | Should -Be $Cut
        $script:Reported[0].Path.Length | Should -BeLessOrEqual 259
    }

    It 'gives every GPO its own file when a GPO is named like one with an id appended: <Order>' -ForEach @(
        @{ Order = 'changed name first'; Reverse = $false }
        @{ Order = 'literal name first'; Reverse = $true }
    ) {
        $gpos = @(
            [pscustomobject]@{ Id = $script:Guid1; DisplayName = 'A:B' }
            [pscustomobject]@{ Id = $script:Guid2; DisplayName = "A_B {$($script:Guid1)}" }
        )
        if ($Reverse) { [array]::Reverse($gpos) }
        Mock Get-GPO { $gpos }

        Export-GPOAudit -OutputPath $script:Output

        $script:Reported.Count | Should -Be 2
        @($script:Reported.Path | Sort-Object -Unique).Count | Should -Be 2
    }

    It 'reports a failed report with the GPO name and exports the remaining GPOs' {
        $script:Failed = $script:Guid1
        Mock Get-GPO {
            @(
                [pscustomobject]@{ Id = $script:Guid1; DisplayName = 'Broken Policy' }
                [pscustomobject]@{ Id = $script:Guid2; DisplayName = 'Good Policy' }
            )
        }
        Mock Get-GPOReport {
            if ($Guid -eq $script:Failed) { throw 'cannot read the GPO' }
            $script:Reported.Add([pscustomobject]@{ Guid = $Guid; ReportType = $ReportType; Path = $Path })
        }
        $errorFile = [System.IO.Path]::Combine($TestDrive, 'gpo-error.txt')

        Export-GPOAudit -OutputPath $script:Output 2>$errorFile

        Get-Content -LiteralPath $errorFile -Raw | Should -Match 'Broken Policy'
        $script:Reported.Count | Should -Be 1
        $script:Reported[0].Guid | Should -Be $script:Guid2
    }

    It 'keeps going after a failure when $ErrorActionPreference is Stop' {
        $ErrorActionPreference = 'Stop'
        $script:Failed = $script:Guid1
        Mock Get-GPO {
            @(
                [pscustomobject]@{ Id = $script:Guid1; DisplayName = 'Broken Policy' }
                [pscustomobject]@{ Id = $script:Guid2; DisplayName = 'Good Policy' }
            )
        }
        Mock Get-GPOReport {
            if ($Guid -eq $script:Failed) { throw 'cannot read the GPO' }
            $script:Reported.Add([pscustomobject]@{ Guid = $Guid; ReportType = $ReportType; Path = $Path })
        }
        $errorFile = [System.IO.Path]::Combine($TestDrive, 'gpo-stop-error.txt')

        Export-GPOAudit -OutputPath $script:Output 2>$errorFile

        Get-Content -LiteralPath $errorFile -Raw | Should -Match 'Broken Policy'
        $script:Reported.Count | Should -Be 1
        $script:Reported[0].Guid | Should -Be $script:Guid2
    }

    It 'changes nothing under -WhatIf' {
        Mock Get-GPO { @([pscustomobject]@{ Id = $script:Guid1; DisplayName = 'Policy' }) }

        Export-GPOAudit -OutputPath $script:Output -WhatIf *> $null

        Should -Invoke Get-GPOReport -Times 0 -Exactly
        $script:Reported.Count | Should -Be 0
    }
}

Describe 'Export-GPOAudit.ps1' {
    BeforeAll {
        $script:Ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($script:Ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'declares OutputPath, with no default folder, and SupportsShouldProcess on the script' {
        $parameter = @($script:Ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'OutputPath' })
        $parameter.Count | Should -Be 1
        $parameter[0].DefaultValue | Should -BeNullOrEmpty
        $supports = @($script:Ast.ParamBlock.Attributes |
                Where-Object { $_.TypeName.Name -eq 'CmdletBinding' } |
                ForEach-Object { $_.NamedArguments } |
                Where-Object { $_.ArgumentName -eq 'SupportsShouldProcess' })
        $supports.Count | Should -Be 1
    }

    It 'ends by running Export-GPOAudit with the resolved folder' {
        "$($script:Top[-1])" | Should -BeExactly 'try { Export-GPOAudit -OutputPath (Resolve-SupportPath -Kind Support -Path $OutputPath) } catch { $PSCmdlet.ThrowTerminatingError($_) }'
    }
}

Describe 'Export-GPOAudit.ps1 output folder' {
    BeforeEach {
        # A mock body cannot read $script: variables while the script under test is running.
        Mock Get-GPO { @([pscustomobject]@{ Id = '11111111-1111-1111-1111-111111111111'; DisplayName = 'Policy' }) }
        Mock Get-GPOReport { }
        # No machine variable is set, the user TEMP is a folder that exists, and the caller is not SYSTEM.
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp 'C:\Users\bob\Temp')
        Mock Test-SystemIdentity -ModuleName SupportPath { $false }
    }

    It 'writes to -OutputPath when it is given, ahead of the machine variable' {
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp 'C:\Users\bob\Temp' -SupportPath 'D:\Machine')
        & $script:ScriptPath -OutputPath 'E:\Given'
        $expected = ([System.IO.Path]::Combine('E:\Given', 'Policy.html'))
        Should -Invoke Get-GPOReport -Times 1 -Exactly -ParameterFilter { $Path -eq $expected }
    }

    It 'writes to the machine SUPPORT_PATH when -OutputPath is omitted' {
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp 'C:\Users\bob\Temp' -SupportPath 'D:\Machine')
        & $script:ScriptPath
        $expected = ([System.IO.Path]::Combine('D:\Machine', 'Policy.html'))
        Should -Invoke Get-GPOReport -Times 1 -Exactly -ParameterFilter { $Path -eq $expected }
    }

    It 'falls back to the user TEMP, never C:\GPOExport, when neither is set' {
        & $script:ScriptPath
        $expected = ([System.IO.Path]::Combine('C:\Users\bob\Temp', 'Policy.html'))
        Should -Invoke Get-GPOReport -Times 1 -Exactly -ParameterFilter { $Path -eq $expected }
    }

    It 'falls back to the machine TEMP under SYSTEM' {
        Mock Read-EnvironmentVariable -ModuleName SupportPath (New-SupportPathEnvironmentMock -Temp 'C:\Windows\system32\config\systemprofile\Temp' -MachineTemp 'C:\Windows\TEMP')
        Mock Test-SystemIdentity -ModuleName SupportPath { $true }
        & $script:ScriptPath
        $expected = ([System.IO.Path]::Combine('C:\Windows\TEMP', 'Policy.html'))
        Should -Invoke Get-GPOReport -Times 1 -Exactly -ParameterFilter { $Path -eq $expected }
    }
}

Describe 'Export-GPOAudit -Confirm without a console' {
    It 'exits nonzero and changes nothing when the confirmation cannot be asked' {
        # A non-interactive child cannot prompt, so ShouldProcess throws. The stand-ins record any change.
        $child = Join-Path -Path $TestDrive -ChildPath 'unpromptable.ps1'
        $marker = Join-Path -Path $TestDrive -ChildPath 'changes.txt'
        Set-Content -LiteralPath $child -Value @'
param($Helpers, $Script, $Marker)
Import-Module $Helpers
. (Get-ScriptFunctionDefinition -Path $Script)
function Get-GPO { [pscustomobject]@{ DisplayName = 'Policy'; Id = [guid]::NewGuid() } }
function Get-GPOReport { Add-Content -LiteralPath $Marker -Value 'Get-GPOReport' -Confirm:$false }
Export-GPOAudit -OutputPath 'C:\GPOExport' -Confirm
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
        # top level of a non-interactive child process; the marker after the script shows whether
        # execution carried on past the refusal.
        $script:Shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    }

    It 'stops at the refusal and reports it (SilentlyContinue by <_>)' -ForEach @('Parameter', 'Preference') {
        $mode = $_
        $refusal = 'NonInteractive'
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid())
        $utilities = Join-Path -Path $root -ChildPath 'Scripts/Utilities'
        $null = New-Item -ItemType Directory -Path $utilities -Force
        # Keep the script's relative Modules path working in the copy.
        Copy-Item -LiteralPath (Join-Path -Path (Get-RepoRoot) -ChildPath 'Modules') -Destination (Join-Path -Path $root -ChildPath 'Modules') -Recurse
        # A copy with a marker line after the script's last statement: reaching it means the guard
        # did not stop the script.
        $copy = Join-Path -Path $utilities -ChildPath 'Export-GPOAudit.ps1'
        [System.IO.File]::WriteAllText($copy, ([System.IO.File]::ReadAllText($script:ScriptPath) + "`n[Console]::Out.WriteLine('CARRIED-ON')`n"))
        $scriptPath = $copy -replace "'", "''"
        $arguments = "-OutputPath 'C:\GPOExport' -Confirm"
        $call = if ($mode -eq 'Parameter') {
            "& '$scriptPath' $arguments -ErrorAction SilentlyContinue"
        } else {
            "`$ErrorActionPreference = 'SilentlyContinue'`n& '$scriptPath' $arguments"
        }
        # No try around the call: inside one, a throw would always stop and the test would prove nothing.
        $child = Join-Path -Path $root -ChildPath 'child.ps1'
        Set-Content -LiteralPath $child -Value @"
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
