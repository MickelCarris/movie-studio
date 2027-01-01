// Pictures from Gemini as shots: finding the face, reading the lips from the
// voice, moving the picture, and keeping the right picture at the right line.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' show MaterialApp;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/lips.dart';
import 'package:gtest/golden/picture_face.dart';
import 'package:gtest/golden/picture_shot.dart';
import 'package:gtest/golden/pictures.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden_ui/pictures_page.dart';

/// A simple painted face: eyes at (560,300) and (720,300), lips at y 425.
Future<ui.Image> paintedFace({bool face = true}) {
  final r = ui.PictureRecorder(), c = ui.Canvas(r);
  ui.Paint p(int k) => ui.Paint()..color = ui.Color(k);
  c.drawRect(const ui.Rect.fromLTWH(0, 0, 1280, 720), p(0xFF27405E));
  if (face) {
    c.drawOval(const ui.Rect.fromLTRB(460, 130, 820, 540), p(0xFFB07850));
    for (final x in const [560.0, 720.0]) {
      c.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, 300), width: 84, height: 66), p(0xFFF4F1EC));
      c.drawCircle(ui.Offset(x, 300), 25, p(0xFF2A160C));
    }
    c.drawLine(const ui.Offset(590, 425), const ui.Offset(690, 425), p(0xFF5A2A20)..strokeWidth = 6);
  }
  return r.endRecording().toImage(1280, 720);
}

/// Something like a voice: hums where there are vowels, quiet between.
Wav hum(double secs) {
  const rate = 24000;
  final d = Float64List((secs * rate).round());
  for (var i = 0; i < d.length; i++) {
    final t = i / rate;
    d[i] = 0.4 * math.sin(2 * math.pi * 220 * t) * math.pow(math.sin(math.pi * t * 3), 2) * (t > 0.05 && t < secs - 0.05 ? 1 : 0);
  }
  return Wav(d, rate);
}

const script = '''TITLE: Pictures
SCENE 1 - Night. Forest.
[Malli walks]
Malli: Who is there?
Bala: Do not open it.
Malli: My bag is gone.
SCENE 2 - Day. Village square.
[Bala runs]
Malli: Wait for me!
''';

int differ(Uint8List a, Uint8List b, ui.Rect r) {
  var n = 0;
  for (var y = r.top.toInt(); y < r.bottom; y += 2) {
    for (var x = r.left.toInt(); x < r.right; x += 2) {
      final i = (y * 1280 + x) * 4;
      if ((a[i] - b[i]).abs() + (a[i + 1] - b[i + 1]).abs() + (a[i + 2] - b[i + 2]).abs() > 60) n++;
    }
  }
  return n;
}

/// As if the user had shown where the face is.
Future<void> mark(ChosenPicture c, Uint8List png) async => c.faces = await facesIn(await openPicture(png), speaker: 'Malli');

