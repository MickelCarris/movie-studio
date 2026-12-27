import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/ep2.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/scenes.dart';
import 'package:gtest/golden_ui/gemini_voices.dart';

const rate = 24000;

/// A fake Gemini voice: each line becomes a tone as long as its text (0.06 s a
/// letter), with two seconds of silence between lines, like the real batch.
List<double> fakeBatch(List<String> lines, {double hz = 220, Set<int> squash = const {}}) {
  final out = <double>[...List.filled(rate ~/ 4, 0.0)];
  for (var i = 0; i < lines.length; i++) {
    if (i > 0) out.addAll(List.filled(rate * 2, 0.0));
    final letters = lines[i].replaceAll(RegExp(r'\s'), '').length;
    final secs = letters * 0.06 * (squash.contains(i) ? 0.3 : 1.0);
    final n = (secs * rate).round();
    for (var k = 0; k < n; k++) {
      out.add(0.5 * math.sin(2 * math.pi * hz * k / rate));
    }
  }
  out.addAll(List.filled(rate ~/ 4, 0.0));
  return out;
}

http.Response audio(List<double> x) => http.Response(
    jsonEncode({
      'candidates': [
        {
          'content': {
            'parts': [
              {'inlineData': {'mimeType': 'audio/wav', 'data': base64Encode(wavBytes(x, rate))}}
            ]
          }
        }
      ]
    }),
    200);

List<String> linesOf(http.Request r) {
  final t = (((jsonDecode(r.body) as Map)['contents'] as List).first['parts'] as List).first['text'] as String;
  final ls = t.substring(t.indexOf(':\n') + 2).split('\n\n');
  heardLines[heardLines.length] = ls;
  return ls;
}

String voiceOf(http.Request r) =>
    ((((jsonDecode(r.body) as Map)['generationConfig'] as Map)['speechConfig'] as Map)['voiceConfig']
        as Map)['prebuiltVoiceConfig']['voiceName'] as String;

List<double> fakeFast(List<String> lines, double speed) {
  final out = <double>[...List.filled(rate ~/ 4, 0.0)];
  for (var i = 0; i < lines.length; i++) {
    if (i > 0) out.addAll(List.filled(rate * 2, 0.0));
    final n = (lines[i].replaceAll(RegExp(r'\s'), '').length * 0.06 / speed * rate).round();
    for (var k = 0; k < n; k++) {
      out.add(0.5 * math.sin(2 * math.pi * 220 * k / rate));
    }
  }
  out.addAll(List.filled(rate ~/ 4, 0.0));
  return out;
}

Episode small({int take = 8}) {
  final ep = ep2Part1();
  final shots = <Shot>[];
  var n = 0;
  for (final s in ep.shots) {
    if (!s.talks) continue;
    if (n++ >= take) break;
    shots.add(Shot(s.id, s.kind, dur: s.dur, speaker: s.speaker, line: 'இது ${s.id} வரி, கொஞ்சம் நீளமான தமிழ் வாக்கியம்', ex: s.ex));
  }
  return Episode(ep.title, shots, ep.sound, cast: ep.cast);
}

Future<void> noWait(Duration d) async {}

/// True for a hear-back request (it sends audio clips to a text model).
bool isHearBack(http.Request r) => r.url.path.contains('gemini-flash-lite-latest');

/// A hear-back answer that heard every line right ([wrong]: lines heard as something else).
/// Each clip is matched back to its line by its length (the fake voices are 0.06 s a letter).
http.Response heardRight(http.Request r, {Set<int> wrong = const {}}) {
  final parts = ((jsonDecode(r.body) as Map)['contents'] as List).first['parts'] as List;
  final clips = [for (final p in parts) if ((p as Map).containsKey('inlineData')) readWav(base64Decode(p['inlineData']['data'] as String))];
  final all = heardLines.values.expand((l) => l).toSet().toList();
  String lineFor(Wav w) {
    var best = '';
    var gap = 1e9;
    for (final l in all) {
      final letters = l.replaceAll(RegExp(r'\s'), '').length;
      final d = (w.seconds - 0.12 - letters * 0.06).abs();
      if (d < gap) {
        gap = d;
        best = l;
      }
    }
    return best;
  }
  final out = [for (var i = 0; i < clips.length; i++) wrong.contains(i) ? 'முற்றிலும் வேறு' : lineFor(clips[i])];
  return http.Response.bytes(utf8.encode(jsonEncode({'candidates': [{'content': {'parts': [{'text': jsonEncode(out)}]}}]})), 200);
}

