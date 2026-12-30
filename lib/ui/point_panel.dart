import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../core/geo.dart';
import '../map/elevation.dart';
import '../map/names.dart';
import '../map/poi.dart';

/// Punto scelto sulla mappa.
class SelectedPoint {
  const SelectedPoint(this.pos, {this.poi, this.mine = false});
  final LatLng pos;
  final Poi? poi;

  /// Vero se è la posizione di chi guida.
  final bool mine;

  String get title =>
      mine ? 'La tua posizione' : poi?.kind.label ?? 'Punto selezionato';
}

/// Gradi decimali, il formato accettato da tutte le app di mappe.
String formatCoordinates(LatLng p) =>
    '${p.latitude.toStringAsFixed(6)}, ${p.longitude.toStringAsFixed(6)}';

String formatDistance(double m) => m < 1000
    ? '${(m / 10).round() * 10} m'
    : '${(m / 1000).toStringAsFixed(m < 10000 ? 1 : 0).replaceFirst('.', ',')}'
          ' km';

String compass(double deg) => const [
  'nord', 'nord-est', 'est', 'sud-est', //
  'sud', 'sud-ovest', 'ovest', 'nord-ovest',
][((deg % 360) / 45).round() % 8];

/// Località più vicina, per capire a colpo d'occhio dove si trova un punto.
String? describePlace(LatLng p, List<PlaceName> names) {
  PlaceName? best;
  var d = 20000.0;
  for (final n in names) {
    final m = distanceM(p, n.pos);
    if (m < d) (best, d) = (n, m);
  }
  if (best == null) return null;
  return d < 300 ? best.name : '${formatDistance(d)} da ${best.name}';
}

/// Dati del punto scelto e copia delle coordinate.
class PointPanel extends StatefulWidget {
  const PointPanel({
    super.key,
    required this.point,
    required this.elevation,
    required this.names,
    required this.me,
    required this.onClose,
  });
  final SelectedPoint point;
  final Elevation elevation;
  final List<PlaceName> names;

  /// Posizione attuale, se nota.
  final LatLng? me;
  final VoidCallback onClose;

  @override
  State<PointPanel> createState() => _PointPanelState();
}

class _PointPanelState extends State<PointPanel> {
  late Future<double?> _ele;
  String? _place;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PointPanel old) {
    super.didUpdateWidget(old);
    if (old.point.pos != widget.point.pos) _load();
  }

  void _load() {
    _copied = false;
    _ele = widget.elevation.at(widget.point.pos);
    _place = describePlace(widget.point.pos, widget.names);
  }

  Future<void> _copy() async {
    await Clipboard.setData(
      ClipboardData(text: formatCoordinates(widget.point.pos)),
    );
    await HapticFeedback.mediumImpact();
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.point;
    final me = widget.me;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (p.poi case final poi?) ...[
                  Icon(poi.kind.icon, size: 28),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    p.title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Chiudi',
                  iconSize: 32,
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              formatCoordinates(p.pos),
              style: const TextStyle(
                fontSize: 21,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 4),
            FutureBuilder(
              future: _ele,
              builder: (_, s) => Text(
                s.connectionState != ConnectionState.done
                    ? 'Quota…'
                    : s.hasError
                    ? 'Quota non disponibile senza rete'
                    : s.data == null
                    ? 'Quota assente in questo punto'
                    : 'Quota ${s.data!.round()} m',
                style: const TextStyle(fontSize: 18),
              ),
            ),
            if (_place case final place?)
              Text(place, style: const TextStyle(fontSize: 16)),
            if (me != null && !p.mine)
              Text(
                '${formatDistance(distanceM(me, p.pos))} da te in linea '
                'd\'aria, verso ${compass(bearingDeg(me, p.pos))}',
                style: const TextStyle(fontSize: 16),
              ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: SizedBox(
                width: double.infinity,
                height: 60,
                child: FilledButton.icon(
                  onPressed: _copy,
                  icon: Icon(_copied ? Icons.check : Icons.copy, size: 28),
                  label: Text(
                    _copied ? 'Coordinate copiate' : 'Copia coordinate',
                    style: const TextStyle(fontSize: 19),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
