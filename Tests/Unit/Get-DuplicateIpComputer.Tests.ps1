Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-ADComputer -Parameter Filter, Properties
    Register-CommandStub -Name Import-Module -Parameter Name
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    function New-Computer {
        # Untyped on purpose: a [string] parameter would turn $null into an empty string.
        param ($Name, $Address)
        [pscustomobject]@{ Name = $Name; ipv4address = $Address }
    }
}

AfterAll {
    Remove-CommandStub -Name Get-ADComputer
}

Describe 'Get-DuplicateIpComputer' {
    It 'asks Active Directory for every computer with its IPv4 address' {
        Mock Get-ADComputer { New-Computer -Name 'a' -Address '192.0.2.1' }
        $null = Get-DuplicateIpComputer
        Should -Invoke Get-ADComputer -Times 1 -Exactly -ParameterFilter { $Filter -eq '*' -and $Properties -contains 'ipv4address' }
    }

    It 'returns nothing when every computer has its own address' {
        Mock Get-ADComputer {
            New-Computer -Name 'a' -Address '192.0.2.1'
            New-Computer -Name 'b' -Address '192.0.2.2'
            New-Computer -Name 'c' -Address '192.0.2.3'
        }
        @(Get-DuplicateIpComputer) | Should -BeNullOrEmpty
    }

    It 'returns nothing for a single computer' {
        Mock Get-ADComputer { New-Computer -Name 'a' -Address '192.0.2.1' }
        @(Get-DuplicateIpComputer) | Should -BeNullOrEmpty
    }

    It 'returns both computers that share an address, and no others' {
        Mock Get-ADComputer {
            New-Computer -Name 'pc1' -Address '192.0.2.10'
            New-Computer -Name 'pc2' -Address '192.0.2.20'
            New-Computer -Name 'pc3' -Address '192.0.2.10'
            New-Computer -Name 'pc4' -Address '192.0.2.30'
        }
        $result = @(Get-DuplicateIpComputer)
        $result.Count | Should -Be 2
        ($result.Name | Sort-Object) | Should -Be @('pc1', 'pc3')
    }

    It 'returns the computers of every shared address' {
        Mock Get-ADComputer {
            New-Computer -Name 'pc1' -Address '192.0.2.10'
            New-Computer -Name 'pc2' -Address '192.0.2.10'
            New-Computer -Name 'pc3' -Address '192.0.2.20'
            New-Computer -Name 'pc4' -Address '192.0.2.20'
            New-Computer -Name 'pc5' -Address '192.0.2.30'
        }
        $result = @(Get-DuplicateIpComputer)
        ($result.Name | Sort-Object) | Should -Be @('pc1', 'pc2', 'pc3', 'pc4')
    }

    It 'lists each computer of an address shared by three or more once per extra occurrence, as the help says' {
        Mock Get-ADComputer {
            New-Computer -Name 'pc1' -Address '192.0.2.10'
            New-Computer -Name 'pc2' -Address '192.0.2.10'
            New-Computer -Name 'pc3' -Address '192.0.2.10'
            New-Computer -Name 'pc4' -Address '192.0.2.40'
        }
        $result = @(Get-DuplicateIpComputer)
        $result.Count | Should -Be 6
        foreach ($name in 'pc1', 'pc2', 'pc3') {
            @($result | Where-Object { $_.Name -eq $name }).Count | Should -Be 2
        }
    }

    It 'ignores computers that have no IPv4 address, even when several have none' {
        Mock Get-ADComputer {
            New-Computer -Name 'pc1' -Address $null
            New-Computer -Name 'pc2' -Address $null
            New-Computer -Name 'pc3' -Address '192.0.2.50'
            New-Computer -Name 'pc4' -Address '192.0.2.50'
        }
        $result = @(Get-DuplicateIpComputer)
        ($result.Name | Sort-Object) | Should -Be @('pc3', 'pc4')
    }

    It 'returns the computer objects Active Directory gave, so the caller can format any property' {
        $first = [pscustomobject]@{ Name = 'pc1'; ipv4address = '192.0.2.10'; DNSHostName = 'pc1.corp.contoso.com' }
        $second = [pscustomobject]@{ Name = 'pc2'; ipv4address = '192.0.2.10'; DNSHostName = 'pc2.corp.contoso.com' }
        Mock Get-ADComputer { $first; $second }.GetNewClosure()
        $result = @(Get-DuplicateIpComputer)
        ($result.DNSHostName | Sort-Object) | Should -Be @('pc1.corp.contoso.com', 'pc2.corp.contoso.com')
    }

    It 'changes nothing: it calls no Active Directory cmdlet that writes' {
        Register-CommandStub -Name Set-ADComputer, Remove-ADComputer -Parameter Identity
        try {
            Mock Get-ADComputer { New-Computer -Name 'a' -Address '192.0.2.1' }
            Mock Set-ADComputer { }
            Mock Remove-ADComputer { }
            $null = Get-DuplicateIpComputer
            Should -Invoke Set-ADComputer -Times 0 -Exactly
            Should -Invoke Remove-ADComputer -Times 0 -Exactly
        } finally {
            Remove-CommandStub -Name Set-ADComputer, Remove-ADComputer
        }
    }
}

Describe 'Get-DuplicateIpComputer.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] -and "$_" -ne 'Set-StrictMode -Version 3.0' })
    }

    It 'imports the ActiveDirectory module before it queries' {
        "$($script:Top[0])" | Should -Match '^Import-Module ActiveDirectory$'
    }

    It 'formats the duplicates as a table of Name and IPv4Address, auto-sized' {
        "$($script:Top[1])" | Should -BeExactly 'Get-DuplicateIpComputer | Format-Table name, ipv4address -a'
    }
}
