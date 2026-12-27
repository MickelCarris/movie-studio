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
import 'package:gtest/golden/gestures.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden_ui/prop_library.dart';

void main() {
  test('an action is checked, and its poses glide between keys', () {
    final g = GestureDef.fromJson({
      'name': 'Bows', 'length': 2, 'keys': [
        {'t': 0, 'lean': 0, 'expr': 'smile'},
        {'t': 1, 'lean': 20, 'right_hand': 'chest', 'expr': 'blank'},
        {'t': 2, 'lean': 0, 'right_hand': 'none'},
      ]
    });
    expect(g.name, 'bows');
    expect(g.at(0.5).lean, closeTo(10, 0.01)); // halfway, eased
    expect(g.at(1.0).lean, 20);
    expect(g.at(1.2).rightHand, 'chest');
    expect(g.at(1.2).expr, 'blank');
    expect(g.at(2.0).rightHand, isNull);
    expect(GestureDef.fromJson(jsonDecode(jsonEncode(g.toJson()))).at(1.2).rightHand, 'chest');
    String bad(Map<String, Object?> m) {
      try {
        GestureDef.fromJson(m);
        return 'accepted';
      } on GestureError catch (e) {
        return e.message;
      }
    }
    expect(bad({'name': 'x', 'keys': [{'t': 0}]}), contains('2 to 24'));
    expect(bad({'name': 'x', 'keys': [{'t': 1}, {'t': 0}]}), contains('go up'));
    expect(bad({'name': 'x', 'keys': [{'t': 0, 'expr': 'joyful'}, {'t': 1}]}), contains('unknown expr'));
    expect(bad({'name': 'x', 'keys': [{'t': 0, 'right_hand': 'knee'}, {'t': 1}]}), contains('must be one of'));
  });

  test('Gemini makes an action; a broken answer is corrected once', () async {
    var n = 0;
    final waves = File('test/fixtures/waves.json').readAsStringSync();
    final client = MockClient((r) async {
      n++;
      final text = n == 1 ? '{"name":"x","keys":[{"t":0}]}' : waves;
      return http.Response.bytes(utf8.encode(jsonEncode({'candidates': [{'content': {'parts': [{'text': text}]}}]})), 200);
    });
    final g = await gestureWithGemini('Waves', client: client, key: 'k', wait: (_) async {});
    expect(n, 2);
    expect(g.name, 'waves');
    GestureLibrary.testDir = Directory.systemTemp.createTempSync('gl');
    await GestureLibrary.save(g);
    expect(await GestureLibrary.load(), {'waves'});
  });

  test('a script line with a learned action makes the character do it', () async {
    gestureBook['waves'] = GestureDef.fromJson(jsonDecode(File('test/fixtures/waves.json').readAsStringSync()));
    const script = 'TITLE: W\nSCENE 1 - Morning. The village square.\n[Bala waves at Malli]\nMalli: Hi Bala!';
    final ep = planEpisode(parseScript(script), CastBook(builtInCast())).episode;
    expect(ep.shots.first.kind, 'gesture');
    expect(ep.shots.first.ex, {'place': 'square', 'who': 'Bala', 'action': 'waves'});
    expect(ep.check(), isEmpty);
    final f = FontLoader(subtitleFont)
      ..addFont(Future.value(File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await f.load();
    final tl = planTimeline(ep.shots, {for (final s in ep.shots) if (s.talks) s.id: Wav(Float64List(36000), 24000)});
    final pl = await loadPlaces(Places(), ep.shots);
    final b = await renderFrame(tl, 0.5, pl, cast: ep.cast);
    final c = Completer<ui.Image>();
    ui.decodeImageFromPixels(Uint8List.fromList(b), 1280, 720, ui.PixelFormat.rgba8888, c.complete);
    final img = await c.future;
    File('/tmp/gesture_shot.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    gestureBook.clear();
  });
}
