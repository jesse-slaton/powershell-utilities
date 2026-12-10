switch -Wildcard ('a.ps1') {
    '*.ps*' { 'x' }
    # switch-fallthrough: a script counts as a script and as PowerShell
    '*.txt' { 'y' }
    default { 'z' }
}
