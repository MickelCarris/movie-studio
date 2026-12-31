// Every action by every character is drawn to its end: a film must never hang.
// (Grandma dropping something once made the app wait for ever: her stick hand
// was asked for a place that could not be reckoned.)
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/art.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/cx.dart';
import 'package:gtest/golden/gestures.dart';
import 'package:gtest/golden/scenes6.dart' show builtInGestures;

void main() {
  for (final ch in builtInCast().where((c) => c.kind == 'person')) {
    test('${ch.name} can do every action', () {
      for (final g in builtInGestures.values) {
        for (final q in const [0.0, 0.3, 0.6, 1.0]) {
          final rec = ui.PictureRecorder(), c = Cx(ui.Canvas(rec));
          paintGesture(c, ch.look, g, 640, 650, 400, g.length * q);
          rec.endRecording().dispose();
          for (final p in handPos.values) {
            expect(p.$1.isFinite && p.$2.isFinite, isTrue, reason: '${ch.name} ${g.name} at $q');
          }
        }
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
