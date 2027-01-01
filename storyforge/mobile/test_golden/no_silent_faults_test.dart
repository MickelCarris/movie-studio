// What once went wrong without a word, and must not again.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/pictures.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden/props.dart';
import 'package:gtest/golden/scenes.dart';
import 'package:gtest/golden_ui/drawings_page.dart';
import 'package:gtest/golden_ui/life_artist.dart';
import 'package:gtest/golden_ui/prop_library.dart';

PropDef pot(String name) => PropDef.fromJson({
      'name': name,
      'aspect': 1,
      'parts': [
        {'shape': 'ellipse', 'color': '#a0522d', 'x': 50, 'y': 50, 'rx': 30, 'ry': 30, 'w': 60, 'h': 60}
      ]
    });

void main() {
  late Directory tmp;
  setUp(() => PropLibrary.testDir = GestureLibrary.testDir = tmp = Directory.systemTemp.createTempSync('gold'));
  tearDown(() {
    PropLibrary.testDir = GestureLibrary.testDir = null;
    tmp.deleteSync(recursive: true);
  });

  const long = '- kumar - male, human - short stout indian man, 45 years old, black coat, black trousers, red tie, thin moustache';

  test('a drawing with a long name is saved and is there afterwards', () async {
    final p = pot('pot').copy(name: long);
    await PropLibrary.save(p);
    expect([for (final x in await PropLibrary.all()) x.name], [long]);
    expect(PropLibrary.unreadable, isEmpty);
    await PropLibrary.delete(long);
    expect(await PropLibrary.all(), isEmpty);
  });

  test('what could not be opened again is not called saved', () async {
    expect(() => PropLibrary.save(pot('pot').copy(name: 'x' * 400)), throwsA(isA<PropError>()));
  });

  test('a damaged drawing is told, the others are kept', () async {
    await PropLibrary.save(pot('pot'));
    File('${tmp.path}/broken.json').writeAsStringSync('{"name": "bro');
    expect((await PropLibrary.all()).single.name, 'pot');
    expect(PropLibrary.unreadable.single, endsWith('broken.json'));
    await PropLibrary.deleteFile(PropLibrary.unreadable.single);
    await PropLibrary.all();
    expect(PropLibrary.unreadable, isEmpty);
  });

  test('people are told from things', () {
    for (final s in [long, 'the indian short stout guy with coat', 'old woman', 'a policeman']) {
      expect(asksForPerson(s), isTrue, reason: s);
    }
    for (final s in ['bullock cart', 'mango', 'post box', "grandma's walking stick", 'mandolin', 'boyish', 'snowman']) {
      expect(asksForPerson(s), isFalse, reason: s);
    }
  });

  testWidgets('asking for a person offers the Characters page; a drawing opens large', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => PropLibrary.save(pot('clay pot')));
    await tester.pumpWidget(const MaterialApp(home: DrawingsPage()));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    await tester.dragUntilVisible(find.text('clay pot'), find.byType(ListView), const Offset(0, -200));
    await tester.tap(find.text('clay pot'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Close'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.dragUntilVisible(find.byType(TextField), find.byType(ListView), const Offset(0, 200));
    await tester.enterText(find.byType(TextField), 'short stout man in a suit');
    await tester.pump();
    await tester.tap(find.text('Draw it'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Is this a person?'), findsOneWidget);
    expect(find.text('Open Characters'), findsOneWidget);
  });

  // the hand with the walking stick had no place while the other hand acted
  for (final act in ['freezes', 'nods', 'smiles', 'shrugs', 'looks up', 'shakes her head']) {
    test('Grandma $act without stopping the film', () async {
      final ep = planEpisode(parseScript('TITLE: t\nCHARACTERS\n- Grandma - female, human\nSCENE 1 - Day. Village square.\n[Grandma $act]\nGrandma: Hello.\n'), CastBook.builtIn()).episode;
      final pl = await loadPlaces(Places(), ep.shots);
      final tl = planTimeline(ep.shots, {for (final s in ep.shots) if (s.talks) s.id: Wav(Float64List(24000)..fillRange(0, 24000, 0.1), 24000)});
      for (final s in tl.shots) {
        for (final q in const [0.1, 0.5, 0.9]) {
          final rec = ui.PictureRecorder();
          paintScene(ui.Canvas(rec), s, s.d * q, pl, ep.cast);
          (await rec.endRecording().toImage(320, 180)).dispose();
        }
      }
    });
  }

  test('no lips are opened on a beak', () {
    final r = planEpisode(parseScript('TITLE: t\nCHARACTERS\n- Kaakai - male, bird\n- Bala - male, human\nSCENE 1 - Day. Village square.\nKaakai: Caw.\nBala: Hello.\n'), CastBook.builtIn());
    final s = {for (final x in pictureSlots(r)) if (x.speaker != null) x.speaker!: x.bird};
    expect(s, {'Kaakai': true, 'Bala': false});
    expect(jsonEncode(s), contains('true'));
  });
}
