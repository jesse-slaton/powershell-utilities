switch -Wildcard ('a.ps1') {
    # switch-fallthrough: a script counts as a script and as PowerShell
    '*.ps*'
    {
        'x'
    }
    default { 'y' }
}
