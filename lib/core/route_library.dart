import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'geo.dart';
import 'gpx.dart';
import 'route_plan.dart';

class SavedRoute {
  SavedRoute(this.id, this.plan, this.modified);
  final String id;
  final Plan plan;
  final DateTime modified;
  late final positions = plan.points
      .map((point) => point.pos)
      .toList(growable: false);
  late final km = (lengthM(positions) / 1000).toStringAsFixed(2);
}

typedef _LoadResult = ({List<SavedRoute> routes, int errors});

_LoadResult _readLibrary(String path) {
  final dir = Directory(path);
  final routes = <SavedRoute>[];
  var errors = 0;
  if (dir.existsSync()) {
    for (final file in dir.listSync(followLinks: false).whereType<File>()) {
      if (!file.path.endsWith('.gpx')) continue;
      try {
        final route = readPlans(file.readAsStringSync()).single;
        routes.add(
          SavedRoute(
            p.basenameWithoutExtension(file.path),
            route,
            file.lastModifiedSync(),
          ),
        );
      } catch (_) {
        // Una traccia danneggiata non deve bloccare le altre.
        errors++;
      }
    }
  }
  routes.sort((a, b) => b.modified.compareTo(a.modified));
  return (routes: routes, errors: errors);
}

/// Ogni file è indipendente dai GPX esterni scelti dall'utente.
class RouteLibrary {
  RouteLibrary(this.directory, this.prefs);
  final Directory directory;
  final SharedPreferences prefs;
  static const _visibleKey = 'visibleRoute';
  final _items = <SavedRoute>[];
  List<SavedRoute> get items => List.unmodifiable(_items);
  int errors = 0;
  SavedRoute? visible;

  Future<void> load() async {
    try {
      final result = await compute(_readLibrary, directory.path);
      _items
        ..clear()
        ..addAll(result.routes);
      errors = result.errors;
      visible = _items
          .where((r) => r.id == prefs.getString(_visibleKey))
          .firstOrNull;
    } on FileSystemException {
      errors = 1;
    }
  }

  void show(SavedRoute? route) {
    visible = route;
    if (route == null) {
      prefs.remove(_visibleKey);
    } else {
      prefs.setString(_visibleKey, route.id);
    }
  }

  File _file(String id) => File(p.join(directory.path, '$id.gpx'));

  Future<SavedRoute> save(Plan plan, {SavedRoute? original}) async {
    final name = plan.name.trim();
    if (name.isEmpty || plan.points.length < 2) {
      throw const FormatException('Servono un nome e almeno due punti.');
    }
    if (_items.any(
      (r) =>
          r.id != original?.id &&
          r.plan.name.toLowerCase() == name.toLowerCase(),
    )) {
      throw const FormatException('Nome già utilizzato. Scegline un altro.');
    }
    await directory.create(recursive: true);
    final id = original?.id ?? DateTime.now().microsecondsSinceEpoch.toString();
    final file = _file(id);
    final route = SavedRoute(id, (
      name: name,
      points: List.unmodifiable(plan.points),
    ), DateTime.now());
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(
      writeGpx(GpxData(name: name, tracks: [route.plan])),
      flush: true,
    );
    await temp.rename(file.path);
    _items.removeWhere((r) => r.id == id);
    _items.insert(0, route);
    if (visible?.id == id) visible = route;
    return route;
  }

  Future<void> delete(SavedRoute route) async {
    await _file(route.id).delete();
    _items.removeWhere((r) => r.id == route.id);
    if (visible?.id == route.id) show(null);
  }
}
