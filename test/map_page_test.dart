import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:ienemaps/core/geo.dart';
import 'package:ienemaps/core/route_library.dart';
import 'package:ienemaps/map/map_source.dart';
import 'package:ienemaps/gps/gps_controller.dart';
import 'package:ienemaps/main.dart';
import 'package:ienemaps/map/names.dart';
import 'package:ienemaps/map/poi.dart';
import 'package:ienemaps/map/tile_store.dart';
import 'package:ienemaps/ui/map_page.dart';
import 'package:ienemaps/ui/route_editor.dart';
import 'package:ienemaps/ui/point_panel.dart';
import 'package:ienemaps/zones/zone_manager.dart';
import 'package:ienemaps/zones/zone_editor.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EmptyStore extends TileStore {
  EmptyStore()
    : super(
        Directory('/inesistente'),
        client: MockClient((_) async => http.Response('', 404)),
      );
  @override
  Future<Uint8List?> readLocal(MapSource s, TileId t) async => null;
}

class FakeGps extends GpsController {
  GpsStatus s = GpsStatus.searching;
  GpsFix? f;
  double? h;
  @override
  GpsStatus get status => s;
  @override
  GpsFix? get fix => f;
  @override
  double? get heading => h;
  @override
  Future<void> start({bool ask = true}) async {}
  @override
  void stop() {}
  void emit(LatLng p, double heading) {
    s = GpsStatus.active;
    h = heading;
    f = GpsFix(
      pos: p,
      accuracyM: 5,
      speedMs: 10,
      altitudeM: 1003,
      time: DateTime(2026),
    );
    notifyListeners();
  }
}

