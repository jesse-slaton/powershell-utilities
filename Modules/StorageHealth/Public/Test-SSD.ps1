function Test-SSD {
    <#
    .SYNOPSIS
        Returns $true when a physical disk is a solid state disk (SSD) and $false when it is not;
        outputs nothing for a disk that it did not check or could not read.

    .DESCRIPTION
        Reads two properties of \\.\PhysicalDrive<PhysicalDiskId> through kernel32
        DeviceIoControl calls: the nominal media rotation rate (ATA IDENTIFY DEVICE) and the
        seek penalty (IOCTL_STORAGE_QUERY_PROPERTY). Returns $true when the disk reports no
        rotation rate or no seek penalty, and $false when it reports both. When one call
        fails, that check counts as "spinning disk" and the result depends on the other
        check; the failure is written to the verbose stream. When both calls fail for a
        disk, the answer is unknown, so the function writes one non-terminating error naming
        the disk and both failure messages, outputs nothing for that disk, and continues with
        the next one. Read-only.

        -Confirm asks one question for both checks of a disk. A disk skipped by -WhatIf, or
        declined at the prompt, is not checked: the function outputs nothing for it and writes
        a line to the verbose stream. When -Confirm cannot ask its question, as in a
        non-interactive session, the function reads nothing and outputs nothing.

        Accepts disk numbers from the pipeline, for example from Get-PhysicalDisk.

        Formerly Scripts/System/TestSSD.ps1. It also supersedes Scripts/System/DetectSSD.ps1,
        which compiled the same two checks but never ran them.

    .PARAMETER PhysicalDiskId
        The physical disk number (the N in \\.\PhysicalDriveN), as in the DeviceId of
        Get-PhysicalDisk.

    .EXAMPLE
        Get-PhysicalDisk | Select-Object -ExpandProperty DeviceId | Test-SSD

        Tests every physical disk on the local computer.

    .EXAMPLE
        if (Test-SSD -PhysicalDiskId 0) { $delay = 0 }

        Sets $delay to 0 when the first physical disk is an SSD.

    .OUTPUTS
        System.Boolean. One value per checked disk. A disk that was not checked (-WhatIf or a
        declined prompt) outputs nothing. A disk whose two checks both failed outputs nothing
        and writes a non-terminating error (ErrorId TestSSD.BothChecksFailed, category
        ReadError).

    .NOTES
        Windows only. The rotation-rate check opens the drive for read and write and needs
        administrator rights; without them only the seek-penalty check decides. Runs on
        PowerShell 7. Part of the StorageHealth module.

        The both-checks-failed error is written with -ErrorAction Continue (the STANDARDS.md
        rule for per-item failures), so the caller's -ErrorAction or $ErrorActionPreference
        neither suppresses it nor makes it terminating; filter it from the error stream instead.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/StorageHealth/Test-SSD/
    #>
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true, Position = 0)]
        [int]$PhysicalDiskId
    )

    process {
        $driveString = '\\.\PhysicalDrive' + $PhysicalDiskId
        Write-Verbose -Message "Current disk string is: $driveString"

        # One question for both checks of a disk. A -Confirm that cannot be asked ends the run.
        $approved = $false
        try {
            $approved = $PSCmdlet.ShouldProcess("Physical Disk $PhysicalDiskId", 'Read Nominal Media Rotation Rate and Seek Penalty Properties')
        } catch {
            throw
        }
        # Tested after the catch: with -ErrorAction SilentlyContinue, throw does not end this run.
        if (-not $approved) {
            # No check was made, so there is no answer: $false would read as "not an SSD".
            Write-Verbose -Message "Physical disk $PhysicalDiskId was not checked."
            return
        }

        # Reset for every disk, so a failure never carries over to the next one.
        $rotationError = $null
        $seekError = $null

        try {
            $hasRotationRate = Invoke-SsdNativeCheck -Check HasNominalMediaRotationRate -DriveString $driveString
        } catch {
            $rotationError = (Get-SsdFailureMessage -ErrorRecord $_)
            Write-Verbose -Message "HasNominalMediaRotationRate detection failed: $rotationError"
            $hasRotationRate = $true
        }

        try {
            $hasSeekPenalty = Invoke-SsdNativeCheck -Check HasSeekPenalty -DriveString $driveString
        } catch {
            $seekError = (Get-SsdFailureMessage -ErrorRecord $_)
            Write-Verbose -Message "HasSeekPenalty detection failed: $seekError"
            $hasSeekPenalty = $true
        }

        # Both checks failed: "not an SSD" would be indistinguishable from a real spinning
        # disk, so report the failure and output nothing for this disk.
        if ($null -ne $rotationError -and $null -ne $seekError) {
            Write-Error -ErrorAction Continue -Category ReadError -ErrorId 'TestSSD.BothChecksFailed' -TargetObject $PhysicalDiskId -Message "Cannot determine whether physical disk $PhysicalDiskId is an SSD: both checks failed. HasNominalMediaRotationRate: $rotationError; HasSeekPenalty: $seekError"
            return
        }

        (-not $hasRotationRate) -or (-not $hasSeekPenalty)
    }
}
