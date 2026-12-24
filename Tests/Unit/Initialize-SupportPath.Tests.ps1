Set-StrictMode -Version 3.0
# Behavior tests for Scripts/General/Initialize-SupportPath.ps1. The script is loaded through the AST
# (functions only), so nothing here changes the machine environment: every environment read and
# write, the elevation check, the CIM calls and folder creation are mocked, and the real folder
# helpers run only under TestDrive.

BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-CimInstance -Parameter Query, Namespace
    Register-CommandStub -Name Invoke-CimMethod -Parameter Query, Namespace, MethodName -Switch Confirm
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
}

AfterAll {
    Remove-CommandStub -Name Get-CimInstance
    Remove-CommandStub -Name Invoke-CimMethod
}

Describe 'Initialize-SupportPath' {
    BeforeEach {
        $script:Machine = @{}
        Mock Test-ElevatedSession { $true }
        Mock Get-MachineVariable { if ($script:Machine.ContainsKey($Name)) { $script:Machine[$Name] } else { $null } }
        Mock Write-MachineVariable { $script:Machine[$Name] = $Value }
        Mock Get-DefaultSupportRoot { 'C:\ProgramData\Support' }
        Mock ConvertTo-FullPath { $Value }
        Mock Initialize-SupportFolder { }
        Mock Enable-FolderCompression { }
    }

    It 'with -Path creates both folders, compresses Logs and sets both machine variables' {
        $logs = [System.IO.Path]::Combine('D:\Support', 'Logs')
        Initialize-SupportPath -Path 'D:\Support'
        Should -Invoke Initialize-SupportFolder -Times 1 -Exactly -ParameterFilter { $Path -eq 'D:\Support' }
        Should -Invoke Initialize-SupportFolder -Times 1 -Exactly -ParameterFilter { $Path -eq $logs }
        Should -Invoke Enable-FolderCompression -Times 1 -Exactly -ParameterFilter { $Path -eq $logs }
        $script:Machine['SUPPORT_PATH'] | Should -Be 'D:\Support'
        $script:Machine['SUPPORT_LOGS_PATH'] | Should -Be $logs
    }

    It 'uses -LogsPath when it is given' {
        Initialize-SupportPath -Path 'D:\Support' -LogsPath 'E:\SupportLogs'
        Should -Invoke Enable-FolderCompression -Times 1 -Exactly -ParameterFilter { $Path -eq 'E:\SupportLogs' }
        $script:Machine['SUPPORT_LOGS_PATH'] | Should -Be 'E:\SupportLogs'
    }

    It 'with nothing set and no arguments falls back to ProgramData\Support' {
        $logs = [System.IO.Path]::Combine('C:\ProgramData\Support', 'Logs')
        Initialize-SupportPath
        $script:Machine['SUPPORT_PATH'] | Should -Be 'C:\ProgramData\Support'
        $script:Machine['SUPPORT_LOGS_PATH'] | Should -Be $logs
    }

    It 'rerun with no arguments keeps the existing support and logs locations' {
        $script:Machine['SUPPORT_PATH'] = 'D:\Support'
        $script:Machine['SUPPORT_LOGS_PATH'] = 'E:\SupportLogs'
        Initialize-SupportPath
        Should -Invoke Get-DefaultSupportRoot -Times 0 -Exactly
        Should -Invoke Enable-FolderCompression -Times 1 -Exactly -ParameterFilter { $Path -eq 'E:\SupportLogs' }
        $script:Machine['SUPPORT_PATH'] | Should -Be 'D:\Support'
        $script:Machine['SUPPORT_LOGS_PATH'] | Should -Be 'E:\SupportLogs'
    }

    It 'rerun with only SUPPORT_PATH set puts Logs under it' {
        $script:Machine['SUPPORT_PATH'] = 'D:\Support'
        Initialize-SupportPath
        $script:Machine['SUPPORT_LOGS_PATH'] | Should -Be ([System.IO.Path]::Combine('D:\Support', 'Logs'))
    }

    It 'with -Path alone puts the logs folder back under the new support folder' {
        $script:Machine['SUPPORT_PATH'] = 'D:\Old'
        $script:Machine['SUPPORT_LOGS_PATH'] = 'E:\OldLogs'
        Initialize-SupportPath -Path 'F:\New'
        $script:Machine['SUPPORT_LOGS_PATH'] | Should -Be ([System.IO.Path]::Combine('F:\New', 'Logs'))
    }

    It 'writes nothing to the output' {
        Initialize-SupportPath -Path 'D:\Support' | Should -BeNullOrEmpty
    }

    It 'fails with a clear message and changes nothing when the session is not elevated' {
        Mock Test-ElevatedSession { $false }
        { Initialize-SupportPath -Path 'D:\Support' } | Should -Throw '*needs an elevated Windows session*Nothing was changed*'
        Should -Invoke Initialize-SupportFolder -Times 0 -Exactly
        Should -Invoke Enable-FolderCompression -Times 0 -Exactly
        Should -Invoke Write-MachineVariable -Times 0 -Exactly
    }

    It 'with -WhatIf changes nothing' {
        Initialize-SupportPath -Path 'D:\Support' -WhatIf
        Should -Invoke Initialize-SupportFolder -Times 0 -Exactly
        Should -Invoke Enable-FolderCompression -Times 0 -Exactly
        Should -Invoke Write-MachineVariable -Times 0 -Exactly
    }

    It 'sets no variable when a folder cannot be prepared' {
        Mock Enable-FolderCompression { throw 'compress failed' }
        { Initialize-SupportPath -Path 'D:\Support' } | Should -Throw '*Could not set up the support folders*compress failed*'
        Should -Invoke Write-MachineVariable -Times 0 -Exactly
    }

    It 'puts SUPPORT_PATH back when the SUPPORT_LOGS_PATH write fails' {
        $script:Machine['SUPPORT_PATH'] = 'D:\Old'
        Mock Write-MachineVariable {
            if ($Name -eq 'SUPPORT_LOGS_PATH') { throw 'registry write failed' }
            $script:Machine[$Name] = $Value
        }
        { Initialize-SupportPath -Path 'D:\New' } | Should -Throw '*registry write failed*'
        $script:Machine['SUPPORT_PATH'] | Should -Be 'D:\Old'
    }

    It 'reports the rollback failure too when SUPPORT_PATH cannot be put back' {
        $script:Machine['SUPPORT_PATH'] = 'D:\Old'
        Mock Write-MachineVariable {
            if ($Name -eq 'SUPPORT_LOGS_PATH' -or $Value -eq 'D:\Old') { throw "write of $Name failed" }
            $script:Machine[$Name] = $Value
        }
        { Initialize-SupportPath -Path 'D:\New' } | Should -Throw '*could not be put back*'
    }
}