void main() {
  testWidgets('zoom e rotazione a due dita senza pulsanti e sgancio dal GPS', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => null,
    );
    SharedPreferences.setMockInitialValues({});
    final gps = FakeGps();
    final store = EmptyStore();
    await tester.pumpWidget(
      IeneMaps(
        home: MapPage(
          routes: RouteLibrary(
            Directory("/inesistente/routes"),
            await SharedPreferences.getInstance(),
          ),
          store: store,
          zones: ZoneManager(store, File('/inesistente/zones.json')),
          prefs: await SharedPreferences.getInstance(),
          gps: gps,
        ),
      ),
    );
    await tester.pump();
    MapCamera cam() =>
        MapCamera.of(tester.element(find.byType(TileLayer).first));
    expect(find.bySemanticsLabel('Ingrandisci'), findsNothing);
    expect(find.bySemanticsLabel('Riduci'), findsNothing);
    gps.emit(const LatLng(41, 14.5), 30);
    await tester.pump();
    final start = cam().zoom;
    final left = await tester.startGesture(const Offset(135, 350), pointer: 1);
    final right = await tester.startGesture(const Offset(255, 350), pointer: 2);
    for (var i = 1; i <= 8; i++) {
      await left.moveTo(Offset(135 - i * 4, 350 - i * 9));
      await right.moveTo(Offset(255 + i * 4, 350 + i * 9));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await left.up();
    await right.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(cam().zoom, greaterThan(start));
    final angle = cam().rotation;
    expect(angle.abs(), greaterThan(10));
    gps.emit(const LatLng(41.01, 14.51), 80);
    await tester.pump();
    expect(cam().rotation, closeTo(angle, .01));
    expect(find.bySemanticsLabel('Centra sulla posizione'), findsOneWidget);
    const rect = Rect.fromLTWH(30, 80, 300, 340);
    final bounds = frameBounds(cam(), rect);
    for (final corner in [
      rect.topLeft,
      rect.topRight,
      rect.bottomLeft,
      rect.bottomRight,
    ]) {
      final p = cam().screenOffsetToLatLng(corner);
      expect(p.latitude, inInclusiveRange(bounds.south, bounds.north));
      expect(p.longitude, inInclusiveRange(bounds.west, bounds.east));
    }
    await tester.tap(find.bySemanticsLabel('Centra sulla posizione'));
    await tester.pump();
    expect(cam().rotation, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets(
    'cerca, mostra e nasconde un percorso salvato senza modificarlo',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (_) async => null,
      );
      SharedPreferences.setMockInitialValues({});
      final gps = FakeGps();
      final store = EmptyStore();
      final dir = Directory.systemTemp.createTempSync('mappa-percorsi');
      addTearDown(() => dir.deleteSync(recursive: true));
      final prefs = await SharedPreferences.getInstance();
      final library = RouteLibrary(dir, prefs);
      await tester.runAsync(() async {
        await library.save((
          name: 'Monte',
          points: const [
            TrackPoint(LatLng(40.9, 14.7)),
            TrackPoint(LatLng(40.91, 14.72)),
          ],
        ));
      });
      library.show(library.items.single);
      await tester.pumpWidget(
        IeneMaps(
          home: MapPage(
            routes: library,
            store: store,
            zones: ZoneManager(store, File('/inesistente/zones.json')),
            prefs: prefs,
            gps: gps,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Monte'), findsOneWidget);
      final camera = MapCamera.of(tester.element(find.byType(TileLayer).first));
      expect(
        library.visible!.positions.every(camera.visibleBounds.contains),
        isTrue,
      );
      await tester.tap(find.byTooltip('Nascondi percorso'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Percorsi'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'lago');
      await tester.pump();
      expect(find.text('Nessun percorso trovato.'), findsOneWidget);
      await tester.enterText(find.byType(EditableText), 'MON');
      await tester.pump();
      await tester.tap(find.text('Mostra sulla mappa'));
      await tester.pumpAndSettle();
      expect(find.text('Monte'), findsOneWidget);
      expect(
        tester.widget<RouteLayer>(find.byType(RouteLayer)).editing,
        isFalse,
      );
      expect(library.visible, library.items.single);
      await tester.tap(find.bySemanticsLabel('Avvia guida'));
      await tester.pump();
      expect(find.text('In attesa di GPS preciso'), findsOneWidget);
      gps.emit(const LatLng(40.9, 14.7), 45);
      await tester.pump();
      expect(find.textContaining('rimasti · 0%'), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        gps.emit(const LatLng(40.91, 14.7), 45);
        await tester.pump();
        expect(
          find.textContaining('Fuori traccia'),
          i == 0 ? findsNothing : findsOneWidget,
        );
      }
      gps.emit(const LatLng(40.905, 14.71), 45);
      await tester.pump();
      expect(find.text('Rientrato in traccia'), findsOneWidget);
      gps.emit(const LatLng(40.91, 14.72), 45);
      await tester.pump();
      expect(find.text('Arrivo raggiunto'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Termina guida'));
      await tester.pump();
      await tester.tap(find.text('Monte'));
      await tester.pump();
      await tester.tap(find.byTooltip('Nascondi percorso'));
      await tester.pumpAndSettle();
      expect(find.byType(RouteLayer), findsNothing);
      expect(library.visible, isNull);
      expect(library.items, hasLength(1));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    },
  );

  testWidgets('crea e modifica un percorso sulla mappa', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => null,
    );
    SharedPreferences.setMockInitialValues({});
    final gps = FakeGps();
    final store = EmptyStore();
    await tester.pumpWidget(
      IeneMaps(
        home: MapPage(
          routes: RouteLibrary(
            Directory("/inesistente/routes"),
            await SharedPreferences.getInstance(),
          ),
          store: store,
          zones: ZoneManager(store, File('/inesistente/zones.json')),
          prefs: await SharedPreferences.getInstance(),
          gps: gps,
        ),
      ),
    );
    await tester.pump();
    Future<void> tap(Offset at) async {
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
    }

    await tester.tap(find.bySemanticsLabel('Percorsi'));
    await tester.pumpAndSettle();
    expect(find.text('I miei percorsi'), findsOneWidget);
    await tester.tap(find.text('Nuovo percorso'));
    await tester.pumpAndSettle();
    await tap(const Offset(100, 300));
    await tap(const Offset(230, 400));
    expect(find.bySemanticsLabel('Esporta GPX'), findsOneWidget);
    await tap(const Offset(100, 300));
    await tester.tap(find.bySemanticsLabel('Elimina punto'));
    await tester.pump();
    expect(find.bySemanticsLabel('Esporta GPX'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Annulla modifica'));
    await tester.pump();
    expect(find.bySemanticsLabel('Esporta GPX'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Profilo altimetrico'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.textContaining('Quote insufficienti'), findsOneWidget);
    await tester.tap(find.text('Chiudi'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Chiudi percorsi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scarta'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Percorsi'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('segue il GPS e orienta la mappa alla marcia', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => null,
    );
    SharedPreferences.setMockInitialValues({});
    final gps = FakeGps();
    final store = TileStore(
      Directory('/inesistente'),
      client: MockClient((_) async => http.Response('', 404)),
    );
    await tester.pumpWidget(
      IeneMaps(
        home: MapPage(
          routes: RouteLibrary(
            Directory("/inesistente/routes"),
            await SharedPreferences.getInstance(),
          ),
          store: store,
          zones: ZoneManager(store, File('/inesistente/zones.json')),
          prefs: await SharedPreferences.getInstance(),
          gps: gps,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Ricerca satelliti…'), findsOneWidget);

    const me = LatLng(41.0, 14.5);
    gps.emit(me, 90);
    await tester.pump();
    MapCamera cam() => MapCamera.of(tester.element(find.byType(MarkerLayer)));
    expect(cam().center.latitude, closeTo(me.latitude, 1e-6));
    expect(find.text('36'), findsOneWidget);
    expect(find.text('1003'), findsOneWidget);

    // Marcia verso est: l'est deve stare in alto, il pilota in basso.
    await tester.tap(find.bySemanticsLabel('Orienta secondo la marcia'));
    await tester.pump();
    final rider = cam().latLngToScreenOffset(me);
    final ahead = cam().latLngToScreenOffset(const LatLng(41.0, 14.502));
    final size = cam().nonRotatedSize;
    expect(ahead.dx, closeTo(rider.dx, 1));
    expect(ahead.dy, lessThan(rider.dy - 20));
    expect(rider.dx, closeTo(size.width / 2, 1));
    expect(rider.dy, closeTo(size.height * .7, 2));

    // Trascinando si esce dall'inseguimento.
    await tester.drag(find.byType(FlutterMap), const Offset(80, 80));
    await tester.pump();
    expect(find.bySemanticsLabel('Centra sulla posizione'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('punti di interesse, punto scelto e copia delle coordinate', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (c) async {
        if (c.method == 'Clipboard.setData') {
          copied = (c.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    SharedPreferences.setMockInitialValues({'lat': 41.0, 'lon': 14.5});
    final store = TileStore(
      Directory('/inesistente'),
      client: MockClient((_) async => http.Response('', 404)),
    );
    final gps = FakeGps();
    await tester.pumpWidget(
      IeneMaps(
        home: MapPage(
          routes: RouteLibrary(
            Directory("/inesistente/routes"),
            await SharedPreferences.getInstance(),
          ),
          store: store,
          zones: ZoneManager(store, File('/inesistente/zones.json')),
          prefs: await SharedPreferences.getInstance(),
          gps: gps,
          pois: const [Poi(PoiKind.spring, LatLng(41.0, 14.5))],
          names: const [PlaceName('Paese', LatLng(41.0, 14.6), PlaceKind.town)],
        ),
      ),
    );
    await tester.pump();
    final centre = tester.getCenter(find.byType(FlutterMap));

    // Un tocco a vuoto non apre nulla, sul simbolo apre la scheda.
    await tester.tapAt(centre + const Offset(0, -150));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PointPanel), findsNothing);
    await tester.tapAt(centre);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Sorgente'), findsOneWidget);
    // Il simbolo c'è già: un anello, non un secondo segnaposto.
    expect(find.byType(PoiRing), findsOneWidget);
    expect(find.byType(PointPin), findsNothing);
    expect(
      tester.getCenter(find.byType(PoiRing)),
      within(distance: 1, from: centre),
    );
    expect(find.text('41.000000, 14.500000'), findsOneWidget);
    expect(find.text('8,4 km da Paese'), findsOneWidget);
    await tester.tap(find.text('Copia coordinate'));
    await tester.pump();
    expect(copied, '41.000000, 14.500000');
    expect(find.text('Coordinate copiate'), findsOneWidget);

    // Pressione lunga: punto qualsiasi, con distanza dalla posizione.
    gps.emit(const LatLng(41.0, 14.5), 0);
    await tester.pump(const Duration(seconds: 1));
    await tester.longPressAt(centre + const Offset(0, -150));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Punto selezionato'), findsOneWidget);
    expect(find.byType(PoiRing), findsNothing);
    expect(
      tester.getRect(find.byType(PointPin)).bottomCenter,
      within(distance: 1, from: centre + const Offset(0, -150)),
    );
    // Col tasto destro altrove il segnaposto si sposta, non si duplica.
    await tester.tapAt(
      centre + const Offset(-60, -200),
      buttons: kSecondaryButton,
    );
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.getRect(find.byType(PointPin)).bottomCenter,
      within(distance: 1, from: centre + const Offset(-60, -200)),
    );
    expect(find.textContaining('verso nord'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Chiudi'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PointPanel), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
