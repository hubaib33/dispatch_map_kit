import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as fm;
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';

/// Moves the camera of whichever [TaxiMap] is on screen, OSM or Google.
///
/// Create one, pass it to `TaxiMap(controller: ...)` and call it from anywhere
/// (a button, a callback). Calls made while no map is mounted do nothing and
/// return false.
///
/// A create-booking form pushed over the dashboard keeps the dashboard's map
/// mounted underneath, so several maps can be attached at once; camera calls go
/// to the newest.
class TaxiMapController {
  final List<fm.MapController> _osm = [];
  final List<gm.GoogleMapController> _google = [];

  /// Whether an OSM or a Google map is the one being driven.
  bool _googleActive = false;

  /// Called (after the frame) when the map on top is removed and an older one
  /// is on top again. That older map missed every fit while it was covered, so
  /// re-frame it here, e.g. `controller.onUncovered = () => _map.fit(points)`.
  VoidCallback? onUncovered;

  void _uncovered() {
    WidgetsBinding.instance.addPostFrameCallback((_) => onUncovered?.call());
  }

  // ── used by TaxiMap ───────────────────────────────────────────────────────

  void attachOsm(fm.MapController c) {
    _osm.remove(c);
    _osm.add(c);
    _googleActive = false;
  }

  void detachOsm(fm.MapController c) {
    final wasTop = _osm.isNotEmpty && identical(_osm.last, c);
    _osm.remove(c);
    if (wasTop && _osm.isNotEmpty) _uncovered();
  }

  void attachGoogle(gm.GoogleMapController c) {
    _google.remove(c);
    _google.add(c);
    _googleActive = true;
  }

  void detachGoogle(gm.GoogleMapController c) {
    final wasTop = _google.isNotEmpty && identical(_google.last, c);
    _google.remove(c);
    if (wasTop && _google.isNotEmpty) _uncovered();
  }

  /// The map on top, for reading the zoom or centre. Null for a Google map.
  fm.MapController? get osm => _osm.isEmpty ? null : _osm.last;

  // ── public camera API ─────────────────────────────────────────────────────

  /// Frames [points]. One point centres on it at [singlePointZoom]; several fit
  /// into view with [padding]. [zoomBoost] is added to the zoom (the dashboard
  /// uses it to zoom in a little further on large screens).
  bool fit(
    List<LatLng> points, {
    double singlePointZoom = 15,
    double zoomBoost = 0,
    double padding = 50,
  }) {
    if (points.isEmpty) return false;
    return _googleActive
        ? _fitGoogle(points, singlePointZoom, zoomBoost, padding)
        : _fitOsm(points, singlePointZoom, zoomBoost, padding);
  }

  /// One zoom level in or out.
  void zoomBy(bool zoomIn) {
    if (_googleActive) {
      final g = _google.isEmpty ? null : _google.last;
      g
          ?.animateCamera(zoomIn
              ? gm.CameraUpdate.zoomIn()
              : gm.CameraUpdate.zoomOut())
          .catchError((_) {});
      return;
    }
    final m = osm;
    if (m == null) return;
    try {
      final next = m.camera.zoom + (zoomIn ? 1 : -1);
      if (next >= 3.0 && next <= 18.0) m.move(m.camera.center, next);
    } catch (_) {}
  }

  /// Centre on [point] at [zoom].
  void move(LatLng point, double zoom) {
    if (_googleActive) {
      final g = _google.isEmpty ? null : _google.last;
      g
          ?.animateCamera(gm.CameraUpdate.newLatLngZoom(
              gm.LatLng(point.latitude, point.longitude), zoom))
          .catchError((_) {});
      return;
    }
    try {
      osm?.move(point, zoom);
    } catch (_) {}
  }

  // ── internals ─────────────────────────────────────────────────────────────

  bool _fitOsm(List<LatLng> points, double single, double boost, double pad) {
    final m = osm;
    if (m == null) return false;
    try {
      if (points.length == 1) {
        m.move(points.first, single + boost);
      } else {
        m.fitCamera(fm.CameraFit.coordinates(
          coordinates: points,
          padding: EdgeInsets.all(pad),
          // Two addresses on one street would otherwise fit at street level,
          // which reads as a broken map rather than a short journey.
          maxZoom: 15 + boost,
        ));
      }
      return true;
    } catch (_) {
      // flutter_map throws until the map is ready; TaxiMap.onReady replays it.
      return false;
    }
  }

  bool _fitGoogle(
      List<LatLng> points, double single, double boost, double pad) {
    final g = _google.isEmpty ? null : _google.last;
    if (g == null) return false;
    try {
      var minLat = points.first.latitude, maxLat = minLat;
      var minLng = points.first.longitude, maxLng = minLng;
      for (final p in points) {
        if (p.latitude < minLat) minLat = p.latitude;
        if (p.latitude > maxLat) maxLat = p.latitude;
        if (p.longitude < minLng) minLng = p.longitude;
        if (p.longitude > maxLng) maxLng = p.longitude;
      }
      // Google's bounds fit has no max zoom, so tiny spans are handled here.
      final tiny = (maxLat - minLat) < 0.002 && (maxLng - minLng) < 0.002;
      if (points.length == 1 || tiny) {
        g
            .animateCamera(gm.CameraUpdate.newLatLngZoom(
              gm.LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2),
              (points.length == 1 ? single : 15) + boost,
            ))
            .catchError((_) {});
      } else {
        g
            .animateCamera(gm.CameraUpdate.newLatLngBounds(
              gm.LatLngBounds(
                southwest: gm.LatLng(minLat, minLng),
                northeast: gm.LatLng(maxLat, maxLng),
              ),
              pad,
            ))
            .catchError((_) {});
      }
      return true;
    } catch (_) {
      return false;
    }
  }
}
