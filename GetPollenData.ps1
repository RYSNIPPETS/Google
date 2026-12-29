#Requires -Version 5.1

<#
.SYNOPSIS
    Gets pollen index records and health recommendations.
.DESCRIPTION
    Set GOOGLE_POLLEN_API_KEY before running this script.
    Pass -Latitude and -Longitude together, or set GOOGLE_GEO_API_KEY
    to estimate the location from your public IP address.
    Use -Days to request one to five forecast days.
.EXAMPLE
    ./GetPollenData.ps1 -Latitude 48.8566 -Longitude 2.3522
#>

[CmdletBinding()]
param(
    [ValidateRange(1, 5)]
    [int] $Days = 1,

    [ValidateRange(-90.0, 90.0)]
    [Nullable[double]] $Latitude,

    [ValidateRange(-180.0, 180.0)]
    [Nullable[double]] $Longitude
)

Set-StrictMode -Version Latest

function Get-RequiredEnvironmentVariable {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string] $Name
    )

    $value = [Environment]::GetEnvironmentVariable($Name)
    if ([string]::IsNullOrWhiteSpace($value)) {
        throw [InvalidOperationException]::new(
            "Set the $Name environment variable before running this script."
        )
    }

    return $value
}

function Get-HttpStatusSuffix {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.ErrorRecord] $ErrorRecord
    )

    $response = Get-ObjectPropertyValue -InputObject $ErrorRecord.Exception -Name 'Response'
    $statusCode = Get-ObjectPropertyValue -InputObject $response -Name 'StatusCode'
    if ($null -eq $statusCode) {
        return ''
    }

    return " (HTTP $([int] $statusCode))"
}

function Get-ObjectPropertyValue {
    [CmdletBinding()]
    param(
        [AllowNull()]
        [object] $InputObject,

        [Parameter(Mandatory)]
        [string] $Name
    )

    if ($null -eq $InputObject) {
        return $null
    }

    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property) {
        return $null
    }

    return $property.Value
}

function Invoke-GoogleApiRequest {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string] $Service,

        [Parameter(Mandatory)]
        [uri] $Uri,

        [Parameter(Mandatory)]
        [ValidateSet('Get', 'Post')]
        [string] $Method,

        [Parameter(Mandatory)]
        [string] $ApiKey,

        [string] $Body,

        [string] $FieldMask
    )

    $headers = @{ 'X-Goog-Api-Key' = $ApiKey }
    if ($FieldMask) {
        $headers['X-Goog-FieldMask'] = $FieldMask
    }

    $parameters = @{
        Uri                = $Uri
        Method             = $Method
        Headers            = $headers
        UseBasicParsing    = $true
        TimeoutSec         = 20
        MaximumRedirection = 0
        ErrorAction        = 'Stop'
    }
    if ($PSBoundParameters.ContainsKey('Body')) {
        $parameters.ContentType = 'application/json'
        $parameters.Body = $Body
    }
    if ($PSVersionTable.PSVersion -ge [version] '7.4') {
        $parameters.OperationTimeoutSeconds = 20
    }

    try {
        Invoke-RestMethod @parameters
    }
    catch {
        $statusSuffix = Get-HttpStatusSuffix -ErrorRecord $_
        throw [InvalidOperationException]::new(
            "Google $Service API request failed$statusSuffix. Check the API key, restrictions, quota, request, and network connection."
        )
    }
}

