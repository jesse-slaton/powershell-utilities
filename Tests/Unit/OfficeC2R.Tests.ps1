#Requires -Version 7.0
# Behavior tests for Modules/OfficeC2R. The module is imported (it only defines functions);
# every registry read goes through Get-OfficeC2RConfigurationValue, which is mocked, so these
# run on any OS. The one test of that helper itself reads the real registry and runs only on
# Windows.

BeforeDiscovery {
    $script:OnWindows = [System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT
}

BeforeAll {
    $repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    Import-Module (Join-Path -Path $repoRoot -ChildPath 'Modules/OfficeC2R/OfficeC2R.psd1') -Force
}

AfterAll {
    # The module may already be gone if an earlier block failed; a missing module is not an error.
    Remove-Module -Name OfficeC2R -Force -ErrorAction SilentlyContinue
}

Describe 'Module loader' {
    It 'runs module code under strict mode' {
        $strict = & (Get-Module OfficeC2R) { try { $null = $neverSet; $false } catch { $true } }
        $strict | Should -BeTrue
    }
}

Describe 'Get-OfficeC2RConfigurationValue' {
    It 'returns $null or a hashtable without throwing for a value that does not exist' -Skip:(-not $script:OnWindows) {
        $result = & (Get-Module OfficeC2R) { Get-OfficeC2RConfigurationValue -Name 'NoSuchValue-OfficeC2RTests' }
        if ($null -ne $result) {
            $result | Should -BeOfType [hashtable]
            $result.ContainsKey('NoSuchValue-OfficeC2RTests') | Should -BeTrue
            $result['NoSuchValue-OfficeC2RTests'] | Should -BeNullOrEmpty
        }
    }

    # The module's promise is the 64-bit view even from a 32-bit host, where the default
    # view is redirected to WOW6432Node. That cannot be exercised off a 32-bit Windows host,
    # so this checks the code: every OpenBaseKey call in the module passes Registry64, and
    # the helper does not read through the registry provider, which follows the host's view.
    It 'opens HKLM through the 64-bit registry view so a 32-bit host is not redirected' {
        $moduleRoot = Join-Path -Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) -ChildPath 'Modules/OfficeC2R'
        $calls = @(Get-ChildItem -LiteralPath $moduleRoot -Recurse -File -Include '*.ps1', '*.psm1' | ForEach-Object {
                $fileAst = [System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$null, [ref]$null)
                $fileAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $n.Member.Value -eq 'OpenBaseKey' }, $true)
            })
        $calls.Count | Should -BeGreaterThan 0
        foreach ($call in $calls) {
            $call.Arguments.Count | Should -Be 2
            $call.Arguments[1].Extent.Text | Should -Be '[Microsoft.Win32.RegistryView]::Registry64'
        }
        $helperAst = (& (Get-Module OfficeC2R) { Get-Command -Name Get-OfficeC2RConfigurationValue }).ScriptBlock.Ast
        @($helperAst.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -match '^Get-Item(Property)?$|^Get-ChildItem$' }, $true)) | Should -BeNullOrEmpty
    }

    # An access-denied OpenSubKey throws inside the helper's try/finally. Without Stop that
    # .NET exception is only statement-terminating and never reaches the caller's catch, so
    # the caller reports "not installed". That cannot be reproduced off Windows (the registry
    # API fails earlier there), so this checks the helper still sets the preference.
    It '<Helper> makes every failure terminating' -ForEach @(
        @{ Helper = 'Get-OfficeC2RConfigurationValue' }
        @{ Helper = 'Write-OfficeC2RConfigurationValue' }
    ) {
        $ast = (& (Get-Module OfficeC2R) { param($n) Get-Command -Name $n } $Helper).ScriptBlock.Ast
        $stop = $ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                $node.Left.Extent.Text -eq '$ErrorActionPreference' -and
                $node.Right.Extent.Text -eq "'Stop'"
            }, $true)
        @($stop).Count | Should -Be 1
    }
}

