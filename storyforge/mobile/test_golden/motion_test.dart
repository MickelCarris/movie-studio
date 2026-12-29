// Weight and follow-through: cloth and hair lag, swing on and settle; feet do not
// slide; nothing moves on a picture of a character that is not in a film.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/art.dart';
import 'package:gtest/golden/cx.dart';
import 'package:gtest/golden/motion.dart';

Cx canvas([Aff m = Aff.identity]) => Cx(ui.Canvas(ui.PictureRecorder()), m);

/// The hem of a skirt on somebody whose place at time t is [x].
List<double> hem(double Function(double t) x, double seconds, {double lean = 0}) {
  final shot = Object(), out = <double>[];
  for (var i = 0; i <= seconds * 30; i++) {
    enterFrame(shot, i / 30);
    final px = x(i / 30), f = watch(canvas(Aff.identity.translate(px, 0).rotate(lean).translate(-px, 0)), 'someone', px, 0, 2);
    final q = f.cloth('skirt', px - 20, px + 20, -80, px - 36, px + 36, -40);
    out.add(q(px, -40).$1 - px);
    leaveFrame();
  }
  return out;
}

void main() {
  test('outside a film everything hangs exactly as designed', () {
    final f = watch(canvas(), 'a', 100, 0, 2), q = f.cloth('skirt', 80, 120, -80, 64, 136, -40);
    for (final (x, y) in [(80.0, -80.0), (64.0, -40.0), (110.0, -55.0)]) {
      expect(q(x, y), (x, y));
    }
    expect(f.lag, 0);
    expect(f.dip, 0);
  });

  test('a skirt trails the walk, swings past at the stop and settles', () {
    final h = hem((t) => 100 * math.min(t, 1.5), 4.5);
    expect(h[40], lessThan(-1.5), reason: 'behind while walking');
    expect(h.sublist(46, 75).reduce(math.max), greaterThan(0.6), reason: 'swings on');
    expect(h.last.abs(), lessThan(2.2), reason: 'only the breeze is left');
    for (var i = 1; i < h.length; i++) {
      expect((h[i] - h[i - 1]).abs(), lessThan(4), reason: 'no jumps, frame $i');
    }
  });

  test('a cut to another place does not throw the clothes about', () {
    final h = hem((t) => t < 1 ? 0 : 900, 2);
    expect(h.map((v) => v.abs()).reduce(math.max), lessThan(2.2));
  });

  test('legs never come through the cloth', () {
    final shot = Object();
    for (var i = 0; i < 60; i++) {
      enterFrame(shot, i / 30);
      final x = i * 8.0, f = watch(canvas(), 'b', x, 0, 2);
      final q = f.cloth('drape', x - 20, x + 20, -80, x - 24, x + 24, -5, legs: (_) => (x - 22, x + 30));
      expect(q(x + 24, -5).$1, greaterThanOrEqualTo(x + 29.9));
      leaveFrame();
    }
  });

  test('the foot on the ground stays where it is: steps as long as the way', () {
    for (final (speed, run) in [(90.0, false), (130.0, false), (380.0, true)]) {
      final shot = Object();
      double? first;
      var last = 0.0;
      for (var i = 0; i <= 90; i++) {
        enterFrame(shot, i / 30);
        final f = watch(canvas(), 'c', speed * i / 30, 0, 2);
        last = f.walk(i / 30 * 1.05, run ? 104 : 54, run ? 1.3 : 0.55, run ? 2.9 : 1.75);
        if (i == 30) first = last;
        leaveFrame();
      }
      final way = speed * 2 / 2, f = math.sqrt(speed / 2 / (run ? 104 : 54)).clamp(0.45, 1.22);
      expect((last - first!) * (run ? 104 : 54) * f, closeTo(way, way * 0.06), reason: 'speed $speed');
    }
  });

  test('the same film twice looks the same, and a picture from the middle has its run-up', () {
    double x(double t) => 70 * t;
    expect(hem(x, 2), hem(x, 2));
    final shot = Object();
    expect(enterFrame(shot, 0), isFalse);
    expect(enterFrame(shot, 1 / 30), isFalse);
    expect(enterFrame(shot, 3), isTrue);
    expect(runUp(3).length, 9);
    expect(enterFrame(shot, 1), isTrue, reason: 'winding back');
    leaveFrame();
  });

  test('the foot rolls: heel first, flat, off the toes', () {
    expect(footTurn(math.pi / 2), lessThan(-0.3));
    expect(footTurn(math.pi * 0.9), 0);
    expect(footTurn(math.pi * 1.48), greaterThan(0.7));
  });
}
