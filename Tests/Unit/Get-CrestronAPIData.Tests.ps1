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

    It 'publishes $Account, $Devices, $Groups and $DeviceStatus from the fetched data in the caller scope' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $assignments = @{}
        foreach ($statement in $ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.AssignmentStatementAst] }) {
            $assignments[$statement.Left.VariablePath.UserPath] = $statement.Right.Extent.Text
        }
        $assignments['Account'] | Should -Be '$crestronData.Account'
        $assignments['Devices'] | Should -Be '$crestronData.Devices'
        $assignments['Groups'] | Should -Be '$crestronData.Groups'
        $assignments['DeviceStatus'] | Should -Be '$crestronData.DeviceStatus'
    }

    It 'does not enable strict mode in a dot-source caller' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $topLevelStrict = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] -and $_.Extent.Text -like 'Set-StrictMode*' })
        $topLevelStrict | Should -BeNullOrEmpty
    }
}
