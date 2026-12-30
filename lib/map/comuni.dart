import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../core/geo.dart';

/// Un comune con il suo confine (semplificato) e i comuni confinanti.
class Comune {
  Comune(this.name, this.code, this.neighbours, this.rings);
  final String name;

  /// Codice ISTAT.
  final int code;

  /// Indici nell'elenco dei comuni.
  final List<int> neighbours;
  final List<List<LatLng>> rings;

  late final GeoBox box = () {
    var s = 90.0, w = 180.0, n = -90.0, e = -180.0;
    for (final p in rings.expand((r) => r)) {
      if (p.latitude < s) s = p.latitude;
      if (p.latitude > n) n = p.latitude;
      if (p.longitude < w) w = p.longitude;
      if (p.longitude > e) e = p.longitude;
    }
    return GeoBox(s, w, n, e);
  }();

  bool contains(LatLng p) {
    if (p.latitude < box.south ||
        p.latitude > box.north ||
        p.longitude < box.west ||
        p.longitude > box.east) {
      return false;
    }
    var inside = false;
    for (final r in rings) {
      for (var i = 0, j = r.length - 1; i < r.length; j = i++) {
        final a = r[i], b = r[j];
        if ((a.latitude > p.latitude) != (b.latitude > p.latitude) &&
            p.longitude <
                (b.longitude - a.longitude) *
                        (p.latitude - a.latitude) /
                        (b.latitude - a.latitude) +
                    a.longitude) {
          inside = !inside;
        }
      }
    }
    return inside;
  }
}

Future<List<Comune>> loadComuni(AssetBundle bundle) async =>
    parseComuni(await bundle.loadString('assets/comuni.json'));

List<Comune> parseComuni(String json) => [
  for (final c in (jsonDecode(json) as List<dynamic>).cast<List<dynamic>>())
    Comune(c[0] as String, c[1] as int, (c[2] as List<dynamic>).cast<int>(), [
      for (final r in c[3] as List<dynamic>) _ring((r as List<dynamic>).cast()),
    ]),
];

/// I vertici sono differenze successive, in decimillesimi di grado.
List<LatLng> _ring(List<int> d) {
  var la = 0, lo = 0;
  return [
    for (var i = 0; i < d.length; i += 2)
      LatLng((la += d[i]) / 1e4, (lo += d[i + 1]) / 1e4),
  ];
}
