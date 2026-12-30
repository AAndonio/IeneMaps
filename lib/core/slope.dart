import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'geo.dart';

/// Difficoltà dovuta alla sola pendenza.
enum Grade {
  easy('Facile', 'sotto il 10%', 0),
  medium('Media', '10-20%', 10),
  hard('Difficile', '20-30%', 20),
  extreme('Molto difficile', 'oltre il 30%', 30);

  const Grade(this.label, this.range, this.fromPercent);
  final String label, range;

  /// Pendenza minima della classe: per cambiare le soglie basta agire qui.
  final double fromPercent;

  static Grade of(double percent) =>
      values.lastWhere((g) => percent >= g.fromPercent, orElse: () => easy);
}

/// Tratto di pendenza omogenea; [grade] è nullo se la quota non è nota.
typedef GradeSection = ({Grade? grade, List<LatLng> points});

/// Divide [line] in tratti per difficoltà. La pendenza è misurata su una
/// finestra di [windowM] metri: su distanze minori prevale il rumore dei dati.
List<GradeSection> gradeSections(
  List<TrackPoint> line, {
  double stepM = 20,
  double windowM = 40,
}) {
  final all = [for (final p in line) p.pos];
  if (line.any((p) => p.ele == null)) return [(grade: null, points: all)];
  final cum = <double>[0];
  for (var i = 1; i < line.length; i++) {
    cum.add(cum.last + distanceM(all[i - 1], all[i]));
  }
  final total = cum.last;
  if (total == 0) return const [];

  var k =
      1; // indice del segmento, riusato perché le letture sono quasi ordinate
  (LatLng, double) at(double s) {
    while (k > 1 && cum[k - 1] > s) {
      k--;
    }
    while (k < cum.length - 1 && cum[k] < s) {
      k++;
    }
    final d = cum[k] - cum[k - 1];
    final t = d == 0 ? 0.0 : ((s - cum[k - 1]) / d).clamp(0.0, 1.0);
    final a = line[k - 1].ele!, b = line[k].ele!;
    return (lerp(all[k - 1], all[k], t), a + (b - a) * t);
  }

  final n = math.max(1, (total / stepM).round());
  final grades = [
    for (var i = 0; i < n; i++)
      () {
        final mid = total * (i + .5) / n;
        final to = math.min(total, math.max(0.0, mid - windowM / 2) + windowM);
        final from = math.max(0.0, to - windowM);
        final rise = (at(to).$2 - at(from).$2).abs();
        // Sui tronconi cortissimi il minimo evita pendenze assurde.
        return Grade.of(100 * rise / math.max(to - from, windowM / 2));
      }(),
  ];
  _absorbShortRests(grades, (windowM / stepM).round());

  final out = <GradeSection>[];
  var v = 1; // primo vertice non ancora copiato
  for (var i = 0; i < n; i++) {
    final end = total * (i + 1) / n;
    final grade = grades[i];
    if (out.isEmpty || out.last.grade != grade) {
      out.add((
        grade: grade,
        points: [out.isEmpty ? all.first : out.last.points.last],
      ));
    }
    final pts = out.last.points;
    while (v < cum.length - 1 && cum[v] < end) {
      pts.add(all[v++]);
    }
    pts.add(i == n - 1 ? all.last : at(end).$1);
  }
  return out;
}

/// Un respiro di pochi metri fra due tratti più ripidi prende il grado del
/// meno ripido dei due: i colori non si alternano di continuo e una rampa,
/// per quanto corta, non viene mai nascosta.
void _absorbShortRests(List<Grade> g, int maxSteps) {
  for (var a = 0; a < g.length;) {
    var b = a;
    while (b < g.length && g[b] == g[a]) {
      b++;
    }
    if (a > 0 && b < g.length && b - a <= maxSteps) {
      final low = math.min(g[a - 1].index, g[b].index);
      if (low > g[a].index) g.fillRange(a, b, Grade.values[low]);
    }
    a = b;
  }
}
