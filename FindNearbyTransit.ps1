#Requires -Version 5.1

[CmdletBinding()]
param(
    [ValidateRange(1.0, 50000.0)]
    [double] $Radius = 5000.0,

    [ValidateRange(1, 20)]
    [int] $MaxResultCount = 10
)

$modulePath = Join-Path -Path $PSScriptRoot -ChildPath 'GoogleApiUtilities.psm1'
Import-Module -Name $modulePath -Force

$properties = @(
    'Name',
    'Type',
    'Rating',
    'TotalRatings',
    'GoogleMaps',
    'BusinessStatus'
)

Find-GoogleNearbyPlace `
    -IncludedType 'transit_station' `
    -Property $properties `
    -Radius $Radius `
    -MaxResultCount $MaxResultCount
