import 'package:material_ui/material_ui.dart';

import '../map/comuni.dart';
import 'format.dart';
import 'zone.dart';
import 'zone_draft.dart';
import 'zone_editor.dart';
import 'zone_manager.dart';

/// Risultato della pagina: mostrare una zona o sceglierne una sulla mappa.
sealed class ZonesAction {}

class ShowZone extends ZonesAction {
  ShowZone(this.zone);
  final Zone zone;
}

class NewZone extends ZonesAction {}

class ZonesPage extends StatefulWidget {
  const ZonesPage({super.key, required this.manager, required this.comuni});
  final ZoneManager manager;
  final List<Comune> comuni;
  @override
  State<ZonesPage> createState() => _ZonesPageState();
}

final _tall = ButtonStyle(
  minimumSize: WidgetStateProperty.all(const Size(0, 60)),
);

class _ZonesPageState extends State<ZonesPage> {
  late Future<({int total, int cache})> _usage = widget.manager.usage();
  ZoneManager get _m => widget.manager;
  late Zone? _active = _m.active;

  @override
  void initState() {
    super.initState();
    _m.addListener(_onChange);
  }

  @override
  void dispose() {
    _m.removeListener(_onChange);
    super.dispose();
  }

  /// Ricalcola lo spazio quando un download inizia o finisce.
  void _onChange() {
    if (_m.active == _active) return;
    _active = _m.active;
    _refresh();
  }

  Future<bool> _confirm(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Annulla'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  void _refresh() {
    if (mounted) setState(() => _usage = _m.usage());
  }

  Future<void> _delete(Zone z) async {
    if (!await _confirm(
      'Eliminare "${z.name}"?',
      'Le mappe in comune con altre zone restano salvate.',
      'Elimina',
    )) {
      return;
    }
    await _m.delete(z);
    _refresh();
  }

  Future<void> _clear() async {
    if (!await _confirm(
      'Svuotare la memoria temporanea?',
      'Si eliminano le mappe viste fuori dalle zone salvate. '
          'Le zone non vengono toccate.',
      'Svuota',
    )) {
      return;
    }
    await _m.clearCache();
    _refresh();
  }

  /// Menu per scaricare uno o più comuni, senza passare dalla mappa.
  Future<void> _comuni() async {
    final draft = ZoneDraft(widget.comuni, const [])..mode = DraftMode.comuni;
    final z = await Navigator.push<Zone>(
      context,
      MaterialPageRoute(
        builder: (c) => Scaffold(
          appBar: AppBar(title: const Text('Scarica per comuni')),
          body: SafeArea(
            child: ComuniPicker(
              draft: draft,
              onCreate: (z) => Navigator.pop(c, z),
            ),
          ),
        ),
      ),
    );
    if (z != null) _m.add(z);
  }

  String _status(Zone z) {
    final pct = z.total == 0 ? 0 : (100 * z.done / z.total).floor();
    final eta = _m.active == z ? _m.eta : null;
    return switch (z.status) {
      ZoneStatus.queued => 'In coda',
      ZoneStatus.downloading =>
        '$pct%${eta == null ? '' : ' · mancano circa ${formatDuration(eta)}'}',
      ZoneStatus.waiting => '$pct% · rete o portale assente, riprende da sola',
      ZoneStatus.paused => 'In pausa · $pct%',
      ZoneStatus.storageError => 'Memoria piena o non scrivibile',
      ZoneStatus.incomplete =>
        'Mancano ${z.missing} riquadri: tocca ▶ per riprovare',
      ZoneStatus.complete => 'Disponibile offline',
    };
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Zone offline')),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: _tall,
                onPressed: _comuni,
                icon: const Icon(Icons.location_city),
                label: const Text('Per comuni'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                style: _tall,
                onPressed: () => Navigator.pop(context, NewZone()),
                icon: const Icon(Icons.map_outlined),
                label: const Text('Sulla mappa'),
              ),
            ),
          ],
        ),
      ),
    ),
    body: ListenableBuilder(
      listenable: _m,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_m.zones.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Nessuna zona salvata.\n\nCreane una prima di partire: potrai '
                'usare la mappa anche dove non c\'è campo.',
                style: TextStyle(fontSize: 18),
              ),
            ),
          for (final z in _m.zones) _card(z),
          const SizedBox(height: 12),
          FutureBuilder(
            future: _usage,
            builder: (_, s) => ListTile(
              title: Text(
                s.hasData
                    ? 'Spazio usato: ${formatBytes(s.data!.total)}'
                    : 'Calcolo dello spazio…',
              ),
              subtitle: Text(
                s.hasData
                    ? 'di cui ${formatBytes(s.data!.cache)} fuori dalle zone'
                    : '',
              ),
              trailing: TextButton(
                onPressed: (s.data?.cache ?? 0) > 0 ? _clear : null,
                child: const Text('Svuota'),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _card(Zone z) {
    final running = const {
      ZoneStatus.queued,
      ZoneStatus.downloading,
      ZoneStatus.waiting,
    }.contains(z.status);
    return Card(
      child: InkWell(
        onTap: () => Navigator.pop(context, ShowZone(z)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      z.name,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(_status(z)),
                    if (z.status != ZoneStatus.complete)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: LinearProgressIndicator(
                          value: z.total == 0 ? 0 : z.done / z.total,
                          minHeight: 8,
                        ),
                      ),
                    Text(
                      '${z.area.areaKm2.round()} km² · ${formatBytes(z.bytes)}'
                      ' · ortofoto: ${z.ortho.label.toLowerCase()}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (z.status != ZoneStatus.complete)
                IconButton(
                  iconSize: 36,
                  tooltip: running ? 'Pausa' : 'Riprendi',
                  onPressed: () => running ? _m.pause(z) : _m.resume(z),
                  icon: Icon(running ? Icons.pause : Icons.play_arrow),
                ),
              IconButton(
                iconSize: 32,
                tooltip: 'Elimina',
                onPressed: () => _delete(z),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
