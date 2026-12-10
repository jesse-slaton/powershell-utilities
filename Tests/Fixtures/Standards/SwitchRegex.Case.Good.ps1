switch -Regex ('a') {
    '\d' { 'x'; break }
    '\D' { 'y'; break }
    default { 'z' }
}
