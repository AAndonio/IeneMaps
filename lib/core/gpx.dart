import 'package:latlong2/latlong.dart';
import 'package:xml/xml.dart';

import 'geo.dart';

class GpxWaypoint {
  const GpxWaypoint(this.pos, this.name, {this.note = '', this.symbol = ''});
  final LatLng pos;
  final String name, note, symbol;
}

class GpxData {
  const GpxData({
    this.name = '',
    this.tracks = const [],
    this.waypoints = const [],
  });
  final String name;
  final List<({String name, List<TrackPoint> points})> tracks;
  final List<GpxWaypoint> waypoints;
}

String _text(XmlElement e, String tag) =>
    e.childElements
        .where((c) => c.localName == tag)
        .map((c) => c.innerText.trim())
        .firstOrNull ??
    '';

double? _finiteElevation(XmlElement e) {
  final value = double.tryParse(_text(e, "ele"));
  return value != null && value.isFinite ? value : null;
}

LatLng? _pos(XmlElement e) {
  final la = double.tryParse(e.getAttribute('lat') ?? '');
  final lo = double.tryParse(e.getAttribute('lon') ?? '');
  if (la == null ||
      lo == null ||
      !la.isFinite ||
      !lo.isFinite ||
      la.abs() > 90 ||
      lo.abs() > 180) {
    return null;
  }
  return LatLng(la, lo);
}

/// Legge tracce (`trk`), rotte (`rte`) e punti (`wpt`).
/// Lancia [FormatException] se il file non è un GPX valido.
GpxData parseGpx(String source) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(source);
  } on XmlException catch (e) {
    throw FormatException('File GPX non leggibile: ${e.message}');
  }
  final root = doc.rootElement;
  if (root.localName != 'gpx') {
    throw const FormatException('Il file non è un GPX');
  }

  List<TrackPoint> points(Iterable<XmlElement> els) => [
    for (final e in els)
      if (_pos(e) case final p?)
        TrackPoint(
          p,
          ele: _finiteElevation(e),
          time: DateTime.tryParse(_text(e, 'time')),
        ),
  ];

  final tracks = <({String name, List<TrackPoint> points})>[];
  final wpts = <GpxWaypoint>[];
  var name = '';
  for (final e in root.childElements) {
    switch (e.localName) {
      case 'metadata':
        name = _text(e, 'name');
      case 'trk':
        final p = points(
          e.descendantElements.where((c) => c.localName == 'trkpt'),
        );
        if (p.length > 1) tracks.add((name: _text(e, 'name'), points: p));
      case 'rte':
        final p = points(e.childElements.where((c) => c.localName == 'rtept'));
        if (p.length > 1) tracks.add((name: _text(e, 'name'), points: p));
      case 'wpt':
        if (_pos(e) case final p?) {
          wpts.add(
            GpxWaypoint(
              p,
              _text(e, 'name'),
              note: _text(e, 'desc'),
              symbol: _text(e, 'sym'),
            ),
          );
        }
    }
  }
  return GpxData(name: name, tracks: tracks, waypoints: wpts);
}

String writeGpx(GpxData d) {
  final b = XmlNodeBuilder();
  b.processing('xml', 'version="1.0" encoding="UTF-8"');
  b.element(
    'gpx',
    attributes: {
      'version': '1.1',
      'creator': 'IeneMaps',
      'xmlns': 'http://www.topografix.com/GPX/1/1',
    },
    nest: () {
      if (d.name.isNotEmpty) {
        b.element('metadata', nest: () => b.element('name', nest: d.name));
      }
      for (final w in d.waypoints) {
        b.element(
          'wpt',
          attributes: _attrs(w.pos),
          nest: () {
            b.element('name', nest: w.name);
            if (w.note.isNotEmpty) b.element('desc', nest: w.note);
            if (w.symbol.isNotEmpty) b.element('sym', nest: w.symbol);
          },
        );
      }
      for (final t in d.tracks) {
        b.element(
          'trk',
          nest: () {
            b.element('name', nest: t.name);
            b.element(
              'trkseg',
              nest: () {
                for (final p in t.points) {
                  b.element(
                    'trkpt',
                    attributes: _attrs(p.pos),
                    nest: () {
                      if (p.ele != null) {
                        b.element('ele', nest: p.ele!.toStringAsFixed(1));
                      }
                      if (p.time != null) {
                        b.element(
                          'time',
                          nest: p.time!.toUtc().toIso8601String(),
                        );
                      }
                    },
                  );
                }
              },
            );
          },
        );
      }
    },
  );
  return b.buildDocument().toXmlString(pretty: true);
}

Map<String, String> _attrs(LatLng p) => {
  'lat': p.latitude.toStringAsFixed(7),
  'lon': p.longitude.toStringAsFixed(7),
};
