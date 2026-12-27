import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/ep4.dart';
import 'package:gtest/golden/planner.dart';

void main() {
  test('each scene gets music that fits its mood', () {
    expect(sceneMood('Day. Kandasamy shop.', ['Four hundred rupees, Murugan.', 'Who is Valli?'], false), 'funny');
    expect(sceneMood('Night.', ['A tear rolls down', 'I will never forget him', 'I miss you'], true), 'sad');
    expect(sceneMood('Night. Square.', ['They jump for joy', 'Half for you, half for me'], true), 'happy');
    expect(sceneMood('The world inside the tree, golden mist.', ['Golden lights rise'], false), 'magic');
    expect(sceneMood('Night. Outside.', ['Shadow... nowhere.'], true), 'eerie');
    final cast = CastBook([...builtInCast(), ...ep4Characters(),
      GoldenCharacter(name: 'Old Voice', kind: 'voice', enVoice: 'bf_isabella', taVoice: 'Sulafat', taStyle: 'x')]);
    for (final part in ['1', '2']) {
      final script = parseScript(File('/home/claude/rel/storyforge/scripts/ep5/ep5_part$part.txt').readAsStringSync());
      for (final sc in script.scenes) {
        print('P$part ${sc.heading}: ${sceneMood(sc.heading, [for (final it in sc.items) it.text], sc.heading.toLowerCase().contains('night'))}');
      }
      expect(planEpisode(script, cast).episode.check(), isEmpty);
    }
  });

  test('the new music is clean (no silence, no clipping)', () {
    final s = Sfx();
    for (final (name, args) in [('pads', {'mood': 0}), ('pads', {'mood': 1}), ('pads', {'mood': 2}), ('pluck', {'bpm': 104})]) {
      final x = s.make(name, 12, args.map((k, v) => MapEntry(k, v as num)));
      var peak = 0.0, sum = 0.0;
      for (final v in x) {
        expect(v.isFinite, isTrue);
        peak = v.abs() > peak ? v.abs() : peak;
        sum += v * v;
      }
      expect(peak, lessThanOrEqualTo(1.0), reason: '$name $args');
      expect(sum / x.length, greaterThan(1e-4), reason: '$name $args');
      File('/tmp/mood_${name}_${args.values.first}.wav').writeAsBytesSync(wavBytes(x, sr));
    }
  });
}
