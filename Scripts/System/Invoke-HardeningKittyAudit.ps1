#Requires -Version 7.0

<#
.SYNOPSIS
    Audits this Windows computer, or remote computers, against a CIS or Microsoft security baseline with HardeningKitty and writes the shared result JSON plus an HTML report.

.DESCRIPTION
    Runs Invoke-HardeningKitty in Audit mode only and never changes a setting. The script has no
    parameter that reaches another HardeningKitty mode, passes no write-mode parameter, and calls
    no command that changes a registry value, a service or a policy. Apart from an opt-in
    -InstallPrerequisites install of the pinned HardeningKitty 0.9.4 release, the only files it
    writes are the JSON result and the HTML report.

    HardeningKitty 0.9.4 must be installed under a PSModulePath folder with its lists folder.
    Without -InstallPrerequisites, a missing module stops the audit with the manual install steps.
    With -InstallPrerequisites, the script downloads the pinned v.0.9.4 archive, verifies its
    SHA256 hash before extraction, and copies HardeningKitty.psd1, HardeningKitty.psm1 and the
    whole lists folder into $env:ProgramFiles\WindowsPowerShell\Modules\HardeningKitty\0.9.4. The
    install is opt-in and High impact: it asks once before installing, -WhatIf installs nothing,
    and -Confirm:$false installs without a prompt. -PrerequisiteSource takes a local copy of the
    pinned archive instead of downloading it; the caller's file is hash-checked before the prompt,
    then copied to a private temporary file whose hash is checked again before extraction, so a
    replacement while the prompt is open cannot be extracted. Installs for the same destination are
    serialized, and on Windows the temporary staging folder is restricted to the installing
    identity, Administrators and SYSTEM before any file is written. The module and complete lists
    folder are copied before the manifest is published last with an atomic rename. A wrong hash or
    a failed copy leaves the destination as it was and cleans up the temporary folder; if a
    rollback cannot restore the previous files, the preserved backup path is named in a warning.
    What was installed is logged to the support logs folder (SUPPORT_LOGS_PATH).

    The script selects the one HardeningKitty finding list that matches the installed Windows
    product, release, edition and, for Microsoft server baselines, the server role. Microsoft has
    no separate standalone list, so a server that is not a domain controller uses the member-server
    list even when it is workgroup-joined; domain controllers use the DC list. When no list matches
    exactly, it stops with an error that names the supported releases; it never falls back to the
    nearest list. Windows 11 is detected by build number (22000 or later), because a Windows 11
    registry still reports a Windows 10 ProductName. The CIS Server 2022 entry always selects the
    newest published benchmark (4.0.0): every Server 2022 build reports release 21H2, while that
    benchmark is labeled 22H2, so the older 1.0.0 list is never selected.

    The result follows the shared baseline audit contract also written by the PowerSTIG audit
    (#256): one UTF-8 JSON file without a byte order mark, with one row per setting. An HTML report
    is written beside it with the same base name and the .html extension. The command also returns
    one object per setting. Each row carries the finding list's comparison Operator (=, !=, <=,
    >=, <=!0, =|0, contains or notcontains), so a rule such as "not named Administrator" does not
    read as its opposite. A list row that uses any other operator stops the audit before HardeningKitty runs.

    Machine settings need an elevated PowerShell 7 session. User lists audit the signed-in user's
    settings, so run that scope as the user, not elevated.

    With no target parameter it runs on this computer. With -ComputerName, -HostName or -Session
    it runs the same functions on each target through Invoke-ScriptOnTarget (Modules/RemoteTarget),
    which sends the BaselineAudit and SupportPath modules into the session, so nothing from this
    repository has to be installed there. Each target audits itself and writes its JSON and HTML
    files on the target, under -OutputPath or the target's SUPPORT_PATH or temp folder; the files
    are not copied back. The rows are also written to the pipeline, and each remote row carries
    PSComputerName set to the target. A target that cannot be reached, or whose audit stops with an
    error (HardeningKitty missing, no matching list), writes an error and the others still run;
    -ErrorAction Stop makes it stop the run. -WhatIf and -Confirm apply to each target, and the
    preview or question names the target. -Scope User is refused with a remote target before any
    session opens: the remote session runs as the connecting account, so it would audit that
    account instead of a user, and that account's elevated token is refused by the User scope.

.PARAMETER Benchmark
    The benchmark family to audit: CIS or Microsoft.

.PARAMETER Scope
    Machine for the machine-wide list (elevated), or User for the current user's list (not
    elevated). Defaults to Machine. User is refused with a remote target: run it locally as the
    user instead.

.PARAMETER OutputPath
    Path of the JSON result. It must end in .json. The HTML report is written beside it with the
    same base name and the .html extension. When blank, a generated
    baseline-audit-<computer>-<benchmark>-<timestamp>.json is written to the machine SUPPORT_PATH
    folder, else the user's temp folder (the machine TEMP when running as SYSTEM). The parent
    folder must already exist. With a remote target it must be a local full path on the target,
    such as D:\Audit\cis.json; a UNC path cannot be reached from a remote session. Omit it (or pass
    an empty string) to use the target's SUPPORT_PATH or temp folder.

.PARAMETER HardeningKittyModulePath
    Optional path to the installed HardeningKitty 0.9.4 manifest or module folder. Use it when the
    module is not on PSModulePath. The version is checked either way; another version is refused.
    With a remote target it must be a local full path on the target, such as
    C:\Tools\HardeningKitty\0.9.4.

.PARAMETER ComputerName
    The computers to audit over WinRM, or over SSH with -SSHTransport.

.PARAMETER Credential
    The account for the WinRM connection. Defaults to the current user.

.PARAMETER Port
    The port for the WinRM or SSH connection. Defaults to the transport's default port.

.PARAMETER UseSSL
    Connects over WinRM with HTTPS.

.PARAMETER ConfigurationName
    The WinRM session configuration (endpoint) on the target. Defaults to PowerShell.7,
    the endpoint that Enable-PSRemoting creates when it runs in PowerShell 7, because
    this script needs PowerShell 7 and the WinRM default is Windows PowerShell 5.1.

.PARAMETER HostName
    The computers to audit over SSH. Each may be written user@host.

.PARAMETER SSHTransport
    With -ComputerName, connects over SSH instead of WinRM.

.PARAMETER UserName
    The account for the SSH connection. Defaults to the current user.

.PARAMETER KeyFilePath
    The private key file for the SSH connection.

.PARAMETER Subsystem
    The SSH subsystem that hosts PowerShell on the target. Defaults to powershell.

.PARAMETER Session
    Sessions you opened with New-PSSession. They are used as they are and left open.

.PARAMETER ThrottleLimit
    The most targets to connect to and run on at once. Defaults to 32.

.PARAMETER InstallPrerequisites
    Installs the pinned HardeningKitty 0.9.4 release into
    $env:ProgramFiles\WindowsPowerShell\Modules\HardeningKitty\0.9.4 when the module is missing,
    verifies the archive SHA256 before extraction, and logs the install to the support logs folder.
    Opt-in and High impact: without it the audit only checks and reports the install steps.
    -WhatIf installs nothing; -Confirm:$false installs without a prompt. Needs Windows and an
    elevated PowerShell 7 session. With a remote target the install runs on the target, and
    -Confirm:$false is required unless -WhatIf is given, because a remote session cannot show the
    High-impact confirmation. An explicit -HardeningKittyModulePath is never repaired by this
    install: a missing or invalid value there is reported as is without downloading or installing.
    Never bootstraps anything beyond the pinned archive.

.PARAMETER PrerequisiteSource
    Path to a local copy of the pinned HardeningKitty v.0.9.4 zip archive, such as one copied to an
    offline computer. Requires -InstallPrerequisites; the script refuses it without the switch.
    The archive is still checked against the pinned SHA256 and no download is made. With a remote
    target it must be a local full path on the target, such as
    C:\Packages\HardeningKitty-v.0.9.4.zip. Empty (the default) downloads the archive from GitHub.

.EXAMPLE
    .\Invoke-HardeningKittyAudit.ps1 -Benchmark CIS -Scope Machine -OutputPath C:\Audit\cis.json

    Runs a CIS machine audit in an elevated session and writes C:\Audit\cis.json and
    C:\Audit\cis.html, then returns one object per setting.

.EXAMPLE
    .\Invoke-HardeningKittyAudit.ps1 -Benchmark Microsoft -Scope User

    Audits the current user's settings against the Microsoft baseline as a normal user, with the
    result files in the machine SUPPORT_PATH folder, or the temp folder when that is not set.

.EXAMPLE
    Import-Module .\Modules\BaselineAudit\BaselineAudit.psd1
    Get-BaselineAuditSummary -Path C:\Audit\cis.json

    Summarises a saved result later without running the audit again.

.EXAMPLE
    .\Invoke-HardeningKittyAudit.ps1 -Benchmark CIS -ComputerName PC01, PC02 -Credential (Get-Credential) -OutputPath D:\Audit\cis.json

    Audits PC01 and PC02 over WinRM, on their PowerShell.7 endpoint, with the HardeningKitty 0.9.4
    installed on each. Each target writes D:\Audit\cis.json and D:\Audit\cis.html on itself, and
    every row comes back on the pipeline with PSComputerName set to the target.

