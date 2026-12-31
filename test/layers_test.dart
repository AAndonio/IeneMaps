import 'dart:convert';
import 'dart:io';

import 'package:flutter_map/flutter_map.dart';
import 'package:leiene_maps/map/nearby.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:leiene_maps/core/geo.dart';
import 'package:leiene_maps/map/map_source.dart';
import 'package:leiene_maps/map/names.dart';
import 'package:leiene_maps/map/tile_store.dart';
import 'package:leiene_maps/map/trails.dart';

Map<String, Object> feature(int id, String tipo, List<List<double>> path) => {
  'attributes': {'objectid': id, 'tipo': tipo},
  'geometry': {
    'paths': [path],
  },
};

void main() {
  const p = LatLng(40.93, 14.70);
  final cell = tileAt(p, 13);

  test(
    'sentiero visibile anche se la cella di partenza esce dallo schermo',
    () {
      final east = TileId(cell.z, cell.x + 1, cell.y);
      final edge = (cell.x + 1) * 360 / (1 << cell.z) - 180;
      final body = jsonEncode({
        'features': [
          feature(42, '22130600', [
            [edge - .001, 40.93],
            [edge + .001, 40.93],
          ]),
        ],
      });
      final a = parseTrails([body], cell);
      final b = parseTrails([body], east);
      expect(b.single.kind, TrailKind.path);
      expect(b.single.points, a.single.points);
      expect(b.single.sections, isNotEmpty);
      expect(uniqueTrails([...a, ...b]), hasLength(1));
      expect(uniqueTrails(b), hasLength(1));
    },
  );

  test('trascinamento: selezione identica, meno scansioni regionali', () {
    final names = parsePlaceNames(File('assets/names.json').readAsStringSync());
    var scans = 0, candidates = 0;
    final nearby = Nearby<PlaceName>((n) {
      scans++;
      return n.pos;
    });
    for (var i = 0; i < 100; i++) {
      final lon = 14.7 + i * .0004;
      final b = LatLngBounds(LatLng(40.9, lon), LatLng(40.95, lon + .04));
      final local = nearby.candidates(names, b);
      candidates += local.length;
      expect(
        local.where((n) => b.contains(n.pos)),
        names.where((n) => b.contains(n.pos)),
      );
    }
    expect(scans + candidates, lessThan(names.length * 10));
    printOnFailure(
      'Visite: ${scans + candidates} invece di ${names.length * 100}',
    );
    expect(nearby.candidates([], LatLngBounds(p, p)), isEmpty);
  });

  test('i segmenti consecutivi si uniscono, ai bivi no', () {
    const a = LatLng(0, 0), b = LatLng(0, 1), c = LatLng(0, 2);
    expect(
      stitch([
        [b, a],
        [b, c],
      ], (p) => p).single,
      anyOf(equals([a, b, c]), equals([c, b, a])),
    );
    expect(
      stitch([
        [a, b],
        [b, c],
        [b, const LatLng(1, 1)],
      ], (p) => p),
      hasLength(3),
    );
    // Un anello chiuso non deve bloccare l'unione.
    expect(
      stitch([
        [a, b],
        [b, c],
        [c, a],
      ], (p) => p),
      hasLength(1),
    );
  });

  test('tipi distinti, niente doppioni, solo tracciati della cella', () {
    final body = jsonEncode({
      'features': [
        feature(1, 'ASSE2000', [
          [14.70, 40.93],
          [14.701, 40.93],
        ]),
        feature(1, 'ASSE2000', [
          [14.70, 40.93],
          [14.701, 40.93],
        ]),
        feature(2, '22130600', [
          [14.70, 40.931],
          [14.701, 40.931],
        ]),
        feature(3, '22150000', [
          [15.2, 40.93],
          [15.3, 40.93],
        ]),
        feature(5, 'ASSE1010', [
          [14.70, 40.932],
          [14.701, 40.932],
        ]),
        feature(4, '22120500', [
          [14.70, 40.93],
          [14.701, 40.93],
        ]),
      ],
    });
    expect(parseTrails([body], cell).map((l) => l.kind), [
      TrailKind.paved,
      TrailKind.dirtRoad,
      TrailKind.path,
    ]);
  });

  test('cella con troppi elementi: si leggono le quattro sottocelle', () async {
    final dir = Directory.systemTemp.createTempSync('trails');
    addTearDown(() => dir.deleteSync(recursive: true));
    var n = 0;
    final store = TileStore(
      dir,
      client: MockClient((r) async {
        n++;
        return http.Response(
          jsonEncode({
            'features': [
              feature(n, '22130600', [
                [14.70 + n * 1e-4, 40.93],
                [14.70 + n * 1e-4, 40.9301],
              ]),
            ],
            if (n == 1) 'exceededTransferLimit': true,
          }),
          200,
        );
      }),
    );
    expect(await loadTrails(store, cell), hasLength(4));
    expect(n, 5);
    // La seconda volta tutto arriva dal disco.
    expect(await loadTrails(store, cell), hasLength(4));
    expect(n, 5);
  });

  test('rilievo: PNG trasparente con ombreggiatura', () {
    final q = MapSource.relief.url(tileAt(p, 11)).queryParameters;
    expect(q['format'], 'png32');
    final rule = jsonDecode(q['renderingRule']!) as Map<String, dynamic>;
    expect(rule['rasterFunction'], 'Hillshade');
    expect((rule['rasterFunctionArguments'] as Map)['ZFactor'], 3);
  });

  test('un errore ArcGIS non viene salvato come tracciato', () {
    expect(
      MapSource.trails.accepts(utf8.encode('{"error":{"code":500}}')),
      isFalse,
    );
    expect(MapSource.trails.accepts(utf8.encode('{"features":[]}')), isTrue);
  });

  test('i toponimi inclusi sono completi e dentro la regione', () {
    final names = parsePlaceNames(File('assets/names.json').readAsStringSync());
    int count(PlaceKind k) => names.where((n) => n.kind == k).length;
    expect(count(PlaceKind.capital) + count(PlaceKind.town), 550);
    expect(count(PlaceKind.hamlet), greaterThan(1500));
    expect(names.first.kind, PlaceKind.capital);
    for (final n in names) {
      expect(n.pos.latitude, inInclusiveRange(campania.south, campania.north));
      expect(n.pos.longitude, inInclusiveRange(campania.west, campania.east));
    }
    final s = names.firstWhere((n) => n.name == 'Summonte');
    expect(distanceM(s.pos, const LatLng(40.949, 14.746)), lessThan(1500));
  });
}
