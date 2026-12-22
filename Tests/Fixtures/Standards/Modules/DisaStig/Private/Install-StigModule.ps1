function Invoke-StigModuleInstall {
    if (Get-Command -Name 'Install-PSResource' -ErrorAction SilentlyContinue) {
        Install-PSResource -Name Pester
    } elseif (Get-Command -Name 'Install-Module' -ErrorAction SilentlyContinue) {
        Install-Module -Name Pester
    } else {
        throw 'neither installer is available'
    }
}
