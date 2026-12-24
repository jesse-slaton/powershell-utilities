#Requires -Version 7.0
# Behavior tests for Modules/StorageHealth. The module is imported (it only defines functions);
# every CIM call and native tool is mocked, so these run on any OS. Windows-only commands are
# stubbed with Register-CommandStub first so Mock can find them on macOS and Linux.

BeforeDiscovery {
    $script:OnWindows = $env:OS -eq 'Windows_NT'
}

BeforeAll {
    $repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    Import-Module (Join-Path -Path $PSScriptRoot -ChildPath '../TestHelpers.psm1') -Force
    Register-CommandStub -Name Get-CimInstance -Parameter ClassName, Namespace, Filter
    Register-CommandStub -Name Invoke-CimMethod -Parameter ClassName, Namespace, MethodName, Arguments
    Register-CommandStub -Name vssadmin, smartctl
    Register-CommandStub -Name Get-Disk -Parameter Number
    Register-CommandStub -Name Get-Partition -Parameter DriveLetter
    Import-Module (Join-Path -Path $repoRoot -ChildPath 'Modules/StorageHealth/StorageHealth.psd1') -Force

    function New-SmartBuffer {
        # A 512-byte MSStorageDriver_FailurePredictData VendorSpecific buffer: 2 header bytes, then
        # one 12-byte record per attribute ID in $Values (ID, 2 flags, value, worst, 6 raw, reserved).
        param([System.Collections.IDictionary]$Values)
        $buffer = New-Object -TypeName byte[] -ArgumentList 512
        $offset = 2
        # GetEnumerator, not $Values[$id]: an int key on an ordered dictionary indexes by position.
        foreach ($entry in $Values.GetEnumerator()) {
            $buffer[$offset] = [byte]$entry.Key
            $buffer[$offset + 1] = 0x33
            $buffer[$offset + 3] = [byte]$entry.Value
            $buffer[$offset + 4] = [byte]$entry.Value
            $buffer[$offset + 5] = 7
            $offset += 12
        }
        , $buffer
    }
}

AfterAll {
    # The module may already be removed; not an error.
    Remove-Module -Name StorageHealth -Force -ErrorAction SilentlyContinue
    Remove-CommandStub -Name Get-CimInstance, Invoke-CimMethod, vssadmin, smartctl, Get-Disk, Get-Partition
}

Describe 'Get-LastShadowCopyDate' {
    It 'returns the newest InstallDate in the original format, with no colon in the offset' {
        $newest = Get-Date -Year 2026 -Month 11 -Day 5 -Hour 14 -Minute 30 -Second 0
        Mock Get-CimInstance -ModuleName StorageHealth -ParameterFilter { $ClassName -eq 'Win32_ShadowCopy' } {
            [pscustomobject]@{ InstallDate = $newest.AddDays(-3) }
            [pscustomobject]@{ InstallDate = $newest }
            [pscustomobject]@{ InstallDate = $newest.AddDays(-1) }
        }
        $expected = (Get-Date -Date $newest -Format 'ddd, dd MMM yyyy HH:mm zzz') -replace ':(\d{2})$', '$1'
        $result = Get-LastShadowCopyDate
        $result | Should -Be $expected
        $result | Should -Match '^\S+, 05 \S+ 2026 14:30 [+-]\d{4}$'
    }

    It 'returns nothing, without an error, when there are no shadow copies' {
        Mock Get-CimInstance -ModuleName StorageHealth { }
        $result = Get-LastShadowCopyDate -ErrorVariable err
        $result | Should -BeNullOrEmpty
        $err | Should -BeNullOrEmpty
    }

    It 'queries CIM in-process instead of through a loopback Invoke-Command' {
        Mock Get-CimInstance -ModuleName StorageHealth { }
        Mock Invoke-Command -ModuleName StorageHealth { throw 'Invoke-Command must not be used' }
        $null = Get-LastShadowCopyDate
        Should -Invoke Get-CimInstance -ModuleName StorageHealth -Times 1 -Exactly -ParameterFilter { $ClassName -eq 'Win32_ShadowCopy' }
        Should -Invoke Invoke-Command -ModuleName StorageHealth -Times 0 -Exactly
    }

    It 'lets a failed query surface as an error instead of an empty result' {
        # A non-terminating CIM error (as for access denied), raised under the caller's -ErrorAction.
        Mock Get-CimInstance -ModuleName StorageHealth { Write-Error 'Access denied' -ErrorAction $PesterBoundParameters['ErrorAction'] }
        { Get-LastShadowCopyDate } | Should -Throw '*Access denied*'
    }
}

Describe 'Test-ShadowCopy' {
    It 'returns <Expected> for <Count> shadow copies' -ForEach @(
        @{ Count = 0; Expected = $false }
        @{ Count = 1; Expected = $true }
        @{ Count = 3; Expected = $true }
    ) {
        $n = $Count
        Mock Get-CimInstance -ModuleName StorageHealth -ParameterFilter { $ClassName -eq 'Win32_ShadowCopy' } {
            for ($i = 0; $i -lt $n; $i++) { [pscustomobject]@{ ID = "{$i}" } }
        }
        $result = Test-ShadowCopy
        $result | Should -BeOfType [bool]
        $result | Should -Be $Expected
    }

    It 'returns $true for a single object that has no Count property' {
        # The 5.1 bug from the former script: one CIM result is a scalar, not an array.
        Mock Get-CimInstance -ModuleName StorageHealth { New-Object -TypeName psobject }
        Test-ShadowCopy | Should -BeTrue
    }

    It 'lets a failed query surface as an error instead of $false' {
        Mock Get-CimInstance -ModuleName StorageHealth { Write-Error 'Access denied' -ErrorAction $PesterBoundParameters['ErrorAction'] }
        { Test-ShadowCopy } | Should -Throw '*Access denied*'
    }

    It 'does not use Invoke-Command' {
        Mock Get-CimInstance -ModuleName StorageHealth { }
        Mock Invoke-Command -ModuleName StorageHealth { throw 'Invoke-Command must not be used' }
        Test-ShadowCopy | Should -BeFalse
        Should -Invoke Invoke-Command -ModuleName StorageHealth -Times 0 -Exactly
    }
}

