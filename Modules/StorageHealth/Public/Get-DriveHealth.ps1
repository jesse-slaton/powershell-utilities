function Get-DriveHealth {
    <#
    .SYNOPSIS
        Returns selected SMART health attributes for each disk, read from WMI or from smartctl.

    .DESCRIPTION
        Returns one object per disk with DriveLetter, FriendlyName, SerialNumber, BusType,
        FirmwareVersion and the normalized values (not raw counts) of five SMART attributes:
        ReallocatedSectorsCount (5), ReportedUncorrectableErrors (187), CommandTimeout (188),
        CurrentPendingSectorCount (197) and UncorrectableSectorCount (198). An attribute the
        disk does not report is $null. A disk with no SMART data gets no object. Read-only.

        -Source Wmi (the default) lists disks with Get-Disk whose BusType is ATA, SATA, RAID,
        NVMe, USB or SAS, and parses each disk's MSStorageDriver_FailurePredictData instance
        from root\WMI. DriveLetter is $null on this path.

        -Source Smartctl runs smartctl -A for each fixed logical disk (Win32_LogicalDisk,
        DriveType 3) and reads the VALUE column of its attribute table. FriendlyName,
        SerialNumber, BusType and FirmwareVersion come from the disk that holds the drive
        letter.

        Merges the old Wmi drive-health script and the old Smartctl drive-health sensor (that
        sensor now lives in tanium-powershell). Fixed on the way: each attribute is read from its own
        record (the old Wmi script put the last attribute's value in every column and carried
        values over from the previous disk), and every drive is reported (the old sensor kept
        only the last drive).

    .PARAMETER Source
        Wmi (the default) to read SMART data from root\WMI, or Smartctl to run smartctl.

    .EXAMPLE
        Get-DriveHealth | Format-Table -AutoSize

        Shows the SMART health attributes of every physical disk.

    .EXAMPLE
        Get-DriveHealth -Source Smartctl | Where-Object { $_.ReallocatedSectorsCount -lt 100 }

        Lists fixed drives whose reallocated-sectors value has dropped below 100.

    .NOTES
        Windows only. Requires administrator rights and the Storage module (Get-Disk,
        Get-Partition). -Source Smartctl also requires smartctl.exe (smartmontools) on PATH.
        Runs on PowerShell 7. Part of the StorageHealth module.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/StorageHealth/Get-DriveHealth/
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [ValidateSet('Wmi', 'Smartctl')]
        [string]$Source = 'Wmi'
    )

    if ($Source -eq 'Wmi') {
        $smartData = @(Get-CimInstance -Namespace 'root\WMI' -ClassName MSStorageDriver_FailurePredictData -ErrorAction Stop)
        $busTypes = 'ATA', 'SATA', 'RAID', 'NVMe', 'USB', 'SAS'
        foreach ($disk in @(Get-Disk | Where-Object { $busTypes -contains "$($_.BusType)" })) {
            $pathProperty = $disk.PSObject.Properties['Path']
            if ($null -eq $pathProperty -or $null -eq $pathProperty.Value) { continue }
            $pathParts = @("$($pathProperty.Value)" -split '#')
            if ($pathParts.Count -lt 3 -or [string]::IsNullOrEmpty($pathParts[2])) { continue }
            $instance = $pathParts[2]
            $smart = @($smartData | Where-Object { "$($_.InstanceName)" -match [regex]::Escape($instance) }) | Select-Object -First 1
            if (-not $smart) { continue }
            $values = @{}
            foreach ($attribute in @(ConvertFrom-SmartVendorSpecific -VendorSpecific $smart.VendorSpecific)) {
                $values[[int]$attribute.AttrID] = [int]$attribute.AttrValue
            }
            if ($values.Count -eq 0) { continue }
            ConvertTo-DriveHealthRecord -DriveLetter $null -Disk $disk -Values $values
        }
        return
    }

    $pattern = '^\s*(\d+)\s+(\w+)\s+(\w+)\s+(\d+)\s+(\d+)\s+([\d-]+)\s+([\w-]+)\s+(\w+)\s+([\w-]+)\s+(\d+)'
    foreach ($drive in @(Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction Stop)) {
        $letter = "$($drive.DeviceID)"
        $values = @{}
        foreach ($line in @(Invoke-Smartctl -Device $letter)) {
            if ("$line" -match $pattern) {
                $values[[int]$Matches[1]] = [int]$Matches[4]
            }
        }
        if ($values.Count -eq 0) { continue }
        # A drive letter with no partition just leaves the disk details empty.
        $partition = Get-Partition -DriveLetter $letter.Substring(0, 1) -ErrorAction SilentlyContinue | Select-Object -First 1
        # A missing disk number also just leaves the disk details empty.
        $disk = if ($partition) { Get-Disk -Number $partition.DiskNumber -ErrorAction SilentlyContinue }
        ConvertTo-DriveHealthRecord -DriveLetter $letter -Disk $disk -Values $values
    }
}