.EXAMPLE
    .\Invoke-HardeningKittyAudit.ps1 -Benchmark CIS -InstallPrerequisites -Confirm:$false -OutputPath C:\Audit\cis.json

    Downloads the pinned HardeningKitty 0.9.4 archive, verifies its SHA256, installs it for all
    users without a prompt, and runs the CIS machine audit. Add -PrerequisiteSource
    C:\Packages\HardeningKitty-v.0.9.4.zip to install from a local copy of the archive instead of
    downloading it.

.NOTES
    Requires Windows and PowerShell 7.0 or later. HardeningKitty 0.9.4 must be installed under a
    PSModulePath folder such as %ProgramFiles%\WindowsPowerShell\Modules\HardeningKitty\0.9.4 with
    its lists folder; without -InstallPrerequisites the audit stops with install steps when it is
    missing. The pinned release is https://github.com/scipag/HardeningKitty/archive/refs/tags/v.0.9.4.zip
    with SHA256 cb1b9e8ec531de2e22f5dc0d178059e4a4836b54935dcd856ef4414a7ffdc14d.
    -InstallPrerequisites downloads or reads the pinned archive, verifies that hash, extracts it to
    a temporary folder that is removed afterward, and installs to the machine module folder, so it
    needs an elevated session. It refuses a non-Windows or non-elevated run and never bootstraps
    any other dependency.

    NotRead rule: a setting is NotRead when HardeningKitty did not read a value. When
    HardeningKitty used the finding list's default because the setting is absent or could not be
    read, that default is never shown as the current value. A failed verdict on such a row stays
    Failed with a null current value, because a missing setting is a real finding; a passed
    verdict on such a row becomes NotRead, because a value that was not read is never reported as
    passed. A finding HardeningKitty skipped (no admin rights or a missing tool), and a secedit
    finding whose exported value is empty, are NotRead too.

    On a non-English system locale some upstream checks parse English tool output (auditpol in
    particular), so those rows can show Failed with an empty current value rather than NotRead;
    they are never Passed.

    The audit is read-only: no setting is changed. Read the saved result later with the
    BaselineAudit module on PowerShell 7 (Read-BaselineAuditResult, Get-BaselineAuditSummary,
    Export-BaselineAuditHtml).

    Remote targets need the repository's Modules folder next to Scripts on this computer, and
    PowerShell 7 on each target. Over WinRM, run Enable-PSRemoting in PowerShell 7 on the target,
    which registers the PowerShell.7 endpoint; SSH needs the powershell SSH subsystem configured on
    the target. The connecting account must be an administrator on the target, because the Machine
    scope needs an elevated session there; over WinRM, UAC remote restrictions filter a local
    administrator's token unless it is the built-in Administrator or a domain account. -Verbose
    reports where each target wrote its files. HardeningKitty 0.9.4 with its lists folder must be
    installed on each target, in a PSModulePath folder or at -HardeningKittyModulePath; without
    -InstallPrerequisites this script does not install it, and a target without it reports the
    install steps as its error. With -InstallPrerequisites the target installs the missing module
    itself, but a remote session cannot show the High-impact confirmation, so a remote run with
    -InstallPrerequisites is refused before any session opens unless -Confirm:$false is given (or
    -WhatIf, which installs nothing).
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/System/Invoke-HardeningKittyAudit/
#>
[CmdletBinding(DefaultParameterSetName = 'Local', SupportsShouldProcess, ConfirmImpact = 'Low')]
param(
    # Positions 0-3 are explicit: before the target parameter sets these four were positional by
    # declaration order, and existing calls such as .\Invoke-HardeningKittyAudit.ps1 CIS Machine
    # must keep binding.
    [Parameter(Mandatory, Position = 0)]
    [ValidateSet('CIS', 'Microsoft')]
    [string]$Benchmark,

    [Parameter(Position = 1)]
    [ValidateSet('Machine', 'User')]
    [string]$Scope = 'Machine',

    [Parameter(Position = 2)]
    [string]$OutputPath,

    [Parameter(Position = 3)]
    [string]$HardeningKittyModulePath,

    [Parameter(Mandatory, ParameterSetName = 'ComputerName')]
    [Parameter(Mandatory, ParameterSetName = 'SSHComputerName')]
    [ValidateNotNullOrEmpty()]
    [string[]]$ComputerName,

    [Parameter(ParameterSetName = 'ComputerName')]
    [pscredential]$Credential,

    [Parameter(ParameterSetName = 'ComputerName')]
    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateRange(1, 65535)]
    [int]$Port,

    [Parameter(ParameterSetName = 'ComputerName')]
    [switch]$UseSSL,

    [Parameter(ParameterSetName = 'ComputerName')]
    [ValidateNotNullOrEmpty()]
    [string]$ConfigurationName,

    [Parameter(Mandatory, ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string[]]$HostName,

    [Parameter(Mandatory, ParameterSetName = 'SSHComputerName')]
    [switch]$SSHTransport,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$UserName,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$KeyFilePath,

    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [ValidateNotNullOrEmpty()]
    [string]$Subsystem,

    [Parameter(Mandatory, ParameterSetName = 'Session')]
    [ValidateNotNullOrEmpty()]
    [System.Management.Automation.Runspaces.PSSession[]]$Session,

    [Parameter(ParameterSetName = 'ComputerName')]
    [Parameter(ParameterSetName = 'SSHComputerName')]
    [Parameter(ParameterSetName = 'HostName')]
    [Parameter(ParameterSetName = 'Session')]
    [ValidateRange(1, 2147483647)]
    [int]$ThrottleLimit,

    [Parameter()]
    [switch]$InstallPrerequisites,

    [Parameter()]
    [string]$PrerequisiteSource
)

Set-StrictMode -Version 3.0

if (-not [string]::IsNullOrWhiteSpace($PrerequisiteSource) -and -not $InstallPrerequisites) {
    $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.ArgumentException]::new('-PrerequisiteSource requires -InstallPrerequisites; it names the local HardeningKitty 0.9.4 archive to install from.'), 'PrerequisiteSourceRequiresInstall', [System.Management.Automation.ErrorCategory]::InvalidArgument, $null))
}

function Test-BaselineAuditWindowsHost {
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    $IsWindows
}

