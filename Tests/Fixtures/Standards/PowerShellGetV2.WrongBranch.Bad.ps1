if (Get-Command -Name 'Install-PSResource' -ErrorAction SilentlyContinue) {
    Install-Module -Name Pester -Scope CurrentUser
} else {
    Install-Module -Name Pester -Scope CurrentUser
}
