Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Test-Connection -Parameter ComputerName, Count -Switch Quiet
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
}

AfterAll {
    [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:SavedCulture
    Remove-CommandStub -Name Test-Connection, Get-WinEvent
}

Describe 'Get-GPProcessingTime' {
    BeforeEach {
        $script:UserEvent = $null
        $script:ComputerEvent = $null
        $script:UserDc = $null
        $script:ComputerDc = $null
        $script:UserNetwork = $null
        $script:ComputerNetwork = $null
        # Only this computer answers the Get-WinEvent mock with events.
        $script:EventComputer = 'PC01'

        Mock Test-Connection { $true }
        # The function switches the thread culture to en-US. A host in globalization-invariant
        # mode cannot create that culture, so there the switch gets the invariant culture and the
        # rest of the function is still tested. CI runners have ICU and create en-US for real.
        if (-not (Test-CultureData -Name 'en-US')) {
            Mock New-Object { [System.Globalization.CultureInfo]::InvariantCulture } -ParameterFilter { $TypeName -eq 'System.Globalization.CultureInfo' }
        }
        Mock Get-WinEvent {
            if ($ComputerName -ne $script:EventComputer) { return }
            # The real cmdlet types FilterXml as XmlDocument; the stub passes the string through.
            $query = if ($FilterXml -is [xml]) { $FilterXml.OuterXml } else { "$FilterXml" }
            if ($FilterHashTable) {
                if ($FilterHashTable.ID -contains '8001') { $script:UserEvent } else { $script:ComputerEvent }
            } elseif ($query -match '5308') {
                if ($query -match '11111111') { $script:UserDc } else { $script:ComputerDc }
            } else {
                if ($query -match '11111111') { $script:UserNetwork } else { $script:ComputerNetwork }
            }
        }
    }

    It 'returns the three summary columns by default' {
        $script:UserEvent = New-GpEvent -Id '8001' -Message 'user' -ActivityId '11111111-1111-1111-1111-111111111111' -Data @('10', 'x', 'CORP\User1')
        $script:ComputerEvent = New-GpEvent -Id '8000' -Message 'computer' -ActivityId '22222222-2222-2222-2222-222222222222' -Data @('20', 'x', 'CORP\PC1$')

        $result = Get-GPProcessingTime -Computer 'PC01'

        $result.PSObject.Properties.Name | Should -Be @('Cmp_PrincipalSamName', 'Cmp_PolicyElaspedTimeInSeconds', 'Usr_PolicyElaspedTimeInSeconds')
        $result.Cmp_PrincipalSamName | Should -Be 'CORP\PC1$'
        $result.Cmp_PolicyElaspedTimeInSeconds | Should -Be '20'
        $result.Usr_PolicyElaspedTimeInSeconds | Should -Be '10'
    }

    It 'returns every detail column with -ShowDetails' {
        $script:UserEvent = New-GpEvent -Id '8001' -Message 'user' -ActivityId '11111111-1111-1111-1111-111111111111' -Data @('10', 'x', 'CORP\User1')
        $script:ComputerEvent = New-GpEvent -Id '8000' -Message 'computer' -ActivityId '22222222-2222-2222-2222-222222222222' -Data @('20', 'x', 'CORP\PC1$')
        $script:UserDc = New-GpEvent -Id '5308' -Data @('dc01.corp.com', '')
        $script:ComputerDc = New-GpEvent -Id '5308' -Data @('dc02.corp.com', '')
        $script:UserNetwork = New-GpEvent -Id '5314' -Data @('100', 'false')
        $script:ComputerNetwork = New-GpEvent -Id '5314' -Data @('200', 'true')

        $result = Get-GPProcessingTime -Computer 'PC01' -ShowDetails

        $result.PSObject.Properties.Name | Should -Be @(
            'Cmp_ID', 'Cmp_EventTypeDescription', 'Cmp_Message', 'Cmp_TimeCreated', 'Cmp_ActivityID',
            'Cmp_PolicyElaspedTimeInSeconds', 'Cmp_PrincipalSamName', 'Cmp_BandwidthInkbps', 'Cmp_IsSlowLink', 'Cmp_DomainController',
            'Usr_ID', 'Usr_EventTypeDescription', 'Usr_Message', 'Usr_TimeCreated', 'Usr_ActivityID',
            'Usr_PolicyElaspedTimeInSeconds', 'Usr_PrincipalSamName', 'Usr_BandwidthInkbps', 'Usr_IsSlowLink', 'Usr_DomainController')
        $result.Cmp_DomainController | Should -Be 'dc02.corp.com'
        $result.Cmp_BandwidthInkbps | Should -Be '200'
        $result.Cmp_IsSlowLink | Should -Be 'true'
        $result.Usr_DomainController | Should -Be 'dc01.corp.com'
        $result.Usr_BandwidthInkbps | Should -Be '100'
        $result.Usr_IsSlowLink | Should -Be 'false'
    }

    It 'reads the computer network event even when no user network event exists' {
        # Bug: the computer network block tested $unw (the user event) instead of $cnw.
        $script:ComputerEvent = New-GpEvent -Id '8000' -Message 'computer' -ActivityId '22222222-2222-2222-2222-222222222222' -Data @('20', 'x', 'CORP\PC1$')
        $script:ComputerNetwork = New-GpEvent -Id '5314' -Data @('200', 'true')

        $result = Get-GPProcessingTime -Computer 'PC01' -ShowDetails

        $result.Cmp_BandwidthInkbps | Should -Be '200'
        $result.Cmp_IsSlowLink | Should -Be 'true'
    }

    It 'does not carry one computer''s values into the next computer' {
        $script:UserEvent = New-GpEvent -Id '8001' -Message 'user' -ActivityId '11111111-1111-1111-1111-111111111111' -Data @('10', 'x', 'CORP\User1')
        $script:ComputerEvent = New-GpEvent -Id '8000' -Message 'computer' -ActivityId '22222222-2222-2222-2222-222222222222' -Data @('20', 'x', 'CORP\PC1$')
        $script:UserDc = New-GpEvent -Id '5308' -Data @('dc01.corp.com', '')
        $script:ComputerDc = New-GpEvent -Id '5308' -Data @('dc02.corp.com', '')
        $script:UserNetwork = New-GpEvent -Id '5314' -Data @('100', 'false')
        $script:ComputerNetwork = New-GpEvent -Id '5314' -Data @('200', 'true')

        $result = @(Get-GPProcessingTime -Computer 'PC01', 'PC02' -ShowDetails)

        $result.Count | Should -Be 2
        $result[0].Cmp_DomainController | Should -Be 'dc02.corp.com'
        $result[1].Cmp_DomainController | Should -BeNullOrEmpty
        $result[1].Cmp_BandwidthInkbps | Should -BeNullOrEmpty
        $result[1].Usr_DomainController | Should -BeNullOrEmpty
        $result[1].Usr_BandwidthInkbps | Should -BeNullOrEmpty
    }

    It 'reports an unreachable computer and skips it' {
        Mock Test-Connection { $false }

        $result = @(Get-GPProcessingTime -Computer 'PC01')

        $result | Should -Be @('Client PC01 is NOT reachable, skipping')
    }

    It 'returns a row with empty values for a reachable computer with no events' {
        $result = @(Get-GPProcessingTime -Computer 'PC01' -ShowDetails)

        $result.Count | Should -Be 1
        $result[0].Cmp_DomainController | Should -BeNullOrEmpty
        $result[0].Usr_DomainController | Should -BeNullOrEmpty
        $result[0].Cmp_ID | Should -BeNullOrEmpty
        $result[0].Usr_ID | Should -BeNullOrEmpty
    }

    It 'binds the old name -Computer as an alias of -ComputerName' {
        $script:ComputerEvent = New-GpEvent -Id '8000' -Message 'computer' -ActivityId '22222222-2222-2222-2222-222222222222' -Data @('20', 'x', 'CORP\PC1$')

        (Get-GPProcessingTime -Computer 'PC01').Cmp_PolicyElaspedTimeInSeconds | Should -Be '20'
        (Get-GPProcessingTime -ComputerName 'PC01').Cmp_PolicyElaspedTimeInSeconds | Should -Be '20'
    }

    It 'returns one row per computer when names are piped' {
        $script:EventComputer = 'PC01'
        $result = @('PC01', 'PC02', 'PC03' | Get-GPProcessingTime -ShowDetails)

        $result.Count | Should -Be 3
        Should -Invoke Test-Connection -Times 3 -Exactly
    }

    It 'binds <Property> by property name from piped objects' -ForEach @(
        @{ Property = 'ComputerName' }
        @{ Property = 'Name' }
        @{ Property = 'DNSHostName' }
    ) {
        $null = @([pscustomobject]@{ $Property = 'PC01' }, [pscustomobject]@{ $Property = 'PC02' } | Get-GPProcessingTime -ShowDetails)

        Should -Invoke Test-Connection -Times 1 -Exactly -ParameterFilter { $ComputerName -eq 'PC01' }
        Should -Invoke Test-Connection -Times 1 -Exactly -ParameterFilter { $ComputerName -eq 'PC02' }
        Should -Invoke Test-Connection -Times 2 -Exactly
    }
}
