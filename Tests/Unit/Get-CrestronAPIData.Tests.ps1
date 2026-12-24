Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)
    $script:Root = 'https://api.crestron.io/api/V1'
    $script:Key = 'placeholder-value'
}

Describe 'Get-CrestronXioData' {
    BeforeEach {
        Mock Start-Sleep { }
        Mock Invoke-RestMethod {
            switch -Wildcard ($Uri) {
                '*/account' { [pscustomobject]@{ Kind = 'account' }; break }
                '*/devices' { [pscustomobject]@{ 'device-cid' = @('cid-1', 'cid-2') }; break }
                '*/groups' { [pscustomobject]@{ Kind = 'groups' }; break }
                '*/status' { [pscustomobject]@{ Kind = 'status'; Uri = $Uri }; break }
                default { throw "unexpected Uri $Uri" }
            }
        }
    }

    It 'reads the account, devices and groups of the account ID from the XiO Cloud API' {
        $null = Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key -StatusDelaySeconds 0
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter { $Uri -eq "$script:Root/account/accountid/acct-9/account" }
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter { $Uri -eq "$script:Root/device/accountid/acct-9/devices" }
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter { $Uri -eq "$script:Root/group/accountid/acct-9/groups" }
    }

    It 'sends the API key in the XiO-subscription-key header on every call' {
        $null = Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key -StatusDelaySeconds 0
        Should -Invoke Invoke-RestMethod -Times 5 -Exactly -ParameterFilter { $Headers['XiO-subscription-key'] -eq $script:Key }
    }

    It 'fetches the status of each device by device-cid' {
        $data = Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key -StatusDelaySeconds 0
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter { $Uri -eq "$script:Root/device/accountid/acct-9/devicecid/cid-1/status" }
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter { $Uri -eq "$script:Root/device/accountid/acct-9/devicecid/cid-2/status" }
        @($data.DeviceStatus).Count | Should -Be 2
    }

    It 'returns the four collections the script publishes as variables' {
        $data = Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key -StatusDelaySeconds 0
        $data.PSObject.Properties.Name | Should -Be @('Account', 'Devices', 'Groups', 'DeviceStatus')
        $data.Account.Kind | Should -Be 'account'
        $data.Groups.Kind | Should -Be 'groups'
        $data.Devices.'device-cid' | Should -Be @('cid-1', 'cid-2')
    }

    It 'waits 120 seconds after each status call unless told otherwise' {
        $null = Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key
        Should -Invoke Start-Sleep -Times 2 -Exactly -ParameterFilter { $Seconds -eq 120 }
    }

    It 'enumerates device-cid from each device when /devices returns an array' {
        Mock Invoke-RestMethod {
            switch -Wildcard ($Uri) {
                '*/account' { [pscustomobject]@{ Kind = 'account' }; break }
                '*/devices' {
                    @(
                        [pscustomobject]@{ 'device-cid' = 'cid-1' }
                        [pscustomobject]@{ 'device-cid' = 'cid-2' }
                    )
                    break
                }
                '*/groups' { [pscustomobject]@{ Kind = 'groups' }; break }
                '*/status' { [pscustomobject]@{ Kind = 'status'; Uri = $Uri }; break }
                default { throw "unexpected Uri $Uri" }
            }
        }
        $data = Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key -StatusDelaySeconds 0
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter { $Uri -eq "$script:Root/device/accountid/acct-9/devicecid/cid-1/status" }
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter { $Uri -eq "$script:Root/device/accountid/acct-9/devicecid/cid-2/status" }
        @($data.DeviceStatus).Count | Should -Be 2
    }

    It 'makes no status call and does not wait when the account has no devices' {
        Mock Invoke-RestMethod {
            switch -Wildcard ($Uri) {
                '*/devices' { [pscustomobject]@{ Kind = 'no devices' }; break }
                default { [pscustomobject]@{ Kind = 'other' } }
            }
        }
        $data = Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key
        $data.DeviceStatus | Should -BeNullOrEmpty
        Should -Invoke Invoke-RestMethod -Times 3 -Exactly
        Should -Invoke Start-Sleep -Times 0 -Exactly
    }

    It 'makes no status call under strict mode when the account has no devices' {
        Mock Invoke-RestMethod {
            switch -Wildcard ($Uri) {
                '*/account' { [pscustomobject]@{ Kind = 'account' }; break }
                '*/devices' { [pscustomobject]@{ Kind = 'no devices' }; break }
                '*/groups' { [pscustomobject]@{ Kind = 'groups' }; break }
                default { throw "unexpected Uri $Uri" }
            }
        }
        $data = & { Set-StrictMode -Version 3.0; Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key -StatusDelaySeconds 0 }
        $data.DeviceStatus | Should -BeNullOrEmpty
        Should -Invoke Invoke-RestMethod -Times 3 -Exactly
        Should -Invoke Start-Sleep -Times 0 -Exactly
    }

    It 'makes no status call under strict mode when the devices endpoint returns null' {
        Mock Invoke-RestMethod {
            switch -Wildcard ($Uri) {
                '*/account' { [pscustomobject]@{ Kind = 'account' }; break }
                '*/devices' { $null; break }
                '*/groups' { [pscustomobject]@{ Kind = 'groups' }; break }
                default { throw "unexpected Uri $Uri" }
            }
        }
        $data = & { Set-StrictMode -Version 3.0; Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key -StatusDelaySeconds 0 }
        $data.Devices | Should -BeNullOrEmpty
        $data.DeviceStatus | Should -BeNullOrEmpty
        Should -Invoke Invoke-RestMethod -Times 3 -Exactly
        Should -Invoke Start-Sleep -Times 0 -Exactly
    }

    It 'makes no status call under strict mode when device-cid is null' {
        Mock Invoke-RestMethod {
            switch -Wildcard ($Uri) {
                '*/account' { [pscustomobject]@{ Kind = 'account' }; break }
                '*/devices' { [pscustomobject]@{ 'device-cid' = $null }; break }
                '*/groups' { [pscustomobject]@{ Kind = 'groups' }; break }
                default { throw "unexpected Uri $Uri" }
            }
        }
        $data = & { Set-StrictMode -Version 3.0; Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key -StatusDelaySeconds 0 }
        $data.DeviceStatus | Should -BeNullOrEmpty
        Should -Invoke Invoke-RestMethod -Times 3 -Exactly
        Should -Invoke Start-Sleep -Times 0 -Exactly
    }

    It 'gives every request a timeout, 60 seconds unless told otherwise, so a hung endpoint cannot stall the run' {
        $null = Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key -StatusDelaySeconds 0
        Should -Invoke Invoke-RestMethod -Times 5 -Exactly -ParameterFilter { $TimeoutSec -eq 60 }
        $null = Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key -StatusDelaySeconds 0 -TimeoutSeconds 15
        Should -Invoke Invoke-RestMethod -Times 5 -Exactly -ParameterFilter { $TimeoutSec -eq 15 }
    }

    It 'sends GET requests only' {
        $null = Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key -StatusDelaySeconds 0
        Should -Invoke Invoke-RestMethod -Times 0 -Exactly -ParameterFilter { $Method -and $Method -ne 'Get' }
    }

    It 'lets an API failure stop the run before any device status is requested' {
        Mock Invoke-RestMethod { throw '401 Unauthorized' } -ParameterFilter { $Uri -like '*/devices' }
        { Get-CrestronXioData -AccountId 'acct-9' -ApiKey $script:Key -StatusDelaySeconds 0 } | Should -Throw '*401 Unauthorized*'
        Should -Invoke Invoke-RestMethod -Times 0 -Exactly -ParameterFilter { $Uri -like '*/status' }
    }
}

