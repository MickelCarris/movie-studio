// The one button on the episode page: paste a script, approve what is new, and
// everything is asked for. Plus the designer with Gemini's answers played back.
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/scenes.dart';
import 'package:gtest/golden/thumbnail.dart';
import 'package:gtest/golden_ui/characters_page.dart';
import 'package:gtest/golden_ui/episodes_page.dart';
import 'package:gtest/golden_ui/newcomer_maker.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const script = '''TITLE: The Visitor
CHARACTERS
- Kuttan - male, bird - Kaakai's baby crow, one round silver eye and one golden star eye
- Zorp - female alien, turquoise skin, three purple eyes
SCENE 1 - Night. The village square.
[Bala juggles three mangoes]
Zorp: Who planted my seed?
Kuttan: Papa! Look at her eyes!
Mali: I am not scared.
''';

http.Response answer(Object j) => http.Response(
    jsonEncode({'candidates': [{'content': {'parts': [{'text': jsonEncode(j)}]}}]}), 200, headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  late Directory tmp;
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    tmp = Directory.systemTemp.createTempSync('golden');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
  });

  testWidgets('script in, approve, everything asked for', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340); // a phone
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    FilmRequest? got;
    Future<void> settle(bool Function() until) => tester.runAsync(() async {
          for (var i = 0; i < 100 && !until(); i++) {
            await Future<void>.delayed(const Duration(milliseconds: 30));
            await tester.pump(const Duration(milliseconds: 50));
          }
        });
    Finder text(String s) => find.textContaining(s, skipOffstage: false);
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) => TextButton(
        onPressed: () async => got = await Navigator.push<FilmRequest>(c, MaterialPageRoute(builder: (_) => EpisodePage(ep: SavedEpisode('1', 'The Visitor', script, DateTime(2026))))),
        child: const Text('open')))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.dragUntilVisible(find.text('Make everything'), find.byType(ListView), const Offset(0, -200));
    await tester.tap(find.text('Make everything'));
    await settle(() => text('left to approve').evaluate().isNotEmpty && find.text('Approve').evaluate().isNotEmpty);
    expect(find.text('New in this script'), findsOneWidget);
    expect(got, isNull);
    expect(tester.takeException(), isNull);
    // approve, correct the spelling and skip, wherever the cards are
    for (var i = 0; i < 12 && find.text('Continue').evaluate().isEmpty; i++) {
      for (final label in ['Approve', 'Yes, it is Malli', 'Skip']) {
        final b = find.text(label).hitTestable();
        if (b.evaluate().isEmpty) continue;
        await tester.tap(b.first);
        await settle(() => false || find.text(label).hitTestable().evaluate().isEmpty);
        break;
      }
      await tester.drag(find.byType(ListView).last, const Offset(0, -250));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Continue'), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await settle(() => got != null);
    expect(got, isNotNull);
    expect(got!.all, isTrue);
    expect(got!.script, contains('Malli: I am not scared'));
    expect({for (final s in got!.episode.shots) if (s.talks) s.speaker}, {'Zorp', 'Kuttan', 'Malli'});
    // kept for the next episode
    final cast = await tester.runAsync(CastStore.load);
    expect(cast!.byName('Kuttan')!.look.creature!.eyes.last.kind, 'star');
    expect(cast.byName('Malli')!.builtIn, isTrue);
    // the approved baby crow and alien come with the app, locked
    for (final n in ['Kutti', 'Zyn']) {
      expect(cast.byName(n)!.builtIn, isTrue);
    }
    expect([for (final e in cast.byName('Kutti')!.look.creature!.eyes) e.kind], ['round', 'star']);
    expect(cast.byName('Zyn')!.look.creature!.eyes.length, 3);
  });

  test('Gemini designs, and the app carries on without it', () async {
    final cast = CastBook.builtIn();
    Future<(GoldenCharacter, String?)> go(MockClient c, {GoldenCharacter? now, String change = ''}) =>
        designCharacter('Zyn', 'female alien, green skin', cast, client: c, key: 'k', model: 'm', wait: (_) async {}, now: now, change: change);
    final (a, note) = await go(MockClient((r) async {
      expect(r.body, contains('female alien, green skin'));
      return answer({'type': 'creature', 'gender': 'female', 'age': 'adult', 'speaks': 'soft and curious',
        'creature': {'plan': 'biped', 'body': '#22aa55', 'eyes': [{'kind': 'spiral', 'color': '#ff00ff', 'size': 1}]}});
    }));
    expect(note, isNull);
    expect(a.look.creature!.eyes.single.kind, 'spiral');
    final (b, n2) = await go(MockClient((_) async => http.Response('{}', 429)));
    expect(b.look.creature, isNotNull);
    expect(n2, contains('free limit'));
    final (c, n3) = await go(MockClient((_) async => throw const SocketException('off')));
    expect(c.look.creature, isNotNull);
    expect(n3, contains('No internet'));
    // a change keeps the voice
    final (d, _) = await go(MockClient((_) async => http.Response('', 503)), now: a, change: 'red skin, one big eye');
    expect(d.enVoice, a.enVoice);
    expect(hexOf(d.look.creature!.body), '#c72e26');
    expect(d.look.creature!.eyes.length, 1);
  });

  test('the thumbnail moment is a surprise, not the ending', () {
    Planned p(String id, String kind, double t0, [Map<String, Object> ex = const {}]) => Planned(Shot(id, kind, dur: 3, ex: ex), t0, 3, 0, null);
    final tl = Timeline([p('a', 'establish', 0), p('b', 'cu', 3, {'expr': 'surprised'}), p('c', 'walk', 6), p('d', 'cu', 9), p('e', 'sky_eye', 12)], 15);
    expect(thumbnailMoment(tl), inInclusiveRange(3, 6));
  });
}
