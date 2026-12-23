# Replay case for the sample script. Tests/README.md describes the keys.
@{
    Script    = 'Tests/Fixtures/AgentContract/Set-SampleFile.ps1'
    Folder    = @('data')
    Argument  = @{ Path = '{root}/data' }
    OtherPlan = @{ Text = 'other' }
    OverCap   = @{ Count = '9' }
}
