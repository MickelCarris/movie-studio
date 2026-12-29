// The scary score: when it plays, what the script may ask for, and how it sounds
// on a phone's small speaker.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/newcomers.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden/score_scary.dart';

PlanResult plan(String script) => planEpisode(parseScript('TITLE: T\n$script'), CastBook.builtIn());
List<Map<String, Object>> scary(PlanResult r) => [for (final s in r.episode.sound) if (s['type'] == 'scary') s];

double db(Float64List x, double a, double b) {
  var s = 0.0;
  final i0 = (a * sr).floor(), i1 = math.min(x.length, (b * sr).floor());
  for (var i = i0; i < i1; i++) {
    s += x[i] * x[i];
  }
  return 10 * math.log(s / (i1 - i0) + 1e-12) / math.ln10;
}

/// Speech-like bursts, one second and a half long.
Wav voice() => Wav(Float64List.fromList([
      for (var i = 0; i < sr * 3 ~/ 2; i++) 0.3 * math.sin(2 * math.pi * 220 * i / sr) * (0.5 + 0.5 * math.sin(2 * math.pi * 4 * i / sr)),
    ]), sr);

void main() {
  test('a scary scene has scary music from start to end; a funny one does not', () {
    final r = plan('SCENE 1 - Night. The lane.\n[Fog rolls in]\n[A shadow moves behind Malli]\nMalli: Who is there?');
    final s = scary(r).single;
    expect([s['shot'], s['to']], [r.episode.shots.first.id, r.episode.shots.last.id]);
    expect(s['soft'], isNull);
    expect(r.episode.check(), isEmpty);
    expect(scary(plan('SCENE 1 - Morning. The village square.\n[Murugan slips on a banana peel]\n[Everyone laughs]')), isEmpty);
  });

  test('the script can ask for music, and those lines are not shown', () {
    final r = plan('SCENE 1 - Morning. The village square.\n[Malli walks in]\nMalli: Good morning!\n[Scary music starts]\nMalli: Why is it so quiet?\n[Music stops]\nBala: Malli!\nMusic: happy\nMalli: Bala!');
    expect(r.notes, isEmpty);
    expect(r.newActions, isEmpty);
    final said = {for (final s in r.episode.shots) if (s.talks) s.line!: s.id};
    final s = scary(r).single;
    expect([s['shot'], s['to']], [said['Why is it so quiet?'], said['Why is it so quiet?']]);
    final cues = [for (final c in r.episode.sound) if (c['type'] == 'cue') c['shot']];
    expect(cues, isNot(contains(said['Malli!'])));
    expect(cues, contains(said['Bala!']));
    // asked for before anything happens: the whole scene
    final w = plan('SCENE 1 - Day. Murugan\'s house.\n[Music: scary]\nMalli: Hello?');
    expect(scary(w).single['shot'], w.episode.shots.first.id);
    expect(plan('SCENE 1 - Day. The lane.\n[Rock music]\nMalli: Hello?').notes.single, contains('scary, chase, sad'));
    expect(findNeeds(parseScript('TITLE: T\nSCENE 1 - Day. The lane.\n[Scary music]\nMusic: chase\nMalli: Hello?'), CastBook.builtIn()), isEmpty);
  });

  test('music lines are told apart from things to see', () {
    for (final e in {
      'Scary music': 'scary', 'Suspenseful music plays': 'scary', 'Music: horror': 'scary', 'Tense background music rises': 'scary', 'Chase music': 'chase',
      'Music fades out': 'none', 'Silence': 'none', 'No music': 'none', 'Sad music': 'sad', 'Soft music in the background': 'happy',
      'Malli opens the music box': null, 'Bala dances to the music': null, 'Malli hears scary music': null, 'A shadow moves behind Malli': null, 'Everyone stands in silence': null,
    }.entries) {
      expect(musicNote(e.key), e.value, reason: e.key);
    }
  });

  test('running away: the music runs, then creeps again', () {
    final r = plan('SCENE 1 - Night. The lane. Horror.\n[Fog rolls in]\n[Malli runs away]\nMalli: Bala!\nBala: Here.\nMalli: Is it gone?');
    expect([for (final s in scary(r)) s['chase']], [null, 1, null]);
  });

  test('it climbs, holds its breath and strikes with the fright', () {
    for (final chase in [false, true]) {
      final x = scaryScore(40, frights: [20], chase: chase);
      expect(x.length, 40 * sr);
      expect(x.every((v) => v.isFinite && v.abs() <= 1), isTrue);
      final hush = db(x, 19.8, 19.98), strike = db(x, 20.0, 20.4);
      expect(strike - hush, greaterThan(10));
      expect(strike - db(x, 14, 16), greaterThan(4));
    }
    // very short scenes must not break it
    for (final d in [0.2, 1.0, 2.5]) {
      expect(scaryScore(d, frights: [0.5]).every((v) => v.isFinite), isTrue);
    }
  });

  test("a phone's small speaker can play it", () {
    final x = scaryScore(24), hi = hp(Float64List.fromList(x), 250);
    expect(db(hi, 2, 22), greaterThan(-26));
    final old = hp(Sfx().drone(24), 250);
    expect(db(hi, 2, 22) - db(old, 2, 22), greaterThan(0));
  });

  test('voices stay well above the music', () {
    final r = plan('SCENE 1 - Night. The lane. Horror.\n[A shadow moves behind Malli]\nMalli: Who is there?\nBala: Run!');
    final v = {for (final s in r.episode.shots) if (s.talks) s.id: voice()};
    final tl = planTimeline(r.episode.shots, v);
    final m = SoundMixer(tl)..voices(v, const {})..apply(r.episode.sound);
    final s = tl.shots.firstWhere((s) => s.shot.talks), a = s.t0 + s.lead, b = a + 1.4;
    print('voice ${db(m.vo, a, b)}  music ${db(m.mus, a, b)}  effects ${db(m.out, a, b)}');
    // the mixer halves the music and turns it down again under a voice
    expect(db(m.vo, a, b) - (db(m.mus, a, b) - 13), greaterThan(6));
    final all = m.mix();
    expect(db(all, a, b), greaterThan(-30));
  });
}
