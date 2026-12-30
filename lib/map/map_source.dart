import 'dart:convert';
import 'dart:typed_data';

import '../core/geo.dart';

/// Livello delle tile di quota: un valore ogni 7 m circa.
const elevationZoom = 14;

const _host = 'https://geomaps.regione.campania.it';

/// Sorgenti dati del SIT della Regione Campania.
enum MapSource {
  ctr('ctr', 'png', 17),
  ortho('ortofoto', 'jpg', 19),

  /// Rilievo ombreggiato dal modello del terreno, per le viste d'insieme.
  relief('rilievo', 'png', 12),

  /// Strade e sentieri vettoriali, a celle di livello 13. Se cambia la
  /// richiesta va cambiato anche il nome, per non rileggere i dati vecchi.
  trails('strade_quota', 'json', 13),

  /// Quote del terreno in metri, da leggere e non da mostrare.
  elevation('quote', 'tif', elevationZoom);

  const MapSource(this.id, this.ext, this.maxNativeZoom);

  /// Nome della cartella su disco.
  final String id;
  final String ext;
  final int maxNativeZoom;

  /// Vero se [b] è una risposta utilizzabile: ArcGIS può restituire errori in
  /// JSON o HTML anche con codice 200.
  bool accepts(Uint8List b) {
    if (b.length < 9) return false;
    if (this == MapSource.trails) {
      final head = String.fromCharCodes(b.take(400));
      return b.last == 0x7D &&
          head.startsWith('{') &&
          !head.contains('"error"');
    }
    if (this == MapSource.elevation) {
      return b[0] == 0x49 && b[1] == 0x49 && b[2] == 42 && b[3] == 0;
    }
    return (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) ||
        (b[0] == 0xFF && b[1] == 0xD8);
  }

  Uri url(TileId t) => switch (this) {
    // Cache di tile già pronte: attenzione, l'ordine è z/riga/colonna.
    MapSource.ctr => Uri.parse(
      '$_host/federated/rest/services/Amministrativo/CTR2020_cache'
      '/MapServer/tile/${t.z}/${t.y}/${t.x}',
    ),
    // L'ortofoto non ha tile: si chiede al server il ritaglio equivalente.
    MapSource.ortho =>
      Uri.parse(
        '$_host/server/rest/services/AGEA/sinfonia_ambiente_sde_agea_2020'
        '/ImageServer/exportImage',
      ).replace(
        queryParameters: {
          'bbox': t.bbox3857.join(','),
          'bboxSR': '3857',
          'imageSR': '3857',
          'size': '256,256',
          'format': 'jpg',
          'f': 'image',
        },
      ),
    MapSource.relief =>
      Uri.parse(
        '$_host/server/rest/services/Amministrativo/CTR_DTM5m'
        '/ImageServer/exportImage',
      ).replace(
        queryParameters: {
          'bbox': t.bbox3857.join(','),
          'bboxSR': '3857',
          'imageSR': '3857',
          'size': '256,256',
          'format': 'png32', // trasparente sul mare
          'renderingRule': jsonEncode({
            'rasterFunction': 'Hillshade',
            'rasterFunctionArguments': {
              'Azimuth': 315,
              'Altitude': 45,
              // Da lontano il rilievo va accentuato per restare visibile.
              'ZFactor': switch (t.z) {
                <= 9 => 6,
                10 => 4,
                11 => 3,
                _ => 2,
              },
            },
            'variableName': 'DEM',
          }),
          'f': 'image',
        },
      ),
    MapSource.elevation =>
      Uri.parse(
        '$_host/server/rest/services/Amministrativo/CTR_DTM5m'
        '/ImageServer/exportImage',
      ).replace(
        queryParameters: {
          'bbox': t.bbox3857.join(','),
          'bboxSR': '3857',
          'imageSR': '3857',
          'size': '256,256',
          'format': 'tiff',
          'compression': 'LZ77', // in pratica il portale risponde in LZW
          'pixelType': 'S16',
          'interpolation': 'RSP_BilinearInterpolation',
          'f': 'image',
        },
      ),
    MapSource.trails =>
      Uri.parse(
        '$_host/federated/rest/services/Amministrativo/CTR2020/MapServer/3/query',
      ).replace(
        queryParameters: {
          // Assi delle strade, sentieri, mulattiere, tratturi.
          'where':
              "tipo LIKE 'ASSE1%' OR tipo LIKE 'ASSE2%' OR tipo LIKE '221306%' "
              "OR tipo LIKE '221500%' OR tipo='22150100'",
          'geometry': t.bbox3857.join(','),
          'geometryType': 'esriGeometryEnvelope',
          'inSR': '3857',
          'outSR': '4326',
          'outFields': 'objectid,tipo',
          'returnZ': 'true', // quota di ogni vertice, per la pendenza
          'geometryPrecision': '6',
          'maxAllowableOffset': '0.000005',
          'f': 'json',
        },
      ),
  };
}

/// Sotto questo zoom la CTR è un ammasso di puntini: si usa il rilievo.
const ctrMinZoom = 13.0;

/// Viste selezionabili dall'utente.
enum MapView {
  ctr('CTR', [MapSource.relief, MapSource.ctr]),
  ortho('Ortofoto', [MapSource.ortho]),
  hybrid('Ortofoto + CTR', [MapSource.ortho, MapSource.ctr]);

  const MapView(this.label, this.sources);
  final String label;
  final List<MapSource> sources;
}

/// Territorio coperto dalle mappe.
const campania = GeoBox(39.95, 13.70, 41.55, 15.85);
