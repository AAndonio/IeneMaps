import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../core/geo.dart';
import 'map_source.dart';

class TileException implements Exception {
  const TileException(
    this.message, {
    this.missing = false,
    this.offline = false,
  });
  final String message;

  /// Il server ha risposto che la tile non esiste: inutile riprovare.
  final bool missing;

  /// Manca del tutto la rete: riprovare subito non serve.
  final bool offline;
  @override
  String toString() => 'TileException: $message';
}

/// Memoria piena o non scrivibile.
class StorageException implements Exception {
  const StorageException();
}

class TileCancelled implements Exception {
  const TileCancelled();
}

/// Archivio locale di tile, un file per tile. Legge prima dal disco e usa la
/// rete solo per ciò che manca, salvando quanto scaricato.
class TileStore {
  TileStore(
    this.root, {
    http.Client? client,
    this.maxConcurrent = 6,
    this.retryDelay = const Duration(seconds: 2),
  }) : _client = client ?? http.Client();

  final Directory root;
  final http.Client _client;

  /// Richieste contemporanee per sorgente: il portale è facile da saturare.
  final int maxConcurrent;
  final Duration retryDelay;

  final _slots = {for (final s in MapSource.values) s: _Slots()};
  final _inFlight = <String, Future<Uint8List>>{};
  var _tmp = 0;

  File fileFor(MapSource s, TileId t) =>
      File(p.join(root.path, s.id, '${t.z}', '${t.x}', '${t.y}.${s.ext}'));

  Future<Uint8List?> readLocal(MapSource s, TileId t) async {
    try {
      final bytes = await fileFor(s, t).readAsBytes();
      return s.accepts(bytes) ? bytes : null;
    } on FileSystemException {
      return null;
    }
  }

  /// [cancelled] viene controllato prima di occupare la rete: scorrendo in
  /// fretta, le tile già uscite dallo schermo non vengono richieste.
  Future<Uint8List> get(
    MapSource s,
    TileId t, {
    bool Function()? cancelled,
  }) async {
    final local = await readLocal(s, t);
    if (local != null) return local;
    final key = '${s.id}/$t';
    final running = _inFlight[key];
    if (running != null) {
      try {
        return await running;
      } on TileCancelled {
        // L'aveva annullata un altro richiedente: a noi serve ancora.
        if (cancelled?.call() ?? false) rethrow;
        return get(s, t, cancelled: cancelled);
      }
    }
    final f = _download(s, t, cancelled);
    _inFlight[key] = f;
    try {
      return await f;
    } finally {
      _inFlight.remove(key);
    }
  }

  Future<Uint8List> _download(
    MapSource s,
    TileId t,
    bool Function()? cancelled,
  ) async {
    for (var attempt = 1; ; attempt++) {
      try {
        final bytes = await _slot(s, () {
          if (cancelled?.call() ?? false) throw const TileCancelled();
          return _fetch(s, t);
        });
        await _write(fileFor(s, t), bytes);
        return bytes;
      } on TileException catch (e) {
        if (e.missing || e.offline || attempt >= 3) rethrow;
        await Future<void>.delayed(retryDelay * attempt);
      }
    }
  }

  Future<Uint8List> _fetch(MapSource s, TileId t) async {
    final http.Response r;
    try {
      r = await _client.get(s.url(t)).timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const TileException('tempo scaduto');
    } on IOException catch (e) {
      throw TileException('$e', offline: _isOffline(e));
    } on http.ClientException catch (e) {
      throw TileException(e.message);
    }
    if (r.statusCode == 404) {
      throw const TileException('tile assente', missing: true);
    }
    // ArcGIS può restituire errori con codice 200 e corpo JSON o HTML.
    if (r.statusCode != 200 || !s.accepts(r.bodyBytes)) {
      throw TileException('risposta ${r.statusCode} non valida');
    }
    return r.bodyBytes;
  }

  /// Garantisce che la tile sia su disco e ne restituisce il peso.
  Future<int> ensure(
    MapSource s,
    TileId t, {
    bool Function()? cancelled,
  }) async {
    final f = fileFor(s, t);
    var size = await _size(f);
    if (size == 0) {
      await get(s, t, cancelled: cancelled);
      size = await _size(f);
      if (size == 0) throw const StorageException();
    }
    return size;
  }

  static Future<int> _size(File f) async {
    try {
      return await f.length();
    } on FileSystemException {
      return 0;
    }
  }

  static bool _isOffline(IOException e) {
    const codes = {7, 101, 113, 11001, 10051, 10065};
    return e is SocketException &&
        (codes.contains(e.osError?.errorCode) ||
            e.message.contains('Failed host lookup'));
  }

  Future<void> _write(File f, Uint8List bytes) async {
    try {
      await f.parent.create(recursive: true);
      // Scrittura atomica: un'interruzione non lascia tile troncate.
      final tmp = File('${f.path}.${_tmp++}.tmp');
      await tmp.writeAsBytes(bytes);
      await tmp.rename(f.path);
    } on FileSystemException {
      // Disco pieno o non scrivibile: la mappa si vede lo stesso.
    }
  }

  Future<T> _slot<T>(MapSource s, Future<T> Function() job) async {
    final q = _slots[s]!;
    if (q.active >= maxConcurrent) {
      final c = Completer<void>();
      q.waiting.add(c);
      await c.future; // lo slot viene ceduto direttamente
    } else {
      q.active++;
    }
    try {
      return await job();
    } finally {
      if (q.waiting.isEmpty) {
        q.active--;
      } else {
        // Prima le più recenti: sono quelle inquadrate adesso.
        q.waiting.removeLast().complete();
      }
    }
  }
}

class _Slots {
  int active = 0;
  final waiting = Queue<Completer<void>>();
}
