import 'dart:async';
import 'dart:ui';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:leiene_maps/map/zoom_updates.dart';

void main() {
  testWidgets('zoom raggruppato per sorgente, fine gesto e pan immediati', (
    tester,
  ) async {
    final events = StreamController<TileUpdateEvent>.broadcast(sync: true);
    final a = <double>[], b = <double>[];
    final first = events.stream
        .transform(zoomUpdates)
        .listen((e) => a.add(e.zoom));
    final second = events.stream
        .transform(zoomUpdates)
        .listen((e) => b.add(e.zoom));
    MapCamera cam(double zoom) => MapCamera(
      crs: const Epsg3857(),
      center: const LatLng(41, 14),
      zoom: zoom,
      rotation: 0,
      nonRotatedSize: const Size(400, 800),
    );
    void move(double from, double to) => events.add(
      TileUpdateEvent(
        mapEvent: MapEventMove(
          source: MapEventSource.onMultiFinger,
          oldCamera: cam(from),
          camera: cam(to),
        ),
      ),
    );
    for (var i = 0; i < 9; i++) {
      move(14 + i / 10, 14 + (i + 1) / 10);
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(a, [14.9]);
    expect(b, a);
    move(14.9, 15);
    events.add(
      TileUpdateEvent(
        mapEvent: MapEventMoveEnd(
          source: MapEventSource.multiFingerEnd,
          camera: cam(15),
        ),
      ),
    );
    expect(a, [14.9, 15]);
    move(15, 15);
    expect(a.length, 3);
    move(15, 16);
    unawaited(first.cancel());
    await tester.pump(const Duration(milliseconds: 100));
    expect(a.length, 3);
    expect(b.last, 16);
    unawaited(second.cancel());
    unawaited(events.close());
    await tester.pump();
  });
}
