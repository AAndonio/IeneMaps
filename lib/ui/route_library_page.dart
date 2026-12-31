import 'package:material_ui/material_ui.dart';

import '../core/route_library.dart';
import '../core/route_plan.dart';
import '../map/elevation.dart';
import 'route_editor.dart';

typedef RouteChoice = ({SavedRoute? route, bool edit});

Future<SavedRoute?> saveNamed(
  BuildContext context,
  RouteLibrary library,
  Plan plan, {
  SavedRoute? original,
  bool rename = false,
}) async {
  var name = plan.name;
  if (original == null) {
    final used = library.items.map((r) => r.plan.name.toLowerCase()).toSet();
    for (var i = 2; used.contains(name.toLowerCase()); i++) {
      name = '${plan.name} ($i)';
    }
  }
  var error = '';
  var busy = false;
  return showDialog<SavedRoute>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (context, change) {
        Future<void> submit() async {
          if (busy) return;
          change(() => busy = true);
          try {
            final saved = await library.save((
              name: name,
              points: plan.points,
            ), original: original);
            if (context.mounted) Navigator.pop(context, saved);
          } catch (e) {
            if (context.mounted) {
              change(() {
                error = e is FormatException ? e.message : 'Salvataggio non riuscito. Controlla lo spazio disponibile.';
                busy = false;
              });
            }
          }
        }

        return PopScope(
          canPop: !busy,
          child: AlertDialog(
            title: Text(
              rename ? 'Rinomina percorso' : 'Salva nei miei percorsi',
            ),
            scrollable: true,
            content: TextFormField(
              initialValue: name,
              autofocus: true,
              enabled: !busy,
              maxLength: 100,
              decoration: InputDecoration(
                labelText: 'Nome percorso',
                errorText: error.isEmpty ? null : error,
                errorMaxLines: 3,
              ),
              onChanged: (v) => name = v,
              onFieldSubmitted: (_) => submit(),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(context),
                child: const Text('Annulla'),
              ),
              FilledButton(
                onPressed: busy ? null : submit,
                child: const Text('Salva'),
              ),
            ],
          ),
        );
      },
    ),
  );
}

enum _Action { edit, rename, profile, export, delete }

class RouteLibraryPage extends StatefulWidget {
  const RouteLibraryPage({
    super.key,
    required this.library,
    required this.elevation,
  });
  final RouteLibrary library;
  final Elevation elevation;
  @override
  State<RouteLibraryPage> createState() => _LibraryState();
}

class _LibraryState extends State<RouteLibraryPage> {
  RouteLibrary get library => widget.library;
  String query = '';
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    final plan = await pickPlan(context);
    if (!mounted || plan == null) return;
    final saved = await saveNamed(context, library, plan);
    if (!mounted || saved == null) return;
    search.clear();
    setState(() => query = '');
  }

  void _choose(SavedRoute? route, {bool edit = false}) =>
      Navigator.pop<RouteChoice>(context, (route: route, edit: edit));

  Future<void> _action(SavedRoute route, _Action action) async {
    switch (action) {
      case _Action.edit:
        _choose(route, edit: true);
      case _Action.rename:
        final renamed = await saveNamed(
          context,
          library,
          route.plan,
          original: route,
          rename: true,
        );
        if (mounted && renamed != null) {
          search.clear();
          setState(() => query = '');
        }
      case _Action.profile:
        await showProfile(context, route.plan, widget.elevation);
      case _Action.export:
        await exportPlan(context, route.plan);
      case _Action.delete:
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Eliminare il percorso?'),
            content: Text(
              '“${route.plan.name}” verrà rimosso dalla raccolta. I file GPX esterni resteranno invariati.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Annulla'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Elimina'),
              ),
            ],
          ),
        );
        if (confirmed != true || !mounted) return;
        try {
          await library.delete(route);
          if (mounted) setState(() {});
        } catch (_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Eliminazione non riuscita')),
            );
          }
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = library.items;
    final entries = all
        .where((r) => r.plan.name.toLowerCase().contains(query))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('I miei percorsi')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(140, 60),
                      ),
                      onPressed: () => _choose(null, edit: true),
                      icon: const Icon(Icons.add),
                      label: const Text('Nuovo percorso'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(140, 60),
                      ),
                      onPressed: _import,
                      icon: const Icon(Icons.file_open),
                      label: const Text('Importa GPX'),
                    ),
                  ],
                ),
                if (library.errors > 0)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Text(
                      'Alcuni percorsi non sono leggibili. I file sono stati conservati.',
                    ),
                  ),
                const SizedBox(height: 20),
                if (all.isEmpty) ...[
                  const SizedBox(height: 54),
                  const Icon(Icons.route, size: 60, color: Colors.amber),
                  const SizedBox(height: 16),
                  Text(
                    'Nessun percorso salvato',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      'Disegna un percorso sulla mappa o importa un GPX. Potrai riaprirlo anche senza rete.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ] else ...[
                  TextField(
                    controller: search,
                    onChanged: (v) =>
                        setState(() => query = v.trim().toLowerCase()),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Cerca per nome',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (entries.isEmpty) const Text('Nessun percorso trovato.'),
                  for (final r in entries) _row(r),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(SavedRoute route) {
    final active = library.visible?.id == route.id;
    final d = route.modified.toLocal();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          ListTile(
            title: Text(
              route.plan.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            leading: Icon(
              active ? Icons.visibility : Icons.route,
              color: active ? Colors.amber : null,
            ),
            subtitle: Text(
              '${route.km} km · ${route.plan.points.length} punti\n${d.day}/${d.month}/${d.year}${active ? " · Sulla mappa" : ""}',
            ),
            isThreeLine: true,
            onTap: () => _choose(route),
            trailing: PopupMenuButton<_Action>(
              tooltip: 'Gestisci ${route.plan.name}',
              onSelected: (a) => _action(route, a),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: _Action.edit,
                  child: Text('Modifica percorso'),
                ),
                PopupMenuItem(value: _Action.rename, child: Text('Rinomina')),
                PopupMenuItem(
                  value: _Action.profile,
                  child: Text('Profilo altimetrico'),
                ),
                PopupMenuItem(
                  value: _Action.export,
                  child: Text('Esporta GPX'),
                ),
                PopupMenuItem(value: _Action.delete, child: Text('Elimina')),
              ],
            ),
          ),
          const Divider(height: 1),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: () => _choose(route),
                  icon: const Icon(Icons.map_outlined),
                  label: Text(active ? 'Inquadra' : 'Mostra sulla mappa'),
                ),
              ),
              if (active)
                TextButton(
                  onPressed: () {
                    library.show(null);
                    setState(() {});
                  },
                  child: const Text('Nascondi'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