/// Every line sent so far, by batch size.
final heardLines = <int, List<String>>{};

/// A fake Gemini: voices from [f], hear-back answered as heard right.
MockClient mock(Future<http.Response> Function(http.Request r) f) =>
    MockClient((r) async => isHearBack(r) ? heardRight(r) : await f(r));



void main() {
  test('one request per character, split into lines, same model locked, cached', () async {
    final ep = small();
    final speakers = {for (final s in ep.shots) ep.cast.byName(s.speaker)!.name};
    final calls = <String>[];
    final client = mock((r) async {
      calls.add(r.url.pathSegments.last.split(':').first);
      expect(r.headers['x-goog-api-key'], 'k');
      return audio(fakeBatch(linesOf(r)));
    });
    final dir = Directory.systemTemp.createTempSync('gv');
    final gm = GeminiVoiceMaker(client: client, cacheDir: dir, key: 'k', wait: noWait, known: const {});
    final v = await gm.make(ep);
    expect(v.keys.toSet(), ep.shots.map((s) => s.id).toSet());
    expect(calls.length, speakers.length); // the Episode 1 way: one request per character
    expect(calls.toSet(), {'gemini-3.1-flash-tts-preview'});
    expect(File('${dir.path}/voice_model.txt').readAsStringSync(), 'gemini-3.1-flash-tts-preview');
    for (final s in ep.shots) {
      final letters = s.line!.replaceAll(RegExp(r'\s'), '').length;
      expect(v[s.id]!.seconds, closeTo(letters * 0.06 + 0.12, 0.08));
    }
    expect(gm.requests, speakers.length);
    // again: everything from the phone, no requests
    final before = calls.length;
    await GeminiVoiceMaker(client: client, cacheDir: dir, key: 'k', wait: noWait, known: const {}).make(ep);
    expect(calls.length, before);
  });

  test('a blocked answer is never asked again; the others are kept', () async {
    final ep = small();
    final blocked = ep.cast.byName(ep.shots.first.speaker)!.taVoice;
    final calls = <String>[];
    var block = true;
    final client = mock((r) async {
      final v = voiceOf(r);
      calls.add(v);
      if (v == blocked && block) {
        return http.Response(jsonEncode({'candidates': [{'finishReason': 'SAFETY'}]}), 200);
      }
      return audio(fakeBatch(linesOf(r)));
    });
    final dir = Directory.systemTemp.createTempSync('gv');
    final gm = GeminiVoiceMaker(client: client, cacheDir: dir, key: 'k', wait: noWait, known: const {});
    await expectLater(
        gm.make(ep),
        throwsA(isA<GeminiVoiceError>()
            .having((e) => e.message, 'message', allOf(contains('SAFETY'), contains('not asked again')))));
    expect(calls.where((c) => c == blocked).length, 1);
    // next time only the missing character is asked
    block = false;
    calls.clear();
    final v = await GeminiVoiceMaker(client: client, cacheDir: dir, key: 'k', wait: noWait, known: const {}).make(ep);
    expect(calls, [blocked]);
    expect(v.length, ep.shots.length);
  });

  test('daily limit on the first key moves to the second; per-minute limit waits', () async {
    final ep = small(take: 3);
    final keys = <String>[];
    var minute = true;
    final waits = <Duration>[];
    final client = mock((r) async {
      final k = r.headers['x-goog-api-key']!;
      keys.add(k);
      if (k == 'k1') return http.Response('{"error":{"message":"Quota exceeded: requests per day"}}', 429);
      if (minute) {
        minute = false;
        return http.Response('{"error":{"message":"quota per minute","details":[{"retryDelay":"7s"}]}}', 429);
      }
      return audio(fakeBatch(linesOf(r)));
    });
    final gm = GeminiVoiceMaker(
        client: client,
        cacheDir: Directory.systemTemp.createTempSync('gv'),
        key: 'k1, k2',
        wait: (d) async => waits.add(d), known: const {});
    final v = await gm.make(ep);
    expect(v.length, 3);
    expect(keys.first, 'k1');
    expect(keys.skip(1).every((k) => k == 'k2'), isTrue);
    expect(waits, [const Duration(seconds: 9)]);
  });

  test('every key at its daily limit: stops at once and says so', () async {
    final ep = small(take: 3);
    var n = 0;
    final client = mock((r) async {
      n++;
      return http.Response('{"error":{"message":"Quota exceeded: requests per day"}}', 429);
    });
    final gm = GeminiVoiceMaker(client: client, cacheDir: Directory.systemTemp.createTempSync('gv'), key: 'a,b', wait: noWait, known: const {});
    await expectLater(gm.make(ep), throwsA(isA<GeminiVoiceError>().having((e) => e.message, 'm', contains('daily limit'))));
    expect(n, 2); // one try per key, nothing more
  });

  test('a line that split wrongly is recorded again on its own (once)', () async {
    final ep = small();
    final first = ep.cast.byName(ep.shots.first.speaker)!;
    final mine = [for (final s in ep.shots) if (ep.cast.byName(s.speaker)!.name == first.name) s];
    expect(mine.length, greaterThan(1));
    final asked = <int>[];
    final client = mock((r) async {
      final ls = linesOf(r);
      if (voiceOf(r) == first.taVoice) asked.add(ls.length);
      // the first batch of this character says line 2 far too fast
      final bad = voiceOf(r) == first.taVoice && ls.length > 1 ? {1} : <int>{};
      return audio(fakeBatch(ls, squash: bad));
    });
    final gm = GeminiVoiceMaker(client: client, cacheDir: Directory.systemTemp.createTempSync('gv'), key: 'k', wait: noWait, known: const {});
    final v = await gm.make(ep);
    expect(asked, [mine.length, 1]);
    final letters = mine[1].line!.replaceAll(RegExp(r'\s'), '').length;
    expect(v[mine[1].id]!.seconds, closeTo(letters * 0.06 + 0.12, 0.08));
    expect(gm.notes.any((n) => n.contains('recorded again on its own')), isTrue);
  });

  test('a voice that differs from the first appearance is reported', () async {
    final ep = small();
    var hz = 220.0;
    final client = mock((r) async => audio(fakeBatch(linesOf(r), hz: hz)));
    final dir = Directory.systemTemp.createTempSync('gv');
    await GeminiVoiceMaker(client: client, cacheDir: dir, key: 'k', wait: noWait, known: const {}).make(ep);
    // a new episode (different lines), the voices come back higher
    hz = 300;
    final ep2 = Episode(ep.title, [
      for (final s in ep.shots) Shot(s.id, s.kind, dur: s.dur, speaker: s.speaker, line: '${s.line} மறுபடியும்', ex: s.ex)
    ], ep.sound, cast: ep.cast);
    final gm = GeminiVoiceMaker(client: client, cacheDir: dir, key: 'k', wait: noWait, known: const {});
    await gm.make(ep2);
    expect(gm.notes.where((n) => n.contains('higher than in their first episode')), isNotEmpty);
  });

  test('a character who speaks faster than in their first episode is slowed back', () async {
    final ep = small();
    var speed = 1.0;
    final client = mock((r) async {
      final ls = linesOf(r);
      // the same lines said faster: tones shorter by [speed]
      final x = fakeBatch(ls);
      return audio(speed == 1.0 ? x : fakeFast(ls, speed));
    });
    final dir = Directory.systemTemp.createTempSync('gv');
    final first = await GeminiVoiceMaker(client: client, cacheDir: dir, key: 'k', wait: noWait, known: const {}).make(ep);
    speed = 1.35;
    final ep2 = Episode(ep.title, [
      for (final s in ep.shots) Shot(s.id, s.kind, dur: s.dur, speaker: s.speaker, line: '${s.line} மறுபடியும்', ex: s.ex)
    ], ep.sound, cast: ep.cast);
    final gm = GeminiVoiceMaker(client: client, cacheDir: dir, key: 'k', wait: noWait, known: const {});
    final v = await gm.make(ep2);
    expect(gm.notes.where((n) => n.contains('corrected')), isNotEmpty);
    // back to about the first episode's speed (letters per second)
    for (final s in ep2.shots) {
      final letters = s.line!.replaceAll(RegExp(r'\s'), '').length;
      expect(v[s.id]!.seconds, closeTo(letters * 0.06 + 0.12, letters * 0.06 * 0.15));
    }
    expect(first.length, ep.shots.length);
  });

  test('Episode 1 characters are compared with their Episode 1 voice from the start', () async {
    final ep = small();
    final client = mock((r) async => audio(fakeBatch(linesOf(r), hz: 150)));
    final gm = GeminiVoiceMaker(client: client, cacheDir: Directory.systemTemp.createTempSync('gv'), key: 'k', wait: noWait);
    final v = await gm.make(ep);
    // the fake voices are far faster and lower than Episode 1: reported and slowed (at most 1.5x)
    expect(gm.notes.where((n) => n.contains('lower than in their first episode')), isNotEmpty);
    expect(gm.notes.where((n) => n.contains('corrected')), isNotEmpty);
    final s = ep.shots.first;
    final letters = s.line!.replaceAll(RegExp(r'\s'), '').length;
    expect(v[s.id]!.seconds, closeTo((letters * 0.06 + 0.12) * 1.5, 0.15));
  });

  test('hear-back: a line whose words are wrong is recorded again', () async {
    final ep = small();
    final first = ep.cast.byName(ep.shots.first.speaker)!;
    final asked = <int>[];
    var heard = 0;
    final client = MockClient((r) async {
      if (isHearBack(r)) {
        heard++;
        // the first character's second line comes back as other words
        final parts = ((jsonDecode(r.body) as Map)['contents'] as List).first['parts'] as List;
        final n = parts.where((p) => (p as Map).containsKey('inlineData')).length;
        // wrong in the batch AND when heard alone (heard == 2)
        return heardRight(r, wrong: (n > 1 && heard == 1) ? {1} : (n == 1 && heard == 2 ? {0} : {}));
      }
      final ls = linesOf(r);
      if (voiceOf(r) == first.taVoice) asked.add(ls.length);
      return audio(fakeBatch(ls));
    });
    final gm = GeminiVoiceMaker(client: client, cacheDir: Directory.systemTemp.createTempSync('gv'), key: 'k', wait: noWait, known: const {});
    await gm.make(ep);
    expect(asked.first, greaterThan(1));
    expect(asked.last, 1); // the wrong line, once more on its own
    expect(gm.notes.any((n) => n.contains('did not match the script')), isTrue);
  });

  test('hear-back: a line mixed up only in the batch is checked alone and kept', () async {
    final ep = small();
    final first = ep.cast.byName(ep.shots.first.speaker)!;
    final asked = <int>[];
    var heard = 0;
    final client = MockClient((r) async {
      if (isHearBack(r)) {
        heard++;
        final parts = ((jsonDecode(r.body) as Map)['contents'] as List).first['parts'] as List;
        final n = parts.where((p) => (p as Map).containsKey('inlineData')).length;
        return heardRight(r, wrong: n > 1 && heard == 1 ? {1} : {}); // alone it is heard right
      }
      final ls = linesOf(r);
      if (voiceOf(r) == first.taVoice) asked.add(ls.length);
      return audio(fakeBatch(ls));
    });
    final gm = GeminiVoiceMaker(client: client, cacheDir: Directory.systemTemp.createTempSync('gv'), key: 'k', wait: noWait, known: const {});
    await gm.make(ep);
    expect(asked.length, 1); // no voice request wasted
    expect(gm.notes.where((n) => n.contains('did not match')), isEmpty);
  });

  test('text similarity', () {
    expect(textSimilarity('மல்லி எங்கே?', 'மல்லி எங்கே'), 1.0);
    expect(textSimilarity('abcd', 'abxd'), 0.75);
    expect(textSimilarity('abc', ''), 0);
  });

  test('stretching speech keeps the pitch', () {
    final tone = Wav(Float64List.fromList([for (var i = 0; i < rate * 2; i++) 0.5 * math.sin(2 * math.pi * 200 * i / rate)]), rate);
    final slow = stretchSpeech(tone, 1.3);
    expect(slow.seconds, closeTo(2.6, 0.02));
    expect(medianPitch(slow), closeTo(200, 6));
  });

  test('pitch and splitting helpers', () {
    final tone = Wav(Float64List.fromList(fakeBatch(['abcdefghij'], hz: 200)), rate);
    expect(medianPitch(tone), closeTo(200, 6));
    final three = Wav(Float64List.fromList(fakeBatch(['aaaa', 'bbbbbbbb', 'cc'])), rate);
    final segs = splitOnSilences(three, 3)!;
    expect(segs.map((s) => s.seconds.toStringAsFixed(2)), ['0.36', '0.60', '0.24']);
    expect(splitOnSilences(three, 4), isNull);
    expect(splitKeys('a, b\nc'), ['a', 'b', 'c']);
  });
}
