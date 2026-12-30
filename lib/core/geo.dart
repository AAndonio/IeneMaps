import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Punto di una traccia o di un percorso.
class TrackPoint {
  const TrackPoint(this.pos, {this.ele, this.time, this.speed});
  final LatLng pos;
  final double? ele;
  final DateTime? time;

  /// Velocità in m/s.
  final double? speed;

  TrackPoint withEle(double? e) =>
      TrackPoint(pos, ele: e, time: time, speed: speed);
}

const _earthRadius = 6371008.8;
double _rad(double d) => d * math.pi / 180;

/// Distanza in metri (haversine).
double distanceM(LatLng a, LatLng b) {
  final dLat = _rad(b.latitude - a.latitude);
  final dLon = _rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(a.latitude)) *
          math.cos(_rad(b.latitude)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * _earthRadius * math.asin(math.min(1, math.sqrt(h)));
}

/// Direzione iniziale da [a] a [b], in gradi 0..360.
double bearingDeg(LatLng a, LatLng b) {
  final dLon = _rad(b.longitude - a.longitude);
  final la = _rad(a.latitude), lb = _rad(b.latitude);
  final y = math.sin(dLon) * math.cos(lb);
  final x =
      math.cos(la) * math.sin(lb) -
      math.sin(la) * math.cos(lb) * math.cos(dLon);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

double lengthM(List<LatLng> pts) {
  var d = 0.0;
  for (var i = 1; i < pts.length; i++) {
    d += distanceM(pts[i - 1], pts[i]);
  }
  return d;
}

/// Proiezione di [p] sul segmento [a]-[b]: frazione 0..1 e distanza in metri.
({double t, double dist}) projectOnSegment(LatLng p, LatLng a, LatLng b) {
  const m = _earthRadius * math.pi / 180;
  final k = math.cos(_rad(p.latitude)) * m;
  final ax = (a.longitude - p.longitude) * k,
      ay = (a.latitude - p.latitude) * m;
  final bx = (b.longitude - p.longitude) * k,
      by = (b.latitude - p.latitude) * m;
  final dx = bx - ax, dy = by - ay;
  final len2 = dx * dx + dy * dy;
  final t = len2 == 0 ? 0.0 : (-(ax * dx + ay * dy) / len2).clamp(0.0, 1.0);
  final x = ax + t * dx, y = ay + t * dy;
  return (t: t, dist: math.sqrt(x * x + y * y));
}

LatLng lerp(LatLng a, LatLng b, double t) => LatLng(
  a.latitude + (b.latitude - a.latitude) * t,
  a.longitude + (b.longitude - a.longitude) * t,
);

/// Inserisce punti intermedi così che nessun tratto superi [stepM] metri.
List<LatLng> densify(List<LatLng> pts, double stepM) {
  if (pts.length < 2) return List.of(pts);
  final out = <LatLng>[pts.first];
  for (var i = 1; i < pts.length; i++) {
    final n = math.max(1, (distanceM(pts[i - 1], pts[i]) / stepM).ceil());
    for (var j = 1; j <= n; j++) {
      out.add(j == n ? pts[i] : lerp(pts[i - 1], pts[i], j / n));
    }
  }
  return out;
}

/// Salita e discesa totali, ignorando oscillazioni sotto [threshold] metri.
({double up, double down}) climb(
  Iterable<double?> eles, {
  double threshold = 5,
}) {
  var up = 0.0, down = 0.0;
  double? ref;
  for (final e in eles) {
    if (e == null) continue;
    if (ref == null) {
      ref = e;
    } else if ((e - ref).abs() >= threshold) {
      e > ref ? up += e - ref : down += ref - e;
      ref = e;
    }
  }
  return (up: up, down: down);
}

/// Rettangolo geografico.
class GeoBox {
  const GeoBox(this.south, this.west, this.north, this.east);
  final double south, west, north, east;

  double get areaKm2 =>
      distanceM(LatLng(south, west), LatLng(north, west)) *
      distanceM(
        LatLng((south + north) / 2, west),
        LatLng((south + north) / 2, east),
      ) /
      1e6;

  List<double> toJson() => [south, west, north, east];
  factory GeoBox.fromJson(List<dynamic> j) => GeoBox(
    (j[0] as num).toDouble(),
    (j[1] as num).toDouble(),
    (j[2] as num).toDouble(),
    (j[3] as num).toDouble(),
  );
}

const mercatorMax = 20037508.342789244;

/// Indice di una tile XYZ (Web Mercator).
class TileId {
  const TileId(this.z, this.x, this.y);
  final int z, x, y;

  /// Estensione EPSG:3857: xmin, ymin, xmax, ymax.
  List<double> get bbox3857 {
    final s = 2 * mercatorMax / (1 << z);
    return [
      -mercatorMax + x * s,
      mercatorMax - (y + 1) * s,
      -mercatorMax + (x + 1) * s,
      mercatorMax - y * s,
    ];
  }

  List<TileId> get children => [
    for (final (dx, dy) in const [(0, 0), (1, 0), (0, 1), (1, 1)])
      TileId(z + 1, x * 2 + dx, y * 2 + dy),
  ];

  /// Tile che contiene questa, [up] livelli più in alto.
  TileId ancestor(int up) => TileId(z - up, x >> up, y >> up);

  @override
  bool operator ==(Object other) =>
      other is TileId && other.z == z && other.x == x && other.y == y;
  @override
  int get hashCode => Object.hash(z, x, y);
  @override
  String toString() => '$z/$x/$y';
}

/// Posizione frazionaria di [p] nella griglia di tile al livello [z].
({double x, double y}) tileCoord(LatLng p, int z) {
  final n = (1 << z).toDouble();
  final la = _rad(p.latitude);
  return (
    x: (p.longitude + 180) / 360 * n,
    y: (1 - math.log(math.tan(la) + 1 / math.cos(la)) / math.pi) / 2 * n,
  );
}

TileId tileAt(LatLng p, int z) {
  final c = tileCoord(p, z);
  return TileId(z, c.x.floor(), c.y.floor());
}

double cosDeg(double degrees) => math.cos(_rad(degrees));

/// Latitudine del bordo superiore di una tile.
double tileLatitude(TileId t) {
  final y = math.pi * (1 - 2 * t.y / (1 << t.z));
  final sinh = (math.exp(y) - math.exp(-y)) / 2;
  return math.atan(sinh) * 180 / math.pi;
}

/// Indici estremi delle tile che coprono [b] al livello [z].
({int x0, int y0, int x1, int y1}) tileRange(GeoBox b, int z) {
  final nw = tileAt(LatLng(b.north, b.west), z);
  final se = tileAt(LatLng(b.south, b.east), z);
  return (x0: nw.x, y0: nw.y, x1: se.x, y1: se.y);
}

Iterable<TileId> tilesIn(GeoBox b, int z) sync* {
  final r = tileRange(b, z);
  for (var y = r.y0; y <= r.y1; y++) {
    for (var x = r.x0; x <= r.x1; x++) {
      yield TileId(z, x, y);
    }
  }
}

int tileCount(GeoBox b, int minZ, int maxZ) {
  var n = 0;
  for (var z = minZ; z <= maxZ; z++) {
    final r = tileRange(b, z);
    n += (r.x1 - r.x0 + 1) * (r.y1 - r.y0 + 1);
  }
  return n;
}
