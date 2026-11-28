#Requires -Version 5.1

[CmdletBinding()]
param(
    [ValidateRange(1, 5)]
    [int] $Days = 1,

    [ValidateRange(-90.0, 90.0)]
    [Nullable[double]] $Latitude,

    [ValidateRange(-180.0, 180.0)]
    [Nullable[double]] $Longitude
)

$modulePath = Join-Path -Path $PSScriptRoot -ChildPath 'GoogleApiUtilities.psm1'
Import-Module -Name $modulePath -Force

Get-GooglePollenReport @PSBoundParameters
