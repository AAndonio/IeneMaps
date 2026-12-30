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
    Future<ui.Image> image(Uint8List b) async {
      final codec = await decode(await ui.ImmutableBuffer.fromUint8List(b));
      try {
        return (await codec.getNextFrame()).image;
      } finally {
        codec.dispose();
      }
    }

    try {
      var bytes = await store.readLocal(source, tile);
      if (bytes == null) {
        for (var up = 1; up <= _maxUp && up <= tile.z && !cancelled; up++) {
          final b = await store.readLocal(source, tile.ancestor(up));
          if (b == null) continue;
          out.show(await _crop(await image(b), up));
          preview = true;
          break;
        }
        bytes = await store.get(source, tile, cancelled: () => cancelled);
      }
      out.show(await image(bytes));
      loaded = true;
    } on TileCancelled {
      evict();
    } catch (e, s) {
      // Fuori dalla cache, così un nuovo tentativo è possibile.
      evict();
      if (!preview) out.reportError(exception: e, stack: s, silent: true);
    } finally {
      alive.dispose();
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
