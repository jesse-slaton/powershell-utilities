switch -Wildcard ('a.ps1') {
    '*.ps1' { 'x'; break }
    default { 'y' }
}
