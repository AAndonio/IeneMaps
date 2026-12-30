import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:leiene_maps/core/geo.dart';
import 'package:leiene_maps/core/slope.dart';

/// Linea verso nord con vertici alle distanze [m] e quote [z].
List<TrackPoint> line(List<double> m, List<double?> z) => [
  for (var i = 0; i < m.length; i++)
    TrackPoint(LatLng(40.7 + m[i] / 111195, 15.1), ele: z[i]),
];

void main() {
  test('soglie 10, 20 e 30%', () {
    expect(Grade.of(0), Grade.easy);
    expect(Grade.of(9.9), Grade.easy);
    expect(Grade.of(10), Grade.medium);
    expect(Grade.of(20), Grade.hard);
    expect(Grade.of(30), Grade.extreme);
  });

  test('pendenza uniforme: un solo tratto, uguale nei due sensi', () {
    final l = line([0, 100, 200], [500, 515, 530]);
    expect(gradeSections(l).single.grade, Grade.medium);
    expect(gradeSections(l.reversed.toList()).single.grade, Grade.medium);
  });

  test('una rampa ripida emerge in un percorso facile', () {
    final s = gradeSections(line([0, 200, 280, 480], [500, 500, 532, 532]));
    expect(s.first.grade, Grade.easy);
    expect(s.map((x) => x.grade), contains(Grade.extreme));
    expect(s.last.grade, Grade.easy);
    // I tratti sono contigui e coprono tutta la linea.
    for (var i = 1; i < s.length; i++) {
      expect(s[i].points.first, s[i - 1].points.last);
    }
    final sum = s.fold(0.0, (n, x) => n + lengthM(x.points));
    expect(sum, closeTo(480, 1));
  });

  test('un respiro di pochi metri fra due rampe non spezza il colore', () {
    // 100 m al 25%, 30 m in piano, 100 m al 25%.
    final s = gradeSections(line([0, 100, 130, 230], [500, 525, 525, 550]));
    expect(s.map((x) => x.grade), isNot(contains(Grade.easy)));
    // Un piano lungo invece resta visibile.
    final l = gradeSections(line([0, 100, 300, 400], [500, 525, 525, 550]));
    expect(l.map((x) => x.grade), contains(Grade.easy));
  });

  test('senza quota non si dichiara "facile"', () {
    expect(gradeSections(line([0, 100], [500, null])).single.grade, isNull);
  });

  test('un troncone di pochi metri non diventa estremo per il rumore', () {
    expect(gradeSections(line([0, 3], [500, 501])).single.grade, Grade.easy);
  });
}