function Get-GoogleCurrentLocation {
    [CmdletBinding()]
    param()

    $apiKey = Get-RequiredEnvironmentVariable -Name 'GOOGLE_GEO_API_KEY'
    $response = Invoke-GoogleApiRequest `
        -Service 'Geolocation' `
        -Uri 'https://www.googleapis.com/geolocation/v1/geolocate' `
        -Method Post `
        -ApiKey $apiKey `
        -Body '{"considerIp":true}'

    $responseLocation = Get-ObjectPropertyValue -InputObject $response -Name 'location'
    $latitude = Get-ObjectPropertyValue -InputObject $responseLocation -Name 'lat'
    $longitude = Get-ObjectPropertyValue -InputObject $responseLocation -Name 'lng'
    if ($null -eq $latitude -or $null -eq $longitude) {
        throw [InvalidOperationException]::new(
            'Google Geolocation API returned no latitude or longitude.'
        )
    }

    $accuracy = Get-ObjectPropertyValue -InputObject $response -Name 'accuracy'
    [pscustomobject]@{
        Latitude       = [double] $latitude
        Longitude      = [double] $longitude
        AccuracyMeters = $accuracy
    }
}

function Get-GoogleSearchLocation {
    [CmdletBinding()]
    param(
        [Nullable[double]] $Latitude,

        [Nullable[double]] $Longitude
    )

    if (($null -eq $Latitude) -xor ($null -eq $Longitude)) {
        throw [ArgumentException]::new('Specify both -Latitude and -Longitude, or omit both for IP-based location.')
    }

    if ($null -ne $Latitude) {
        return [pscustomobject]@{
            Latitude  = $Latitude
            Longitude = $Longitude
        }
    }

    $location = Get-GoogleCurrentLocation
    $accuracy = $location.AccuracyMeters
    if ($null -eq $accuracy) {
        $accuracyMessage = 'Google did not report an accuracy radius.'
    }
    else {
        $accuracyMessage = "Google reports an accuracy radius of $accuracy meters."
    }
    Write-Warning "Using an IP-based location. $accuracyMessage Pass -Latitude and -Longitude for a specific location."
    return $location
}

$apiKey = Get-RequiredEnvironmentVariable -Name 'GOOGLE_POLLEN_API_KEY'
$location = Get-GoogleSearchLocation -Latitude $Latitude -Longitude $Longitude
$latitudeText = $location.Latitude.ToString([Globalization.CultureInfo]::InvariantCulture)
$longitudeText = $location.Longitude.ToString([Globalization.CultureInfo]::InvariantCulture)
$uri = 'https://pollen.googleapis.com/v1/forecast:lookup' +
"?location.latitude=$latitudeText&location.longitude=$longitudeText&days=$Days&plantsDescription=false"

$response = Invoke-GoogleApiRequest -Service 'Pollen' -Uri $uri -Method Get -ApiKey $apiKey

$dailyInfo = Get-ObjectPropertyValue -InputObject $response -Name 'dailyInfo'
foreach ($day in $dailyInfo) {
    $pollenTypes = Get-ObjectPropertyValue -InputObject $day -Name 'pollenTypeInfo'
    if ($null -eq $pollenTypes) {
        continue
    }

    $dateValue = Get-ObjectPropertyValue -InputObject $day -Name 'date'
    $date = if ($null -ne $dateValue) {
        [datetime]::new(
            (Get-ObjectPropertyValue -InputObject $dateValue -Name 'year'),
            (Get-ObjectPropertyValue -InputObject $dateValue -Name 'month'),
            (Get-ObjectPropertyValue -InputObject $dateValue -Name 'day')
        )
    }
    foreach ($pollenType in $pollenTypes) {
        $indexInfo = Get-ObjectPropertyValue -InputObject $pollenType -Name 'indexInfo'
        [pscustomobject]@{
            Date                  = $date
            Name                  = Get-ObjectPropertyValue -InputObject $pollenType -Name 'displayName'
            InSeason              = Get-ObjectPropertyValue -InputObject $pollenType -Name 'inSeason'
            IndexName             = Get-ObjectPropertyValue -InputObject $indexInfo -Name 'displayName'
            IndexValue            = Get-ObjectPropertyValue -InputObject $indexInfo -Name 'value'
            IndexCategory         = Get-ObjectPropertyValue -InputObject $indexInfo -Name 'category'
            HealthRecommendations = (
                Get-ObjectPropertyValue -InputObject $pollenType -Name 'healthRecommendations'
            ) -join '; '
        }
    }
}
