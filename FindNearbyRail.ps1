#Requires -Version 5.1

[CmdletBinding()]
param(
    [ValidateRange(1.0, 50000.0)]
    [double] $Radius = 50000.0,

    [ValidateRange(1, 20)]
    [int] $MaxResultCount = 10,

    [ValidateRange(-90.0, 90.0)]
    [Nullable[double]] $Latitude,

    [ValidateRange(-180.0, 180.0)]
    [Nullable[double]] $Longitude,

    [ValidateSet('Popularity', 'Distance')]
    [string] $RankPreference = 'Distance',

    [switch] $Basic
)

$modulePath = Join-Path -Path $PSScriptRoot -ChildPath 'GoogleApiUtilities.psm1'
Import-Module -Name $modulePath -Force

$properties = @(
    'Name',
    'Type',
    'Address',
    'Phone',
    'Rating',
    'TotalRatings',
    'GoogleMaps',
    'Restroom',
    'BusinessStatus'
)

$PSBoundParameters['Radius'] = $Radius
$PSBoundParameters['MaxResultCount'] = $MaxResultCount
$PSBoundParameters['RankPreference'] = $RankPreference

Find-GoogleNearbyPlace -IncludedType 'train_station' -Property $properties @PSBoundParameters
