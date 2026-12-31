import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:leiene_maps/core/geo.dart';
import 'package:leiene_maps/map/map_source.dart';
import 'package:leiene_maps/map/store_tile_provider.dart';
import 'package:leiene_maps/map/tile_store.dart';

/// PNG diviso in quattro quadranti colorati.
Future<Uint8List> quadrants(List<int> argb) async {
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  for (var i = 0; i < 4; i++) {
    c.drawRect(
      ui.Rect.fromLTWH((i % 2) * 128, (i ~/ 2) * 128, 128, 128),
      ui.Paint()..color = ui.Color(argb[i]),
    );
  }
  final img = await rec.endRecording().toImage(256, 256);
  final d = await img.toByteData(format: ui.ImageByteFormat.png);
  return d!.buffer.asUint8List();
}

Future<int> centre(ui.Image i) async {
  final d = (await i.toByteData())!;
  return d.getUint32((128 * 256 + 128) * 4); // RGBA
}

class PendingStore extends TileStore {
  PendingStore() : super(Directory('/inesistente'));
  final read = Completer<Uint8List?>();
  @override
  Future<Uint8List?> readLocal(MapSource s, TileId t) => read.future;
}

void main() {
  testWidgets('annullamento durante la lettura evita la decodifica', (
    tester,
  ) async {
    final store = PendingStore();
    final cancel = Completer<void>();
    final provider = StoreTileImage(
      store,
      MapSource.ctr,
      const TileId(15, 100, 200),
      cancel.future,
    );
    var decodes = 0;
    provider.loadImage(provider, (buffer, {getTargetSize}) {
      decodes++;
      throw StateError('decodifica non richiesta');
    });
    cancel.complete();
    await tester.pump();
    store.read.complete(Uint8List(20));
    await tester.pump();
    expect(decodes, 0);
  });

  testWidgets('CTR in cache con opacità doppia e colori invariati', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final store = PendingStore();
      store.read.complete(await quadrants(List.filled(4, 0x4000FF00)));
      final provider = StoreTileImage(
        store,
        MapSource.ctr,
        const TileId(15, 101, 200),
        Completer<void>().future,
      );
      final result = Completer<ImageInfo>();
      final stream = provider.resolve(ImageConfiguration.empty);
      final listener = ImageStreamListener((info, _) => result.complete(info));
      stream.addListener(listener);
      final info = await result.future.timeout(const Duration(seconds: 5));
      stream.removeListener(listener);
      expect(await centre(info.image), 0x00800080);
      info.dispose();
    });
  });

  testWidgets('offline si ingrandisce il livello superiore, nel punto giusto', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final dir = Directory.systemTemp.createTempSync('img');
      addTearDown(() => dir.deleteSync(recursive: true));
      final png = await quadrants([
        0xFFFF0000,
        0xFF00FF00,
        0xFF0000FF,
        0xFFFFFF00,
      ]);
      const parent = TileId(17, 100, 200);
      await TileStore(
        dir,
        client: MockClient((_) async => http.Response.bytes(png, 200)),
      ).get(MapSource.ortho, parent);

      final store = TileStore(
        dir,
        client: MockClient(
          (_) async => throw const SocketException('Failed host lookup: x'),
        ),
      );
      const colors = [0xFF0000FF, 0x00FF00FF, 0x0000FFFF, 0xFFFF00FF];
      for (final (i, child) in parent.children.indexed) {
        final got = Completer<ui.Image>();
        StoreTileImage(store, MapSource.ortho, child, Completer<void>().future)
            .resolve(ImageConfiguration.empty)
            .addListener(
              ImageStreamListener((info, _) => got.complete(info.image)),
            );
        final img = await got.future.timeout(const Duration(seconds: 5));
        expect(await centre(img), colors[i], reason: 'quadrante $i');
      }
    });
  });
}
