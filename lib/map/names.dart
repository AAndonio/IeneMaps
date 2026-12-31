import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'nearby.dart';

/// Tipi di toponimo, in ordine di precedenza quando non c'è posto per tutti.
/// L'ordine corrisponde ai codici in assets/names.json.
enum PlaceKind {
  capital(8, 15, 20, FontWeight.w800, Color(0xFF000000)),
  town(9.5, 15.5, 16, FontWeight.w700, Color(0xFF101010)),
  hamlet(12, 17, 14, FontWeight.w600, Color(0xFF0D47A1)),
  peak(12.5, 17, 13, FontWeight.w600, Color(0xFF5D2E0C));

  const PlaceKind(
    this.minZoom,
    this.maxZoom,
    this.fontSize,
    this.weight,
    this.color,
  );

  /// Intervallo di zoom in cui il nome è utile: da vicino lo scrive già la CTR.
  final double minZoom, maxZoom;
  final double fontSize;
  final FontWeight weight;
  final Color color;
}

class PlaceName {
  const PlaceName(this.name, this.pos, this.kind);
  final String name;
  final LatLng pos;
  final PlaceKind kind;
}

/// Comuni, frazioni e monti di tutta la regione, inclusi nell'app.
Future<List<PlaceName>> loadPlaceNames(AssetBundle bundle) async =>
    parsePlaceNames(await bundle.loadString('assets/names.json'));

List<PlaceName> parsePlaceNames(String json) => [
  for (final r in (jsonDecode(json) as List<dynamic>).cast<List<dynamic>>())
    PlaceName(
      r[0] as String,
      LatLng((r[1] as num).toDouble(), (r[2] as num).toDouble()),
      PlaceKind.values[r[3] as int],
    ),
]..sort((a, b) => a.kind.index.compareTo(b.kind.index));

/// Etichette sempre dritte, anche con la mappa ruotata, e mai sovrapposte.
class NamesLayer extends StatefulWidget {
  const NamesLayer({super.key, required this.names});
  final List<PlaceName> names;
  @override
  State<NamesLayer> createState() => _NamesLayerState();
}

class _NamesLayerState extends State<NamesLayer> {
  final _nearby = Nearby<PlaceName>((n) => n.pos);
  final _cache = <PlaceName, _Label>{};

  @override
  void dispose() {
    for (final l in _cache.values) {
      l.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    final screen = Offset.zero & camera.nonRotatedSize;
    final b = camera.visibleBounds;
    final placed = <Rect>[];
    final labels = <(_Label, Offset)>[];
    for (final n in _nearby.candidates(widget.names, b)) {
      if (camera.zoom < n.kind.minZoom || camera.zoom > n.kind.maxZoom) {
        continue;
      }
      if (!b.contains(n.pos)) continue;
      final at = camera.latLngToScreenOffset(n.pos);
      if (!screen.contains(at)) continue;
      final l = _cache[n] ??= _Label(n);
      final r = Rect.fromCenter(center: at, width: l.width, height: l.height);
      final padded = r.inflate(6);
      if (placed.any(padded.overlaps)) continue;
      placed.add(r);
      labels.add((l, r.topLeft));
    }
    return IgnorePointer(
      child: CustomPaint(size: Size.infinite, painter: _NamesPainter(labels)),
    );
  }
}

class _Label {
  _Label(PlaceName n)
    : _halo = _text(
        n,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xF2FFFFFF),
      ),
      _fill = _text(n, Paint()..color = n.kind.color);

  static TextPainter _text(PlaceName n, Paint paint) => TextPainter(
    text: TextSpan(
      text: n.kind == PlaceKind.peak ? '▲ ${n.name}' : n.name,
      style: TextStyle(
        fontSize: n.kind.fontSize,
        fontWeight: n.kind.weight,
        height: 1.1,
        foreground: paint,
      ),
    ),
    textAlign: TextAlign.center,
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: 150);

  final TextPainter _halo, _fill;
  double get width => _fill.width;
  double get height => _fill.height;
  void paint(Canvas c, Offset o) {
    _halo.paint(c, o);
    _fill.paint(c, o);
  }

  void dispose() {
    _halo.dispose();
    _fill.dispose();
  }
}

class _NamesPainter extends CustomPainter {
  const _NamesPainter(this.labels);
  final List<(_Label, Offset)> labels;
  @override
  void paint(Canvas canvas, Size size) {
    for (final (l, o) in labels) {
      l.paint(canvas, o);
    }
  }

  @override
  bool shouldRepaint(_NamesPainter old) => true;
}