Describe 'Get-CrestronAPIData.ps1' {
    It 'reads the credentials from the environment, never from the script text' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
        $text = ($top | ForEach-Object { $_.Extent.Text }) -join "`n"
        $text | Should -Match '-AccountId \$env:CRESTRON_XIO_ACCOUNT_ID'
        $text | Should -Match '-ApiKey \$env:CRESTRON_XIO_API_KEY'
    }
}

Describe 'Get-CrestronAPIData.ps1 run' {
    BeforeEach {
        $script:SavedId = $env:CRESTRON_XIO_ACCOUNT_ID
        $script:SavedKey = $env:CRESTRON_XIO_API_KEY
        $env:CRESTRON_XIO_ACCOUNT_ID = 'acct-9'
        $env:CRESTRON_XIO_API_KEY = $script:Key
        Mock Start-Sleep { }
        Mock Invoke-RestMethod {
            switch -Wildcard ($Uri) {
                '*/account' { [pscustomobject]@{ Kind = 'account' }; break }
                '*/devices' { [pscustomobject]@{ 'device-cid' = @('cid-1', 'cid-2') }; break }
                '*/groups' { [pscustomobject]@{ Kind = 'groups' }; break }
                '*/status' { [pscustomobject]@{ Kind = 'status' }; break }
                default { throw "unexpected Uri $Uri" }
            }
        }
    }
    AfterEach {
        $env:CRESTRON_XIO_ACCOUNT_ID = $script:SavedId
        $env:CRESTRON_XIO_API_KEY = $script:SavedKey
    }

    It 'writes one object with the four collections when it is run with &' {
        $output = @(& $script:ScriptPath)
        $output.Count | Should -Be 1
        $output[0].PSObject.Properties.Name | Should -Be @('Account', 'Devices', 'Groups', 'DeviceStatus')
        $output[0].Account.Kind | Should -Be 'account'
        $output[0].Devices.'device-cid' | Should -Be @('cid-1', 'cid-2')
        $output[0].Groups.Kind | Should -Be 'groups'
        @($output[0].DeviceStatus).Count | Should -Be 2
    }

    It 'sets no variables in the caller when it is run with &' {
        $account = 'mine'
        $deviceStatus = 'mine'
        $null = & $script:ScriptPath
        $account | Should -Be 'mine'
        $deviceStatus | Should -Be 'mine'
    }

    It 'writes nothing and sets the four variables when it is dot-sourced' {
        $output = @(. $script:ScriptPath)
        $output.Count | Should -Be 0
        $Account.Kind | Should -Be 'account'
        $Devices.'device-cid' | Should -Be @('cid-1', 'cid-2')
        $Groups.Kind | Should -Be 'groups'
        @($DeviceStatus).Count | Should -Be 2
    }

    It 'runs under strict mode, which a dot-source leaves on in the caller' {
        $probe = {
            param ($Operator, $Path)
            Set-StrictMode -Off
            if ($Operator -eq 'dot') { . $Path } else { $null = & $Path }
            try { $null = $neverAssigned; 'off' } catch { 'on' }
        }
        & $probe 'dot' $script:ScriptPath | Should -Be 'on'
        & $probe 'call' $script:ScriptPath | Should -Be 'off'
    }
}

