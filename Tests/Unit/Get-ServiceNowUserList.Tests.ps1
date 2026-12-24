Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name New-ServiceNowSession -Parameter Url, Credential
    Register-CommandStub -Name Get-ServiceNowRecord -Parameter Table -Switch IncludeTotalCount
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    # The password prompt's answer. The text is a dummy value that only this file ever sees.
    function New-TestSecret {
        param ([string]$Text)
        ConvertTo-SecureString -String $Text -AsPlainText -Force
    }
}

AfterAll {
    Remove-CommandStub -Name New-ServiceNowSession, Get-ServiceNowRecord
}

Describe 'Get-UserCredential' {
    BeforeEach {
        # Each prompt answer is the next item of its list, so a test can enter a wrong
        # password first. Nothing asks the console and nothing queries a domain.
        $script:Names = @('CORP\jsmith')
        $script:Passwords = @('secret')
        $script:NameAsked = 0
        $script:PasswordAsked = 0
        $script:DirectoryCalls = [System.Collections.Generic.List[object]]::new()
        $script:DirectoryResults = @('CORP')

        Mock Read-Host {
            $index = [math]::Min($script:NameAsked, @($script:Names).Count - 1)
            $script:NameAsked++
            @($script:Names)[$index]
        } -ParameterFilter { $Prompt -eq 'Please enter your domain\username' }
        Mock Read-Host {
            $index = [math]::Min($script:PasswordAsked, @($script:Passwords).Count - 1)
            $script:PasswordAsked++
            $plain = @($script:Passwords)[$index]
            if ($null -ne $plain) { New-TestSecret -Text $plain }
        } -ParameterFilter { $Prompt -eq 'Please enter your password' -and $AsSecureString }
        Mock New-Object {
            $script:DirectoryCalls.Add($ArgumentList)
            $result = @($script:DirectoryResults)[[math]::Min($script:DirectoryCalls.Count - 1, @($script:DirectoryResults).Count - 1)]
            [pscustomobject]@{ name = $result }
        } -ParameterFilter { $TypeName -eq 'System.DirectoryServices.DirectoryEntry' }
        Mock Start-Sleep { }
        Mock Write-Warning { }
    }

    It 'asks for the domain\username and the password' {
        $null = Get-UserCredential
        Should -Invoke Read-Host -Times 1 -Exactly -ParameterFilter { $Prompt -eq 'Please enter your domain\username' }
        Should -Invoke Read-Host -Times 1 -Exactly -ParameterFilter { $Prompt -eq 'Please enter your password' -and $AsSecureString }
    }

    It 'binds to LDAP://<domain> with the user name and password to check them' {
        $null = Get-UserCredential
        $script:DirectoryCalls.Count | Should -Be 1
        $script:DirectoryCalls[0][0] | Should -Be 'LDAP://CORP'
        $script:DirectoryCalls[0][1] | Should -Be 'jsmith'
        $script:DirectoryCalls[0][2] | Should -Be 'secret'
    }

    It 'returns the credential once the directory answers with a name' {
        $credential = Get-UserCredential
        $credential | Should -BeOfType [pscredential]
        $credential.UserName | Should -Be 'CORP\jsmith'
        $credential.GetNetworkCredential().Password | Should -Be 'secret'
    }

    It 'leaves the user name without the domain, and the password, in script scope for the caller' {
        $null = Get-UserCredential
        $script:userName | Should -Be 'jsmith'
        $script:password | Should -BeOfType [securestring]
    }

    It 'neither warns nor waits when the first attempt works' {
        $null = Get-UserCredential
        Should -Invoke Write-Warning -Times 0 -Exactly
        Should -Invoke Start-Sleep -Times 0 -Exactly
    }

    It 'warns, counts the attempt and asks again after a wrong password' {
        $script:Passwords = @('wrong', 'secret')
        $script:DirectoryResults = @($null, 'CORP')
        $credential = Get-UserCredential
        Should -Invoke Write-Warning -Times 1 -Exactly -ParameterFilter {
            $Message -eq 'The password you entered for jsmith was incorrect.  Attempts 1. Please try again.'
        }
        Should -Invoke Read-Host -Times 2 -Exactly -ParameterFilter { $Prompt -eq 'Please enter your password' }
        $credential.GetNetworkCredential().Password | Should -Be 'secret'
        Should -Invoke Start-Sleep -Times 0 -Exactly
    }

    It 'takes the right password at the third attempt' {
        $script:Passwords = @('a', 'b', 'secret')
        $script:DirectoryResults = @($null, $null, 'CORP')
        (Get-UserCredential).GetNetworkCredential().Password | Should -Be 'secret'
    }

    It 'stops after three wrong passwords, without a fourth prompt or a wait' {
        $script:Passwords = @('a', 'b', 'c', 'secret')
        $script:DirectoryResults = @($null, $null, $null, 'CORP')
        { Get-UserCredential } | Should -Throw -ErrorId 'TooManyFailedAttempts,Get-UserCredential' -ExpectedMessage '*jsmith*3 times*wrong*reached*Wait*'
        Should -Invoke Read-Host -Times 3 -Exactly -ParameterFilter { $Prompt -eq 'Please enter your password' }
        $script:DirectoryCalls.Count | Should -Be 3
        Should -Invoke Write-Warning -Times 2 -Exactly -ParameterFilter { $Message -like '*Please try again.' }
        Should -Invoke Start-Sleep -Times 0 -Exactly
    }

    It 'warns and asks again, without counting an attempt, when the entry cannot make a credential' {
        $script:Passwords = @($null, 'secret')
        $null = Get-UserCredential
        Should -Invoke Write-Warning -Times 1 -Exactly -ParameterFilter { $Message -like 'There was a problem with what you entered: *' }
        Should -Invoke Read-Host -Times 2 -Exactly -ParameterFilter { $Prompt -eq 'Please enter your domain\username' }
        $script:DirectoryCalls.Count | Should -Be 1
    }

    It 'asks again after a blank password, without asking the domain or counting it' {
        $answers = [System.Collections.Generic.Queue[securestring]]::new()
        foreach ($text in 'a', '', '', 'b', 'secret') {
            $answers.Enqueue($(if ($text) { New-TestSecret -Text $text } else { [securestring]::new() }))
        }
        Mock Read-Host { $answers.Dequeue() } -ParameterFilter { $AsSecureString }
        $script:DirectoryResults = @($null, $null, 'CORP')
        (Get-UserCredential).GetNetworkCredential().Password | Should -Be 'secret'
        $script:DirectoryCalls.Count | Should -Be 3
        Should -Invoke Write-Warning -Times 2 -Exactly -ParameterFilter { $Message -like '*password is blank*' }
    }

    It 'returns the credential under strict mode' {
        $credential = & { Set-StrictMode -Version 3.0; Get-UserCredential }
        $credential.UserName | Should -Be 'CORP\jsmith'
        $credential.GetNetworkCredential().Password | Should -Be 'secret'
    }
}

