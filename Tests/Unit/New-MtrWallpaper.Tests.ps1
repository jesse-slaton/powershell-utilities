Set-StrictMode -Version 3.0

# Stand-in for the XML writer whose Flush fails, to prove the writer is closed anyway.
class FaultyXmlWriter {
    [bool]$Closed = $false
    [object]$Formatting = 'Indented'
    [int]$Indentation = 0
    [char]$IndentChar = "`t"
    [void] WriteStartDocument() { }
    [void] WriteStartElement([string]$Name) { }
    [void] WriteElementString([string]$Name, [string]$Value) { }
    [void] WriteEndElement() { }
    [void] WriteEndDocument() { }
    [void] Flush() { throw 'simulated write failure' }
    [void] Close() { $this.Closed = $true }
}

BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
    $script:Root = 'C:\Mtr\LocalState'
}

Describe 'New-MtrWallpaper' {
    BeforeEach {
        $script:XmlText = [System.IO.StringWriter]::new()
        $script:Images = @(
            [pscustomobject]@{ Name = 'beach.jpg' }
            [pscustomobject]@{ Name = 'forest.jpg' }
        )
        $script:Leftovers = @()

        # Nothing here touches a disk: the file commands are mocked, and the settings file is
        # written to a StringWriter that stands in for XmlTextWriter's file argument.
        Mock Get-Item { if ($script:Leftovers -contains $LiteralPath) { [pscustomobject]@{ FullName = $Path } } }
        Mock Remove-Item { }
        Mock Get-ChildItem { $script:Images }
        Mock Get-Random { $InputObject | Select-Object -Last 1 }
        Mock Copy-Item { }
        Mock New-Object {
            $writer = [System.Xml.XmlTextWriter]::new($script:XmlText)
            $writer
        } -ParameterFilter { $TypeName -eq 'System.Xml.XmlTextWriter' }
    }

    It 'lists the .jpg files of the Wallpapers folder under the given root' {
        New-MtrWallpaper -ThisRoot $script:Root
        Should -Invoke Get-ChildItem -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq 'C:\Mtr\LocalState\Wallpapers' -and $Filter -eq '*.jpg' }
    }

    It 'chooses the wallpaper at random from the images found' {
        New-MtrWallpaper -ThisRoot $script:Root
        Should -Invoke Get-Random -Times 1 -Exactly -ParameterFilter { @($InputObject).Count -eq 2 }
    }

    It 'copies the chosen image to wallpaper.jpg in the root, under that generic name' {
        New-MtrWallpaper -ThisRoot $script:Root
        Should -Invoke Copy-Item -Times 1 -Exactly -ParameterFilter {
            $LiteralPath -eq 'C:\Mtr\LocalState\Wallpapers\forest.jpg' -and $Destination -eq 'C:\Mtr\LocalState\wallpaper.jpg'
        }
    }

    It 'writes SkypeSettings.xml in the root' {
        New-MtrWallpaper -ThisRoot $script:Root
        Should -Invoke New-Object -Times 1 -Exactly -ParameterFilter {
            $TypeName -eq 'System.XMl.XmlTextWriter' -and $ArgumentList[0] -eq 'C:\Mtr\LocalState\SkypeSettings.xml'
        }
    }

    It 'writes settings that select the Custom theme with wallpaper.jpg and a grey colour' {
        New-MtrWallpaper -ThisRoot $script:Root
        $xml = [xml]$script:XmlText.ToString()
        $theming = $xml.SkypeSettings.Theming
        $theming.ThemeName | Should -Be 'Custom'
        $theming.CustomThemeImageUrl | Should -Be 'wallpaper.jpg'
        $theming.CustomThemeColor.RedComponent | Should -Be '100'
        $theming.CustomThemeColor.GreenComponent | Should -Be '100'
        $theming.CustomThemeColor.BlueComponent | Should -Be '100'
    }

    It 'indents the settings file with tabs' {
        New-MtrWallpaper -ThisRoot $script:Root
        $script:XmlText.ToString() | Should -Match "(?m)^\t<Theming>"
    }

    It 'closes the settings writer and lets the error reach the caller when a write fails' {
        $script:LastWriter = $null
        Mock New-Object {
            $script:LastWriter = [FaultyXmlWriter]::new()
            $script:LastWriter
        } -ParameterFilter { $TypeName -eq 'System.Xml.XmlTextWriter' }

        { New-MtrWallpaper -ThisRoot $script:Root } | Should -Throw '*simulated write failure*'

        $script:LastWriter.Closed | Should -BeTrue
    }

    It 'reports one error when the settings file cannot be created' {
        Mock New-Object { Write-Error -Message 'path not found' -ErrorAction $PesterBoundParameters['ErrorAction'] } -ParameterFilter { $TypeName -eq 'System.Xml.XmlTextWriter' }
        { New-MtrWallpaper -ThisRoot $script:Root } | Should -Throw '*path not found*'
    }

    It 'writes no settings file when the image cannot be copied, and reports the error' {
        Mock Copy-Item { Write-Error -Message 'disk full' -ErrorAction $PesterBoundParameters['ErrorAction'] }
        { New-MtrWallpaper -ThisRoot $script:Root } | Should -Throw '*disk full*'
        Should -Invoke New-Object -Times 0 -Exactly
    }

    It 'deletes a wallpaper.jpg and a SkypeSettings.xml left from the last run' {
        $script:Leftovers = @('C:\Mtr\LocalState\wallpaper.jpg', 'C:\Mtr\LocalState\SkypeSettings.xml')
        New-MtrWallpaper -ThisRoot $script:Root
        Should -Invoke Remove-Item -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq 'C:\Mtr\LocalState\wallpaper.jpg' -and $Force }
        Should -Invoke Remove-Item -Times 1 -Exactly -ParameterFilter { $LiteralPath -eq 'C:\Mtr\LocalState\SkypeSettings.xml' -and $Force }
    }

    It 'deletes only the leftover that exists' {
        $script:Leftovers = @('C:\Mtr\LocalState\wallpaper.jpg')
        New-MtrWallpaper -ThisRoot $script:Root
        Should -Invoke Remove-Item -Times 1 -Exactly
    }

    It 'deletes nothing when no leftover exists' {
        New-MtrWallpaper -ThisRoot $script:Root
        Should -Invoke Remove-Item -Times 0 -Exactly
    }

    It 'reports the chosen image on the verbose stream and writes no output' {
        $output = New-MtrWallpaper -ThisRoot $script:Root -Verbose 4>&1
        @($output | Where-Object { $_ -isnot [System.Management.Automation.VerboseRecord] }) | Should -BeNullOrEmpty
        @($output).Message | Should -Contain 'Chosen wallpaper is C:\Mtr\LocalState\Wallpapers\forest.jpg'
    }

    It 'writes nothing new, but still clears the leftovers, when Wallpapers holds no .jpg' {
        $script:Images = @()
        $script:Leftovers = @('C:\Mtr\LocalState\wallpaper.jpg', 'C:\Mtr\LocalState\SkypeSettings.xml')
        New-MtrWallpaper -ThisRoot $script:Root
        Should -Invoke Remove-Item -Times 2 -Exactly
        Should -Invoke Get-Random -Times 0 -Exactly
        Should -Invoke Copy-Item -Times 0 -Exactly
        Should -Invoke New-Object -Times 0 -Exactly -ParameterFilter { $TypeName -eq 'System.XMl.XmlTextWriter' }
    }

    It 'changes nothing under -WhatIf' {
        New-MtrWallpaper -ThisRoot $script:Root -WhatIf
        Should -Invoke Remove-Item -Times 0 -Exactly
        Should -Invoke Copy-Item -Times 0 -Exactly
        Should -Invoke New-Object -Times 0 -Exactly
    }

    It 'defaults to the LocalState folder of the Skype account''s Microsoft.SkypeRoomSystem package' {
        New-MtrWallpaper
        Should -Invoke Get-ChildItem -Times 1 -Exactly -ParameterFilter {
            $LiteralPath -eq 'C:\Users\Skype\AppData\Local\Packages\Microsoft.SkypeRoomSystem_8wekyb3d8bbwe\LocalState\Wallpapers'
        }
    }
}

