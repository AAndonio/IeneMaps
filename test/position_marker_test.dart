import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leiene_maps/ui/map_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('la punta indica la direzione di marcia', (tester) async {
    Future<ui.Image> shot(double? heading, {bool live = true}) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: key,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SizedBox.square(
                dimension: PositionMarker.size,
                child: PositionMarker(heading: heading, live: live),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => precacheImage(
          const AssetImage('assets/posizione.png'),
          key.currentContext!,
        ),
      );
      await tester.pump();
      final b =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = (await tester.runAsync(() => b.toImage(pixelRatio: 4)))!;
      final out = Platform.environment['MARKER_OUT'];
      if (out != null) {
        final png = await tester.runAsync(
          () => img.toByteData(format: ui.ImageByteFormat.png),
        );
        File('$out/marker_${heading?.round()}_$live.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
      }
      return img;
    }

    /// Pixel verdi del casco: il loro baricentro sta dal lato della punta.
    Future<(Offset, int)> helmet(ui.Image i) async {
      final d = (await tester.runAsync(i.toByteData))!;
      var sum = Offset.zero;
      var n = 0;
      for (var y = 0; y < i.height; y++) {
        for (var x = 0; x < i.width; x++) {
          final p = d.getUint32((y * i.width + x) * 4);
          final r = p >> 24 & 255, g = p >> 16 & 255, b = p >> 8 & 255;
          if (g > r + 12 && g > b + 25) {
            sum += Offset(x - i.width / 2, y - i.height / 2);
            n++;
          }
        }
      }
      return (n == 0 ? Offset.zero : sum / n.toDouble(), n);
    }

    final (north, _) = await helmet(await shot(0));
    expect(north.dy, lessThan(-20));
    expect(north.dx.abs(), lessThan(8));
    final (east, _) = await helmet(await shot(90));
    expect(east.dx, greaterThan(20));
    expect(east.dy.abs(), lessThan(8));
    final (south, _) = await helmet(await shot(180));
    expect(south.dy, greaterThan(20));
    final (still, _) = await helmet(await shot(null));
    expect(still.dy, lessThan(0));
    // Segnale perso: nessun colore.
    expect((await helmet(await shot(90, live: false))).$2, 0);
  });
}
