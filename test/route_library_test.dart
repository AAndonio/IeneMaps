import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:leiene_maps/core/geo.dart';
import 'package:leiene_maps/core/route_plan.dart';
import 'package:leiene_maps/core/route_library.dart';

void main() {
  late Directory dir;
  late SharedPreferences prefs;
  late RouteLibrary library;
  const points = [
    TrackPoint(LatLng(40.9, 14.7)),
    TrackPoint(LatLng(40.91, 14.72)),
  ];
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('percorsi');
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    library = RouteLibrary(dir, prefs);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('riavvio, rinomina e aggiornamento della traccia visibile', () async {
    final a = await library.save((name: 'Anello', points: points));
    library.show(a);
    final b = await library.save((
      name: 'Anello & bosco',
      points: points.reversed.toList(),
    ), original: a);
    expect(b.id, a.id);
    expect(library.visible, b);
    final next = RouteLibrary(dir, prefs);
    await next.load();
    expect(next.items.single.plan.name, 'Anello & bosco');
    expect(next.visible!.positions.first, points.last.pos);
    expect(next.visible!.km, b.km);
    next.show(null);
    await library.load();
    expect(library.visible, isNull);
    expect(library.items, hasLength(1));
  });
  test('importazione e rimozione non alterano il GPX esterno', () async {
    final source = File('${dir.path}/esterno.xml');
    const xml =
        '<gpx><trk><name>Test</name><trkseg><trkpt lat="41" lon="14"><ele>180</ele><time>2026-02-01T10:00:00Z</time></trkpt><trkpt lat="41.1" lon="14.1"/></trkseg></trk></gpx>';
    source.writeAsStringSync(xml);
    final a = await library.save(readPlans(source.readAsStringSync()).single);
    library.show(a);
    await library.load();
    expect(library.visible!.plan.points.first.ele, 180);
    expect(
      library.visible!.plan.points.first.time,
      DateTime.utc(2026, 2, 1, 10),
    );
    await library.delete(library.visible!);
    expect(library.visible, isNull);
    await library.load();
    expect(library.items, isEmpty);
    expect(source.readAsStringSync(), xml);
  });
  test(
    'nessuna sovrascrittura per nomi uguali e file illeggibile isolato',
    () async {
      await library.save((name: 'Monte', points: points));
      await expectLater(
        library.save((name: ' monte ', points: points)),
        throwsFormatException,
      );
      await expectLater(
        library.save((name: '', points: points)),
        throwsFormatException,
      );
      await expectLater(
        library.save((name: 'Solo', points: [points.first])),
        throwsFormatException,
      );
      final broken = File('${dir.path}/rotto.gpx')..writeAsStringSync('errore');
      await library.load();
      expect(library.items.single.plan.name, 'Monte');
      expect(library.errors, 1);
      expect(broken.existsSync(), isTrue);
    },
  );
}
