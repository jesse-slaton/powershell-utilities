Set-StrictMode -Version 3.0
BeforeAll {
    Import-Module "$PSScriptRoot/../TestHelpers.psm1" -Force
    $script:ScriptPath = Resolve-ScriptUnderTest -Name $PSCommandPath
    . (Get-ScriptFunctionDefinition -Path $script:ScriptPath)

    # A current-weather response in the shape the OpenWeatherMap API returns.
    function New-WeatherResponse {
        param ([int]$StatusCode = 200, [double]$Degrees = 90, [double]$Temp = 71.6)
        $body = [ordered]@{
            name     = 'Springfield'
            timezone = -18000
            sys      = [ordered]@{ sunrise = 1700000000; sunset = 1700040000 }
            main     = [ordered]@{ temp = $Temp }
            weather  = @([ordered]@{ main = 'Clouds'; description = 'broken clouds' })
            wind     = [ordered]@{ speed = 5.5; deg = $Degrees }
        }
        [pscustomobject]@{ StatusCode = $StatusCode; Content = ($body | ConvertTo-Json -Depth 5) }
    }
}

Describe 'Get-Weather' {
    BeforeEach {
        $script:SavedToken = $env:WEATHER_API_TOKEN
        $env:WEATHER_API_TOKEN = 'test-key'
        Mock Invoke-WebRequest { New-WeatherResponse }
    }

    AfterEach {
        $env:WEATHER_API_TOKEN = $script:SavedToken
    }

    It 'asks the OpenWeatherMap current-weather API for the zip code and lower-cased country, with the key and imperial units' {
        $null = Get-Weather -ZipCode 10001 -Country US
        Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter {
            $Uri -eq 'https://api.openweathermap.org/data/2.5/weather?zip=10001,us&appid=test-key&units=imperial' -and $Method -eq 'Get'
        }
    }

    It 'passes metric units through' {
        $null = Get-Weather -ZipCode 75001 -Country FR -units metric
        Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $Uri -like '*&units=metric' -and $Uri -like '*zip=75001,fr&*' }
    }

    It 'rejects units other than metric and imperial' {
        { Get-Weather -ZipCode 10001 -Country US -units kelvin } | Should -Throw
        Should -Invoke Invoke-WebRequest -Times 0 -Exactly
    }

    It 'requires a zip code and a country' {
        { Get-Weather -ZipCode '' -Country US } | Should -Throw
        { Get-Weather -ZipCode 10001 -Country '' } | Should -Throw
    }

    It 'sets a 60-second timeout on the request' {
        $null = Get-Weather -ZipCode 10001 -Country US
        Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $TimeoutSec -eq 60 }
    }

    It 'returns one object with the city, times, temperature, condition and wind' {
        $weather = @(Get-Weather -ZipCode 10001 -Country US)
        $weather.Count | Should -Be 1
        $weather[0].PSObject.Properties.Name | Should -Be @('City', 'Sunrise', 'Sunset', 'Temp', 'Condition', 'WindSpeed', 'WindDirection')
        $weather[0].City | Should -Be 'Springfield'
        $weather[0].Condition | Should -Be 'Clouds (broken clouds)'
        $weather[0].WindSpeed | Should -Be 5.5
    }

    It 'rounds the temperature' {
        (Get-Weather -ZipCode 10001 -Country US).Temp | Should -Be 72
    }

    It 'shifts the sunrise and sunset by the location''s UTC offset' {
        $weather = Get-Weather -ZipCode 10001 -Country US
        $weather.Sunrise | Should -BeOfType [datetime]
        $weather.Sunrise | Should -Be ([datetime]'2023-11-14T17:13:20')
        $weather.Sunset | Should -Be ([datetime]'2023-11-15T04:20:00')
    }

    It 'names the wind direction from its bearing' -ForEach @(
        @{ Degrees = 0; Direction = 'N' }
        @{ Degrees = 45; Direction = 'NE' }
        @{ Degrees = 90; Direction = 'E' }
        @{ Degrees = 135; Direction = 'SE' }
        @{ Degrees = 180; Direction = 'S' }
        @{ Degrees = 225; Direction = 'SW' }
        @{ Degrees = 270; Direction = 'W' }
        @{ Degrees = 315; Direction = 'NW' }
        @{ Degrees = 360; Direction = 'N' }
    ) {
        $script:Bearing = $Degrees
        Mock Invoke-WebRequest { New-WeatherResponse -Degrees $script:Bearing }
        (Get-Weather -ZipCode 10001 -Country US).WindDirection | Should -Be $Direction
    }

    It 'returns nothing for an HTTP status other than 200, and says why only in the verbose stream' {
        Mock Invoke-WebRequest { New-WeatherResponse -StatusCode 404 }
        $output = Get-Weather -ZipCode 10001 -Country US -Verbose 4>&1
        @($output | Where-Object { $_ -isnot [System.Management.Automation.VerboseRecord] }) | Should -BeNullOrEmpty
        @($output | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }).Message | Should -Contain 'HTTP CODE : 404'
    }

    It 'returns nothing, with the error in the verbose stream, when the request fails' {
        Mock Invoke-WebRequest { throw 'name resolution failed' }
        $output = Get-Weather -ZipCode 10001 -Country US -Verbose 4>&1
        @($output | Where-Object { $_ -isnot [System.Management.Automation.VerboseRecord] }) | Should -BeNullOrEmpty
        @($output | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] }).Message | Should -Contain 'ERROR: name resolution failed'
    }

    It 'returns nothing when the response is not JSON' {
        Mock Invoke-WebRequest { [pscustomobject]@{ StatusCode = 200; Content = 'not json' } }
        Get-Weather -ZipCode 10001 -Country US | Should -BeNullOrEmpty
    }

    It 'returns the weather object under strict mode' {
        $weather = & { Set-StrictMode -Version 3.0; Get-Weather -ZipCode 10001 -Country US }
        $weather.City | Should -Be 'Springfield'
        $weather.Temp | Should -Be 72
        $weather.WindDirection | Should -Be 'E'
    }

    It 'keeps the weather object under strict mode when wind deg is omitted' {
        Mock Invoke-WebRequest {
            $body = [ordered]@{
                name     = 'Springfield'
                timezone = -18000
                sys      = [ordered]@{ sunrise = 1700000000; sunset = 1700040000 }
                main     = [ordered]@{ temp = 71.6 }
                weather  = @([ordered]@{ main = 'Clouds'; description = 'broken clouds' })
                wind     = [ordered]@{ speed = 5.5 }
            }
            [pscustomobject]@{ StatusCode = 200; Content = ($body | ConvertTo-Json -Depth 5) }
        }
        $weather = & { Set-StrictMode -Version 3.0; Get-Weather -ZipCode 10001 -Country US }
        $weather | Should -Not -BeNullOrEmpty
        $weather.WindSpeed | Should -Be 5.5
        $weather.WindDirection | Should -Be 'N'
    }

    It 'returns nothing under strict mode when the request fails' {
        Mock Invoke-WebRequest { throw 'name resolution failed' }
        @(& { Set-StrictMode -Version 3.0; Get-Weather -ZipCode 10001 -Country US }) | Should -BeNullOrEmpty
    }
}

Describe 'Get-Weather.ps1' {
    BeforeAll {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $script:Top = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] })
    }

    It 'only defines Get-Weather and runs nothing else' {
        $script:Top | Should -BeNullOrEmpty
    }
    It 'sets strict mode inside Get-Weather' {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:ScriptPath, [ref]$null, [ref]$null)
        $function = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-Weather' }, $true)
        $statements = @()
        foreach ($block in @($function.Body.BeginBlock, $function.Body.ProcessBlock, $function.Body.EndBlock)) {
            if ($block) { $statements += @($block.Statements) }
        }
        @($statements | Where-Object { $_.Extent.Text -match '^Set-StrictMode -Version 3\.0' }).Count | Should -Be 1
    }
}
