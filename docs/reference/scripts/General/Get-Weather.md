# Get-Weather

<!-- Generated from the comment-based help in Scripts/General/Get-Weather.ps1. Edit the help there, not this page. -->

Defines Get-Weather, which returns the current weather for a postal code from OpenWeatherMap.

Script: [`Scripts/General/Get-Weather.ps1`](https://github.com/jesse-slaton/powershell-utilities/blob/main/Scripts/General/Get-Weather.ps1)

## Description

Defines the Get-Weather function and does nothing else: running the script without dot-sourcing it produces no output and leaves nothing defined. The function queries the OpenWeatherMap current-weather API and returns an object with the city, sunrise, sunset, temperature, condition and wind. See Get-Help Get-Weather -Full for its parameters.

## Syntax

```powershell
Get-Weather.ps1
```

## Examples

### Example 1

```powershell
. .\Get-Weather.ps1
$env:WEATHER_API_TOKEN = '<ApiKey>'
Get-Weather -ZipCode 10001 -Country US
```

Dot-sources the script, sets the API key for the session, and gets the weather.

## Notes

Needs network access to api.openweathermap.org and an OpenWeatherMap API key in the WEATHER\_API\_TOKEN environment variable. Works in Windows PowerShell 5.1 and PowerShell 7. No admin rights needed.

## Function Get-Weather

Returns the current weather for a postal code from the OpenWeatherMap API.

### Description (Get-Weather)

Calls <https://api.openweathermap.org/data/2.5/weather> with the zip code, country code, units and the API key in \$env:WEATHER\_API\_TOKEN. On HTTP 200 it returns one object with City, Sunrise and Sunset (the API's Unix times shifted by the location's UTC offset, as DateTime values), Temp (rounded), Condition ("&lt;main&gt; (&lt;description&gt;)"), WindSpeed and WindDirection (one of N, NE, E, SE, S, SW, W, NW). On any other status or on an error it returns \$null and writes the reason only to the verbose stream.

### Syntax (Get-Weather)

```powershell
Get-Weather [-ZipCode] <string> [-Country] <string> [[-Units] <string>] [<CommonParameters>]
```

### Parameters (Get-Weather)

#### -ZipCode (Get-Weather)

Postal code to look up, for example 10001.

- Type: `string`
- Mandatory: Yes
- Position: 0
- Default value: None
- Pipeline input: No

#### -Country (Get-Weather)

Two-letter country code, for example US. It is converted to lower case.

- Type: `string`
- Mandatory: Yes
- Position: 1
- Default value: None
- Pipeline input: No

#### -Units (Get-Weather)

metric or imperial. Defaults to imperial (Fahrenheit, miles per hour) when omitted.

- Type: `string`
- Mandatory: No
- Position: 2
- Default value: `'imperial'`
- Pipeline input: No
- Accepted values: `metric`, `imperial`

### Examples (Get-Weather)

#### Example 1 (Get-Weather)

```powershell
Get-Weather -ZipCode 10001 -Country US
```

Returns the current weather for that zip code in imperial units.

#### Example 2 (Get-Weather)

```powershell
Get-Weather -ZipCode 75001 -Country FR -Units metric -Verbose
```

Returns the weather in metric units and shows the error, if any, as verbose output.
