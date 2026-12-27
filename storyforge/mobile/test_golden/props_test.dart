import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden/props.dart';
import 'package:gtest/golden_ui/prop_library.dart';

final cartJson = File('test/fixtures/bullock_cart.json').readAsStringSync();

http.Response answer(String text) => http.Response(
    jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {'text': text}
            ]
          }
        }
      ]
    }),
    200);

void main() {
  test('a drawing is checked: bad ones are refused with a clear reason', () {
    final p = PropDef.fromJson(jsonDecode(cartJson));
    expect(p.parts.length, 16);
    expect(PropDef.fromJson(jsonDecode(jsonEncode(p.toJson()))).toJson(), p.toJson());
    Object bad(Map<String, Object?> m) {
      try {
        PropDef.fromJson(m);
        return 'accepted';
      } on PropError catch (e) {
        return e.message;
      }
    }

    expect(bad({'name': 'x', 'parts': []}), contains('no parts'));
    expect(bad({'name': 'x', 'parts': [{'shape': 'star', 'color': '#ffffff'}]}), contains('unknown shape'));
    expect(bad({'name': 'x', 'parts': [{'shape': 'rect', 'x': 1, 'y': 1, 'w': 5, 'h': 5, 'color': 'red'}]}), contains('colour'));
    expect(bad({'name': 'x', 'parts': [{'shape': 'rect', 'x': 900, 'y': 1, 'w': 5, 'h': 5, 'color': '#ffffff'}]}), contains('outside'));
    expect(bad({'name': 'x', 'parts': [{'shape': 'polygon', 'points': [[1, 1], [2, 2]], 'color': '#ffffff'}]}), contains('3 to 60'));
    expect(bad({'name': 'x', 'aspect': 50, 'parts': [{'shape': 'ellipse', 'x': 1, 'y': 1, 'w': 5, 'h': 5, 'color': '#ffffff'}]}), contains('aspect'));
  });

  test('Gemini draws; a broken answer is corrected once; the library keeps it', () async {
    var n = 0;
    final client = MockClient((r) async {
      n++;
      final prompt = ((jsonDecode(r.body) as Map)['contents'] as List).first['parts'].first['text'] as String;
      expect(prompt.toLowerCase(), contains('bullock cart'));
      if (n == 1) return answer('{"name":"cart","parts":[{"shape":"rect","x":1,"y":1,"w":5,"h":5,"color":"brown"}]}');
      expect(prompt, contains('mistake'));
      return answer('```json\n$cartJson\n```');
    });
    final p = await drawWithGemini('Bullock Cart', client: client, key: 'k', model: 'm', wait: (_) async {});
    expect(n, 2);
    expect(p.name, 'bullock cart');
    PropLibrary.testDir = Directory.systemTemp.createTempSync('pl');
    await PropLibrary.save(p);
    expect((await PropLibrary.load()), {'bullock cart'});
    expect(propBook['bullock cart']!.parts.length, 16);
  });

  test('a drawn place is used as a scene background', () async {
    final j = jsonDecode(File('/tmp/live_village_school_classroom.json').existsSync()
        ? File('/tmp/live_village_school_classroom.json').readAsStringSync()
        : File('test/fixtures/classroom.json').readAsStringSync()) as Map;
    j['name'] = 'school classroom';
    j['parts'] = [...(j['parts'] as List), {'shape': 'polygon', 'points': [[60, 0], [100, 0], [100, 60]], 'color': '#fff8e0', 'opacity': 0.3}];
    final p = PropDef.fromJson(j);
    expect(p.isPlace, isTrue);
    expect(p.parts.last.opacity, closeTo(0.3, 1e-9));
    propBook['school classroom'] = p;
    expect(placeFor('Morning. The school classroom.'), 'drawn:school classroom');
    expect(placeKnown('Morning. The school classroom.'), isTrue);
    const script = 'TITLE: S\nSCENE 1 - Morning. The school classroom.\n[Malli and Bala stand in the classroom]\nMalli: Who wrote this on the board?';
    final ep = planEpisode(parseScript(script), CastBook(builtInCast())).episode;
    expect(ep.shots.first.ex['place'], 'drawn:school classroom');
    expect(ep.check(), isEmpty);
    final f = FontLoader(subtitleFont)
      ..addFont(Future.value(File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await f.load();
    final voices = {for (final s in ep.shots) if (s.talks) s.id: Wav(Float64List(36000), 24000)};
    final tl = planTimeline(ep.shots, voices);
    final pl = await loadPlaces(Places(), ep.shots);
    for (final s in tl.shots) {
      final b = await renderFrame(tl, s.t0 + s.d * 0.5, pl, cast: ep.cast);
      final c = Completer<ui.Image>();
      ui.decodeImageFromPixels(Uint8List.fromList(b), 1280, 720, ui.PixelFormat.rgba8888, c.complete);
      final img = await c.future;
      File('/tmp/class_${s.id}.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    }
    propBook.remove('school classroom');
  });

  test('Gemini busy (503): waits, tries again, then the lighter model', () async {
    final models = <String>[];
    final client = MockClient((r) async {
      models.add(r.url.pathSegments.last.split(':').first);
      if (models.length < 4) return http.Response('{"error":{"message":"high demand"}}', 503);
      return answer(cartJson);
    });
    final waits = <Duration>[];
    final p = await drawWithGemini('cart', client: client, key: 'k', model: 'gemini-flash-latest', wait: (d) async => waits.add(d));
    expect(p.parts.length, 16);
    expect(models, ['gemini-flash-latest', 'gemini-flash-latest', 'gemini-flash-latest', 'gemini-flash-lite-latest']);
    expect(waits.length, 3);
  });

  test('a script that names a drawing shows it (alone, or beside people)', () async {
    propBook['bullock cart'] = PropDef.fromJson(jsonDecode(cartJson));
    propBook['clay water pot'] = PropDef.fromJson(jsonDecode(
        File('/home/claude/rel/storyforge/mobile/assets/golden/drawings/clay_water_pot.json').readAsStringSync()));
    const script = '''TITLE: Cart
SCENE 1 - Morning. The village square.
[A bullock cart stands by the tree]
[Malli and Bala stand near the bullock cart]
Malli: Whose cart is this?
[Bala holds the clay water pot]
''';
    final ep = planEpisode(parseScript(script), CastBook(builtInCast()), props: {'bullock cart', 'clay water pot'}).episode;
    expect(ep.shots[0].kind, 'prop_cu');
    expect(ep.shots[1].kind, 'establish');
    expect(ep.shots[1].ex['props'], ['bullock cart']);
    final held = ep.shots.firstWhere((s) => s.ex['hold'] != null);
    expect(held.ex['hold'], {'Bala': 'clay water pot'});
    expect(ep.check(), isEmpty);
    final f = FontLoader(subtitleFont)
      ..addFont(Future.value(File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await f.load();
    final voices = {
      for (final s in ep.shots)
        if (s.talks) s.id: Wav(Float64List(48000), 24000)
    };
    final tl = planTimeline(ep.shots, voices);
    final pl = await loadPlaces(Places(), ep.shots);
    for (final s in tl.shots.where((s) => !s.shot.talks)) {
      final b = await renderFrame(tl, s.t0 + s.d * 0.5, pl, cast: ep.cast);
      final c = Completer<ui.Image>();
      ui.decodeImageFromPixels(Uint8List.fromList(b), 1280, 720, ui.PixelFormat.rgba8888, c.complete);
      final img = await c.future;
      File('/tmp/prop_${s.id}.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    }
  });
}
