import 'package:dispatch_map_kit/dispatch_map_kit.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

// Paste a Google Maps key here to try the Google side.
const googleKey = 'PASTE_YOUR_KEY';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await GoogleMapsScript.load(googleKey);
  runApp(const MaterialApp(home: Demo()));
}

class Demo extends StatefulWidget {
  const Demo({super.key});
  @override
  State<Demo> createState() => _DemoState();
}

class _DemoState extends State<Demo> {
  final _map = TaxiMapController();
  var _provider = MapProviderType.osm;
  var _route = <LatLng>[];
  final _search = TextEditingController();
  var _suggestions = <PlaceSuggestion>[];

  static const _a = LatLng(51.5074, -0.1278); // London
  static const _b = LatLng(51.4700, -0.4543); // Heathrow

  @override
  void initState() {
    super.initState();
    GooglePlaces.onError = (m) => ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(m)));
    _plan();
  }

  Future<void> _plan() async {
    final r = await planRoute([_a, _b], provider: _provider);
    if (!mounted || r == null) return;
    setState(() => _route = r.points);
    _map.fit(r.points);
  }

  Future<void> _find(String text) async {
    final s = await GooglePlaces.autocomplete(text);
    if (mounted) setState(() => _suggestions = s);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('dispatch_map_kit'),
        actions: [
          Switch(
            value: _provider == MapProviderType.google,
            onChanged: (g) {
              setState(() => _provider =
                  g ? MapProviderType.google : MapProviderType.osm);
              _plan();
            },
          ),
        ],
      ),
      body: Row(children: [
        SizedBox(
          width: 320,
          child: Column(children: [
            TextField(controller: _search, onChanged: _find),
            for (final s in _suggestions)
              ListTile(
                title: Text(s.description),
                onTap: () async {
                  final d = await GooglePlaces.details(s.placeId);
                  if (d != null) _map.move(LatLng(d.lat, d.lng), 15);
                },
              ),
          ]),
        ),
        Expanded(
          child: TaxiMap(
            provider: _provider,
            controller: _map,
            route: _route,
            markers: const [
              TaxiMapMarker(id: 'a', point: _a, title: 'A'),
              TaxiMapMarker(id: 'b', point: _b, title: 'B', googleHue: 120),
            ],
            onReady: () => _map.fit(_route.isEmpty ? [_a, _b] : _route),
          ),
        ),
      ]),
    );
  }
}
