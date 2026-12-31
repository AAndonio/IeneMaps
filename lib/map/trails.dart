import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/geo.dart';
import '../core/slope.dart';
import 'map_source.dart';
import 'osm.dart';
import 'tile_store.dart';

/// Tipi di tracciato, ciascuno con colore e tratto propri: si distinguono
/// anche senza vedere bene i colori.
enum TrailKind {
  paved('Strada asfaltata', Color(0xFFFFEB3B), .8, casing: Color(0xFF424242)),
  dirtRoad('Strada non asfaltata', Color(0xFFFF6D00), 1.0),
  muleTrack('Mulattiera, tratturo', Color(0xFFB71C1C), .9),
  path('Sentiero', Color(0xFFD500F9), .8);

  const TrailKind(
    this.label,
    this.color,
    this.widthFactor, {
    this.casing = const Color(0xD9FFFFFF),
  });
  final String label;
  final Color color;
  final double widthFactor;

  /// Colore del bordo.
  final Color casing;

  /// Lunghezze di tratto e spazio, in multipli dello spessore.
  List<double>? get dashes => switch (this) {
    TrailKind.paved || TrailKind.dirtRoad => null,
    TrailKind.muleTrack => const [5, 2.2],
    TrailKind.path => const [1.8, 1.8],
  };

  static TrailKind? fromCode(String code) {
    if (code.startsWith('ASSE1')) return TrailKind.paved;
    if (code.startsWith('ASSE2')) return TrailKind.dirtRoad;
    if (code.startsWith('2215')) return TrailKind.muleTrack;
    if (code.startsWith('221306')) return TrailKind.path;
    return null;
  }
}

/// Un tracciato con i suoi tratti per pendenza (vuoti per le strade asfaltate).
typedef TrailLine = ({
  (Object, int)? sharedId,
  TrailKind kind,
  List<LatLng> points,
  List<GradeSection> sections,
});

/// Colori della difficoltà; grigio chiaro se la quota non è nota.
Color gradeColor(Grade? g) => switch (g) {
  Grade.easy => const Color(0xFF2E9E3F),
  Grade.medium => const Color(0xFFFFEB3B),
  Grade.hard => const Color(0xFFE53935),
  Grade.extreme => const Color(0xFF000000),
  null => const Color(0xFFB0BEC5),
};

/// Livello delle celle in cui sono divisi i tracciati.
const trailCellZoom = 13;

/// Dati grezzi di una cella, dal disco o dalla rete.
///
/// Il portale restituisce al massimo 2000 elementi: se la cella ne ha di più
/// si passa alle quattro sottocelle, così nessun tracciato va perso.
Future<List<Uint8List>> fetchTrailBodies(
  TileStore store,
  TileId cell, {
  bool Function()? cancelled,
}) async {
  final b = await store.get(MapSource.trails, cell, cancelled: cancelled);
  if (cell.z >= 17 || !_isPartial(b)) return [b];
  return [
    for (final c in cell.children)
      ...await fetchTrailBodies(store, c, cancelled: cancelled),
  ];
}

Future<List<TrailLine>> loadTrails(
  TileStore store,
  TileId cell, {
  bool Function()? cancelled,
}) async => compute(_parse, (
  await fetchTrailBodies(store, cell, cancelled: cancelled),
  cell,
));

bool _isPartial(Uint8List b) {
  bool has(Iterable<int> part) =>
      String.fromCharCodes(part)
          .replaceAll(' ', '')
          .contains('"exceededTransferLimit":true');
  return has(b.take(1500)) || has(b.skip(b.length > 200 ? b.length - 200 : 0));
}

List<TrailLine> _parse((List<Uint8List>, TileId) input) =>
    parseTrails(input.$1.map(utf8.decode), input.$2);