Describe 'Get-OfficeC2RChannel' {
    It 'outputs <Channel> for its CDNBaseUrl' -ForEach @(
        @{ Guid = '55336b82-a18d-4dd6-b5f6-9e5095c314a6'; Channel = 'Monthly Enterprise Channel' }
        @{ Guid = '492350f6-3a01-4f97-b9c0-c7c6ddf67d60'; Channel = 'Current Channel' }
        @{ Guid = '64256afe-f5d9-4f86-8936-8840a6a4f5be'; Channel = 'Current Channel (Preview)' }
        @{ Guid = '7ffbc6bf-bc32-4f92-8982-f9dd17fd3114'; Channel = 'Semi-Annual Enterprise Channel' }
        @{ Guid = 'b8f9b850-328d-4355-9145-c59439a0c4cf'; Channel = 'Semi-Annual Enterprise Channel (Preview)' }
        @{ Guid = '5440fd1f-7ecb-4221-8110-145efaa6372f'; Channel = 'Beta Channel' }
        @{ Guid = 'ea4a4090-de26-49d7-93c1-91bff9e53fc3'; Channel = 'DevMain Channel' }
    ) {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { @{ CDNBaseUrl = "http://officecdn.microsoft.com/pr/$Guid" } }
        Get-OfficeC2RChannel | Should -Be $Channel
        Should -Invoke Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R -Times 1 -Exactly -ParameterFilter { $Name -contains 'CDNBaseUrl' }
    }

    It 'matches an https URL with a trailing slash and upper-case GUID' {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { @{ CDNBaseUrl = 'https://officecdn.microsoft.com/pr/492350F6-3A01-4F97-B9C0-C7C6DDF67D60/' } }
        Get-OfficeC2RChannel | Should -Be 'Current Channel'
    }

    It 'outputs an unknown-channel line naming the URL for any other value' {
        $other = 'http://officecdn.microsoft.com/pr/00000000-0000-0000-0000-000000000000'
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { @{ CDNBaseUrl = $other } }
        Get-OfficeC2RChannel | Should -Be "Unknown Channel - CDNBaseUrl: $other"
    }

    It 'writes an error and outputs nothing when <Case>' -ForEach @(
        @{ Case = 'the Configuration key is missing'; Config = $null; Pattern = 'not found' }
        @{ Case = 'CDNBaseUrl is not set'; Config = @{ CDNBaseUrl = $null }; Pattern = 'CDNBaseUrl value is not set' }
    ) {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { $Config }
        # The error is collected in $err and asserted below.
        $result = Get-OfficeC2RChannel -ErrorVariable err -ErrorAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        "$err" | Should -Match $Pattern
    }

    It 'writes the registry error, not a not-installed one, when the read fails' {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { throw [System.UnauthorizedAccessException]::new('Access to the registry key is denied.') }
        # The error is collected in $err and asserted below.
        $result = Get-OfficeC2RChannel -ErrorVariable err -ErrorAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        "$err" | Should -Match 'registry key is denied'
        "$err" | Should -Not -Match 'may not be installed'
    }

    It 'reports a failing real registry read once, as itself' -Skip:$script:OnWindows {
        # The read fails on a non-Windows host; the error is collected in $err and asserted below.
        $result = Get-OfficeC2RChannel -ErrorVariable err -ErrorAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        $err | Should -Not -BeNullOrEmpty
        "$err" | Should -Not -Match 'may not be installed'
    }

    It 'still answers to the Get-Office365Channel alias' {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { @{ CDNBaseUrl = 'http://officecdn.microsoft.com/pr/5440fd1f-7ecb-4221-8110-145efaa6372f' } }
        Get-Office365Channel | Should -Be 'Beta Channel'
    }
}

Describe 'Get-OfficeC2RBitness' {
    It 'outputs <Expected> for Platform <Platform>' -ForEach @(
        @{ Platform = 'x86'; Expected = '32-bit' }
        @{ Platform = 'x64'; Expected = '64-bit' }
        @{ Platform = 'arm64'; Expected = 'Unknown Office Platform: arm64' }
    ) {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { @{ Platform = $Platform } }
        Get-OfficeC2RBitness | Should -Be $Expected
        Should -Invoke Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R -Times 1 -Exactly -ParameterFilter { $Name -contains 'Platform' }
    }

    It 'writes an error and outputs nothing when <Case>' -ForEach @(
        @{ Case = 'the Configuration key is missing'; Config = $null; Pattern = 'not found' }
        @{ Case = 'Platform is not set'; Config = @{ Platform = $null }; Pattern = 'Platform value is not set' }
    ) {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { $Config }
        # The error is collected in $err and asserted below.
        $result = Get-OfficeC2RBitness -ErrorVariable err -ErrorAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        "$err" | Should -Match $Pattern
    }

    It 'writes the registry error, not a not-installed one, when the read fails' {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { throw [System.UnauthorizedAccessException]::new('Access to the registry key is denied.') }
        # The error is collected in $err and asserted below.
        $result = Get-OfficeC2RBitness -ErrorVariable err -ErrorAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        "$err" | Should -Match 'registry key is denied'
        "$err" | Should -Not -Match 'may not be installed'
    }

    It 'still answers to the Get-OfficeClickToRunBitness alias' {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { @{ Platform = 'x64' } }
        Get-OfficeClickToRunBitness | Should -Be '64-bit'
    }
}

