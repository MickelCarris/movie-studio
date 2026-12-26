import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/encoder.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/thumbnail.dart';

void main() {
  test('thumbnail: still from the film + up to three big words, 1280x720 PNG', () async {
    final f = FontLoader(subtitleFont)
      ..addFont(Future.value(File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await f.load();
    final d = Directory.systemTemp.createTempSync('th');
    final r = await Process.run('ffmpeg', ['-y', '-v', 'error', '-f', 'lavfi', '-i', 'testsrc=s=1280x720:r=30:d=4',
      '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '${d.path}/film.mp4']);
    expect(r.exitCode, 0);
    final still = await filmStill(ProcessRunner(d), '${d.path}/film.mp4', 2.0, '${d.path}/s.png');
    final codec = await ui.instantiateImageCodec(await still.readAsBytes());
    final img = (await codec.getNextFrame()).image;
    expect([img.width, img.height], [1280, 720]);
    expect(thumbnailWords('who is she really now'), 'WHO IS SHE');
    expect(thumbnailWords('மல்லி எங்கே?'), 'மல்லி எங்கே?');
    final png = await composeThumbnail(img, 'who is she');
    File('/tmp/thumb_test.png').writeAsBytesSync(png);
    final c2 = await ui.instantiateImageCodec(Uint8List.fromList(png));
    final out = (await c2.getNextFrame()).image;
    expect([out.width, out.height], [1280, 720]);
    // yellow letters are really drawn in the lower part
    final px = (await out.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    var yellow = 0;
    for (var y = 380; y < 700; y += 2) {
      for (var x = 40; x < 1240; x += 2) {
        final i = (y * 1280 + x) * 4;
        if (px.getUint8(i) > 230 && px.getUint8(i + 1) > 190 && px.getUint8(i + 2) < 80) yellow++;
      }
    }
    expect(yellow, greaterThan(3000));
  });
}
