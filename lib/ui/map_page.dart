import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../core/route_plan.dart';
import '../core/route_library.dart';
import '../gps/gps_controller.dart';
import '../core/geo.dart';
import '../core/follow.dart';
import '../core/slope.dart';
import '../map/comuni.dart';
import '../map/elevation.dart';
import '../map/map_source.dart';
import '../map/names.dart';
import '../map/poi.dart';
import '../map/store_tile_provider.dart';
import '../map/tile_store.dart';
import '../map/trails.dart';
import '../map/zoom_updates.dart';
import '../zones/zone.dart';
import '../zones/zone_draft.dart';
import '../zones/zone_editor.dart';
import '../zones/zone_manager.dart';
import '../zones/zones_page.dart';
import 'big_button.dart';
import 'point_panel.dart';
import 'route_editor.dart';
import 'route_library_page.dart';

/// Come la mappa segue il pilota.
enum FollowMode { free, northUp, courseUp }

class MapPage extends StatefulWidget {
  const MapPage({
    super.key,
    required this.store,
    required this.routes,
    required this.prefs,
    required this.gps,
    required this.zones,
    this.names = const [],
    this.comuni = const [],
    this.pois = const [],
  });
  final TileStore store;
  final RouteLibrary routes;
  final SharedPreferences prefs;
  final GpsController gps;
  final List<PlaceName> names;
  final ZoneManager zones;
  final List<Comune> comuni;
  final List<Poi> pois;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> with WidgetsBindingObserver {
  static const _minZoom = 8.0, _maxZoom = 20.0;

  final _map = MapController();
  late final _providers = {
    for (final s in MapSource.values) s: StoreTileProvider(widget.store, s),
  };
  late MapView _view;
  late bool _showTrails = _prefs.getBool('trails') ?? true;
  late bool _bySlope = _prefs.getBool('slope') ?? false;
  ZoneDraft? _draft;
  var _plan = RoutePlan();
  bool _editing = false;
  SavedRoute? _original;

  void _frameRoute(SavedRoute route) {
    _manualCamera();
    setState(() => _selected = null);
    final height = _map.camera.nonRotatedSize.height;
    _map.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(route.positions),
        padding: EdgeInsets.fromLTRB(
          32,
          math.min(height * .32, 155),
          _editing ? 32 : 100,
          math.min(height * .25, 106),
        ),
        maxZoom: 18,
      ),
    );
  }

  Future<void> _openRoutes() async {
    final choice = await Navigator.push<RouteChoice>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            RouteLibraryPage(library: widget.routes, elevation: _elevation),
      ),
    );
    if (!mounted) return;
    setState(() {
      if (choice == null) return;
      _selected = null;
      _follow = FollowMode.free;
      _centeredOnce = true;
      _editing = choice.edit;
      if (choice.edit) {
        _original = choice.route;
        _plan = RoutePlan();
        if (_original != null) _plan.current = _original!.plan;
      } else {
        widget.routes.show(choice.route);
      }
    });
    if (choice?.route case final route?) _frameRoute(route);
  }

  Future<void> _saveRoute() async {
    final route = await saveNamed(
      context,
      widget.routes,
      _plan.current,
      original: _original,
    );
    if (!mounted || route == null) return;
    setState(() {
      widget.routes.show(route);
      _editing = false;
      _original = null;
      _plan = RoutePlan();
    });
    _frameRoute(route);
  }

  Future<void> _closeRoute() async {
    final n = _plan.current.points.length;
    final dirty = _original == null
        ? n > 0
        : !identical(_plan.current.points, _original!.plan.points);
    if (dirty) {
      final save = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Modifiche non salvate'),
          content: Text(
            n >= 2 ? 'Vuoi salvare il percorso prima di uscire?' : 'Servono almeno due punti per salvare. Vuoi uscire senza salvare?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Continua a modificare'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Scarta'),
            ),
            if (n >= 2)
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Salva'),
              ),
          ],
        ),
      );
      if (!mounted || save == null) return;
      if (save) return _saveRoute();
    }
    setState(() {
      _editing = false;
      _original = null;
      _plan = RoutePlan();
    });
  }

  Widget _routeBanner(SavedRoute route) => ConstrainedBox(
    constraints: BoxConstraints(
      maxWidth: math.min(390, MediaQuery.sizeOf(context).width - 110),
    ),
    child: Material(
      color: const Color(0xf21e1a29),
      borderRadius: BorderRadius.circular(16),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => _frameRoute(route),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 0, 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      route.plan.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      '${route.km} km · Inquadra',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.amber),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_gps.status != GpsStatus.unsupported &&
              route.positions.length >= 2)
            BigButton(
              icon: Icons.play_arrow,
              label: 'Avvia guida',
              onPressed: () => _startGuide(route),
            ),
          IconButton(
            tooltip: 'Nascondi percorso',
            icon: const Icon(Icons.visibility_off_outlined),
            onPressed: () => setState(() => widget.routes.show(null)),
          ),
        ],
      ),
    ),
  );

  void _routeTap(LatLng p) {
    final project = _map.camera.latLngToScreenOffset;
    final at = project(p);
    int? nearest;
    var limit = 22.0;
    if (!_plan.moving) {
      for (final (i, point) in _plan.current.points.indexed) {
        final d = (project(point.pos) - at).distance;
        if (d < limit) {
          nearest = i;
          limit = d;
        }
      }
    }
    setState(() {
      if (nearest == null) {
        _plan.place(p);
      } else {
        _plan.select(_plan.selected == nearest ? null : nearest);
      }
    });
  }

  late bool _showPois = _prefs.getBool('pois') ?? true;
  late final Set<PoiGroup> _poiGroups = {
    for (final g in PoiGroup.values)
      if (!(_prefs.getStringList('poisOff') ?? const []).contains(g.name)) g,
  };
  late final _elevation = Elevation(widget.store);
  SelectedPoint? _selected;
  late bool _showNames = _prefs.getBool('names') ?? true;
  var _follow = FollowMode.free;
  bool _centeredOnce = false;
  bool _tileErrors = false;

  /// Riquadri che non è stato possibile mostrare in alcun modo.
  final _failed = <(MapSource, TileId)>{};
  Timer? _errorTimer;
  final _retry = StreamController<void>.broadcast();

  GpsController get _gps => widget.gps;
  SharedPreferences get _prefs => widget.prefs;

  @override
  void initState() {
    super.initState();
    _view = MapView.values.asNameMap()[_prefs.getString('view')] ?? MapView.ctr;
    WidgetsBinding.instance.addObserver(this);
    if (widget.routes.visible case final saved?) {
      _centeredOnce = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.routes.visible == saved) _frameRoute(saved);
      });
    }
    _gps.addListener(_onGps);
    widget.zones.addListener(_onZones);
    unawaited(_gps.start());
    // In moto lo schermo non deve spegnersi.
    unawaited(WakelockPlus.enable().catchError((Object _) {}));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _gps.removeListener(_onGps);
    widget.zones.removeListener(_onZones);
    _draft?.dispose();
    _errorTimer?.cancel();
    _retry.close();
    _map.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Senza richiedere: il ritorno dal dialogo dei permessi passa di qui.
      unawaited(_gps.start(ask: false));
    } else if (state == AppLifecycleState.paused) {
      _gps.stop();
      _saveCamera();
    }
  }

  void _saveCamera() {
    final c = _map.camera;
    _prefs.setDouble('lat', c.center.latitude);
    _prefs.setDouble('lon', c.center.longitude);
    _prefs.setDouble('zoom', c.zoom);
  }

  void _manualCamera() {
    // Una rotazione pura può non produrre onPositionChanged.
    _centeredOnce = true;
    if (_follow != FollowMode.free) setState(() => _follow = FollowMode.free);
  }

  Follower? _guide;
  FollowState? _progress;
  GpsFix? _lastFix;
  bool _sound = true;

  void _startGuide(SavedRoute route) {
    final guide = Follower(route.positions);
    if (guide.totalM == 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Percorso senza lunghezza')));
      return;
    }
    _guide = guide;
    _centeredOnce = true;
    _follow = FollowMode.courseUp;
    _onGps();
  }

  void _stopGuide() => setState(() {
    _guide = null;
    _lastFix = null;
    _progress = null;
    _follow = FollowMode.free;
  });

  Future<void> _beep() async {
    try {
      await const MethodChannel('it.ienemaps.app/alerts')
          .invokeMethod<void>('beep');
    } on PlatformException catch (e) {
      debugPrint('Avviso audio non disponibile: $e');
    } on MissingPluginException {
      // Piattaforma senza avvisi nativi.
    }
  }

  void _updateGuide() {
    final guide = _guide;
    final fix = _gps.fix;
    if (guide == null ||
        _progress?.arrived == true ||
        _gps.status != GpsStatus.active ||
        fix == null ||
        identical(fix, _lastFix) ||
        fix.accuracyM > 60) {
      return;
    }
    if (_lastFix == null && _follow != FollowMode.free) _track(zoom: 16);
    _lastFix = fix;
    _progress = guide.update(fix.pos, accuracyM: fix.accuracyM, now: fix.time);
    if (_progress!.alert) {
      unawaited(HapticFeedback.heavyImpact());
      if (_sound) unawaited(_beep());
    }
  }

  Widget _guidance(SavedRoute route) {
    final fix = _gps.fix;
    final state = _progress;
    final live =
        _gps.status == GpsStatus.active && fix != null && fix.accuracyM <= 60;
    final off = live && state?.offTrack == true;
    final fraction = state?.arrived == true
        ? 1.0
        : (state?.doneM ?? 0) / _guide!.totalM;
    final remaining = _guide!.totalM * (1 - fraction);
    final distance = remaining >= 1000
        ? '${(remaining / 1000).toStringAsFixed(1)} km'
        : '${remaining.round()} m';
    final title = state?.arrived == true
        ? 'Arrivo raggiunto'
        : !live || state == null
        ? 'In attesa di GPS preciso'
        : off
        ? 'Fuori traccia · ${state.offTrackM.round()} m'
        : state.backOn
        ? 'Rientrato in traccia'
        : route.plan.name;
    return Container(
      width: math.min(390, MediaQuery.sizeOf(context).width - 110),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: off ? const Color(0xffa51b16) : const Color(0xf21e1a29),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          if (live &&
              state != null &&
              !state.arrived &&
              !off &&
              _gps.heading != null)
            Transform.rotate(
              angle:
                  (bearingDeg(fix.pos, _guide!.pointAt(state.doneM + 50)) -
                      _gps.heading!) *
                  math.pi /
                  180,
              child: const Icon(
                Icons.navigation,
                size: 38,
                color: Colors.amber,
              ),
            ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                LinearProgressIndicator(value: fraction, color: Colors.amber),
                if (state != null)
                  Text(
                    '$distance rimasti · ${(fraction * 100).round()}%',
                    style: const TextStyle(color: Colors.white),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _onGps() {
    if (!mounted) return;
    _updateGuide();
    if (_editing || _draft != null) {
      _centeredOnce =
          true; // la mappa è in mano a chi modifica una zona o un percorso
    } else if (_gps.fix != null && !_centeredOnce) {
      _centeredOnce = true;
      _follow = FollowMode.northUp;
      _track(zoom: _map.camera.zoom < 15 ? 16 : null);
    } else {
      _track();
    }
    setState(() {});
  }

  void _onZones() {
    if (mounted) setState(() {});
  }

  Future<void> _openZones() async {
    final a = await Navigator.push<ZonesAction>(
      context,
      MaterialPageRoute(
        builder: (_) => ZonesPage(manager: widget.zones, comuni: widget.comuni),
      ),
    );
    if (!mounted) return;
    switch (a) {
      case NewZone():
        _map.rotate(0);
        setState(() {
          _selected = null;
          _follow = FollowMode.free;
          _draft = ZoneDraft(widget.comuni, widget.names);
        });
      case ShowZone(:final zone):
        final b = zone.area.bounds;
        setState(() => _follow = FollowMode.free);
        _map.rotate(0);
        _map.fitCamera(
          CameraFit.bounds(
            bounds: LatLngBounds(
              LatLng(b.south, b.west),
              LatLng(b.north, b.east),
            ),
            padding: const EdgeInsets.all(40),
          ),
        );
      case null:
    }
  }

  void _closeDraft([Zone? created]) {
    final d = _draft;
    setState(() => _draft = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => d?.dispose());
    if (created != null) {
      widget.zones.add(created);
      unawaited(_openZones());
    }
  }

  void _select(SelectedPoint p) {
    if (_editing) return;
    if (_draft != null) return;
    HapticFeedback.selectionClick();
    final cam = _map.camera;
    final h = cam.nonRotatedSize.height;
    // Il riquadro in basso non deve coprire il punto.
    if (!p.mine && cam.latLngToScreenOffset(p.pos).dy > h * .6) {
      _follow = FollowMode.free;
      _map.move(p.pos, cam.zoom, offset: Offset(0, -h * .1));
    }
    setState(() => _selected = p);
  }

  /// Tocco breve: solo simboli e posizione, per non aprire nulla per sbaglio.
  void _onTap(LatLng p) {
    if (_editing) return _routeTap(p);
    final d = _draft;
    if (d != null) {
      if (d.mode == DraftMode.comuni) d.toggleAt(p);
      return;
    }
    final cam = _map.camera;
    final at = cam.latLngToScreenOffset(p);
    final me = _gps.fix?.pos;
    if (me != null && (cam.latLngToScreenOffset(me) - at).distance < 36) {
      _select(SelectedPoint(me, mine: true));
      return;
    }
    final poi = _showPois ? poiAt(cam, widget.pois, _poiGroups, at) : null;
    if (poi != null) {
      _select(SelectedPoint(poi.pos, poi: poi));
    } else if (_selected != null) {
      setState(() => _selected = null);
    }
  }

  /// Riporta la mappa sulla posizione, secondo la modalità attiva.
  void _track({double? zoom}) {
    final fix = _gps.fix;
    if (fix == null || _follow == FollowMode.free) return;
    var offset = Offset.zero;
    if (_follow == FollowMode.courseUp) {
      final h = _gps.heading;
      if (h != null) _map.rotate(-h);
      // Pilota nella parte bassa, per vedere più strada davanti.
      offset = Offset(0, _map.camera.nonRotatedSize.height * 0.2);
    } else {
      _map.rotate(0);
    }
    _map.move(fix.pos, zoom ?? _map.camera.zoom, offset: offset);
  }

  void _onFollowPressed() {
    HapticFeedback.mediumImpact();
    if (_gps.fix == null) {
      _centeredOnce = false;
      unawaited(_gps.resolve());
      return;
    }
    setState(
      () => _follow = _follow == FollowMode.northUp
          ? FollowMode.courseUp
          : FollowMode.northUp,
    );
    _track();
  }

  void _setView(MapView v) {
    setState(() {
      _view = v;
      _tileErrors = false;
    });
    _prefs.setString('view', v.name);
  }

  Future<void> _chooseView() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => StatefulBuilder(
      builder: (context, refresh) {
        void change(VoidCallback f) {
          f();
          refresh(() {});
        }

        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 8),
                for (final v in MapView.values)
                  ListTile(
                    minTileHeight: 64,
                    leading: Icon(
                      v == _view
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      size: 32,
                    ),
                    title: Text(v.label, style: const TextStyle(fontSize: 22)),
                    onTap: () => change(() => _setView(v)),
                  ),
                const Divider(),
                SwitchListTile(
                  value: _showTrails,
                  title: const Text(
                    'Strade, sterrati e sentieri',
                    style: TextStyle(fontSize: 20),
                  ),
                  onChanged: (on) => change(() {
                    setState(() => _showTrails = on);
                    _prefs.setBool('trails', on);
                  }),
                ),
                if (_showTrails) ...[
                  for (final k in TrailKind.values)
                    _legend(TrailSwatch.kind(k, neutral: _bySlope), k.label),
                  SwitchListTile(
                    value: _bySlope,
                    title: const Text(
                      'Difficoltà per pendenza',
                      style: TextStyle(fontSize: 20),
                    ),
                    subtitle: const Text(
                      'Conta solo la pendenza, non il fondo',
                    ),
                    onChanged: (on) => change(() {
                      setState(() => _bySlope = on);
                      _prefs.setBool('slope', on);
                    }),
                  ),
                  if (_bySlope)
                    for (final g in Grade.values)
                      _legend(TrailSwatch.grade(g), '${g.label}: ${g.range}'),
                ],
                SwitchListTile(
                  value: _showPois,
                  title: const Text(
                    'Punti di interesse',
                    style: TextStyle(fontSize: 20),
                  ),
                  onChanged: (on) => change(() {
                    setState(() => _showPois = on);
                    _prefs.setBool('pois', on);
                  }),
                ),
                if (_showPois)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final g in PoiGroup.values)
                          FilterChip(
                            label: Text(
                              g.label,
                              style: const TextStyle(fontSize: 16),
                            ),
                            selected: _poiGroups.contains(g),
                            onSelected: (on) => change(() {
                              setState(
                                () => on
                                    ? _poiGroups.add(g)
                                    : _poiGroups.remove(g),
                              );
                              _prefs.setStringList('poisOff', [
                                for (final x in PoiGroup.values)
                                  if (!_poiGroups.contains(x)) x.name,
                              ]);
                            }),
                          ),
                      ],
                    ),
                  ),
                SwitchListTile(
                  value: _showNames,
                  title: const Text(
                    'Nomi di paesi, frazioni e monti',
                    style: TextStyle(fontSize: 20),
                  ),
                  onChanged: (on) => change(() {
                    setState(() => _showNames = on);
                    _prefs.setBool('names', on);
                  }),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Text(
                    'Dati: Regione Campania. CTR 2020 (CC BY 4.0) e ortofoto '
                    'AGEA 2020. La mappa non indica dove è consentito '
                    'circolare in moto.',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _legend(Widget swatch, String label) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 4, 16, 4),
    child: Row(
      children: [
        swatch,
        const SizedBox(width: 16),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 16))),
      ],
    ),
  );

  void _onTileError(MapSource s, TileImage tile, Object error) {
    if (!mounted || (error is TileException && error.missing)) return;
    final c = tile.coordinates;
    _failed.add((s, TileId(c.z, c.x, c.y)));
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkErrors());
    // Un nuovo tentativo periodico, finché la rete non torna.
    _errorTimer ??= Timer(const Duration(seconds: 20), () {
      _errorTimer = null;
      if (!mounted) return;
      _failed.clear();
      _retry.add(null);
      _checkErrors();
    });
  }

  /// L'avviso compare solo se manca qualcosa di visibile sullo schermo.
  void _checkErrors() {
    if (!mounted) return;
    final b = _map.camera.visibleBounds;
    final box = GeoBox(b.south, b.west, b.north, b.east);
    final z = _map.camera.zoom.round();
    final show = _failed.any((f) {
      final (s, t) = f;
      if (!_view.sources.contains(s) || t.z != z.clamp(0, s.maxNativeZoom)) {
        return false;
      }
      final r = tileRange(box, t.z);
      return t.x >= r.x0 && t.x <= r.x1 && t.y >= r.y0 && t.y <= r.y1;
    });
    if (show != _tileErrors) setState(() => _tileErrors = show);
  }

  String? get _message => switch (_gps.status) {
    GpsStatus.serviceOff => 'GPS spento: tocca per attivarlo',
    GpsStatus.denied => 'Posizione non autorizzata: tocca per consentire',
    GpsStatus.deniedForever =>
      'Posizione bloccata: tocca per aprire le impostazioni',
    GpsStatus.searching =>
      _gps.fix == null ? 'Ricerca satelliti…' : 'Segnale GPS perso',
    _ =>
      _tileErrors
          ? 'Qui la mappa non è scaricata e la rete non risponde'
          : null,
  };

  bool get _messageTappable => const {
    GpsStatus.serviceOff,
    GpsStatus.denied,
    GpsStatus.deniedForever,
  }.contains(_gps.status);

  Widget _buttons() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (_guide != null) ...[
        BigButton(
          icon: Icons.stop,
          label: 'Termina guida',
          onPressed: _stopGuide,
          active: true,
        ),
        const SizedBox(height: 12),
        BigButton(
          icon: _sound ? Icons.volume_up : Icons.volume_off,
          label: _sound ? 'Disattiva audio' : 'Attiva audio',
          onPressed: () => setState(() => _sound = !_sound),
        ),
      ] else ...[
        BigButton(
          icon: Icons.route,
          label: 'Percorsi',
          active: widget.routes.visible != null,
          onPressed: _openRoutes,
        ),
        const SizedBox(height: 12),
        BigButton(
          icon: Icons.download_for_offline,
          label: 'Zone offline',
          active: widget.zones.active != null,
          onPressed: _openZones,
        ),
      ],
      const SizedBox(height: 12),
      BigButton(
        icon: Icons.layers,
        label: 'Tipo di mappa',
        onPressed: _chooseView,
      ),
      if (_gps.status != GpsStatus.unsupported) ...[
        const SizedBox(height: 12),
        BigButton(
          icon: switch (_follow) {
            FollowMode.free => Icons.location_searching,
            FollowMode.northUp => Icons.my_location,
            FollowMode.courseUp => Icons.navigation,
          },
          label: switch (_follow) {
            FollowMode.free => 'Centra sulla posizione',
            FollowMode.northUp => 'Orienta secondo la marcia',
            FollowMode.courseUp => 'Orienta a nord',
          },
          active: _follow != FollowMode.free,
          onPressed: _onFollowPressed,
        ),
      ],
    ],
  );

  /// Pulsanti e, se c'è un punto scelto, il suo riquadro: sotto i pulsanti sul
  /// telefono in verticale, di fianco dove c'è spazio in larghezza.
  Widget _controls() {
    if (_draft != null) return const SizedBox.shrink();
    final sel = _selected;
    if (sel == null) {
      return Align(
        alignment: Alignment.bottomRight,
        child: FittedBox(fit: BoxFit.scaleDown, child: _buttons()),
      );
    }
    final panel = PointPanel(
      point: sel,
      elevation: _elevation,
      names: widget.names,
      me: _gps.fix?.pos,
      onClose: () => setState(() => _selected = null),
    );
    return LayoutBuilder(
      builder: (_, c) => c.maxWidth > 600
          ? Stack(
              children: [
                Align(alignment: Alignment.bottomRight, child: _buttons()),
                Align(
                  alignment: Alignment.bottomLeft,
                  child: SizedBox(width: 420, child: panel),
                ),
              ],
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomRight,
                    child: FittedBox(fit: BoxFit.scaleDown, child: _buttons()),
                  ),
                ),
                const SizedBox(height: 12),
                panel,
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fix = _gps.fix;
    final live = _gps.status == GpsStatus.active;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _view == MapView.ctr
          ? SystemUiOverlayStyle.dark
          : SystemUiOverlayStyle.light,
      child: PopScope(
        canPop: !_editing && _draft == null && _selected == null,
        onPopInvokedWithResult: (popped, _) {
          if (popped) return;
          if (_editing) return unawaited(_closeRoute());
          if (_draft != null) {
            _closeDraft();
          } else {
            setState(() => _selected = null);
          }
        },
        child: Scaffold(
          body: Stack(
            children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: LatLng(
                    _prefs.getDouble('lat') ?? 40.93,
                    _prefs.getDouble('lon') ?? 14.70,
                  ),
                  initialZoom: _prefs.getDouble('zoom') ?? 14,
                  minZoom: _minZoom,
                  maxZoom: _maxZoom,
                  backgroundColor: _view == MapView.ctr
                      ? const Color(0xFFFAF8F2)
                      : const Color(0xFF3A3F36),
                  // La CTR è trasparente: la griglia si vedrebbe sotto la carta.
                  backgroundGridOptions: null,
                  onMapEvent: (event) {
                    if (event is MapEventRotate &&
                        event.source == MapEventSource.onMultiFinger) {
                      _manualCamera();
                    }
                  },
                  onTap: (_, p) => _onTap(p),
                  onLongPress: (_, p) => _select(SelectedPoint(p)),
                  onSecondaryTap: (_, p) => _select(SelectedPoint(p)),
                  onPositionChanged: (_, gesture) {
                    if (gesture) _manualCamera();
                    if (_failed.isNotEmpty) {
                      WidgetsBinding.instance.addPostFrameCallback(
                        (_) => _checkErrors(),
                      );
                    }
                  },
                ),
                children: [
                  if (_view == MapView.ctr) const _SeaBackground(),
                  for (final s in _view.sources)
                    TileLayer(
                      key: ValueKey(s),
                      tileDisplay: const TileDisplay.instantaneous(),
                      tileUpdateTransformer: zoomUpdates,
                      tileBuilder: switch (s) {
                        MapSource.relief => _softRelief,
                        _ => null,
                      },
                      minZoom: s == MapSource.ctr ? ctrMinZoom : 0,
                      tileProvider: _providers[s],
                      maxNativeZoom: s.maxNativeZoom,
                      maxZoom: s == MapSource.relief
                          ? ctrMinZoom - .001
                          : _maxZoom,
                      tileBounds: LatLngBounds(
                        LatLng(campania.south, campania.west),
                        LatLng(campania.north, campania.east),
                      ),
                      evictErrorTileStrategy:
                          EvictErrorTileStrategy.notVisibleRespectMargin,
                      reset: _retry.stream,
                      errorTileCallback: (t, e, _) => _onTileError(s, t, e),
                    ),
                  if (_showTrails)
                    TrailsLayer(store: widget.store, bySlope: _bySlope),
                  if (widget.zones.zones.isNotEmpty)
                    ZonesLayer(
                      zones: widget.zones.zones,
                      comuni: widget.comuni,
                      always: _draft != null,
                    ),
                  if (_draft case final d?) ComuniLayer(draft: d),
                  if (_showNames) NamesLayer(names: widget.names),
                  if (_showPois && _draft == null)
                    PoiLayer(pois: widget.pois, groups: _poiGroups),
                  if (_editing)
                    RouteLayer(
                      _plan.positions,
                      editing: true,
                      selected: _plan.selected,
                    )
                  else if (_draft == null && widget.routes.visible != null)
                    RouteLayer(widget.routes.visible!.positions),
                  if (fix != null) ...[
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: fix.pos,
                          radius: fix.accuracyM,
                          useRadiusInMeter: true,
                          color: const Color(0x332979FF),
                          borderColor: const Color(0x882979FF),
                          borderStrokeWidth: 1,
                        ),
                      ],
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: fix.pos,
                          width: PositionMarker.size,
                          height: PositionMarker.size,
                          // Senza direzione resta dritto sullo schermo.
                          rotate: _gps.heading == null,
                          child: PositionMarker(
                            heading: _gps.heading,
                            live: live,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (_selected case final sel? when !sel.mine)
                    MarkerLayer(
                      markers: [
                        if (sel.poi != null && _showPois)
                          Marker(
                            point: sel.pos,
                            width: 42,
                            height: 42,
                            child: const PoiRing(),
                          )
                        else
                          Marker(
                            point: sel.pos,
                            width: 44,
                            height: 56,
                            rotate: true,
                            alignment: Alignment.topCenter,
                            child: const PointPin(),
                          ),
                      ],
                    ),
                  Scalebar(
                    alignment: Alignment.bottomLeft,
                    padding: EdgeInsets.fromLTRB(
                      12,
                      0,
                      0,
                      36 + MediaQuery.paddingOf(context).bottom,
                    ),
                    lineColor: Colors.black,
                    textStyle: const TextStyle(
                      color: Colors.black,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      shadows: [Shadow(color: Colors.white, blurRadius: 4)],
                    ),
                  ),
                ],
              ),
              if (_draft case final d?)
                Positioned.fill(
                  child: ZoneEditor(
                    draft: d,
                    map: _map,
                    onCancel: _closeDraft,
                    onCreate: _closeDraft,
                  ),
                ),
              if (_editing)
                Positioned.fill(
                  child: RouteEditor(
                    plan: _plan,
                    save: _saveRoute,
                    elevation: _elevation,
                    refresh: () => setState(() {}),
                    close: _closeRoute,
                  ),
                )
              else
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Stack(
                      children: [
                        Align(
                          alignment: Alignment.topLeft,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (fix != null && _draft == null)
                                DashPanel(fix: fix, live: live),
                              if (_guide != null)
                                _guidance(widget.routes.visible!)
                              else if (_draft == null &&
                                  _selected == null &&
                                  widget.routes.visible != null) ...[
                                const SizedBox(height: 6),
                                _routeBanner(widget.routes.visible!),
                              ],
                              if (_message case final m?) ...[
                                const SizedBox(height: 8),
                                _Banner(
                                  m,
                                  onTap: _messageTappable
                                      ? () => unawaited(_gps.resolve())
                                      : null,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const Align(
                          alignment: Alignment.bottomLeft,
                          child: ColoredBox(
                            color: Color(0xAAFFFFFF),
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: 4),
                              child: Text(
                                '© Regione Campania, AGEA',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.black,
                                ),
                              ),
                            ),
                          ),
                        ),
                        _controls(),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Rilievo schiarito e in tono caldo, perché nomi e tracce risaltino.
Widget _softRelief(BuildContext context, Widget tile, TileImage image) =>
    ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        .50, 0, 0, 0, 124, //
        0, .50, 0, 0, 118, //
        0, 0, .50, 0, 98, //
        0, 0, 0, 1, 0, //
      ]),
      child: tile,
    );

/// Mare sotto il rilievo; da vicino la CTR ha invece lo sfondo carta.
class _SeaBackground extends StatelessWidget {
  const _SeaBackground();
  @override
  Widget build(BuildContext context) => MapCamera.of(context).zoom < ctrMinZoom
      ? const ColoredBox(color: Color(0xFFBCD6E6), child: SizedBox.expand())
      : const SizedBox.shrink();
}

/// Segnaposto del punto scelto, in un'unica forma: la punta cade esattamente
/// sul bordo inferiore, cioè sul punto.
class PointPin extends StatelessWidget {
  const PointPin({super.key});
  @override
  Widget build(BuildContext context) =>
      const CustomPaint(size: Size(44, 56), painter: _PinPainter());
}

class _PinPainter extends CustomPainter {
  const _PinPainter();
  @override
  void paint(Canvas canvas, Size size) {
    const r = 18.0;
    final c = Offset(size.width / 2, r + 3);
    final tip = Offset(size.width / 2, size.height);
    // Dalla punta partono le due tangenti alla testa rotonda.
    final a = math.acos(r / (tip.dy - c.dy));
    final shape = ui.Path()
      ..moveTo(tip.dx, tip.dy)
      ..arcTo(
        Rect.fromCircle(center: c, radius: r),
        math.pi / 2 + a,
        2 * math.pi - 2 * a,
        false,
      )
      ..close();
    canvas
      ..drawPath(shape, Paint()..color = const Color(0xFFD50000))
      ..drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFF5F0000),
      )
      ..drawCircle(c, 7, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_PinPainter old) => false;
}

