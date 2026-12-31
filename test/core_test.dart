import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:ienemaps/core/follow.dart';
import 'package:ienemaps/core/geo.dart';
import 'package:ienemaps/core/gpx.dart';
import 'package:ienemaps/gps/gps_controller.dart';

void main() {
  test("Anello breve, direzione e arrivo", () {
    const start = LatLng(41, 14);
    const turn = LatLng(41.0001, 14);
    final guide = Follower([start, turn, start]);
    expect(guide.update(start).arrived, isFalse);
    expect(guide.pointAt(guide.totalM / 2), turn);
    expect(guide.pointAt(100), start);
    expect(guide.update(turn).arrived, isFalse);
    expect(guide.update(start).arrived, isTrue);
  });
  test('distanza, direzione e tile', () {
    const a = LatLng(40, 14), b = LatLng(41, 14);
    expect(distanceM(a, b), closeTo(111195, 5));
    expect(bearingDeg(a, b), closeTo(0, .01));
    final t = tileAt(const LatLng(40.93, 14.70), 15);
    final x = 14.70 * mercatorMax / 180;
    expect(t.bbox3857[0] <= x && x < t.bbox3857[2], isTrue);
  });

  test('da fermi la direzione resta l\'ultima valida', () {
    expect(nextHeading(90, 200, 0.2), 90);
    expect(nextHeading(90, 200, 5), 200);
    expect(nextHeading(null, 10, 0), isNull);
  });

  test('quota: sul livello del mare anche se il telefono non la fornisce', () {
    final base = {'lat': 41.0, 'lon': 14.0, 'alt': 1003.0, 'time': 0};
    expect(GpsFix.fromMap({...base, 'msl': 954.8}).altitudeM, 954.8);
    expect(GpsFix.fromMap(base).altitudeM, 955);
    expect(GpsFix.fromMap({...base, 'alt': null}).altitudeM, isNull);
  });

  test('segui traccia: avviso solo dopo due punti fuori percorso', () {
    final f = Follower(const [LatLng(41, 14), LatLng(41.01, 14)]);
    final t0 = DateTime(2026);
    expect(f.update(const LatLng(41.001, 14), now: t0).offTrack, isFalse);
    expect(f.update(const LatLng(41.002, 14.002), now: t0).alert, isFalse);
    expect(f.update(const LatLng(41.002, 14.002), now: t0).alert, isTrue);
    expect(f.update(const LatLng(41.002, 14.002), now: t0).alert, isFalse);
    expect(f.update(const LatLng(41.003, 14), now: t0).backOn, isTrue);
  });

  test('GPX: scrittura e rilettura', () {
    final d = parseGpx(
      writeGpx(
        const GpxData(
          name: 'Giro',
          tracks: [
            (
              name: 'A & B',
              points: [
                TrackPoint(LatLng(41, 14), ele: 900),
                TrackPoint(LatLng(41.1, 14.1)),
              ],
            ),
          ],
          waypoints: [GpxWaypoint(LatLng(41, 14), 'Guado')],
        ),
      ),
    );
    expect(d.tracks.single.name, 'A & B');
    expect(d.tracks.single.points.first.ele, 900);
    expect(d.waypoints.single.name, 'Guado');
    expect(() => parseGpx('<html/>'), throwsFormatException);
  });
}
