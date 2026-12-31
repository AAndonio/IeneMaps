import 'package:latlong2/latlong.dart';

import 'geo.dart';

class FollowState {
  const FollowState({
    required this.offTrackM,
    required this.doneM,
    required this.totalM,
    required this.offTrack,
    required this.arrived,
    required this.nearest,
    this.alert = false,
    this.backOn = false,
  });

  final double offTrackM, doneM, totalM;
  final bool offTrack, arrived;

  /// Punto del percorso più vicino al pilota.
  final LatLng nearest;

  /// Vero solo negli aggiornamenti in cui va emesso l'avviso sonoro.
  final bool alert;
  final bool backOn;
  double get remainingM => totalM - doneM;
}

/// Segue l'avanzamento lungo un percorso.
///
/// Nei tornanti e nei giri ad anello il punto più vicino in assoluto può stare
/// su un altro tratto: si cerca quindi prima vicino all'ultima posizione nota,
/// e in tutto il percorso solo se lì non c'è corrispondenza.
class Follower {
  Follower(
    this.route, {
    this.thresholdM = 40,
    this.repeat = const Duration(seconds: 20),
  }) : assert(route.length >= 2) {
    _cum.add(0);
    for (var i = 1; i < route.length; i++) {
      _cum.add(_cum.last + distanceM(route[i - 1], route[i]));
    }
  }

  final List<LatLng> route;
  final double thresholdM;
  final Duration repeat;
  final _cum = <double>[];
  double? _done;
  bool _off = false;
  int _offCount = 0;
  DateTime? _lastAlert;

  double get totalM => _cum.last;

  int _segment(double meters) {
    var lo = 1, hi = route.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (_cum[mid] < meters) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }

  LatLng pointAt(double meters) {
    if (meters >= totalM) return route.last;
    if (meters <= 0) return route.first;
    final i = _segment(meters);
    return lerp(
      route[i - 1],
      route[i],
      (meters - _cum[i - 1]) / (_cum[i] - _cum[i - 1]),
    );
  }

  ({double dist, double along, LatLng at})? _best(
    LatLng p,
    double from,
    double to,
  ) {
    ({double dist, double along, LatLng at})? best;
    for (var i = _segment(from); i < route.length && _cum[i - 1] <= to; i++) {
      final r = projectOnSegment(p, route[i - 1], route[i]);
      final along = _cum[i - 1] + (_cum[i] - _cum[i - 1]) * r.t;
      // Su tratti sovrapposti preferire la prosecuzione dopo il giro di boa.
      final previous = _done;
      if (best == null ||
          r.dist < best.dist ||
          (previous != null &&
              (r.dist - best.dist).abs() < .01 &&
              best.along < previous &&
              along >= previous &&
              along - previous <= previous - best.along + 1)) {
        best = (
          dist: r.dist,
          along: along,
          at: lerp(route[i - 1], route[i], r.t),
        );
      }
    }
    return best;
  }

  FollowState update(LatLng p, {double accuracyM = 0, DateTime? now}) {
    now ??= DateTime.now();
    // Con segnale scarso la soglia si allarga, per evitare falsi allarmi.
    final limit = thresholdM + accuracyM.clamp(0, 60);
    final done = _done;
    ({double dist, double along, LatLng at})? m;
    if (done == null) {
      // Alla partenza, su un anello, inizio e fine coincidono: vince l'inizio.
      m = _best(p, 0, 300);
      if (distanceM(p, route.first) <= limit &&
          m != null &&
          m.along > totalM * .9) {
        m = _best(p, 0, 0);
      }
    } else {
      m = _best(p, done - 100, done + 400);
    }
    if (m == null || m.dist > limit) m = _best(p, 0, double.infinity);
    final best = m!;

    var alert = false, backOn = false;
    if (best.dist > limit) {
      _offCount++;
      // Due rilevazioni consecutive, per scartare i salti isolati del GPS.
      if (_offCount >= 2) {
        _off = true;
        if (_lastAlert == null || now.difference(_lastAlert!) >= repeat) {
          alert = true;
          _lastAlert = now;
        }
      }
    } else {
      backOn = _off;
      _off = false;
      _offCount = 0;
      _lastAlert = null;
      _done = best.along;
    }
    final along = _done ?? best.along;
    return FollowState(
      offTrackM: best.dist,
      doneM: along,
      totalM: totalM,
      offTrack: _off,
      arrived:
          totalM > 0 &&
          along >= totalM * .9 &&
          totalM - along < 30 &&
          distanceM(p, route.last) < 30 &&
          best.dist <= limit,
      nearest: best.at,
      alert: alert,
      backOn: backOn,
    );
  }
}
