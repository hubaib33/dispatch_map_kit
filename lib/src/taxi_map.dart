import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart' as fm;
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';

import 'camera.dart';
import 'models.dart';
import 'widget_bitmap.dart';

/// A map that is OpenStreetMap or Google Maps depending on [provider], drawn
/// from the same plain parameters either way.
///
/// ```dart
/// TaxiMap(
///   provider: useGoogle ? MapProviderType.google : MapProviderType.osm,
///   controller: _mapController,
///   markers: markers,
///   route: routePoints,
///   zones: zones,
///   onReady: () => _mapController.fit(allPoints),
/// )
/// ```
/// Switching [provider] with `setState` swaps the map; nothing else changes.
///
/// Google needs its script on the page first: `await GoogleMapsScript.load(key)`
/// before `runApp` (see GoogleMapsScript).
class TaxiMap extends StatefulWidget {
  const TaxiMap({
    super.key,
    required this.provider,
    this.controller,
    this.markers = const [],
    this.route = const [],
    this.zones = const [],
    this.initialCenter = const LatLng(51.5072, -0.1276),
    this.initialZoom = 13,
    this.routeColor = Colors.blue,
    this.routeWidth = 4,
    this.onReady,
    this.osmUserAgent = 'dispatch_map_kit',
  });

  final MapProviderType provider;

  /// Camera control. Optional; without it the map is not remotely steerable.
  final TaxiMapController? controller;

  final List<TaxiMapMarker> markers;

  /// The route line; drawn when it has at least two points.
  final List<LatLng> route;
  final List<TaxiMapZone> zones;

  /// Where the camera starts. A non-empty [route] starts at its first point.
  final LatLng initialCenter;
  final double initialZoom;

  final Color routeColor;
  final double routeWidth;

  /// Called once each time a map (either provider) is ready for camera calls.
  /// Use it to fit the journey, which cannot be framed before this.
  final VoidCallback? onReady;

  /// Sent to the OSM tile server with every tile request.
  final String osmUserAgent;

  @override
  State<TaxiMap> createState() => _TaxiMapState();
}

class _TaxiMapState extends State<TaxiMap> {
  final fm.MapController _osm = fm.MapController();
  gm.GoogleMapController? _google;

  /// Google icons already drawn from marker widgets, by iconKey, and the keys
  /// being drawn right now.
  final Map<String, gm.BitmapDescriptor> _icons = {};
  final Set<String> _drawing = {};

  LatLng get _start =>
      widget.route.isNotEmpty ? widget.route.first : widget.initialCenter;

  @override
  void didUpdateWidget(covariant TaxiMap old) {
    super.didUpdateWidget(old);
    if (old.provider != widget.provider) {
      // The other provider's map is about to be mounted; this one's handle is
      // dead the moment its widget leaves the tree.
      _releaseGoogle();
      if (old.provider == MapProviderType.osm) {
        widget.controller?.detachOsm(_osm);
      }
    }
  }

  void _releaseGoogle() {
    final g = _google;
    if (g != null) widget.controller?.detachGoogle(g);
    _google = null;
  }

  @override
  void dispose() {
    _releaseGoogle();
    if (widget.provider == MapProviderType.osm) {
      widget.controller?.detachOsm(_osm);
    }
    _osm.dispose();
    super.dispose();
  }

