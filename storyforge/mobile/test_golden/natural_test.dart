// Natural people, hair, animals and places: drawn in every pose, turn and mood
// without a fault, blinking like people do, and quick enough for a phone.
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/art.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/cx.dart';
import 'package:gtest/golden/nature.dart';
import 'package:gtest/golden/newcomers.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden/real.dart';
import 'package:gtest/golden/rich_places.dart';
import 'package:gtest/golden/scenes.dart' show blinkAt;

void main() {
  Cx canvas() => Cx(ui.Canvas(ui.PictureRecorder()), Aff.identity);
  const looks = [CharLook.malli, CharLook.bala, CharLook.grandma, CharLook.murugan];

  test('every face, turn, mood and hair style is drawn', () {
    figureLight = lightFor('square');
    final c = canvas();
    for (final l in looks) {
      for (final e in ['smile', 'worried', 'angry', 'surprised', 'dazed', 'blank', 'smug', 'confused']) {
        for (final turn in [-1.0, 0.0, 0.7]) {
          person(c, l.body, 300, 700, 300, charLook: l, t: 1.3, expr: e, turn: turn, mouth: 0.6, blink: 0.3);
        }
      }
      person(c, l.body, 300, 700, 12, charLook: l, t: 1);
      person(c, l.body, 300, 700, 1400, charLook: l, t: 1, flip: -1, pose: 'kneel');
      personSide(c, l.body, 300, 700, 260, charLook: l, t: 1, phase: 0.3, run: true, dirn: -1, mouth: 0.5, blink: 1);
      personBack(c, l.body, 300, 700, 260, charLook: l, t: 1, arms: 1);
      personSit(c, l.body, 300, 700, 260, charLook: l, t: 1);
    }
    for (final (body, styles) in const [('malli', ['bob', 'buns', 'ponytail', 'braids']), ('bala', ['spiky', 'neat']), ('murugan', ['full', 'balding'])]) {
      for (final s in styles) {
        final l = CharLook(body: body, top: const C3(0.3, 0.5, 0.7), bottom: const C3(0.9, 0.9, 0.85), sleeve: const C3(0.3, 0.5, 0.7), accent: const C3(0.7, 0.2, 0.2), hairStyle: s, flower: true, moustache: true, glasses: true, bindi: true, earrings: true, dimples: true);
        person(c, body, 300, 700, 300, charLook: l);
        personSide(c, body, 300, 700, 300, charLook: l);
        personBack(c, body, 300, 700, 300, charLook: l);
      }
    }
    figureLight = null;
  });

  test('faces fit the words: warm lines smile, ordinary ones are calm', () {
    String face(String line) => '${planEpisode(parseScript('TITLE: T\nSCENE 1 - Day. The village square.\n$line\n'), CastBook.builtIn()).episode.shots.lastWhere((s) => s.line != null).ex['expr']}';
    expect(face('Bala: Wow! Can I hold it, please?'), 'smile');
    expect(face('Grandma: Come here, my little ones.'), 'smile');
    expect(face('Grandma: The rice is on the table.'), 'blank');
    expect(face('Murugan: The bus comes at four.'), 'blank');
    expect(face('Grandma: Something is wrong with the well tonight.'), 'worried');
    expect(face('Murugan: Get out of my house!'), 'angry');
    expect(face('Malli: Please help me!'), 'worried');
  });

  test('crow and animals are drawn standing, flying and walking', () {
    final c = canvas();
    for (final f in [-0.9, 0.0, 0.5, 0.9]) {
      crow(c, 300, 300, 200, 1.2, flap: f, look: f < 0 ? -1 : 1, mouth: 0.5, blink: f.abs());
    }
    for (final (n, d) in const [('Tommy', 'a brown dog'), ('Kili', 'a green parrot'), ('Naga', 'a snake'), ('Zyn', 'an alien')]) {
      final l = characterFromWords(n, d, CastBook.builtIn()).look;
      person(c, l.body, 300, 500, 240, charLook: l, t: 1);
      personSide(c, l.body, 300, 500, 240, charLook: l, t: 1, phase: 0.4);
    }
  });

  test('eyes blink, but not by the clock', () {
    final starts = <double>[];
    var was = 0.0;
    for (var t = 0.0; t < 60; t += 1 / 60) {
      final b = blinkAt(t, 2);
      expect(b, inInclusiveRange(0, 1));
      if (b > 0.5 && was <= 0.5) starts.add(t);
      was = b;
    }
    expect(starts.length, inInclusiveRange(14, 32));
    final gaps = {for (var i = 1; i < starts.length; i++) ((starts[i] - starts[i - 1]) * 5).round()};
    expect(gaps.length, greaterThan(5));
  });

  test('noise is steady and between 0 and 1; every place is painted', () {
    for (var i = 0; i < 500; i++) {
      final v = fbm(i * 0.37, i * -0.21);
      expect(v, inInclusiveRange(0, 1));
      expect(v, fbm(i * 0.37, i * -0.21));
    }
    for (final n in richPlaceNames) {
      paintRichPlace(canvas(), n);
    }
    stoneWall(canvas(), 0, 0, 400, 80, 30);
  });
}
