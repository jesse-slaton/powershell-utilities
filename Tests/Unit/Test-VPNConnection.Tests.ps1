Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    Register-CommandStub -Name Get-CimInstance -Parameter ClassName
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    # A Win32_NetworkAdapter row and the Win32_NetworkAdapterConfiguration row with the same
    # index. PnpId decides whether the function treats the adapter as physical: PCI\ is.
    function New-Adapter {
        param (
            [int]$Index,
            [string]$Description,
            [string]$PnpId = 'ROOT\NET\0000',
            [bool]$IpEnabled = $true,
            [string]$DnsDomain,
            [string]$DhcpServer,
            [string[]]$Gateway
        )
        $script:Adapters += [pscustomobject]@{ DeviceID = "$Index"; PNPDeviceID = $PnpId; Manufacturer = 'Contoso' }
        $script:Configs += [pscustomobject]@{
            Index = $Index; DNSDomain = $DnsDomain; DefaultIPGateway = $Gateway; DHCPServer = $DhcpServer
            IPEnabled = $IpEnabled; PhysicalAdapter = $true; Manufacturer = 'Contoso'; Description = $Description
        }
    }
}

AfterAll {
    Remove-CommandStub -Name Get-CimInstance
}

Describe 'Test-VPNConnection' {
    BeforeEach {
        $script:Adapters = @()
        $script:Configs = @()
        Mock Get-CimInstance { $script:Adapters } -ParameterFilter { $ClassName -eq 'Win32_NetworkAdapter' }
        Mock Get-CimInstance { $script:Configs } -ParameterFilter { $ClassName -eq 'Win32_NetworkAdapterConfiguration' }
        Mock Write-Host { }
    }

    Context 'what it reads and returns' {
        It 'reads the Win32_NetworkAdapter and Win32_NetworkAdapterConfiguration classes' {
            $null = Test-VPNConnection
            Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter { $ClassName -eq 'Win32_NetworkAdapter' }
            Should -Invoke Get-CimInstance -Times 1 -Exactly -ParameterFilter { $ClassName -eq 'Win32_NetworkAdapterConfiguration' }
        }

        It 'returns false when the computer has no network adapters' {
            Test-VPNConnection | Should -BeFalse
        }

        It 'returns one boolean, not a pipeline of values' {
            New-Adapter -Index 1 -Description 'Contoso VPN Adapter'
            $result = @(Test-VPNConnection)
            $result.Count | Should -Be 1
            $result[0] | Should -BeOfType [bool]
        }

        It 'returns false, and does not throw, when the CIM query fails' {
            Mock Get-CimInstance { throw 'WMI provider failure' } -ParameterFilter { $ClassName -eq 'Win32_NetworkAdapter' }
            { Test-VPNConnection -ErrorAction Stop } | Should -Not -Throw
            Test-VPNConnection | Should -BeFalse
        }
    }

    Context 'the adapter description (LikeAdapterDescription)' {
        It 'returns true for a VPN adapter, matching the default description keywords' -ForEach @(
            @{ Description = 'Contoso VPN Client Adapter' }
            @{ Description = 'Juniper Network Connect Virtual Adapter' }
            @{ Description = 'Check Point Virtual Network Adapter For Endpoint VPN Client' }
            @{ Description = 'Cisco AnyConnect Secure Mobility Client Virtual Miniport Adapter' }
        ) {
            New-Adapter -Index 1 -Description $Description
            Test-VPNConnection | Should -BeTrue
        }

        It 'matches the description without regard to case' {
            New-Adapter -Index 1 -Description 'CONTOSO vpn ADAPTER'
            Test-VPNConnection | Should -BeTrue
        }

        It 'returns false for an adapter whose description matches nothing, and has no DNS domain' {
            New-Adapter -Index 1 -Description 'Ethernet Adapter'
            Test-VPNConnection | Should -BeFalse
        }

        It 'uses the descriptions given in -LikeAdapterDescription instead of the defaults' {
            New-Adapter -Index 1 -Description 'Contoso VPN Adapter'
            Test-VPNConnection -LikeAdapterDescription '*wireguard*' | Should -BeFalse
            Test-VPNConnection -LikeAdapterDescription '*contoso*' | Should -BeTrue
        }
    }

    Context 'which adapters are considered' {
        It 'ignores a physical adapter (one on the PCI bus), even if its description says VPN' {
            New-Adapter -Index 1 -Description 'Contoso VPN Adapter' -PnpId 'PCI\VEN_8086&DEV_15B8'
            Test-VPNConnection | Should -BeFalse
        }

        It 'ignores an adapter that is not IP enabled' {
            New-Adapter -Index 1 -Description 'Contoso VPN Adapter' -IpEnabled $false
            Test-VPNConnection | Should -BeFalse
        }

        It 'ignores adapters the default exclusions name, such as VMware and VirtualBox' -ForEach @(
            @{ Description = 'VMware Virtual Ethernet Adapter for VMnet1 VPN' }
            @{ Description = 'VirtualBox Host-Only Ethernet Adapter VPN' }
            @{ Description = 'Bluetooth Device (Personal Area Network) VPN' }
            @{ Description = 'USB Ethernet VPN' }
        ) {
            New-Adapter -Index 1 -Description $Description
            Test-VPNConnection | Should -BeFalse
        }

        It 'replaces the default exclusions with -NotMatchAdapterDescription' {
            New-Adapter -Index 1 -Description 'VMware Virtual Ethernet Adapter for VMnet1 VPN'
            Test-VPNConnection -NotMatchAdapterDescription '^Nothing$' | Should -BeTrue
        }

        It 'filters each adapter piped into the description filter scriptblock' {
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$tokens, [ref]$errors)
            $filterAst = @($ast.FindAll({ param($node)
                        $node -is [System.Management.Automation.Language.ScriptBlockExpressionAst] -and
                        $node.ScriptBlock.ParamBlock -and
                        @($node.ScriptBlock.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'sbInputObject' }).Count -gt 0
                    }, $true)) | Select-Object -First 1
            $filter = $filterAst.ScriptBlock.GetScriptBlock()
            $adapters = @(
                [pscustomobject]@{ Description = 'VMware Virtual Ethernet Adapter' }
                [pscustomobject]@{ Description = 'Contoso VPN Adapter' }
                [pscustomobject]@{ Description = 'VirtualBox Host-Only Adapter' }
            )
            $result = @($adapters | & $filter -sbNotMatchAdapterDescription @('^VMware', 'VirtualBox'))
            $result.Count | Should -Be 1
            $result[0].Description | Should -Be 'Contoso VPN Adapter'
        }

        It 'excludes by regular expression, case-insensitively' {
            New-Adapter -Index 1 -Description 'Contoso VPN Adapter'
            Test-VPNConnection -NotMatchAdapterDescription '^contoso' | Should -BeFalse
        }

        It 'pairs each configuration with the adapter that has the same device ID' {
            # The configuration is non-physical (ROOT\), but the adapter with the same ID is on PCI\,
            # so the pairing makes it physical. A mismatched ID would leave it considered.
            $script:Adapters += [pscustomobject]@{ DeviceID = '7'; PNPDeviceID = 'PCI\VEN_8086'; Manufacturer = 'Contoso' }
            $script:Configs += [pscustomobject]@{
                Index = 7; DNSDomain = $null; DefaultIPGateway = $null; DHCPServer = $null
                IPEnabled = $true; PhysicalAdapter = $false; Manufacturer = 'Contoso'; Description = 'Contoso VPN Adapter'
            }
            Test-VPNConnection | Should -BeFalse
        }

        It 'ignores a configuration that has no adapter with its ID' {
            $script:Configs += [pscustomobject]@{
                Index = 9; DNSDomain = $null; DefaultIPGateway = $null; DHCPServer = $null
                IPEnabled = $true; PhysicalAdapter = $false; Manufacturer = 'Contoso'; Description = 'Contoso VPN Adapter'
            }
            Test-VPNConnection | Should -BeFalse
        }

        It 'finds the VPN adapter among several other adapters' {
            New-Adapter -Index 1 -Description 'Intel Ethernet' -PnpId 'PCI\VEN_8086'
            New-Adapter -Index 2 -Description 'Loopback' -DnsDomain $null
            New-Adapter -Index 3 -Description 'Contoso VPN Adapter'
            Test-VPNConnection | Should -BeTrue
        }
    }

    Context 'the DNS domain (LikeAdapterDNSDomain)' {
        It 'accepts any dotted DNS domain by default' {
            New-Adapter -Index 1 -Description 'Ethernet Adapter' -DnsDomain 'corp.contoso.com'
            Test-VPNConnection | Should -BeTrue
        }

        It 'does not accept a DNS domain without a dot' {
            New-Adapter -Index 1 -Description 'Ethernet Adapter' -DnsDomain 'contoso'
            Test-VPNConnection | Should -BeFalse
        }

        It 'matches only the domains of -LikeAdapterDNSDomain when it is given' {
            New-Adapter -Index 1 -Description 'Ethernet Adapter' -DnsDomain 'home.example.net'
            Test-VPNConnection -LikeAdapterDNSDomain '*corp.contoso.com' | Should -BeFalse
            Test-VPNConnection -LikeAdapterDNSDomain '*example.net' | Should -BeTrue
        }
    }

    Context 'the DHCP server (LikeAdapterDHCPServer)' {
        It 'is not a criterion unless given' {
            New-Adapter -Index 1 -Description 'Ethernet Adapter' -DhcpServer '10.1.1.1'
            Test-VPNConnection | Should -BeFalse
        }

        It 'matches the DHCP server with a wildcard' {
            New-Adapter -Index 1 -Description 'Ethernet Adapter' -DhcpServer '10.1.1.1'
            Test-VPNConnection -LikeAdapterDHCPServer '10.1.*' | Should -BeTrue
            Test-VPNConnection -LikeAdapterDHCPServer '10.2.*' | Should -BeFalse
        }
    }

    Context 'the default gateway (LikeAdapterDefaultGateway)' {
        It 'is not a criterion unless given' {
            New-Adapter -Index 1 -Description 'Ethernet Adapter' -Gateway '10.9.0.1'
            Test-VPNConnection | Should -BeFalse
        }

        It 'matches any of the adapter''s gateways with a wildcard' {
            New-Adapter -Index 1 -Description 'Ethernet Adapter' -Gateway '192.168.1.1', '10.9.0.1'
            Test-VPNConnection -LikeAdapterDefaultGateway '10.9.*' | Should -BeTrue
            Test-VPNConnection -LikeAdapterDefaultGateway '172.16.*' | Should -BeFalse
        }
    }

    Context 'the parameters' {
        It 'rejects an empty value for a Like parameter' {
            { Test-VPNConnection -LikeAdapterDescription '' } | Should -Throw
            { Test-VPNConnection -LikeAdapterDHCPServer '' } | Should -Throw
        }

        It 'rejects an empty exclusion list' {
            { Test-VPNConnection -NotMatchAdapterDescription @() } | Should -Throw
        }
    }

    Context 'the adapter tables (-DisplayNetworkAdapterTable)' {
        It 'writes nothing to the host by default' {
            New-Adapter -Index 1 -Description 'Contoso VPN Adapter'
            $null = Test-VPNConnection
            Should -Invoke Write-Host -Times 0 -Exactly
        }

        It 'writes the three adapter tables, in colour, when there is no match' {
            New-Adapter -Index 1 -Description 'Ethernet Adapter'
            $null = Test-VPNConnection -DisplayNetworkAdapterTable
            Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { $Object -like 'All network adapters:*' -and $ForegroundColor -eq 'Magenta' }
            Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { $Object -like 'Filtered to possible VPN network adapters: *' -and $ForegroundColor -eq 'Yellow' }
            Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { $Object -like 'Filtered to possible VPN network adapters (IP Enabled):*' -and $ForegroundColor -eq 'Cyan' }
            Should -Invoke Write-Host -Times 3 -Exactly
        }

        It 'renders the adapter table with its columns' {
            New-Adapter -Index 1 -Description 'Ethernet Adapter'
            $null = Test-VPNConnection -DisplayNetworkAdapterTable
            # The first column is stable across host widths; a narrow host truncates later ones.
            Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { $Object -like 'All network adapters:*DNSDomain*' }
        }

        It 'adds the criterion that matched when there is a match' {
            New-Adapter -Index 1 -Description 'Contoso VPN Adapter'
            $null = Test-VPNConnection -DisplayNetworkAdapterTable
            Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter {
                $Object -eq 'VPN Network Adapter matched on search criteria in parameter [-LikeAdapterDescription]' -and $ForegroundColor -eq 'White'
            }
        }

        It 'names the DNS domain, DHCP server or gateway criterion when that one matched' -ForEach @(
            @{ Parameter = 'LikeAdapterDNSDomain'; Arguments = @{}; Adapter = @{ DnsDomain = 'corp.contoso.com' } }
            @{ Parameter = 'LikeAdapterDHCPServer'; Arguments = @{ LikeAdapterDHCPServer = '10.1.*' }; Adapter = @{ DhcpServer = '10.1.1.1' } }
            @{ Parameter = 'LikeAdapterDefaultGateway'; Arguments = @{ LikeAdapterDefaultGateway = '10.9.*' }; Adapter = @{ Gateway = '10.9.0.1' } }
        ) {
            New-Adapter -Index 1 -Description 'Ethernet Adapter' @Adapter
            $null = Test-VPNConnection -DisplayNetworkAdapterTable @Arguments
            Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter {
                $Object -eq "VPN Network Adapter matched on search criteria in parameter [-$Parameter]"
            }
        }

        It 'checks the description before the DNS domain when both would match' {
            New-Adapter -Index 1 -Description 'Contoso VPN Adapter' -DnsDomain 'corp.contoso.com'
            $null = Test-VPNConnection -DisplayNetworkAdapterTable
            Should -Invoke Write-Host -Times 0 -Exactly -ParameterFilter { $Object -like '*[[]-LikeAdapterDNSDomain]' }
        }
    }
}

Describe 'Test-VPNConnection.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'only defines Test-VPNConnection and runs nothing else' {
        $script:Top | Should -BeNullOrEmpty
    }
}
