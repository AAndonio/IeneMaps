import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../core/geo.dart';
import '../map/map_source.dart';
import '../map/tile_store.dart';
import '../map/trails.dart';
import 'zone.dart';

/// Scarica, riprende ed elimina le zone offline. Ne scarica una alla volta.
class ZoneManager extends ChangeNotifier {
  ZoneManager(
    this.store,
    this._file, {
    this.backoff = const Duration(seconds: 5),
  });

  final TileStore store;
  final File _file;

  /// Prima attesa dopo un errore; raddoppia fino a un minuto.
  final Duration backoff;

  /// Una richiesta per sorgente resta libera per la mappa sullo schermo.
  static const _workers = 5;

  final zones = <Zone>[];
  _Run? _run;
  Timer? _tick;
  bool _disposed = false;

  Zone? get active => _run?.zone;

  /// Tempo rimanente della zona attiva, se già stimabile.
  Duration? get eta => _run?.eta;

  Future<void> load() async {
    try {
      final j = jsonDecode(await _file.readAsString()) as List<dynamic>;
      zones.addAll(j.map((z) => Zone.fromJson(z as Map<String, dynamic>)));
    } on FileSystemException {
      // Primo avvio.
    } catch (e) {
      // Elenco illeggibile: le tile restano, le zone vanno ricreate.
      debugPrint('Elenco zone non leggibile: $e');
    }
    for (final z in zones) {
      if (z.status == ZoneStatus.downloading ||
          z.status == ZoneStatus.waiting ||
          // Creata da una versione che scaricava meno dati: si completa.
          (z.status == ZoneStatus.complete && z.done != z.total)) {
        z.status = ZoneStatus.queued;
      }
    }
    _next();
    notifyListeners();
  }

  Future<void>? _saving;
  Future<void> _save() async {
    // Mai due scritture insieme sullo stesso file.
    while (_saving != null) {
      await _saving;
    }
    final done = Completer<void>();
    _saving = done.future;
    try {
      await _file.parent.create(recursive: true);
      final tmp = File('${_file.path}.tmp');
      await tmp.writeAsString(jsonEncode([for (final z in zones) z.toJson()]));
      await tmp.rename(_file.path);
    } on FileSystemException catch (e) {
      debugPrint('Elenco zone non salvato: $e');
    } finally {
      _saving = null;
      done.complete();
    }
  }

  void _changed() {
    if (_disposed) return;
    notifyListeners();
    unawaited(_save());
  }

  void add(Zone z) {
    zones.add(z);
    _next();
    _changed();
  }

  void pause(Zone z) {
    if (_run?.zone == z) _stopRun();
    z.status = ZoneStatus.paused;
    _next();
    _changed();
  }

  void resume(Zone z) {
    z.status = ZoneStatus.queued;
    _next();
    _changed();
  }

  void _stopRun() {
    _run?.stop();
    _run = null;
    _tick?.cancel();
  }

  void _next() {
    if (_run != null || _disposed) return;
    final z = zones.where((z) => z.status == ZoneStatus.queued).firstOrNull;
    if (z == null) return;
    final run = _run = _Run(z);
    z
      ..status = ZoneStatus.downloading
      ..done = 0
      ..bytes = 0
      ..missing = 0;
    // Avanzamento sullo schermo ogni mezzo secondo, su disco ogni dieci.
    _tick = Timer.periodic(const Duration(milliseconds: 500), (t) {
      notifyListeners();
      if (t.tick % 20 == 0) unawaited(_save());
    });
    unawaited(_download(run));
  }

  Future<void> _download(_Run run) async {
    final z = run.zone;
    await Future.wait([
      for (final s in Zone.levels(z.ortho).keys)
        () async {
          final jobs = z.tiles(s).iterator;
          await Future.wait([
            for (var i = 0; i < _workers; i++) _worker(run, s, jobs),
          ]);
        }(),
    ]);
    if (_run != run) return; // in pausa o eliminata nel frattempo
    _stopRun();
    if (!run.storageError) {
      z.status = z.missing > 0 ? ZoneStatus.incomplete : ZoneStatus.complete;
    } else {
      z.status = ZoneStatus.storageError;
    }
    _next();
    _changed();
  }

