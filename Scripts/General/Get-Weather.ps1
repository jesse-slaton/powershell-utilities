#Requires -Version 7.0

<#
.SYNOPSIS
    Defines Get-Weather, which returns the current weather for a postal code from OpenWeatherMap.

.DESCRIPTION
    Defines the Get-Weather function and does nothing else: running the script without
    dot-sourcing it produces no output and leaves nothing defined. The function queries
    the OpenWeatherMap current-weather API and returns an object with the city,
    sunrise, sunset, temperature, condition and wind. See Get-Help Get-Weather -Full
    for its parameters.

.EXAMPLE
    . .\Get-Weather.ps1
    $env:WEATHER_API_TOKEN = '<ApiKey>'
    Get-Weather -ZipCode 10001 -Country US

    Dot-sources the script, sets the API key for the session, and gets the weather.

.NOTES
    Requires PowerShell 7.0. Needs network access to api.openweathermap.org and an
    OpenWeatherMap API key in the WEATHER_API_TOKEN environment variable. No admin
    rights needed.
.LINK
    https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/Get-Weather/
#>

# The comment-based help above describes this script, not the function below.
function Get-Weather {
    <#
    .SYNOPSIS
        Returns the current weather for a postal code from the OpenWeatherMap API.

    .DESCRIPTION
        Calls https://api.openweathermap.org/data/2.5/weather with the zip code,
        country code, units and the API key in $env:WEATHER_API_TOKEN. On HTTP 200 it
        returns one object with City, Sunrise and Sunset (the API's Unix times shifted
        by the location's UTC offset, as DateTime values), Temp (rounded), Condition
        ("<main> (<description>)"), WindSpeed and WindDirection (one of N, NE, E, SE,
        S, SW, W, NW). On any other status or on an error it returns $null and writes
        the reason only to the verbose stream.

    .PARAMETER ZipCode
        Postal code to look up, for example 10001.

    .PARAMETER Country
        Two-letter country code, for example US. It is converted to lower case.

    .PARAMETER Units
        metric or imperial. Defaults to imperial (Fahrenheit, miles per hour) when
        omitted.

    .EXAMPLE
        Get-Weather -ZipCode 10001 -Country US

        Returns the current weather for that zip code in imperial units.

    .EXAMPLE
        Get-Weather -ZipCode 75001 -Country FR -Units metric -Verbose

        Returns the weather in metric units and shows the error, if any, as verbose
        output.
    .LINK
        https://jesse-slaton.github.io/powershell-utilities/reference/scripts/General/Get-Weather/
    #>
    [CmdletBinding()]
    param (
        [Parameter(Mandatory = $true)] [ValidateNotNullOrEmpty()] [string] $ZipCode
        , [Parameter(Mandatory = $true)] [ValidateNotNullOrEmpty()] [string] $Country
        , [Parameter(Mandatory = $false)] [ValidateSet('metric', 'imperial')] [string] $Units = 'imperial'
    )

    Set-StrictMode -Version 3.0

    $countryCode = $country.ToLower()
    $apiToken = "$env:WEATHER_API_TOKEN"
    $direction = "N", "NE", "E", "SE", "S", "SW", "W", "NW", "N"
    $url = "https://api.openweathermap.org/data/2.5/weather?zip=$($ZipCode),$($countryCode)&appid=$($apiToken)&units=$($Units)"

    try {
        $webRequest = Invoke-WebRequest -Uri $url -Method Get -TimeoutSec 60 -ErrorAction Stop

        if ($webRequest.StatusCode -eq 200) {

            $json = ConvertFrom-Json -InputObject $($webRequest.Content)

            $date = Get-Date "1/1/1970"
            $date = $date.AddSeconds($($json.timezone))

            $wind = if ($null -ne $json.PSObject.Properties['wind']) { $json.wind } else { $null }
            $windSpeed = if ($null -ne $wind -and $null -ne $wind.PSObject.Properties['speed']) { $wind.speed } else { $null }
            $windDeg = if ($null -ne $wind -and $null -ne $wind.PSObject.Properties['deg']) { $wind.deg } else { $null }
            $weatherObject = [PSCustomObject]@{
                City      = "$($json.name)"
                Sunrise   = [System.DateTimeOffset]::FromUnixTimeSeconds($json.sys.sunrise + $json.timezone).DateTime
                Sunset    = [System.DateTimeOffset]::FromUnixTimeSeconds($json.sys.sunset + $json.timezone).DateTime
                Temp      = [math]::Round($json.main.temp)
                Condition = "$($json.weather.main) ($($json.weather.description))"
                WindSpeed = $windSpeed
                WindDirection = $direction[[Math]::Round($windDeg / 45)]
            }

            return $weatherObject
        } else {
            Write-Verbose "HTTP CODE : $($webRequest.StatusCode)"
            return $Null
        }
    } catch {
        Write-Verbose "ERROR: $($_)"
        return $NULL
    }
}
