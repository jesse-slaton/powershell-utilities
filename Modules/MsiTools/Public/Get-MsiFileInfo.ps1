function Get-MsiFileInfo {
    <#
    .SYNOPSIS
        Extracts properties and metadata from MSI (Microsoft Installer) files.

    .DESCRIPTION
        Reads the Property table of each MSI file through the Windows Installer COM object
        and returns one hashtable per file mapping property name to value (ProductName,
        ProductVersion, Manufacturer, ProductCode, and so on). Keys are case-sensitive, as
        MSI property names are: $result['ProductName'] works, $result['productname'] does not. The database is opened
        read-only; nothing is written to the MSI. Optional MST transform files are applied
        in memory before the table is read, so the result shows the transformed values.

        A missing file or transform, an unresolvable or non-file-system path, or a file that is
        not a readable MSI database writes a non-terminating error and the next file is processed.

        Formerly Get-MSIProperties in Scripts/FileSystem/Get-MSIFileInfo.ps1; that name is
        kept as an alias.

    .PARAMETER Path
        The path to the MSI file(s) to query. Accepts pipeline input by value or by property name
        (for example from Get-ChildItem, which binds by FullName or PSPath) and multiple files.
        Formerly -FilePath; that name is kept as an alias. A relative
        path is resolved against the current PowerShell location. Wildcards are not expanded.

    .PARAMETER Transform
        Optional path(s) to MST transform files, applied in order to each MSI database
        before its properties are read. Each must be a file system path; a missing or
        non-file-system transform is reported as an error for that MSI.

    .PARAMETER PropertyType
        Public returns only public properties (names in all upper case, which users can
        set on the msiexec command line). Private returns only the others. Omit it to
        return every property.

    .EXAMPLE
        Get-MsiFileInfo -Path 'C:\Installers\app.msi'

        Returns every property of app.msi as a hashtable.

    .EXAMPLE
        Get-ChildItem 'C:\Installers\*.msi' | Get-MsiFileInfo -PropertyType Public

        Returns the public properties of every MSI in C:\Installers.

    .EXAMPLE
        (Get-MsiFileInfo -Path 'C:\app.msi' -Transform 'C:\custom.mst').ProductVersion

        Reads ProductVersion after applying custom.mst.

    .NOTES
        Windows only: requires the WindowsInstaller.Installer COM object. Part of the
        MsiTools module.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/modules/MsiTools/Get-MsiFileInfo/
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseLiteralInitializerForHashtable', '', Justification = 'Needs an ordinal comparer; @{} is case-insensitive.')]
    [CmdletBinding()]
    [Alias('Get-MSIProperties')]
    [OutputType([hashtable])]
    param (
        [Parameter(Mandatory = $True,
            ValueFromPipeline = $True,
            ValueFromPipelineByPropertyName = $True,
            HelpMessage = 'What is the path of the MSI you would like to query?')]
        [Alias('FilePath', 'FullName', 'PSPath')]
        [string[]]$Path,

        [string[]]$Transform,

        [ValidateSet("Public", "Private")]
        [string]$PropertyType
    )

    begin {
        $windowsInstaller = Get-MsiInstallerObject
    }

    process {
        # A caller's -ErrorAction Stop turns each Write-Error below into a terminating error,
        # and PowerShell then skips the end block. Release the installer here on that path,
        # so its lifetime never depends on the garbage collector.
        try {
            foreach ($msiPath in $Path) {
                $msiDatabase = $view = $record = $provider = $drive = $null
                $file = $msiPath
                try {
                    # Resolve inside try against $PWD (.NET would use the process directory), so a
                    # bad path or drive is this input's error rather than a reuse of the previous $file.
                    $file = $PSCmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($msiPath, [ref]$provider, [ref]$drive)
                    if ($provider.Name -ne 'FileSystem') { $file = $msiPath; throw "Not a file system path ($($provider.Name) provider)" }
                    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
                        Write-Error -Message "MSI file not found: $file" -Category ObjectNotFound -TargetObject $file
                        continue
                    }
                    $msiDatabase = Invoke-MsiComMember -Target $windowsInstaller -Name OpenDatabase -Arguments @($file, 0 <#Read-Only#>)

                    foreach ($mst in $Transform) {
                        $mstProvider = $null
                        $mstPath = $PSCmdlet.SessionState.Path.GetUnresolvedProviderPathFromPSPath($mst, [ref]$mstProvider, [ref]$drive)
                        if ($mstProvider.Name -ne 'FileSystem') { throw "Transform $mst is not a file system path ($($mstProvider.Name) provider)" }
                        $mst = $mstPath
                        if (-not (Test-Path -LiteralPath $mst -PathType Leaf)) {
                            throw "Transform file not found: $mst"
                        }
                        # 63 = suppress every transform error condition (msiTransformError*).
                        $null = Invoke-MsiComMember -Target $msiDatabase -Name ApplyTransform -Arguments @($mst, 63)
                    }

                    $view = Invoke-MsiComMember -Target $msiDatabase -Name OpenView -Arguments @('SELECT Property, Value FROM Property')
                    $null = Invoke-MsiComMember -Target $view -Name Execute

                    $msiProperties = New-Object -TypeName System.Collections.Hashtable -ArgumentList ([System.StringComparer]::Ordinal)
                    $record = Invoke-MsiComMember -Target $view -Name Fetch
                    while ($null -ne $record) {
                        $name = Invoke-MsiComMember -Target $record -Name StringData -Kind GetProperty -Arguments @(1)
                        $msiProperties[$name] = Invoke-MsiComMember -Target $record -Name StringData -Kind GetProperty -Arguments @(2)
                        Close-MsiComObject -InputObject $record
                        $record = $null
                        $record = Invoke-MsiComMember -Target $view -Name Fetch
                    }

                    if ($PropertyType) {
                        $removeProperties = @(
                            foreach ($property in $msiProperties.Keys) {
                                $isPublic = $property -ceq $property.ToUpper()
                                if (($PropertyType -eq 'Public') -ne $isPublic) { $property }
                            }
                        )
                        foreach ($r in $removeProperties) { $msiProperties.Remove($r) }
                    }
                    $msiProperties
                } catch {
                    Write-Error -Message ("Failed to get MSI file properties for {0}: {1}" -f $file, $_.Exception.Message) -TargetObject $file
                } finally {
                    # Close the view and release every COM object now, so the .msi file handle is
                    # freed here rather than whenever the garbage collector runs. A failed Close is
                    # reported, and the objects are still released (Record, View, then Database).
                    try {
                        if ($null -ne $view) {
                            $null = Invoke-MsiComMember -Target $view -Name Close
                        }
                    } catch {
                        Write-Error -Message ("Failed to close the MSI view for {0}: {1}" -f $file, $_.Exception.Message) -TargetObject $file
                    } finally {
                        foreach ($comObject in $record, $view, $msiDatabase) { Close-MsiComObject -InputObject $comObject }
                    }
                }
            }
        } catch {
            Close-MsiComObject -InputObject $windowsInstaller
            $windowsInstaller = $null
            throw
        }
    }

    end {
        Close-MsiComObject -InputObject $windowsInstaller
    }
}
