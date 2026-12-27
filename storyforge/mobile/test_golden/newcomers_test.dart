// A script brings new characters, places, things and actions: the app finds
// them, makes the characters from the words, and the film uses them.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/ep4.dart';
import 'package:gtest/golden/newcomers.dart';
import 'package:gtest/golden/planner.dart';

CastBook book() => CastBook([...builtInCast(), ...ep4Characters().where((c) => !builtInCast().any((b) => b.name == c.name))]);

const script = '''
TITLE: The Visitor
CHARACTERS (not spoken)
- Malli - female, human - 9-year-old village girl
- Kutti - male, bird - Kaakai's baby crow, one round silver eye and one golden star eye, tiny, naughty
- Zyn - female alien, turquoise skin, three purple eyes, pink antennae, curious
- Ravi - male, human - 12-year-old boy, curly black hair, red shirt, blue shorts, loves his dog
- Mystery Man - never appears anywhere
SCENE 1 - Night. Inside the alien ship, blue light.
[Zyn floats a map in the air]
Zyn: Who planted my seed?
SCENE 2 - Morning. The village square, golden leaves drifting.
[Kutti flies in]
Kutti: Papa! There is a lady with three eyes!
[A small spaceship lands in the square]
[Bala juggles three mangoes]
Ravi: Is she from the city?
Mali: I think she is from the sky.
[Zyn gives the letter to Malli]
''';

void main() {
  test('finds everything new, and only that', () {
    final needs = findNeeds(parseScript(script), book());
    final got = {for (final n in needs) n.key: n};
    expect(got.keys, containsAll(['character:zyn', 'character:kutti', 'character:ravi', 'character:mali',
      'place:inside the alien ship', 'thing:small spaceship', 'action:juggles']));
    expect(got.containsKey('character:mystery man'), isFalse);
    expect(got.containsKey('character:malli'), isFalse);
    expect(got['character:mali']!.similar, 'Malli');
    expect(got['character:zyn']!.required, isTrue);
  });

  test('makes characters from the words', () {
    final cast = book();
    final p = parseScript(script);
    final made = {for (final n in ['Kutti', 'Zyn', 'Ravi']) n: characterFromWords(n, p.characters[n]!, cast)};
    final k = made['Kutti']!.look.creature!, z = made['Zyn']!.look.creature!;
    expect(k.plan, 'bird');
    expect([for (final e in k.eyes) e.kind], ['round', 'star']);
    expect(k.size, lessThan(0.5));
    expect(z.plan, 'biped');
    expect(z.eyes.length, 3);
    expect(z.top, 'antennae');
    expect(hexOf(z.body), '#33b3ad');
    final r = made['Ravi']!;
    expect(r.look.creature, isNull);
    expect(r.look.body, 'bala');
    expect(hexOf(r.look.top), '#c72e26');
    expect(r.look.glasses, isFalse);
    for (final c in made.values) {
      expect(cast.all.any((x) => x.enVoice == c.enVoice || x.taVoice == c.taVoice), isFalse, reason: '${c.name} has a voice of their own');
      // saved and loaded: exactly the same
      expect(GoldenCharacter.fromJson(c.toJson()).toJson().toString(), c.toJson().toString());
    }
  });

  test('species and eyes', () {
    expect(speciesOf('Meena', 'female, human - a woman who loves her cat'), 'person');
    expect(speciesOf('Meena', 'a girl afraid of ghosts'), 'person');
    expect(speciesOf('Tik', 'a small alien boy'), 'biped');
    expect(speciesOf('Moti', 'a brown dog'), 'quad');
    expect(speciesOf('Old Voice', "Grandma's mother, a soft warm old woman's voice humming inside the tree"), 'voice');
    expect(speciesOf('Kunju', "Kaakai's baby"), 'person');
    expect(eyesFrom('two different kinds of eyes', alien: false)!.length, 2);
    expect(eyesFrom('black crow, one silver eye', alien: false)!.length, 2);
    expect(eyesFrom('an alien with one big eye', alien: true)!.length, 1);
  });

  test('a bad answer from Gemini never breaks a character', () {
    final cast = book();
    for (final j in [
      <String, Object?>{}, {'type': 'creature'}, {'type': 'person', 'person': {'top': 'red', 'glasses': 'yes'}},
      {'type': 'creature', 'creature': {'plan': 'octopus', 'size': 'big', 'eyes': 'three', 'body': '#12'}},
    ]) {
      final c = characterFromAnswer('Zyn', 'an alien', j, cast);
      expect(c.name, 'Zyn');
    }
    final ok = characterFromAnswer('Zyn', 'an alien', {'type': 'creature', 'gender': 'female', 'speaks': 'softly',
      'creature': {'plan': 'blob', 'eyes': [{'kind': 'cat', 'color': '#ff0000', 'size': 9}]}}, cast);
    expect(ok.look.creature!.plan, 'blob');
    expect(ok.look.creature!.eyes.single.size, 1.6);
    expect(ok.taStyle, 'softly');
  });

  test('approved characters end the search, and the film plans with them', () {
    final cast = book();
    final p = parseScript(script.replaceAll('Mali:', 'Malli:'));
    for (final n in findNeeds(p, cast).where((n) => n.kind == NeedKind.character)) {
      cast.all.add(characterFromWords(n.name, n.about, cast));
    }
    expect(findNeeds(p, cast).where((n) => n.kind == NeedKind.character), isEmpty);
    final r = planEpisode(p, cast);
    expect(r.episode.check(), isEmpty);
    expect(r.episode.shots.any((s) => s.speaker == 'Zyn'), isTrue);
    expect(r.episode.shots.any((s) => s.kind == 'walk' && s.ex['who'] == 'Kutti' && s.ex['fly'] == 1), isTrue);
  });

  test('the written episodes ask for nothing they already have', () {
    final dir = Platform.environment['GOLDEN_SCRIPTS'] ?? '../../scripts';
    for (final f in ['ep4/ep4_part1', 'ep4/ep4_part2', 'ep5/ep5_part1', 'ep5/ep5_part2']) {
      final needs = findNeeds(parseScript(File('$dir/$f.txt').readAsStringSync()), book());
      print('$f: ${[for (final n in needs) '${n.key}${n.required ? '*' : ''}']}');
      expect(needs.where((n) => n.kind == NeedKind.character && n.name != 'Old Voice'), isEmpty);
    }
  });
}
