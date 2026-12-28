// The stage: common actions with several people, things and weather.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart' show soundNames;
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/ep4.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/newcomers.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden/scenes.dart';
import 'package:gtest/golden/stage.dart';
import 'package:gtest/golden_ui/prop_library.dart';
import 'package:gtest/golden_ui/watch_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final cast = CastBook([...builtInCast(), ...ep4Characters().where((c) => !builtInCast().any((b) => b.name == c.name))]);

PlanResult plan(String scene, List<String> lines) =>
    planEpisode(parseScript('TITLE: T\nSCENE 1 - $scene\n${lines.map((l) => '[$l]').join('\n')}\nBala: Hello.\nMalli: Yes.'), cast);
List<Shot> seen(PlanResult r) => [for (final s in r.episode.shots) if (!s.talks) s];

const day = [
  'Bala runs after Kaakai, trips and falls into the mud', 'Malli laughs and helps Bala up', 'Murugan slips on a banana peel',
  'Bala hides behind the well', "Malli whispers in Bala's ear", 'Grandma chases Bala with a broom',
  "Kaakai steals Murugan's towel and flies away", 'Bala climbs the coconut tree', 'Murugan and Kandasamy argue loudly',
  "Malli wipes Grandma's tears", 'Everyone laughs', 'Bala throws a stone at the pot and it breaks',
  'Valli hits Murugan on the head with a ladle', 'Malli tickles Bala', 'Bala carries a big pot on his head',
  'Malli and Bala play hide and seek', "Kaakai drops a stone on Murugan's head", 'Murugan pours water on Bala',
  "Grandma twists Bala's ear", 'Bala pushes Kandasamy and runs away', 'Murugan rides a bicycle and crashes into the well',
  'Malli draws a kolam', 'Bala kicks the ball and it hits Murugan', 'Bala falls into a deep hole', 'Malli pulls Bala out of the hole with a rope',
];
const dark = [
  'Grandma stirs the pot and tastes the sambar', 'Bala sneaks in and steals a laddu', 'Malli lights the lamp', 'Murugan snores loudly',
  'Bala looks under the cot', "Grandma slaps Murugan's hand away from the food", 'Malli closes the window', 'Malli and Bala hold hands and walk slowly',
  'A pair of red eyes opens in the dark', "Bala screams and jumps into Malli's arms", 'Malli points at the sky; a shooting star falls',
  'Malli digs the ground and finds a golden seed', 'Bala shines a torch at the tree', 'Malli and Bala dance', 'Lightning strikes the tree',
  'Malli opens the box and light comes out', 'Bala walks backwards slowly and bumps into Murugan', 'Malli ties a rope to the tree',
];

