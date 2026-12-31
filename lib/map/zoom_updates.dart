import 'dart:async';

import 'package:flutter_map/flutter_map.dart';

/// Una coda indipendente per livello. Flutter Map continua a scalare le
/// immagini presenti a ogni fotogramma. Si raggruppano solo i caricamenti
/// e la rimozione delle tile durante lo zoom e la rotazione.
final zoomUpdates = TileUpdateTransformer.fromBind((input) {
  late final StreamController<TileUpdateEvent> output;
  late final StreamSubscription<TileUpdateEvent> subscription;
  Timer? timer;
  TileUpdateEvent? latest;

  void flush() {
    timer?.cancel();
    timer = null;
    final event = latest;
    latest = null;
    if (event != null) output.add(event);
  }

  output = StreamController<TileUpdateEvent>(
    sync: true,
    onListen: () {
      subscription = input.listen(
        (event) {
          if (event.wasTriggeredByTap()) return;
          latest = event;
          final move = event.mapEvent;
          if (move is MapEventWithMove &&
              (move.oldCamera.zoom != event.zoom || move is MapEventRotate)) {
            timer ??= Timer(const Duration(milliseconds: 90), flush);
          } else {
            // Anche la fine del gesto e il trascinamento a zoom costante.
            flush();
          }
        },
        onError: output.addError,
        onDone: () {
          flush();
          output.close();
        },
      );
    },
    onPause: () => subscription.pause(),
    onResume: () => subscription.resume(),
    onCancel: () {
      timer?.cancel();
      return subscription.cancel();
    },
  );
  return output.stream;
});
