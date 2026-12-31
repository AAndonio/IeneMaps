import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Conserva l'ordine di precedenza dell'elenco regionale. La selezione
/// esatta e le collisioni si calcolano ancora a ogni fotogramma.
class Nearby<T> {
  Nearby(this.position);
  final LatLng Function(T) position;
  List<T>? _source;
  LatLngBounds? _area;
  late List<T> _items;

  List<T> candidates(List<T> source, LatLngBounds view) {
    final area = _area;
    final h = view.north - view.south, w = view.east - view.west;
    if (identical(_source, source) &&
        area != null &&
        area.containsBounds(view) &&
        area.north - area.south <= 4 * h &&
        area.east - area.west <= 4 * w) {
      return _items;
    }
    final expanded = LatLngBounds(
      LatLng(
        (view.south - h / 2).clamp(-90, 90),
        (view.west - w / 2).clamp(-180, 180),
      ),
      LatLng(
        (view.north + h / 2).clamp(-90, 90),
        (view.east + w / 2).clamp(-180, 180),
      ),
    );
    _source = source;
    _area = expanded;
    return _items = [
      for (final entry in source)
        if (expanded.contains(position(entry))) entry,
    ];
  }
}