Describe 'ConvertTo-FullPath' {
    It 'resolves a relative path against the current location' {
        Push-Location -LiteralPath $TestDrive
        try {
            ConvertTo-FullPath -Value 'sub' -ParameterName Path | Should -Be (Join-Path -Path (Get-Location).ProviderPath -ChildPath 'sub')
        } finally {
            Pop-Location
        }
    }

    It 'refuses a blank value, naming the parameter' {
        { ConvertTo-FullPath -Value ' ' -ParameterName LogsPath } | Should -Throw '*-LogsPath must not be blank*'
    }

    It 'refuses a path that is not a file system path' {
        { ConvertTo-FullPath -Value 'Env:TEMP' -ParameterName Path } | Should -Throw '*must be a file system path*'
    }
}

Describe 'Initialize-SupportFolder' {
    It 'creates a folder with its missing parents' {
        $target = Join-Path -Path $TestDrive -ChildPath 'a/b'
        Initialize-SupportFolder -Path $target
        Test-Path -LiteralPath $target -PathType Container | Should -BeTrue
    }

    It 'keeps a folder that exists and its contents' {
        $target = Join-Path -Path $TestDrive -ChildPath 'keep'
        $null = New-Item -ItemType Directory -Path $target
        Set-Content -LiteralPath (Join-Path -Path $target -ChildPath 'old.txt') -Value 'x'
        Initialize-SupportFolder -Path $target
        Test-Path -LiteralPath (Join-Path -Path $target -ChildPath 'old.txt') | Should -BeTrue
    }

    It 'refuses a name that is a file' {
        $target = Join-Path -Path $TestDrive -ChildPath 'file.txt'
        Set-Content -LiteralPath $target -Value 'x'
        { Initialize-SupportFolder -Path $target } | Should -Throw '*a file with that name exists*'
    }
}

