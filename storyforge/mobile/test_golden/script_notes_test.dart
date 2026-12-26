import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/planner.dart';

void main() {
  test('the app warns about what it cannot show well', () {
    const script = '''TITLE: Notes
SCENE 1 - Day. A railway station.
[Bala juggles three mangoes]
Bala: Ayyo, this is a very very very long line that goes on and on and on and never really stops at all today.
[Malli stands by the wall]
''';
    final r = planEpisode(parseScript(script), CastBook(builtInCast()));
    final n = r.notes.join('\n');
    expect(n, contains('no drawing of this place'));
    expect(n, contains('juggles three mangoes'));
    expect(n, contains('words'));
    expect(n, contains('"ayyo" is not an English word'));
    expect(n, isNot(contains('stands by the wall')));
  });
}
