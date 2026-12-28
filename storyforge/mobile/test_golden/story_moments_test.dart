// The Golden Seed world's own moments: what the line says is what is shown.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/ep4.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden/scenes.dart';

final cast = CastBook([...builtInCast(), ...ep4Characters().where((c) => !builtInCast().any((b) => b.name == c.name))]);

List<Shot> seen(String scene, String line) {
  final r = planEpisode(parseScript('TITLE: T\nSCENE 1 - $scene\n[$line]\nBala: Hello there.'), cast);
  expect(r.newActions, isEmpty, reason: line);
  return [for (final s in r.episode.shots) if (!s.talks) s];
}

void main() {
  const world = 'Inside the Tree World.', tree = 'Day. Beside the tree, everyone gathered.';
  test('each line becomes the right moment', () {
    expect(seen(tree, 'Valli arrives, ladle in hand, pulling Murugan by the towel').single.ex, containsPair('by', 'towel'));
    expect(seen(tree, 'The tree door bursts open with golden light').single.kind, 'door_open');
    expect(seen(tree, 'Bala, Kaakai and Murugan are pulled through the open door into the light').single.ex['who'], ['Bala', 'Kaakai', 'Murugan']);
    expect(seen(tree, 'Bala knocks on the bark three times').single.kind, 'knock');
    expect(seen("Day. Kandasamy's shop.", "Kandasamy's red book shakes in his hands").single.ex['acts'], ['holds shaking']);
    expect(seen("Day. Kandasamy's shop.", 'Kaakai lands on the shop counter').single.kind, 'crow_perch');
    expect([for (final s in seen(world, 'Bala finds a giant mountain of snacks and hugs it')) s.kind], ['cuddle', 'cuddle']);
    expect(seen(world, 'Kaakai pulls Bala away by his collar').single.ex['who'], ['Kaakai', 'Bala']);
    expect(seen(world, 'Malli plays a clapping game with a girl who looks exactly like her').single.ex['act'], 'clap');
    expect(seen(world, 'The second Malli speaks one beat late and never blinks').single.kind, 'twin');
    expect(seen(world, 'Malli pops a small bubble labelled "Valli"').single.ex['inside'], 'Valli');
    expect(seen(world, 'Murugan pops a bubble with a rupee sign on it').single.ex['label'], '\u20b9');
    expect(seen(world, 'Nobody hears her. The door closes into bark').single.ex['close'], 1);
    expect([for (final s in seen("Night. Malli's house.", "Kaakai's silver eye glints; Malli's eyes glow gold")) (s.ex['who'] as List).single], ['Kaakai', 'Malli']);
    expect([for (final s in seen("Night. Malli's house.", 'Bala freezes. Under the lamp, Malli has no shadow')) s.kind], ['act', 'shadowless']);
  });

  test('who is outside the tree is shown outside', () {
    final r = planEpisode(parseScript('''TITLE: T
SCENE 1 - Inside the Tree World; outside, Valli waits at the tree.
[Outside at the tree, Valli drops her ladle and blushes]
Valli: He remembers me!
Murugan: I do!'''), cast);
    for (final s in r.episode.shots) {
      final p = s.ex['place'] ?? s.ex['bg'];
      expect(p, s.speaker == 'Murugan' ? 'tree_world' : 'tree_door', reason: '${s.kind} ${s.ex}');
    }
  });

  test('every line of Episode 4 is acted, and every shot can be drawn', () async {
    final dir = Platform.environment['GOLDEN_SCRIPTS'] ?? '../scripts';
    for (final f in ['ep4/ep4_part1', 'ep4/ep4_part2']) {
      final r = planEpisode(parseScript(File('$dir/$f.txt').readAsStringSync()), cast);
      expect(r.newActions, isEmpty);
      expect(r.episode.check(), isEmpty);
      final see = [for (final s in r.episode.shots) if (!s.talks) s];
      final tl = planTimeline(see, {}), pl = await loadPlaces(Places(), see);
      for (final s in tl.shots) {
        for (final q in const [0.05, 0.5, 0.95]) {
          expect(await renderFrame(tl, s.t0 + s.d * q, pl, cast: cast, subtitles: false), hasLength(1280 * 720 * 4));
        }
      }
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
}
