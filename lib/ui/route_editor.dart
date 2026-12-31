import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../core/geo.dart';
import '../core/route_plan.dart';
import '../map/elevation.dart';
import '../map/map_source.dart';
import '../map/tile_store.dart';
import 'big_button.dart';

const _ink = Color(0xff6a24ca);

class RouteLayer extends StatelessWidget {
  const RouteLayer(this.plan, {super.key});
  final RoutePlan plan;
  @override
  Widget build(BuildContext context) {
    final pts = plan.positions;
    return IgnorePointer(
      child: Stack(
        children: [
          if (pts.length > 1)
            PolylineLayer(
              polylines: [
                Polyline(
                  points: pts,
                  strokeWidth: 5,
                  color: _ink,
                  borderColor: Colors.white,
                  borderStrokeWidth: 2,
                ),
              ],
            ),
          CircleLayer(
            circles: [
              for (final (i, p) in pts.indexed)
                if (pts.length < 250 ||
                    i == 0 ||
                    i == pts.length - 1 ||
                    i == plan.selected)
                  CircleMarker(
                    point: p,
                    radius: i == plan.selected ? 12 : 7,
                    color: i == plan.selected
                        ? Colors.amber
                        : i == 0
                        ? Colors.green
                        : i == pts.length - 1
                        ? Colors.red
                        : _ink,
                    borderColor: Colors.white,
                    borderStrokeWidth: 2,
                  ),
            ],
          ),
        ],
      ),
    );
  }
}

class RouteEditor extends StatelessWidget {
  const RouteEditor({
    super.key,
    required this.plan,
    required this.map,
    required this.elevation,
    required this.refresh,
    required this.close,
  });
  final RoutePlan plan;
  final MapController map;
  final Elevation elevation;
  final VoidCallback refresh, close;

