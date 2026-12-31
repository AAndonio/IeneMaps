import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';

import '../core/geo.dart';
import '../map/comuni.dart';
import 'format.dart';
import 'zone.dart';
import 'zone_draft.dart';

/// Il rettangolo geografico deve coprire tutti gli angoli anche dopo una rotazione.
GeoBox frameBounds(MapCamera camera, Rect frame) {
  final b = LatLngBounds.fromPoints([
    for (final corner in [
      frame.topLeft,
      frame.topRight,
      frame.bottomLeft,
      frame.bottomRight,
    ])
      camera.screenOffsetToLatLng(corner),
  ]);
  return GeoBox(b.south, b.west, b.north, b.east);
}

/// Pannello per definire una zona, sopra la mappa.
class ZoneEditor extends StatefulWidget {
  const ZoneEditor({
    super.key,
    required this.draft,
    required this.map,
    required this.onCancel,
    required this.onCreate,
  });
  final ZoneDraft draft;
  final MapController map;
  final VoidCallback onCancel;
  final ValueChanged<Zone> onCreate;

  @override
  State<ZoneEditor> createState() => _ZoneEditorState();
}

class _ZoneEditorState extends State<ZoneEditor> {
  late final StreamSubscription<MapEvent> _sub;
  Rect _frame = Rect.zero;
  ZoneDraft get _draft => widget.draft;

  @override
  void initState() {
    super.initState();
    _sub = widget.map.mapEventStream.listen((_) => _syncBox());
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  /// Il riquadro è fermo sullo schermo: è la mappa a scorrere sotto.
  void _syncBox() {
    if (_draft.mode != DraftMode.box || _frame.isEmpty || !mounted) return;
    final box = frameBounds(widget.map.camera, _frame);
    _draft.update(() => _draft.box = box);
  }

  Future<void> _search() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: .85,
        child: ComuniPicker(draft: _draft),
      ),
    );
    _showSelection();
  }

  void _showSelection() {
    if (_draft.selected.isEmpty || !mounted) return;
    widget.map.fitCamera(
      CameraFit.coordinates(
        coordinates: [
          for (final i in _draft.selected) ...[
            LatLng(_draft.comuni[i].box.south, _draft.comuni[i].box.west),
            LatLng(_draft.comuni[i].box.north, _draft.comuni[i].box.east),
          ],
        ],
        padding: EdgeInsets.fromLTRB(
          _frame.left,
          _frame.top,
          MediaQuery.sizeOf(context).width - _frame.right,
          MediaQuery.sizeOf(context).height - _frame.bottom,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth > 800;
        final frame = wide
            ? Rect.fromLTRB(
                460,
                pad.top + 24,
                c.maxWidth - 24,
                c.maxHeight - 40,
              )
            : Rect.fromLTRB(
                20,
                pad.top + 20,
                c.maxWidth - 20,
                c.maxHeight - 380 - pad.bottom,
              );
        if (frame != _frame) {
          _frame = frame;
          WidgetsBinding.instance.addPostFrameCallback((_) => _syncBox());
        }
        return ListenableBuilder(
          listenable: _draft,
          builder: (context, _) => Stack(
            children: [
              if (_draft.mode == DraftMode.box)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _FramePainter(frame)),
                  ),
                ),
              Align(
                alignment: wide ? Alignment.centerLeft : Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(8, 8, 8, 8 + pad.bottom),
                    child: _panel(context),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _panel(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<DraftMode>(
              segments: const [
                ButtonSegment(
                  value: DraftMode.box,
                  label: Text('Riquadro'),
                  icon: Icon(Icons.crop_free),
                ),
                ButtonSegment(
                  value: DraftMode.comuni,
                  label: Text('Comuni'),
                  icon: Icon(Icons.location_city),
                ),
              ],
              selected: {_draft.mode},
              onSelectionChanged: (s) {
                _draft.update(() => _draft.mode = s.first);
                _syncBox();
              },
            ),
            const SizedBox(height: 10),
            if (_draft.mode == DraftMode.box)
              const Text('Sposta e ingrandisci la mappa sotto il riquadro.')
            else ...[
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _search,
                      icon: const Icon(Icons.search),
                      label: const Text('Cerca'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _draft.selected.isEmpty
                          ? null
                          : () {
                              _draft.addNeighbours();
                              _showSelection();
                            },
                      icon: const Icon(Icons.add),
                      label: const Text('Confinanti'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                _draft.selected.isEmpty
                    ? 'Tocca i comuni sulla mappa oppure cercali per nome.'
                    : _draft.selected
                          .map((i) => _draft.comuni[i].name)
                          .join(', '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 10),
            DraftSummary(
              draft: _draft,
              onCancel: widget.onCancel,
              onCreate: widget.onCreate,
            ),
          ],
        ),
      ),
    );
  }
}

final _tall = ButtonStyle(
  minimumSize: WidgetStateProperty.all(const Size(0, 52)),
);

/// Dettaglio dell'ortofoto, peso previsto e conferma.
class DraftSummary extends StatelessWidget {
  const DraftSummary({
    super.key,
    required this.draft,
    required this.onCancel,
    required this.onCreate,
  });
  final ZoneDraft draft;
  final VoidCallback onCancel;
  final ValueChanged<Zone> onCreate;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: draft,
    builder: (context, _) {
      final a = draft.area;
      final ok = a != null && !draft.tooLarge;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text('Ortofoto'),
              const SizedBox(width: 12),
              Expanded(
                child: SegmentedButton<OrthoDetail>(
                  showSelectedIcon: false,
                  segments: [
                    for (final o in OrthoDetail.values)
                      ButtonSegment(value: o, label: Text(o.label)),
                  ],
                  selected: {draft.ortho},
                  onSelectionChanged: (s) =>
                      draft.update(() => draft.ortho = s.first),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            draft.tooLarge
                ? 'Zona troppo grande: massimo ${ZoneDraft.maxKm2} km²'
                : a == null
                ? 'Nessuna zona scelta'
                : '${a.areaKm2.round()} km² · circa '
                      '${formatBytes(Zone.estimateBytes(a, draft.ortho))} · '
                      '${formatDuration(Zone.estimateTime(a, draft.ortho))}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: _tall,
                  onPressed: onCancel,
                  child: const Text('Annulla'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  style: _tall,
                  onPressed: ok
                      ? () => onCreate(draft.build(DateTime.now()))
                      : null,
                  child: const Text('Scarica'),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}

/// Menu dei comuni con ricerca. Con [onCreate] è una pagina completa, da cui
/// si scarica direttamente; senza, serve solo a scegliere.
class ComuniPicker extends StatefulWidget {
  const ComuniPicker({super.key, required this.draft, this.onCreate});
  final ZoneDraft draft;
  final ValueChanged<Zone>? onCreate;
  @override
  State<ComuniPicker> createState() => _ComuniPickerState();
}

class _ComuniPickerState extends State<ComuniPicker> {
  var _query = '';
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  static String _plain(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[àá]'), 'a')
      .replaceAll(RegExp('[èé]'), 'e')
      .replaceAll('ì', 'i')
      .replaceAll('ò', 'o')
      .replaceAll('ù', 'u');

  @override
  Widget build(BuildContext context) {
    final d = widget.draft;
    final q = _plain(_query.trim());
    final hits = [
      for (var i = 0; i < d.comuni.length; i++)
        if (_plain(d.comuni[i].name).contains(q)) i,
    ];
    if (q.isEmpty) {
      // I già scelti in cima, per poterli rivedere e togliere.
      hits.sort((a, b) {
        final x = d.selected.contains(a) ? 0 : 1;
        final y = d.selected.contains(b) ? 0 : 1;
        return x != y ? x - y : a - b;
      });
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _text,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Nome del comune',
              border: const OutlineInputBorder(),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Cancella',
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() {
                        _text.clear();
                        _query = '';
                      }),
                    ),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  style: _tall,
                  onPressed: d.selected.isEmpty
                      ? null
                      : () => setState(() {
                          d.addNeighbours();
                          _text.clear();
                          _query = '';
                        }),
                  icon: const Icon(Icons.add),
                  label: const Text('Aggiungi confinanti'),
                ),
              ),
              const SizedBox(width: 8),
              if (widget.onCreate == null)
                FilledButton(
                  style: _tall,
                  onPressed: () => Navigator.pop(context),
                  child: Text('Fatto (${d.selected.length})'),
                )
              else
                OutlinedButton(
                  style: _tall,
                  onPressed: d.selected.isEmpty
                      ? null
                      : () => setState(() => d.update(d.selected.clear)),
                  child: Text('Togli tutti (${d.selected.length})'),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom,
            ),
            itemCount: hits.length,
            itemBuilder: (_, k) => CheckboxListTile(
              value: d.selected.contains(hits[k]),
              title: Text(
                d.comuni[hits[k]].name,
                style: const TextStyle(fontSize: 18),
              ),
              onChanged: (_) => setState(() => d.toggle(hits[k])),
            ),
          ),
        ),
        if (widget.onCreate case final create?)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: DraftSummary(
              draft: d,
              onCancel: () => Navigator.pop(context),
              onCreate: create,
            ),
          ),
      ],
    );
  }
}

