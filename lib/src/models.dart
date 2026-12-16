import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

/// Which map [TaxiMap] draws.
enum MapProviderType { osm, google }

/// One pin on the map. Plain data: the same list is drawn by either provider.
class TaxiMapMarker {
  const TaxiMapMarker({
    required this.id,
    required this.point,
    this.title,
    this.googleHue,
    this.osmChild,
    this.width = 30,
    this.height = 30,
    this.zIndex = 1,
    this.iconKey,
  });

  /// Unique within the list; it is the marker's identity on the Google map.
  final String id;
  final LatLng point;

  /// Google only: text of the pin's info window (a Google pin cannot hold a
  /// widget, so this is how it says what it is).
  final String? title;

  /// Google only: pin colour, a `BitmapDescriptor.hue*` value (0–360).
  final double? googleHue;

  /// OSM only: the widget drawn at [point] (any widget — a lettered pin, a car).
  /// A plain red pin when null.
  final Widget? osmChild;

  /// OSM only: size of the box [osmChild] is drawn in.
  final double width;
  final double height;

  /// Google only: higher draws on top.
  final int zIndex;

  /// Google only: when set (and [osmChild] is), the Google pin is drawn from
  /// [osmChild] — the same picture as on the OSM map — instead of a coloured
  /// default pin. The picture is made once per key and reused, so the key must
  /// identify how the widget looks: two markers with the same key share one
  /// image. Example: 'pickup', 'via_V2', 'driver_POB_AB12'.
  final String? iconKey;
}

/// A zone overlay (polygon).
class TaxiMapZone {
  const TaxiMapZone({
    required this.points,
    this.label = '',
    this.fillColor,
    this.borderColor,
    this.borderWidth = 3,
  });

  final List<LatLng> points;
  final String label;
  final Color? fillColor;
  final Color? borderColor;
  final double borderWidth;
}

/// One driving route through a chain of stops.
class RouteResult {
  const RouteResult({
    required this.legMeters,
    required this.legSeconds,
    required this.points,
    this.source = MapProviderType.osm,
  });

  /// Which router produced this: Google, or OSRM (also when Google was asked
  /// but failed and OSRM took over).
  final MapProviderType source;

  /// Distance / time of each leg, in the order of the stops given — leg i runs
  /// stop i -> stop i+1.
  final List<double> legMeters;
  final List<double> legSeconds;

  /// The line to draw (may be empty if the provider returned no geometry).
  final List<LatLng> points;

  double get totalMeters => legMeters.fold(0, (a, b) => a + b);
  double get totalSeconds => legSeconds.fold(0, (a, b) => a + b);
}

/// One address suggestion from Google Places. Carries no coordinates: fetch
/// them with `GooglePlaces.details` once the user picks it.
class PlaceSuggestion {
  const PlaceSuggestion({
    required this.description,
    required this.placeId,
    this.types = const [],
  });

  final String description;
  final String placeId;
  final List<String> types;

  bool get isAirport => types.contains('airport');
}

/// Where a picked [PlaceSuggestion] is.
class PlaceDetail {
  const PlaceDetail({
    required this.address,
    required this.postcode,
    required this.lat,
    required this.lng,
  });

  final String address;
  final String postcode;
  final double lat;
  final double lng;
}