Describe 'Enable-FolderCompression' {
    BeforeEach {
        Mock Get-CimInstance { [pscustomobject]@{ Compressed = $false } }
        Mock Invoke-CimMethod { [pscustomobject]@{ ReturnValue = 0 } }
    }

    It 'compresses through the root/CIMV2 Compress method' {
        Enable-FolderCompression -Path 'C:\Support\Logs'
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter {
            $Namespace -eq 'root/CIMV2' -and $MethodName -eq 'Compress'
        }
    }

    It 'doubles every backslash and escapes every apostrophe in the WQL query' {
        Enable-FolderCompression -Path "C:\Bob's Support\Logs"
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter {
            $Query -eq "Select * from Win32_Directory WHERE Name = 'C:\\Bob\'s Support\\Logs'"
        }
    }

    It 'queries <Expected> for <Given>, trimming a trailing separator but keeping a drive root' -ForEach @(
        @{ Given = 'D:\SupportLogs\'; Expected = 'D:\\SupportLogs' }
        @{ Given = 'D:\SupportLogs\\'; Expected = 'D:\\SupportLogs' }
        @{ Given = 'D:\SupportLogs/'; Expected = 'D:\\SupportLogs' }
        @{ Given = 'D:\'; Expected = 'D:\\' }
    ) {
        Enable-FolderCompression -Path $Given
        Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter {
            $Query -eq "Select * from Win32_Directory WHERE Name = '$Expected'"
        }
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter {
            $Query -eq "Select * from Win32_Directory WHERE Name = '$Expected'"
        }
    }

    It 'does not ask again under -Confirm, which was answered for the whole change' {
        Enable-FolderCompression -Path 'C:\Support\Logs'
        Should -Invoke Invoke-CimMethod -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
    }

    It 'does nothing when the folder is already compressed' {
        Mock Get-CimInstance { [pscustomobject]@{ Compressed = $true } }
        Enable-FolderCompression -Path 'C:\Support\Logs'
        Should -Invoke Invoke-CimMethod -Times 0 -Exactly
    }

    It 'throws when Windows does not report the folder' {
        Mock Get-CimInstance { $null }
        { Enable-FolderCompression -Path 'C:\Support\Logs' } | Should -Throw '*does not report*'
    }

    It 'throws on a nonzero Compress return code' {
        Mock Invoke-CimMethod { [pscustomobject]@{ ReturnValue = 21 } }
        { Enable-FolderCompression -Path 'C:\Support\Logs' } | Should -Throw '*return code 21*'
    }

    It 'writes nothing to the output' {
        Enable-FolderCompression -Path 'C:\Support\Logs' | Should -BeNullOrEmpty
    }
}

Describe 'Initialize-SupportPath.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Ast = $ast
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'takes -Path and -LogsPath by position in a local run, and supports -WhatIf' {
        $local = (Get-Command -Name $script:ScriptPath).ParameterSets | Where-Object { $_.Name -eq 'Local' }
        $positional = @($local.Parameters | Where-Object { $_.Position -ge 0 } | Sort-Object -Property Position)
        $positional.Name | Should -Be @('Path', 'LogsPath')
        "$($script:Ast.ParamBlock.Attributes)" | Should -Match 'SupportsShouldProcess'
    }

    It 'forwards its bound parameters, including -WhatIf, to Initialize-SupportPath in a local run' {
        "$($script:Top[-1].Clauses[0].Item1)" | Should -BeExactly '$PSCmdlet.ParameterSetName -eq ''Local'''
        "$($script:Top[-1].Clauses[0].Item2.Statements)" | Should -BeExactly 'try { Initialize-SupportPath @PSBoundParameters } catch { $PSCmdlet.ThrowTerminatingError($_) }'
    }

    It 'sends <Case> to the target' -ForEach @(
        @{ Case = '-Path and -LogsPath'; Paths = @{ Path = 'D:\Support'; LogsPath = 'E:/Logs' } }
        @{ Case = '-Path alone'; Paths = @{ Path = 'D:\Support' } }
    ) {
        Mock Import-Module { }
        $sent = [System.Collections.Generic.List[object]]::new()
        function Invoke-ScriptOnTarget { param($ScriptBlock, $ArgumentList, $BoundParameters) $null = $ScriptBlock, $BoundParameters; $sent.Add($ArgumentList) }
        & $script:ScriptPath -ComputerName 'PC01' @Paths
        $sent[0].Count | Should -Be (2 + $Paths.Count)
        foreach ($name in $Paths.Keys) { $sent[0][$name] | Should -BeExactly $Paths[$name] }
    }

    It 'binds both paths by position' {
        Mock Import-Module { }
        $sent = [System.Collections.Generic.List[object]]::new()
        function Invoke-ScriptOnTarget { param($ScriptBlock, $ArgumentList, $BoundParameters) $null = $ScriptBlock, $BoundParameters; $sent.Add($ArgumentList) }
        & $script:ScriptPath 'D:\Support' 'E:\Logs' -ComputerName 'PC01'
        $sent[0].Path | Should -BeExactly 'D:\Support'
        $sent[0].LogsPath | Should -BeExactly 'E:\Logs'
    }

    It 'refuses <Parameter> "<Value>" for a target before it connects' -ForEach @(
        @{ Parameter = 'Path'; Value = 'Support' }
        @{ Parameter = 'Path'; Value = '\Support' }
        @{ Parameter = 'Path'; Value = 'D:Support' }
        @{ Parameter = 'Path'; Value = '' }
        @{ Parameter = 'LogsPath'; Value = '.\Logs' }
        @{ Parameter = 'LogsPath'; Value = '\\server\share' }
    ) {
        Mock Import-Module { throw 'reached the remote run' }
        $given = @{ $Parameter = $Value }
        { & $script:ScriptPath -ComputerName 'PC01' @given } | Should -Throw "*-$Parameter must be a full path on the target*"
    }

    It 'has no C:\Support default left in it' {
        Get-Content -LiteralPath $script:ScriptPath -Raw | Should -Not -Match "(?i)'C:\\Support'"
    }
}

Describe 'A refusal stops the whole script under SilentlyContinue (#346)' {
    BeforeDiscovery {
        $rows = @(
            @{ Name = 'a local run that is not elevated or has a blank -Path'
                # -WhatIf keeps even a run that carries on from changing anything.
                Arguments = "-Path '' -WhatIf"
                Setup = @'
function global:Test-Path {
    param([string]$LiteralPath, [string]$Path)
    if ($LiteralPath -eq 'Variable:PSSenderInfo') { [Console]::Out.WriteLine('CARRIED-ON'); return $false }
    Microsoft.PowerShell.Management\Test-Path @PSBoundParameters
}
'@
                # The elevation refusal, or on an elevated Windows session the blank -Path.
                Refusal = 'needs an elevated Windows session|empty string'
            }
            @{ Name = 'a remote target with a relative -Path'
                Arguments = "-ComputerName 'target.invalid' -Path 'Support'"
                Setup = "function global:Import-Module { [Console]::Out.WriteLine('CARRIED-ON') }"
                Refusal = 'With a remote target, -Path must be a full path on the target'
            }
        )
    }

    BeforeAll {
        # A throw outside a try does not stop a script under -ErrorAction SilentlyContinue, so a
        # Pester test (which runs inside a try) cannot prove the guard. Run the whole script at the
        # top level of a non-interactive child process; stand-ins make the refusal happen on any
        # platform and print a marker when the code after the refusal runs.
        $script:Shell = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
    }

    Context '<Name>' -ForEach $rows {
        It 'stops at the refusal and reports it (SilentlyContinue by <_>)' -ForEach @('Parameter', 'Preference') {
            $mode = $_
            $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid())
            $null = New-Item -ItemType Directory -Path $root
            $scriptPath = $script:ScriptPath -replace "'", "''"
            $call = if ($mode -eq 'Parameter') {
                "& '$scriptPath' $Arguments -ErrorAction SilentlyContinue"
            } else {
                "`$ErrorActionPreference = 'SilentlyContinue'`n& '$scriptPath' $Arguments"
            }
            # No try around the call: inside one, a throw would always stop and the test would prove nothing.
            $child = Join-Path -Path $root -ChildPath 'child.ps1'
            Set-Content -LiteralPath $child -Value @"
$Setup
`$Error.Clear()
$call
[Console]::Out.WriteLine("ERROR:`$(`$Error[0])")
"@
            $ErrorActionPreference = 'Continue'
            $output = @(& $script:Shell -NoProfile -NonInteractive -File $child 2>&1) -join "`n"

            $output | Should -Not -Match 'CARRIED-ON'
            # The refusal is the last error: nothing ran after it to add another.
            $output | Should -Match "(?m)^ERROR:.*($Refusal)"
        }
    }
}