void main() {
  test('common lines are acted, with sounds the app has, and can be drawn', () async {
    for (final (scene, lines) in const [('Morning. The village square.', day), ('Night. The forest.', dark)]) {
      for (final l in lines) {
        final r = plan(scene, [l]);
        expect(r.newActions, isEmpty, reason: l);
        final see = seen(r);
        expect(see.any((s) => s.kind == 'stage'), isTrue, reason: '$l: ${see.map((s) => s.kind)}');
        expect(r.episode.check(), isEmpty, reason: l);
        for (final s in r.episode.sound) {
          if (s['fx'] != null) expect(soundNames, contains(s['fx']), reason: l);
        }
        final tl = planTimeline(see, {}), pl = await loadPlaces(Places(), see);
        for (final s in tl.shots) {
          for (final q in const [0.02, 0.5, 0.98]) {
            expect(await renderFrame(tl, s.t0 + s.d * q, pl, cast: cast, subtitles: false), hasLength(1280 * 720 * 4));
          }
        }
      }
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('an action the app does not know is never left out without a word', () {
    for (final (l, want) in const [
      ('Murugan climbs the ladder and paints the wall', 'paints'),
      ('Valli breaks a coconut and Murugan jumps in fear', 'breaks'),
      ('Malli flies on Kaakai', 'flies'),
      ('Malli gets angry and stamps her foot', 'stamps'),
    ]) {
      expect(plan('Morning. The village square.', [l]).newActions.join(), contains(want), reason: l);
    }
  });

  test('rain stays until the scene ends; the lamp brings the light back', () {
    final wet = plan('Night. The forest.', ['It starts to rain and they run under a tree', 'Malli and Bala dance']);
    expect(seen(wet).first.kind, 'stage');
    expect([for (final s in wet.episode.shots.skip(1)) s.ex['weather']], everyElement('rain'));
    expect(wet.episode.sound.any((s) => s['fx'] == 'rain' && s['type'] == 'amb'), isTrue);
    final lamp = plan("Night. Grandma's kitchen.", ['The lamp goes out', 'Bala screams', 'Malli lights the lamp', 'Bala smiles']);
    final w = {for (final s in seen(lamp)) lamp.lines[s.id]: s.ex['weather']};
    expect(w['Bala screams'], 'dark');
    expect(w['Bala smiles'], isNull);
  });

  test('what happens to somebody is not done by him', () {
    for (final l in const ["A leaf falls on Murugan's head", "The pot slips from Bala's hand"]) {
      expect(seen(plan('Morning. The village square.', [l])).map((s) => s.kind), isNot(contains('stage')), reason: l);
    }
  });

  test('a forest at night is dark', () => expect(placeFor('Night. The forest.'), 'forest_night'));

  final good = {
    'length': 3,
    'actors': [
      {'who': 'A', 'keys': [{'t': 0, 'x': -80, 'face': 1}, {'t': 1, 'front': 'B.hand', 'expr': 'smile'}]},
      {'who': 'B', 'keys': [{'t': 0, 'x': 40, 'face': -1}]},
    ],
    'things': [{'what': 'ball', 'keys': [{'t': 0, 'in': 'A.hand'}]}],
    'fx': [{'what': 'sparkle', 'at': 'B.head'}, {'what': 'laser'}],
  };

  test('answers are checked', () {
    final s = checkStage(good);
    expect((s['fx'] as List), hasLength(1), reason: 'unknown effects are dropped');
    expect(() => checkStage({'actors': []}), throwsA(isA<StageError>()));
    expect(() => checkStage({...good, 'actors': [{'who': 'A', 'keys': [{'t': 0, 'front': 'C.nose'}]}]}), throwsA(isA<StageError>()));
    expect(() => checkStage({...good, 'actors': [{'who': 'A', 'keys': [{'t': 2}, {'t': 1}]}]}), throwsA(isA<StageError>()));
  });

  test('Gemini stages an unknown line; once approved it is used', () async {
    var asked = 0;
    http.Response say(Object o) => http.Response.bytes(
        utf8.encode(jsonEncode({'candidates': [{'content': {'parts': [{'text': jsonEncode(o)}]}}]})), 200);
    final client = MockClient((r) async => ++asked == 1 ? say({'actors': 'x'}) : say(good));
    const line = 'Malli measures Bala';
    expect(plan('Morning. The village square.', [line]).newActions, [line]);
    final need = findNeeds(parseScript('TITLE: T\nSCENE 1 - Morning. The village square.\n[$line]'), cast).single;
    expect(need.kind, NeedKind.action);
    final spec = await stageWithGemini(line, ['Malli', 'Bala'], client: client, key: 'k', model: 'm', wait: (_) async {});
    expect(asked, 2, reason: 'a broken answer is asked again');
    StageLibrary.testDir = Directory.systemTemp.createTempSync('stage');
    await StageLibrary.save(need.name, spec);
    await StageLibrary.load();
    final r = plan('Morning. The village square.', [line]);
    expect(r.newActions, isEmpty);
    expect(seen(r).single.ex['who'], ['Malli', 'Bala']);
    // a whole line can be acted again; it wins over what the app does itself
    await StageLibrary.save('malli tickles bala', spec);
    await StageLibrary.load();
    expect((seen(plan('Morning. The village square.', ['Malli tickles Bala'])).single.ex['stage'] as Map)['length'], 3);
    stageBook.clear();
  });

  testWidgets('watch first: plays the plan and gives a wrong line back', (tester) async {
    tester.view.physicalSize = const Size(1260, 2800); // a tall phone
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final r = plan('Morning. The village square.', ['Malli tickles Bala', 'Murugan snores loudly']);
    WatchAnswer? got;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (c) => TextButton(
                onPressed: () async => got = await Navigator.push(c, MaterialPageRoute(builder: (_) => WatchPage(plan: r))), child: const Text('go')))));
    await tester.tap(find.text('go'));
    Future<void> settle() async {
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    await settle();
    expect(find.text('[Malli tickles Bala]'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.skip_next));
    await settle();
    expect(find.text('[Murugan snores loudly]'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump();
    await tester.ensureVisible(find.text('Act this differently'));
    await tester.tap(find.text('Act this differently'));
    await settle();
    expect(got?.line, 'Murugan snores loudly');
    expect(got?.redo, isTrue);
  });
}
