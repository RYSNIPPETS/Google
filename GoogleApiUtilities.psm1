Set-StrictMode -Version Latest

$script:PlacePropertyDefinitions = [ordered]@{
    Name           = 'places.displayName'
    Type           = 'places.primaryTypeDisplayName'
    Address        = 'places.formattedAddress'
    Phone          = 'places.internationalPhoneNumber'
    Rating         = 'places.rating'
    TotalRatings   = 'places.userRatingCount'
    PriceLevel     = 'places.priceLevel'
    OpenNow        = 'places.currentOpeningHours'
    Website        = 'places.websiteUri'
    GoogleMaps     = 'places.googleMapsUri'
    Restroom       = 'places.restroom'
    BusinessStatus = 'places.businessStatus'
}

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

function Get-GoogleCurrentLocation {
    [CmdletBinding()]
    param()

    $apiKey = Get-RequiredEnvironmentVariable -Name 'GOOGLE_GEO_API_KEY'
    $encodedApiKey = [Uri]::EscapeDataString($apiKey)
    $uri = "https://www.googleapis.com/geolocation/v1/geolocate?key=$encodedApiKey"

    try {
        $response = Invoke-RestMethod `
            -Uri $uri `
            -Method Post `
            -ContentType 'application/json' `
            -Body '{}' `
            -ErrorAction Stop
    }
    catch {
        $statusSuffix = Get-HttpStatusSuffix -ErrorRecord $_
        throw [InvalidOperationException]::new(
            "Google Geolocation API request failed$statusSuffix. Check the API key, restrictions, quota, and network connection."
        )
    }

    $responseLocation = Get-ObjectPropertyValue -InputObject $response -Name 'location'
    $latitude = Get-ObjectPropertyValue -InputObject $responseLocation -Name 'lat'
    $longitude = Get-ObjectPropertyValue -InputObject $responseLocation -Name 'lng'
    if ($null -eq $latitude -or $null -eq $longitude) {
        throw [InvalidOperationException]::new(
            'Google Geolocation API returned no latitude or longitude.'
        )
    }

    [pscustomobject]@{
        Latitude       = [double] $latitude
        Longitude      = [double] $longitude
        AccuracyMeters = if ($null -ne (Get-ObjectPropertyValue -InputObject $response -Name 'accuracy')) {
            [double] (Get-ObjectPropertyValue -InputObject $response -Name 'accuracy')
        }
        else {
            $null
        }
    }
}

function Get-PlacePropertyValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object] $Place,

        [Parameter(Mandatory)]
        [string] $Property
    )

    switch ($Property) {
        'Name' {
            $displayName = Get-ObjectPropertyValue -InputObject $Place -Name 'displayName'
            return Get-ObjectPropertyValue -InputObject $displayName -Name 'text'
        }
        'Type' {
            $typeDisplayName = Get-ObjectPropertyValue -InputObject $Place -Name 'primaryTypeDisplayName'
            return Get-ObjectPropertyValue -InputObject $typeDisplayName -Name 'text'
        }
        'Address' { return Get-ObjectPropertyValue -InputObject $Place -Name 'formattedAddress' }
        'Phone' { return Get-ObjectPropertyValue -InputObject $Place -Name 'internationalPhoneNumber' }
        'Rating' { return Get-ObjectPropertyValue -InputObject $Place -Name 'rating' }
        'TotalRatings' { return Get-ObjectPropertyValue -InputObject $Place -Name 'userRatingCount' }
        'PriceLevel' { return Get-ObjectPropertyValue -InputObject $Place -Name 'priceLevel' }
        'OpenNow' {
            $openingHours = Get-ObjectPropertyValue -InputObject $Place -Name 'currentOpeningHours'
            return Get-ObjectPropertyValue -InputObject $openingHours -Name 'openNow'
        }
        'Website' { return Get-ObjectPropertyValue -InputObject $Place -Name 'websiteUri' }
        'GoogleMaps' { return Get-ObjectPropertyValue -InputObject $Place -Name 'googleMapsUri' }
        'Restroom' { return Get-ObjectPropertyValue -InputObject $Place -Name 'restroom' }
        'BusinessStatus' { return Get-ObjectPropertyValue -InputObject $Place -Name 'businessStatus' }
        default {
            throw [ArgumentException]::new("Unsupported place property: $Property")
        }
    }
}

function Find-GoogleNearbyPlace {
    <#
    .SYNOPSIS
    Finds nearby places of a specified Google Places type.
    .DESCRIPTION
    Resolves the caller's approximate location, searches Places API (New),
    and emits objects containing only the requested properties.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string] $IncludedType,

        [Parameter(Mandatory)]
        [ValidateSet(
            'Name',
            'Type',
            'Address',
            'Phone',
            'Rating',
            'TotalRatings',
            'PriceLevel',
            'OpenNow',
            'Website',
            'GoogleMaps',
            'Restroom',
            'BusinessStatus'
        )]
        [string[]] $Property,

        [ValidateRange(1.0, 50000.0)]
        [double] $Radius = 5000.0,

        [ValidateRange(1, 20)]
        [int] $MaxResultCount = 10
    )

    $apiKey = Get-RequiredEnvironmentVariable -Name 'GOOGLE_PLACES_API_NEW_KEY'
    $location = Get-GoogleCurrentLocation

    $fieldMask = $Property |
        ForEach-Object { $script:PlacePropertyDefinitions[$_] } |
        Select-Object -Unique

    $body = @{
        includedTypes       = @($IncludedType)
        maxResultCount      = $MaxResultCount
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

    $headers = @{
        'X-Goog-Api-Key'   = $apiKey
        'X-Goog-FieldMask' = $fieldMask -join ','
    }

    try {
        $response = Invoke-RestMethod `
            -Uri 'https://places.googleapis.com/v1/places:searchNearby' `
            -Method Post `
            -ContentType 'application/json' `
            -Headers $headers `
            -Body $body `
            -ErrorAction Stop
    }
    catch {
        $statusSuffix = Get-HttpStatusSuffix -ErrorRecord $_
        throw [InvalidOperationException]::new(
            "Google Places API request failed$statusSuffix. Check the API key, restrictions, quota, request type, and network connection."
        )
    }

    $places = Get-ObjectPropertyValue -InputObject $response -Name 'places'
    foreach ($place in @($places)) {
        $record = [ordered]@{}
        foreach ($propertyName in $Property) {
            $record[$propertyName] = Get-PlacePropertyValue -Place $place -Property $propertyName
        }

        [pscustomobject] $record
    }
}

function Get-GoogleAirQualityReport {
    <#
    .SYNOPSIS
    Gets current air-quality index records for the caller's location.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param()

    $apiKey = Get-RequiredEnvironmentVariable -Name 'GOOGLE_AIR_QUALITY_API_KEY'
    $location = Get-GoogleCurrentLocation
    $body = @{
        location = @{
            latitude  = $location.Latitude
            longitude = $location.Longitude
        }
    } | ConvertTo-Json -Depth 3

    try {
        $response = Invoke-RestMethod `
            -Uri 'https://airquality.googleapis.com/v1/currentConditions:lookup' `
            -Method Post `
            -ContentType 'application/json' `
            -Headers @{ 'X-Goog-Api-Key' = $apiKey } `
            -Body $body `
            -ErrorAction Stop
    }
    catch {
        $statusSuffix = Get-HttpStatusSuffix -ErrorRecord $_
        throw [InvalidOperationException]::new(
            "Google Air Quality API request failed$statusSuffix. Check the API key, restrictions, quota, coverage, and network connection."
        )
    }

    $indexes = Get-ObjectPropertyValue -InputObject $response -Name 'indexes'
    foreach ($index in @($indexes)) {
        [pscustomobject]@{
            DateTime          = [datetime] (Get-ObjectPropertyValue -InputObject $response -Name 'dateTime')
            RegionCode        = Get-ObjectPropertyValue -InputObject $response -Name 'regionCode'
            Name              = Get-ObjectPropertyValue -InputObject $index -Name 'displayName'
            AQI               = Get-ObjectPropertyValue -InputObject $index -Name 'aqi'
            AQIDisplay        = Get-ObjectPropertyValue -InputObject $index -Name 'aqiDisplay'
            Category          = Get-ObjectPropertyValue -InputObject $index -Name 'category'
            DominantPollutant = Get-ObjectPropertyValue -InputObject $index -Name 'dominantPollutant'
        }
    }
}

function Get-GooglePollenReport {
    <#
    .SYNOPSIS
    Gets pollen index records for the caller's location.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [ValidateRange(1, 5)]
        [int] $Days = 1
    )

    $apiKey = Get-RequiredEnvironmentVariable -Name 'GOOGLE_POLLEN_API_KEY'
    $location = Get-GoogleCurrentLocation
    $latitude = $location.Latitude.ToString([Globalization.CultureInfo]::InvariantCulture)
    $longitude = $location.Longitude.ToString([Globalization.CultureInfo]::InvariantCulture)
    $uri = 'https://pollen.googleapis.com/v1/forecast:lookup' +
    "?location.latitude=$latitude&location.longitude=$longitude&days=$Days&plantsDescription=false"

    try {
        $response = Invoke-RestMethod `
            -Uri $uri `
            -Method Get `
            -Headers @{ 'X-Goog-Api-Key' = $apiKey } `
            -ErrorAction Stop
    }
    catch {
        $statusSuffix = Get-HttpStatusSuffix -ErrorRecord $_
        throw [InvalidOperationException]::new(
            "Google Pollen API request failed$statusSuffix. Check the API key, restrictions, quota, coverage, and network connection."
        )
    }

    $dailyInfo = Get-ObjectPropertyValue -InputObject $response -Name 'dailyInfo'
    foreach ($day in @($dailyInfo)) {
        $dateValue = Get-ObjectPropertyValue -InputObject $day -Name 'date'
        $date = [datetime]::new(
            (Get-ObjectPropertyValue -InputObject $dateValue -Name 'year'),
            (Get-ObjectPropertyValue -InputObject $dateValue -Name 'month'),
            (Get-ObjectPropertyValue -InputObject $dateValue -Name 'day')
        )
        $pollenTypes = Get-ObjectPropertyValue -InputObject $day -Name 'pollenTypeInfo'
        foreach ($pollenType in @($pollenTypes)) {
            $indexInfo = Get-ObjectPropertyValue -InputObject $pollenType -Name 'indexInfo'
            [pscustomobject]@{
                Date                  = $date
                Name                  = Get-ObjectPropertyValue -InputObject $pollenType -Name 'displayName'
                IndexName             = Get-ObjectPropertyValue -InputObject $indexInfo -Name 'displayName'
                IndexValue            = Get-ObjectPropertyValue -InputObject $indexInfo -Name 'value'
                IndexCategory         = Get-ObjectPropertyValue -InputObject $indexInfo -Name 'category'
                HealthRecommendations = (
                    Get-ObjectPropertyValue -InputObject $pollenType -Name 'healthRecommendations'
                ) -join '; '
            }
        }
    }
}

Export-ModuleMember -Function @(
    'Find-GoogleNearbyPlace',
    'Get-GoogleAirQualityReport',
    'Get-GooglePollenReport'
)