/// I tratti interni si possono unire. Quelli che attraversano più celle
/// conservano la propria identità anche quando la cella iniziale esce di vista.
List<TrailLine> parseTrails(Iterable<String> bodies, TileId cell) {
  final seen = <Object>{};
  final crossing = <TrailLine>[];
  final west = cell.x * 360 / (1 << cell.z) - 180;
  final east = (cell.x + 1) * 360 / (1 << cell.z) - 180;
  final north = tileLatitude(cell);
  final south = tileLatitude(TileId(cell.z, cell.x, cell.y + 1));
  final byKind = {for (final k in TrailKind.values) k: <List<TrackPoint>>[]};
  for (final body in bodies) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    for (final f in json['features'] as List<dynamic>? ?? const []) {
      final a =
          (f as Map<String, dynamic>)['attributes'] as Map<String, dynamic>;
      final kind = TrailKind.fromCode('${a['tipo']}');
      final paths = (f['geometry'] as Map<String, dynamic>?)?['paths'];
      final id = a['objectid'] ?? jsonEncode(paths);
      if (kind == null || paths == null || !seen.add(id)) continue;
      for (final (index, p) in (paths as List<dynamic>).indexed) {
        final pts = [
          for (final c in (p as List<dynamic>).cast<List<dynamic>>())
            TrackPoint(
              LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
              ele: _elevation(c),
            ),
        ];
        if (pts.length < 2) continue;
        final positions = [for (final t in pts) t.pos];
        final b = LatLngBounds.fromPoints(positions);
        if (b.north < south ||
            b.south > north ||
            b.west > east ||
            b.east < west) {
          continue;
        }
        if (b.north >= north ||
            b.south <= south ||
            b.west <= west ||
            b.east >= east) {
          crossing.add((
            sharedId: (id as Object, index),
            kind: kind,
            points: positions,
            sections: kind == TrailKind.paved ? const [] : gradeSections(pts),
          ));
        } else {
          byKind[kind]!.add(pts);
        }
      }
    }
  }
  return [
    ...crossing,
    for (final e in byKind.entries)
      for (final l in stitch(e.value, (p) => p.pos))
        (
          sharedId: null,
          kind: e.key,
          points: [for (final p in l) p.pos],
          sections: e.key == TrailKind.paved ? const [] : gradeSections(l),
        ),
  ];
}

List<TrailLine> uniqueTrails(Iterable<TrailLine> lines) {
  final seen = <(Object, int)>{};
  return [
    for (final l in lines)
      if (l.sharedId == null || seen.add(l.sharedId!)) l,
  ];
}

/// Quota del vertice; zero esatto significa "non rilevata".
double? _elevation(List<dynamic> c) {
  if (c.length < 3) return null;
  final z = (c[2] as num?)?.toDouble();
  return z == null || z == 0 || !z.isFinite ? null : z;
}

/// Unisce i segmenti consecutivi, dove a un estremo se ne toccano solo due:
/// il tratteggio resta regolare e le linee da disegnare sono molte meno.
List<List<T>> stitch<T>(List<List<T>> lines, LatLng Function(T) pos) {
  final ends = <LatLng, List<int>>{};
  for (var i = 0; i < lines.length; i++) {
    (ends[pos(lines[i].first)] ??= []).add(i);
    (ends[pos(lines[i].last)] ??= []).add(i);
  }
  final used = List.filled(lines.length, false);
  final out = <List<T>>[];

  List<T> extend(List<T> line) {
    while (true) {
      final end = pos(line.last);
      final at = ends[end]!;
      if (at.length != 2) return line;
      final next = used[at[0]] ? at[1] : at[0];
      if (used[next]) return line;
      used[next] = true;
      final n = lines[next];
      line.addAll(pos(n.first) == end ? n.skip(1) : n.reversed.skip(1));
    }
  }

  for (var i = 0; i < lines.length; i++) {
    if (used[i]) continue;
    used[i] = true;
    final forward = extend(List.of(lines[i]));
    out.add(extend(forward.reversed.toList()));
  }
  return out;
}

/// Disegna sterrati, mulattiere e sentieri nell'area visibile.
class TrailsLayer extends StatefulWidget {
  const TrailsLayer({
    super.key,
    required this.store,
    this.bySlope = false,
    this.archive,
    this.source = TrailSource.ctr,
    this.highlight = false,
    this.restrictions = true,
    this.barriers = true,
    this.surfaces = false,
  });
  final OsmArchive? archive;
  final TrailSource source;
  final bool highlight, restrictions, barriers, surfaces;
  final TileStore store;

  /// Colora sterrati e sentieri per difficoltà anziché per tipo.
  final bool bySlope;

  /// Sotto questo zoom le linee sarebbero un groviglio illeggibile.
  static const minZoom = 13.0;

  @override
  State<TrailsLayer> createState() => _TrailsLayerState();
}

class _TrailsLayerState extends State<TrailsLayer> {
  static const _maxCells = 48;
  final _cells = <TileId, List<TrailLine>>{};
  final _loading = <TileId>{};
  final _osm = <TileId, OsmCell>{};
  final _processing = <TileId>{};
  final _fallback = <TileId>{};

  // Mostra subito i dati locali anche se la CTR tarda o non è disponibile.
  // Al suo arrivo si ripete il confronto, fuori dal thread della mappa.
  Future<void> _process(TileId c) async {
    final ctr = _cells[c];
    try {
      final result = await loadOsm(widget.archive!, c, widget.store, [
        for (final line in ctr ?? const <TrailLine>[]) line.points,
      ], widget.bySlope);
      if (!mounted || !identical(ctr, _cells[c])) return;
      _osm[c] = result;
    } catch (e) {
      debugPrint('Errore OSM $c: $e');
      _osm[c] = emptyOsm;
    } finally {
      _processing.remove(c);
      if (mounted) {
        if (_osm.length > _maxCells) {
          _osm.removeWhere((key, _) => !_wanted.contains(key));
        }
        setState(() => _lines = null);
      }
    }
  }

