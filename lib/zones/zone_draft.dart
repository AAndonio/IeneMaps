import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../core/geo.dart';
import '../map/comuni.dart';
import '../map/names.dart';
import 'area.dart';
import 'zone.dart';

enum DraftMode { box, comuni }

/// Zona in corso di definizione.
class ZoneDraft extends ChangeNotifier {
  ZoneDraft(this.comuni, this.names);
  final List<Comune> comuni;
  final List<PlaceName> names;

  /// Oltre questa superficie il download richiederebbe molte ore.
  static const maxKm2 = 3000;

  DraftMode mode = DraftMode.box;
  OrthoDetail ortho = OrthoDetail.normal;
  GeoBox? box;

  /// Indici dei comuni scelti, nell'ordine di selezione.
  final selected = <int>{};
  final _cells = <int, Set<TileId>>{};

  void update(VoidCallback f) {
    f();
    _area = null;
    notifyListeners();
  }

  void toggle(int i) => update(() {
    if (!selected.remove(i)) selected.add(i);
  });

  void toggleAt(LatLng p) {
    final i = comuni.indexWhere((c) => c.contains(p));
    if (i >= 0) toggle(i);
  }

  void addNeighbours() => update(() {
    for (final i in selected.toList()) {
      selected.addAll(comuni[i].neighbours);
    }
  });

  bool get tooLarge =>
      mode == DraftMode.box && (box?.areaKm2 ?? 0) > maxKm2 ||
      (area?.areaKm2 ?? 0) > maxKm2;

  ZoneArea? _area;
  ZoneArea? get area {
    if (_area != null) return _area;
    final Set<TileId> cells;
    if (mode == DraftMode.box) {
      final b = box;
      if (b == null || b.areaKm2 > maxKm2) return null;
      cells = cellsOfBox(b);
    } else {
      cells = {
        for (final i in selected)
          ...(_cells[i] ??= cellsOfRings(comuni[i].rings)),
      };
    }
    return cells.isEmpty ? null : _area = ZoneArea(cells);
  }

  String get name {
    if (mode == DraftMode.comuni) {
      if (selected.isEmpty) return '';
      final first = comuni[selected.first].name;
      final n = selected.length - 1;
      return switch (n) {
        0 => first,
        1 => '$first e ${comuni[selected.last].name}',
        _ => '$first e altri $n comuni',
      };
    }
    final b = box;
    if (b == null) return 'Zona';
    final c = LatLng((b.south + b.north) / 2, (b.west + b.east) / 2);
    PlaceName? best;
    var d = double.infinity;
    for (final n in names) {
      if (n.kind.index > PlaceKind.town.index) continue;
      final m = distanceM(c, n.pos);
      if (m < d) (best, d) = (n, m);
    }
    return best == null ? 'Zona' : 'Zona di ${best.name}';
  }

  Zone build(DateTime now) => Zone(
    id: '${now.microsecondsSinceEpoch}',
    name: name,
    area: area!,
    box: mode == DraftMode.box ? box : null,
    comuni: mode == DraftMode.comuni
        ? [for (final i in selected) comuni[i].code]
        : const [],
    ortho: ortho,
    created: now,
  );
}