/// Confini comunali durante la scelta; pieni quelli selezionati.
class ComuniLayer extends StatelessWidget {
  const ComuniLayer({super.key, required this.draft});
  final ZoneDraft draft;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: draft,
    builder: (_, _) => draft.mode != DraftMode.comuni
        ? const SizedBox.shrink()
        : PolygonLayer(
            polygons: [
              for (final (i, c) in draft.comuni.indexed)
                for (final r in c.rings)
                  Polygon(
                    points: r,
                    color: draft.selected.contains(i)
                        ? const Color(0x66FFB300)
                        : null,
                    borderColor: const Color(0xCC5D4037),
                    borderStrokeWidth: draft.selected.contains(i) ? 3 : 1.2,
                  ),
            ],
          ),
  );
}

/// Contorni delle zone già salvate: verde pieno se complete.
class ZonesLayer extends StatelessWidget {
  const ZonesLayer({
    super.key,
    required this.zones,
    required this.comuni,
    this.always = false,
  });
  final List<Zone> zones;
  final List<Comune> comuni;
  final bool always;

  @override
  Widget build(BuildContext context) {
    if (!always && MapCamera.of(context).zoom >= 13) {
      return const SizedBox.shrink();
    }
    Polygon outline(List<LatLng> pts, Zone z) => Polygon(
      points: pts,
      color: const Color(0x2243A047),
      borderColor: z.status == ZoneStatus.complete
          ? const Color(0xFF2E7D32)
          : const Color(0xFFEF6C00),
      borderStrokeWidth: 2.5,
    );
    return PolygonLayer(
      polygons: [
        for (final z in zones)
          if (z.box case final b?)
            outline([
              LatLng(b.north, b.west),
              LatLng(b.north, b.east),
              LatLng(b.south, b.east),
              LatLng(b.south, b.west),
            ], z)
          else
            for (final c in comuni)
              if (z.comuni.contains(c.code))
                for (final r in c.rings) outline(r, z),
      ],
    );
  }
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.frame);
  final Rect frame;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(frame),
      Paint()..color = const Color(0x66000000),
    );
    canvas.drawRect(
      frame,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(0xFFFFB300),
    );
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.frame != frame;
}