function Test-BaselineAuditElevated {
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    $identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [System.Security.Principal.WindowsPrincipal]::new($identity)
    $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-BaselineAuditTarget {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $computer = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    $currentVersion = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop

    $versionValues = @{}
    foreach ($name in @('ProductName', 'EditionID', 'InstallationType', 'DisplayVersion', 'ReleaseId', 'CurrentBuild')) {
        $property = $currentVersion.PSObject.Properties[$name]
        $versionValues[$name] = if ($null -ne $property) { [string]$property.Value } else { '' }
    }

    $productName = $versionValues['ProductName']
    $installationType = $versionValues['InstallationType']

    # Server Core reports InstallationType 'Server Core'; both server forms share the build table.
    $installationFamily = if ($installationType -in @('Server', 'Server Core')) {
        'Server'
    } elseif ($installationType -eq 'Client') {
        'Client'
    } else {
        ''
    }

    # The build number is authoritative. A Windows 11 registry still reports ProductName
    # 'Windows 10 Enterprise' because of a compatibility quirk, so the name cannot decide it.
    $buildNumber = [int]$os.BuildNumber
    $parsedBuild = 0
    if ([int]::TryParse($versionValues['CurrentBuild'], [ref]$parsedBuild)) {
        $buildNumber = $parsedBuild
    }

    $product = switch ($installationFamily) {
        'Client' {
            if ($buildNumber -ge 22000) {
                'Windows11'
            } elseif ($buildNumber -ge 10240) {
                'Windows10'
            } else {
                ''
            }
        }
        'Server' {
            switch ($buildNumber) {
                17763 { 'Server2019' }
                20348 { 'Server2022' }
                26100 { 'Server2025' }
                default { '' }
            }
        }
        default {
            ''
        }
    }
    if ([string]::IsNullOrEmpty($product)) {
        throw "Unsupported Windows product '$productName' with installation type '$installationType' and build $buildNumber. This audit supports Windows 10 and 11 client and Windows Server 2019 (build 17763), 2022 (20348) and 2025 (26100). Server 2016 and Server 2012 R2 are not supported."
    }

    $domainRole = [int]$computer.DomainRole
    $role = if ($domainRole -eq 4 -or $domainRole -eq 5) {
        'DC'
    } elseif ($domainRole -eq 3) {
        'Member'
    } else {
        'Standalone'
    }

    # DisplayVersion exists from Windows 10 20H2 on; older releases (1809 to 2004) report ReleaseId only.
    $release = $versionValues['DisplayVersion']
    if ([string]::IsNullOrWhiteSpace($release)) {
        $release = $versionValues['ReleaseId']
    }

    [pscustomobject]@{
        Product          = $product
        ProductName      = $productName
        EditionID        = $versionValues['EditionID']
        InstallationType = $installationType
        DisplayVersion   = $release
        ReleaseId        = $versionValues['ReleaseId']
        CurrentBuild     = $versionValues['CurrentBuild']
        Role             = $role
        DomainRole       = $domainRole
        Caption          = [string]$os.Caption
        Version          = [string]$os.Version
        BuildNumber      = $buildNumber
        ComputerName     = [Environment]::MachineName
    }
}

function Resolve-BaselineAuditFindingList {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Target,

        [Parameter(Mandatory)]
        [string]$Benchmark,

        [Parameter(Mandatory)]
        [string]$Scope
    )

    $listTable = @(
        # CIS client lists are for the Enterprise edition only.
        @{ Benchmark = 'CIS'; Product = 'Windows11'; Release = '21H2'; Role = 'Any'; Edition = 'Enterprise'; Version = '1.0.0'; Name = 'CIS Microsoft Windows 11 Enterprise'; File = 'finding_list_cis_microsoft_windows_11_enterprise_21h2_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows11'; Release = '22H2'; Role = 'Any'; Edition = 'Enterprise'; Version = '2.0.0'; Name = 'CIS Microsoft Windows 11 Enterprise'; File = 'finding_list_cis_microsoft_windows_11_enterprise_22h2_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows11'; Release = '23H2'; Role = 'Any'; Edition = 'Enterprise'; Version = '3.0.0'; Name = 'CIS Microsoft Windows 11 Enterprise'; File = 'finding_list_cis_microsoft_windows_11_enterprise_23h2_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows11'; Release = '24H2'; Role = 'Any'; Edition = 'Enterprise'; Version = '4.0.0'; Name = 'CIS Microsoft Windows 11 Enterprise'; File = 'finding_list_cis_microsoft_windows_11_enterprise_24h2_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '1809'; Role = 'Any'; Edition = 'Enterprise'; Version = '1.6.1'; Name = 'CIS Microsoft Windows 10 Enterprise'; File = 'finding_list_cis_microsoft_windows_10_enterprise_1809_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '1903'; Role = 'Any'; Edition = 'Enterprise'; Version = '1.7.1'; Name = 'CIS Microsoft Windows 10 Enterprise'; File = 'finding_list_cis_microsoft_windows_10_enterprise_1903_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '1909'; Role = 'Any'; Edition = 'Enterprise'; Version = '1.8.1'; Name = 'CIS Microsoft Windows 10 Enterprise'; File = 'finding_list_cis_microsoft_windows_10_enterprise_1909_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '2004'; Role = 'Any'; Edition = 'Enterprise'; Version = '1.9.1'; Name = 'CIS Microsoft Windows 10 Enterprise'; File = 'finding_list_cis_microsoft_windows_10_enterprise_2004_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '20H2'; Role = 'Any'; Edition = 'Enterprise'; Version = '1.10.1'; Name = 'CIS Microsoft Windows 10 Enterprise'; File = 'finding_list_cis_microsoft_windows_10_enterprise_20h2_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '21H1'; Role = 'Any'; Edition = 'Enterprise'; Version = '1.11.0'; Name = 'CIS Microsoft Windows 10 Enterprise'; File = 'finding_list_cis_microsoft_windows_10_enterprise_21h1_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '21H2'; Role = 'Any'; Edition = 'Enterprise'; Version = '1.12.0'; Name = 'CIS Microsoft Windows 10 Enterprise'; File = 'finding_list_cis_microsoft_windows_10_enterprise_21h2_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Windows10'; Release = '22H2'; Role = 'Any'; Edition = 'Enterprise'; Version = '3.0.0'; Name = 'CIS Microsoft Windows 10 Enterprise'; File = 'finding_list_cis_microsoft_windows_10_enterprise_22h2_3.0.0_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Server2019'; Release = '1809'; Role = 'Any'; Edition = 'Any'; Version = '3.0.0'; Name = 'CIS Microsoft Windows Server 2019'; File = 'finding_list_cis_microsoft_windows_server_2019_1809_3.0.0_machine.csv' }
        # The newest CIS Server 2022 benchmark is labeled 22H2, but Server 2022 builds report 21H2,
        # so both known release values map to the same list. Any other release is refused.
        @{ Benchmark = 'CIS'; Product = 'Server2022'; Release = '21H2'; Role = 'Any'; Edition = 'Any'; Version = '4.0.0'; Name = 'CIS Microsoft Windows Server 2022'; File = 'finding_list_cis_microsoft_windows_server_2022_22h2_4.0.0_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Server2022'; Release = '22H2'; Role = 'Any'; Edition = 'Any'; Version = '4.0.0'; Name = 'CIS Microsoft Windows Server 2022'; File = 'finding_list_cis_microsoft_windows_server_2022_22h2_4.0.0_machine.csv' }
        @{ Benchmark = 'CIS'; Product = 'Server2025'; Release = '24H2'; Role = 'Any'; Edition = 'Any'; Version = '1.0.0'; Name = 'CIS Microsoft Windows Server 2025'; File = 'finding_list_cis_microsoft_windows_server_2025_24h2_1.0.0_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows11'; Release = '21H2'; Role = 'Any'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows 11 21H2'; File = 'finding_list_msft_security_baseline_windows_11_21h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows11'; Release = '22H2'; Role = 'Any'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows 11 22H2'; File = 'finding_list_msft_security_baseline_windows_11_22h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows11'; Release = '23H2'; Role = 'Any'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows 11 23H2'; File = 'finding_list_msft_security_baseline_windows_11_23h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows11'; Release = '24H2'; Role = 'Any'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows 11 24H2'; File = 'finding_list_msft_security_baseline_windows_11_24h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows11'; Release = '25H2'; Role = 'Any'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows 11 25H2'; File = 'finding_list_msft_security_baseline_windows_11_25h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows10'; Release = '2004'; Role = 'Any'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows 10 2004'; File = 'finding_list_msft_security_baseline_windows_10_2004_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows10'; Release = '20H2'; Role = 'Any'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows 10 20H2'; File = 'finding_list_msft_security_baseline_windows_10_20h2_21h1_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows10'; Release = '21H1'; Role = 'Any'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows 10 21H1'; File = 'finding_list_msft_security_baseline_windows_10_20h2_21h1_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows10'; Release = '21H2'; Role = 'Any'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows 10 21H2'; File = 'finding_list_msft_security_baseline_windows_10_21h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Windows10'; Release = '22H2'; Role = 'Any'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows 10 22H2'; File = 'finding_list_msft_security_baseline_windows_10_22h2_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Server2022'; Release = '21H2'; Role = 'DC'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows Server 2022 21H2'; File = 'finding_list_msft_security_baseline_windows_server_2022_21h2_dc_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Server2022'; Release = '21H2'; Role = 'Member'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows Server 2022 21H2'; File = 'finding_list_msft_security_baseline_windows_server_2022_21h2_member_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Server2025'; Release = '24H2'; Role = 'DC'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows Server 2025 2602'; File = 'finding_list_msft_security_baseline_windows_server_2025_2602_dc_machine.csv' }
        @{ Benchmark = 'Microsoft'; Product = 'Server2025'; Release = '24H2'; Role = 'Member'; Edition = 'Any'; Version = 'Final'; Name = 'Microsoft Security Baseline Windows Server 2025 2602'; File = 'finding_list_msft_security_baseline_windows_server_2025_2602_member_machine.csv' }
    )

    $prefix = "No HardeningKitty 0.9.4 finding list matches this computer for benchmark '$Benchmark', scope '$Scope'. Computer: $($Target.Caption) $($Target.DisplayVersion) (build $($Target.BuildNumber)), edition $($Target.EditionID), role $($Target.Role)."
    $suffix = 'The nearest list is never used. Install a HardeningKitty release that has a list for this target.'

    $productRows = @($listTable | Where-Object { $_.Benchmark -eq $Benchmark -and $_.Product -eq $Target.Product })
    if ($productRows.Count -eq 0) {
        throw "$prefix This audit supports Windows 10 and 11 client and Windows Server 2019, 2022 and 2025. $suffix"
    }

    $releaseRows = @($productRows | Where-Object { $_.Release -eq $Target.DisplayVersion })
    if ($releaseRows.Count -eq 0) {
        if ([string]::IsNullOrWhiteSpace([string]$Target.DisplayVersion)) {
            throw "$prefix The operating system reported neither a DisplayVersion nor a ReleaseId value, and this audit does not guess one. $suffix"
        }
        $releases = @($productRows | ForEach-Object { $_.Release } | Sort-Object -Unique) -join ', '
        throw "$prefix HardeningKitty 0.9.4 has $Benchmark lists for release: $releases. $suffix"
    }

    # Microsoft publishes member-server and DC server baselines but no standalone list. A server
    # that is not a domain controller uses the member-server baseline, including workgroup servers.
    $targetRole = $Target.Role
    if ($Benchmark -eq 'Microsoft' -and $Target.Product -like 'Server*' -and $Target.Role -eq 'Standalone') { $targetRole = 'Member' }
    $roleRows = @($releaseRows | Where-Object { $_.Role -eq 'Any' -or $_.Role -eq $targetRole })
    if ($roleRows.Count -eq 0) {
        $roles = @($releaseRows | ForEach-Object { $_.Role } | Sort-Object -Unique) -join ', '
        throw "$prefix The $Benchmark lists for this release exist for role: $roles. $suffix"
    }

    $matchedRows = @($roleRows | Where-Object { $_.Edition -eq 'Any' -or $_.Edition -eq $Target.EditionID })
    if ($matchedRows.Count -eq 0) {
        $editions = @($roleRows | ForEach-Object { $_.Edition } | Sort-Object -Unique) -join ', '
        throw "$prefix The $Benchmark lists for this release exist for edition: $editions. $suffix"
    }
    if ($matchedRows.Count -gt 1) {
        throw "$prefix The finding list table holds $($matchedRows.Count) matches, which is an internal error. Report it."
    }

    $row = $matchedRows[0]
    $listFile = if ($Scope -eq 'User') {
        [string]$row.File -replace '_machine\.csv$', '_user.csv'
    } else {
        [string]$row.File
    }

    [pscustomobject]@{
        Benchmark        = [string]$row.Name
        BenchmarkVersion = [string]$row.Version
        MachineFile      = [string]$row.File
        ListFile         = $listFile
    }
}

function Assert-BaselineAuditListPresent {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$ModuleBase,

        [Parameter(Mandatory)]
        [pscustomobject]$List
    )

    $listsFolder = Join-Path -Path $ModuleBase -ChildPath 'lists'
    $listPath = Join-Path -Path $listsFolder -ChildPath $List.ListFile
    if (-not (Test-Path -LiteralPath $listPath -PathType Leaf)) {
        throw "The finding list '$($List.ListFile)' is missing from '$listsFolder'. HardeningKitty 0.9.4 is installed, but its lists folder is incomplete or has no list for this scope. Copy the whole lists folder from the 0.9.4 release archive into '$ModuleBase'."
    }

    # The result format knows only these operators (Read-BaselineAuditResult refuses any other), so
    # an unknown one stops here, before HardeningKitty runs, not after a long audit.
    $knownOperators = @('=', '!=', '<=', '>=', '<=!0', '=|0', 'contains', 'notcontains')
    foreach ($listRow in @(Import-Csv -LiteralPath $listPath -ErrorAction Stop)) {
        if ($null -eq $listRow.PSObject.Properties['Operator']) { break }
        $operator = ([string]$listRow.Operator).Trim()
        if ($operator -ne '' -and $operator -cnotin $knownOperators) {
            throw "The finding list '$($List.ListFile)' gives setting '$($listRow.ID)' ($($listRow.Name)) the operator '$operator', which the baseline audit result format does not know ($($knownOperators -join ' ')). Use the unchanged HardeningKitty 0.9.4 lists."
        }
    }

    $listPath
}

function Resolve-HardeningKittyModule {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [string]$ModulePath,

        [string]$RequiredVersion = '0.9.4'
    )

    $installSteps = "Download https://github.com/scipag/HardeningKitty/archive/refs/tags/v.$RequiredVersion.zip, create %ProgramFiles%\WindowsPowerShell\Modules\HardeningKitty\$RequiredVersion, and copy HardeningKitty.psd1, HardeningKitty.psm1 and the whole lists folder into it."

    if (-not [string]::IsNullOrWhiteSpace($ModulePath)) {
        if (-not (Test-Path -LiteralPath $ModulePath)) {
            throw "HardeningKitty $RequiredVersion was not found at '$ModulePath'. $installSteps"
        }
        $manifestPath = (Resolve-Path -LiteralPath $ModulePath -ErrorAction Stop).ProviderPath
        if (Test-Path -LiteralPath $manifestPath -PathType Container) {
            $manifestPath = Join-Path -Path $manifestPath -ChildPath 'HardeningKitty.psd1'
        }
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
            throw "'$manifestPath' is not a HardeningKitty manifest. $installSteps"
        }
        $manifest = Import-PowerShellDataFile -LiteralPath $manifestPath -ErrorAction Stop
        $foundVersion = if ($manifest.ContainsKey('ModuleVersion')) { [string]$manifest.ModuleVersion } else { 'unknown' }
        if ($foundVersion -ne $RequiredVersion) {
            throw "HardeningKitty $foundVersion was found at '$manifestPath', but this audit is pinned to $RequiredVersion. $installSteps"
        }

        return [pscustomobject]@{ ManifestPath = $manifestPath; Version = $RequiredVersion }
    }

    # A missing module is reported below with the install steps, so Get-Module stays quiet here.
    $found = @(Get-Module -ListAvailable -Name HardeningKitty -ErrorAction SilentlyContinue | Where-Object { [string]$_.Version -eq $RequiredVersion })
    if ($found.Count -eq 0) {
        throw "HardeningKitty $RequiredVersion is not installed in a PSModulePath folder. $installSteps"
    }

    [pscustomobject]@{ ManifestPath = $found[0].Path; Version = $RequiredVersion }
}

function Write-HardeningKittyPrerequisiteLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Message
    )

    try {
        $folder = Resolve-SupportPath -Kind Logs
        if ([string]::IsNullOrWhiteSpace($folder)) {
            throw 'No folder could be resolved for the HardeningKitty prerequisite log.'
        }
        if (-not (Test-Path -LiteralPath $folder -PathType Container)) {
            $null = New-Item -ItemType Directory -Path $folder -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
        }
        $entry = '{0} [INFO] HardeningKitty {1}' -f (Get-Date -Format 'yyyy-MM-ddTHH:mm:sszzz'), $Message
        Add-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'Invoke-HardeningKittyAudit.log') -Value $entry -Encoding ASCII -ErrorAction Stop -Confirm:$false
    } catch {
        Write-Warning "Could not write the HardeningKitty prerequisite install log: $($_.Exception.Message)" -WarningAction Continue
    }
}

function Assert-HardeningKittyArchiveHash {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $expectedHash = 'cb1b9e8ec531de2e22f5dc0d178059e4a4836b54935dcd856ef4414a7ffdc14d'
    $actualHash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
    if ($actualHash -ne $expectedHash) {
        $message = "The HardeningKitty 0.9.4 archive '$Path' has SHA256 hash '$actualHash', not the pinned hash '$expectedHash'. Nothing was extracted or installed."
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'HardeningKittyArchiveHashMismatch', [System.Management.Automation.ErrorCategory]::SecurityError, $null))
    }
}

function Protect-HardeningKittyStagingFolder {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    # The ACL API is Windows only; other hosts keep the default temp folder behavior.
    if ([System.Environment]::OSVersion.Platform -ne [System.PlatformID]::Win32NT) { return }

    try {
        if (-not ('System.IO.FileSystemAclExtensions' -as [type])) {
            Add-Type -AssemblyName 'System.IO.FileSystem.AccessControl' -ErrorAction Stop
        }
        $installingIdentity = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        $identities = @($installingIdentity, 'S-1-5-32-544', 'S-1-5-18')
        $inheritance = [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
        $propagation = [System.Security.AccessControl.PropagationFlags]::None
        $directoryInfo = [System.IO.DirectoryInfo]::new($Path)
        $acl = [System.IO.FileSystemAclExtensions]::GetAccessControl($directoryInfo)
        $acl.SetAccessRuleProtection($true, $false)
        foreach ($existingRule in @($acl.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]))) { [void]$acl.RemoveAccessRule($existingRule) }
        foreach ($identity in $identities) {
            $sid = [System.Security.Principal.SecurityIdentifier]::new($identity)
            $rule = [System.Security.AccessControl.FileSystemAccessRule]::new($sid, [System.Security.AccessControl.FileSystemRights]::FullControl, $inheritance, $propagation, [System.Security.AccessControl.AccessControlType]::Allow)
            $acl.AddAccessRule($rule)
        }
        [System.IO.FileSystemAclExtensions]::SetAccessControl($directoryInfo, $acl)
    } catch {
        $message = "Could not restrict the HardeningKitty staging folder ACL at '$Path': $($_.Exception.Message). Nothing was installed."
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'HardeningKittyStagingAclFailed', [System.Management.Automation.ErrorCategory]::InvalidOperation, $_.Exception))
    }
}

function Get-HardeningKittyAclSnapshot {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    # ACL APIs are Windows only; the installer already refuses other hosts.
    if ([System.Environment]::OSVersion.Platform -ne [System.PlatformID]::Win32NT) { return @() }
    if (-not ('System.IO.FileSystemAclExtensions' -as [type])) {
        Add-Type -AssemblyName 'System.IO.FileSystem.AccessControl' -ErrorAction Stop
    }
    $snapshot = [System.Collections.Generic.List[object]]::new()
    $root = [System.IO.DirectoryInfo]::new($Path)
    $snapshot.Add([pscustomobject]@{
            RelativePath = ''
            IsDirectory  = $true
            Sddl         = [System.IO.FileSystemAclExtensions]::GetAccessControl($root).GetSecurityDescriptorSddlForm([System.Security.AccessControl.AccessControlSections]::Access)
        })
    foreach ($item in @(Get-ChildItem -LiteralPath $Path -Recurse -Force -ErrorAction Stop)) {
        $isDirectory = [bool]$item.PSIsContainer
        $acl = if ($isDirectory) {
            [System.IO.FileSystemAclExtensions]::GetAccessControl([System.IO.DirectoryInfo]$item)
        } else {
            [System.IO.FileSystemAclExtensions]::GetAccessControl([System.IO.FileInfo]$item)
        }
        $snapshot.Add([pscustomobject]@{
                RelativePath = [System.IO.Path]::GetRelativePath($Path, $item.FullName)
                IsDirectory  = $isDirectory
                Sddl         = $acl.GetSecurityDescriptorSddlForm([System.Security.AccessControl.AccessControlSections]::Access)
            })
    }
    return @($snapshot)
}

