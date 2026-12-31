import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'geo.dart';
import 'gpx.dart';

typedef Plan = ({String name, List<TrackPoint> points});

class RoutePlan {
  Plan current = (name: 'Percorso', points: []);
  final _history = <Plan>[];
  int? selected;
  bool moving = false;
  bool get canUndo => _history.isNotEmpty;
  List<LatLng> get positions => current.points.map((p) => p.pos).toList();

  void select(int? index) {
    selected = index;
    moving = false;
  }

  void replace(Plan plan) {
    if (_history.length == 50) _history.removeAt(0);
    _history.add(current);
    current = plan;
    select(null);
  }

  void undo() {
    if (!canUndo) return;
    current = _history.removeLast();
    select(null);
  }

  void place(LatLng p) {
    final points = [...current.points];
    final i = selected;
    if (moving && i != null) {
      points[i] = TrackPoint(p);
    } else {
      points.insert(i == null ? points.length : i + 1, TrackPoint(p));
    }
    replace((name: current.name, points: points));
  }

  void remove() {
    if (selected == null) return;
    replace((
      name: current.name,
      points: [...current.points]..removeAt(selected!),
    ));
  }

  String export() => writeGpx(GpxData(name: current.name, tracks: [current]));
}

List<Plan> readPlans(String xml) {
  final data = parseGpx(xml);
  if (data.tracks.isEmpty) {
    throw const FormatException('Nessuna traccia o rotta con almeno due punti');
  }
  return [
    for (final (i, t) in data.tracks.indexed)
      (
        name: t.name.isNotEmpty
            ? t.name
            : data.name.isNotEmpty
            ? data.name
            : 'Percorso ${i + 1}',
        points: t.points,
      ),
  ];
}

/// Mantiene le quote GPX. Campiona il terreno fra vertici senza quota.
Future<List<TrackPoint>> sampleProfile(
  Plan plan,
  Future<double?> Function(LatLng) lookup,
  bool Function() cancelled,
) async {
  final points = plan.points;
  final step = math.max(30.0, lengthM(points.map((p) => p.pos).toList()) / 600);
  final result = <TrackPoint>[];
  for (final (i, p) in points.indexed) {
    if (cancelled()) break;
    if (i > 0 && (p.ele == null || points[i - 1].ele == null)) {
      final segment = densify([points[i - 1].pos, p.pos], step);
      for (final pos in segment.skip(1).take(segment.length - 2)) {
        if (cancelled()) return result;
        result.add(TrackPoint(pos, ele: await lookup(pos)));
      }
    }
    result.add(p.ele == null ? p.withEle(await lookup(p.pos)) : p);
  }
  return result;
}
