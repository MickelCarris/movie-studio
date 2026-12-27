import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden_ui/gemini_voices.dart';

// Real Gemini hear-back on Episode 4 lines (needs GK).
void main() {
  test('live hear-back', () async {
    final key = Platform.environment['GK'];
    if (key == null) return;
    final items = (jsonDecode(File('/tmp/kk.json').readAsStringSync()) as List).cast<List>();
    final segs = [for (final it in items) readWav(File('/home/claude/ep4ta/vo_ta48/${it[0]}.wav').readAsBytesSync())];
    final lines = [for (final it in items) it[1] as String];
    // one line deliberately paired with the wrong text
    final wrongLines = [...lines]..[1] = lines[3];
    final gm = GeminiVoiceMaker(client: http.Client(), key: key);
    // ignore: invalid_use_of_protected_member
    final sims = await gm.testHearBack(segs, wrongLines);
    print('sims $sims notes ${gm.notes}');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