Describe 'New-MtrWallpaper.ps1 in a local run' {
    BeforeAll {
        # A copy with no Modules folder beside it: importing the module would fail.
        Copy-Item -LiteralPath $script:ScriptPath -Destination $TestDrive
        $script:LocalCopy = Join-Path -Path $TestDrive -ChildPath 'New-MtrWallpaper.ps1'
    }

    BeforeEach {
        $xmlText = [System.IO.StringWriter]::new()
        Mock Get-Item { [pscustomobject]@{ FullName = $LiteralPath } }
        Mock Remove-Item { }
        Mock Get-ChildItem { [pscustomobject]@{ Name = 'beach.jpg' } }
        Mock Copy-Item { }
        Mock New-Object { [System.Xml.XmlTextWriter]::new($xmlText) }.GetNewClosure() -ParameterFilter { $TypeName -eq 'System.Xml.XmlTextWriter' }
    }

    It 'makes the change with no target, without the RemoteTarget module' {
        & $script:LocalCopy | Should -BeNullOrEmpty
        Should -Invoke Remove-Item -Times 2 -Exactly
        Should -Invoke Copy-Item -Times 1 -Exactly
        $xmlText.ToString() | Should -Match '<ThemeName>Custom</ThemeName>'
    }

    It 'changes nothing under -WhatIf' {
        & $script:LocalCopy -WhatIf
        Should -Invoke Remove-Item -Times 0 -Exactly
        Should -Invoke Copy-Item -Times 0 -Exactly
        Should -Invoke New-Object -Times 0 -Exactly
    }

    It 'lets no command ask again under -Confirm, which is answered once' {
        & $script:LocalCopy
        Should -Invoke Remove-Item -Times 2 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
        Should -Invoke Copy-Item -Times 1 -Exactly -ParameterFilter { $PesterBoundParameters['Confirm'] -eq $false }
    }
}

