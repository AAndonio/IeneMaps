import 'package:latlong2/latlong.dart';

import '../core/geo.dart';
import '../core/tiff.dart';
import 'map_source.dart';
import 'tile_store.dart';

/// Quota del terreno dal modello a 5 m della Regione.
class Elevation {
  Elevation(this.store);
  final TileStore store;

  static const _keep = 32;
  final _grids = <TileId, HeightGrid>{};

  /// Null sul mare o fuori regione. Lancia [TileException] se il dato non è
  /// salvato e la rete non risponde.
  Future<double?> at(LatLng p) async {
    final t = tileAt(p, elevationZoom);
    final HeightGrid g;
    try {
      g =
          _grids.remove(t) ??
          decodeHeightTiff(await store.get(MapSource.elevation, t));
    } on TileException catch (e) {
      if (e.missing) return null;
      rethrow;
    } on FormatException catch (e) {
      throw TileException('quote illeggibili: ${e.message}');
    }
    _grids[t] = g; // in coda: le meno usate escono per prime
    if (_grids.length > _keep) _grids.remove(_grids.keys.first);
    final c = tileCoord(p, elevationZoom);
    return g.at((c.x - t.x) * g.width - .5, (c.y - t.y) * g.height - .5);
  }
}
