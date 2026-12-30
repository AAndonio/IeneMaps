import '../core/geo.dart';
import '../map/map_source.dart';
import '../map/trails.dart';
import 'area.dart';

/// Dettaglio dell'ortofoto da scaricare.
enum OrthoDetail {
  none('No', 0),
  normal('Normale', 17),
  high('Alto', 18);

  const OrthoDetail(this.label, this.maxZoom);
  final String label;
  final int maxZoom;
}

enum ZoneStatus {
  queued,
  downloading,

  /// Rete o portale non rispondono: riprende da sola.
  waiting,
  paused,
  storageError,

  /// Finita, ma il portale non ha fornito alcuni riquadri.
  incomplete,
  complete,
}

/// Velocità prudente del portale, per sorgente: misurate fino a 40 tile/s.
const tilesPerSecond = 15;

/// Peso medio misurato (KB) per livello, dal 13 in su.
const _ctrKb = {13: 170, 14: 120, 15: 66, 16: 34, 17: 17};
const _orthoKb = 15, _reliefKb = 80, _trailsKb = 330, _elevationKb = 60;

class Zone {
  Zone({
    required this.id,
    required this.name,
    required this.area,
    this.box,
    this.comuni = const [],
    required this.ortho,
    required this.created,
    this.status = ZoneStatus.queued,
    this.done = 0,
    this.bytes = 0,
    this.missing = 0,
  });

  final String id;
  String name;
  final ZoneArea area;

  /// Come è stata scelta la zona, per disegnarne il contorno: un riquadro
  /// oppure un elenco di codici ISTAT.
  final GeoBox? box;
  final List<int> comuni;
  final OrthoDetail ortho;
  final DateTime created;
  ZoneStatus status;
  int done, bytes, missing;

  /// Livelli da scaricare per ogni sorgente.
  static Map<MapSource, (int, int)> levels(OrthoDetail o) => {
    MapSource.relief: (8, 12),
    MapSource.trails: (trailCellZoom, trailCellZoom),
    MapSource.elevation: (elevationZoom, elevationZoom),
    MapSource.ctr: (13, 17),
    if (o != OrthoDetail.none) MapSource.ortho: (8, o.maxZoom),
  };

  late final int total = tileTotal(area, ortho);

  static int tileTotal(ZoneArea a, OrthoDetail o) {
    var n = 0;
    for (final l in levels(o).values) {
      for (var z = l.$1; z <= l.$2; z++) {
        n += a.count(z);
      }
    }
    return n;
  }

  static int estimateBytes(ZoneArea a, OrthoDetail o) {
    var kb = 0;
    levels(o).forEach((s, l) {
      for (var z = l.$1; z <= l.$2; z++) {
        kb +=
            a.count(z) *
            switch (s) {
              MapSource.ctr => _ctrKb[z]!,
              MapSource.ortho => _orthoKb,
              MapSource.relief => _reliefKb,
              MapSource.trails => _trailsKb,
              MapSource.elevation => _elevationKb,
            };
      }
    });
    return kb * 1024;
  }

  /// Le sorgenti si scaricano in parallelo: conta la più lunga.
  static Duration estimateTime(ZoneArea a, OrthoDetail o) {
    var most = 0;
    for (final l in levels(o).values) {
      var n = 0;
      for (var z = l.$1; z <= l.$2; z++) {
        n += a.count(z);
      }
      if (n > most) most = n;
    }
    return Duration(seconds: most ~/ tilesPerSecond);
  }

  /// Dal generale al dettaglio: anche a metà la zona è già utilizzabile.
  Iterable<TileId> tiles(MapSource s) sync* {
    final l = levels(ortho)[s];
    if (l == null) return;
    for (var z = l.$1; z <= l.$2; z++) {
      yield* area.tiles(z);
    }
  }

  /// Vero se la zona ha bisogno di questa tile.
  bool covers(MapSource s, TileId t) {
    final l = levels(ortho)[s];
    if (l == null) return false;
    // I tracciati fitti sono salvati anche in sottocelle.
    if (s == MapSource.trails && t.z > trailCellZoom) {
      t = t.ancestor(t.z - trailCellZoom);
    }
    return t.z >= l.$1 && t.z <= l.$2 && area.covers(t);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'cells': area.toJson(),
    'box': box?.toJson(),
    'comuni': comuni,
    'ortho': ortho.name,
    'created': created.toIso8601String(),
    'status': status.name,
    'done': done,
    'bytes': bytes,
    'missing': missing,
  };

  factory Zone.fromJson(Map<String, dynamic> j) => Zone(
    id: j['id'] as String,
    name: j['name'] as String,
    area: ZoneArea.fromJson(j['cells'] as List<dynamic>),
    box: j['box'] == null ? null : GeoBox.fromJson(j['box'] as List<dynamic>),
    comuni: (j['comuni'] as List<dynamic>).cast(),
    ortho: OrthoDetail.values.byName(j['ortho'] as String),
    created: DateTime.parse(j['created'] as String),
    status: ZoneStatus.values.byName(j['status'] as String),
    done: j['done'] as int,
    bytes: j['bytes'] as int,
    missing: j['missing'] as int,
  );
}
