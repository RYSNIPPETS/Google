#Requires -Version 5.1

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

$modulePath = Join-Path -Path $PSScriptRoot -ChildPath '../GoogleApiUtilities.psm1'
Import-Module -Name $modulePath -Force

$properties = @(
    'Name',
    'Type',
    'Rating',
    'TotalRatings',
    'PriceLevel',
    'Address',
    'OpenNow',
    'Phone',
    'Website',
    'GoogleMaps',
    'BusinessStatus'
)

$PSBoundParameters['Radius'] = $Radius
$PSBoundParameters['MaxResultCount'] = $MaxResultCount
$PSBoundParameters['RankPreference'] = $RankPreference

Find-GoogleNearbyPlace -IncludedType 'middle_eastern_restaurant' -Property $properties @PSBoundParameters