Describe 'Get-ShadowCimInstance (private)' {
    It 'queries with Get-CimInstance when the process matches the operating system bitness' {
        Mock Test-Wow64Process -ModuleName StorageHealth { $false }
        Mock Invoke-Wow64CimQuery -ModuleName StorageHealth { throw 'must not be used' }
        Mock Get-CimInstance -ModuleName StorageHealth { [pscustomobject]@{ ID = 1 } }
        $result = @(InModuleScope StorageHealth { Get-ShadowCimInstance -ClassName Win32_ShadowCopy })
        $result.Count | Should -Be 1
        Should -Invoke Get-CimInstance -ModuleName StorageHealth -Times 1 -Exactly -ParameterFilter { $ClassName -eq 'Win32_ShadowCopy' }
    }

    It 'asks for the 64-bit provider from 32-bit PowerShell on 64-bit Windows' {
        # The VSS WMI provider answers "Initialization failure" to a 32-bit caller otherwise.
        Mock Test-Wow64Process -ModuleName StorageHealth { $true }
        Mock Get-CimInstance -ModuleName StorageHealth { throw 'must not be used' }
        Mock Invoke-Wow64CimQuery -ModuleName StorageHealth { [pscustomobject]@{ ID = 1 }; [pscustomobject]@{ ID = 2 } }
        $result = @(InModuleScope StorageHealth { Get-ShadowCimInstance -ClassName Win32_ShadowStorage })
        $result.Count | Should -Be 2
        Should -Invoke Invoke-Wow64CimQuery -ModuleName StorageHealth -Times 1 -Exactly -ParameterFilter { $ClassName -eq 'Win32_ShadowStorage' }
    }

    It 'only accepts the two shadow copy classes' {
        { InModuleScope StorageHealth { Get-ShadowCimInstance -ClassName Win32_LogicalDisk } } | Should -Throw
    }
}

Describe 'Enable-SystemDriveRestore from 32-bit PowerShell' {
    It 'throws before changing anything' {
        $savedSystemDrive = $env:SystemDrive
        try {
            $env:SystemDrive = 'C:'
            Mock Test-Wow64Process -ModuleName StorageHealth { $true }
            Mock Invoke-CimMethod -ModuleName StorageHealth { throw 'must not be called' }
            Mock Invoke-VssAdmin -ModuleName StorageHealth { throw 'must not be called' }
            { Enable-SystemDriveRestore -Confirm:$false } | Should -Throw '*must run in 64-bit PowerShell*'
            Should -Invoke Invoke-CimMethod -ModuleName StorageHealth -Times 0 -Exactly
            Should -Invoke Invoke-VssAdmin -ModuleName StorageHealth -Times 0 -Exactly
        } finally {
            $env:SystemDrive = $savedSystemDrive
        }
    }
}

