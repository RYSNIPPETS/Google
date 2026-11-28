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

$script:BasicPlaceProperties = @('Name', 'Type', 'Address', 'GoogleMaps', 'BusinessStatus')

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
    Searches Places API (New) around explicit coordinates or an approximate
    IP-based location. Results include the requested properties and any
    provider attributions. Basic selects fields in the Nearby Search Pro tier.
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
        [int] $MaxResultCount = 10,

        [ValidateRange(-90.0, 90.0)]
        [Nullable[double]] $Latitude,

        [ValidateRange(-180.0, 180.0)]
        [Nullable[double]] $Longitude,

        [ValidateSet('Popularity', 'Distance')]
        [string] $RankPreference = 'Popularity',

        [switch] $Basic
    )

    $apiKey = Get-RequiredEnvironmentVariable -Name 'GOOGLE_PLACES_API_NEW_KEY'
    $location = Get-GoogleSearchLocation -Latitude $Latitude -Longitude $Longitude

    if ($Basic) {
        $Property = $script:BasicPlaceProperties
    }
    $fieldMask = @($Property |
        ForEach-Object { $script:PlacePropertyDefinitions[$_] } |
        Select-Object -Unique) + 'places.attributions'

    $body = @{
        includedTypes       = @($IncludedType)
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
        foreach ($propertyName in $Property) {
            $record[$propertyName] = Get-PlacePropertyValue -Place $place -Property $propertyName
        }
        $record['Attributions'] = @(Get-ObjectPropertyValue -InputObject $place -Name 'attributions' |
            Where-Object { $null -ne $_ })

        [pscustomobject] $record
    }
}

function Get-GoogleAirQualityReport {
    <#
    .SYNOPSIS
    Gets current air-quality index records for explicit coordinates or an
    approximate IP-based location.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [ValidateRange(-90.0, 90.0)]
        [Nullable[double]] $Latitude,

        [ValidateRange(-180.0, 180.0)]
        [Nullable[double]] $Longitude
    )

    $apiKey = Get-RequiredEnvironmentVariable -Name 'GOOGLE_AIR_QUALITY_API_KEY'
    $location = Get-GoogleSearchLocation -Latitude $Latitude -Longitude $Longitude
    $body = @{
        location = @{
            latitude  = $location.Latitude
            longitude = $location.Longitude
        }
    } | ConvertTo-Json -Depth 3

    $response = Invoke-GoogleApiRequest `
        -Service 'Air Quality' `
        -Uri 'https://airquality.googleapis.com/v1/currentConditions:lookup' `
        -Method Post `
        -ApiKey $apiKey `
        -Body $body

    $indexes = Get-ObjectPropertyValue -InputObject $response -Name 'indexes'
    $dateTime = Get-ObjectPropertyValue -InputObject $response -Name 'dateTime'
    foreach ($index in $indexes) {
        [pscustomobject]@{
            DateTime          = if ($null -ne $dateTime) { [datetime] $dateTime }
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
    Gets pollen index records for explicit coordinates or an approximate
    IP-based location.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [ValidateRange(1, 5)]
        [int] $Days = 1,

        [ValidateRange(-90.0, 90.0)]
        [Nullable[double]] $Latitude,

        [ValidateRange(-180.0, 180.0)]
        [Nullable[double]] $Longitude
    )

    $apiKey = Get-RequiredEnvironmentVariable -Name 'GOOGLE_POLLEN_API_KEY'
    $location = Get-GoogleSearchLocation -Latitude $Latitude -Longitude $Longitude
    $latitude = $location.Latitude.ToString([Globalization.CultureInfo]::InvariantCulture)
    $longitude = $location.Longitude.ToString([Globalization.CultureInfo]::InvariantCulture)
    $uri = 'https://pollen.googleapis.com/v1/forecast:lookup' +
    "?location.latitude=$latitude&location.longitude=$longitude&days=$Days&plantsDescription=false"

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
}

Export-ModuleMember -Function @(
    'Find-GoogleNearbyPlace',
    'Get-GoogleAirQualityReport',
    'Get-GooglePollenReport'
)