function Set-HardeningKittyAclSnapshot {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Snapshot
    )

    if ([System.Environment]::OSVersion.Platform -ne [System.PlatformID]::Win32NT) { return }
    if (-not ('System.IO.FileSystemAclExtensions' -as [type])) {
        Add-Type -AssemblyName 'System.IO.FileSystem.AccessControl' -ErrorAction Stop
    }
    $proceed = $false
    try {
        $proceed = $PSCmdlet.ShouldProcess($Path, 'Restore the HardeningKitty destination ACL snapshot')
    } catch {
        throw "The destination ACL snapshot was not restored because the confirmation prompt failed: $($_.Exception.Message)"
    }
    if (-not $proceed) { return }
    # Apply deeper entries first so a restrictive parent ACL restored last cannot block them.
    $ordered = @($Snapshot | Sort-Object -Property @{
            Expression = {
                if ($_.RelativePath) {
                    @($_.RelativePath -split '[\\/]').Count
                } else {
                    0
                }
            }
        } -Descending)
    foreach ($entry in $ordered) {
        $itemPath = if ($entry.RelativePath) { Join-Path -Path $Path -ChildPath $entry.RelativePath } else { $Path }
        if ($entry.IsDirectory) {
            if (-not (Test-Path -LiteralPath $itemPath -PathType Container)) {
                throw "The previous destination folder '$itemPath' was not restored before its ACL."
            }
            $acl = [System.Security.AccessControl.DirectorySecurity]::new()
        } else {
            if (-not (Test-Path -LiteralPath $itemPath -PathType Leaf)) {
                throw "The previous destination file '$itemPath' was not restored before its ACL."
            }
            $acl = [System.Security.AccessControl.FileSecurity]::new()
        }
        $acl.SetSecurityDescriptorSddlForm([string]$entry.Sddl, [System.Security.AccessControl.AccessControlSections]::Access)
        if ($entry.IsDirectory) {
            [System.IO.FileSystemAclExtensions]::SetAccessControl([System.IO.DirectoryInfo]::new($itemPath), $acl)
        } else {
            [System.IO.FileSystemAclExtensions]::SetAccessControl([System.IO.FileInfo]::new($itemPath), $acl)
        }
    }
}

function Install-HardeningKittyPrerequisite {
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param(
        [string]$Source
    )

    $pinnedHash = 'cb1b9e8ec531de2e22f5dc0d178059e4a4836b54935dcd856ef4414a7ffdc14d'
    $archiveUrl = 'https://github.com/scipag/HardeningKitty/archive/refs/tags/v.0.9.4.zip'

    if (-not (Test-BaselineAuditWindowsHost)) {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new('HardeningKitty -InstallPrerequisites runs on Windows only. HardeningKitty reads Windows registry, security policy and audit policy settings.'), 'HardeningKittyPrerequisiteUnsupportedHost', [System.Management.Automation.ErrorCategory]::InvalidOperation, $null))
    }
    if ([string]::IsNullOrWhiteSpace($env:ProgramFiles)) {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new('The ProgramFiles environment variable is not defined, so the HardeningKitty module folder cannot be resolved.'), 'HardeningKittyPrerequisiteNoProgramFiles', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null))
    }
    $destination = [System.IO.Path]::Combine($env:ProgramFiles, 'WindowsPowerShell', 'Modules', 'HardeningKitty', '0.9.4')
    if (-not (Test-BaselineAuditElevated)) {
        $message = "Installing HardeningKitty 0.9.4 copies files into '$destination' and needs an elevated PowerShell 7 session. Start PowerShell 7 as administrator and run the command again."
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'HardeningKittyPrerequisiteNotElevated', [System.Management.Automation.ErrorCategory]::PermissionDenied, $null))
    }
    $destinationNotFolderMessage = "The HardeningKitty destination '$destination' exists and is not a folder. Remove or move it, then run the command again. Nothing was changed."
    if ((Test-Path -LiteralPath $destination) -and -not (Test-Path -LiteralPath $destination -PathType Container)) {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($destinationNotFolderMessage), 'HardeningKittyDestinationNotDirectory', [System.Management.Automation.ErrorCategory]::InvalidOperation, $null))
    }

    $localSource = ''
    if (-not [string]::IsNullOrWhiteSpace($Source)) {
        if (-not (Test-Path -LiteralPath $Source -PathType Leaf)) {
            $message = "The HardeningKitty 0.9.4 archive '$Source' was not found. Pass a local path to the v.0.9.4 zip archive, or leave -PrerequisiteSource empty to download it."
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'HardeningKittyArchiveNotFound', [System.Management.Automation.ErrorCategory]::ObjectNotFound, $null))
        }
        Assert-HardeningKittyArchiveHash -Path $Source
        $localSource = $Source
    }

    $target = "HardeningKitty 0.9.4 at '$destination'"
    $action = if ($localSource -ne '') { "Install HardeningKitty 0.9.4 from the archive '$localSource'" } else { 'Download and install HardeningKitty 0.9.4 from the pinned v.0.9.4 archive' }
    $approved = $false
    try {
        $approved = $PSCmdlet.ShouldProcess($target, $action)
    } catch {
        $message = "HardeningKitty was not installed because the confirmation prompt failed: $($_.Exception.Message)"
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'HardeningKittyPrerequisiteConfirmationFailed', [System.Management.Automation.ErrorCategory]::InvalidOperation, $_.Exception))
    }
    if (-not $approved) { return }

    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $destinationHash = [System.BitConverter]::ToString($sha256.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($destination.ToLowerInvariant()))).Replace('-', '')
    } finally {
        $sha256.Dispose()
    }
    $destinationKey = $destinationHash.Substring(0, 16)
    $mutexName = 'Global\HardeningKittyPrerequisite-' + $destinationKey
    $mutex = $null
    $mutexAcquired = $false
    $tempFolder = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('hardeningkitty-install-{0}' -f [guid]::NewGuid().ToString('N'))
    $preserveTempFolder = $false
    try {
        $mutex = [System.Threading.Mutex]::new($false, $mutexName)
        try {
            $mutexAcquired = $mutex.WaitOne([TimeSpan]::FromMinutes(10))
        } catch [System.Threading.AbandonedMutexException] {
            $mutexAcquired = $true
        }
        if (-not $mutexAcquired) {
            $message = "Timed out waiting for another HardeningKitty 0.9.4 install to finish for destination '$destination'. Nothing was changed."
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'HardeningKittyPrerequisiteLockTimeout', [System.Management.Automation.ErrorCategory]::ResourceUnavailable, $null))
        }
        if ((Test-Path -LiteralPath $destination) -and -not (Test-Path -LiteralPath $destination -PathType Container)) {
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($destinationNotFolderMessage), 'HardeningKittyDestinationNotDirectory', [System.Management.Automation.ErrorCategory]::InvalidOperation, $null))
        }

        $null = New-Item -ItemType Directory -Path $tempFolder -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
        Protect-HardeningKittyStagingFolder -Path $tempFolder -ErrorAction Stop
        $archivePath = $localSource
        if ($archivePath -ne '') {
            # Copy the caller's archive into a private file after approval, then verify that
            # private copy, so a replacement of the caller's path while waiting cannot be extracted.
            $privateArchivePath = Join-Path -Path $tempFolder -ChildPath ('HardeningKitty-source-{0}.zip' -f [guid]::NewGuid().ToString('N'))
            Copy-Item -LiteralPath $archivePath -Destination $privateArchivePath -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
            $archivePath = $privateArchivePath
            Assert-HardeningKittyArchiveHash -Path $archivePath
        } else {
            $archivePath = Join-Path -Path $tempFolder -ChildPath 'HardeningKitty-0.9.4.zip'
            Invoke-WebRequest -Uri $archiveUrl -OutFile $archivePath -TimeoutSec 300 -ErrorAction Stop
            Assert-HardeningKittyArchiveHash -Path $archivePath
        }

        $extractFolder = Join-Path -Path $tempFolder -ChildPath 'extracted'
        $null = New-Item -ItemType Directory -Path $extractFolder -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
        Expand-Archive -LiteralPath $archivePath -DestinationPath $extractFolder -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
        $manifests = @(Get-ChildItem -LiteralPath $extractFolder -Filter 'HardeningKitty.psd1' -File -Recurse -ErrorAction Stop)
        if ($manifests.Count -ne 1) {
            $message = "The HardeningKitty 0.9.4 archive did not contain exactly one HardeningKitty.psd1 manifest; found $($manifests.Count). Nothing was installed."
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'HardeningKittyArchiveInvalid', [System.Management.Automation.ErrorCategory]::InvalidData, $null))
        }
        $sourceRoot = $manifests[0].Directory.FullName
        $sourceManifestPath = $manifests[0].FullName
        $sourceModulePath = Join-Path -Path $sourceRoot -ChildPath 'HardeningKitty.psm1'
        $sourceListsPath = Join-Path -Path $sourceRoot -ChildPath 'lists'
        if (-not (Test-Path -LiteralPath $sourceModulePath -PathType Leaf) -or -not (Test-Path -LiteralPath $sourceListsPath -PathType Container)) {
            $message = "The HardeningKitty 0.9.4 archive at '$archivePath' is missing HardeningKitty.psm1 or the lists folder. Nothing was installed."
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'HardeningKittyArchiveInvalid', [System.Management.Automation.ErrorCategory]::InvalidData, $null))
        }
        $sourceManifest = Import-PowerShellDataFile -LiteralPath $sourceManifestPath -ErrorAction Stop
        $sourceVersion = if ($sourceManifest.ContainsKey('ModuleVersion')) { [string]$sourceManifest.ModuleVersion } else { 'unknown' }
        if ($sourceVersion -ne '0.9.4') {
            $message = "The extracted HardeningKitty manifest reports version '$sourceVersion', not 0.9.4. Nothing was installed."
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'HardeningKittyArchiveInvalid', [System.Management.Automation.ErrorCategory]::InvalidData, $null))
        }

        if (Test-Path -LiteralPath $destination) {
            if (-not (Test-Path -LiteralPath $destination -PathType Container)) {
                $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($destinationNotFolderMessage), 'HardeningKittyDestinationNotDirectory', [System.Management.Automation.ErrorCategory]::InvalidOperation, $null))
            }
            $destinationExisted = $true
        } else {
            $destinationExisted = $false
        }
        $createdDestination = $false
        $destinationChanged = $false
        $aclSnapshot = @()
        $backupFolder = Join-Path -Path $tempFolder -ChildPath 'previous'
        $newParentFolders = [System.Collections.Generic.List[string]]::new()
        if (-not $destinationExisted) {
            $parentFolder = Split-Path -Path $destination -Parent
            while (-not [string]::IsNullOrWhiteSpace($parentFolder) -and -not (Test-Path -LiteralPath $parentFolder -PathType Container)) {
                $newParentFolders.Add($parentFolder)
                $nextParent = Split-Path -Path $parentFolder -Parent
                if ($nextParent -eq $parentFolder) { break }
                $parentFolder = $nextParent
            }
        }
        try {
            if ($destinationExisted) {
                $aclSnapshot = @(Get-HardeningKittyAclSnapshot -Path $destination -ErrorAction Stop)
                Copy-Item -LiteralPath $destination -Destination $backupFolder -Recurse -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
                $destinationChanged = $true
            } else {
                $destinationChanged = $true
                $null = New-Item -ItemType Directory -Path $destination -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
                $createdDestination = $true
            }
            Copy-Item -LiteralPath $sourceModulePath -Destination (Join-Path -Path $destination -ChildPath 'HardeningKitty.psm1') -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
            Copy-Item -LiteralPath $sourceListsPath -Destination $destination -Recurse -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
            $installedManifestPath = Join-Path -Path $destination -ChildPath 'HardeningKitty.psd1'
            $stagedManifestPath = Join-Path -Path $destination -ChildPath ('HardeningKitty.psd1.staging-{0}' -f [guid]::NewGuid().ToString('N'))
            Copy-Item -LiteralPath $sourceManifestPath -Destination $stagedManifestPath -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
            $stagedManifest = Import-PowerShellDataFile -LiteralPath $stagedManifestPath -ErrorAction Stop
            $stagedVersion = if ($stagedManifest.ContainsKey('ModuleVersion')) { [string]$stagedManifest.ModuleVersion } else { 'unknown' }
            if ($stagedVersion -ne '0.9.4') {
                throw "The staged manifest at '$stagedManifestPath' reports version '$stagedVersion', not 0.9.4."
            }
            if ([System.IO.File]::Exists($installedManifestPath)) {
                [System.IO.File]::Move($stagedManifestPath, $installedManifestPath, $true)
            } else {
                [System.IO.File]::Move($stagedManifestPath, $installedManifestPath)
            }
            $installedManifest = Import-PowerShellDataFile -LiteralPath $installedManifestPath -ErrorAction Stop
            $installedVersion = if ($installedManifest.ContainsKey('ModuleVersion')) { [string]$installedManifest.ModuleVersion } else { 'unknown' }
            if ($installedVersion -ne '0.9.4') {
                throw "The installed manifest at '$installedManifestPath' reports version '$installedVersion', not 0.9.4."
            }
        } catch {
            $installError = $_.Exception.Message
            if ($destinationChanged) {
                try {
                    if ((Test-Path -LiteralPath $destination) -and (Test-Path -LiteralPath $destination -PathType Container)) {
                        Remove-Item -LiteralPath $destination -Recurse -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
                    }
                    if ($destinationExisted) {
                        Copy-Item -LiteralPath $backupFolder -Destination $destination -Recurse -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
                        Set-HardeningKittyAclSnapshot -Path $destination -Snapshot $aclSnapshot -ErrorAction Stop -WhatIf:$false -Confirm:$false
                    } else {
                        foreach ($folder in $newParentFolders) {
                            if ((Test-Path -LiteralPath $folder -PathType Container) -and @(Get-ChildItem -LiteralPath $folder -Force -ErrorAction Stop).Count -eq 0) {
                                Remove-Item -LiteralPath $folder -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
                            }
                        }
                    }
                } catch {
                    if ($destinationExisted) {
                        $preserveTempFolder = $true
                        Write-Warning "Could not restore the previous HardeningKitty destination '$destination': $($_.Exception.Message). The previous HardeningKitty files are preserved at '$backupFolder'; restore or remove it manually." -WarningAction Continue
                    } else {
                        Write-Warning "Could not remove the partially installed HardeningKitty destination or parent folders for '$destination': $($_.Exception.Message). The temporary folder will be removed." -WarningAction Continue
                    }
                }
            }
            $message = "Could not install HardeningKitty 0.9.4 to '$destination': $installError"
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'HardeningKittyPrerequisiteInstallFailed', [System.Management.Automation.ErrorCategory]::InvalidOperation, $null))
        }

        $origin = if ($localSource -ne '') { $localSource } else { $archiveUrl }
        Write-HardeningKittyPrerequisiteLog -Message ("Installed HardeningKitty 0.9.4 to '{0}' from '{1}' (SHA256 {2})." -f $destination, $origin, $pinnedHash)
    } finally {
        if ($mutexAcquired -and $null -ne $mutex) {
            try {
                $mutex.ReleaseMutex()
            } catch {
                Write-Warning "Could not release the HardeningKitty prerequisite install lock '$mutexName': $($_.Exception.Message)" -WarningAction Continue
            }
        }
        if ($null -ne $mutex) { $mutex.Dispose() }
        if (-not $preserveTempFolder -and (Test-Path -LiteralPath $tempFolder)) {
            try {
                Remove-Item -LiteralPath $tempFolder -Recurse -Force -ErrorAction Stop -WhatIf:$false -Confirm:$false
            } catch {
                Write-Warning "Could not remove the HardeningKitty install temporary folder '$tempFolder': $($_.Exception.Message)" -WarningAction Continue
            }
        }
    }
}

