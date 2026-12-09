function Copy-Sample {
    param([string] $source, [string] $destination)
    Copy-Item -Path $source -Destination $destination
}
