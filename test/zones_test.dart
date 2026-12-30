import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:leiene_maps/core/geo.dart';
import 'package:leiene_maps/map/comuni.dart';
import 'package:leiene_maps/map/map_source.dart';
import 'package:leiene_maps/map/tile_store.dart';
import 'package:leiene_maps/zones/area.dart';
import 'package:leiene_maps/zones/zone.dart';
import 'package:leiene_maps/zones/zone_draft.dart';
import 'package:leiene_maps/zones/zone_manager.dart';

final png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3, //
]);

final tif = Uint8List.fromList([0x49, 0x49, 42, 0, 1, 2, 3, 4, 5, 6, 7]);

http.Response reply(http.Request r) => r.url.path.endsWith('/query')
    ? http.Response('{"features":[]}', 200)
    : r.url.queryParameters['format'] == 'tiff'
    ? http.Response.bytes(tif, 200)
    : http.Response.bytes(png, 200);

Zone zoneAt(double lat, double lon, {String id = 'a'}) {
  final box = GeoBox(lat, lon, lat + .001, lon + .001);
  return Zone(
    id: id,
    name: id,
    area: ZoneArea(cellsOfBox(box)),
    box: box,
    ortho: OrthoDetail.normal,
    created: DateTime(2026),
  );
}

Future<void> until(ZoneManager m, bool Function() ok) async {
  for (var i = 0; i < 500 && !ok(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(ok(), isTrue, reason: '${m.zones.map((z) => z.status)}');
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('zones'));
  tearDown(() => dir.deleteSync(recursive: true));

  (TileStore, ZoneManager) make(
    FutureOr<http.Response> Function(http.Request) h,
  ) {
    final s = TileStore(
      Directory('${dir.path}/tiles'),
      client: MockClient((r) async => h(r)),
      retryDelay: Duration.zero,
    );
    final m = ZoneManager(
      s,
      File('${dir.path}/zones.json'),
      backoff: const Duration(milliseconds: 5),
    );
    addTearDown(m.dispose);
    return (s, m);
  }

  test(
    'scarica tutto e resta disponibile dopo il riavvio senza rete',
    () async {
      final (_, m) = make(reply);
      final z = zoneAt(40.66, 15.10);
      m.add(z);
      await until(m, () => z.status == ZoneStatus.complete);
      expect(z.done, z.total);
      expect(z.bytes, greaterThan(0));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      final (store, again) = make((_) => throw const SocketException('giù'));
      await again.load();
      final r = again.zones.single;
      expect(r.status, ZoneStatus.complete);
      expect(r.area.cells, z.area.cells);
      for (final s in Zone.levels(r.ortho).keys) {
        for (final t in r.tiles(s)) {
          expect(await store.readLocal(s, t), isNotNull, reason: '$s $t');
        }
      }
    },
  );

  test('una zona della versione precedente riceve i dati nuovi', () async {
    final (_, m) = make(reply);
    final z = zoneAt(40.66, 15.10);
    m.add(z);
    await until(m, () => z.status == ZoneStatus.complete);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    // Come l'avrebbe lasciata la versione senza le quote.
    final f = File('${dir.path}/zones.json');
    final j = jsonDecode(f.readAsStringSync()) as List<dynamic>;
    (j.single as Map<String, dynamic>)['done'] =
        z.total - z.tiles(MapSource.elevation).length;
    f.writeAsStringSync(jsonEncode(j));
    Directory('${dir.path}/tiles/quote').deleteSync(recursive: true);

    final asked = <String>[];
    final (store, again) = make((r) {
      asked.add(r.url.toString());
      return reply(r);
    });
    await again.load();
    final r = again.zones.single;
    await until(again, () => r.status == ZoneStatus.complete);
    expect(asked, hasLength(z.tiles(MapSource.elevation).length));
    for (final t in r.tiles(MapSource.elevation)) {
      expect(await store.readLocal(MapSource.elevation, t), isNotNull);
    }
  });

  test('senza rete aspetta, poi riprende da sola', () async {
    var online = false;
    final (_, m) = make(
      (r) => online ? reply(r) : throw const SocketException('giù'),
    );
    final z = zoneAt(40.66, 15.10);
    m.add(z);
    await until(m, () => z.status == ZoneStatus.waiting);
    online = true;
    await until(m, () => z.status == ZoneStatus.complete);
    expect(z.missing, 0);
  });

  test('un riquadro sempre in errore non blocca la zona', () async {
    String? bad;
    final (_, m) = make((r) {
      if (r.url.path.contains('/tile/17/')) bad ??= r.url.path;
      return r.url.path == bad ? http.Response('', 500) : reply(r);
    });
    final z = zoneAt(40.66, 15.10);
    m.add(z);
    await until(m, () => z.status == ZoneStatus.incomplete);
    expect(z.missing, 1);
    bad = 'risolto';
    m.resume(z);
    await until(m, () => z.status == ZoneStatus.complete);
    expect(z.missing, 0);
  });

  test('pausa e ripresa: ciò che c\'è già non si riscarica', () async {
    var n = 0;
    final (_, m) = make((r) async {
      n++;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return reply(r);
    });
    final z = zoneAt(40.66, 15.10);
    m.add(z);
    await until(m, () => z.done > 10);
    m.pause(z);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final stopped = n;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(n, stopped);
    expect(z.status, ZoneStatus.paused);
    m.resume(z);
    await until(m, () => z.status == ZoneStatus.complete);
    expect(n, z.total);
  });

  test('eliminare una zona non rovina quella vicina', () async {
    final (store, m) = make(reply);
    final a = zoneAt(40.66, 15.10), b = zoneAt(40.66, 15.12, id: 'b');
    m
      ..add(a)
      ..add(b);
    await until(m, () => b.status == ZoneStatus.complete);
    // Una tile vista fuori dalle zone.
    const extra = TileId(17, 1, 1);
    await store.get(MapSource.ctr, extra);
    await m.delete(a);
    for (final s in Zone.levels(b.ortho).keys) {
      for (final t in b.tiles(s)) {
        expect(await store.readLocal(s, t), isNotNull, reason: '$s $t');
      }
    }
    final only = a
        .tiles(MapSource.ctr)
        .firstWhere((t) => !b.covers(MapSource.ctr, t));
    expect(await store.readLocal(MapSource.ctr, only), isNull);
    expect((await m.usage()).cache, png.length);
    await m.clearCache();
    expect((await m.usage()).cache, 0);
    expect((await m.usage()).total, greaterThan(0));
  });

  test('comuni: celle complete, confinanti e nome della zona', () {
    final all = parseComuni(File('assets/comuni.json').readAsStringSync());
    int ix(String n) => all.indexWhere((c) => c.name == n);
    final campagna = all[ix('Campagna')];
    expect(campagna.contains(const LatLng(40.6655, 15.1065)), isTrue);
    expect(
      campagna.neighbours.map((i) => all[i].name),
      containsAll(['Eboli', 'Acerno', 'Contursi Terme', 'Oliveto Citra']),
    );

    final cells = cellsOfRings(campagna.rings);
    // Ogni punto interno deve stare in una cella della zona.
    final b = campagna.box;
    for (var i = 1; i < 40; i++) {
      for (var j = 1; j < 40; j++) {
        final p = LatLng(
          b.south + (b.north - b.south) * i / 40,
          b.west + (b.east - b.west) * j / 40,
        );
        if (campagna.contains(p)) {
          expect(cells, contains(tileAt(p, cellZoom)));
        }
      }
    }
    // Superficie reale 136 km², più il margine lungo il confine.
    expect(ZoneArea(cells).areaKm2, inInclusiveRange(136, 200));

    final d = ZoneDraft(all, const [])..mode = DraftMode.comuni;
    expect(d.area, isNull);
    d.toggle(ix('Campagna'));
    expect(d.name, 'Campagna');
    final alone = d.area!.cells.length;
    d.addNeighbours();
    expect(d.selected, hasLength(campagna.neighbours.length + 1));
    expect(d.area!.cells.length, greaterThan(alone));
    expect(d.name, startsWith('Campagna e altri'));
    final z = d.build(DateTime(2026));
    final copy = Zone.fromJson(
      jsonDecode(jsonEncode(z.toJson())) as Map<String, dynamic>,
    );
    expect(copy.area.cells, z.area.cells);
    expect(copy.total, z.total);
  });

  test('conteggio, elenco e copertura delle tile coincidono', () {
    final z = zoneAt(40.66, 15.10);
    var n = 0;
    for (final s in Zone.levels(z.ortho).keys) {
      final list = z.tiles(s).toList();
      expect(list.toSet(), hasLength(list.length));
      expect(list.every((t) => z.covers(s, t)), isTrue);
      n += list.length;
    }
    expect(n, z.total);
    final b = z.area.bounds;
    expect(b.south, lessThanOrEqualTo(40.66));
    expect(b.north, greaterThanOrEqualTo(40.661));
  });
}
