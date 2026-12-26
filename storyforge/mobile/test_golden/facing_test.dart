import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/planner.dart';

void main() {
  test('two people talking face each other across the cuts', () {
    const script = '''TITLE: Talk
SCENE 1 - Day. The village square.
Malli: Where were you?
Bala: Eating. Obviously.
Malli: Again?
SCENE 2 - Night. The forest.
Grandma: Stay close.
''';
    final ep = planEpisode(parseScript(script), CastBook(builtInCast())).episode;
    final cu = ep.shots.where((s) => s.kind == 'cu').toList();
    expect(cu[0].ex['turn'], 0.4); // Malli looks right, at Bala
    expect(cu[1].ex['turn'], -0.4); // Bala looks left, at Malli
    expect(cu[2].ex['turn'], 0.4); // Malli looks right, at Bala
    expect(cu[3].ex['turn'], isNull); // Grandma alone in the next scene
  });
}
