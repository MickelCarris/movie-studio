import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/ep2.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden_ui/gemini_voices.dart';

void main() {
  test('Tamil voices: model fallback, rate-limit wait, WAV and PCM answers, cache', () async {
    final ep = ep2Part1();
    final talk = ep.shots.where((s) => s.talks).take(3).toList();
    final small = ep.shots.where((s) => talk.contains(s)).toList();
    final calls = <String>[];
    var n = 0;
    // 0.4 s of tone with 0.3 s silence around it
    List<double> tone() => [
          ...List.filled(7200, 0.0),
          for (var i = 0; i < 9600; i++) 0.5 * math.sin(i * 0.1),
          ...List.filled(7200, 0.0),
        ];
    final client = MockClient((r) async {
      final m = r.url.pathSegments.last.split(':').first;
      calls.add(m);
      expect(r.headers['x-goog-api-key'], 'k');
      final b = jsonDecode(r.body) as Map;
      if (m == 'gemini-3.8-flash-tts') return http.Response('{"error":{"message":"not found"}}', 404);
      n++;
      if (n == 2) {
        return http.Response(
            '{"error":{"message":"quota per minute","details":[{"retryDelay":"1s"}]}}', 429);
      }
      expect((b['generationConfig'] as Map)['responseModalities'], ['AUDIO']);
      final wav = n.isOdd ? wavBytes(tone(), 24000) : _pcm(tone());
      return http.Response(
          jsonEncode({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'inlineData': {'mimeType': 'audio/wav', 'data': base64Encode(wav)}}
                  ]
                }
              }
            ]
          }),
          200);
    });
    final dir = Directory.systemTemp.createTempSync('gv');
    final gm = GeminiVoiceMaker(client: client, cacheDir: dir, key: 'k');
    final small2 = [for (final s in small) s];
    final epS = Episode(ep.title, small2, ep.sound, cast: ep.cast);
    final v = await gm.make(epS);
    expect(v.keys.toSet(), talk.map((s) => s.id).toSet());
    for (final w in v.values) {
      expect(w.rate, 24000);
      expect(w.seconds, closeTo(0.4 + 0.12, 0.03)); // silence trimmed to 60 ms each side
    }
    expect(calls.first, 'gemini-3.8-flash-tts');
    expect(calls.skip(1).every((m) => m == 'gemini-3.1-flash-tts-preview'), isTrue);
    // second run: all from the phone's cache, no calls
    final before = calls.length;
    await GeminiVoiceMaker(client: client, cacheDir: dir, key: 'k').make(epS);
    expect(calls.length, before);
  });
}

List<int> _pcm(List<double> x) {
  final b = BytesBuilder();
  for (final v in x) {
    final s = (v * 32767).round();
    b.add([s & 0xff, (s >> 8) & 0xff]);
  }
  return b.toBytes();
}
