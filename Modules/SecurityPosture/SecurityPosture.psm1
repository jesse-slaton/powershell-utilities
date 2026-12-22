# SecurityPosture loader. Standard layout (see README.md, "Modules"): dot-source Private/*.ps1
# then Public/*.ps1, and export the Public functions. The manifest's FunctionsToExport
# and AliasesToExport are the authoritative export lists.

Set-StrictMode -Version 3.0

# Private/ is optional, so a missing folder is not an error.
$private = @(Get-ChildItem -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
# Public/ holds the exported function files; the check below still tolerates a missing folder.
$public = @(Get-ChildItem -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)

foreach ($file in @($private + $public)) {
    . $file.FullName
}

if ($public.Count -gt 0) {
    Export-ModuleMember -Function @($public | ForEach-Object { $_.BaseName }) -Alias '*'
}
