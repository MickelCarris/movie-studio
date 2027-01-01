// Drawing from life, with the photo site's and Gemini's answers played back.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden/props.dart';
import 'package:gtest/golden/real.dart';
import 'package:gtest/golden_ui/life_artist.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

String asset(String n) {
  final f = File('assets/golden/drawings/$n.json');
  return f.readAsStringSync();
}

http.Response gem(String text) => http.Response(jsonEncode({'candidates': [{'content': {'parts': [{'text': text}]}}]}), 200,
    headers: {'content-type': 'application/json; charset=utf-8'});

// the shape of a real answer from Commons (2026-12-27)
Map page(int i, String lic, {String who = '<a href="x">Eunice Ameh</a>'}) => {
      'index': i, 'title': 'File:$i.jpg',
      'imageinfo': [{'thumburl': 'https://thumb.wikimedia.org/$i.jpg', 'mime': 'image/jpeg',
        'extmetadata': {'Artist': {'value': who}, 'LicenseShortName': {'value': lic}}}],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  http.Response photo() => http.Response.bytes(Uint8List(2000), 200, headers: {'content-type': 'image/jpeg'});

  test('looks at free photos, draws, checks its drawing, credits the photo', () async {
    var asks = 0;
    final steps = <String>[];
    final c = MockClient((r) async {
      if (r.url.host == 'commons.wikimedia.org') {
        expect(r.url.queryParameters['gsrsearch'], contains('haslicense:unrestricted|attribution Mango'));
        return http.Response(jsonEncode({'query': {'pages': [page(3, 'CC BY 3.0'), page(1, 'CC BY-SA 4.0'), page(2, 'CC0')]}}), 200);
      }
      if (r.url.host == 'thumb.wikimedia.org') {
        expect(r.url.path, isNot('/1.jpg')); // share-alike photos are not used
        return photo();
      }
      asks++;
      final parts = ((jsonDecode(r.body) as Map)['contents'] as List).first['parts'] as List;
      expect(parts.where((p) => (p as Map).containsKey('inlineData')).length, 2);
      final j = jsonDecode(asset('mango')) as Map;
      if (asks == 1) return gem(jsonEncode({...j, 'size_m': 3}));
      expect(parts.last['text'], contains('strict art teacher'));
      return gem('```json\n${jsonEncode(j)}\n```');
    });
    final p = await drawFromLife('Mango', client: c, key: 'k', model: 'm', wait: (_) async {}, onStep: steps.add);
    expect(asks, 2); // never more: the free limit
    expect(p.name, 'mango');
    expect(p.sizeM, 0.11); // corrected on the second look
    expect(p.credits.first, 'Eunice Ameh (CC0, Wikimedia Commons)');
    expect(steps.length, 3);
    // kept exactly
    expect(jsonEncode(PropDef.fromJson(jsonDecode(jsonEncode(p.toJson()))).toJson()), jsonEncode(p.toJson()));
  });

  test('no photo site, a busy check, a bad answer: still a drawing', () async {
    var asks = 0;
    final c = MockClient((r) async {
      if (r.url.host != 'generativelanguage.googleapis.com') return http.Response('Too many requests', 429);
      asks++;
      return asks == 1 ? gem('sorry') : gem(asset('fish'));
    });
    final p = await drawFromLife('rohu', client: c, key: 'k', model: 'm', wait: (_) async {});
    expect(asks, 2);
    expect(p.motion!.type, 'swim');
    var n = 0;
    final ok = await drawFromLife('snake', client: MockClient((r) async {
      if (r.url.host != 'generativelanguage.googleapis.com') throw const SocketException('x');
      return ++n == 1 ? gem(asset('snake')) : http.Response('', 429);
    }), key: 'k', model: 'm', wait: (_) async {});
    expect(ok.parts, isNotEmpty);
    expect(() => drawFromLife('x', client: MockClient((_) async => http.Response('', 429)), key: 'k', model: 'm'),
        throwsA(isA<PropError>().having((e) => e.message, 'm', contains('free limit'))));
  });

  test('things move the way they do, and scripts use it', () {
    expect({for (final n in ['cobra', 'gold fish', 'share auto', 'coconut tree', 'cricket ball', 'cow', 'mango']) motionFor(n).type},
        {'slither', 'swim', 'drive', 'wind', 'roll', 'walk', 'still'});
    for (final n in ['mango', 'banana_leaves', 'snake', 'fish', 'auto', 'light_post']) {
      final d = PropDef.fromJson(jsonDecode(asset(n)));
      propBook[d.name] = d;
    }
    final r = planEpisode(parseScript('''SCENE 1 - Evening. The village square.
[An auto stops near Bala]
[A snake slithers past Malli]
[Malli stands under the light post]
[Bala holds the mango]'''), CastBook.builtIn(), props: propBook.keys.toSet());
    expect(r.episode.check(), isEmpty);
    final k = [for (final s in r.episode.shots) (s.kind, s.ex['prop'] ?? s.ex['props'] ?? s.ex['hold'])];
    expect('$k', contains('(prop_move, auto), (prop_move, snake), (establish, [light-post]), (establish, {Bala: mango})'));
    propBook.clear();
  });

  test('a broken connection is tried again, and a lasting one is named truthfully', () async {
    var n = 0;
    Future<http.Response> broken(http.Request r) async {
      if (r.url.host.contains('generativelanguage')) {
        n++;
        throw http.ClientException('Connection reset by peer');
      }
      return http.Response('', 404);
    }

    await expectLater(drawFromLife('squirrel', client: MockClient(broken), key: 'k', model: 'm', wait: (_) async {}),
        throwsA(predicate((e) => '$e'.contains('broke off') && !'$e'.contains('No internet'))));
    expect(n, 4);
  });
}