Describe 'Get-ServiceNowUserList' {
    BeforeEach {
        $script:SessionCredential = $null
        $script:Records = @(
            [pscustomobject]@{ user_name = 'jsmith' }
            [pscustomobject]@{ user_name = 'adoe' }
        )
        Mock Read-Host { 'CORP\jsmith' } -ParameterFilter { $Prompt -eq 'Please enter your domain\username' }
        Mock Read-Host { New-TestSecret -Text 'secret' } -ParameterFilter { $AsSecureString }
        Mock New-Object { [pscustomobject]@{ name = 'CORP' } } -ParameterFilter { $TypeName -eq 'System.DirectoryServices.DirectoryEntry' }
        Mock New-ServiceNowSession { $script:SessionCredential = $Credential; 'a session object that must not reach the output' }
        Mock Get-ServiceNowRecord { $script:Records }
    }

    It 'opens the session on the given host, with the user name without the domain and the password' {
        $null = Get-ServiceNowUserList -ServiceNowUrl 'example.service-now.com'
        Should -Invoke New-ServiceNowSession -Times 1 -Exactly -ParameterFilter { $Url -eq 'example.service-now.com' }
        $script:SessionCredential.UserName | Should -Be 'jsmith'
        $script:SessionCredential.GetNetworkCredential().Password | Should -Be 'secret'
    }

    It 'reads the whole sys_user table, not just the first 10 records' {
        $null = Get-ServiceNowUserList -ServiceNowUrl 'example.service-now.com'
        Should -Invoke Get-ServiceNowRecord -Times 1 -Exactly -ParameterFilter { $Table -eq 'sys_user' -and $IncludeTotalCount }
    }

    It 'reads the table only after the session is open' {
        Mock Get-ServiceNowRecord { if (-not $script:SessionCredential) { throw 'no session yet' }; $script:Records }
        { $null = Get-ServiceNowUserList -ServiceNowUrl 'example.service-now.com' } | Should -Not -Throw
    }

    It 'returns the records and nothing else' {
        $users = @(Get-ServiceNowUserList -ServiceNowUrl 'example.service-now.com')
        $users.Count | Should -Be 2
        ($users.user_name) | Should -Be @('jsmith', 'adoe')
    }

    It 'requires the ServiceNow host name' {
        { Get-ServiceNowUserList -ServiceNowUrl '' } | Should -Throw
    }

    It 'returns the records under strict mode' {
        $users = @(& { Set-StrictMode -Version 3.0; Get-ServiceNowUserList -ServiceNowUrl 'example.service-now.com' })
        $users.Count | Should -Be 2
        ($users.user_name) | Should -Be @('jsmith', 'adoe')
    }
}

