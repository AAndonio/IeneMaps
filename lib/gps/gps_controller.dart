import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

enum GpsStatus {
  /// Non disponibile su questa piattaforma.
  unsupported,
  idle,

  /// Localizzazione disattivata nelle impostazioni del telefono.
  serviceOff,
  denied,
  deniedForever,
  searching,
  active,
}

class GpsFix {
  const GpsFix({
    required this.pos,
    required this.accuracyM,
    required this.speedMs,
    required this.altitudeM,
    required this.time,
  });
  final LatLng pos;
  final double accuracyM, speedMs;

  /// Quota sul livello del mare; assente se il GPS non la fornisce.
  final double? altitudeM;
  final DateTime time;

  /// Differenza media in Campania fra la quota ellissoidale del GPS e quella
  /// sul livello del mare; serve solo se il telefono non dà la seconda.
  static const geoidM = 48.0;

  factory GpsFix.fromMap(Map<Object?, Object?> m) {
    final alt = m['alt'] as double?;
    return GpsFix(
      pos: LatLng(m['lat']! as double, m['lon']! as double),
      accuracyM: m['acc'] as double? ?? 0,
      speedMs: m['speed'] as double? ?? 0,
      altitudeM: m['msl'] as double? ?? (alt == null ? null : alt - geoidM),
      time: DateTime.fromMillisecondsSinceEpoch(m['time']! as int),
    );
  }
}

/// Direzione di marcia: da fermi quella del GPS è casuale, quindi si mantiene
/// l'ultima valida.
double? nextHeading(double? previous, double heading, double speedMs) =>
    speedMs >= 1.5 && heading.isFinite && heading >= 0 ? heading : previous;

class GpsController extends ChangeNotifier {
  GpsStatus _status = Platform.isAndroid
      ? GpsStatus.idle
      : GpsStatus.unsupported;
  GpsStatus get status => _status;
  GpsFix? _fix;
  GpsFix? get fix => _fix;
  double? _heading;
  double? get heading => _heading;

  static const _channel = EventChannel('it.ienemaps.app/gps');
  StreamSubscription<Object?>? _sub;
  StreamSubscription<ServiceStatus>? _serviceSub;
  Timer? _stale;
  bool _starting = false, _disposed = false, _wanted = false;

  void _set(GpsStatus s) {
    if (_disposed) return;
    _status = s;
    notifyListeners();
  }

  /// Avvia il GPS. Chiede il permesso solo se [ask] è vero.
  Future<void> start({bool ask = true}) async {
    if (_status == GpsStatus.unsupported) return;
    _wanted = true;
    if (_starting || _sub != null) return;
    _starting = true;
    try {
      _serviceSub ??= Geolocator.getServiceStatusStream().listen((s) {
        if (s == ServiceStatus.disabled) {
          _cancel();
          _set(GpsStatus.serviceOff);
        } else if (_wanted) {
          start(ask: false);
        }
      });
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied && ask) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied) return _set(GpsStatus.denied);
      if (perm == LocationPermission.deniedForever) {
        return _set(GpsStatus.deniedForever);
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        return _set(GpsStatus.serviceOff);
      }
      if (!_wanted || _disposed) return;
      _set(GpsStatus.searching);
      _sub = _channel.receiveBroadcastStream().listen(
        (e) => _onPosition(e! as Map<Object?, Object?>),
        onError: (Object _) {
          _cancel();
          _set(GpsStatus.serviceOff);
        },
      );
    } finally {
      _starting = false;
    }
  }

  void _onPosition(Map<Object?, Object?> m) {
    final fix = GpsFix.fromMap(m);
    final bearing = m['bearing'] as double?;
    if (bearing != null) {
      _heading = nextHeading(_heading, bearing, fix.speedMs);
    }
    _fix = fix;
    // Senza nuovi dati per 10 s il segnale è perso (gola, galleria).
    _stale?.cancel();
    _stale = Timer(
      const Duration(seconds: 10),
      () => _set(GpsStatus.searching),
    );
    _set(GpsStatus.active);
  }

  void _cancel() {
    _stale?.cancel();
    _sub?.cancel();
    _sub = null;
  }

  /// Ferma il ricevitore, per non consumare batteria con l'app in secondo piano.
  void stop() {
    if (_status == GpsStatus.unsupported) return;
    _wanted = false;
    _cancel();
    if (_status == GpsStatus.active || _status == GpsStatus.searching) {
      _set(GpsStatus.idle);
    }
  }

  /// Apre la schermata di sistema adatta a risolvere il blocco attuale.
  Future<void> resolve() async {
    switch (_status) {
      case GpsStatus.serviceOff:
        await Geolocator.openLocationSettings();
      case GpsStatus.deniedForever:
        await Geolocator.openAppSettings();
      default:
        await start();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancel();
    _serviceSub?.cancel();
    super.dispose();
  }
}