  void _ready() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onReady?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      child: widget.provider == MapProviderType.google
          ? _googleMap()
          : _osmMap(),
    );
  }

  // ── OSM ───────────────────────────────────────────────────────────────────

  Widget _osmMap() {
    return fm.FlutterMap(
      key: const ValueKey('osm'),
      mapController: _osm,
      options: fm.MapOptions(
        initialCenter: _start,
        initialZoom: widget.initialZoom,
        interactionOptions: const fm.InteractionOptions(
          flags: fm.InteractiveFlag.all,
          enableMultiFingerGestureRace: true,
        ),
        onMapReady: () {
          widget.controller?.attachOsm(_osm);
          _ready();
        },
      ),
      children: [
        fm.TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: widget.osmUserAgent,
          errorTileCallback: (tile, error, _) =>
              debugPrint('TILE FAILED ${tile.coordinates}: $error'),
        ),
        if (widget.route.length > 1)
          fm.PolylineLayer(polylines: [
            fm.Polyline(
              points: widget.route,
              color: widget.routeColor,
              strokeWidth: widget.routeWidth,
            ),
          ]),
        fm.PolygonLayer(polygons: [
          for (final z in widget.zones)
            fm.Polygon(
              points: z.points,
              label: z.label.isEmpty ? null : z.label,
              color: z.fillColor ?? Colors.blue.withValues(alpha: 0.2),
              borderColor: z.borderColor ?? Colors.blue,
              borderStrokeWidth: z.borderWidth,
            ),
        ]),
        fm.MarkerLayer(markers: [
          for (final m in widget.markers)
            fm.Marker(
              point: m.point,
              width: m.width,
              height: m.height,
              child: m.osmChild ??
                  const Icon(Icons.location_on, color: Colors.red, size: 30),
            ),
        ]),
      ],
    );
  }

  // ── Google ────────────────────────────────────────────────────────────────

  /// The icon for [m] on Google: its widget as a picture once that is ready,
  /// and the coloured pin until then (or when it has no iconKey / widget).
  gm.BitmapDescriptor _iconFor(TaxiMapMarker m) {
    final key = m.iconKey;
    if (key != null && m.osmChild != null) {
      final ready = _icons[key];
      if (ready != null) return ready;
      if (_drawing.add(key)) _draw(key, m);
    }
    return gm.BitmapDescriptor.defaultMarkerWithHue(
        m.googleHue ?? gm.BitmapDescriptor.hueRed);
  }

  Future<void> _draw(String key, TaxiMapMarker m) async {
    final icon = await widgetToMarkerIcon(
      m.osmChild!,
      size: Size(m.width, m.height),
      pixelRatio: 2,
    );
    if (icon != null) _icons[key] = icon;
    _drawing.remove(key);
    if (icon != null && mounted) setState(() {});
  }

  Widget _googleMap() {
    return gm.GoogleMap(
      key: const ValueKey('google'),
      initialCameraPosition: gm.CameraPosition(
        target: gm.LatLng(_start.latitude, _start.longitude),
        zoom: widget.initialZoom,
      ),
      onMapCreated: (g) {
        _google = g;
        widget.controller?.attachGoogle(g);
        _ready();
      },
      markers: {
        for (final m in widget.markers)
          gm.Marker(
            markerId: gm.MarkerId(m.id),
            position: gm.LatLng(m.point.latitude, m.point.longitude),
            icon: _iconFor(m),
            // flutter_map centres the marker's box on the point; match it when
            // the icon is the widget's picture.
            anchor: m.iconKey != null && _icons.containsKey(m.iconKey)
                ? const Offset(0.5, 0.5)
                : const Offset(0.5, 1.0),
            infoWindow: gm.InfoWindow(title: m.title),
            zIndexInt: m.zIndex,
          ),
      },
      polylines: widget.route.length < 2
          ? const {}
          : {
              gm.Polyline(
                polylineId: const gm.PolylineId('route'),
                points: [
                  for (final p in widget.route)
                    gm.LatLng(p.latitude, p.longitude),
                ],
                color: widget.routeColor,
                width: widget.routeWidth.round(),
              ),
            },
      polygons: {
        for (var i = 0; i < widget.zones.length; i++)
          gm.Polygon(
            polygonId: gm.PolygonId('zone_$i'),
            points: [
              for (final p in widget.zones[i].points)
                gm.LatLng(p.latitude, p.longitude),
            ],
            fillColor: widget.zones[i].fillColor ??
                Colors.blue.withValues(alpha: 0.2),
            strokeColor: widget.zones[i].borderColor ?? Colors.blue,
            strokeWidth: widget.zones[i].borderWidth.round().clamp(1, 10),
          ),
      },
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      myLocationButtonEnabled: false,
      compassEnabled: false,
    );
  }
}