Describe 'Get-Bitness' {
    It 'outputs <Expected> when the pointer size is <Size>' -ForEach @(
        @{ Size = 4; Expected = 'x86' }
        @{ Size = 8; Expected = 'x64' }
        @{ Size = 16; Expected = 'Unknown' }
    ) {
        Mock Get-OfficeC2RPointerSize -ModuleName OfficeC2R { $Size }
        Get-Bitness | Should -Be $Expected
    }

    It 'reports the real pointer size of this process' {
        $expected = if ([IntPtr]::Size -eq 8) { 'x64' } else { 'x86' }
        Get-Bitness | Should -Be $expected
    }
}

Describe 'Get-OfficeC2RVersion' {
    BeforeAll {
        # Builds one officeVersions entry in the shape of Microsoft's Office release feed
        # (clients.config.office.net). The dates default to the feed's own form (ISO 8601, UTC).
        function New-FeedEntry {
            param(
                [string]$Legacy = '16.0.17928.20114',
                [string]$Release = '2408',
                [string]$Build = '17928.20114',
                $Available = '2024-08-27T07:00:00Z',
                $EndOfSupport = '2025-02-11T08:00:00Z'
            )
            [ordered]@{
                legacyVersion    = $Legacy
                releaseVersion   = $Release
                buildVersion     = $Build
                availabilityDate = $Available
                endOfSupportDate = $EndOfSupport
                cdnBaseUrl       = 'https://officecdn.microsoft.com/pr/00000000-0000-0000-0000-000000000000'
            }
        }

        function New-FeedGroup {
            param([string]$ChannelId, [string]$Channel = $ChannelId, $Entries)
            [ordered]@{
                channelId      = $ChannelId
                channel        = $Channel
                alternateNames = @()
                latestVersion  = '2408'
                officeVersions = @($Entries)
            }
        }

        function ConvertTo-FeedJson {
            param($Groups)
            ConvertTo-Json -InputObject @($Groups) -Depth 6
        }

        # A synthetic feed in the real shape: the installed build is in two channel groups, plus
        # a near miss (same build number, different revision) and an unrelated group.
        $script:RealFeed = ConvertTo-FeedJson @(
            (New-FeedGroup -ChannelId 'Current' -Channel 'Current Channel' -Entries @(
                (New-FeedEntry -Legacy '16.0.17928.20202' -Build '17928.20202' -Available '2024-09-03T07:00:00Z')
                (New-FeedEntry)
            ))
            (New-FeedGroup -ChannelId 'MonthlyEnterprise' -Channel 'Monthly Enterprise Channel' -Entries @(
                (New-FeedEntry -Available '2024-09-10T07:00:00Z' -EndOfSupport '2025-03-11T07:00:00Z')
            ))
            (New-FeedGroup -ChannelId 'SemiAnnual' -Channel 'Semi-Annual Enterprise Channel' -Entries @(
                (New-FeedEntry -Legacy '16.0.17328.20550' -Release '2402' -Build '17328.20550')
            ))
        )
        $script:FeedJson = $script:RealFeed
    }

    BeforeEach {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { @{ VersionToReport = '16.0.17928.20114' } }
        Mock Invoke-WebRequest -ModuleName OfficeC2R { [pscustomobject]@{ Content = $script:FeedJson } }
        $script:FeedJson = $script:RealFeed
    }

    It 'outputs the five typed properties for each group that lists the installed build' {
        $result = @(Get-OfficeC2RVersion)
        $result.Count | Should -Be 2
        $result[0].Version | Should -BeOfType [string]
        $result[0].Version | Should -Be '2408'
        $result[0].Channel | Should -Be 'Current Channel'
        $result[0].Build | Should -BeOfType [version]
        $result[0].Build | Should -Be ([version]'17928.20114')
        $result[0].ReleaseDate | Should -BeOfType [datetime]
        $result[0].ReleaseDate | Should -Be ([datetime]::new(2024, 8, 27, 0, 0, 0, [System.DateTimeKind]::Utc))
        $result[0].EndOfSupportDate | Should -BeOfType [datetime]
        $result[0].EndOfSupportDate | Should -Be ([datetime]::new(2025, 2, 11, 0, 0, 0, [System.DateTimeKind]::Utc))
        $result[1].Channel | Should -Be 'Monthly Enterprise Channel'
        $result[1].ReleaseDate.Date | Should -Be ([datetime]'2024-09-10')
        $result[0].PSObject.Properties.Name | Should -Be @('Version', 'Channel', 'Build', 'ReleaseDate', 'EndOfSupportDate')
        Should -Invoke Invoke-WebRequest -ModuleName OfficeC2R -Times 1 -Exactly -ParameterFilter {
            $Uri -eq 'https://clients.config.office.net/releases/v1.0/OfficeReleases' -and $TimeoutSec -eq 30
        }
    }

    It 'does not match a near-miss build in the same group' {
        $result = @(Get-OfficeC2RVersion)
        $result.Build | Should -Not -Contain ([version]'17928.20202')
    }

    It 'outputs one object when only one group lists the build' {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { @{ VersionToReport = '16.0.17328.20550' } }
        $result = @(Get-OfficeC2RVersion)
        $result.Count | Should -Be 1
        $result[0].Version | Should -Be '2402'
        $result[0].Channel | Should -Be 'Semi-Annual Enterprise Channel'
    }

    It 'works for a feed of one group with one entry' {
        $script:FeedJson = ConvertTo-FeedJson @((New-FeedGroup -ChannelId 'Current' -Entries @((New-FeedEntry))))
        $result = @(Get-OfficeC2RVersion)
        $result.Count | Should -Be 1
        $result[0].Channel | Should -Be 'Current Channel'
    }

    It 'outputs nothing when no entry matches' {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { @{ VersionToReport = '16.0.1.1' } }
        Get-OfficeC2RVersion | Should -BeNullOrEmpty
    }

    It 'accepts a group with an empty officeVersions list' {
        $script:FeedJson = ConvertTo-FeedJson @(
            (New-FeedGroup -ChannelId 'Current' -Entries @())
            (New-FeedGroup -ChannelId 'SemiAnnual' -Entries @((New-FeedEntry)))
        )
        $result = @(Get-OfficeC2RVersion)
        $result.Count | Should -Be 1
        $result[0].Channel | Should -Be 'Semi-Annual Enterprise Channel'
    }

    It 'rejects officeVersions that is not an array' {
        $script:FeedJson = '[{"channelId":"Current","channel":"Current Channel","officeVersions":{"legacyVersion":"16.0.17928.20114"}}]'
        { Get-OfficeC2RVersion } | Should -Throw '*not an array*'
    }

    It 'rejects a feed whose root is an object' {
        $script:FeedJson = '{"channelId":"Current","officeVersions":[]}'
        { Get-OfficeC2RVersion } | Should -Throw '*not a JSON array*'
    }

    It 'takes the UTC calendar date of <Case>' -ForEach @(
        @{ Case = 'a time just before UTC midnight'; Value = '2024-08-27T23:59:59Z'; Expected = '2024-08-27' }
        @{ Case = 'a time just after UTC midnight'; Value = '2024-08-28T00:00:01Z'; Expected = '2024-08-28' }
        @{ Case = 'a time with an offset that crosses midnight in UTC'; Value = '2024-08-27T20:00:00-07:00'; Expected = '2024-08-28' }
        @{ Case = 'a time with no offset (read as UTC)'; Value = '2024-08-27T23:30:00'; Expected = '2024-08-27' }
    ) {
        $script:FeedJson = ConvertTo-FeedJson @((New-FeedGroup -ChannelId 'Current' -Entries @((New-FeedEntry -Available $Value -EndOfSupport $Value))))
        $result = @(Get-OfficeC2RVersion)
        $result[0].ReleaseDate | Should -Be ([datetime]::new(([datetime]$Expected).Year, ([datetime]$Expected).Month, ([datetime]$Expected).Day, 0, 0, 0, [System.DateTimeKind]::Utc))
        $result[0].EndOfSupportDate.Date | Should -Be ([datetime]$Expected)
    }

    It 'outputs an empty string for an end of support that is <Case>' -ForEach @(
        @{ Case = 'the year-one sentinel'; Value = '0001-01-01T00:00:00Z' }
        @{ Case = 'null'; Value = $null }
        @{ Case = 'empty'; Value = '' }
    ) {
        $script:FeedJson = ConvertTo-FeedJson @((New-FeedGroup -ChannelId 'Current' -Entries @((New-FeedEntry -EndOfSupport $Value))))
        $result = @(Get-OfficeC2RVersion)
        $result[0].EndOfSupportDate | Should -BeOfType [string]
        $result[0].EndOfSupportDate | Should -BeExactly ''
    }

    It 'labels a channelId it does not know with the group channel code' {
        $script:FeedJson = ConvertTo-FeedJson @((New-FeedGroup -ChannelId 'FutureChannel' -Channel 'Future Channel' -Entries @((New-FeedEntry))))
        (Get-OfficeC2RVersion).Channel | Should -Be 'Future Channel'
    }

    It 'falls back to the channelId when an unknown group has no channel code' {
        $script:FeedJson = '[{"channelId":"FutureChannel","officeVersions":[{"legacyVersion":"16.0.17928.20114","releaseVersion":"2408","buildVersion":"17928.20114","availabilityDate":"2024-08-27T07:00:00Z"}]}]'
        (Get-OfficeC2RVersion).Channel | Should -Be 'FutureChannel'
    }

    It 'throws when a matching entry has <Case>' -ForEach @(
        @{ Case = 'no releaseVersion'; Release = $null; Build = '17928.20114'; Pattern = '*no releaseVersion*' }
        @{ Case = 'an empty releaseVersion'; Release = ''; Build = '17928.20114'; Pattern = '*no releaseVersion*' }
        @{ Case = 'a buildVersion that is not a version'; Release = '2408'; Build = 'garbage'; Pattern = '*not a version*' }
    ) {
        $script:FeedJson = ConvertTo-FeedJson @((New-FeedGroup -ChannelId 'Current' -Entries @((New-FeedEntry -Release $Release -Build $Build))))
        { Get-OfficeC2RVersion } | Should -Throw $Pattern
    }

    It 'throws when the feed is <Case>' -ForEach @(
        @{ Case = 'not valid JSON'; Json = '<html>gateway error</html>'; Pattern = '*not valid JSON*' }
        @{ Case = 'an empty array'; Json = '[]'; Pattern = '*no channel groups*' }
        @{ Case = 'a group without channelId'; Json = '[{"officeVersions":[]}]'; Pattern = '*without a channelId*' }
        @{ Case = 'a group without officeVersions'; Json = '[{"channelId":"Current"}]'; Pattern = '*without officeVersions*' }
        @{ Case = 'an entry without legacyVersion'; Json = '[{"channelId":"Current","officeVersions":[{"releaseVersion":"2408"}]}]'; Pattern = '*without legacyVersion*' }
    ) {
        $script:FeedJson = $Json
        { Get-OfficeC2RVersion } | Should -Throw $Pattern
    }

    It 'writes an error and downloads nothing when <Case>' -ForEach @(
        @{ Case = 'the Configuration key is missing'; Config = $null; Pattern = 'not found' }
        @{ Case = 'VersionToReport is not set'; Config = @{ VersionToReport = $null }; Pattern = 'VersionToReport value is not set' }
        @{ Case = 'VersionToReport is not a version'; Config = @{ VersionToReport = 'garbage' }; Pattern = "not a version: 'garbage'" }
    ) {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { $Config }
        # The error is collected in $err and asserted below.
        $result = Get-OfficeC2RVersion -ErrorVariable err -ErrorAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        "$err" | Should -Match $Pattern
        Should -Invoke Invoke-WebRequest -ModuleName OfficeC2R -Times 0 -Exactly
    }

    It 'writes the registry error, not a not-installed one, and downloads nothing when the read fails' {
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { throw [System.UnauthorizedAccessException]::new('Access to the registry key is denied.') }
        # The error is collected in $err and asserted below.
        $result = Get-OfficeC2RVersion -ErrorVariable err -ErrorAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        "$err" | Should -Match 'registry key is denied'
        "$err" | Should -Not -Match 'may not be installed'
        Should -Invoke Invoke-WebRequest -ModuleName OfficeC2R -Times 0 -Exactly
    }

    It 'throws when the request fails' {
        Mock Invoke-WebRequest -ModuleName OfficeC2R { throw 'no network' }
        { Get-OfficeC2RVersion } | Should -Throw '*no network*'
    }
}

