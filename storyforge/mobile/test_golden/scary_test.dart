// Mystery and fear: each line gets its moment, and the whole scene its mood.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/art.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden/scenes.dart';

PlanResult plan(String scene, List<String> lines) =>
    planEpisode(parseScript('TITLE: T\nSCENE 1 - $scene\n${lines.map((l) => '[$l]').join('\n')}\nBala: Did you hear that?\nMalli: Yes.'), CastBook.builtIn());

void main() {
  const lines = {
    'A shadow moves behind Malli': 'dark figure', 'A dark figure stands in the lane': 'dark figure', 'A hand comes out of the tree and grabs Bala': 'root hand',
    "The roots wrap around Malli's legs": 'roots', 'A face appears in the bark': 'bark face', 'The door creaks open by itself': 'door',
    'Someone knocks on the door': 'door', 'The lamp flickers': 'lamp', 'The swing moves by itself': 'swing', 'Small footprints appear on the ground': 'footprints',
    'Malli hides under the blanket': 'blanket', 'Malli looks in the mirror and her reflection smiles': 'mirror', 'The tree breathes': 'tree heart',
    'Bala walks slowly to the tree and touches the bark': 'tree heart',
  };
  test('each line has its moment, its sounds exist, and it can be drawn', () async {
    for (final e in lines.entries) {
      final r = plan('Night. Beside the tree.', [e.key]);
      expect(r.newActions, isEmpty, reason: e.key);
      expect(r.episode.check(), isEmpty, reason: e.key);
      final s = r.episode.shots.lastWhere((s) => !s.talks && s.kind == 'stage');
      expect([for (final t in (s.ex['stage'] as Map)['things'] as List) (t as Map)['what']], contains(e.value), reason: e.key);
      for (final x in r.episode.sound) {
        if (x['fx'] != null) expect(soundNames, contains(x['fx']), reason: e.key);
      }
      final tl = planTimeline([s], {}), pl = await loadPlaces(Places(), [s]);
      for (final q in const [0.05, 0.6, 0.97]) {
        expect(await renderFrame(tl, tl.total * q, pl, cast: CastBook.builtIn(), subtitles: false), hasLength(1280 * 720 * 4));
      }
    }
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('a frightening scene stays frightening; a funny one does not become it', () {
    final r = plan('Night. The lane.', ['Fog rolls in', 'A shadow moves behind Malli']);
    expect([for (final s in r.episode.shots) s.ex['dread']], everyElement(1));
    expect([for (final s in r.episode.shots) if (s.talks) s.ex['cam']], everyElement('creep'));
    expect([for (final s in r.episode.shots.skip(1)) s.ex['weather']], everyElement('fog'));
    final f = plan('Morning. The village square.', ['Murugan slips on a banana peel', 'Everyone laughs']);
    expect([for (final s in f.episode.shots) s.ex['dread']], everyElement(isNull));
  });

  test('who speaks is not who runs', () {
    final s = plan('Night. The lane.', ['Grandma tells Malli to run']).episode.shots.first;
    expect(s.kind, 'stage');
    expect(s.ex['who'], ['Grandma', 'Malli']);
  });

  test('new sounds are heard and never too loud', () {
    final fx = Sfx(7);
    for (final n in const ['whispers', 'sting', 'rain']) {
      final Float64List x = fx.make(n, 2, const {});
      final peak = x.fold(0.0, (double a, b) => b.abs() > a ? b.abs() : a);
      expect(peak, inInclusiveRange(0.05, 1.0), reason: n);
    }
  });

  test('painted characters are the default, and the old flat look is still there', () async {
    final s = [const Shot('a', 'cu', speaker: 'Malli', line: 'x', ex: {'bg': 'square'})];
    final tl = Timeline([Planned(s.first, 0, 2, 0, null)], 2), pl = await loadPlaces(Places(), s);
    expect(paintedFigures, isTrue);
    final a = await renderFrame(tl, 1, pl, cast: CastBook.builtIn(), subtitles: false);
    paintedFigures = false;
    final b = await renderFrame(tl, 1, pl, cast: CastBook.builtIn(), subtitles: false);
    paintedFigures = true;
    expect(a, isNot(equals(b)));
  });
}
