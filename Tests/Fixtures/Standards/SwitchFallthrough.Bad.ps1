switch -Wildcard ('a.ps1') {
    '*.ps1' { 'x' }
    default { 'y' }
}
