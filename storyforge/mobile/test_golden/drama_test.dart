import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:storyforge/golden/audio.dart';
import 'package:storyforge/golden/bgs.dart';
import 'package:storyforge/golden/cast.dart';
import 'package:storyforge/golden/drama.dart';
import 'package:storyforge/golden/episode.dart';
import 'package:storyforge/golden/film_maker.dart';
import 'package:storyforge/golden/planner.dart';

const _dark = '''
TITLE: No Shadow
STYLE: dark
SCENE 1 - Day. Village square.
[Bala and Malli stand in the square]
Bala (coldly): What did I give you?
Malli (smiles): A flower, Bala.
Bala (thinks): It was a murukku. She does not know.
Bala: The real Malli would never forget.
[Close-up of Malli's eyes]
Malli: Then I do not need to smile any more!
''';

void main() {
  test('a dark script gets its looks, and an ordinary one stays as it was', () {
    final ep = planEpisode(parseScript(_dark), CastBook(builtInCast())).episode;
    expect(ep.check(), isEmpty);
    expect(ep.shots.every((s) => dramaLooks.contains(s.ex['drama'])), isTrue);
    String look(String line) => ep.shots.firstWhere((s) => (s.line ?? '').contains(line)).ex['drama'] as String;
    expect(look('What did'), 'shadow');
    expect(look('It was a murukku'), 'mind');
    expect(look('smile any more'), 'red');
    final eyes = ep.shots.where((s) => s.ex['drama'] == 'eyes').first;
    expect(eyes.ex['who'], 'Malli');
    // nobody hears a thought: no startled look right after it
    final mind = ep.shots.indexWhere((s) => s.ex['drama'] == 'mind');
    expect(ep.shots[mind + 1].ex['drama'], isNot('eyes'));
    final plain = planEpisode(parseScript(_dark.replaceFirst('STYLE: dark\n', '').replaceAll(RegExp(r' \((coldly|thinks)\)'), '').replaceFirst("[Close-up of Malli's eyes]\n", '')), CastBook(builtInCast())).episode;
    expect(plain.shots.any((s) => s.ex['drama'] != null), isFalse);
  });

  test('"Dark style" in a scene line does not turn the day into night', () {
    final p = parseScript('SCENE 1 - Day. Village square. Dark style.\nMalli: Hello.\nSCENE 2 - Day. Village square.\nMalli: Hello.');
    expect(p.scenes.first.dark, isTrue);
    expect(placeFor(p.scenes.first.heading), 'square');
    expect(p.scenes.last.dark, isFalse);
  });

  test('every look fills the whole picture: no empty edge', () async {
    final ep = planEpisode(parseScript(_dark), CastBook(builtInCast())).episode;
    final v = {for (final s in ep.shots) if (s.talks) s.id: Wav(Float64List(24000 * 2), 24000)};
    final tl = planTimeline(ep.shots, v), pl = await loadPlaces(Places(), ep.shots);
    for (final s in tl.shots) {
      final b = await renderFrame(tl, s.t0 + s.d * 0.95, pl, subtitles: false, cast: ep.cast);
      for (var i = 3; i < b.length; i += 4 * 97) {
        expect(b[i], 255, reason: 'see-through in ${s.id} ${s.ex['drama']}');
      }
    }
  });
}
