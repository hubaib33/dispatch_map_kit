/// Switchable OpenStreetMap / Google Maps for the taxi dispatch dashboard.
///
/// - [TaxiMap] — the map widget; `provider` picks OSM or Google.
/// - [TaxiMapController] — fit / zoom / move the camera.
/// - [GoogleMapsScript] — loads Google Maps with a key you pass in.
/// - [GooglePlaces] — Google address search + coordinates of a picked address.
/// - [planRoute], [OsrmRouteService], [GoogleDirections] — routing.
library;

export 'src/camera.dart';
export 'src/google_script.dart';
export 'src/models.dart';
export 'src/places.dart';
export 'src/routing.dart';
export 'src/taxi_map.dart';
export 'src/widget_bitmap.dart';
