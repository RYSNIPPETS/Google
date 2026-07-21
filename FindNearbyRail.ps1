#Requires -Version 5.1

[CmdletBinding()]
param(
    [ValidateRange(1.0, 50000.0)]
    [double] $Radius = 50000.0,

    [ValidateRange(1, 20)]
    [int] $MaxResultCount = 10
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

Find-GoogleNearbyPlace `
    -IncludedType 'train_station' `
    -Property $properties `
    -Radius $Radius `
    -MaxResultCount $MaxResultCount