function Import-HardeningKittyModule {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$ManifestPath
    )

    # relative-import-ok: the path was resolved from PSModulePath or -HardeningKittyModulePath, never the current directory
    $module = @(Import-Module -Name $ManifestPath -Force -PassThru -ErrorAction Stop)
    if ($module.Count -eq 0) {
        throw "Import-Module returned no module for '$ManifestPath'."
    }

    $module[0]
}

function ConvertFrom-HardeningKittyReport {
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [string]$FindingListPath,

        [Parameter(Mandatory)]
        [Alias('ReportPath')]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Benchmark,

        [Parameter(Mandatory)]
        [string]$BenchmarkVersion
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "HardeningKitty wrote no report file at '$Path'. The audit did not complete; check the HardeningKitty messages above."
    }

    $listRows = @(Import-Csv -LiteralPath $FindingListPath -ErrorAction Stop)
    $reportRows = @(Import-Csv -LiteralPath $Path -ErrorAction Stop)

    $reportIndex = @{}
    foreach ($reportRow in $reportRows) {
        $id = [string]$reportRow.ID
        $category = [string]$reportRow.Category
        $name = [string]$reportRow.Name
        if (-not $reportIndex.ContainsKey($id)) {
            $reportIndex[$id] = @{}
        }
        if (-not $reportIndex[$id].ContainsKey($category)) {
            $reportIndex[$id][$category] = @{}
        }
        $reportIndex[$id][$category][$name] = $reportRow
    }

    $results = New-Object System.Collections.Generic.List[object]
    $matched = 0
    foreach ($listRow in $listRows) {
        $id = [string]$listRow.ID
        $category = [string]$listRow.Category
        $name = [string]$listRow.Name
        $reportRow = $null
        if ($reportIndex.ContainsKey($id) -and $reportIndex[$id].ContainsKey($category) -and $reportIndex[$id][$category].ContainsKey($name)) {
            $reportRow = $reportIndex[$id][$category][$name]
            $matched++
        }

        $severitySource = [string]$listRow.Severity
        if ($null -ne $reportRow -and -not [string]::IsNullOrWhiteSpace([string]$reportRow.SeverityFinding)) {
            $severitySource = [string]$reportRow.SeverityFinding
        }
        $severity = if ($severitySource -in @('High', 'Medium', 'Low')) { $severitySource } else { 'Unknown' }

        # Assert-BaselineAuditListPresent has checked the operators. A blank one, or a list with
        # no Operator column, is written as no Operator, which the reader treats as equality.
        $operator = ''
        if ($null -ne $listRow.PSObject.Properties['Operator']) { $operator = ([string]$listRow.Operator).Trim() }

        $currentValue = $null
        $recommendedValue = [string]$listRow.RecommendedValue
        if ($null -eq $reportRow) {
            $result = 'NotRead'
        } else {
            $recommendedValue = [string]$reportRow.Recommended
            $verdict = [string]$reportRow.TestResult
            $usedDefault = ([string]$reportRow.DefaultValue) -eq 'True'
            $readValue = [string]$reportRow.Result
            if ($verdict -eq 'Passed' -and -not $usedDefault) {
                $result = 'Passed'
                $currentValue = $readValue
            } elseif ($verdict -eq 'Passed') {
                $result = 'NotRead'
            } elseif ($verdict -eq 'Failed' -and $usedDefault) {
                $result = 'Failed'
            } elseif ($verdict -eq 'Failed' -and [string]$listRow.Method -eq 'secedit' -and [string]::IsNullOrEmpty($readValue)) {
                $result = 'NotRead'
            } elseif ($verdict -eq 'Failed') {
                $result = 'Failed'
                $currentValue = $readValue
            } else {
                Write-Warning "HardeningKitty reported TestResult '$verdict' for '$id' ($name). The setting is reported as NotRead."
                $result = 'NotRead'
            }
        }

        $row = [ordered]@{
            Id               = $id
            Name             = $name
            CurrentValue     = $currentValue
            RecommendedValue = $recommendedValue
            Result           = $result
            Severity         = $severity
            Tool             = 'HardeningKitty'
            Benchmark        = $Benchmark
            BenchmarkVersion = $BenchmarkVersion
        }
        if ($operator -ne '') { $row.Insert(4, 'Operator', $operator) }
        $results.Add([pscustomobject]$row)
    }

    if ($matched -lt $reportRows.Count) {
        Write-Warning ('{0} HardeningKitty report row(s) did not match a finding list row and were ignored.' -f ($reportRows.Count - $matched))
    }

    $results.ToArray()
}

