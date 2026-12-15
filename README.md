# dispatch_map_kit

Switchable **OpenStreetMap / Google Maps** for the taxi dispatch dashboard.
Plain Flutter + `setState` — no GetX, no storage, no toast library. The app
passes parameters in; the package draws, routes and searches. Flutter **web** only.

## Install

```yaml
dependencies:
  dispatch_map_kit:
    git:
      url: https://github.com/<your-user>/dispatch_map_kit.git
      ref: main
```

Then remove any `<script src="https://maps.googleapis.com/maps/api/js?...">` from `web/index.html`.

## Use

```dart
// main.dart — key comes from wherever you keep it (backend, storage, ...)
await GoogleMapsScript.load(googleKey);
runApp(...);
```

```dart
final _map = TaxiMapController();
var _provider = MapProviderType.osm;      // switch with setState

TaxiMap(
  provider: _provider,
  controller: _map,
  markers: [TaxiMapMarker(id: 'pickup', point: p, title: 'A  Heathrow',
                          osmChild: MyLetterPin('A'), googleHue: 120)],
  route: routePoints,
  zones: [TaxiMapZone(points: zonePoints, label: 'Zone 1')],
  onReady: () => _map.fit(allPoints),
)
```

| Need | Call |
|---|---|
| Route (Google when selected, OSRM fallback) | `await planRoute(stops, provider: _provider)` → `RouteResult` (`legMeters`, `legSeconds`, `points`) |
| OSRM / Google only | `OsrmRouteService.route(stops)` / `GoogleDirections.route(stops)` |
| Address suggestions | `await GooglePlaces.autocomplete(text)` → `List<PlaceSuggestion>` |
| Coordinates of a picked suggestion | `await GooglePlaces.details(s.placeId)` → `PlaceDetail` (`lat`, `lng`, `postcode`) |
| Camera | `_map.fit(points)`, `_map.zoomBy(true)`, `_map.move(point, 15)` |
| Show search errors | `GooglePlaces.onError = (msg) => showToast(msg);` |
| Key rejected? | `GoogleMapsScript.authFailed` (a `ValueNotifier<bool>`) |
| Key changed → reload | `GoogleMapsScript.needsReloadFor(newKey)`, `GoogleMapsScript.reload()` |
| Limit search to a country | `GooglePlaces.country = 'gb';` (default: whole world) |

## Google Cloud setup

Enable for the key: **Maps JavaScript API**, **Places API (New)** (classic
Places API only on old projects), **Geocoding API**, **Directions API**, and
billing. Allow your site under HTTP referrers.

## Notes

- A Google pin cannot hold a widget: `TaxiMapMarker.osmChild` is OSM-only,
  `title` / `googleHue` are Google-only.
- Google search results have no coordinates until `details()` — one Geocoding
  call per pick, not per keystroke.
- The script reads its key once, so a different key needs a page reload.
- Google distances differ slightly from OSRM's, so fares can differ by provider.

See `example/` for a runnable demo.
