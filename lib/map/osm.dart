import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../core/geo.dart';
import '../core/slope.dart';
import '../core/tiff.dart';
import 'map_source.dart';
import 'tile_store.dart';

enum TrailSource {
  ctr('Solo CTR'),
  osm('Solo OpenStreetMap'),
  combined('CTR + OpenStreetMap');

  const TrailSource(this.label);
  final String label;
}

/// Indice in memoria, un flusso gzip indipendente per cella.
class OsmArchive {
  OsmArchive(this.bytes) {
    final n = ByteData.sublistView(bytes).getUint32(0, Endian.little);
    _base = 4 + n;
    final header = jsonDecode(
      utf8.decode(Uint8List.sublistView(bytes, 4, _base)),
    );
    _cells = header['cells'] as Map<String, dynamic>;
    timestamp = header['timestamp'] as String;
  }
  final Uint8List bytes;
  late final int _base;
  late final Map<String, dynamic> _cells;
  late final String timestamp;
  static Future<OsmArchive> load() async => OsmArchive(
    Uint8List.sublistView(await rootBundle.load('assets/osm.bin')),
  );
  Uint8List? cell(TileId id) {
    final range = _cells[id.toString()] as List?;
    if (range == null) return null;
    final start = _base + (range[0] as int);
    // Copia solo la cella, non l'intero buffer, verso l'isolate.
    return bytes.sublist(start, start + (range[1] as int));
  }
}

typedef OsmWay = ({
  int id,
  String kind,
  String access,
  String surface,
  List<LatLng> points,
  List<GradeSection> sections,
});
typedef OsmMark = ({LatLng pos, String kind, String access});
typedef OsmCell = ({
  List<OsmWay> ways,
  List<OsmMark> marks,
  List<List<LatLng>> warnings,
});
const OsmCell emptyOsm = (ways: [], marks: [], warnings: []);

typedef _XY = ({double x, double y});
typedef _Edge = ({_XY a, _XY b, double length});

/// Griglia metrica locale. Un incrocio o la sola vicinanza dei vertici
/// non bastano a nascondere un tratto. Funziona anche a verso invertito.
class TrailMatcher {
  TrailMatcher(List<List<LatLng>> lines) {
    for (final line in lines) {
      for (var i = 1; i < line.length; i++) {
        final a = _project(line[i - 1]), b = _project(line[i]);
        final length = _length(a, b);
        if (length < .1) continue;
        final e = (a: a, b: b, length: length);
        for (
          var x = _bucket(math.min(a.x, b.x) - 5);
          x <= _bucket(math.max(a.x, b.x) + 5);
          x++
        ) {
          for (
            var y = _bucket(math.min(a.y, b.y) - 5);
            y <= _bucket(math.max(a.y, b.y) + 5);
            y++
          ) {
            (_grid[(x, y)] ??= []).add(e);
          }
        }
      }
    }
  }
  final _grid = <(int, int), List<_Edge>>{};
  static int _bucket(double m) => (m / 40).floor();
  static _XY _project(LatLng p) =>
      (x: p.longitude * 84000, y: p.latitude * 111200);
  static double _length(_XY a, _XY b) =>
      math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
  bool _covered(_XY a, _XY b, double t) {
    final dx = b.x - a.x, dy = b.y - a.y;
    final x = a.x + t * dx, y = a.y + t * dy;
    final edges = _grid[(_bucket(x), _bucket(y))];
    if (edges == null) return false;
    final length = _length(a, b);
    for (final e in edges) {
      final ux = e.b.x - e.a.x, uy = e.b.y - e.a.y;
      if ((ux * dx + uy * dy).abs() < .94 * length * e.length) continue;
      final f = (((x - e.a.x) * ux + (y - e.a.y) * uy) / (e.length * e.length))
          .clamp(0.0, 1.0);
      final ex = x - e.a.x - f * ux, ey = y - e.a.y - f * uy;
      if (ex * ex + ey * ey <= 25) return true;
    }
    return false;
  }

