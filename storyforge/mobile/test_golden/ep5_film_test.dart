import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/encoder.dart';
import 'package:gtest/golden/ep4.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/planner.dart';

void main() {
  test('the end of Episode 5 part 2 makes a real film (new acting shots end to end)', () async {
    final f = FontLoader(subtitleFont)
      ..addFont(Future.value(File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await f.load();
    final cast = CastBook([...builtInCast(), ...ep4Characters(),
      GoldenCharacter(name: 'Old Voice', kind: 'voice', enVoice: 'bf_isabella', taVoice: 'Sulafat', taStyle: 'x')]);
    final full = planEpisode(parseScript(File('/home/claude/rel/storyforge/scripts/ep5/ep5_part2.txt').readAsStringSync()), cast).episode;
    final a = full.shots.indexWhere((s) => s.kind == 'square_leaves');
    final ep = cutForShort(full, a, a + 5);
    final voices = {
      for (final s in ep.shots)
        if (s.talks) s.id: Wav(Float64List.fromList([for (var i = 0; i < 36000; i++) 0.2 * ((i ~/ 50) % 2 * 2 - 1) * ((i ~/ 3000) % 2)]), 24000)
    };
    final d = Directory.systemTemp.createTempSync('e5');
    final out = await FilmMaker(ProcessRunner(d), d).make(ep, voices, '/tmp/ep5_end_test.mp4');
    final p = await Process.run('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', out.path]);
    print('duration ${(p.stdout as String).trim()} shots ${ep.shots.map((s) => s.kind).toList()}');
    expect(double.parse((p.stdout as String).trim()), greaterThan(10));
  }, timeout: const Timeout(Duration(minutes: 20)));
}
