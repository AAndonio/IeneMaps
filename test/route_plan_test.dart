import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:leiene_maps/core/route_plan.dart';

void main() {
  const a = LatLng(41, 14), b = LatLng(41.001, 14), c = LatLng(41.002, 14);
  test('inserimento, spostamento, eliminazione e annullamento', () {
    final p = RoutePlan()
      ..place(a)
      ..place(c)
      ..select(0)
      ..place(b);
    expect(p.positions, [a, b, c]);
    p
      ..select(1)
      ..moving = true
      ..place(c);
    expect(p.positions, [a, c, c]);
    p
      ..undo()
      ..select(1)
      ..remove();
    expect(p.positions, [a, c]);
    p.undo();
    expect(readPlans(p.export()).single.points.map((p) => p.pos), [a, b, c]);
  });
  test('le quote GPX sono disponibili senza chiamate alla rete', () async {
    final tracks = readPlans(
      '<gpx><rte><name>Test</name><rtept lat="41" lon="14"><ele>100</ele></rtept><rtept lat="41.001" lon="14"><ele>120</ele></rtept></rte></gpx>',
    );
    final data = await sampleProfile(
      tracks.single,
      (_) => throw StateError('rete'),
      () => false,
    );
    expect(data.map((p) => p.ele), [100, 120]);
    expect(tracks.single.name, 'Test');
  });
  test('campiona anche fra i vertici e mantiene i buchi', () async {
    final p = RoutePlan()
      ..place(a)
      ..place(b);
    final data = await sampleProfile(
      p.current,
      (pos) async => pos == a ? null : 200,
      () => false,
    );
    expect(data.length, 5);
    expect(data.first.ele, isNull);
    expect(data.last.ele, 200);
  });
  test('rifiuta tracce prive di due coordinate valide', () {
    expect(
      () => readPlans(
        '<gpx><trk><trkseg><trkpt lat="NaN" lon="14"/><trkpt lat="41" lon="14"/></trkseg></trk></gpx>',
      ),
      throwsFormatException,
    );
  });
}
