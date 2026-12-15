import 'dart:js_interop';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:google_maps/google_maps_core.dart' as gjs;
import 'package:latlong2/latlong.dart';

import 'google_script.dart';
import 'models.dart';

/// Driving routes from the public OSRM server (the OSM map's router).
class OsrmRouteService {
  OsrmRouteService._();

  /// Route through [stops] in order, or null when OSRM cannot give one.
  static Future<RouteResult?> route(List<LatLng> stops) async {
    if (stops.length < 2) return null;
    final coords = stops.map((p) => '${p.longitude},${p.latitude}').join(';');
    final url = Uri.parse('https://router.project-osrm.org/route/v1/driving/'
        '$coords?overview=full&geometries=polyline');
    try {
      final res = await Dio().getUri(url);
      final routes = res.data['routes'];
      if (res.statusCode == 200 && routes is List && routes.isNotEmpty) {
        final data = routes[0];
        final legs = (data['legs'] as List?) ?? const [];
        final encoded = (data['geometry'] as String?) ?? '';
        return RouteResult(
          legMeters: [for (final l in legs) ((l['distance']) ?? 0).toDouble()],
          legSeconds: [for (final l in legs) ((l['duration']) ?? 0).toDouble()],
          points: encoded.isEmpty
              ? const []
              : [
                  for (final p in PolylinePoints.decodePolyline(encoded))
                    LatLng(p.latitude, p.longitude),
                ],
        );
      }
    } catch (e) {
      debugPrint('OSRM route: $e');
    }
    return null;
  }
}

/// Driving routes from the Google Directions service (JS API, so no CORS
/// problem). Needs [GoogleMapsScript.load] and the Directions API enabled.
class GoogleDirections {
  GoogleDirections._();

  /// Directions allows at most 25 waypoints between origin and destination.
  static const int maxWaypoints = 25;

  /// Called with the reason when Google cannot route and [planRoute] falls back
  /// to OSRM (API not enabled, key not allowed, no route). Show it as a toast.
  static void Function(String message)? onError;

  /// Route through [stops] (first = origin, last = destination, the rest are
  /// stopovers). Null when Google cannot route it; never throws.
  static Future<RouteResult?> route(List<LatLng> stops) async {
    if (stops.length < 2) return null;
    if (!GoogleMapsScript.isLoaded) {
      onError?.call('Google Maps is not loaded.');
      return null;
    }
    if (stops.length - 2 > maxWaypoints) {
      onError?.call('Too many stops for Google Directions (max $maxWaypoints vias).');
      return null;
    }
    try {
      gjs.LatLng g(LatLng p) => gjs.LatLng(p.latitude, p.longitude);
      final result = await gjs.DirectionsService().route(gjs.DirectionsRequest(
        origin: g(stops.first),
        destination: g(stops.last),
        travelMode: gjs.TravelMode.DRIVING,
        waypoints: [
          for (final p in stops.sublist(1, stops.length - 1))
            gjs.DirectionsWaypoint(location: g(p), stopover: true),
        ].toJS,
      ));
      if (result.routes.isEmpty) {
        onError?.call('Google found no route between these stops.');
        return null;
      }
      final route = result.routes.first;
      final points = [
        for (final p in route.overviewPath)
          LatLng(p.lat.toDouble(), p.lng.toDouble()),
      ];
      if (route.legs.isEmpty || points.length < 2) return null;
      return RouteResult(
        source: MapProviderType.google,
        legMeters: [
          for (final l in route.legs) (l.distance?.value ?? 0).toDouble(),
        ],
        legSeconds: [
          for (final l in route.legs) (l.duration?.value ?? 0).toDouble(),
        ],
        points: points,
      );
    } catch (e) {
      debugPrint('Google directions: $e');
      onError?.call('Google Directions failed: $e. Enable "Directions API" '
          'for this key.');
      return null;
    }
  }
}

/// One call for either provider: Google when [provider] is google (falling back
/// to OSRM if Google cannot route it), OSRM otherwise.
Future<RouteResult?> planRoute(
  List<LatLng> stops, {
  required MapProviderType provider,
}) async {
  RouteResult? r;
  if (provider == MapProviderType.google) {
    r = await GoogleDirections.route(stops);
  }
  return r ?? await OsrmRouteService.route(stops);
}
