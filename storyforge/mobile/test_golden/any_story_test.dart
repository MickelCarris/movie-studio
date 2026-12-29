// Whole stories in everyday writing: the app must know who does what, show every
// line, and take the Director's corrections (checked, never trusted blindly).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/director.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/newcomers.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden/scenes.dart';
import 'package:gtest/golden/sense.dart';
import 'package:gtest/golden/stage.dart' show StageError;
import 'package:gtest/golden_ui/director_call.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String story(String n) => File('${Platform.environment['GOLDEN_SCRIPTS'] ?? 'storyforge/scripts'}/samples/$n.txt').readAsStringSync();
final book = CastBook.builtIn();
Shot of(PlanResult r, String line) => r.episode.shots.firstWhere((s) => (s.line ?? r.lines[s.id] ?? '').contains(line), orElse: () => fail('nothing shows "$line"'));
List<Object?> things(Shot s) => [for (final t in (s.ex['stage'] as Map)['things'] as List) (t as Map)['what']];

void main() {
  final shadow = parseScript(story('shadow_story'));

  test('the story of the stolen shadow: every line is understood', () {
    expect(findNeeds(shadow, book), isEmpty, reason: 'a look-alike and a voice need no new drawing');
    final r = planEpisode(shadow, book);
    expect(r.notes, isEmpty);
    expect(r.newActions, isEmpty);
    expect(r.episode.check(), isEmpty);
    for (final (i, t) in actionLines(shadow)) {
      expect(r.lineShots[lineKey(i, t)], isNotEmpty, reason: t);
    }
  });

  test('she, his and the copy get their names', () {
    final s = withNames(shadow.scenes, castOfScript(shadow, book));
    final all = [for (final x in s) for (final i in x.items) if (i.speaker == null) i.text];
    for (final l in const [
      'Copy blows out the lamp. Dark.', 'The lamp is behind Copy. The window bars throw a shadow on the floor. Copy does not.', "Bala opens his fist. Malli's yellow ribbon.",
      "Roots wrap around Malli's arm.", 'Malli is dragged back. The bark slams shut.', "A leaf beside Malli opens. It has Murugan's face.",
    ]) {
      expect(all, contains(l));
    }
  });

  test('what happened stays so: shadows, windows, leaves and the tree', () {
    final r = planEpisode(shadow, book), cast = r.episode.cast;
    final copy = cast.byName('Copy')!, malli = cast.byName('Malli')!;
    expect([copy.look.noShadow, copy.look.stare, malli.look.noShadow], [true, true, false]);
    expect([copy.enVoice, copy.look.body], [malli.enVoice, 'malli']);
    expect(cast.byName('Little Girl')!.kind, 'voice');
    expect(of(r, 'Have you seen my shadow').ex['in'], 'window');
    expect(of(r, 'my hand sounds').ex['noShadow'], contains('Murugan'));
    expect(of(r, 'You came back').ex['noShadow'], isNull);
    expect(of(r, 'accepted...').ex['in'], 'leaf');
    expect(of(r, "don't trust Grandma! She").ex['in'], 'crack');
    expect(of(r, 'veins creep').ex['who'], 'Murugan');
    expect(things(of(r, 'braids')), contains('girl shadow'));
    // the copy is gone: she does not stand there afterwards
    expect(of(r, 'Give me back').ex['who'], isNot(contains('Copy')));
    // sunlight and a joke are not a horror scene
    expect(of(r, 'You are the headman').ex['dread'], isNull);
    expect(of(r, 'nobody noticed').ex['dread'], 1);
  });

  test('the visitor and the owner of the room are known without a word spoken', () {
    final r = planEpisode(
        parseScript("TITLE: T\nCHARACTERS\n- Copy - female - the tree's copy of Malli\nSCENE 1 - Midnight. Bala's room.\n[Three slow knocks on the window]\n[The copy blows out the lamp. Dark.]"), book);
    expect([for (final s in r.episode.shots) s.ex['who']], [['Bala', 'Copy'], ['Bala', 'Copy']]);
  });

  test('a look-alike survives being saved', () {
    final c = castOfScript(shadow, book).byName('Copy')!;
    final d = GoldenCharacter.fromJson(jsonDecode(jsonEncode(c.toJson())) as Map);
    expect([d.look.noShadow, d.look.stare], [true, true]);
  });

  final well = parseScript(story('well_story'));
  final withMeena = CastBook([...book.all, characterFromWords('Meena', '11-year-old girl with a ponytail and a blue frock', book)]);

  test('a story the app was not made for', () {
    expect([for (final n in findNeeds(well, book)) n.name], ['Meena'], reason: 'only the new girl needs approval');
    final r = planEpisode(well, withMeena);
    expect(r.notes, isEmpty);
    expect(of(r, 'faints into').ex['who'], ['Bala', 'Malli']);
    expect(of(r, 'Kaakai lands').ex['who'], ['Murugan', 'Kaakai']);
    expect(of(r, 'comes up instead').ex['who'], ['Meena', 'Bala']);
    expect(of(r, 'finger').ex['who'], ['Malli', 'Meena']);
    expect(things(of(r, 'drops his murukku')), containsAll(['murukku', 'well front']));
  });

  test('every new picture can be drawn, and it does not rain in the kitchen', () async {
    final places = Places();
    for (final (script, cast) in [(shadow, book), (well, withMeena)]) {
      final r = planEpisode(script, cast);
      for (final s in r.episode.shots.where((s) => s.kind == 'stage' || s.ex['in'] != null || s.kind == 'palm_cu')) {
        final d = s.dur ?? 2.0, tl = Timeline([Planned(s, 0, d, 0, s.talks ? List.filled(90, 0.5) : null)], d), pl = await loadPlaces(places, [s]);
        for (final q in const [0.1, 0.55, 0.97]) {
          expect(await renderFrame(tl, d * q, pl, cast: r.episode.cast, subtitles: false), hasLength(1280 * 720 * 4), reason: r.lines[s.id] ?? s.line);
        }
      }
    }
    expect(indoors, contains('kitchen'));
  }, timeout: const Timeout(Duration(minutes: 6)));

  // ---- the Director
  final odd = parseScript('TITLE: T\nSCENE 1 - Morning. The village square.\n[Malli measures Bala with a stick]\n[Bala laughs]\nBala: Stop!');
  final stage = {
    'length': 3,
    'actors': [
      {'who': 'A', 'keys': [{'t': 0, 'x': -60, 'face': 1}, {'t': 1, 'front': 'B.head'}]},
      {'who': 'B', 'keys': [{'t': 0, 'x': 40, 'face': -1}]},
    ],
  };

  test('the Director is shown the plan and corrects a line', () async {
    final plan = planEpisode(odd, book);
    expect(plan.newActions, isNotEmpty);
    final p = directorPrompt(odd, plan);
    expect(p, allOf(contains('#1 [Malli measures Bala with a stick]'), contains('NOT UNDERSTOOD'), contains('Bala: Stop!')));
    var asked = 0;
    http.Response say(Object o) => http.Response.bytes(utf8.encode(jsonEncode({'candidates': [{'content': {'parts': [{'text': o is String ? o : jsonEncode(o)}]}}]})), 200);
    final client = MockClient((r) async => ++asked == 1 ? say('sorry') : say({'lines': [{'n': 1, 'beats': [{'who': ['Malli', 'Bala'], 'stage': stage}, {'line': 'Bala jumps'}]}]}));
    final d = await directWithGemini(odd, plan, client: client, key: 'k', model: 'm', wait: (_) async {});
    expect(asked, 2, reason: 'an unreadable answer is asked again');
    // it is kept with the episode
    final again = directionsFromJson(jsonDecode(jsonEncode(directionsToJson(d))));
    final r = planEpisode(odd, book, directed: again);
    expect(r.newActions, isEmpty);
    expect(findNeeds(odd, book, directed: again), isEmpty);
    expect(r.lineShots[lineKey(0, 'Malli measures Bala with a stick')], hasLength(2));
    expect(r.episode.shots.firstWhere((s) => s.kind == 'stage').ex['who'], ['Malli', 'Bala']);
    expect(r.episode.check(), isEmpty);
  });

  test('wrong answers of the Director are left out', () {
    final d = readDirector({
      'lines': [
        {'n': 1, 'beats': [{'who': ['Nobody', 'Bala'], 'stage': stage}, {'who': ['Malli'], 'stage': stage}, {'who': ['Malli', 'Bala'], 'stage': {'actors': 'x'}}]},
        {'n': 9, 'beats': [{'line': 'Bala jumps'}]},
        {'n': 2, 'beats': [{'line': 'x' * 300}]},
      ]
    }, odd, book);
    expect(d, isEmpty);
    expect(() => readDirector({'x': 1}, odd, book), throwsA(isA<StageError>()));
  });

  test('without internet or limit the film can still be made', () async {
    final plan = planEpisode(odd, book);
    await expectLater(directWithGemini(odd, plan, client: MockClient((_) async => http.Response('{}', 429)), key: 'k', model: 'm', wait: (_) async {}), throwsA(isA<StageError>()));
    await expectLater(directWithGemini(odd, plan, client: MockClient((_) async => throw http.ClientException('no net')), key: 'k', model: 'm', wait: (_) async {}), throwsA(isA<StageError>()));
    expect(plan.episode.check(), isEmpty);
  });
}
