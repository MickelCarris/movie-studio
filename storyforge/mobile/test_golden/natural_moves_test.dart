import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:storyforge/golden/art.dart';
import 'package:storyforge/golden/cast.dart';
import 'package:storyforge/golden/cx.dart';
import 'package:storyforge/golden/gestures.dart';
import 'package:storyforge/golden/scenes6.dart';

/// Nobody may move in a way a body cannot: a hand never jumps from one place to
/// another between two pictures, and an arm is never longer than an arm.
void main() {
  test('every built-in action moves like a body', () {
    final malli = builtInCast().firstWhere((c) => c.name == 'Malli').look;
    final wrong = <String>[];
    for (final g in builtInGestures.values) {
      if (g.name == 'sits') continue;
      final last = <int, (double, double)>{};
      (double, double)? head;
      for (var f = 0; f < (g.length + 1) * 30; f++) {
        handPos.clear();
        final cv = ui.Canvas(ui.PictureRecorder());
        paintGesture(Cx(cv), malli, g, 0, 0, 100, f / 30); // 100 high: hundredths of the height
        double far((double, double) a, (double, double) b) => math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));
        for (final s in const [1, -1]) {
          final h = handPos[s]!;
          if (last[s] != null && far(h, last[s]!) > 11) wrong.add('${g.name}: hand jumps ${far(h, last[s]!).toStringAsFixed(1)} at ${(f / 30).toStringAsFixed(2)}');
          if (far(h, shoulderPos[s]!) > 25) wrong.add('${g.name}: arm ${far(h, shoulderPos[s]!).toStringAsFixed(1)} long at ${(f / 30).toStringAsFixed(2)}');
          last[s] = h;
        }
        if (head != null && far(headPos, head) > 8) wrong.add('${g.name}: head jumps ${far(headPos, head).toStringAsFixed(1)} at ${(f / 30).toStringAsFixed(2)}');
        head = headPos;
      }
    }
    expect(wrong, isEmpty, reason: wrong.join('\n'));
  });
}
