import 'package:latlong2/latlong.dart';

import '../core/geo.dart';

/// Le zone sono insiemi di celle di questo livello (circa 900 m di lato).
const cellZoom = 15;

Set<TileId> cellsOfBox(GeoBox b) => tilesIn(b, cellZoom).toSet();

/// Celle toccate da un poligono: quelle attraversate dal confine e quelle
/// interne. Ne risulta un piccolo margine oltre il confine, utile sul campo.
Set<TileId> cellsOfRings(List<List<LatLng>> rings) {
  final out = <TileId>{};
  final crossings = <int, List<double>>{};
  for (final r in rings) {
    for (var i = 0, j = r.length - 1; i < r.length; j = i++) {
      final a = tileCoord(r[j], cellZoom), b = tileCoord(r[i], cellZoom);
      final dx = b.x - a.x, dy = b.y - a.y;
      final n = ((dx.abs() + dy.abs()) * 8).ceil();
      for (var k = 0; k <= n; k++) {
        final t = n == 0 ? 0.0 : k / n;
        out.add(
          TileId(cellZoom, (a.x + dx * t).floor(), (a.y + dy * t).floor()),
        );
      }
      final lo = a.y < b.y ? a.y : b.y, hi = a.y < b.y ? b.y : a.y;
      // Righe di celle il cui centro è attraversato da questo lato.
      for (var y = (lo - .5).ceil(); y + .5 < hi; y++) {
        (crossings[y] ??= []).add(a.x + dx * (y + .5 - a.y) / dy);
      }
    }
  }
  crossings.forEach((y, xs) {
    xs.sort();
    for (var i = 0; i + 1 < xs.length; i += 2) {
      for (var x = (xs[i] - .5).ceil(); x + .5 < xs[i + 1]; x++) {
        out.add(TileId(cellZoom, x, y));
      }
    }
  });
  return out;
}

/// Insieme di celle con le tile corrispondenti a ogni livello.
class ZoneArea {
  ZoneArea(this.cells);
  final Set<TileId> cells;
  final _parents = <int, Set<TileId>>{};

  Set<TileId> _at(int z) =>
      _parents[z] ??= {for (final c in cells) c.ancestor(cellZoom - z)};

  int count(int z) =>
      z < cellZoom ? _at(z).length : cells.length << (2 * (z - cellZoom));

  Iterable<TileId> tiles(int z) {
    if (z <= cellZoom) return z == cellZoom ? cells : _at(z);
    final n = 1 << (z - cellZoom);
    return cells.expand((c) sync* {
      for (var y = 0; y < n; y++) {
        for (var x = 0; x < n; x++) {
          yield TileId(z, c.x * n + x, c.y * n + y);
        }
      }
    });
  }

  GeoBox get bounds {
    var x0 = 1 << 30, y0 = 1 << 30, x1 = 0, y1 = 0;
    for (final c in cells) {
      if (c.x < x0) x0 = c.x;
      if (c.x > x1) x1 = c.x;
      if (c.y < y0) y0 = c.y;
      if (c.y > y1) y1 = c.y;
    }
    double lon(int x) => x / (1 << cellZoom) * 360 - 180;
    return GeoBox(
      tileLatitude(TileId(cellZoom, x0, y1 + 1)),
      lon(x0),
      tileLatitude(TileId(cellZoom, x0, y0)),
      lon(x1 + 1),
    );
  }

  bool covers(TileId t) => t.z >= cellZoom
      ? cells.contains(t.ancestor(t.z - cellZoom))
      : _at(t.z).contains(t);

  double get areaKm2 {
    if (cells.isEmpty) return 0;
    // Il lato di una cella varia pochissimo dentro la regione.
    final c = cells.first.bbox3857;
    final lat = tileLatitude(cells.first);
    final side = (c[2] - c[0]) * cosDeg(lat) / 1000;
    return cells.length * side * side;
  }

  List<int> toJson() => [
    for (final c in cells) ...[c.x, c.y],
  ];
  factory ZoneArea.fromJson(List<dynamic> j) => ZoneArea({
    for (var i = 0; i < j.length; i += 2)
      TileId(cellZoom, j[i] as int, j[i + 1] as int),
  });
}