  /// Suddivide solo per il confronto e conserva le diramazioni.
  List<List<LatLng>> additions(List<LatLng> points) {
    if (_grid.isEmpty) return [points];
    final sampled = densify(points, 15);
    final result = <List<LatLng>>[];
    List<LatLng>? run;
    for (var i = 1; i < sampled.length; i++) {
      final a = _project(sampled[i - 1]), b = _project(sampled[i]);
      if (_covered(a, b, .15) && _covered(a, b, .5) && _covered(a, b, .85)) {
        run = null;
      } else {
        if (run == null) {
          run = [sampled[i - 1]];
          result.add(run);
        }
        run.add(sampled[i]);
      }
    }
    return result;
  }
}

typedef OsmInput = ({
  Uint8List bytes,
  List<List<LatLng>> ctr,
  Map<TileId, Uint8List> heights,
  bool slope,
});

/// Una quota mancante al confine di una zona non deve rendere grigio
/// tutto il percorso. Raggruppa le coppie consecutive con copertura uguale.
List<GradeSection> osmGrades(List<TrackPoint> points) {
  final sections = <GradeSection>[];
  bool covered(int i) => points[i - 1].ele != null && points[i].ele != null;
  var start = 1;
  while (start < points.length) {
    var end = start + 1;
    while (end < points.length && covered(end) == covered(start)) {
      end++;
    }
    sections.addAll(gradeSections(points.sublist(start - 1, end)));
    start = end;
  }
  return sections;
}

OsmCell decodeOsm(OsmInput input) {
  final data = jsonDecode(utf8.decode(gzip.decode(input.bytes))) as List;
  final matcher = TrailMatcher(input.ctr);
  final grids = <TileId, HeightGrid>{};
  for (final entry in input.heights.entries) {
    try {
      grids[entry.key] = decodeHeightTiff(entry.value);
    } on FormatException {
      continue;
    }
  }
  double? height(LatLng p) {
    final t = tileAt(p, elevationZoom);
    final grid = grids[t];
    if (grid == null) return null;
    final c = tileCoord(p, elevationZoom);
    return grid.at(
      (c.x - t.x) * grid.width - .5,
      (c.y - t.y) * grid.height - .5,
    );
  }

  final ways = <OsmWay>[], warnings = <List<LatLng>>[];
  for (final row in data[0] as List) {
    final flat = row[4] as List;
    final points = [
      for (var i = 0; i < flat.length; i += 2)
        LatLng(flat[i] / 1e6, flat[i + 1] / 1e6),
    ];
    if (row[2] != '') warnings.add(points);
    for (final part in matcher.additions(points)) {
      final sections = input.slope
          ? osmGrades([
              for (final p in densify(part, 20)) TrackPoint(p, ele: height(p)),
            ])
          : <GradeSection>[];
      ways.add((
        id: row[0] as int,
        kind: row[1] as String,
        access: row[2] as String,
        surface: row[3] as String,
        points: part,
        sections: sections,
      ));
    }
  }
  return (
    ways: ways,
    warnings: warnings,
    marks: [
      for (final r in data[1] as List)
        (
          pos: LatLng(r[0] / 1e6, r[1] / 1e6),
          kind: r[2] as String,
          access: r[3] as String,
        ),
    ],
  );
}

Future<OsmCell> loadOsm(
  OsmArchive archive,
  TileId cell,
  TileStore store,
  List<List<LatLng>> ctr,
  bool slope,
) async {
  final bytes = archive.cell(cell);
  if (bytes == null) return emptyOsm;
  final heights = <TileId, Uint8List>{};
  if (slope) {
    for (final child in cell.children) {
      final b = await store.readLocal(MapSource.elevation, child);
      if (b != null) heights[child] = b;
    }
  }
  return compute(decodeOsm, (
    bytes: bytes,
    ctr: ctr,
    heights: heights,
    slope: slope,
  ));
}

String surfaceName(String tag) => switch (tag) {
  'asphalt' => 'Asfalto',
  'paved' => 'Pavimentato',
  'unpaved' => 'Non asfaltato',
  'gravel' => 'Ghiaia',
  'fine_gravel' => 'Ghiaia fine',
  'ground' => 'Terra',
  'dirt' => 'Sterrato',
  'grass' => 'Erba',
  'rock' => 'Roccia',
  'sand' => 'Sabbia',
  'mud' => 'Fango',
  'compacted' => 'Compatto',
  'concrete' => 'Cemento',
  'paving_stones' => 'Masselli',
  'stone' => 'Pietra',
  'earth' => 'Terra',
  _ => tag,
};
