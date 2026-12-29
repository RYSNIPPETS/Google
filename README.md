# Google API PowerShell Utilities

These 41 standalone PowerShell scripts use Google APIs to find nearby places
or retrieve environmental conditions. Each file contains its own request,
validation and response functions. Download just the script you want and
set the API keys it needs.

## Script Categories

| Category | Scripts | Description |
| --- | ---: | --- |
| General nearby places | 12 | Finds ATMs, airports, car rentals, embassies, hospitals, laundries, lodging, pharmacies, police stations, rail stations, restaurants, and transit services. These scripts are stored in the repository root and use the `FindNearby*.ps1` naming pattern. |
| Cuisine and dining | 24 | Searches for nearby restaurants by cuisine or venue type, including American, Chinese, French, Greek, Indian, Italian, Japanese, Korean, Mediterranean, Mexican, Middle Eastern, seafood, Spanish, Thai, Turkish, and Vietnamese food, plus bars, coffee shops, fast food, pizza, steakhouses, sushi, vegan, and vegetarian options. These scripts are in [`Cuisines`](Cuisines). |
| Arts and culture | 3 | Finds nearby art galleries, museums, and theaters. These scripts are in [`Cultures`](Cultures). |
| Environmental conditions | 2 | Retrieves current air-quality information and a pollen forecast for one to five days using `GetAirQuality.ps1` and `GetPollenData.ps1`. |

## How the Scripts Work

Each script uses either coordinates you supply or an approximate location from
the Google Geolocation API. It queries one of the following services and
returns structured PowerShell objects:

- Google Places API (New) for nearby places, services, restaurants, and
  cultural venues.
- Google Air Quality API for current air-quality conditions.
- Google Pollen API for pollen levels and health recommendations.

Pass both `-Latitude` and `-Longitude` to use a specific location. Otherwise,
Geolocation estimates the location from the request's public IP address. The
scripts warn when this happens and report Google's accuracy radius when
available. A VPN, proxy, or remote host can place that estimate far from you.

## API Keys

The scripts read Google API keys from environment variables rather than from
files in the repository:

| Environment variable | Used for |
| --- | --- |
| `GOOGLE_GEO_API_KEY` | IP-based location when coordinates are omitted. |
| `GOOGLE_PLACES_API_NEW_KEY` | Nearby-place, cuisine, and culture searches. |
| `GOOGLE_AIR_QUALITY_API_KEY` | Air-quality conditions. |
| `GOOGLE_POLLEN_API_KEY` | Pollen forecasts. |

Set the required keys in the current PowerShell session before running a
script. For example:

```powershell
$env:GOOGLE_GEO_API_KEY = 'YOUR_GEOLOCATION_KEY'
$env:GOOGLE_PLACES_API_NEW_KEY = 'YOUR_PLACES_KEY'
```

Do not commit API keys or other credentials to the repository. Restrict each
key in Google Cloud to only the APIs and environments that require it.

## Usage

PowerShell 5.1 or newer is required. Run any entry-point script directly:

```powershell
./FindNearbyRestaurants.ps1
./Cuisines/FindItalianRest.ps1 -Radius 2500 -MaxResultCount 5
./FindNearbyPharmacy.ps1 -Latitude 48.8566 -Longitude 2.3522 -Basic
./GetAirQuality.ps1 -Latitude 48.8566 -Longitude 2.3522
./GetPollenData.ps1 -Days 3 -Latitude 48.8566 -Longitude 2.3522
```

Nearby-place scripts accept a radius from 1 through 50,000 meters and a result
count from 1 through 20. Set `-RankPreference Distance` to put the closest matches
first, or `-RankPreference Popularity` to put popular places first. Dining and
culture searches default to popularity. Other nearby-place searches default
to distance.

Pass `-Basic` for the Nearby Search Pro field set, which includes name, type,
address, Google Maps link, business status, and provider attributions. The
default detailed output uses Nearby Search Enterprise. The detailed rail
search uses Enterprise + Atmosphere because it requests restroom availability.
Automatic IP-based location also makes a separate Geolocation request.
[Google Maps Platform pricing](https://developers.google.com/maps/billing-and-pricing/pricing)

The pollen script accepts 1 through 5 forecast days. Each row includes
`InSeason` when Google supplies it. A missing pollen index is returned as
`$null`, while a reported index of zero is preserved.

Use PowerShell pipelines to filter results:

```powershell
./FindNearbyRestaurants.ps1 | Where-Object Rating -ge 4.5
```

## Offline checks

From the repository root, run `./Tests/TestStandalone.ps1`. It copies each
snippet into an isolated directory and checks its output using simulated
API responses. The checks require no API keys or network connection.

## Display and storage

When displaying results in an application, include the Google Maps attribution
specified by Google. Places rows include an `Attributions` array with any
provider credits Google returns. Display those credits where required. Check
the applicable Google Maps Platform terms before exporting, caching, or storing
API results.

- [Places API policies and attributions](https://developers.google.com/maps/documentation/places/web-service/policies)
- [Air Quality API policies and attributions](https://developers.google.com/maps/documentation/air-quality/policies)
- [Pollen API policies and attributions](https://developers.google.com/maps/documentation/pollen/policies)

This is an independent project and is not affiliated with or endorsed by
Google.
