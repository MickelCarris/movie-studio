import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/art.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/cx.dart';
import 'package:gtest/golden/planner.dart';

CastBook testCast() => CastBook([...builtInCast(),
  GoldenCharacter(name: 'Priya', look: recolour(CharLook.malli, skin: const C3(0.45,0.29,0.19), top: const C3(0.2,0.35,0.7), bottom: const C3(0.55,0.25,0.65), accent: const C3(0.97,0.97,0.95), bindi: false), expr: 'smile', enVoice: 'af_nicole', enSpeed: 1.0)]);

void main() {
  test('plan', () {
    final ps = parseScript(File('/home/claude/plan_test/script.txt').readAsStringSync());
    final r = planEpisode(ps, testCast());
    print('title: ${ps.title}  scenes: ${ps.scenes.length}');
    for (final n in r.notes) print('NOTE $n');
    for (final s in r.episode.shots) print('${s.id} ${describeShot(s)}${s.talks ? '  "${s.line}"' : ''}');
    print('problems: ${r.episode.check()}');
    print('sound entries: ${r.episode.sound.length}');
    File('/home/claude/plan_test/plan.json').writeAsStringSync(jsonEncode({
      'lines': [for (final s in r.episode.shots) if (s.talks) {'id': s.id, 'speaker': s.speaker, 'text': testCast().sayEnglish(s.line!),
        'voice': testCast().byName(s.speaker)!.enVoice, 'speed': testCast().byName(s.speaker)!.enSpeed}]}));
  });
}
