import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:gtest/golden_ui/script_editor.dart';

// Real Gemini script change (needs GK).
void main() {
  test('live change with words', () async {
    final key = Platform.environment['GK'];
    if (key == null) return;
    final s = File('/home/claude/rel/storyforge/scripts/ep5/ep5_part1.txt').readAsStringSync();
    final t = await editWithGemini(s, "In scene 5, make Kaakai's last line funnier", 'Lines under 20 words. English only.',
        client: http.Client(), key: key, model: Platform.environment['GM'] ?? 'gemini-flash-latest');
    for (final (a, b) in lineDiff(s, t)) {
      if (a?.trim() != b?.trim()) print('${a == null ? '+' : '-'} ${a ?? b}');
    }
  }, timeout: const Timeout(Duration(minutes: 8)));
}