  var _wanted = <TileId>{};
  Timer? _retry, _resize;
  double? _pendingWidth;
  List<Polyline>? _lines;
  double? _linesWidth;

  @override
  void didUpdateWidget(TrailsLayer old) {
    super.didUpdateWidget(old);
    if (old.bySlope != widget.bySlope ||
        old.highlight != widget.highlight ||
        old.restrictions != widget.restrictions) {
      _lines = null;
    }
  }

  @override
  void dispose() {
    _resize?.cancel();
    _retry?.cancel();
    super.dispose();
  }

  void _request(Set<TileId> wanted) {
    if (!setEquals(wanted, _wanted)) {
      _fallback.removeWhere((c) => !wanted.contains(c));
      _wanted = wanted;
      _lines = null;
    }
    for (final c in wanted) {
      if (widget.source != TrailSource.osm &&
          !_cells.containsKey(c) &&
          _loading.add(c)) {
        unawaited(_load(c));
      }
      if ((widget.source == TrailSource.osm ||
              _cells.containsKey(c) ||
              _fallback.contains(c)) &&
          widget.source != TrailSource.ctr &&
          widget.archive != null &&
          !_osm.containsKey(c) &&
          _processing.length < 3 &&
          _processing.add(c)) {
        unawaited(_process(c));
      }
    }
  }