Describe 'Get-ServiceNowUserList.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Ast = $ast
    }

    It 'requires the ServiceNow host name, without a default' {
        $parameter = $script:Ast.ParamBlock.Parameters[0]
        $parameter.Name.VariablePath.UserPath | Should -Be 'ServiceNowUrl'
        # No default: the script sends the user name and password to this host.
        $parameter.DefaultValue | Should -BeNullOrEmpty
        $parameter.Attributes.NamedArguments.ArgumentName | Should -Contain 'Mandatory'
    }

    It 'requires the ServiceNow module, version 5.0.0 or later' {
        $required = @($script:Ast.ScriptRequirements.RequiredModules)
        $required.Count | Should -Be 1
        $required[0].Name | Should -Be 'ServiceNow'
        $required[0].Version | Should -Be ([version]'5.0.0')
    }
}

Describe 'Get-ServiceNowUserList.ps1 run' {
    BeforeAll {
        # A stand-in module satisfies #Requires without the real one.
        $folder = [System.IO.Path]::Combine("$TestDrive", 'ServiceNow')
        $null = [System.IO.Directory]::CreateDirectory($folder)
        $manifest = [System.IO.Path]::Combine($folder, 'ServiceNow.psd1')
        New-ModuleManifest -Path $manifest -ModuleVersion '5.0.0' -FunctionsToExport @()
        $script:StandIn = Import-Module $manifest -Global -PassThru
    }

    AfterAll {
        Remove-Module -ModuleInfo $script:StandIn
    }

    BeforeEach {
        # No script: prefix. In a mock that the script calls, that names the scope of the script.
        $testRecords = @(
            [pscustomobject]@{ user_name = 'jsmith' }
            [pscustomobject]@{ user_name = 'adoe' }
        )
        Mock Read-Host { 'CORP\jsmith' } -ParameterFilter { $Prompt -eq 'Please enter your domain\username' }
        Mock Read-Host { New-TestSecret -Text 'secret' } -ParameterFilter { $AsSecureString }
        Mock New-Object { [pscustomobject]@{ name = 'CORP' } } -ParameterFilter { $TypeName -eq 'System.DirectoryServices.DirectoryEntry' }
        Mock New-ServiceNowSession { 'a session object that must not reach the output' }
        Mock Get-ServiceNowRecord { $testRecords }
    }

    It 'writes the records, and nothing else, when called with & and a full path' {
        $result = @(& $script:ScriptPath -ServiceNowUrl 'example.service-now.com')
        $result.Count | Should -Be 2
        $result.user_name | Should -Be @('jsmith', 'adoe')
        Should -Invoke New-ServiceNowSession -Times 1 -Exactly -ParameterFilter { $Url -eq 'example.service-now.com' }
    }

    It 'writes the records when called by a relative path, which also starts with a dot' {
        Push-Location -LiteralPath (Split-Path -Parent $script:ScriptPath)
        try {
            $result = @(& ([scriptblock]::Create("./Get-ServiceNowUserList.ps1 -ServiceNowUrl 'example.service-now.com'")))
        } finally {
            Pop-Location
        }
        $result.Count | Should -Be 2
    }

    It 'writes nothing, not even a null, when there are no records' {
        $testRecords = @()
        @(& $script:ScriptPath -ServiceNowUrl 'example.service-now.com').Count | Should -Be 0
    }

    It 'writes nothing when dot-sourced, and leaves the records in $users' {
        $run = & {
            $written = @(. $script:ScriptPath -ServiceNowUrl 'example.service-now.com')
            [pscustomobject]@{ Written = $written; Kept = $users }
        }
        $run.Written.Count | Should -Be 0
        $run.Kept.user_name | Should -Be @('jsmith', 'adoe')
    }

    It 'sets strict mode at script level, which a dot-sourcing caller gets too' {
        $strict = & {
            Set-StrictMode -Off
            . $script:ScriptPath -ServiceNowUrl 'example.service-now.com'
            try { $null = $neverAssigned; $false } catch { $true }
        }
        $strict | Should -BeTrue
    }

    It 'sends nothing to ServiceNow after three wrong passwords, with -ErrorAction <Action>' -ForEach @{ Action = 'Continue' }, @{ Action = 'SilentlyContinue' } {
        # A new session, because the try block of Pester would end the script by itself.
        # Functions win over cmdlets, so these stand in for the prompts, the domain and ServiceNow.
        $child = @'
param($Manifest, $Path, $Action)
Import-Module $Manifest
function Read-Host { param($Prompt, [switch]$AsSecureString) if ($AsSecureString) { 'ASKED' | Out-Host; $s = [securestring]::new(); $s.AppendChar('x'); $s } else { 'CORP\jsmith' } }
function New-Object {
    param($TypeName, $ArgumentList)
    if ($TypeName -like '*DirectoryEntry') { [pscustomobject]@{ name = $null } } else { Microsoft.PowerShell.Utility\New-Object @PSBoundParameters }
}
function New-ServiceNowSession { 'SESSION' | Out-Host }
function Get-ServiceNowRecord { 'RECORDS' | Out-Host }
$output = @(& $Path -ServiceNowUrl 'example.service-now.com' -ErrorAction $Action)
"OUTPUT $($output.Count)"
$users = 'old'
. $Path -ServiceNowUrl 'example.service-now.com' -ErrorAction $Action
"LEFT $(@($users).Count)"
'@
        Set-Content -LiteralPath "$TestDrive/child.ps1" -Value $child
        $ErrorActionPreference = 'Continue' # PowerShell 7.0 would stop at the error text of the child
        $text = & (Get-Process -Id $PID).Path -NoProfile -NonInteractive -File "$TestDrive/child.ps1" $script:StandIn.Path.Replace('.psm1', '.psd1') $script:ScriptPath $Action 2>&1 | Out-String
        [regex]::Matches($text, 'ASKED').Count | Should -Be 6 -Because $text
        $text | Should -Not -Match 'SESSION|RECORDS'
        $text | Should -Match 'OUTPUT 0'
        $text | Should -Match 'LEFT 0'
    }
}
