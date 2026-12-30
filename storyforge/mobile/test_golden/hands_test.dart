// Hands like human hands: one finger after the other, nothing snaps, the wrist
// trails and settles, palms meet, and nothing stands still like a glove.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/arms.dart';
import 'package:gtest/golden/cx.dart';
import 'package:gtest/golden/hands.dart';
import 'package:gtest/golden/motion.dart';
import 'package:gtest/golden/scenes6.dart';

Cx canvas() => Cx(ui.Canvas(ui.PictureRecorder()));

/// A hand filmed at 30 pictures a second: its fingers and wrist in each one.
List<(List<double>, double)> film(int n, (String, double, double) Function(double t) at) {
  final shot = Object(), out = <(List<double>, double)>[];
  for (var i = 0; i < n; i++) {
    enterFrame(shot, i / 30);
    final f = watch(canvas(), 'c', 0, 0, 2);
    final (pose, x, y) = at(i / 30);
    final (s, w) = f.hand(('c', 1), handShape(pose), x, y, 0, 0);
    out.add((List.of(s), w));
    leaveFrame();
  }
  return out;
}

void main() {
  test('every hand shape has its 16 numbers', () {
    for (final p in handPoses) {
      expect(handShape(p).length, 16, reason: p);
    }
  });

  test('a hand closes finger by finger and never snaps', () {
    final f = film(60, (t) => (t < 0.5 ? 'open' : 'fist', 10, 10));
    final open = handShape('open'), fist = handShape('fist');
    double done(int i, int finger) => (f[i].$1[finger * 3 + 1] - open[finger * 3 + 1]) / (fist[finger * 3 + 1] - open[finger * 3 + 1]);
    for (var i = 1; i < f.length; i++) {
      for (var j = 0; j < 16; j++) {
        expect((f[i].$1[j] - f[i - 1].$1[j]).abs(), lessThan(0.75), reason: 'picture $i, number $j');
      }
    }
    expect(done(17, 0), greaterThan(done(17, 3) + 0.05), reason: 'the forefinger leads');
    for (var j = 0; j < 16; j++) {
      expect(f.last.$1[j], closeTo(fist[j], 0.03));
    }
  });

  test('the wrist trails behind a moving hand and settles again', () {
    final f = film(90, (t) => ('rest', 10, 10 + 12 * (t < 0.5 ? 0 : t > 0.9 ? 1 : (1 - math.cos((t - 0.5) / 0.4 * math.pi)) / 2)));
    final most = f.map((e) => e.$2.abs()).reduce(math.max);
    expect(most, inInclusiveRange(0.12, 0.8));
    expect(f.last.$2.abs(), lessThan(0.02));
  });

  test('clapping and praying: palms meet in the middle and face each other', () {
    for (final n in ['claps', 'prays']) {
      final g = builtInGestures[n]!;
      for (final side in [1, -1]) {
        expect(11.2 + g.handAt(0, side).$1, inInclusiveRange(0.4, 1.6), reason: n);
      }
    }
    expect(math.cos(handShape('press').last).abs(), lessThan(0.35), reason: 'seen from the edge');
    expect(math.sin(handShape('press').last), lessThan(0), reason: 'thumbs towards the own chest');
  });

  test('talking: the elbow hangs at the side, not out like a wing', () {
    for (final side in [1, -1]) {
      for (final (x, y) in [(9.5, 8.0), (7.6, 6.0), (-7.8, 13.0), (-5.5, 7.5)]) {
        final (e, _) = bendArm((0, 0), (side * x, y), 1, side);
        expect(e.$1 * side, inInclusiveRange(-2, 5.5), reason: '$x $y');
        expect(e.$2, greaterThan(9), reason: '$x $y');
      }
    }
  });

  test('talking hands take different shapes', () {
    final seen = <String>{};
    for (var seed = 0; seed < 20; seed++) {
      for (var t = 0.0; t < 6; t += 0.1) {
        if (talkingHand(1, t, 6, 'I was walking to the river and there was nobody.', seed) case final h?) seen.add(h.$3);
      }
    }
    expect(seen.length, greaterThanOrEqualTo(4));
  });
}