function Write-BaselineAuditResultJson {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Document,

        [Parameter(Mandatory)]
        [string]$Path
    )

    $parent = [System.IO.Path]::GetDirectoryName($Path)
    if ([string]::IsNullOrEmpty($parent) -or -not (Test-Path -LiteralPath $parent -PathType Container)) {
        throw "The folder for the JSON result '$parent' does not exist. Create it or pass another -OutputPath."
    }
    $json = $Document | ConvertTo-Json -Depth 5
    [System.IO.File]::WriteAllText($Path, $json, [System.Text.UTF8Encoding]::new($false))
}

function Assert-BaselineAuditOutputPath {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if ([System.IO.Path]::GetExtension($Path) -ne '.json') {
        throw "The -OutputPath must name a .json file, for example C:\Audit\cis.json. The HTML report is written beside it with the same base name and the .html extension."
    }

    # The JSON and HTML reports share one folder. Check it before the audit runs, so a typo in
    # the path does not cost a whole audit.
    $fullPath = if ([System.IO.Path]::IsPathRooted($Path)) {
        [System.IO.Path]::GetFullPath($Path)
    } else {
        [System.IO.Path]::GetFullPath((Join-Path -Path (Get-Location -PSProvider FileSystem).ProviderPath -ChildPath $Path))
    }
    $parentFolder = [System.IO.Path]::GetDirectoryName($fullPath)
    if (-not (Test-Path -LiteralPath $parentFolder -PathType Container)) {
        throw "The folder for the -OutputPath '$parentFolder' does not exist. Create it, or pass an -OutputPath inside an existing folder."
    }
}

function Invoke-BaselineAuditCommand {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Low')]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('CIS', 'Microsoft')]
        [string]$Benchmark,

        [ValidateSet('Machine', 'User')]
        [string]$Scope = 'Machine',

        [string]$OutputPath,

        [string]$HardeningKittyModulePath,

        [switch]$InstallPrerequisites,

        [string]$PrerequisiteSource
    )

    $resolvedOutputPath = if ([string]::IsNullOrWhiteSpace($OutputPath)) {
        [System.IO.Path]::Combine((Resolve-SupportPath -Kind Support), ('baseline-audit-{0}-{1}-{2}.json' -f [Environment]::MachineName, $Benchmark, [datetime]::UtcNow.ToString('yyyyMMdd-HHmmss', [System.Globalization.CultureInfo]::InvariantCulture)))
    } else {
        $OutputPath
    }

    # Validate before ShouldProcess so -WhatIf never describes a run that would be refused.
    Assert-BaselineAuditOutputPath -Path $resolvedOutputPath

    # With several remote targets, the preview and the question have to say which one they mean.
    $auditTarget = $resolvedOutputPath
    if (Test-Path -LiteralPath 'Variable:PSSenderInfo') { $auditTarget += " on $([Environment]::MachineName)" }

    $proceed = $false
    try {
        $proceed = $PSCmdlet.ShouldProcess($auditTarget, 'Run the read-only HardeningKitty audit and write the JSON and HTML reports')
    } catch {
        throw "The audit did not start because the confirmation prompt failed: $($_.Exception.Message)"
    }
    if (-not $proceed) {
        return
    }

    $runConfirm = @{}
    if ($PSBoundParameters.ContainsKey('Confirm')) {
        $runConfirm['Confirm'] = [bool]$PSBoundParameters['Confirm']
    }
    Invoke-HardeningKittyAuditRun -Benchmark $Benchmark -Scope $Scope -OutputPath $resolvedOutputPath -HardeningKittyModulePath $HardeningKittyModulePath -InstallPrerequisites:$InstallPrerequisites -PrerequisiteSource $PrerequisiteSource @runConfirm
}

function Invoke-HardeningKittyAuditRun {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)]
        [string]$Benchmark,

        [Parameter(Mandatory)]
        [string]$Scope,

        [Parameter(Mandatory)]
        [string]$OutputPath,

        [string]$HardeningKittyModulePath,

        [switch]$InstallPrerequisites,

        [string]$PrerequisiteSource
    )

    Assert-BaselineAuditOutputPath -Path $OutputPath

    if (-not (Test-BaselineAuditWindowsHost)) {
        throw 'This audit runs on Windows only. HardeningKitty reads Windows registry, security policy and audit policy settings.'
    }

    $elevated = Test-BaselineAuditElevated
    if ($Scope -eq 'Machine' -and -not $elevated) {
        if (Test-Path -LiteralPath 'Variable:PSSenderInfo') {
            # Starting PowerShell as administrator is no remedy for a remote session.
            throw "The Machine scope reads machine-wide settings and needs an elevated session on $([Environment]::MachineName). Connect with an account that is an administrator on the target: over WinRM, UAC remote restrictions filter a local administrator's token unless it is the built-in Administrator or a domain account."
        }
        throw 'The Machine scope reads machine-wide settings and needs an elevated PowerShell session. Start PowerShell 7 as administrator and run the command again.'
    }
    if ($Scope -eq 'User' -and $elevated) {
        throw "The User scope audits the signed-in user's settings, and an elevated session audits the administrator account instead. Run this scope from a normal PowerShell session as the user."
    }

    $target = Get-BaselineAuditTarget
    $list = Resolve-BaselineAuditFindingList -Target $target -Benchmark $Benchmark -Scope $Scope
    try {
        $module = Resolve-HardeningKittyModule -ModulePath $HardeningKittyModulePath
    } catch {
        if (-not $InstallPrerequisites -or -not [string]::IsNullOrWhiteSpace($HardeningKittyModulePath)) {
            throw
        }
        $installArguments = @{ Source = $PrerequisiteSource }
        if ($PSBoundParameters.ContainsKey('Confirm')) { $installArguments['Confirm'] = [bool]$PSBoundParameters['Confirm'] }
        if ($WhatIfPreference) { $installArguments['WhatIf'] = $true }
        Install-HardeningKittyPrerequisite @installArguments
        try {
            $module = Resolve-HardeningKittyModule -ModulePath $HardeningKittyModulePath
        } catch {
            $message = "HardeningKitty prerequisites are still missing or not valid: $($_.Exception.Message)"
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new($message), 'HardeningKittyPrerequisiteIncomplete', [System.Management.Automation.ErrorCategory]::InvalidOperation, $null))
        }
    }
    $moduleInfo = Import-HardeningKittyModule -ManifestPath $module.ManifestPath
    $listPath = Assert-BaselineAuditListPresent -ModuleBase $moduleInfo.ModuleBase -List $list

    if ([System.IO.Path]::IsPathRooted($OutputPath)) {
        $outputFullPath = [System.IO.Path]::GetFullPath($OutputPath)
    } else {
        $outputFullPath = [System.IO.Path]::GetFullPath((Join-Path -Path (Get-Location -PSProvider FileSystem).ProviderPath -ChildPath $OutputPath))
    }
    $htmlPath = [System.IO.Path]::ChangeExtension($outputFullPath, '.html')

    $reportPath = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ('hardeningkitty-report-{0}.csv' -f [guid]::NewGuid().ToString('N'))
    $startedUtc = [datetime]::UtcNow
    try {
        $null = Invoke-HardeningKitty -Mode Audit -FileFindingList $listPath -Report -ReportFile $reportPath -SkipMachineInformation -SkipUserInformation
        $finishedUtc = [datetime]::UtcNow
        $rows = @(ConvertFrom-HardeningKittyReport -FindingListPath $listPath -Path $reportPath -Benchmark $list.Benchmark -BenchmarkVersion $list.BenchmarkVersion)
    } finally {
        if (Test-Path -LiteralPath $reportPath -PathType Leaf) {
            # HardeningKitty's report is a temporary file; a failure to delete it is not an audit failure.
            Remove-Item -LiteralPath $reportPath -Force -ErrorAction SilentlyContinue -WhatIf:$false -Confirm:$false
        }
    }

    $document = [pscustomobject][ordered]@{
        SchemaVersion    = 1
        Tool             = 'HardeningKitty'
        ToolVersion      = [string]$module.Version
        Benchmark        = [string]$list.Benchmark
        BenchmarkVersion = [string]$list.BenchmarkVersion
        ComputerName     = [string]$target.ComputerName
        OSCaption        = [string]$target.Caption
        OSVersion        = [string]$target.Version
        OSBuild          = [int]$target.BuildNumber
        StartedUtc       = $startedUtc.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
        FinishedUtc      = $finishedUtc.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
        Results          = $rows
    }

    Write-BaselineAuditResultJson -Document $document -Path $outputFullPath
    $null = Export-BaselineAuditHtml -Path $outputFullPath -OutputPath $htmlPath
    Write-Verbose "Saved the audit result to '$outputFullPath' and the HTML report to '$htmlPath'."

    $rows
}

