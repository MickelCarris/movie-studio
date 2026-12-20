import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/art.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/cx.dart';
import 'package:gtest/golden_ui/characters_page.dart';
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('portraits', () async {
    final list = [...builtInCast(),
      GoldenCharacter(name: 'Priya', look: recolour(CharLook.malli, skin: const C3(0.45,0.29,0.19), top: const C3(0.2,0.35,0.7), bottom: const C3(0.55,0.25,0.65), accent: const C3(0.97,0.97,0.95), bindi: false)),
      GoldenCharacter(name: 'Ravi', look: recolour(CharLook.murugan, top: const C3(0.2,0.35,0.7), bottom: const C3(0.25,0.25,0.3), accent: const C3(0.75,0.2,0.15), hair: const C3(0.08,0.06,0.06), moustache: false)),
      GoldenCharacter(name: 'Kumar', look: recolour(CharLook.bala, top: const C3(0.75,0.2,0.15), bottom: const C3(0.2,0.35,0.7), glasses: false)),
      GoldenCharacter(name: 'Lakshmi', look: recolour(CharLook.grandma, top: const C3(0.15,0.5,0.5), accent: const C3(0.15,0.5,0.5), stick: false, glasses: false)),
    ];
    final rec = ui.PictureRecorder(); final cv = Canvas(rec);
    for (var i = 0; i < list.length; i++) {
      cv.save(); cv.translate((i % 6) * 210.0, (i ~/ 6) * 230.0);
      PortraitPainter(list[i]).paint(cv, const Size(200, 220)); cv.restore();
    }
    final img = await rec.endRecording().toImage(1260, 460);
    File('/tmp/portraits.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
  });
}
