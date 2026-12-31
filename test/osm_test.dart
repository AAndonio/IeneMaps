import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:leiene_maps/core/geo.dart';
import 'package:leiene_maps/map/osm.dart';
import 'package:leiene_maps/map/trails.dart';
import 'package:leiene_maps/map/tile_store.dart';

void main() {
  const a = LatLng(40.93, 14.70), b = LatLng(40.93, 14.701);
  final cell = tileAt(a, 13);
  final matcher = TrailMatcher([
    [a, b],
  ]);
  test('confronto in entrambe le direzioni, incluse piccole differenze', () {
    expect(matcher.additions([a, b]), isEmpty);
    expect(matcher.additions([b, a]), isEmpty);
    expect(
      matcher.additions(const [
        LatLng(40.93002, 14.7),
        LatLng(40.93002, 14.701),
      ]),
      isEmpty,
    );
  });
  test('conserva i paralleli distanti, gli incroci e la parte nuova', () {
    const c = LatLng(40.931, 14.701);
    expect(matcher.additions([a, b, c]).single.first, b);
    expect(matcher.additions([a, b, c]).single.last, c);
    expect(
      matcher.additions(const [LatLng(40.9301, 14.7), LatLng(40.9301, 14.701)]),
      hasLength(1),
    );
    expect(
      matcher.additions(const [
        LatLng(40.9299, 14.7005),
        LatLng(40.9301, 14.7005),
      ]),
      hasLength(1),
    );
  });
  final bytes = Uint8List.fromList(
    gzip.encode(
      utf8.encode(
        jsonEncode([
          [
            [
              42,
              'track',
              'motor_vehicle=no',
              'gravel',
              [40930000, 14700000, 40930000, 14701000],
            ],
          ],
          [
            [40930000, 14700000, 'gate', 'access=private'],
          ],
        ]),
      ),
    ),
  );
  test('gli avvisi restano anche se il tracciato coincide con la CTR', () {
    final cell = decodeOsm((
      bytes: bytes,
      ctr: [
        [a, b],
      ],
      heights: {},
      slope: false,
    ));
    expect(cell.ways, isEmpty);
    expect(cell.warnings.single, [a, b]);
    expect(cell.marks.single.kind, 'gate');
  });
  test('fondo e pendenze con e senza TIFF in locale', () {
    final missing = decodeOsm((
      bytes: bytes,
      ctr: [],
      heights: {},
      slope: true,
    ));
    expect(missing.ways.single.sections.single.grade, isNull);
    expect(surfaceName(missing.ways.single.surface), 'Ghiaia');
    final grid = File('test/fixtures/dtm.tif').readAsBytesSync();
    final ready = decodeOsm((
      bytes: bytes,
      ctr: [],
      heights: {for (final c in cell.children) c: grid},
      slope: true,
    ));
    expect(ready.ways.single.sections.first.grade, isNotNull);
  });
  test('archivio regionale reale leggibile senza rete', () async {
    final archive = OsmArchive(File('assets/osm.bin').readAsBytesSync());
    expect(archive.cell(const TileId(13, 0, 0)), isNull);
    final local = await loadOsm(
      archive,
      cell,
      TileStore(Directory('/inesistente')),
      [],
      false,
    );
    expect(local.ways, isNotEmpty);
    expect(local.ways.every((w) => w.points.length >= 2), isTrue);
  });
  test('un buco nel DTM lascia colorata la parte con quote', () {
    final sections = osmGrades(const [
      TrackPoint(a, ele: 10),
      TrackPoint(b, ele: 20),
      TrackPoint(LatLng(40.93, 14.702)),
    ]);
    expect(sections.first.grade, isNotNull);
    expect(sections.last.grade, isNull);
    expect(sections.last.points.first, b);
  });
  final root = Platform.environment['IENE_TEST_TILES'];
  if (root != null) {
    test('confronto su celle CTR locali senza richieste al portale', () async {
      final archive = OsmArchive(File('assets/osm.bin').readAsBytesSync());
      final files = Directory('$root/strade_quota/13')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'));
      var n = 0;
      double before = 0, after = 0;
      for (final f in files) {
        final id = TileId(
          13,
          int.parse(f.parent.uri.pathSegments.reversed.elementAt(1)),
          int.parse(f.uri.pathSegments.last.split('.').first),
        );
        final data = archive.cell(id);
        if (data == null) continue;
        final ctr = parseTrails([f.readAsStringSync()], id);
        double length(List<List<LatLng>> lines) =>
            decodeOsm((bytes: data, ctr: lines, heights: {}, slope: false)).ways
                .fold<double>(0, (sum, w) => sum + lengthM(w.points));
        before += length([]);
        after += length([for (final l in ctr) l.points]);
        n++;
      }
      expect(after, greaterThan(0));
      expect(after, lessThan(before));
      // ignore: avoid_print
      print('$n celle, OSM ${before.round()} m, aggiunte ${after.round()} m');
    });
  }
}
