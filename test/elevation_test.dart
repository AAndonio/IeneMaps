import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:leiene_maps/core/tiff.dart';
import 'package:leiene_maps/map/names.dart';
import 'package:leiene_maps/map/poi.dart';
import 'package:leiene_maps/ui/point_panel.dart';

void main() {
  final bytes = File('test/fixtures/dtm.tif').readAsBytesSync();

  test('le quote del portale si leggono come con un lettore indipendente', () {
    // Valori ottenuti con Pillow dallo stesso file.
    final g = decodeHeightTiff(bytes);
    int v(int x, int y) => g.values[y * g.width + x];
    expect((g.width, g.height), (256, 256));
    expect([v(0, 0), v(255, 0), v(0, 255), v(255, 255)], [194, 164, 329, 131]);
    expect([v(127, 128), v(128, 127), v(200, 37)], [430, 433, 229]);
    expect(g.values.fold<int>(0, (a, b) => a + b), 19553011);
    expect(g.at(200, 37), 229);
  });

  test('un file rovinato dà un errore gestibile', () {
    for (final n in [8, 200, 700, 5000, bytes.length - 5000]) {
      expect(
        () => decodeHeightTiff(Uint8List.sublistView(bytes, 0, n)),
        throwsFormatException,
        reason: '$n byte',
      );
    }
  });

  test('interpolazione, bordi e mare', () {
    final g = HeightGrid(2, 2, Int16List.fromList([100, 200, 300, 400]));
    expect(g.at(.5, .5), 250);
    expect(g.at(-3, -3), 100);
    expect(g.at(9, 9), 400);
    // Sulla costa contano solo i valori a terra.
    final coast = HeightGrid(2, 1, Int16List.fromList([0, 40]));
    expect(coast.at(.9, 0), 40);
    expect(coast.at(.1, 0), isNull);
  });

  test('coordinate, distanze, direzioni e località', () {
    expect(
      formatCoordinates(const LatLng(40.6655, 15.1)),
      '40.665500, 15.100000',
    );
    expect(formatDistance(842), '840 m');
    expect(formatDistance(1234), '1,2 km');
    expect(formatDistance(23456), '23 km');
    expect(
      [compass(0), compass(359), compass(91), compass(-90)],
      [
        'nord', 'nord', 'est', 'ovest', //
      ],
    );
    const names = [
      PlaceName('A', LatLng(40, 15), PlaceKind.town),
      PlaceName('B', LatLng(40.1, 15), PlaceKind.hamlet),
    ];
    expect(describePlace(const LatLng(40.001, 15), names), 'A');
    expect(describePlace(const LatLng(40.08, 15), names), '2,2 km da B');
    expect(describePlace(const LatLng(42, 15), names), isNull);
  });

  test('i punti inclusi nell\'app sono completi e dentro la regione', () {
    final pois = parsePois(File('assets/poi.json').readAsStringSync());
    int n(PoiKind k) => pois.where((p) => p.kind == k).length;
    expect(n(PoiKind.spring), 2153);
    expect(n(PoiKind.fountain), 2540);
    expect(n(PoiKind.hospital), 119);
    for (final p in pois) {
      expect(p.pos.latitude, inInclusiveRange(39.9, 41.6));
      expect(p.pos.longitude, inInclusiveRange(13.6, 15.9));
    }
  });
}