  void _message(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _open(BuildContext context) async {
    try {
      final file = await FilePicker.pickFile(dialogTitle: 'Importa GPX');
      if (file == null || !context.mounted) return;
      final plans = readPlans(utf8.decode(await file.readAsBytes()));
      if (!context.mounted) return;
      final picked = plans.length == 1
          ? plans.first
          : await showDialog<Plan>(
              context: context,
              builder: (ctx) => SimpleDialog(
                title: const Text('Scegli una traccia'),
                children: [
                  for (final (i, t) in plans.indexed)
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, t),
                      child: Text(
                        '${i + 1}. ${t.name} · ${t.points.length} punti',
                      ),
                    ),
                ],
              ),
            );
      if (picked == null || !context.mounted) return;
      plan.replace(picked);
      refresh();
      map.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints(plan.positions),
          padding: const EdgeInsets.fromLTRB(32, 110, 32, 115),
          maxZoom: 18,
        ),
      );
    } on FormatException catch (e) {
      if (context.mounted) _message(context, e.message);
    } catch (_) {
      if (context.mounted) _message(context, 'Impossibile aprire il GPX');
    }
  }

  Future<void> _save(BuildContext context) async {
    try {
      final uri = await FilePicker.saveFile(
        fileName:
            '${plan.current.name.replaceAll(RegExp(r'[^\w -]'), '_')}.gpx',
        mimeType: 'application/gpx+xml',
        bytes: utf8.encode(plan.export()),
      );
      if (uri != null && context.mounted) _message(context, 'GPX salvato');
    } catch (_) {
      if (context.mounted) _message(context, 'Impossibile salvare il GPX');
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = plan.current.points.length;
    final i = plan.selected;
    Widget button(
      IconData icon,
      String label,
      VoidCallback action, {
      bool active = false,
    }) => BigButton(
      icon: icon,
      label: label,
      active: active,
      onPressed: () {
        action();
        refresh();
      },
    );
    final hint = plan.moving
        ? 'Tocca la nuova posizione'
        : i != null
        ? 'Punto ${i + 1} · Tocca per inserire dopo'
        : n == 0
        ? 'Tocca la mappa per iniziare'
        : 'Tocca per aggiungere o selezionare';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Stack(
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: Row(
                children: [
                  BigButton(
                    icon: Icons.close,
                    label: 'Chiudi percorsi',
                    onPressed: close,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Material(
                      color: const Color(0xed17171b),
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${(lengthM(plan.positions) / 1000).toStringAsFixed(2)} km · $n ${n == 1 ? 'punto' : 'punti'}',
                              style: const TextStyle(
                                color: Colors.amber,
                                fontWeight: FontWeight.bold,
                                fontSize: 17,
                              ),
                            ),
                            Text(
                              hint,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (plan.canUndo) ...[
                    const SizedBox(width: 6),
                    button(Icons.undo, 'Annulla modifica', plan.undo),
                  ],
                ],
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    if (i != null) ...[
                      button(
                        Icons.check,
                        'Deseleziona',
                        () => plan.select(null),
                      ),
                      button(
                        Icons.open_with,
                        'Sposta punto',
                        () => plan.moving = !plan.moving,
                        active: plan.moving,
                      ),
                      button(Icons.delete, 'Elimina punto', plan.remove),
                    ] else ...[
                      button(
                        Icons.folder_open,
                        'Importa GPX',
                        () => _open(context),
                      ),
                      if (n >= 2) ...[
                        button(
                          Icons.save_alt,
                          'Esporta GPX',
                          () => _save(context),
                        ),
                        button(
                          Icons.show_chart,
                          'Profilo altimetrico',
                          () => showDialog<void>(
                            context: context,
                            builder: (_) => _Profile(plan.current, elevation),
                          ),
                        ),
                      ],
                      if (n > 0)
                        button(
                          Icons.add_road,
                          'Nuovo percorso',
                          () => plan.replace((name: 'Percorso', points: [])),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Profile extends StatefulWidget {
  const _Profile(this.plan, this.elevation);
  final Plan plan;
  final Elevation elevation;
  @override
  State<_Profile> createState() => _ProfileState();
}

class _ProfileState extends State<_Profile> {
  final _unavailable = <TileId>{};
  late final samples = sampleProfile(widget.plan, (p) async {
    final tile = tileAt(p, elevationZoom);
    if (_unavailable.contains(tile)) return null;
    try {
      return await widget.elevation.at(p);
    } on TileException {
      _unavailable.add(tile);
      return null;
    }
  }, () => !mounted);
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Profilo altimetrico'),
    scrollable: true,
    content: SizedBox(
      width: 500,
      child: FutureBuilder<List<TrackPoint>>(
        future: samples,
        builder: (_, snapshot) {
          if (snapshot.hasError) {
            return const Text('Errore nella lettura delle quote');
          }
          final pts = snapshot.data;
          if (pts == null) return const LinearProgressIndicator();
          final heights = pts.map((p) => p.ele).whereType<double>().toList();
          if (heights.length < 2) {
            return const Text(
              'Quote insufficienti. Scarica la zona o importa un GPX con quote.',
            );
          }
          final low = heights.reduce(math.min), high = heights.reduce(math.max);
          final total = climb(heights);
          final km = lengthM(pts.map((p) => p.pos).toList()) / 1000;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${low.round()}–${high.round()} m'),
              const SizedBox(height: 10),
              CustomPaint(
                size: const Size(double.infinity, 150),
                painter: _Chart(pts, low, high, km * 1000),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('0 km'),
                  Text('${km.toStringAsFixed(2)} km'),
                ],
              ),
              if (heights.length == pts.length)
                Text(
                  'Salita ${total.up.round()} m · Discesa ${total.down.round()} m',
                )
              else
                const Text('Profilo parziale · mancano alcune quote'),
            ],
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Chiudi'),
      ),
    ],
  );
}

class _Chart extends CustomPainter {
  _Chart(this.points, this.low, this.high, this.length);
  final List<TrackPoint> points;
  final double low, high, length;
  @override
  void paint(Canvas canvas, Size size) {
    final line = ui.Path();
    final paint = Paint()
      ..color = Colors.grey
      ..strokeWidth = 0.5;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    var d = 0.0, started = false;
    for (final (i, p) in points.indexed) {
      if (i > 0) d += distanceM(points[i - 1].pos, p.pos);
      final h = p.ele;
      if (h == null) {
        started = false;
        continue;
      }
      final x = size.width * d / math.max(length, 0.001);
      final y = high == low
          ? size.height / 2
          : size.height * (high - h) / (high - low);
      if (started) {
        line.lineTo(x, y);
      } else {
        line.moveTo(x, y);
      }
      started = true;
    }
    canvas.drawPath(
      line,
      paint
        ..color = Colors.deepPurpleAccent
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_Chart old) => old.points != points;
}