void main() {
  test('sounds are read from English and Tamil lines', () {
    expect(soundsOf('Mama, open!'), isNotEmpty);
    expect(soundsOf('மல்லி, இங்கே வா!'), isNotEmpty);
  });

  test('the lips stay within what a mouth can do; without words the loudness is used', () {
    final w = hum(1.6), env = mouthOf(w, 'My mama may be home.');
    expect(env.length, closeTo(48, 3));
    expect(env.every((v) => v >= 0 && v <= 1), isTrue);
    expect(identical(mouthOf(w, 'My mama may be home.'), env), isTrue); // worked out once
    for (final m in lipsOf(env).frames) {
      expect(m.open, inInclusiveRange(0, 1.05));
    }
    final plain = mouthOf(hum(1.0), '...');
    expect(plain.length, closeTo(30, 2));
    expect(lipsOf(plain).frames.length, plain.length);
  });

  test('a face is found where it is, and none where there is none', () async {
    final f = await facesIn(await paintedFace(), speaker: 'Malli');
    expect(f.length, 1);
    expect(f.first.who, 'Malli');
    expect(f.first.left.x, closeTo(560, 8));
    expect(f.first.right.x, closeTo(720, 8));
    expect(f.first.mouthY, closeTo(425, 8));
    expect(await facesIn(await paintedFace(face: false)), isEmpty);
    // kept on the phone and read again
    final again = PicFace.fromJson(f.first.toJson());
    expect(again.mouthY, f.first.mouthY);
    expect(again.who, 'Malli');
  });

  test('the mouth of the picture opens and the eyes close', () async {
    final im = await paintedFace(), p = ShotPicture(im, await facesIn(im));
    Future<Uint8List> at(FaceNow n) async {
      final r = ui.PictureRecorder();
      paintPicture(ui.Canvas(r), p, 0, 3, [n], speaker: p.faces.first, move: 'still');
      return (await (await r.endRecording().toImage(1280, 720)).toByteData())!.buffer.asUint8List();
    }

    final rest = await at(FaceNow()), open = await at(FaceNow(mouth: (open: 0.9, wide: 1, teeth: 0.6, tongue: 0.1))), shut = await at(FaceNow(blink: 1));
    const mouth = ui.Rect.fromLTRB(570, 400, 710, 500), eyes = ui.Rect.fromLTRB(500, 250, 780, 340), far = ui.Rect.fromLTRB(0, 0, 300, 700);
    expect(differ(rest, open, mouth), greaterThan(150));
    expect(differ(rest, open, eyes), lessThan(20));
    expect(differ(rest, shut, eyes), greaterThan(800));
    expect(differ(rest, open, far), 0);
  });

  test('few pictures serve the whole film, each with a full text for Gemini', () {
    final plan = planEpisode(parseScript(script), CastBook.builtIn()), slots = pictureSlots(plan);
    // every shot belongs to exactly one picture
    expect([for (final s in slots) ...s.shots]..sort(), [for (final s in plan.episode.shots) s.id]..sort());
    final malli = slots.where((s) => s.speaker == 'Malli').toList();
    expect(malli.length, 2); // one for each scene
    expect(malli.first.lines, ['Who is there?', 'My bag is gone.']);
    expect(malli.first.prompt, allOf(contains('9-year-old Tamil village girl'), contains('forest at night'), contains('mouth is closed'), contains('16:9')));
    expect(slots.any((s) => s.title.contains('Malli walks')), isTrue);
  });

  test('a picture stays with its lines when other lines change', () {
    List<PictureSlot> of(String t) => pictureSlots(planEpisode(parseScript(t), CastBook.builtIn()));
    final before = of(script), after = of(script.replaceFirst('[Malli walks]\n', '[An owl hoots]\n[Malli walks]\n').replaceFirst('My bag is gone.', 'My bag is lost.'));
    for (final s in before) {
      expect(after.map((x) => x.key), contains(s.key), reason: s.title);
    }
  });

  test('the film uses the picture, and draws the shot when the file is gone', () async {
    final tmp = await Directory.systemTemp.createTemp('pics');
    addTearDown(() => tmp.delete(recursive: true));
    final store = await PictureStore.read(tmp), plan = planEpisode(parseScript(script), CastBook.builtIn());
    final slots = pictureSlots(plan), slot = slots.firstWhere((s) => s.speaker == 'Malli');
    final png = (await (await paintedFace()).toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    final c = await store.put(slot, png);
    // without the network that is sure of faces, nothing is guessed: the user is asked
    expect(c.faces, isEmpty);
    await mark(c, png);
    await store.save();
    expect(c.faces.single.who, 'Malli');
    expect((await PictureStore.read(tmp)).chosen.keys, [slot.key]); // still there next time
    final ep = withPictures(plan.episode, slots, store.chosen);
    expect(ep.check(), isEmpty);
    expect(ep.shots.where((s) => s.ex['pic'] != null).length, slot.shots.length);
    final voices = {for (final s in ep.shots) if (s.talks) s.id: hum(1.5)};
    final tl = planTimeline(ep.shots, voices), places = Places(), s = tl.byId(slot.shots.first);
    final pl = await loadPlaces(places, ep.shots);
    final shown = await renderFrame(tl, s.t0 + 0.3, pl, subtitles: false, cast: ep.cast);
    // the plain blue wall of the painted picture
    const i = (100 * 1280 + 300) * 4;
    expect(shown[i + 2] - shown[i], greaterThan(25));
    final tall = await renderFrame(tl, s.t0 + 0.3, pl, cast: ep.cast, short: ShortFrame('Test'));
    expect(tall.length, 1080 * 1920 * 4);
    pl.reel.dispose();
    await File(c.file).delete();
    final drawn = await renderFrame(tl, s.t0 + 0.3, await loadPlaces(places, ep.shots), subtitles: false, cast: ep.cast);
    expect(differ(shown, drawn, const ui.Rect.fromLTWH(0, 0, 1280, 720)), greaterThan(50000));
    places.dispose();
    // the shot can be saved and read (the app remembers what a film was made of)
    expect((s.shot.toJson()['ex'] as Map)['pic'], isA<Map>());
  });

  testWidgets('the Pictures page on a small phone: copy a text, try a picture, put the marks right', (tester) async {
    tester.view.physicalSize = const ui.Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
      return null;
    });
    late PictureStore store;
    late PlanResult plan;
    late PictureSlot slot;
    late Directory tmp;
    await tester.runAsync(() async {
      tmp = await Directory.systemTemp.createTemp('pics');
      store = await PictureStore.read(tmp);
      plan = planEpisode(parseScript(script), CastBook.builtIn());
      slot = pictureSlots(plan).firstWhere((s) => s.speaker == 'Malli');
      final png = (await (await paintedFace()).toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      await mark(await store.put(slot, png), png);
      await store.save();
    });
    addTearDown(() => tmp.deleteSync(recursive: true));
    await tester.pumpWidget(MaterialApp(home: PicturesPage(plan: plan, store: store)));
    await tester.pump();
    expect(find.textContaining('Pictures · 1 of'), findsOneWidget);
    await tester.tap(find.text('Copy text').first);
    await tester.pump();
    expect(copied, contains('16:9'));
    await tester.pumpWidget(MaterialApp(home: FacePage(slot: slot, store: store)));
    for (var i = 0; i < 20 && find.text('Looks good').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Put the face marks right'));
    await tester.pump();
    final before = store.chosen[slot.key]!.faces.single.chin;
    // pull the chin a little down
    await tester.tap(find.text('Whole picture'));
    await tester.pump();
    final k = 336 / 1280, box = tester.getTopLeft(find.byType(FacePage)) + const ui.Offset(12, 56 + 12);
    await tester.dragFrom(box + ui.Offset(640 * k, before * k), const ui.Offset(0, 30));
    await tester.pump();
    await tester.ensureVisible(find.text('Ready, try it'));
    await tester.runAsync(() async {
      await tester.tap(find.text('Ready, try it'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    for (var i = 0; i < 20 && find.text('Looks good').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    expect(store.chosen[slot.key]!.faces.single.chin, greaterThan(before));
    expect(find.text('Looks good'), findsOneWidget);
    await tester.pumpWidget(const MaterialApp());
  });
}
