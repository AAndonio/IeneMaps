import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';

import '../core/geo.dart';
import 'map_source.dart';
import 'tile_store.dart';

/// Collega [TileStore] a flutter_map.
class StoreTileProvider extends TileProvider {
  StoreTileProvider(this.store, this.source);
  final TileStore store;
  final MapSource source;

  @override
  bool get supportsCancelLoading => true;

  @override
  ImageProvider getImageWithCancelLoadingSupport(
    TileCoordinates coordinates,
    TileLayer options,
    Future<void> cancelLoading,
  ) => StoreTileImage(
    store,
    source,
    TileId(coordinates.z, coordinates.x, coordinates.y),
    cancelLoading,
  );
}

/// Immagine di una tile. Se non è su disco mostra subito il ritaglio
/// ingrandito di un livello superiore già scaricato, poi quella nitida quando
/// arriva: offline si può così ingrandire oltre il dettaglio della zona.
@immutable
class StoreTileImage extends ImageProvider<StoreTileImage> {
  const StoreTileImage(this.store, this.source, this.tile, this.cancel);
  final TileStore store;
  final MapSource source;
  final TileId tile;
  final Future<void> cancel;

  static const _maxUp = 5;

  @override
  Future<StoreTileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    StoreTileImage key,
    ImageDecoderCallback decode,
  ) {
    final out = _TileCompleter();
    unawaited(_load(out, decode));
    return out;
  }

  Future<void> _load(_TileCompleter out, ImageDecoderCallback decode) async {
    // Tiene in vita il completer fra la prima immagine e la seconda.
    final alive = out.keepAlive();
    void evict() => PaintingBinding.instance.imageCache.evict(this);
    var cancelled = false, loaded = false, preview = false;
    unawaited(
      cancel.then((_) {
        cancelled = true;
        if (!loaded) evict();
      }),
    );
    void checkCancelled() {
      if (cancelled) throw const TileCancelled();
    }

    Future<ui.Image> image(Uint8List b) async {
      checkCancelled();
      final buffer = await ui.ImmutableBuffer.fromUint8List(b);
      if (cancelled) {
        buffer.dispose();
        throw const TileCancelled();
      }
      final codec = await decode(buffer);
      try {
        checkCancelled();
        final frame = (await codec.getNextFrame()).image;
        if (cancelled) {
          frame.dispose();
          throw const TileCancelled();
        }
        return frame;
      } finally {
        codec.dispose();
      }
    }

    void publish(ui.Image frame) {
      if (cancelled) {
        frame.dispose();
        throw const TileCancelled();
      }
      out.show(source == MapSource.ctr ? _boldCtr(frame) : frame);
    }

    try {
      var bytes = await store.readLocal(source, tile);
      if (bytes == null) {
        for (var up = 1; up <= _maxUp && up <= tile.z && !cancelled; up++) {
          final b = await store.readLocal(source, tile.ancestor(up));
          if (b == null) continue;
          publish(await _crop(await image(b), up));
          preview = true;
          break;
        }
        checkCancelled();
        bytes = await store.get(source, tile, cancelled: () => cancelled);
      }
      publish(await image(bytes));
      loaded = true;
    } on TileCancelled {
      // La callback di annullamento ha già rimosso la vecchia richiesta.
      if (!cancelled) evict();
    } catch (e, s) {
      if (cancelled) return;
      // Fuori dalla cache, così un nuovo tentativo è possibile.
      evict();
      if (!preview) out.reportError(exception: e, stack: s, silent: true);
    } finally {
      alive.dispose();
    }
  }

  /// Raddoppia l’opacità una sola volta prima della cache di Flutter.
  /// L’immagine sul disco rimane invariata.
  ui.Image _boldCtr(ui.Image from) {
    final recorder = ui.PictureRecorder();
    final paint = ui.Paint()
      ..colorFilter = const ui.ColorFilter.matrix([
        1, 0, 0, 0, 0, //
        0, 1, 0, 0, 0, //
        0, 0, 1, 0, 0, //
        0, 0, 0, 2, 0, //
      ]);
    ui.Canvas(recorder).drawImage(from, ui.Offset.zero, paint);
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(from.width, from.height);
    } finally {
      picture.dispose();
      from.dispose();
    }
  }

  Future<ui.Image> _crop(ui.Image from, int up) async {
    final n = 1 << up;
    final w = from.width / n, h = from.height / n;
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawImageRect(
      from,
      ui.Rect.fromLTWH((tile.x % n) * w, (tile.y % n) * h, w, h),
      const ui.Rect.fromLTWH(0, 0, 256, 256),
      ui.Paint()..filterQuality = ui.FilterQuality.medium,
    );
    final pic = rec.endRecording();
    try {
      return await pic.toImage(256, 256);
    } finally {
      pic.dispose();
      from.dispose();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is StoreTileImage && other.source == source && other.tile == tile;
  @override
  int get hashCode => Object.hash(source, tile);
}

class _TileCompleter extends ImageStreamCompleter {
  void show(ui.Image image) => setImage(ImageInfo(image: image));
}
