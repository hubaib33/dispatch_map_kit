import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;

/// Draws any widget off-screen and returns it as PNG bytes.
///
/// This is how a Google marker can look like a flutter_map one: Google pins
/// cannot hold a widget, but they can take an image, and a widget can be made
/// into an image.
///
/// [settle] is how long it keeps re-drawing before it takes the picture, so
/// widgets that load something asynchronously (an `SvgPicture.asset`, an
/// `Image.asset`) are fully there. Null when the image could not be made.
Future<Uint8List?> widgetToPng(
  Widget widget, {
  required Size size,
  double pixelRatio = 2,
  Duration settle = const Duration(milliseconds: 400),
}) async {
  try {
    final boundary = RenderRepaintBoundary();
    final view = ui.PlatformDispatcher.instance.views.first;
    final renderView = RenderView(
      view: view,
      child: RenderPositionedBox(alignment: Alignment.center, child: boundary),
      configuration: ViewConfiguration(
        logicalConstraints: BoxConstraints.tight(size),
        devicePixelRatio: 1,
      ),
    );
    final pipeline = PipelineOwner()..rootNode = renderView;
    renderView.prepareInitialFrame();
    final buildOwner = BuildOwner(focusManager: FocusManager());

    final element = RenderObjectToWidgetAdapter<RenderBox>(
      container: boundary,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(size: size),
          child: Theme(
            data: ThemeData(),
            child: DefaultTextStyle(
              style: const TextStyle(color: Colors.black, fontSize: 14),
              child: SizedBox.fromSize(size: size, child: widget),
            ),
          ),
        ),
      ),
    ).attachToRenderTree(buildOwner);

    void pump() {
      buildOwner.buildScope(element);
      buildOwner.finalizeTree();
      pipeline.flushLayout();
      pipeline.flushCompositingBits();
      pipeline.flushPaint();
    }

    final deadline = DateTime.now().add(settle);
    do {
      pump();
      await Future<void>.delayed(const Duration(milliseconds: 60));
    } while (DateTime.now().isBefore(deadline));
    pump();

    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    // Tear the throw-away tree down so nothing keeps running.
    buildOwner.finalizeTree();
    return data?.buffer.asUint8List();
  } catch (e) {
    debugPrint('widgetToPng failed: $e');
    return null;
  }
}

/// A Google marker icon drawn from [widget]. Null when it could not be drawn
/// (the caller then keeps a plain coloured pin).
Future<gm.BitmapDescriptor?> widgetToMarkerIcon(
  Widget widget, {
  required Size size,
  double pixelRatio = 2,
}) async {
  final png = await widgetToPng(widget, size: size, pixelRatio: pixelRatio);
  if (png == null) return null;
  return gm.BitmapDescriptor.bytes(png, width: size.width, height: size.height);
}
