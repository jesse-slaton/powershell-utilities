if (Get-Command -Name 'Install-PSResource' -ErrorAction SilentlyContinue) {
    Install-PSResource -Name Pester -Scope CurrentUser
} elseif (Get-Command -Name 'Install-Module' -ErrorAction SilentlyContinue) {
    Install-Module -Name Pester -Scope CurrentUser
} else {
    throw 'neither installer is available'
}