if ($PSCmdlet.ParameterSetName -eq 'Local') {
    # The remote path sends these modules with -Module instead, so a target needs neither installed.
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/BaselineAudit/BaselineAudit.psd1') -ErrorAction Stop
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/SupportPath/SupportPath.psd1') -ErrorAction Stop
    # Forward -Confirm only when the caller gave it, and with the value given, so -Confirm:$false
    # suppresses the prompt instead of turning it on.
    $confirmParameter = @{}
    if ($PSBoundParameters.ContainsKey('Confirm')) {
        $confirmParameter['Confirm'] = [bool]$PSBoundParameters['Confirm']
    }
    # A refusal thrown inside the function does not stop a run with -ErrorAction SilentlyContinue:
    # the function and the script carry on past it. ThrowTerminatingError stops it (#346).
    try {
        Invoke-BaselineAuditCommand -Benchmark $Benchmark -Scope $Scope -OutputPath $OutputPath -HardeningKittyModulePath $HardeningKittyModulePath -InstallPrerequisites:$InstallPrerequisites -PrerequisiteSource $PrerequisiteSource -WhatIf:$WhatIfPreference @confirmParameter
    } catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }
} else {
    # Checked before any session opens, and raised with ThrowTerminatingError: a plain throw outside
    # a try does not stop a script run with -ErrorAction SilentlyContinue, which would then open the
    # sessions anyway. A remote session runs as the connecting account, so the User scope would
    # audit that account, not a user, and its elevated token is refused anyway.
    $refusal = $null
    if ($Scope -eq 'User') {
        $refusal = "With a remote target, -Scope User is refused: the remote session runs as the connecting account, so it would audit that account instead of a user, and the User scope refuses that account's elevated session anyway. Run -Scope User locally as the user, or audit the target with -Scope Machine."
    }
    # On a target, the current location is the connecting user's own folder, so a path must be a
    # local full path there. A blank value means "not given": the target fills in its default.
    $pathExamples = [ordered]@{ OutputPath = 'D:\Audit\cis.json'; HardeningKittyModulePath = 'C:\Tools\HardeningKitty\0.9.4'; PrerequisiteSource = 'C:\Packages\HardeningKitty-v.0.9.4.zip' }
    foreach ($name in $pathExamples.Keys) {
        if ($null -eq $refusal -and $PSBoundParameters.ContainsKey($name) -and -not [string]::IsNullOrWhiteSpace($PSBoundParameters[$name]) -and $PSBoundParameters[$name] -notmatch '^[A-Za-z]:[\\/]') {
            $refusal = "With a remote target, -$name must be a local full path on the target, such as $($pathExamples[$name]) (a UNC path cannot be reached from a remote session), not '$($PSBoundParameters[$name])'."
        }
    }
    # The extension needs nothing from the target, so a wrong one fails here, not once per target.
    if ($null -eq $refusal -and -not [string]::IsNullOrWhiteSpace($OutputPath) -and [System.IO.Path]::GetExtension($OutputPath) -ne '.json') {
        $refusal = 'The -OutputPath must name a .json file, for example C:\Audit\cis.json. The HTML report is written beside it with the same base name and the .html extension.'
    }
    # The install is High impact and a remote session cannot show its confirmation; require an
    # explicit -Confirm:$false (or -WhatIf, which installs nothing) before any session opens.
    if ($null -eq $refusal -and $InstallPrerequisites -and -not $WhatIfPreference -and -not ($PSBoundParameters.ContainsKey('Confirm') -and -not [bool]$PSBoundParameters['Confirm'])) {
        $refusal = 'With a remote target, -InstallPrerequisites downloads and installs HardeningKitty 0.9.4 on the target with a High-impact confirmation that a remote session cannot show; run with -Confirm:$false to approve the install, or -WhatIf to preview it.'
    }
    if ($null -ne $refusal) {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.ArgumentException]::new($refusal), 'RemoteTargetArgumentRefused', [System.Management.Automation.ErrorCategory]::InvalidArgument, $null))
    }
    if ($PSBoundParameters.ContainsKey('ComputerName') -and -not $SSHTransport -and -not $PSBoundParameters.ContainsKey('ConfigurationName')) {
        # This script requires PowerShell 7, and the default WinRM endpoint is Windows PowerShell 5.1.
        # The switch value is checked, not the parameter set: -SSHTransport:$false still means WinRM.
        $PSBoundParameters['ConfigurationName'] = 'PowerShell.7'
    }
    # The target receives the functions as text, so it needs nothing that exists only here. The
    # BaselineAudit and SupportPath modules travel with -Module, so Export-BaselineAuditHtml and
    # Resolve-SupportPath exist on the target. HardeningKitty itself must already be there.
    $probe = [scriptblock]::Create(@"
param([hashtable]`$Arguments)
Set-StrictMode -Version 3.0
function Test-BaselineAuditWindowsHost {${function:Test-BaselineAuditWindowsHost}}
function Test-BaselineAuditElevated {${function:Test-BaselineAuditElevated}}
function Get-BaselineAuditTarget {${function:Get-BaselineAuditTarget}}
function Resolve-BaselineAuditFindingList {${function:Resolve-BaselineAuditFindingList}}
function Assert-BaselineAuditListPresent {${function:Assert-BaselineAuditListPresent}}
function Resolve-HardeningKittyModule {${function:Resolve-HardeningKittyModule}}
function Write-HardeningKittyPrerequisiteLog {${function:Write-HardeningKittyPrerequisiteLog}}
function Assert-HardeningKittyArchiveHash {${function:Assert-HardeningKittyArchiveHash}}
function Protect-HardeningKittyStagingFolder {${function:Protect-HardeningKittyStagingFolder}}
function Get-HardeningKittyAclSnapshot {${function:Get-HardeningKittyAclSnapshot}}
function Set-HardeningKittyAclSnapshot {${function:Set-HardeningKittyAclSnapshot}}
function Install-HardeningKittyPrerequisite {${function:Install-HardeningKittyPrerequisite}}
function Import-HardeningKittyModule {${function:Import-HardeningKittyModule}}
function ConvertFrom-HardeningKittyReport {${function:ConvertFrom-HardeningKittyReport}}
function Write-BaselineAuditResultJson {${function:Write-BaselineAuditResultJson}}
function Assert-BaselineAuditOutputPath {${function:Assert-BaselineAuditOutputPath}}
function Invoke-BaselineAuditCommand {${function:Invoke-BaselineAuditCommand}}
function Invoke-HardeningKittyAuditRun {${function:Invoke-HardeningKittyAuditRun}}
Invoke-BaselineAuditCommand @Arguments
"@)
    # The target does not see -WhatIf, -Confirm, -ErrorAction or the preferences behind them, so
    # the values in effect here are sent. Like a local run of this Low-impact audit, it asks only
    # when $ConfirmPreference is Low, which -Confirm sets. An explicit -Confirm:$false is sent as
    # false, even when $ConfirmPreference is Low, so the High-impact install cannot ask remotely.
    $remoteConfirm = "$ConfirmPreference" -eq 'Low'
    if ($PSBoundParameters.ContainsKey('Confirm')) { $remoteConfirm = [bool]$PSBoundParameters['Confirm'] }
    $arguments = @{ WhatIf = [bool]$WhatIfPreference; Confirm = $remoteConfirm; ErrorAction = "$ErrorActionPreference"; InstallPrerequisites = [bool]$InstallPrerequisites; PrerequisiteSource = $PrerequisiteSource }
    foreach ($name in 'Benchmark', 'Scope', 'OutputPath', 'HardeningKittyModulePath') {
        if ($PSBoundParameters.ContainsKey($name)) { $arguments[$name] = $PSBoundParameters[$name] }
    }
    # -Verbose shows where the target wrote the files, the only place a generated name appears.
    if ("$VerbosePreference" -eq 'Continue') { $arguments['Verbose'] = $true }
    $modules = @(
        Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/BaselineAudit/BaselineAudit.psd1'
        Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/SupportPath/SupportPath.psd1'
    )
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../../Modules/RemoteTarget/RemoteTarget.psd1') -ErrorAction Stop
    # A module does not see this script's error preference, so it is passed on: an
    # unreachable target then stops the run only when the caller asked for that.
    Invoke-ScriptOnTarget -ScriptBlock $probe -ArgumentList $arguments -Module $modules -BoundParameters $PSBoundParameters -ErrorAction $ErrorActionPreference
}