  Future<void> _worker(_Run run, MapSource s, Iterator<TileId> jobs) async {
    final z = run.zone;
    while (!run.stopped && jobs.moveNext()) {
      final t = jobs.current;
      final before = run.ok;
      for (var attempt = 1; !run.stopped; attempt++) {
        try {
          final cached = await store.fileFor(s, t).exists();
          final size = await _ensure(s, t, () => run.stopped);
          if (run.stopped) return;
          z.bytes += size;
          z.done++;
          run.success(network: !cached);
          if (z.status == ZoneStatus.waiting) {
            z.status = ZoneStatus.downloading;
          }
          break;
        } on TileCancelled {
          return;
        } on StorageException {
          run
            ..storageError = true
            ..stop();
          return;
        } on TileException catch (e) {
          if (run.stopped) return;
          if (e.missing) {
            z.done++; // fuori regione: non c'è nulla da scaricare
            break;
          }
          // Se le altre arrivano, il problema è solo di questa: si prosegue.
          if (attempt >= 4 && run.ok > before) {
            z.done++;
            z.missing++;
            break;
          }
          if (run.ok == before) z.status = ZoneStatus.waiting;
          final wait = backoff * math.pow(2, math.min(attempt - 1, 4)).toInt();
          await run.pauseFor(
            wait > const Duration(minutes: 1)
                ? const Duration(minutes: 1)
                : wait,
          );
        }
      }
    }
  }

  Future<int> _ensure(MapSource s, TileId t, bool Function() cancelled) async {
    final size = await store.ensure(s, t, cancelled: cancelled);
    if (s != MapSource.trails) return size;
    // Celle molto fitte: servono anche le sottocelle.
    final parts = await fetchTrailBodies(store, t, cancelled: cancelled);
    return parts.fold<int>(0, (n, b) => n + b.length);
  }

  /// Elimina la zona e le sue tile, tranne quelle usate anche da altre zone.
  Future<void> delete(Zone z) async {
    if (_run?.zone == z) _stopRun();
    zones.remove(z);
    _changed();
    await _sweep((s, t) => z.covers(s, t) && !_needed(s, t));
    _next();
    _changed();
  }

  bool _needed(MapSource s, TileId t) => zones.any((z) => z.covers(s, t));

  /// Elimina ciò che è stato salvato solo guardando la mappa.
  Future<int> clearCache() => _sweep((s, t) => !_needed(s, t));

  /// Spazio occupato in tutto e, di questo, fuori dalle zone.
  Future<({int total, int cache})> usage() async {
    var total = 0, cache = 0;
    await for (final (f, s, t) in _files()) {
      final int n;
      try {
        n = await f.length();
      } on FileSystemException {
        continue;
      }
      total += n;
      if (s == null || t == null || !_needed(s, t)) cache += n;
    }
    return (total: total, cache: cache);
  }

  Future<int> _sweep(bool Function(MapSource, TileId) drop) async {
    var freed = 0;
    await for (final (f, s, t) in _files()) {
      // I file di formati precedenti non servono più a nessuno.
      if (s != null && t != null && !drop(s, t)) continue;
      try {
        final n = await f.length();
        await f.delete();
        freed += n;
      } on FileSystemException {
        // Già sparito.
      }
    }
    return freed;
  }

  Stream<(File, MapSource?, TileId?)> _files() async* {
    if (!await store.root.exists()) return;
    final ids = {for (final s in MapSource.values) s.id: s};
    await for (final e in store.root.list(recursive: true)) {
      if (e is! File) continue;
      final parts = p.split(p.relative(e.path, from: store.root.path));
      if (parts.length != 4) continue;
      if (parts[3].endsWith('.tmp') && active != null) continue;
      final n = [
        int.tryParse(parts[1]),
        int.tryParse(parts[2]),
        int.tryParse(parts[3].split('.').first),
      ];
      yield (
        e,
        ids[parts[0]],
        n.contains(null) || parts[3].endsWith('.tmp')
            ? null
            : TileId(n[0]!, n[1]!, n[2]!),
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _stopRun();
    super.dispose();
  }
}

/// Una sessione di download, annullabile.
class _Run {
  _Run(this.zone);
  final Zone zone;
  bool stopped = false, storageError = false;
  final _stop = Completer<void>();
  final _clock = Stopwatch();
  int ok = 0, _fromNetwork = 0;

  void stop() {
    stopped = true;
    if (!_stop.isCompleted) _stop.complete();
  }

  /// Attesa interrotta subito se il download viene fermato.
  Future<void> pauseFor(Duration d) {
    final c = Completer<void>();
    final t = Timer(d, c.complete);
    return Future.any([c.future, _stop.future]).whenComplete(t.cancel);
  }

  void success({required bool network}) {
    ok++;
    if (network) {
      _clock.start();
      _fromNetwork++;
    }
  }

  Duration? get eta {
    if (_fromNetwork < 30 || zone.status != ZoneStatus.downloading) return null;
    return _clock.elapsed * ((zone.total - zone.done) / _fromNetwork);
  }
}