  Future<void> _load(TileId c) async {
    try {
      if (widget.source == TrailSource.combined &&
          !await widget.store.fileFor(MapSource.trails, c).exists()) {
        if (!mounted || !_wanted.contains(c)) return;
        setState(() => _fallback.add(c));
      }
      final lines = await loadTrails(
        widget.store,
        c,
        cancelled: () => !mounted || !_wanted.contains(c),
      );
      if (!mounted) return;
      _fallback.remove(c);
      _cells[c] = lines;
      if (lines.isNotEmpty) _osm.remove(c);
      if (_cells.length > _maxCells) {
        _cells.removeWhere(
          (k, _) => _cells.length > _maxCells && !_wanted.contains(k),
        );
      }
      setState(() => _lines = null);
    } on TileCancelled {
      // Il gesto può aver già riportato la cella in vista.
      if (mounted && _wanted.contains(c)) setState(() {});
    } catch (_) {
      if (!mounted) return;
      if (widget.source == TrailSource.combined && _wanted.contains(c)) {
        setState(() => _fallback.add(c));
      }
      _retry ??= Timer(const Duration(seconds: 20), () {
        _retry = null;
        if (mounted) setState(() {});
      });
      await Future<void>.delayed(const Duration(seconds: 15));
    } finally {
      _loading.remove(c);
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    if (camera.zoom < TrailsLayer.minZoom) return const SizedBox.shrink();
    final b = camera.visibleBounds;
    final mLat = (b.north - b.south) * .1, mLon = (b.east - b.west) * .1;
    _request(
      tilesIn(
        GeoBox(b.south - mLat, b.west - mLon, b.north + mLat, b.east + mLon),
        trailCellZoom,
      ).toSet(),
    );

    // Più spesse avvicinandosi, a scatti di mezzo livello.
    final step = (camera.zoom * 2).round() / 2;
    final width = (2.2 + (step - 13) * .9).clamp(2.2, 7.0);
    // Mantiene la proiezione delle linee durante i passaggi intermedi.
    // Nuove celle e cambi di modalità restano immediati.
    if (_lines != null && width != _linesWidth) {
      if (_pendingWidth != width) {
        _pendingWidth = width;
        _resize?.cancel();
        _resize = Timer(const Duration(milliseconds: 110), () {
          setState(() => _lines = null);
        });
      }
    } else {
      _resize?.cancel();
      _pendingWidth = null;
    }
    if (_lines == null) {
      _linesWidth = width;
      final lines = uniqueTrails([for (final c in _wanted) ...?_cells[c]]);
      _lines = [
        for (final c in _wanted)
          for (final way in _osm[c]?.ways ?? const <OsmWay>[])
            ..._osmLines(way, width),
        for (final k in TrailKind.values.reversed)
          for (final l in lines)
            if (l.kind == k) ..._polylines(l, width * k.widthFactor),
        if (widget.restrictions)
          for (final c in _wanted)
            for (final line in _osm[c]?.warnings ?? const <List<LatLng>>[])
              Polyline(
                points: line,
                color: const Color(0xffbf002e),
                strokeWidth: 3,
                borderColor: Colors.white,
                borderStrokeWidth: 1,
                pattern: StrokePattern.dashed(segments: const [9, 6]),
              ),
      ];
    }
    final paths = PolylineLayer(
      polylines: _lines!,
      simplificationTolerance: .5,
    );
    if (_osm.isEmpty ||
        camera.zoom < 15 ||
        !(widget.barriers || widget.surfaces)) {
      return paths;
    }
    return Stack(
      children: [
        paths,
        IgnorePointer(
          child: MarkerLayer(
            markers: [
              for (final c in _wanted) ...[
                if (widget.surfaces && camera.zoom >= 16)
                  for (final w in _osm[c]?.ways ?? const <OsmWay>[])
                    if (w.surface.isNotEmpty &&
                        b.contains(w.points[w.points.length ~/ 2]))
                      Marker(
                        point: w.points[w.points.length ~/ 2],
                        width: 88,
                        height: 21,
                        rotate: true,
                        child: Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black87,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: Text(
                                surfaceName(w.surface),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                      ),
                if (widget.barriers)
                  for (final m in _osm[c]?.marks ?? const <OsmMark>[])
                    if (b.contains(m.pos))
                      Marker(
                        point: m.pos,
                        width: 24,
                        height: 24,
                        rotate: true,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: m.kind == 'ford'
                                ? Colors.blue
                                : Colors.deepOrange,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: Icon(
                            m.kind == 'ford' ? Icons.water : Icons.fence,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Iterable<Polyline> _osmLines(OsmWay way, double width) sync* {
    final kind = switch (way.kind) {
      'track' => TrailKind.dirtRoad,
      'bridleway' => TrailKind.muleTrack,
      _ => TrailKind.path,
    };
    final w = width * kind.widthFactor;
    const accent = Color(0xff007e91);
    if (widget.bySlope) {
      for (final s in way.sections) {
        yield _polyline(
          kind,
          s.points,
          gradeColor(s.grade),
          widget.highlight ? accent : gradeCasing(s.grade),
          w,
        );
      }
    } else {
      yield _polyline(
        kind,
        way.points,
        widget.highlight ? accent : kind.color,
        kind.casing,
        w,
      );
    }
  }

  Iterable<Polyline> _polylines(TrailLine l, double w) sync* {
    if (!widget.bySlope) {
      yield _polyline(l.kind, l.points, l.kind.color, l.kind.casing, w);
    } else if (l.kind == TrailKind.paved) {
      yield _polyline(
        l.kind,
        l.points,
        const Color(0xFF9E9E9E),
        l.kind.casing,
        w * .8,
      );
    } else {
      for (final s in l.sections) {
        yield _polyline(
          l.kind,
          s.points,
          gradeColor(s.grade),
          gradeCasing(s.grade),
          w,
        );
      }
    }
  }

  Polyline _polyline(
    TrailKind kind,
    List<LatLng> points,
    Color color,
    Color casing,
    double w,
  ) => Polyline(
    points: points,
    color: color,
    strokeWidth: w,
    borderColor: casing,
    borderStrokeWidth: w * .5,
    pattern: switch (kind.dashes) {
      null => const StrokePattern.solid(),
      final d => StrokePattern.dashed(segments: [for (final x in d) x * w]),
    },
  );
}

/// Il giallo ha bisogno di un bordo scuro per staccare dalla carta chiara.
Color gradeCasing(Grade? g) =>
    g == Grade.medium ? const Color(0xFF424242) : const Color(0xD9FFFFFF);

/// Campione del tratto, per la legenda.
class TrailSwatch extends StatelessWidget {
  TrailSwatch.kind(TrailKind k, {super.key, bool neutral = false})
    : color = neutral ? const Color(0xFF9E9E9E) : k.color,
      casing = k.casing,
      dashes = k.dashes;
  TrailSwatch.grade(Grade g, {super.key})
    : color = gradeColor(g),
      casing = gradeCasing(g),
      dashes = null;
  final Color color, casing;
  final List<double>? dashes;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(64, 14), painter: _SwatchPainter(this));
}

class _SwatchPainter extends CustomPainter {
  const _SwatchPainter(this.s);
  final TrailSwatch s;
  @override
  void paint(Canvas canvas, Size size) {
    const w = 5.0;
    final y = size.height / 2;
    void seg(double a, double b) {
      for (final (c, t) in [(s.casing, w * 1.5), (s.color, w)]) {
        canvas.drawLine(
          Offset(a, y),
          Offset(b.clamp(0, size.width), y),
          Paint()
            ..color = c
            ..strokeWidth = t,
        );
      }
    }

    final d = s.dashes;
    if (d == null) return seg(0, size.width);
    for (var x = 0.0; x < size.width; x += (d[0] + d[1]) * w) {
      seg(x, x + d[0] * w);
    }
  }

  @override
  bool shouldRepaint(_SwatchPainter old) => old.s.color != s.color;
}
