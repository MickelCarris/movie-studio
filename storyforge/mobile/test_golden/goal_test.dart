// The last pieces of "everything from the script": chases, riding, the Short
// picked by itself, a script from an idea, and animals designed from a photo.
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/newcomers.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden/props.dart';
import 'package:gtest/golden/scenes.dart';
import 'package:gtest/golden/thumbnail.dart';
import 'package:gtest/golden_ui/newcomer_maker.dart';
import 'package:gtest/golden_ui/script_editor.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response gem(String t) => http.Response(jsonEncode({'candidates': [{'content': {'parts': [{'text': t}]}}]}), 200,
    headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  test('chasing and riding', () {
    propBook['bicycle'] = PropDef('bicycle', 1.6, [PropPart('rect', w: 10, h: 10, color: parseHex('#333333'))]);
    final s = planEpisode(parseScript('SCENE 1 - Day. The village square.\n[Grandma chases Bala]\n[Bala rides the bicycle]\n[Bala holds the bicycle]'),
        CastBook.builtIn(), props: {'bicycle'}).episode.shots;
    expect(s[0].ex, containsPair('who', 'Bala'));
    expect(s[0].ex, containsPair('with', 'Grandma'));
    expect(s[1].ex, containsPair('rider', 'Bala'));
    expect(s[2].kind, 'establish');
    propBook.clear();
  });

  test('the Short: 20 to 50 seconds, ending on a question', () {
    var t = 0.0;
    final l = <Planned>[];
    for (var i = 0; i < 30; i++) {
      l.add(Planned(Shot('s$i', 'cu', speaker: 'Bala', line: i == 14 ? 'Who are you?' : 'Yes.', ex: {'expr': i > 5 && i < 15 ? 'surprised' : 'smile'}), t, 3, 0, null));
      t += 3;
    }
    final (a, b) = shortMoment(Timeline(l, t))!;
    expect(b, 14);
    expect((b - a + 1) * 3, inInclusiveRange(20, 50));
    expect(shortMoment(Timeline(l.take(3).toList(), 9)), isNull);
  });

  test('an idea becomes a script, with one request', () async {
    var n = 0;
    final t = await editWithGemini('', 'aliens buy murukku', 'RULES', prompt: ideaPrompt('aliens buy murukku', 'RULES', 'Malli; Kutti', 'LAST'), key: 'k', model: 'm',
        client: MockClient((r) async {
      n++;
      for (final w in ['aliens buy murukku', 'RULES', 'Malli; Kutti', 'LAST']) {
        expect(r.body, contains(w));
      }
      return gem('```\nTITLE: X\nSCENE 1 - Day. The village square.\nMalli: Hello!\n```');
    }));
    expect(n, 1);
    expect(parseScript(t).title, 'X');
  });

  test('a real animal is designed from a photo, an alien is not', () async {
    expect(animalWord('Kili', 'a green parrot'), 'parrot bird');
    expect(animalWord('Zyn', 'female alien'), isNull);
    expect(animalWord('Meena', 'a girl who loves her dog'), isNull);
    final asked = <String>[];
    final c = MockClient((r) async {
      asked.add(r.url.host);
      if (r.url.host == 'commons.wikimedia.org') {
        return http.Response(jsonEncode({'query': {'pages': [{'index': 1, 'imageinfo': [{'thumburl': 'https://thumb.wikimedia.org/p.jpg', 'mime': 'image/jpeg',
          'extmetadata': {'LicenseShortName': {'value': 'CC0'}}}]}]}}), 200);
      }
      if (r.url.host == 'thumb.wikimedia.org') return http.Response.bytes(Uint8List(900), 200, headers: {'content-type': 'image/jpeg'});
      expect(r.body.contains('inlineData'), r.body.contains('parrot'));
      return gem('{"type":"creature","creature":{"plan":"bird","body":"#33aa33"}}');
    });
    final (k, _) = await designCharacter('Kili', 'a green parrot', CastBook.builtIn(), client: c, key: 'k', model: 'm');
    expect(k.look.creature!.plan, 'bird');
    expect(asked.length, 3);
    asked.clear();
    await designCharacter('Zyn', 'female alien', CastBook.builtIn(), client: c, key: 'k', model: 'm');
    expect(asked, ['generativelanguage.googleapis.com']);
  });
}
