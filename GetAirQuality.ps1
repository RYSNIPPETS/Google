#Requires -Version 5.1

[CmdletBinding()]
param()

$modulePath = Join-Path -Path $PSScriptRoot -ChildPath 'GoogleApiUtilities.psm1'
Import-Module -Name $modulePath -Force

Get-GoogleAirQualityReport
