Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Import-Module (Join-Path -Path (Get-RepoRoot) -ChildPath 'Modules/RemoteTarget/RemoteTarget.psd1') -Force
    Register-CommandStub -Name Get-WinEvent -Parameter FilterHashTable, FilterXml, ComputerName
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    # The function sets the thread culture to en-US and does not restore it.
    $script:SavedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture

    function New-GpEvent {
        param(
            [string]$Id,
            [string]$Message = '',
            [string]$ActivityId = '00000000-0000-0000-0000-000000000000',
            [string[]]$Data = @()
        )
        $dataNodes = foreach ($item in $Data) {
            '<Data Name="d">{0}</Data>' -f [System.Security.SecurityElement]::Escape($item)
        }
        $xml = '<Event xmlns="http://schemas.microsoft.com/win/2004/08/events/event"><EventData>{0}</EventData></Event>' -f ($dataNodes -join '')
        $event = [pscustomobject]@{
            Id          = $Id
            Message     = $Message
            TimeCreated = [datetime]'2026-06-15T12:00:00'
            ActivityId  = $ActivityId
        }
        $event | Add-Member -MemberType ScriptMethod -Name ToXml -Value ([scriptblock]::Create("'$($xml.Replace("'", "''"))'"))
        $event
    }

    # The events of one computer: a user and a computer processing event, each with its
    # domain controller (5308) and network (5314) event. The user activity is 1111..., the
    # computer activity 2222....
    function New-GpEventSet {
        param([string]$Principal, [string]$UserSeconds, [string]$ComputerSeconds, [string]$Dc, [string]$Bandwidth)
        @{
            User            = New-GpEvent -Id '8001' -Message "user on $Principal" -ActivityId '11111111-1111-1111-1111-111111111111' -Data @($UserSeconds, 'x', "CORP\User-$Principal")
            Computer        = New-GpEvent -Id '8000' -Message "computer $Principal" -ActivityId '22222222-2222-2222-2222-222222222222' -Data @($ComputerSeconds, 'x', "CORP\$Principal$")
            UserDc          = New-GpEvent -Id '5308' -Data @("user-$Dc", '')
            ComputerDc      = New-GpEvent -Id '5308' -Data @($Dc, '')
            UserNetwork     = New-GpEvent -Id '5314' -Data @("1$Bandwidth", 'false')
            ComputerNetwork = New-GpEvent -Id '5314' -Data @($Bandwidth, 'true')
        }
    }
}

AfterAll {
    [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:SavedCulture
    Remove-CommandStub -Name Get-WinEvent
    Remove-Module -Name RemoteTarget -Force -ErrorAction SilentlyContinue # nothing to remove when the import failed
}

Describe 'Get-GPProcessingTime' {
    BeforeEach {
        # The events each computer's log answers with; 'local' is this computer. Unqualified on
        # purpose, so the RemoteTarget mocks below see them too.
        $events = @{ local = @{} }
        # The target whose log the sent text is reading; $null is this computer.
        $reading = @{ Target = $null }
        # The function switches the thread culture to en-US. A host in globalization-invariant
        # mode cannot create that culture, so there the switch gets the invariant culture and the
        # rest of the function is still tested. CI runners have ICU and create en-US for real.
        if (-not (Test-CultureData -Name 'en-US')) {
            Mock New-Object { [System.Globalization.CultureInfo]::InvariantCulture } -ParameterFilter { $TypeName -eq 'System.Globalization.CultureInfo' }
        }
        Mock Test-Connection { $true }
        Mock Get-WinEvent {
            $name = if ($null -eq $reading.Target) { 'local' } else { $reading.Target }
            if (-not $events.ContainsKey($name)) { return }
            $set = $events[$name]
            # The real cmdlet types FilterXml as XmlDocument and FilterHashtable as hashtable[];
            # the stub passes them through.
            $query = if ($FilterXml -is [xml]) { $FilterXml.OuterXml } else { "$FilterXml" }
            $key = if ($FilterHashTable) {
                if (@($FilterHashTable)[0].ID -contains '8001') { 'User' } else { 'Computer' }
            } elseif ($query -match '5308') {
                if ($query -match '11111111') { 'UserDc' } else { 'ComputerDc' }
            } else {
                if ($query -match '11111111') { 'UserNetwork' } else { 'ComputerNetwork' }
            }
            if ($set.ContainsKey($key)) { $set[$key] }
        }
    }

    Context 'on this computer' {
        It 'returns the three summary columns by default' {
            $events.local = @{
                User     = New-GpEvent -Id '8001' -Message 'user' -ActivityId '11111111-1111-1111-1111-111111111111' -Data @('10', 'x', 'CORP\User1')
                Computer = New-GpEvent -Id '8000' -Message 'computer' -ActivityId '22222222-2222-2222-2222-222222222222' -Data @('20', 'x', 'CORP\PC1$')
            }

            $result = Get-GPProcessingTime

            $result.PSObject.Properties.Name | Should -Be @('Cmp_PrincipalSamName', 'Cmp_PolicyElaspedTimeInSeconds', 'Usr_PolicyElaspedTimeInSeconds')
            $result.Cmp_PrincipalSamName | Should -Be 'CORP\PC1$'
            $result.Cmp_PolicyElaspedTimeInSeconds | Should -Be '20'
            $result.Usr_PolicyElaspedTimeInSeconds | Should -Be '10'
        }

        It 'returns every detail column with -ShowDetails' {
            $events.local = New-GpEventSet -Principal 'PC1' -UserSeconds '10' -ComputerSeconds '20' -Dc 'dc02.corp.com' -Bandwidth '200'

            $result = Get-GPProcessingTime -ShowDetails

            $result.PSObject.Properties.Name | Should -Be @(
                'Cmp_ID', 'Cmp_EventTypeDescription', 'Cmp_Message', 'Cmp_TimeCreated', 'Cmp_ActivityID',
                'Cmp_PolicyElaspedTimeInSeconds', 'Cmp_PrincipalSamName', 'Cmp_BandwidthInkbps', 'Cmp_IsSlowLink', 'Cmp_DomainController',
                'Usr_ID', 'Usr_EventTypeDescription', 'Usr_Message', 'Usr_TimeCreated', 'Usr_ActivityID',
                'Usr_PolicyElaspedTimeInSeconds', 'Usr_PrincipalSamName', 'Usr_BandwidthInkbps', 'Usr_IsSlowLink', 'Usr_DomainController')
            $result.Cmp_ID | Should -Be '8000'
            $result.Cmp_EventTypeDescription | Should -Be 'Successful computer end event'
            $result.Cmp_DomainController | Should -Be 'dc02.corp.com'
            $result.Cmp_BandwidthInkbps | Should -Be '200'
            $result.Cmp_IsSlowLink | Should -Be 'true'
            $result.Usr_ID | Should -Be '8001'
            $result.Usr_EventTypeDescription | Should -Be 'Successful user end event'
            $result.Usr_DomainController | Should -Be 'user-dc02.corp.com'
            $result.Usr_BandwidthInkbps | Should -Be '1200'
            $result.Usr_IsSlowLink | Should -Be 'false'
        }

        It 'reads the computer network event even when no user network event exists' {
            # Bug: the computer network block tested $unw (the user event) instead of $cnw.
            $events.local = @{
                Computer        = New-GpEvent -Id '8000' -Message 'computer' -ActivityId '22222222-2222-2222-2222-222222222222' -Data @('20', 'x', 'CORP\PC1$')
                ComputerNetwork = New-GpEvent -Id '5314' -Data @('200', 'true')
            }

            $result = Get-GPProcessingTime -ShowDetails

            $result.Cmp_BandwidthInkbps | Should -Be '200'
            $result.Cmp_IsSlowLink | Should -Be 'true'
        }

        It 'returns one row with empty values, and no error, when the log has no events' {
            $result = @(Get-GPProcessingTime -ShowDetails -ErrorVariable errors)

            $result.Count | Should -Be 1
            $errors.Count | Should -Be 0
            $result[0].Cmp_DomainController | Should -BeNullOrEmpty
            $result[0].Usr_DomainController | Should -BeNullOrEmpty
            $result[0].Cmp_ID | Should -BeNullOrEmpty
            $result[0].Usr_ID | Should -BeNullOrEmpty
            $result[0].Cmp_EventTypeDescription | Should -BeNullOrEmpty
        }

        It 'reads its own log without -ComputerName, pings nothing, and opens no session' {
            Mock New-PSSession -ModuleName RemoteTarget {}

            $null = Get-GPProcessingTime -ShowDetails

            Should -Invoke Get-WinEvent -Times 1 -ParameterFilter { $PesterBoundParameters.ContainsKey('FilterHashTable') }
            Should -Invoke Get-WinEvent -Times 0 -Exactly -ParameterFilter { $PesterBoundParameters.ContainsKey('ComputerName') }
            Should -Invoke Test-Connection -Times 0 -Exactly
            Should -Invoke New-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'switches the thread culture to en-US and leaves it there' {
            if (Test-CultureData -Name 'en-US') {
                [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
                $null = Get-GPProcessingTime
                [System.Threading.Thread]::CurrentThread.CurrentCulture.Name | Should -BeExactly 'en-US'
            } else {
                # Only the invariant culture exists here, so the stand-in en-US is a copy of it that
                # can be told apart by reference.
                $standIn = [System.Globalization.CultureInfo]::InvariantCulture.Clone()
                Mock New-Object { $standIn } -ParameterFilter { $TypeName -eq 'System.Globalization.CultureInfo' -and @($ArgumentList) -contains 'en-US' }
                $null = Get-GPProcessingTime
                [object]::ReferenceEquals([System.Threading.Thread]::CurrentThread.CurrentCulture, $standIn) | Should -BeTrue
            }
        }

        It 'runs under strict mode itself, without turning it on for the caller that dot-sources it' {
            # A child process, so neither this file's strict mode nor its mocks are in effect. The
            # stand-in event has no Message property: strict mode makes reading it an error.
            $child = Join-Path -Path $TestDrive -ChildPath 'strict.ps1'
            Set-Content -LiteralPath $child -Value @"
. '$($script:ScriptPath.Replace("'", "''"))'
'caller not strict: ' + (`$null -eq `$notDefinedAnywhere)
function Get-WinEvent { param(`$FilterHashTable, `$FilterXml) if (`$FilterHashTable) { [pscustomobject]@{ Id = '8001'; TimeCreated = [datetime]'2026-06-15'; ActivityId = `$null } | Add-Member -MemberType ScriptMethod -Name ToXml -Value { '<Event><EventData><Data>1</Data><Data>x</Data><Data>CORP\U</Data></EventData></Event>' } -PassThru } }
`$null = Get-GPProcessingTime -ShowDetails
"@
            $shell = (Get-Process -Id $PID).Path
            # The child's error lines are captured as output, so they must not stop this test under Stop.
            $ErrorActionPreference = 'Continue'
            $output = (& $shell -NoProfile -NonInteractive -File $child 2>&1) -join "`n"

            $output | Should -Match 'caller not strict: True'
            $output | Should -Match "property 'Message' cannot be found"
        }

        It 'outputs nothing when nothing is piped' {
            @() | Get-GPProcessingTime | Should -BeNullOrEmpty
            Should -Invoke Get-WinEvent -Times 0 -Exactly
        }
    }

    Context 'on targets' {
        BeforeEach {
            # Each opened session is a stand-in that remembers its target, so the mocked
            # Invoke-Command can run the sent text once per target, against that target's log.
            $sessions = [System.Collections.Generic.List[object]]::new()
            $opened = [System.Collections.Generic.List[string]]::new()
            Mock New-PSSession -ModuleName RemoteTarget {
                $names = if ($PesterBoundParameters.ContainsKey('ComputerName')) { $ComputerName } else { $HostName }
                $opened.Add(@(foreach ($name in 'ComputerName', 'HostName', 'ConfigurationName') {
                            if ($PesterBoundParameters.ContainsKey($name)) { "$name=$($PesterBoundParameters[$name])" }
                        }) -join ';')
                foreach ($name in $names) {
                    if ($name -eq 'OFFLINE') {
                        Write-Error -Message "Connecting to remote server $name failed" -ErrorAction $PesterBoundParameters['ErrorAction']
                        continue
                    }
                    $stand = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
                    $sessions.Add([pscustomobject]@{ Session = $stand; Name = $name })
                    $stand
                }
            }
            Mock Get-PSSession -ModuleName RemoteTarget { $sessions | ForEach-Object -MemberName Session }
            Mock Remove-PSSession -ModuleName RemoteTarget {}
            Mock Test-SshRemotingSupport -ModuleName RemoteTarget { $true }
            Mock Invoke-Command -ModuleName RemoteTarget {
                foreach ($target in $Session) {
                    $entry = $sessions | Where-Object { [object]::ReferenceEquals($_.Session, $target) }
                    $reading.Target = $entry.Name
                    try {
                        & $ScriptBlock @ArgumentList | Add-Member -NotePropertyName PSComputerName -NotePropertyValue $entry.Name -PassThru
                    } finally {
                        $reading.Target = $null
                    }
                }
            }
            $events.PC01 = New-GpEventSet -Principal 'PC01' -UserSeconds '11' -ComputerSeconds '21' -Dc 'dc01.corp.com' -Bandwidth '100'
            # PC02 has processing events but no domain controller or network events.
            $events.PC02 = @{
                User     = New-GpEvent -Id '8005' -Message 'user on PC02' -ActivityId '11111111-1111-1111-1111-111111111111' -Data @('12', 'x', 'CORP\User-PC02')
                Computer = New-GpEvent -Id '8004' -Message 'computer PC02' -ActivityId '22222222-2222-2222-2222-222222222222' -Data @('22', 'x', 'CORP\PC02$')
            }
        }

        It 'returns one flat row per target, read from that target, with no field from another' {
            $result = @(Get-GPProcessingTime -ComputerName 'PC01', 'PC02' -ShowDetails | Sort-Object -Property PSComputerName)

            $result.Count | Should -Be 2
            $result.PSComputerName | Should -Be @('PC01', 'PC02')
            $result[0].Cmp_PrincipalSamName | Should -Be 'CORP\PC01$'
            $result[0].Cmp_PolicyElaspedTimeInSeconds | Should -Be '21'
            $result[0].Cmp_DomainController | Should -Be 'dc01.corp.com'
            $result[0].Cmp_BandwidthInkbps | Should -Be '100'
            $result[0].Usr_DomainController | Should -Be 'user-dc01.corp.com'
            $result[1].Cmp_PrincipalSamName | Should -Be 'CORP\PC02$'
            $result[1].Cmp_EventTypeDescription | Should -Be 'Successful computer manual refresh event'
            $result[1].Usr_PolicyElaspedTimeInSeconds | Should -Be '12'
            $result[1].Cmp_DomainController | Should -BeNullOrEmpty
            $result[1].Cmp_BandwidthInkbps | Should -BeNullOrEmpty
            $result[1].Cmp_IsSlowLink | Should -BeNullOrEmpty
            $result[1].Usr_DomainController | Should -BeNullOrEmpty
            $result[1].Usr_BandwidthInkbps | Should -BeNullOrEmpty
            # Parsed on the target: the values are plain strings, not event objects to parse here.
            $result[0].Cmp_PolicyElaspedTimeInSeconds | Should -BeOfType [string]
            Should -Invoke Get-WinEvent -Times 0 -Exactly -ParameterFilter { $PesterBoundParameters.ContainsKey('ComputerName') }
            Should -Invoke Test-Connection -Times 0 -Exactly
        }

        It 'returns the summary columns from each target without -ShowDetails' {
            $result = @(Get-GPProcessingTime -ComputerName 'PC01', 'PC02' | Sort-Object -Property PSComputerName)

            @($result[0].PSObject.Properties.Name) | Should -Be @('Cmp_PrincipalSamName', 'Cmp_PolicyElaspedTimeInSeconds', 'Usr_PolicyElaspedTimeInSeconds', 'PSComputerName')
            $result.Cmp_PolicyElaspedTimeInSeconds | Should -Be @('21', '22')
        }

        It 'binds the old name -<Alias> as an alias of -ComputerName' -ForEach @(
            @{ Alias = 'Computer' }
            @{ Alias = 'host' }
            @{ Alias = 'ipaddress' }
        ) {
            $splat = @{ $Alias = 'PC01' }
            (Get-GPProcessingTime @splat).Cmp_PolicyElaspedTimeInSeconds | Should -Be '21'
            $opened | Should -Be @('ComputerName=PC01;ConfigurationName=PowerShell.7')
        }

        It 'binds the first position to -ComputerName' {
            $null = Get-GPProcessingTime 'PC01', 'PC02'
            $opened | Should -Be @('ComputerName=PC01 PC02;ConfigurationName=PowerShell.7')
        }

        It 'reads every piped name over one set of sessions' {
            $result = @('PC01', 'PC02' | Get-GPProcessingTime -ShowDetails)

            $result.Count | Should -Be 2
            $opened | Should -Be @('ComputerName=PC01 PC02;ConfigurationName=PowerShell.7')
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 1 -Exactly
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 1 -Exactly
        }

        It 'binds <Property> by property name from piped objects' -ForEach @(
            @{ Property = 'ComputerName' }
            @{ Property = 'Name' }
            @{ Property = 'DNSHostName' }
        ) {
            $result = @([pscustomobject]@{ $Property = 'PC01' }, [pscustomobject]@{ $Property = 'PC02' } | Get-GPProcessingTime)

            $opened | Should -Be @('ComputerName=PC01 PC02;ConfigurationName=PowerShell.7')
            @($result.PSComputerName | Sort-Object) | Should -Be @('PC01', 'PC02')
        }

        It 'reads piped names over SSH with -SSHTransport' {
            $null = 'PC01', 'PC02' | Get-GPProcessingTime -SSHTransport
            $opened | Should -Be @('HostName=PC01 PC02')
        }

        It 'reads over SSH with -HostName' {
            (Get-GPProcessingTime -HostName 'PC01').PSComputerName | Should -Be 'PC01'
            $opened | Should -Be @('HostName=PC01')
        }

        It 'keeps a -ConfigurationName the caller gave' {
            $null = Get-GPProcessingTime -ComputerName 'PC01' -ConfigurationName 'GP.Readers'
            $opened | Should -Be @('ComputerName=PC01;ConfigurationName=GP.Readers')
        }

        It 'reads in a caller session and leaves it open' {
            $callerSession = New-MockObject -Type System.Management.Automation.Runspaces.PSSession
            $sessions.Add([pscustomobject]@{ Session = $callerSession; Name = 'PC02' })

            (Get-GPProcessingTime -Session $callerSession).Cmp_PolicyElaspedTimeInSeconds | Should -Be '22'
            $opened.Count | Should -Be 0
            Should -Invoke Remove-PSSession -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'writes an error for a target that cannot be reached and still reads the others' {
            # Silenced here; the error is asserted from -ErrorVariable below.
            $result = @(Get-GPProcessingTime -ComputerName 'PC01', 'OFFLINE' -ErrorAction SilentlyContinue -ErrorVariable failed)

            $result.Count | Should -Be 1
            $result[0].PSComputerName | Should -Be 'PC01'
            # The old success-stream line is gone: a failure is an error, not output.
            @($result | Where-Object { $_ -is [string] }).Count | Should -Be 0
            @($failed).Count | Should -Be 1
            "$($failed[0])" | Should -BeLike '*OFFLINE*'
        }

        It 'stops at a target that cannot be reached with -ErrorAction Stop' {
            { Get-GPProcessingTime -ComputerName 'OFFLINE', 'PC01' -ErrorAction Stop } | Should -Throw '*OFFLINE*'
        }

        It 'opens no session when nothing is piped' {
            @() | Get-GPProcessingTime -SSHTransport | Should -BeNullOrEmpty
            $opened.Count | Should -Be 0
            Should -Invoke Invoke-Command -ModuleName RemoteTarget -Times 0 -Exactly
        }

        It 'sends -ShowDetails as a plain bool, and nothing for it when it is not given' {
            Mock Invoke-Command -ModuleName RemoteTarget { $captured.Add($ArgumentList[0]) }
            $captured = [System.Collections.Generic.List[hashtable]]::new()

            $null = Get-GPProcessingTime -ComputerName 'PC01' -ShowDetails
            $null = Get-GPProcessingTime -ComputerName 'PC01'

            $captured[0]['ShowDetails'] | Should -BeOfType [bool]
            $captured[0]['ShowDetails'] | Should -BeTrue
            $captured[1].ContainsKey('ShowDetails') | Should -BeFalse
        }

        It 'leaves this computer''s culture alone: the target switches its own' {
            Mock Invoke-Command -ModuleName RemoteTarget { 'remote result' }
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture

            Get-GPProcessingTime -ComputerName 'PC01' | Should -Be 'remote result'

            [System.Threading.Thread]::CurrentThread.CurrentCulture.Name | Should -BeExactly ''
            Should -Invoke Get-WinEvent -Times 0 -Exactly
        }
    }

    Context 'refusals (#346)' {
        It 'has no bare throw statement' {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
            @($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.ThrowStatementAst] }, $true)).Count | Should -Be 0
        }

        It 'stops before any session under <Case> when the RemoteTarget module is missing' -ForEach @(
            @{ Case = '-ErrorAction SilentlyContinue'; Line = 'Get-GPProcessingTime -ComputerName PC01 -ErrorAction SilentlyContinue' }
            @{ Case = '$ErrorActionPreference = SilentlyContinue'; Line = '$ErrorActionPreference = ''SilentlyContinue''; Get-GPProcessingTime -ComputerName PC01' }
        ) {
            # A child process at top level, outside the try every Pester test runs in, with a copy
            # of the file that has no Modules folder beside it.
            $copy = Join-Path -Path $TestDrive -ChildPath 'Get-GPProcessingTime.ps1'
            Copy-Item -LiteralPath $script:ScriptPath -Destination $copy
            $child = Join-Path -Path $TestDrive -ChildPath 'refusal.ps1'
            Set-Content -LiteralPath $child -Value @"
. '$($copy.Replace("'", "''"))'
function Invoke-ScriptOnTarget { 'REACHED Invoke-ScriptOnTarget' }
$Line
'REACHED the next statement'
"@
            $shell = (Get-Process -Id $PID).Path
            # The child's error lines are captured as output, so they must not stop this test under Stop.
            $ErrorActionPreference = 'Continue'
            $output = (& $shell -NoProfile -NonInteractive -File $child 2>&1) -join "`n"

            $LASTEXITCODE | Should -Not -Be 0
            $output | Should -Match 'RemoteTarget'
            $output | Should -Not -Match 'REACHED'
        }
    }
}
