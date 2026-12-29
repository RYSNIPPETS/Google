#Requires -Version 5.1

<#
.SYNOPSIS
    Finds nearby Mediterranean restaurants with Google Places.
.DESCRIPTION
    Set GOOGLE_PLACES_API_NEW_KEY before running this script.
    Pass -Latitude and -Longitude together, or set GOOGLE_GEO_API_KEY
    to estimate the location from your public IP address.
    Use -Basic for the Nearby Search Pro fields. Results include any provider attributions.
.EXAMPLE
    ./FindMediterraneanRest.ps1 -Latitude 48.8566 -Longitude 2.3522
#>

[CmdletBinding()]
param(
    [ValidateRange(1.0, 50000.0)]
    [double] $Radius = 5000.0,

    [ValidateRange(1, 20)]
    [int] $MaxResultCount = 10,

    [ValidateRange(-90.0, 90.0)]
    [Nullable[double]] $Latitude,

    [ValidateRange(-180.0, 180.0)]
    [Nullable[double]] $Longitude,

    [ValidateSet('Popularity', 'Distance')]
    [string] $RankPreference = 'Popularity',

    [switch] $Basic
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

$apiKey = Get-RequiredEnvironmentVariable -Name 'GOOGLE_PLACES_API_NEW_KEY'
$location = Get-GoogleSearchLocation -Latitude $Latitude -Longitude $Longitude

$fields = [ordered]@{
    Name           = 'displayName'
    Type           = 'primaryTypeDisplayName'
    Rating         = 'rating'
    TotalRatings   = 'userRatingCount'
    PriceLevel     = 'priceLevel'
    Address        = 'formattedAddress'
    OpenNow        = 'currentOpeningHours'
    Phone          = 'internationalPhoneNumber'
    Website        = 'websiteUri'
    GoogleMaps     = 'googleMapsUri'
    BusinessStatus = 'businessStatus'
}
$properties = if ($Basic) {
    @('Name', 'Type', 'Address', 'GoogleMaps', 'BusinessStatus')
}
else {
    $fields.Keys
}
$fieldMask = @($properties | ForEach-Object { "places.$($fields[$_])" }) + 'places.attributions'

$body = @{
    includedTypes       = @('mediterranean_restaurant')
    maxResultCount      = $MaxResultCount
    rankPreference      = $RankPreference.ToUpperInvariant()
    locationRestriction = @{
        circle = @{
            center = @{
                latitude  = $location.Latitude
                longitude = $location.Longitude
            }
            radius = $Radius
        }
    }
} | ConvertTo-Json -Depth 5

$response = Invoke-GoogleApiRequest `
    -Service 'Places' `
    -Uri 'https://places.googleapis.com/v1/places:searchNearby' `
    -Method Post `
    -ApiKey $apiKey `
    -Body $body `
    -FieldMask ($fieldMask -join ',')

$places = Get-ObjectPropertyValue -InputObject $response -Name 'places'
foreach ($place in $places) {
    $record = [ordered]@{}
    foreach ($propertyName in $properties) {
        $value = Get-ObjectPropertyValue -InputObject $place -Name $fields[$propertyName]
        if ($propertyName -in 'Name', 'Type') {
            $value = Get-ObjectPropertyValue -InputObject $value -Name 'text'
        }
        elseif ($propertyName -eq 'OpenNow') {
            $value = Get-ObjectPropertyValue -InputObject $value -Name 'openNow'
        }
        $record[$propertyName] = $value
    }
    $record['Attributions'] = @(Get-ObjectPropertyValue -InputObject $place -Name 'attributions' |
        Where-Object { $null -ne $_ })

    [pscustomobject] $record
}
