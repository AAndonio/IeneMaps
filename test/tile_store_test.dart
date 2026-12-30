import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:leiene_maps/core/geo.dart';
import 'package:leiene_maps/map/map_source.dart';
import 'package:leiene_maps/map/tile_store.dart';

final png = Uint8List.fromList([
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  1,
  2,
  3,
]);
const tile = TileId(15, 17750, 12278);

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('tiles'));
  tearDown(() => dir.deleteSync(recursive: true));

  TileStore store(Future<http.Response> Function(http.Request) h) =>
      TileStore(dir, client: MockClient(h), retryDelay: Duration.zero);

  test('una tile scaricata resta leggibile senza rete', () async {
    await store((_) async => http.Response.bytes(png, 200))
        .get(MapSource.ctr, tile);
    final offline = store((_) async => throw const SocketException('giù'));
    expect(await offline.get(MapSource.ctr, tile), png);
  });

  test('riprova dopo un 503 del portale', () async {
    var n = 0;
    final s = store(
      (_) async =>
          ++n < 3 ? http.Response('503', 503) : http.Response.bytes(png, 200),
    );
    expect(await s.get(MapSource.ctr, tile), png);
    expect(n, 3);
  });

  test('un errore con codice 200 non finisce su disco', () async {
    final s = store((_) async => http.Response('{"error":{}}' * 5, 200));
    await expectLater(
      s.get(MapSource.ortho, tile),
      throwsA(isA<TileException>()),
    );
    expect(s.fileFor(MapSource.ortho, tile).existsSync(), isFalse);
  });

  test('404 non viene ritentato', () async {
    var n = 0;
    final s = store((_) async {
      n++;
      return http.Response('', 404);
    });
    await expectLater(
      s.get(MapSource.ctr, tile),
      throwsA(isA<TileException>().having((e) => e.missing, 'missing', true)),
    );
    expect(n, 1);
  });

  test(
    'richieste uguali unite, concorrenza limitata, annullate non inviate',
    () async {
      var active = 0, peak = 0, n = 0;
      final s = store((_) async {
        n++;
        active++;
        if (active > peak) peak = active;
        await Future<void>.delayed(const Duration(milliseconds: 5));
        active--;
        return http.Response.bytes(png, 200);
      });
      await Future.wait([
        for (var i = 0; i < 20; i++) s.get(MapSource.ctr, TileId(15, i, 0)),
        s.get(MapSource.ctr, const TileId(15, 0, 0)),
      ]);
      expect(n, 20);
      expect(peak, 6);
      await expectLater(
        s.get(MapSource.ctr, const TileId(15, 99, 0), cancelled: () => true),
        throwsA(isA<TileCancelled>()),
      );
      expect(n, 20);
    },
  );

  test('URL: riga prima della colonna per la CTR, ritaglio per ortofoto', () {
    expect(MapSource.ctr.url(tile).path, endsWith('/tile/15/12278/17750'));
    final b = MapSource.ortho.url(tile).queryParameters['bbox']!.split(',');
    expect(b, hasLength(4));
    expect(double.parse(b[2]) - double.parse(b[0]), closeTo(1222.99, .01));
  });
}
