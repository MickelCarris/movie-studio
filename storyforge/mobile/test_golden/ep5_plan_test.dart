import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/ep4.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden/props.dart';

void main() {
  test('Episode 5 scripts plan with no problems', () {
    final cast = CastBook([...builtInCast(), ...ep4Characters(),
      GoldenCharacter(name: 'Old Voice', kind: 'voice', enVoice: 'bf_isabella', taVoice: 'Sulafat', taStyle: 'x')]);
    for (final part in ['1', '2']) {
      final r = planEpisode(parseScript(File('/home/claude/rel/storyforge/scripts/ep5/ep5_part$part.txt').readAsStringSync()), cast,
          props: propBook.keys.toSet());
      for (final s in r.episode.shots) {
        print('P$part ${s.id} ${s.kind} ${s.speaker ?? ''} ${s.ex}');
      }
      print('notes: ${r.notes}');
      expect(r.episode.check(), isEmpty);
    }
  });
}
