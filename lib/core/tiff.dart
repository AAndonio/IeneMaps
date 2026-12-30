import 'dart:typed_data';

/// Griglia di quote in metri.
class HeightGrid {
  const HeightGrid(this.width, this.height, this.values);
  final int width, height;
  final Int16List values;

  /// Quota interpolata; [x] e [y] in pixel, col centro del primo in (0,0).
  /// Null dove manca il dato: il portale usa 0 per il mare.
  double? at(double x, double y) {
    x = x.clamp(0, width - 1);
    y = y.clamp(0, height - 1);
    final x0 = x.floor(), y0 = y.floor();
    final x1 = x0 + 1 < width ? x0 + 1 : x0;
    final y1 = y0 + 1 < height ? y0 + 1 : y0;
    final fx = x - x0, fy = y - y0;
    var sum = 0.0, weight = 0.0;
    for (final (px, py, w) in [
      (x0, y0, (1 - fx) * (1 - fy)),
      (x1, y0, fx * (1 - fy)),
      (x0, y1, (1 - fx) * fy),
      (x1, y1, fx * fy),
    ]) {
      final v = values[py * width + px];
      if (v == 0 || v < -50) continue;
      sum += v * w;
      weight += w;
    }
    return weight < .5 ? null : sum / weight;
  }
}

/// Legge il TIFF a riquadri, interi a 16 bit con o senza LZW, prodotto dal
/// servizio delle quote. Lancia [FormatException] per ogni altra variante.
HeightGrid decodeHeightTiff(Uint8List b) {
  try {
    return _decode(b);
  } on RangeError {
    throw const FormatException('TIFF troncato');
  }
}

HeightGrid _decode(Uint8List b) {
  final d = ByteData.sublistView(b);
  const le = Endian.little;
  if (b[0] != 0x49 || b[1] != 0x49 || d.getUint16(2, le) != 42) {
    throw const FormatException('non è un TIFF');
  }
  final tags = <int, List<int>>{};
  final ifd = d.getUint32(4, le);
  for (var i = 0; i < d.getUint16(ifd, le); i++) {
    final e = ifd + 2 + 12 * i;
    final type = d.getUint16(e + 2, le), count = d.getUint32(e + 4, le);
    if (type != 3 && type != 4) continue;
    final size = type == 3 ? 2 : 4;
    final at = count * size <= 4 ? e + 8 : d.getUint32(e + 8, le);
    if (at + count * size > b.length) throw const FormatException('troncato');
    tags[d.getUint16(e, le)] = [
      for (var k = 0; k < count; k++)
        type == 3 ? d.getUint16(at + k * 2, le) : d.getUint32(at + k * 4, le),
    ];
  }
  int tag(int t, int fallback) => tags[t]?.first ?? fallback;
  final w = tag(256, 0), h = tag(257, 0), tw = tag(322, 0), th = tag(323, 0);
  final lzw = tag(259, 1) == 5;
  if (tag(258, 0) != 16 ||
      tag(317, 1) != 1 ||
      (!lzw && tag(259, 1) != 1) ||
      w == 0 ||
      h == 0 ||
      tw == 0 ||
      th == 0) {
    throw const FormatException('variante TIFF non gestita');
  }
  final offsets = tags[324]!, sizes = tags[325]!;
  final out = Int16List(w * h);
  final across = (w + tw - 1) ~/ tw;
  for (var i = 0; i < offsets.length; i++) {
    final raw = Uint8List.sublistView(b, offsets[i], offsets[i] + sizes[i]);
    final data = ByteData.sublistView(lzw ? _lzw(raw, tw * th * 2) : raw);
    final ox = (i % across) * tw, oy = (i ~/ across) * th;
    for (var y = 0; y < th && oy + y < h; y++) {
      for (var x = 0; x < tw && ox + x < w; x++) {
        out[(oy + y) * w + ox + x] = data.getInt16((y * tw + x) * 2, le);
      }
    }
  }
  return HeightGrid(w, h, out);
}

/// LZW nella variante TIFF: bit più significativi prima, cambio anticipato.
Uint8List _lzw(Uint8List src, int length) {
  final out = Uint8List(length);
  // Ogni voce è un tratto già scritto in uscita: inizio e lunghezza.
  final start = Int32List(4097), len = Int32List(4097);
  var next = 258, bits = 9, buffer = 0, have = 0, n = 0;
  var prevStart = -1, prevLen = 0;
  for (final byte in src) {
    buffer = (buffer << 8 | byte) & 0xFFFFFF;
    have += 8;
    if (have < bits) continue;
    have -= bits;
    final code = buffer >> have & ((1 << bits) - 1);
    if (code == 257) break;
    if (code == 256) {
      next = 258;
      bits = 9;
      prevStart = -1;
      continue;
    }
    final at = n;
    if (code < 256) {
      out[n++] = code;
    } else {
      final int s, l;
      if (code < next) {
        (s, l) = (start[code], len[code]);
      } else if (code == next && prevStart >= 0) {
        (s, l) = (prevStart, prevLen + 1);
      } else {
        throw const FormatException('LZW non valido');
      }
      for (var k = 0; k < l; k++) {
        out[n++] = out[s + k];
      }
    }
    if (prevStart >= 0 && next < 4096) {
      // La voce precedente più il primo byte di questa: sono contigui.
      start[next] = prevStart;
      len[next] = prevLen + 1;
      next++;
    }
    prevStart = at;
    prevLen = n - at;
    bits = next >= 2047
        ? 12
        : next >= 1023
        ? 11
        : next >= 511
        ? 10
        : 9;
  }
  if (n != length) throw const FormatException('LZW incompleto');
  return out;
}