Describe 'Enable-SystemDriveRestore' {
    BeforeAll {
        $savedSystemDrive = $env:SystemDrive
    }

    BeforeEach {
        $env:SystemDrive = 'C:'
        Mock Invoke-CimMethod -ModuleName StorageHealth { [pscustomobject]@{ ReturnValue = 0 } }
        Mock Invoke-VssAdmin -ModuleName StorageHealth { 'Successfully resized the shadow copy storage association' }
    }

    AfterAll {
        $env:SystemDrive = $savedSystemDrive
    }

    It 'enables System Restore through the SystemRestore CIM class, not Enable-ComputerRestore' {
        $result = Enable-SystemDriveRestore -Confirm:$false
        Should -Invoke Invoke-CimMethod -ModuleName StorageHealth -Times 1 -Exactly -ParameterFilter {
            $Namespace -eq 'root/default' -and $ClassName -eq 'SystemRestore' -and $MethodName -eq 'Enable' -and
            $Arguments.Drive -eq 'C:\' -and $Arguments.WaitTillEnabled -eq $true
        }
        $result | Should -Be 'Successfully resized the shadow copy storage association'
    }

    It 'caps the system drive shadow storage at 10 percent' {
        $null = Enable-SystemDriveRestore -Confirm:$false
        Should -Invoke Invoke-VssAdmin -ModuleName StorageHealth -Times 1 -Exactly -ParameterFilter {
            ($ArgumentList -join ' ') -eq 'resize ShadowStorage /For=C: /On=C: /MaxSize=10%'
        }
    }

    It 'accepts a SystemDrive value that already ends in a backslash' {
        $env:SystemDrive = 'D:\'
        $null = Enable-SystemDriveRestore -Confirm:$false
        Should -Invoke Invoke-CimMethod -ModuleName StorageHealth -Times 1 -Exactly -ParameterFilter { $Arguments.Drive -eq 'D:\' }
        Should -Invoke Invoke-VssAdmin -ModuleName StorageHealth -Times 1 -Exactly -ParameterFilter { $ArgumentList -contains '/For=D:' }
    }

    It 'throws on a non-zero SystemRestore.Enable return value and does not resize' {
        Mock Invoke-CimMethod -ModuleName StorageHealth { [pscustomobject]@{ ReturnValue = 1058 } }
        { Enable-SystemDriveRestore -Confirm:$false } | Should -Throw '*return value 1058*'
        Should -Invoke Invoke-VssAdmin -ModuleName StorageHealth -Times 0 -Exactly
    }

    It 'changes nothing with -WhatIf' {
        Enable-SystemDriveRestore -WhatIf
        Should -Invoke Invoke-CimMethod -ModuleName StorageHealth -Times 0 -Exactly
        Should -Invoke Invoke-VssAdmin -ModuleName StorageHealth -Times 0 -Exactly
    }

    It 'throws when SystemDrive is not set' {
        $env:SystemDrive = $null
        { Enable-SystemDriveRestore -Confirm:$false } | Should -Throw '*SystemDrive*'
        Should -Invoke Invoke-CimMethod -ModuleName StorageHealth -Times 0 -Exactly
    }
}

Describe 'Enable-SystemDriveRestore with a failing vssadmin' {
    # No Invoke-VssAdmin mock here: the real helper runs, so the -ErrorAction Stop at the call
    # site is what turns a vssadmin failure into a terminating error.
    BeforeAll {
        $savedSystemDrive = $env:SystemDrive
    }

    BeforeEach {
        $env:SystemDrive = 'C:'
        Mock Invoke-CimMethod -ModuleName StorageHealth { [pscustomobject]@{ ReturnValue = 0 } }
    }

    AfterAll {
        $env:SystemDrive = $savedSystemDrive
    }

    It 'throws when vssadmin exits non-zero' {
        Mock vssadmin -ModuleName StorageHealth { $global:LASTEXITCODE = 2; 'Error: Access is denied.' }
        { Enable-SystemDriveRestore -Confirm:$false } | Should -Throw '*vssadmin.exe resize ShadowStorage /For=C: /On=C: /MaxSize=10% failed with exit code 2*'
    }

    It 'throws when vssadmin prints an error but exits with 0' {
        Mock vssadmin -ModuleName StorageHealth { $global:LASTEXITCODE = 0; 'Error: The specified volume is not supported.' }
        { Enable-SystemDriveRestore -Confirm:$false } | Should -Throw '*The specified volume is not supported*'
    }
}

Describe 'Invoke-VssAdmin (private)' {
    It 'passes each argument to vssadmin.exe and returns its output' {
        Mock vssadmin -ModuleName StorageHealth { $global:LASTEXITCODE = 0; 'line 1'; 'line 2' }
        $result = InModuleScope StorageHealth { Invoke-VssAdmin -ArgumentList 'list', 'shadowstorage' }
        $result | Should -Be @('line 1', 'line 2')
        Should -Invoke vssadmin -ModuleName StorageHealth -Times 1 -Exactly -ParameterFilter {
            # A stub on macOS and Linux collects the arguments in StubRemainingArguments; the real
            # vssadmin.exe on Windows gets them in $args.
            ((@($args) + @($StubRemainingArguments) | Where-Object { $_ }) -join " ") -eq "list shadowstorage"
        }
    }

    It 'writes an error with the exit code and output on failure' {
        Mock vssadmin -ModuleName StorageHealth { $global:LASTEXITCODE = 2; 'Error: Access is denied.' }
        $result = InModuleScope StorageHealth { Invoke-VssAdmin -ArgumentList 'resize', 'ShadowStorage' -ErrorVariable err -ErrorAction SilentlyContinue; $err } # keep the expected error off the console; -ErrorVariable still captures it
        "$result" | Should -Match 'vssadmin\.exe resize ShadowStorage failed with exit code 2: Error: Access is denied\.'
    }

    It 'writes an error when vssadmin reports an error but exits with 0' {
        # vssadmin exit codes are undocumented; an "Error:" line is the reliable failure signal.
        Mock vssadmin -ModuleName StorageHealth { $global:LASTEXITCODE = 0; 'vssadmin 1.1 - Volume Shadow Copy Service administrative command-line tool'; 'Error: The specified volume is not supported.' }
        $result = InModuleScope StorageHealth { Invoke-VssAdmin -ArgumentList 'resize', 'ShadowStorage' -ErrorVariable err -ErrorAction SilentlyContinue; $err } # keep the expected error off the console; -ErrorVariable still captures it
        "$result" | Should -Match 'vssadmin\.exe resize ShadowStorage failed with exit code 0: .*Error: The specified volume is not supported\.'
    }
}

Describe 'Get-ShadowStorageMaxSize' {
    BeforeAll {
        $savedSystemDrive = $env:SystemDrive
        $volumeId = '\\?\Volume{0c4d8f2e-1111-2222-3333-444455556666}\'
        $otherId = '\\?\Volume{9f9f9f9f-aaaa-bbbb-cccc-ddddeeeeffff}\'
    }

    BeforeEach {
        $env:SystemDrive = 'C:'
        Mock Get-CimInstance -ModuleName StorageHealth -ParameterFilter { $ClassName -eq 'Win32_Volume' } {
            [pscustomobject]@{ DeviceID = $volumeId; Capacity = 500GB }
        }
        Mock Get-CimInstance -ModuleName StorageHealth -ParameterFilter { $ClassName -eq 'Win32_ShadowStorage' } {
            [pscustomobject]@{ Volume = [pscustomobject]@{ DeviceID = $otherId }; MaxSpace = 1GB }
            [pscustomobject]@{ Volume = [pscustomobject]@{ DeviceID = $volumeId }; MaxSpace = 50GB }
        }
    }

    AfterAll {
        $env:SystemDrive = $savedSystemDrive
    }

    It 'returns the system drive association as a percentage of capacity and in GB' {
        $result = Get-ShadowStorageMaxSize
        $result.Drive | Should -Be 'C:'
        $result.MaxSpacePercent | Should -Be 10
        $result.MaxSpaceGB | Should -Be 50
        Should -Invoke Get-CimInstance -ModuleName StorageHealth -Times 1 -Exactly -ParameterFilter {
            $ClassName -eq 'Win32_Volume' -and $Filter -eq "DriveLetter='C:'"
        }
    }

    It 'rounds both values to two decimals' {
        Mock Get-CimInstance -ModuleName StorageHealth -ParameterFilter { $ClassName -eq 'Win32_Volume' } {
            [pscustomobject]@{ DeviceID = $volumeId; Capacity = 300GB }
        }
        Mock Get-CimInstance -ModuleName StorageHealth -ParameterFilter { $ClassName -eq 'Win32_ShadowStorage' } {
            [pscustomobject]@{ Volume = [pscustomobject]@{ DeviceID = $volumeId }; MaxSpace = 20GB + 123456789 }
        }
        $result = Get-ShadowStorageMaxSize
        $result.MaxSpacePercent | Should -Be 6.7
        $result.MaxSpaceGB | Should -Be 20.11
    }

    It 'throws when the system drive has no shadow storage association' {
        Mock Get-CimInstance -ModuleName StorageHealth -ParameterFilter { $ClassName -eq 'Win32_ShadowStorage' } {
            [pscustomobject]@{ Volume = [pscustomobject]@{ DeviceID = $otherId }; MaxSpace = 1GB }
        }
        { Get-ShadowStorageMaxSize } | Should -Throw '*no shadow storage association for C:*'
    }

    It 'throws when no volume matches the system drive' {
        Mock Get-CimInstance -ModuleName StorageHealth -ParameterFilter { $ClassName -eq 'Win32_Volume' } { }
        { Get-ShadowStorageMaxSize } | Should -Throw '*no volume found for C:*'
    }

    It 'reads the shadow storage through the 64-bit provider from 32-bit PowerShell on 64-bit Windows' {
        # A plain Win32_ShadowStorage query fails there with "Initialization failure".
        Mock Test-Wow64Process -ModuleName StorageHealth { $true }
        Mock Invoke-Wow64CimQuery -ModuleName StorageHealth -ParameterFilter { $ClassName -eq 'Win32_ShadowStorage' } {
            [pscustomobject]@{ Volume = [pscustomobject]@{ DeviceID = $volumeId }; MaxSpace = 50GB }
        }
        (Get-ShadowStorageMaxSize).MaxSpaceGB | Should -Be 50
        Should -Invoke Invoke-Wow64CimQuery -ModuleName StorageHealth -Times 1 -Exactly
        Should -Invoke Get-CimInstance -ModuleName StorageHealth -Times 0 -Exactly -ParameterFilter { $ClassName -eq 'Win32_ShadowStorage' }
    }
}

Describe 'ConvertFrom-SmartVendorSpecific (private)' {
    It 'returns one record per used slot, each with its own fields' {
        $buffer = New-SmartBuffer -Values ([ordered]@{ 5 = 100; 197 = 98 })
        $buffer[2 + 12 + 10] = 9
        $result = @(InModuleScope StorageHealth -Parameters @{ Buffer = $buffer } { param($Buffer) ConvertFrom-SmartVendorSpecific -VendorSpecific $Buffer })
        $result.Count | Should -Be 2
        @($result.AttrID) | Should -Be @(5, 197)
        @($result.AttrValue) | Should -Be @(100, 98)
        $result[0].StatusFlag1 | Should -Be 0x33
        $result[1].Raws | Should -Be @(7, 0, 0, 0, 0, 9)
    }

    It 'ignores bytes past the 30-entry attribute table' {
        $buffer = New-SmartBuffer -Values ([ordered]@{ 9 = 99 })
        $buffer[2 + 30 * 12] = 200
        $result = @(InModuleScope StorageHealth -Parameters @{ Buffer = $buffer } { param($Buffer) ConvertFrom-SmartVendorSpecific -VendorSpecific $Buffer })
        @($result.AttrID) | Should -Be @(9)
    }

    It 'returns nothing for an empty buffer' {
        InModuleScope StorageHealth { ConvertFrom-SmartVendorSpecific -VendorSpecific @() } | Should -BeNullOrEmpty
    }

    It 'returns nothing for a null buffer without throwing under strict mode' {
        InModuleScope StorageHealth { ConvertFrom-SmartVendorSpecific -VendorSpecific $null } | Should -BeNullOrEmpty
    }
}

Describe 'Get-SmartAttribute' {
    BeforeEach {
        Mock Test-IsAdministrator -ModuleName StorageHealth { $true }
        Mock Get-CimInstance -ModuleName StorageHealth -ParameterFilter { $ClassName -eq 'MSStorageDriver_FailurePredictData' } {
            [pscustomobject]@{ InstanceName = 'DISK_A_0'; VendorSpecific = (New-SmartBuffer -Values ([ordered]@{ 5 = 100; 194 = 40 })) }
            [pscustomobject]@{ InstanceName = 'DISK_B_0'; VendorSpecific = (New-SmartBuffer -Values ([ordered]@{ 9 = 95 })) }
        }
    }

    It 'returns each disk''s attributes labeled with the disk' {
        $result = @(Get-SmartAttribute)
        $result.Count | Should -Be 3
        @($result | ForEach-Object { '{0}:{1}={2}' -f $_.InstanceName, $_.AttrID, $_.AttrValue }) |
            Should -Be @('DISK_A_0:5=100', 'DISK_A_0:194=40', 'DISK_B_0:9=95')
        Should -Invoke Get-CimInstance -ModuleName StorageHealth -Times 1 -Exactly -ParameterFilter { $Namespace -eq 'root\WMI' }
    }

    It 'throws in a session that is not elevated instead of relaunching powershell.exe' {
        Mock Test-IsAdministrator -ModuleName StorageHealth { $false }
        Mock Start-Process -ModuleName StorageHealth { }
        { Get-SmartAttribute } | Should -Throw '*elevated*'
        Should -Invoke Start-Process -ModuleName StorageHealth -Times 0 -Exactly
        Should -Invoke Get-CimInstance -ModuleName StorageHealth -Times 0 -Exactly
    }
}

Describe 'Get-DriveHealth -Source Wmi' {
    BeforeEach {
        Mock Get-Disk -ModuleName StorageHealth {
            [pscustomobject]@{ FriendlyName = 'Disk A'; SerialNumber = 'SN-A'; BusType = 'SATA'; FirmwareVersion = '1.0'; Path = '\\?\scsi#disk&ven_a#4&aaa&0&000000#{53f56307}' }
            [pscustomobject]@{ FriendlyName = 'Disk B'; SerialNumber = 'SN-B'; BusType = 'NVMe'; FirmwareVersion = '2.0'; Path = '\\?\scsi#disk&ven_b#4&bbb&0&000100#{53f56307}' }
            [pscustomobject]@{ FriendlyName = 'Disk C'; SerialNumber = 'SN-C'; BusType = 'SATA'; FirmwareVersion = '3.0'; Path = '\\?\scsi#disk&ven_c#4&ccc&0&000200#{53f56307}' }
            [pscustomobject]@{ FriendlyName = 'Virtual'; SerialNumber = 'SN-V'; BusType = 'File Backed Virtual'; FirmwareVersion = '0'; Path = '\\?\scsi#disk&ven_v#4&vvv&0&000300#{53f56307}' }
        }
        Mock Get-CimInstance -ModuleName StorageHealth -ParameterFilter { $ClassName -eq 'MSStorageDriver_FailurePredictData' } {
            [pscustomobject]@{ InstanceName = 'SCSI\Disk&Ven_A\4&aaa&0&000000_0'; VendorSpecific = (New-SmartBuffer -Values ([ordered]@{ 5 = 100; 9 = 50; 187 = 99; 188 = 98; 197 = 97; 198 = 96 })) }
            [pscustomobject]@{ InstanceName = 'SCSI\Disk&Ven_B\4&bbb&0&000100_0'; VendorSpecific = (New-SmartBuffer -Values ([ordered]@{ 5 = 80; 187 = 70 })) }
            [pscustomobject]@{ InstanceName = 'SCSI\Disk&Ven_V\4&vvv&0&000300_0'; VendorSpecific = (New-SmartBuffer -Values ([ordered]@{ 5 = 1 })) }
        }
    }

    It 'puts each attribute''s own value in its column' {
        $a = @(Get-DriveHealth) | Where-Object { $_.SerialNumber -eq 'SN-A' }
        @($a.ReallocatedSectorsCount, $a.ReportedUncorrectableErrors, $a.CommandTimeout, $a.CurrentPendingSectorCount, $a.UncorrectableSectorCount) |
            Should -Be @(100, 99, 98, 97, 96)
        @($a.FriendlyName, $a.BusType, $a.FirmwareVersion) | Should -Be @('Disk A', 'SATA', '1.0')
        $a.DriveLetter | Should -BeNullOrEmpty
    }

    It 'leaves an attribute the disk does not report empty instead of carrying it over' {
        $b = @(Get-DriveHealth) | Where-Object { $_.SerialNumber -eq 'SN-B' }
        @($b.ReallocatedSectorsCount, $b.ReportedUncorrectableErrors) | Should -Be @(80, 70)
        $b.CommandTimeout | Should -BeNullOrEmpty
        $b.UncorrectableSectorCount | Should -BeNullOrEmpty
    }

    It 'returns objects only for listed bus types with SMART data' {
        @(Get-DriveHealth | ForEach-Object SerialNumber) | Should -Be @('SN-A', 'SN-B')
    }

    It 'skips a disk whose <Case> without throwing under strict mode' -ForEach @(
        @{ Case = 'Path is null'; Disk = [pscustomobject]@{ FriendlyName = 'NoPath'; BusType = 'SATA'; Path = $null } }
        @{ Case = 'Path is short'; Disk = [pscustomobject]@{ FriendlyName = 'Short'; BusType = 'SATA'; Path = 'scsi#disk' } }
        @{ Case = 'Path is missing'; Disk = [pscustomobject]@{ FriendlyName = 'Missing'; BusType = 'SATA' } }
    ) {
        Mock Get-Disk -ModuleName StorageHealth { $Disk }
        @(Get-DriveHealth).Count | Should -Be 0
    }
}

Describe 'Get-DriveHealth -Source Smartctl' {
    BeforeAll {
        $smartctlC = @(
            'smartctl 7.4 2023-08-01 r5530 [x86_64-w64-mingw32-w10-22H2] (sf-7.4-1)'
            'ID# ATTRIBUTE_NAME          FLAG     VALUE WORST THRESH TYPE      UPDATED  WHEN_FAILED RAW_VALUE'
            '  5 Reallocated_Sector_Ct   0x0033   100   100   010    Pre-fail  Always       -       0'
            '187 Reported_Uncorrect      0x0032   099   099   000    Old_age   Always       -       1'
            '188 Command_Timeout         0x0032   098   098   000    Old_age   Always       -       2'
            '197 Current_Pending_Sector  0x0012   097   097   000    Old_age   Always       -       3'
            '198 Offline_Uncorrectable   0x0010   096   096   000    Old_age   Offline      -       4'
        )
        $smartctlD = @(
            '  5 Reallocated_Sector_Ct   0x0033   090   090   010    Pre-fail  Always       -       12'
        )
    }

    BeforeEach {
        Mock Get-CimInstance -ModuleName StorageHealth -ParameterFilter { $ClassName -eq 'Win32_LogicalDisk' } {
            [pscustomobject]@{ DeviceID = 'C:' }
            [pscustomobject]@{ DeviceID = 'D:' }
            [pscustomobject]@{ DeviceID = 'E:' }
        }
        Mock Invoke-Smartctl -ModuleName StorageHealth -ParameterFilter { $Device -eq 'C:' } { $smartctlC }
        Mock Invoke-Smartctl -ModuleName StorageHealth -ParameterFilter { $Device -eq 'D:' } { $smartctlD }
        Mock Invoke-Smartctl -ModuleName StorageHealth -ParameterFilter { $Device -eq 'E:' } { 'Read SMART Data failed' }
        Mock Get-Partition -ModuleName StorageHealth { [pscustomobject]@{ DiskNumber = [int][char]"$DriveLetter" - [int][char]'C' } }
        Mock Get-Disk -ModuleName StorageHealth { [pscustomobject]@{ FriendlyName = "Disk $Number"; SerialNumber = "SN-$Number"; BusType = 'SATA'; FirmwareVersion = '1.0' } }
    }

    It 'reports every fixed drive with attributes, not only the last one' {
        $result = @(Get-DriveHealth -Source Smartctl)
        @($result.DriveLetter) | Should -Be @('C:', 'D:')
        Should -Invoke Get-CimInstance -ModuleName StorageHealth -Times 1 -Exactly -ParameterFilter { $Filter -eq 'DriveType=3' }
    }

    It 'reports null disk details when a partition or disk is missing instead of throwing under strict mode' -ForEach @(
        @{ Case = 'no partition'; Partition = $null; Disk = $null }
        @{ Case = 'partition but no disk'; Partition = [pscustomobject]@{ DiskNumber = 0 }; Disk = $null }
    ) {
        Mock Get-CimInstance -ModuleName StorageHealth -ParameterFilter { $ClassName -eq 'Win32_LogicalDisk' } {
            [pscustomobject]@{ DeviceID = 'C:' }
        }
        Mock Get-Partition -ModuleName StorageHealth { $Partition }
        Mock Get-Disk -ModuleName StorageHealth { $Disk }
        $result = @(Get-DriveHealth -Source Smartctl)
        $result.Count | Should -Be 1
        @($result[0].FriendlyName, $result[0].SerialNumber, $result[0].BusType, $result[0].FirmwareVersion) | Should -Be @($null, $null, $null, $null)
        $result[0].ReallocatedSectorsCount | Should -Be 100
    }

    It 'reads the VALUE column of each attribute and the disk details once per drive' {
        $result = @(Get-DriveHealth -Source Smartctl)
        $c = $result[0]
        @($c.ReallocatedSectorsCount, $c.ReportedUncorrectableErrors, $c.CommandTimeout, $c.CurrentPendingSectorCount, $c.UncorrectableSectorCount) |
            Should -Be @(100, 99, 98, 97, 96)
        @($c.FriendlyName, $c.SerialNumber) | Should -Be @('Disk 0', 'SN-0')
        $d = $result[1]
        @($d.ReallocatedSectorsCount, $d.SerialNumber) | Should -Be @(90, 'SN-1')
        $d.ReportedUncorrectableErrors | Should -BeNullOrEmpty
        Should -Invoke Get-Partition -ModuleName StorageHealth -Times 2 -Exactly
    }
}

Describe 'Invoke-Smartctl (private)' {
    It 'returns the output for a disk-state exit bit and passes -A and the device' {
        Mock smartctl -ModuleName StorageHealth { $global:LASTEXITCODE = 32; 'attribute table' }
        InModuleScope StorageHealth { Invoke-Smartctl -Device 'C:' } | Should -Be 'attribute table'
        Should -Invoke smartctl -ModuleName StorageHealth -Times 1 -Exactly -ParameterFilter {
            # A stub on macOS and Linux collects the arguments in StubRemainingArguments; a real
            # smartctl gets them in $args.
            ((@($args) + @($StubRemainingArguments) | Where-Object { $_ }) -join " ") -eq "-A C:"
        }
    }

    It 'writes an error for exit bit 2 when no attribute table was printed' {
        Mock smartctl -ModuleName StorageHealth { $global:LASTEXITCODE = 4; 'Read SMART Data failed: Input/output error' }
        $result = InModuleScope StorageHealth { $out = Invoke-Smartctl -Device 'C:' -ErrorVariable err -ErrorAction SilentlyContinue; [pscustomobject]@{ Out = $out; Err = $err } } # keep the expected error off the console; -ErrorVariable still captures it
        $result.Out | Should -BeNullOrEmpty
        "$($result.Err)" | Should -Match 'smartctl -A C: failed with exit code 4: Read SMART Data failed'
    }

    It 'returns the table for exit bit 2 when the attribute table was still printed' {
        Mock smartctl -ModuleName StorageHealth {
            $global:LASTEXITCODE = 4 + 32
            'Warning! SMART Attribute Data Structure error: invalid SMART checksum.'
            'ID# ATTRIBUTE_NAME          FLAG     VALUE WORST THRESH TYPE      UPDATED  WHEN_FAILED RAW_VALUE'
            '  9 Power_On_Hours          0x0032   099   099   000    Old_age   Always       -       1234'
        }
        $result = InModuleScope StorageHealth { $out = Invoke-Smartctl -Device 'C:' -ErrorVariable err -ErrorAction SilentlyContinue; [pscustomobject]@{ Out = $out; Err = $err } } # keep the expected error off the console; -ErrorVariable still captures it
        @($result.Out).Count | Should -Be 3
        $result.Err | Should -BeNullOrEmpty
    }

    It 'writes an error when smartctl cannot open the device' {
        Mock smartctl -ModuleName StorageHealth { $global:LASTEXITCODE = 2; 'Smartctl open device: C: failed' }
        $result = InModuleScope StorageHealth { Invoke-Smartctl -Device 'C:' -ErrorVariable err -ErrorAction SilentlyContinue; $err } # keep the expected error off the console; -ErrorVariable still captures it
        "$result" | Should -Match 'smartctl -A C: failed with exit code 2'
    }
}

Describe 'Test-IsAdministrator (private)' {
    It 'returns a boolean on Windows' -Skip:($env:OS -ne 'Windows_NT') {
        InModuleScope StorageHealth { Test-IsAdministrator } | Should -BeOfType [bool]
    }
}

Describe 'Test-SSD' {
    It 'returns <Expected> when rotation rate is <Rotation> and seek penalty is <Seek>' -ForEach @(
        @{ Rotation = $true; Seek = $true; Expected = $false }
        @{ Rotation = $false; Seek = $true; Expected = $true }
        @{ Rotation = $true; Seek = $false; Expected = $true }
        @{ Rotation = $false; Seek = $false; Expected = $true }
    ) {
        $r = $Rotation
        $s = $Seek
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth -ParameterFilter { $Check -eq 'HasNominalMediaRotationRate' } { $r }
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth -ParameterFilter { $Check -eq 'HasSeekPenalty' } { $s }
        $result = Test-SSD -PhysicalDiskId 1 -Confirm:$false
        $result | Should -BeOfType [bool]
        $result | Should -Be $Expected
        Should -Invoke Invoke-SsdNativeCheck -ModuleName StorageHealth -Times 2 -Exactly -ParameterFilter { $DriveString -eq '\\.\PhysicalDrive1' }
    }

    It 'counts a failed check as a spinning disk and lets the other check decide' {
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth -ParameterFilter { $Check -eq 'HasNominalMediaRotationRate' } { throw 'Access is denied' }
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth -ParameterFilter { $Check -eq 'HasSeekPenalty' } { $false }
        Test-SSD -PhysicalDiskId 0 -Confirm:$false | Should -BeTrue
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth -ParameterFilter { $Check -eq 'HasSeekPenalty' } { $true }
        Test-SSD -PhysicalDiskId 0 -Confirm:$false | Should -BeFalse
    }

    It 'returns one result per disk number from the pipeline' {
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth { $DriveString -ne '\\.\PhysicalDrive2' }
        $result = @(0, 2 | Test-SSD -Confirm:$false)
        $result | Should -Be @($false, $true)
    }

    It 'writes one error naming the disk and both messages, and no output, when both checks fail' {
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth -ParameterFilter { $Check -eq 'HasNominalMediaRotationRate' } { throw 'Rotation boom' }
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth -ParameterFilter { $Check -eq 'HasSeekPenalty' } { throw 'Seek boom' }
        $all = @(Test-SSD -PhysicalDiskId 3 -Confirm:$false 2>&1)
        $result = @($all | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
        $errs = @($all | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $result.Count | Should -Be 0
        $errs.Count | Should -Be 1
        $errs[0].Exception.Message | Should -Match 'physical disk 3'
        $errs[0].Exception.Message | Should -Match 'Rotation boom'
        $errs[0].Exception.Message | Should -Match 'Seek boom'
        $errs[0].CategoryInfo.Category | Should -Be 'ReadError'
        $errs[0].FullyQualifiedErrorId | Should -Match 'TestSSD.BothChecksFailed'
        $errs[0].TargetObject | Should -Be 3
    }

    It 'writes no error when only the <Failing> check fails' -ForEach @(
        @{ Failing = 'rotation'; RotThrows = $true; SeekThrows = $false; Expected = $true }
        @{ Failing = 'seek penalty'; RotThrows = $false; SeekThrows = $true; Expected = $true }
    ) {
        $rt = $RotThrows
        $st = $SeekThrows
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth -ParameterFilter { $Check -eq 'HasNominalMediaRotationRate' } { if ($rt) { throw 'x' } $false }
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth -ParameterFilter { $Check -eq 'HasSeekPenalty' } { if ($st) { throw 'x' } $false }
        $all = @(Test-SSD -PhysicalDiskId 0 -Confirm:$false 2>&1)
        $result = @($all | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
        $errs = @($all | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $result | Should -Be @($Expected)
        $errs.Count | Should -Be 0
    }

    It 'keeps going after a disk whose checks both fail and outputs the others in order' {
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth {
            if ($DriveString -eq '\\.\PhysicalDrive1') { throw "boom $Check" }
            $DriveString -ne '\\.\PhysicalDrive2'
        }
        # The foreach gives a stray 'continue' in Test-SSD a loop to land on, so a
        # return-to-continue regression fails here instead of skipping the assertions.
        $all = @(foreach ($pass in 1) { 0, 1, 2 | Test-SSD -Confirm:$false 2>&1 })
        $result = @($all | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
        $errs = @($all | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $result | Should -Be @($false, $true)
        $errs.Count | Should -Be 1
        $errs[0].Exception.Message | Should -Match 'physical disk 1'
    }

    It 'pins -ErrorAction Continue so a caller preference of <Preference> does not stop the pipeline' -ForEach @(
        @{ Preference = 'Stop' }
        @{ Preference = 'SilentlyContinue' }
    ) {
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth {
            if ($DriveString -eq '\\.\PhysicalDrive1') { throw "boom $Check" }
            $true
        }
        # The pinned Write-Error -ErrorAction Continue wins over the caller's -ErrorAction
        # for the Write-Error call itself, so the error stays non-terminating and the error
        # stream still receives it; the later disk is still processed.
        $all = @(foreach ($pass in 1) { 0, 1, 2 | Test-SSD -Confirm:$false -ErrorAction $Preference 2>&1 })
        $result = @($all | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
        $errs = @($all | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $result | Should -Be @($false, $false)
        $errs.Count | Should -Be 1
    }

    It 'reports the underlying failure text, not the method-call wrapper, when both checks fail' {
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth {
            $inner = [System.ComponentModel.Win32Exception]::new("Incorrect function.`r`n")
            throw [System.Management.Automation.MethodInvocationException]::new(
                "Exception calling `"$Check`" with `"1`" argument(s): `"Incorrect function.`"", $inner)
        }
        $errs = @(Test-SSD -PhysicalDiskId 4 -Confirm:$false 2>&1 |
                Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $errs.Count | Should -Be 1
        $errs[0].Exception.Message | Should -BeExactly ('Cannot determine whether physical disk 4 is an SSD: both checks failed. ' +
            'HasNominalMediaRotationRate: Incorrect function.; HasSeekPenalty: Incorrect function.')
    }

    It 'calls nothing and outputs nothing under -WhatIf, and says so for each disk' {
        Mock Invoke-SsdNativeCheck -ModuleName StorageHealth { $false }
        $all = @(0, 1 | Test-SSD -WhatIf -Verbose 4>&1)
        @($all | Where-Object { $_ -isnot [System.Management.Automation.VerboseRecord] }).Count | Should -Be 0
        $skipped = @($all | Where-Object { "$_" -like '*was not checked*' })
        $skipped.Count | Should -Be 2
        "$($skipped[0])" | Should -BeLike '*disk 0*'
        "$($skipped[1])" | Should -BeLike '*disk 1*'
        Should -Invoke Invoke-SsdNativeCheck -ModuleName StorageHealth -Times 0 -Exactly
    }
}

Describe 'Invoke-SsdNativeCheck (private)' {
    It 'compiles the detection class with both public checks' {
        $type = InModuleScope StorageHealth {
            if (-not ('Util.DetectSSD' -as [type])) { Add-Type -TypeDefinition (Get-SsdNativeSource) }
            [type]'Util.DetectSSD'
        }
        foreach ($name in 'HasSeekPenalty', 'HasNominalMediaRotationRate') {
            $method = $type.GetMethod($name)
            $method | Should -Not -BeNullOrEmpty -Because "$name is called by Invoke-SsdNativeCheck"
            $method.IsStatic | Should -BeTrue
            $method.ReturnType | Should -Be ([bool])
        }
    }

    It 'rejects an unknown check name' {
        { InModuleScope StorageHealth { Invoke-SsdNativeCheck -Check 'Bogus' -DriveString '\\.\PhysicalDrive0' } } | Should -Throw
    }
}

Describe 'ConvertTo-DriveHealthRecord (private)' {
    It 'maps the SMART attribute values into the named columns' {
        $disk = [pscustomobject]@{
            FriendlyName    = 'Disk A'
            SerialNumber    = 'SN-A'
            BusType         = 'SATA'
            FirmwareVersion = '1.0'
        }
        $values = @{ 5 = 100; 187 = 99; 188 = 98; 197 = 97; 198 = 96 }
        $result = InModuleScope StorageHealth -Parameters @{ Disk = $disk; Values = $values } {
            param($Disk, $Values)
            ConvertTo-DriveHealthRecord -DriveLetter 'C:' -Disk $Disk -Values $Values
        }
        $result.DriveLetter | Should -Be 'C:'
        $result.FriendlyName | Should -Be 'Disk A'
        @($result.ReallocatedSectorsCount, $result.ReportedUncorrectableErrors, $result.CommandTimeout, $result.CurrentPendingSectorCount, $result.UncorrectableSectorCount) |
            Should -Be @(100, 99, 98, 97, 96)
    }

    It 'leaves attributes that are absent as $null' {
        $disk = [pscustomobject]@{ FriendlyName = 'Disk B'; SerialNumber = 'SN-B'; BusType = 'NVMe'; FirmwareVersion = '2.0' }
        $values = @{ 5 = 80 }
        $result = InModuleScope StorageHealth -Parameters @{ Disk = $disk; Values = $values } {
            param($Disk, $Values)
            ConvertTo-DriveHealthRecord -DriveLetter $null -Disk $Disk -Values $Values
        }
        $result.DriveLetter | Should -BeNullOrEmpty
        $result.ReallocatedSectorsCount | Should -Be 80
        $result.ReportedUncorrectableErrors | Should -BeNullOrEmpty
    }

    It 'leaves every disk detail null when the disk is null under strict mode' {
        $values = @{ 5 = 80 }
        $result = InModuleScope StorageHealth -Parameters @{ Values = $values } {
            param($Values)
            ConvertTo-DriveHealthRecord -DriveLetter 'C:' -Disk $null -Values $Values
        }
        $result.DriveLetter | Should -Be 'C:'
        @($result.FriendlyName, $result.SerialNumber, $result.BusType, $result.FirmwareVersion) | Should -Be @($null, $null, $null, $null)
        $result.ReallocatedSectorsCount | Should -Be 80
    }
}