Describe 'New-MtrWallpaper.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'runs New-MtrWallpaper once with no arguments in a local run, and on targets otherwise' {
        $if = @($script:Top | Where-Object { $_ -is [System.Management.Automation.Language.IfStatementAst] })
        $if.Count | Should -Be 1
        "$($if[0].Clauses[0].Item1)" | Should -BeExactly '$PSCmdlet.ParameterSetName -eq ''Local'''
        "$($if[0].Clauses[0].Item2.Statements)" | Should -BeExactly 'try { New-MtrWallpaper } catch { $PSCmdlet.ThrowTerminatingError($_) }'
    }

    It 'has no script-level -ThisRoot: a target uses the default folder on the target' {
        @($ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'ThisRoot' }) | Should -BeNullOrEmpty
    }
}

Describe 'New-MtrWallpaper -Confirm without a console' {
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
function Get-Item { }
function Remove-Item { Add-Content -LiteralPath $Marker -Value 'Remove-Item' -Confirm:$false }
function Get-ChildItem { [pscustomobject]@{ Name = 'beach.jpg' } }
function Copy-Item { Add-Content -LiteralPath $Marker -Value 'Copy-Item' -Confirm:$false }
function New-Object { Add-Content -LiteralPath $Marker -Value 'New-Object' -Confirm:$false; throw 'stub' }
New-MtrWallpaper -ThisRoot 'C:\Mtr\LocalState' -Confirm -ErrorAction $Action
'@
        $shell = (Get-Process -Id $PID).Path
        $output = (& $shell -NoProfile -NonInteractive -File $child "$PSScriptRoot/../TestHelpers.psm1" $script:ScriptPath $marker $Action *>&1) -join "`n"
        Test-Path -LiteralPath $marker | Should -BeFalse
        $LASTEXITCODE -ne 0 | Should -Be $Reported
        $output -match 'NonInteractive' | Should -Be $Reported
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
        $arguments = '-Confirm:$false'
        # The script has no -ThisRoot, so the folder reads are stand-ins too. The settings file is
        # the change that must not happen when the copy failed.
        $setup = @'
function global:Get-Item { }
function global:Get-ChildItem { [pscustomobject]@{ Name = 'one.jpg' } }
function global:Copy-Item { throw 'Stand-in: the copy failed.' }
function global:New-Object { [Console]::Out.WriteLine('CARRIED-ON'); throw 'Stand-in: no settings file is written.' }
'@
        $refusal = 'Stand-in: the copy failed'
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid())
        $null = New-Item -ItemType Directory -Path $root
        $scriptPath = $script:ScriptPath -replace "'", "''"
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
