# SearchableLog loader. Standard layout (see README.md, "Modules"): dot-source Private/*.ps1
# then Public/*.ps1. The manifest's FunctionsToExport is the authoritative export list.
#
# A Tanium package cannot import a module, so its build step concatenates Private/*.ps1 then
# Public/*.ps1 into one file and inlines it. Every file here only defines functions and holds
# no state until a caller runs Initialize-LogSession, so the concatenation is side-effect free.

Set-StrictMode -Version 3.0

# Initialize-LogSession picks its default folder with Resolve-SupportPath. A concatenated
# package must carry the three SupportPath functions too (see STANDARDS.md, section 13).
Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath '../SupportPath/SupportPath.psd1') -ErrorAction Stop

# The folders ship with the module; a missing one is not an error.
$private = @(Get-ChildItem -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
# Same for Public; the manifest's FunctionsToExport is the authoritative export list.
$public = @(Get-ChildItem -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)

foreach ($file in @($private + $public)) {
    . $file.FullName
}

Export-ModuleMember -Function @($public | ForEach-Object { $_.BaseName })
