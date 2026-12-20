import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden_ui/voice_maker.dart';
void main() {
  test('stableHash is 32 lowercase hex chars, stable', () {
    final re = RegExp(r'^[0-9a-f]{32}$');
    for (var i = 0; i < 5000; i++) {
      final h = stableHash('kokoro-1.0|am_onyx|0.92|en-us|line $i');
      expect(re.hasMatch(h), isTrue, reason: h);
    }
    expect(stableHash('abc'), stableHash('abc'));
    expect(stableHash('abc') == stableHash('abd'), isFalse);
  });
}
