import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:google_maps/google_maps_geocoding.dart' as gjs;
import 'package:google_maps/google_maps_places.dart' as gjs;

import 'google_script.dart';
import 'models.dart';

/// Address search through Google Places (JS API — no CORS problem).
///
/// Needs [GoogleMapsScript.load] and, in Google Cloud, **Places API (New)**
/// (or the classic Places API on an old project) plus the **Geocoding API**.
class GooglePlaces {
  GooglePlaces._();

  /// Limits suggestions to one country (ISO 3166-1 alpha-2, e.g. 'gb'). Null
  /// searches the whole world.
  static String? country;

  /// Called with a readable message when Google refuses a search (API not
  /// enabled, key not allowed here, script missing). Throttled to once per
  /// 10 s because a search fires on every keystroke. Show it as a toast.
  static void Function(String message)? onError;

  /// Suggestions for [input]. Empty for under 2 characters or no match; never
  /// throws.
  static Future<List<PlaceSuggestion>> autocomplete(String input) async {
    final text = input.trim();
    if (text.length < 2) return const [];
    if (!GoogleMapsScript.isLoaded) {
      _report('Google Maps script is not loaded. Check the map key and internet.');
      return const [];
    }

    // Google no longer gives the classic AutocompleteService to projects made
    // after March 2025, so the new API goes first; whichever works is kept so a
    // search costs one call, not two.
    final first = _classicWorks ? _classic : _new;
    final second = _classicWorks ? _new : _classic;
    Object? firstError;
    try {
      return await first(text);
    } catch (e) {
      if (_zero(e)) return const [];
      firstError = e;
    }
    try {
      final r = await second(text);
      _classicWorks = !_classicWorks;
      return r;
    } catch (e) {
      if (_zero(e)) return const [];
      debugPrint('GooglePlaces autocomplete failed: $firstError | $e');
      _report('Google address search failed.\n${_short(firstError)}\n${_short(e)}\n'
          'Enable "Places API (New)" for this key and allow this site.');
      return const [];
    }
  }

  /// Coordinates and postcode of a picked suggestion (one Geocoding call).
  /// Null when Google cannot find it.
  static Future<PlaceDetail?> details(String placeId) async {
    if (!GoogleMapsScript.isLoaded) return null;
    try {
      final response =
          await gjs.Geocoder().geocode(gjs.GeocoderRequest(placeId: placeId));
      if (response.results.isEmpty) return null;
      final r = response.results.first;
      var postcode = '';
      for (final c in r.addressComponents) {
        if (c.types.contains('postal_code')) {
          postcode = c.longName;
          break;
        }
      }
      return PlaceDetail(
        address: r.formattedAddress,
        postcode: postcode,
        lat: r.geometry.location.lat.toDouble(),
        lng: r.geometry.location.lng.toDouble(),
      );
    } catch (e) {
      debugPrint('GooglePlaces details: $e');
      return null;
    }
  }

  static bool _classicWorks = false;

  static Future<List<PlaceSuggestion>> _classic(String text) async {
    final request = gjs.AutocompletionRequest(input: text);
    if (country != null) {
      request.componentRestrictions =
          gjs.ComponentRestrictions(country: country!.toJS);
    }
    final response =
        await gjs.AutocompleteService().getPlacePredictions(request);
    return [
      for (final p in response.predictions)
        PlaceSuggestion(
            description: p.description, placeId: p.placeId, types: p.types),
    ];
  }

  static Future<List<PlaceSuggestion>> _new(String text) async {
    final request = gjs.AutocompleteRequest(
      input: text,
      includedRegionCodes: country == null ? null : [country!.toJS].toJS,
    );
    final promise =
        gjs.AutocompleteSuggestion.fetchAutocompleteSuggestions(request)
            as JSPromise<JSObject>;
    final response = await promise.toDart;
    final suggestions = response
        .getProperty<JSArray<gjs.AutocompleteSuggestion>>('suggestions'.toJS)
        .toDart;
    return [
      for (final s in suggestions)
        if (s.placePrediction != null)
          PlaceSuggestion(
            description: s.placePrediction!.text.text,
            placeId: s.placePrediction!.placeId,
            types: s.placePrediction!.types,
          ),
    ];
  }

  // ZERO_RESULTS rejects the promise too: it means "nothing found", not failure.
  static bool _zero(Object e) => e.toString().contains('ZERO_RESULTS');

  static String _short(Object? e) {
    final t = e.toString().replaceAll(RegExp(r'\s+'), ' ');
    return t.length > 140 ? '${t.substring(0, 140)}...' : t;
  }

  static DateTime? _lastReport;

  static void _report(String message) {
    final now = DateTime.now();
    if (_lastReport != null &&
        now.difference(_lastReport!) < const Duration(seconds: 10)) {
      return;
    }
    _lastReport = now;
    final cb = onError;
    if (cb != null) {
      cb(message);
    } else {
      debugPrint(message);
    }
  }
}
