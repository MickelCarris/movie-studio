// Arms like human arms: fixed bones, elbows that do not jump, hands that swing
// in a curve, wait, arrive on time and rest while the other one talks.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/arms.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden/scenes6.dart';

double far(Pt a, Pt b) => math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));

void main() {
  test('a hand never gets further than the arm is long, and no bone is stretched', () {
    for (final side in [1, -1]) {
      for (var x = -40.0; x <= 40; x += 4) {
        for (var y = -40.0; y <= 40; y += 4) {
          final (e, h) = bendArm((0, 0), (x, y), 1, side, stretch: 1);
          expect(far((0, 0), h), lessThanOrEqualTo(armReach + 0.01));
          // bent towards us a bone looks shorter, never longer (a folded elbow may sink a little)
          expect(far((0, 0), e), lessThan(upperArm * 1.35), reason: '$x $y');
          expect(far(e, h), lessThan(foreArm * 1.35), reason: '$x $y');
        }
      }
    }
  });

  test('the elbow moves smoothly while the hand goes round', () {
    for (final side in [1, -1]) {
      for (final r in [10.0, 15.0, 21.0]) {
        Pt? was;
        for (var i = 0; i <= 360; i++) {
          final a = i * math.pi / 180;
          final e = bendArm((0, 0), (math.sin(a) * r, math.cos(a) * r), 1, side).$1;
          if (was != null) expect(far(e, was), lessThan(1.6), reason: 'side $side, $r, $i degrees');
          was = e;
        }
      }
    }
  });

  test('a hand swings in a curve, softly, and arrives exactly', () {
    const a = (3.0, 21.0), b = (4.0, -20.0);
    expect(swingHand((0, 0), a, b, 0, 1), a);
    expect(swingHand((0, 0), a, b, 1, 1), b);
    expect(swingHand((0, 0), a, b, 0.5, 1).$1, greaterThan(12), reason: 'round the shoulder, not through the body');
    final first = far(a, swingHand((0, 0), a, b, 0.1, 1)), mid = far(swingHand((0, 0), a, b, 0.45, 1), swingHand((0, 0), a, b, 0.55, 1));
    expect(mid, greaterThan(first * 5));
    // from the chest to the mouth the hand stays in front of the body
    for (var q = 0.0; q <= 1; q += 0.1) {
      expect(swingHand((0, 0), (-9.8, 8), (-8.5, -11), q, 1).$1, lessThan(0));
    }
    // it waits, then goes, and is there on time
    expect(lateStart(1.0, 0, 3, 20), 0);
    expect(lateStart(3.0, 0, 3, 20), 1);
  });

  test('talking hands: they rest between, never jump, and stay in reach', () {
    for (final line in ['Why did you leave me alone?', 'Get out of my village now!', 'I was at home the whole evening.']) {
      for (var seed = 0; seed < 6; seed++) {
        for (final side in [1, -1]) {
          Pt? was;
          for (var t = 0.0; t < 5; t += 1 / 30) {
            final h = talkingHand(side, t, 5, line, seed);
            if (h == null) {
              was = null;
              continue;
            }
            final p = (h.$1, h.$2);
            expect(handPoses, contains(h.$3));
            expect(far((0, 0), p), lessThan(armReach + 1));
            if (was != null) expect(far(p, was), lessThan(5), reason: '$line $seed $t');
            was = p;
          }
          expect(talkingHand(side, 4.99, 5, line, seed) == null || far((3.6, 21.5), was!) < 3, isTrue, reason: 'down again at the end');
        }
      }
    }
  });

  test('gestures: no hand jumps from one place to the next', () {
    for (final g in builtInGestures.values) {
      for (final side in [1, -1]) {
        Pt? was;
        for (var t = 0.0; t < g.length; t += 1 / 60) {
          final h = g.handAt(t, side), p = (h.$1, h.$2);
          if (was != null) expect(far(p, was), lessThan(6), reason: '${g.name} at $t');
          was = p;
        }
      }
    }
  });

  test('covering and pointing lines are acted, not just stood through', () {
    Map<String, Object?> of(String line) => planEpisode(parseScript('TITLE: T\nSCENE 1 - Day. The village square.\nMalli: Hello.\n[$line]\n'), CastBook.builtIn()).episode.shots.last.ex.cast<String, Object?>();
    for (final l in ['Malli covers her mouth', 'Bala covers his ears', 'Bala covers his eyes', 'Bala points at the sky']) {
      expect(of(l)['stage'], isNotNull, reason: l);
    }
    expect('${of('Malli covers her mouth')['stage']}', isNot('${of('Malli covers her eyes')['stage']}'));
  });
}