/// Evidenza di un punto di interesse scelto: il suo simbolo c'è già.
class PoiRing extends StatelessWidget {
  const PoiRing({super.key});
  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: ShapeDecoration(
      shape: CircleBorder(side: BorderSide(color: Color(0xFFD50000), width: 5)),
    ),
  );
}

/// La iena sulla posizione: la punta del casco indica la direzione di marcia.
/// Senza direzione nota sta dritta dentro un cerchio; grigia se il segnale
/// è perso.
class PositionMarker extends StatelessWidget {
  const PositionMarker({super.key, required this.heading, required this.live});
  final double? heading;
  final bool live;

  static const size = 72.0;

  static const _grey = ColorFilter.matrix([
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    .2126, .7152, .0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  Widget build(BuildContext context) {
    Widget head = Image.asset(
      'assets/posizione.png',
      filterQuality: FilterQuality.medium,
    );
    if (!live) head = ColorFiltered(colorFilter: _grey, child: head);
    final h = heading;
    if (h == null) {
      return Container(
        margin: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(
            color: live ? const Color(0xFF2979FF) : Colors.grey,
            width: 3,
          ),
        ),
        child: head,
      );
    }
    // Il marcatore ruota con la mappa, quindi basta la direzione geografica.
    return Transform.rotate(angle: h * math.pi / 180, child: head);
  }
}

/// Velocità, quota e precisione, leggibili al volo.
class DashPanel extends StatelessWidget {
  const DashPanel({super.key, required this.fix, required this.live});
  final GpsFix fix;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final kmh = live ? '${(fix.speedMs * 3.6).round()}' : '–';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xE6141414),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _value(kmh, 'km/h', 40),
          const SizedBox(width: 20),
          _value('${fix.altitudeM?.round() ?? '–'}', 'm s.l.m.', 28),
          const SizedBox(width: 20),
          _value('±${fix.accuracyM.round()}', 'm GPS', 20),
        ],
      ),
    );
  }

  Widget _value(String v, String unit, double size) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        v,
        style: TextStyle(
          fontSize: size,
          height: 1.1,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      ),
      Text(unit, style: const TextStyle(fontSize: 13, color: Colors.white70)),
    ],
  );
}

class _Banner extends StatelessWidget {
  const _Banner(this.text, {this.onTap});
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFFFFB300),
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
      ),
    ),
  );
}
