import 'dart:convert';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'nearby.dart';

enum PoiGroup {
  water('Acqua'),
  fuel('Carburante'),
  rescue('Soccorso'),
  camping('Campeggi'),
  places('Luoghi');

  const PoiGroup(this.label);
  final String label;
}

/// In ordine di precedenza quando non c'è posto per tutti.
/// L'ordine corrisponde alle liste in assets/poi.json.
enum PoiKind {
  hospital('Ospedale', Icons.local_hospital, 0xFFD32F2F, 11, PoiGroup.rescue),
  heliport('Eliporto', Icons.flight, 0xFFD32F2F, 11, PoiGroup.rescue),
  fuel('Distributore', Icons.local_gas_station, 0xFF6A1B9A, 12, PoiGroup.fuel),
  spring('Sorgente', Icons.water_drop, 0xFF0277BD, 13, PoiGroup.water),
  fountain('Fontana', Icons.local_drink, 0xFF0097A7, 13, PoiGroup.water),
  camping('Campeggio', Icons.cabin, 0xFF2E7D32, 12, PoiGroup.camping),
  cave('Grotta', Icons.terrain, 0xFF5D4037, 13, PoiGroup.places),
  monument('Monumento', Icons.account_balance, 0xFF5D4037, 13, PoiGroup.places),
  tower('Torre', Icons.fort, 0xFF5D4037, 13, PoiGroup.places),
  ruins('Zona archeologica', Icons.museum, 0xFF5D4037, 13, PoiGroup.places);

  const PoiKind(this.label, this.icon, this.argb, this.minZoom, this.group);
  final String label;
  final IconData icon;
  final int argb;
  final double minZoom;
  final PoiGroup group;
  Color get color => Color(argb);
}

class Poi {
  const Poi(this.kind, this.pos);
  final PoiKind kind;
  final LatLng pos;
}

/// Punti di interesse di tutta la regione, inclusi nell'app.
Future<List<Poi>> loadPois(AssetBundle bundle) async =>
    parsePois(await bundle.loadString('assets/poi.json'));

List<Poi> parsePois(String json) {
  final lists = (jsonDecode(json) as List<dynamic>).cast<List<dynamic>>();
  return [
    for (final k in PoiKind.values)
      for (var i = 0; i < lists[k.index].length; i += 2)
        Poi(
          k,
          LatLng(
            (lists[k.index][i] as int) / 1e5,
            (lists[k.index][i + 1] as int) / 1e5,
          ),
        ),
  ];
}

const _radius = 14.0;

/// Da lontano acqua e luoghi sono tanti: simboli più piccoli, così la mappa
/// resta leggibile. Soccorso e carburante restano sempre grandi.
double _radiusOf(PoiKind k, double zoom) =>
    zoom >= 15 || k.minZoom < 13 ? _radius : 9;

/// Punti da mostrare con questa inquadratura, senza sovrapposizioni, e la loro
/// posizione sullo schermo.
List<(Poi, Offset)> visiblePois(
  MapCamera camera,
  List<Poi> pois,
  Set<PoiGroup> groups,
) {
  final b = camera.visibleBounds;
  final screen = (Offset.zero & camera.nonRotatedSize).inflate(_radius);
  final out = <(Poi, Offset)>[];
  for (final p in pois) {
    if (camera.zoom < p.kind.minZoom || !groups.contains(p.kind.group)) {
      continue;
    }
    if (!b.contains(p.pos)) continue;
    final at = camera.latLngToScreenOffset(p.pos);
    if (!screen.contains(at)) continue;
    final r = _radiusOf(p.kind, camera.zoom);
    if (out.any(
      (o) =>
          (o.$2 - at).distance < (r + _radiusOf(o.$1.kind, camera.zoom)) * .8,
    )) {
      continue;
    }
    out.add((p, at));
  }
  return out;
}

/// Il punto toccato, con un margine adatto alle dita.
Poi? poiAt(MapCamera camera, List<Poi> pois, Set<PoiGroup> groups, Offset tap) {
  Poi? best;
  var d = 32.0;
  for (final (p, at) in visiblePois(camera, pois, groups)) {
    final m = (at - tap).distance;
    if (m < d) (best, d) = (p, m);
  }
  return best;
}

/// Simboli sempre dritti, anche con la mappa ruotata.
class PoiLayer extends StatefulWidget {
  const PoiLayer({super.key, required this.pois, required this.groups});
  final List<Poi> pois;
  final Set<PoiGroup> groups;
  @override
  State<PoiLayer> createState() => _PoiLayerState();
}

class _PoiLayerState extends State<PoiLayer> {
  final _nearby = Nearby<Poi>((p) => p.pos);

  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _PoiPainter(
          visiblePois(
            camera,
            _nearby.candidates(widget.pois, camera.visibleBounds),
            widget.groups,
          ),
          camera.zoom,
        ),
      ),
    );
  }
}

class _PoiPainter extends CustomPainter {
  const _PoiPainter(this.pois, this.zoom);
  final double zoom;
  final List<(Poi, Offset)> pois;

  static final _glyphs = <PoiKind, TextPainter>{};
  static TextPainter _glyph(PoiKind k) => _glyphs[k] ??= TextPainter(
    text: TextSpan(
      text: String.fromCharCode(k.icon.codePoint),
      style: TextStyle(
        fontFamily: k.icon.fontFamily,
        package: k.icon.fontPackage,
        fontSize: 18,
        height: 1,
        color: Colors.white,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final white = Paint()..color = Colors.white;
    for (final (p, at) in pois.reversed) {
      final g = _glyph(p.kind);
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..scale(_radiusOf(p.kind, zoom) / _radius)
        ..drawCircle(Offset.zero, _radius, white)
        ..drawCircle(Offset.zero, _radius - 2, Paint()..color = p.kind.color);
      g.paint(canvas, Offset(-g.width / 2, -g.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PoiPainter old) => true;
}
