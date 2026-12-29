#Requires -Version 5.1

<#
.SYNOPSIS
    Checks each Google script in isolation with simulated API responses.
.DESCRIPTION
    Uses temporary files and placeholder environment variables. No network
    requests or Google credentials are needed.
.EXAMPLE
    ./Tests/TestStandalone.ps1
#>

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$files = @(Get-ChildItem -LiteralPath $root -Filter '*.ps1' -Recurse -File |
    Where-Object { $_.DirectoryName -ne $PSScriptRoot })
if ($files.Count -ne 41) { throw "Expected 41 Google snippets, found $($files.Count)." }

# Shadow the HTTP cmdlet only in the test scope and its child scripts.
function Invoke-TestRequest {
    [CmdletBinding()]
    param(
        [uri] $Uri, [string] $Method, [hashtable] $Headers, [string] $Body,
        [string] $ContentType, [switch] $UseBasicParsing, [int] $TimeoutSec,
        [int] $MaximumRedirection, [int] $OperationTimeoutSeconds
    )

    if (-not $UseBasicParsing -or $MaximumRedirection -ne 0 -or $TimeoutSec -ne 20 -or
        ($PSVersionTable.PSVersion -ge [version] '7.4' -and $OperationTimeoutSeconds -ne 20) -or
        ($Method -eq 'Post' -and $ContentType -ne 'application/json')) {
        throw 'Unexpected HTTP options.'
    }
    $requests.Add([pscustomobject]@{
        Host      = $Uri.Host
        Method    = $Method
        Key       = $Headers['X-Goog-Api-Key']
        FieldMask = $Headers['X-Goog-FieldMask']
        Body      = $Body
    })
    switch ($Uri.Host) {
        'www.googleapis.com' {
            [pscustomobject]@{ location = [pscustomobject]@{ lat = 1; lng = 2 }; accuracy = 30 }
        }
        'places.googleapis.com' {
            [pscustomobject]@{ places = @([pscustomobject]@{
                displayName  = [pscustomobject]@{ text = 'Sample' }
                attributions = @([pscustomobject]@{ provider = 'Example' })
            }) }
        }
        'airquality.googleapis.com' {
            [pscustomobject]@{ indexes = @([pscustomobject]@{ displayName = 'Index'; aqi = 21 }) }
        }
        'pollen.googleapis.com' {
            [pscustomobject]@{ dailyInfo = @([pscustomobject]@{ pollenTypeInfo = @(
                [pscustomobject]@{ displayName = 'Grass'; indexInfo = [pscustomobject]@{ value = 0 } }
                [pscustomobject]@{ displayName = 'Tree' }
            ) }) }
        }
        default { throw "Unexpected request to $($Uri.Host)." }
    }
}

Set-Alias -Name Invoke-RestMethod -Value Invoke-TestRequest -Scope Local

$keys = @{
    GOOGLE_GEO_API_KEY         = 'offline-geo'
    GOOGLE_PLACES_API_NEW_KEY  = 'offline-places'
    GOOGLE_AIR_QUALITY_API_KEY = 'offline-air'
    GOOGLE_POLLEN_API_KEY      = 'offline-pollen'
}
$previous = @{}
$requests = [System.Collections.Generic.List[object]]::new()
$temp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$copy = Join-Path $temp 'SingleFile.ps1'
try {
    [void][IO.Directory]::CreateDirectory($temp)
    foreach ($key in $keys.Keys) {
        $previous[$key] = [Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key, $keys[$key])
    }

    Push-Location -LiteralPath $temp
    try {
        foreach ($file in $files) {
            Copy-Item -LiteralPath $file.FullName -Destination $copy -Force
            $requests.Clear()
            $rows = @(& $copy -Latitude 0 -Longitude 0)
            if ($requests.Count -ne 1) { throw "Unexpected request count in $($file.Name)." }
            $request = $requests[0]
            switch ($file.Name) {
                'GetAirQuality.ps1' {
                    if ($request.Key -ne 'offline-air' -or $rows[0].AQI -ne 21) { throw 'Air quality check failed.' }
                }
                'GetPollenData.ps1' {
                    if ($request.Key -ne 'offline-pollen' -or $request.Method -ne 'Get' -or
                        $rows.Count -ne 2 -or $rows[0].IndexValue -ne 0 -or $null -ne $rows[1].IndexValue) {
                        throw 'Pollen check failed.'
                    }
                }
                default {
                    $query = $request.Body | ConvertFrom-Json
                    if ($request.Key -ne 'offline-places' -or $query.includedTypes.Count -ne 1 -or
                        $rows[0].Name -ne 'Sample' -or $rows[0].Attributions[0].provider -ne 'Example') {
                        throw "Places check failed in $($file.Name)."
                    }
                    $basic = & $copy -Latitude 0 -Longitude 0 -Basic
                    if (($basic.PSObject.Properties.Name -join ',') -ne 'Name,Type,Address,GoogleMaps,BusinessStatus,Attributions' -or
                        $requests[1].FieldMask -ne 'places.displayName,places.primaryTypeDisplayName,places.formattedAddress,places.googleMapsUri,places.businessStatus,places.attributions') {
                        throw "Basic field check failed in $($file.Name)."
                    }
                }
            }

            $requests.Clear()
            $null = & $copy -WarningAction SilentlyContinue
            if ($requests.Count -ne 2 -or $requests[0].Key -ne 'offline-geo' -or $requests[1].Host -ne $request.Host) {
                throw "Geolocation check failed in $($file.Name)."
            }
        }
    }
    finally {
        Pop-Location
    }
}
finally {
    foreach ($key in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($key, $previous[$key])
    }
    [IO.File]::Delete($copy)
    if ([IO.Directory]::Exists($temp)) { [IO.Directory]::Delete($temp) }
}

"Offline checks passed for $($files.Count) standalone scripts."
