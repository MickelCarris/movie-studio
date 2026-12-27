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
    final l = ep.shots.where((s) => s.talks).toList();
    expect(l[0].kind, 'talk'); // both in the picture, Malli on the left
    expect(l[0].ex['who'], ['Malli', 'Bala']);
    expect(l[1].ex['turn'], -0.8); // Bala looks left, at Malli
    expect(l[1].ex['to'], 'Malli');
    expect(l[2].ex['turn'], 0.8); // Malli looks right, at Bala
    expect(l[3].ex['turn'], isNull); // Grandma alone in the next scene
  });

  test('every action in a line is shown, in order, by the right person', () {
    List<String> kinds(String line) {
      final r = planEpisode(parseScript('SCENE 1 - Day. The village square.\n[$line]\n'), CastBook(builtInCast()));
      expect(r.newActions, isEmpty, reason: line);
      return [for (final s in r.episode.shots) '${s.kind}:${(s.ex['who'] is List ? s.ex['who'] as List : [s.ex['who']]).join('+')}'];
    }

    expect(kinds('Bala bites the murukku, then gives it to Malli and she hugs him'), ['eat:Bala', 'give:Bala+Malli', 'embrace:Malli+Bala']);
    expect(kinds('Grandma hugs Malli'), ['hug:Grandma+Malli']);
    expect(kinds('Malli hugs Grandma tightly'), ['hug:Grandma+Malli']);
    expect(kinds('Malli laughs while Bala yawns'), ['act:Malli+Bala']);
    expect(kinds('Malli, Bala and Grandma jump for joy'), ['cheer:Malli+Bala+Grandma']);
    expect(kinds('Murugan yawns and stretches'), ['act:Murugan']);
    expect(kinds('Bala looks at the murukku, then puts it in his pocket'), ['act:Bala']);
    expect(actsIn('Murugan yawns and stretches', CastBook(builtInCast())), {'Murugan': 'yawns>stretches'});
  });

  test('notes beside a name: the face and the camera', () {
    final s = planEpisode(parseScript('SCENE 1 - Day. The village square.\nBala (shocked, zoom in): You were there.\n[Malli nods. The camera shakes]'), CastBook(builtInCast())).episode.shots;
    final line = s.firstWhere((x) => x.talks);
    expect(line.ex, containsPair('expr', 'surprised'));
    expect(line.ex, containsPair('cam', 'zoom_in'));
    expect(s.last.ex, containsPair('cam', 'shake'));
  });
}
