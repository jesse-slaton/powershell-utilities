# Violations that exist today, one entry per file and rule with the number of occurrences.
# Tests/Test-PowerShellStandards.ps1 fails on an occurrence beyond that number, and on an
# entry that records more than the tree has, so the baseline only shrinks.
#
# Rules: layout (2, 10, 12), output, aliases, errors, ShouldProcess and header (3, 6, 7, 8),
# legacy APIs, module management and branching (4, 5, 13), file names, strict mode and
# casing (1, 9, 11), and the analyzer rules of #396. Comment-based help (rule 8) has no baseline
# entries; any item graded below Complete fails the gate (#156).
# The layout reformat in #152 took 1,437 violations to a handful; the entries from that
# part are the backtick pipelines in two legacy scripts and SecurityPosture.Tests.ps1,
# where reformatting mis-nests a pipeline.
@{
    'Analyze-HelpCoverage.ps1' = @{
        'FileName' = 1
    }
    'Scripts/ActiveDirectory/Get-AllWorkstationsOUs.ps1' = @{
        'PSUseSingularNouns' = 1
    }
    'Scripts/ActiveDirectory/GetLastComputerPolicyRefresh.ps1' = @{
        'FileName' = 1
    }
    'Scripts/Application/RemoveTableauDesktop.ps1' = @{
        'FileName' = 1
    }
    'Scripts/FileSystem/Get-WiredLANProfile.ps1' = @{
        'PSUseSingularNouns' = 1
    }
    'Scripts/General/CreateSupportPath.ps1' = @{
        'FileName' = 1
    }
    'Scripts/General/DSQuery Shortcut.ps1' = @{
        'FileName' = 1
    }
    'Scripts/Network/CheckDomainTrust.ps1' = @{
        'FileName' = 1
    }
    'Scripts/Network/DisableNetBIOS.ps1' = @{
        'FileName' = 1
    }
    'Scripts/Network/EnableNTPClient.ps1' = @{
        'FileName' = 1
    }
    'Scripts/Network/EnableTimeZoneUpdate.ps1' = @{
        'FileName' = 1
    }
    'Scripts/Network/GetLocation.ps1' = @{
        'FileName' = 1
    }
    'Scripts/Network/GetTZConfiguration.ps1' = @{
        'FileName' = 1
    }
    'Scripts/Network/multipleips.ps1' = @{
        'FileName' = 1
    }
    'Scripts/Office/ChangeOLP.ps1' = @{
        'FileName' = 1
    }
    'Scripts/System/PSWindowsUpdateModule-Package.ps1' = @{
        'FileName' = 1
    }
    'Scripts/System/RemoveWSUSSettings.ps1' = @{
        'FileName' = 1
        'PSUseSingularNouns' = 1
    }
    'Scripts/System/ResetDisplay.ps1' = @{
        'FileName' = 1
    }
    'Scripts/System/UpdatePSModules.ps1' = @{
        'FileName' = 1
        'PSUseSingularNouns' = 1
    }
    'Scripts/Utilities/GPOAudit.ps1' = @{
        'FileName' = 1
    }
    'Tools/Hooks/GitHooks.psm1' = @{
        'PSUseSingularNouns' = 1
    }
    'Tools/Test-ScriptPatterns.ps1' = @{
        'PSUseSingularNouns' = 1
    }
}
