import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/route_library.dart';
import 'gps/gps_controller.dart';
import 'map/comuni.dart';
import 'map/names.dart';
import 'map/poi.dart';
import 'map/tile_store.dart';
import 'ui/map_page.dart';
import 'zones/zone_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final support = await getApplicationSupportDirectory();
  final prefs = await SharedPreferences.getInstance();
  final names = await loadPlaceNames(rootBundle);
  final pois = await loadPois(rootBundle);
  final comuni = await loadComuni(rootBundle);
  final store = TileStore(Directory(p.join(support.path, 'tiles')));
  final zones = ZoneManager(store, File(p.join(support.path, 'zones.json')));
  await zones.load();
  final routes = RouteLibrary(Directory(p.join(support.path, "routes")), prefs);
  await routes.load();
  runApp(
    LeIeneMaps(
      home: MapPage(
        store: store,
        routes: routes,
        zones: zones,
        comuni: comuni,
        pois: pois,
        prefs: prefs,
        gps: GpsController(),
        names: names,
      ),
    ),
  );
}

class LeIeneMaps extends StatelessWidget {
  const LeIeneMaps({super.key, required this.home});
  final Widget home;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Le iene maps',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFFFB300),
        brightness: Brightness.dark,
      ),
    ),
    home: home,
  );
}
