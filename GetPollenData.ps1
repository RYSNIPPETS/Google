#Requires -Version 5.1

[CmdletBinding()]
param(
    [ValidateRange(1, 5)]
    [int] $Days = 1
)

$modulePath = Join-Path -Path $PSScriptRoot -ChildPath 'GoogleApiUtilities.psm1'
Import-Module -Name $modulePath -Force

Get-GooglePollenReport -Days $Days