Describe 'Set-OfficeC2RChannel' {
    BeforeEach {
        Mock Test-Path -ModuleName OfficeC2R { $true }
        Mock Write-OfficeC2RConfigurationValue -ModuleName OfficeC2R
        Mock Start-Process -ModuleName OfficeC2R { [pscustomobject]@{ ExitCode = 0 } }
    }

    It 'writes only the <Channel> CDN URL, then runs the update' -ForEach @(
        @{ Channel = 'Current'; Guid = '492350f6-3a01-4f97-b9c0-c7c6ddf67d60' }
        @{ Channel = 'MonthlyEnterprise'; Guid = '55336b82-a18d-4dd6-b5f6-9e5095c314a6' }
        @{ Channel = 'SemiAnnual'; Guid = '7ffbc6bf-bc32-4f92-8982-f9dd17fd3114' }
        @{ Channel = 'Beta'; Guid = '5440fd1f-7ecb-4221-8110-145efaa6372f' }
    ) {
        $result = Set-OfficeC2RChannel -OfficeChannel $Channel
        $url = "http://officecdn.microsoft.com/pr/$Guid"
        $result.Channel | Should -Be $Channel
        $result.UpdateChannel | Should -Be $url
        $result.ExitCode | Should -Be 0
        Should -Invoke Write-OfficeC2RConfigurationValue -ModuleName OfficeC2R -Times 1 -Exactly -ParameterFilter { $Name -eq 'UpdateChannel' -and $Value -eq $url }
        Should -Invoke Write-OfficeC2RConfigurationValue -ModuleName OfficeC2R -Times 1 -Exactly
        Should -Invoke Start-Process -ModuleName OfficeC2R -Times 1 -Exactly -ParameterFilter {
            $FilePath -match 'ClickToRun\\OfficeC2RClient\.exe$' -and "$ArgumentList" -eq '/update user displaylevel=false forceappshutdown=true' -and $Wait -and $PassThru
        }
    }

    It 'maps <Channel> to the URL Get-OfficeC2RChannel names <Name>' -ForEach @(
        @{ Channel = 'Current'; Name = 'Current Channel' }
        @{ Channel = 'MonthlyEnterprise'; Name = 'Monthly Enterprise Channel' }
        @{ Channel = 'SemiAnnual'; Name = 'Semi-Annual Enterprise Channel' }
        @{ Channel = 'Beta'; Name = 'Beta Channel' }
    ) {
        $url = (Set-OfficeC2RChannel -OfficeChannel $Channel).UpdateChannel
        Mock Get-OfficeC2RConfigurationValue -ModuleName OfficeC2R { @{ CDNBaseUrl = $url } }
        Get-OfficeC2RChannel | Should -Be $Name
    }

    It 'defaults to SemiAnnual' {
        (Set-OfficeC2RChannel).Channel | Should -Be 'SemiAnnual'
    }

    It 'warns for exit code <Code>' -ForEach @(
        @{ Code = 1601; Pattern = 'already in progress' }
        @{ Code = 1704; Pattern = 'suspended' }
        @{ Code = 3010; Pattern = 'reboot' }
    ) {
        Mock Start-Process -ModuleName OfficeC2R { [pscustomobject]@{ ExitCode = $Code } }
        # The exit-code warning is collected in $warn and asserted below.
        $result = Set-OfficeC2RChannel -OfficeChannel Current -WarningVariable warn -WarningAction SilentlyContinue
        $result.ExitCode | Should -Be $Code
        "$warn" | Should -Match $Pattern
    }

    It 'writes an error for any other exit code and still outputs the result' {
        Mock Start-Process -ModuleName OfficeC2R { [pscustomobject]@{ ExitCode = 17002 } }
        # The error is collected in $err and asserted below.
        $result = Set-OfficeC2RChannel -OfficeChannel Current -ErrorVariable err -ErrorAction SilentlyContinue
        $result.ExitCode | Should -Be 17002
        "$err" | Should -Match 'failed with exit code 17002'
    }

    It 'changes nothing when OfficeC2RClient.exe is missing' {
        Mock Test-Path -ModuleName OfficeC2R { $false }
        # The error is collected in $err and asserted below.
        $result = Set-OfficeC2RChannel -OfficeChannel Current -ErrorVariable err -ErrorAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        "$err" | Should -Match 'OfficeC2RClient\.exe not found'
        Should -Invoke Write-OfficeC2RConfigurationValue -ModuleName OfficeC2R -Times 0 -Exactly
        Should -Invoke Start-Process -ModuleName OfficeC2R -Times 0 -Exactly
    }

    It 'runs OfficeC2RClient.exe from the 32-bit Common Files folder when only that one exists' {
        Mock Test-Path -ModuleName OfficeC2R { $LiteralPath -like '*Program Files (x86)*' }
        $result = Set-OfficeC2RChannel -OfficeChannel Current
        $result.ExitCode | Should -Be 0
        Should -Invoke Start-Process -ModuleName OfficeC2R -Times 1 -Exactly -ParameterFilter {
            $FilePath -like '*Program Files (x86)\Common Files\microsoft shared\ClickToRun\OfficeC2RClient.exe'
        }
    }

    It 'names every folder it tried when OfficeC2RClient.exe is missing' {
        Mock Test-Path -ModuleName OfficeC2R { $false }
        # The error is collected in $err and asserted below.
        Set-OfficeC2RChannel -OfficeChannel Current -ErrorVariable err -ErrorAction SilentlyContinue
        "$err" | Should -Match ([regex]::Escape('Program Files\Common Files\microsoft shared\ClickToRun\OfficeC2RClient.exe'))
        "$err" | Should -Match ([regex]::Escape('Program Files (x86)\Common Files\microsoft shared\ClickToRun\OfficeC2RClient.exe'))
    }

    It 'does not run the update when the registry write fails' {
        Mock Write-OfficeC2RConfigurationValue -ModuleName OfficeC2R { throw [System.UnauthorizedAccessException]::new('Access to the registry key is denied.') }
        # The error is collected in $err and asserted below.
        $result = Set-OfficeC2RChannel -OfficeChannel Current -ErrorVariable err -ErrorAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        "$err" | Should -Match 'Unable to set UpdateChannel.*registry key is denied'
        Should -Invoke Start-Process -ModuleName OfficeC2R -Times 0 -Exactly
    }

    It 'writes an error and outputs nothing when OfficeC2RClient.exe does not start' {
        Mock Start-Process -ModuleName OfficeC2R { }
        # The error is collected in $err and asserted below.
        $result = Set-OfficeC2RChannel -OfficeChannel Current -ErrorVariable err -ErrorAction SilentlyContinue
        $result | Should -BeNullOrEmpty
        "$err" | Should -Match 'did not start'
    }

    It 'changes nothing under -WhatIf' {
        Set-OfficeC2RChannel -OfficeChannel Beta -WhatIf | Should -BeNullOrEmpty
        Should -Invoke Write-OfficeC2RConfigurationValue -ModuleName OfficeC2R -Times 0 -Exactly
        Should -Invoke Start-Process -ModuleName OfficeC2R -Times 0 -Exactly
    }
}

