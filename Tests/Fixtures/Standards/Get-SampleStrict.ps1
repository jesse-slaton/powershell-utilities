Set-StrictMode -Version 3.0
$value = 1
if ($value) { 'x' }
function Get-Sample {
    param([string] $Name)
    foreach ($item in @('a')) {
        $item
    }
}