Describe 'Get-CrestronAPIData.ps1 in a new session' {
    BeforeAll {
        $script:Pwsh = (Get-Process -Id $PID).Path
        $script:Quoted = "'" + $script:ScriptPath.Replace("'", "''") + "'"
        # Stand-ins for the web request and the wait: functions win over cmdlets. FAIL names
        # the last URL segment that fails, the way a web cmdlet fails on an HTTP error.
        $script:Fakes = @'
function Start-Sleep { param($Seconds) }
function Invoke-RestMethod {
    [CmdletBinding()] param([Parameter(Position = 0)]$Uri, $Headers, $TimeoutSec)
    [Console]::Out.WriteLine("REQUEST $Uri")
    if ($Uri -like "*/$env:FAIL") {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new(
                [System.Exception]::new('401 from the fake'), 'Fake', 'NotSpecified', $Uri))
    }
    if ($Uri -like '*/devices') { [pscustomobject]@{ 'device-cid' = @('cid-1', 'cid-2') } } else { [pscustomobject]@{ Uri = $Uri } }
}

'@
        function Invoke-Child {
            param ([string]$Command, [string]$AccountId = 'acct-9', [string]$ApiKey = $script:Key, [string]$Fail = 'nothing')
            $ErrorActionPreference = 'Continue'
            $saved = $env:CRESTRON_XIO_ACCOUNT_ID, $env:CRESTRON_XIO_API_KEY, $env:FAIL
            try {
                $env:CRESTRON_XIO_ACCOUNT_ID = $AccountId
                $env:CRESTRON_XIO_API_KEY = $ApiKey
                $env:FAIL = $Fail
                # A file, because PowerShell 7.0 drops the quotes from code passed with -Command.
                Set-Content -LiteralPath "$TestDrive/child.ps1" -Value ($script:Fakes + $Command)
                (& $script:Pwsh -NoProfile -NonInteractive -File "$TestDrive/child.ps1" 2>&1 | Out-String) -replace '\e\[[0-9;]*m'
            } finally {
                $env:CRESTRON_XIO_ACCOUNT_ID, $env:CRESTRON_XIO_API_KEY, $env:FAIL = $saved
            }
        }
    }

    It 'writes the object when it is run by its full path without an operator' -Skip:($PSScriptRoot -match '\s') {
        $text = Invoke-Child -Command "`$o = @($script:ScriptPath); `"COUNT `$(`$o.Count) `$(`$o[0].PSObject.Properties.Name -join ',')`""
        $text | Should -Match 'COUNT 1 Account,Devices,Groups,DeviceStatus'
    }

    It 'stops before the first request when <Name> is not set, without printing the key' -ForEach @(
        @{ Name = 'CRESTRON_XIO_ACCOUNT_ID'; Id = ''; HasKey = $true }
        @{ Name = 'CRESTRON_XIO_API_KEY'; Id = 'acct-9'; HasKey = $false }
    ) {
        $apiKey = if ($HasKey) { $script:Key } else { '' }
        $text = Invoke-Child -AccountId $Id -ApiKey $apiKey -Command "& $script:Quoted -ErrorAction SilentlyContinue; 'AFTER'; `$Error[0].ToString()"
        $text | Should -Not -Match 'REQUEST'
        $text | Should -Match 'AFTER'
        $text | Should -Match "Set the environment variable $Name "
        $text | Should -Not -Match $script:Key
    }

    It 'names both variables when neither is set' {
        $text = Invoke-Child -AccountId '' -ApiKey '' -Command "try { & $script:Quoted } catch { `$_.Exception.Message }"
        $text | Should -Not -Match 'REQUEST'
        $text | Should -Match 'CRESTRON_XIO_ACCOUNT_ID, CRESTRON_XIO_API_KEY'
    }

    It 'writes no object and requests nothing further when the <Fail> request fails' -ForEach @(
        @{ Fail = 'account'; Requests = 1 }
        @{ Fail = 'devices'; Requests = 2 }
        @{ Fail = 'groups'; Requests = 3 }
    ) {
        $text = Invoke-Child -Fail $Fail -Command "`$o = @(& $script:Quoted); `"COUNT `$(`$o.Count) ERRORS `$(`$Error.Count)`""
        [regex]::Matches($text, 'REQUEST').Count | Should -Be $Requests
        $text | Should -Match '401 from the fake'
        $text | Should -Match 'COUNT 0 '
        $text | Should -Not -Match 'cannot be found'
    }

    It 'leaves no data from an earlier run in the variables when a dot-sourced run fails' {
        $command = ". $script:Quoted; `$env:FAIL = 'devices'; . $script:Quoted; `"LEFT [`$account][`$devices][`$groups][`$deviceStatus]`""
        $text = Invoke-Child -Command $command
        $text | Should -Match 'LEFT \[\]\[\]\[\]\[\]'
    }

    It 'leaves no data from an earlier run in the variables when a credential is gone' {
        $command = ". $script:Quoted; `$env:CRESTRON_XIO_API_KEY = ''; try { . $script:Quoted } catch { 'REFUSED' }; `"LEFT [`$account][`$devices][`$groups][`$deviceStatus]`""
        $text = Invoke-Child -Command $command
        [regex]::Matches($text, 'REQUEST').Count | Should -Be 5
        $text | Should -Match 'REFUSED'
        $text | Should -Match 'LEFT \[\]\[\]\[\]\[\]'
    }

    It 'goes on to the next device when one status request fails' {
        $command = "`$o = & $script:Quoted; `"STATUS `$(@(`$o.DeviceStatus).Count)`""
        $text = Invoke-Child -Fail 'status' -Command $command
        [regex]::Matches($text, 'REQUEST').Count | Should -Be 5
        $text | Should -Match 'STATUS 0'
    }

    It 'goes on to the next device inside a try block of the caller' {
        $command = "try { `$o = & $script:Quoted } catch { 'CAUGHT' }; `"STATUS `$(@(`$o.DeviceStatus).Uri)`""
        $text = Invoke-Child -Fail 'cid-1/status' -Command $command
        $text | Should -Match '401 from the fake'
        $text | Should -Not -Match 'CAUGHT'
        $text | Should -Match 'STATUS \S+/cid-2/status'
    }

    It 'stops at the first failed status request when the error preference is Stop' {
        $command = "`$ErrorActionPreference = 'Stop'; try { & $script:Quoted } catch { 'CAUGHT' }"
        $text = Invoke-Child -Fail 'cid-1/status' -Command $command
        [regex]::Matches($text, 'REQUEST').Count | Should -Be 4
        $text | Should -Match 'CAUGHT'
    }
}
