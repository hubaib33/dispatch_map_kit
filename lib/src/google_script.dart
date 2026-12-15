import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';

/// Loads the Google Maps JavaScript API from Dart, so the key is a parameter
/// instead of being hard-coded in web/index.html (remove any
/// `<script src="...maps.googleapis.com...">` from it).
///
/// The script reads its key once, at load, so a new key needs a page reload —
/// store the key wherever the app likes and pass it to [load] on start-up.
class GoogleMapsScript {
  GoogleMapsScript._();

  static const String _scriptId = 'google-maps-js';

  /// True once Google rejected the key (wrong key, API not enabled, referrer or
  /// billing problem). Listen to show a warning.
  static final ValueNotifier<bool> authFailed = ValueNotifier(false);

  /// The key the page was loaded with, or null before [load].
  static String? loadedKey;

  /// True once `google.maps` is on the page.
  static bool get isLoaded {
    try {
      final google = globalContext.getProperty<JSObject?>('google'.toJS);
      return google != null && google.has('maps');
    } catch (_) {
      return false;
    }
  }

  /// Adds the script with [apiKey] and waits for it (at most [timeout], so an
  /// offline start still boots). Call before `runApp`:
  ///
  /// ```dart
  /// await GoogleMapsScript.load(myKey);
  /// ```
  /// Safe to call again (hot restart re-runs main on the same page): an
  /// existing script is kept, because Google breaks if it is added twice.
  static Future<void> load(
    String apiKey, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    _installAuthHook();
    final doc = globalContext.getProperty<JSObject>('document'.toJS);

    final existing =
        doc.callMethod<JSObject?>('getElementById'.toJS, _scriptId.toJS);
    if (existing != null) {
      loadedKey = existing.callMethod<JSString?>(
              'getAttribute'.toJS, 'data-key'.toJS)?.toDart ??
          apiKey;
      await _importLibraries();
      return;
    }

    loadedKey = apiKey;
    final script = doc.callMethod<JSObject>('createElement'.toJS, 'script'.toJS)
      ..setProperty('id'.toJS, _scriptId.toJS)
      ..setProperty(
        'src'.toJS,
        ('https://maps.googleapis.com/maps/api/js'
                '?key=${Uri.encodeQueryComponent(apiKey)}&v=weekly&libraries=places')
            .toJS,
      )
      ..setProperty('async'.toJS, true.toJS);
    script.callMethod<JSAny?>('setAttribute'.toJS, 'data-key'.toJS, apiKey.toJS);

    final done = Completer<void>();
    script.setProperty('onload'.toJS, (() {
      if (!done.isCompleted) done.complete();
    }).toJS);
    script.setProperty('onerror'.toJS, (() {
      debugPrint('Google Maps script failed to load');
      if (!done.isCompleted) done.complete();
    }).toJS);
    doc
        .getProperty<JSObject>('head'.toJS)
        .callMethod<JSAny?>('appendChild'.toJS, script);

    await done.future.timeout(timeout, onTimeout: () {});
    await _importLibraries();
  }

  /// True when the page was loaded with a different key than [key] — a reload
  /// is needed for [key] to take effect.
  static bool needsReloadFor(String key) =>
      loadedKey != null && loadedKey != key;

  /// Reloads the page.
  static void reload() {
    globalContext
        .getProperty<JSObject>('location'.toJS)
        .callMethod<JSAny?>('reload'.toJS);
  }

  // Google calls window.gm_authFailure when it rejects the key.
  static void _installAuthHook() {
    globalContext.setProperty('gm_authFailure'.toJS, (() {
      authFailed.value = true;
    }).toJS);
  }

  // A script added after page load hands over google.maps before its libraries
  // are necessarily ready; importLibrary resolves once they are.
  static Future<void> _importLibraries() async {
    try {
      final google = globalContext.getProperty<JSObject?>('google'.toJS);
      final maps = google?.getProperty<JSObject?>('maps'.toJS);
      if (maps == null || !maps.has('importLibrary')) return;
      for (final lib in const ['places', 'geocoding', 'routes']) {
        final promise =
            maps.callMethod<JSPromise<JSAny?>>('importLibrary'.toJS, lib.toJS);
        await promise.toDart.timeout(const Duration(seconds: 10));
      }
    } catch (e) {
      debugPrint('Google Maps importLibrary: $e');
    }
  }
}
