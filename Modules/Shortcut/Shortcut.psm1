# Shortcut loader, the standard layout (see README.md, "Modules").

Set-StrictMode -Version 3.0

# A module without helpers is allowed.
$private = @(Get-ChildItem -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Private') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
# A module without commands is allowed.
$public = @(Get-ChildItem -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath 'Public') -Filter '*.ps1' -File -ErrorAction SilentlyContinue)

foreach ($file in @($private + $public)) {
    . $file.FullName
}

if ($public.Count -gt 0) {
    Export-ModuleMember -Function @($public | ForEach-Object { $_.BaseName }) -Alias '*'
}