Describe 'Get-OfficeC2RFeedValue (private)' {
    It 'returns the property value when present' {
        $entry = [pscustomobject]@{ legacyVersion = '16.0.17928.20114' }
        $result = InModuleScope OfficeC2R -Parameters @{ Entry = $entry } {
            param($Entry)
            Get-OfficeC2RFeedValue -Object $Entry -Name 'legacyVersion'
        }
        $result | Should -Be '16.0.17928.20114'
    }

    It 'returns $null for a missing property' {
        $entry = [pscustomobject]@{ legacyVersion = '16.0.17928.20114' }
        $result = InModuleScope OfficeC2R -Parameters @{ Entry = $entry } {
            param($Entry)
            Get-OfficeC2RFeedValue -Object $Entry -Name 'endOfSupportDate'
        }
        $result | Should -BeNullOrEmpty
    }
}

Describe 'ConvertTo-OfficeC2RDate (private)' {
    It 'returns the UTC calendar date of an ISO string' {
        $result = InModuleScope OfficeC2R { ConvertTo-OfficeC2RDate -Value '2024-08-27T20:00:00-07:00' -Name 'availabilityDate' }
        $result | Should -Be ([datetime]::new(2024, 8, 28, 0, 0, 0, [System.DateTimeKind]::Utc))
    }

    It 'returns an empty string for the year-one placeholder' {
        $result = InModuleScope OfficeC2R { ConvertTo-OfficeC2RDate -Value '0001-01-01T00:00:00Z' -Name 'endOfSupportDate' }
        $result | Should -BeExactly ''
    }
}
