// Tamil voices for a Golden Seed episode, made on the phone with Gemini's
// text-to-speech (the free key from Settings). The lines are translated into
// spoken Tamil first; every finished line is kept on the phone, so if
// Gemini's daily limit is reached, tapping again tomorrow carries on.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../core/app_settings.dart';
import '../core/language_copy.dart';
import '../golden/audio.dart';
import '../golden/episode.dart';
import '../golden/scenes.dart';
import 'voice_maker.dart' show stableHash;

class GeminiVoiceError implements Exception {
  final String message;
  GeminiVoiceError(this.message);
  @override
  String toString() => message;
}

const _models = ['gemini-3.8-flash-tts', 'gemini-3.1-flash-tts-preview', 'gemini-2.5-flash-preview-tts'];

Future<Directory> _dir(String sub) async {
  final d = Directory('${(await getApplicationDocumentsDirectory()).path}/golden/$sub');
  await d.create(recursive: true);
  return d;
}

/// The episode with every spoken line in Tamil (translated once, then kept).
Future<Episode> tamilEpisode(Episode ep, {Map<String, String>? given, void Function(String)? onProgress}) async {
  final talk = [for (final s in ep.shots) if (s.talks) s];
  if (given != null && talk.every((s) => given.containsKey(s.id))) {
    // a ready Tamil script (checked by hand): no translation needed
    return Episode('${ep.title} (Tamil)', [
      for (final s in ep.shots)
        s.talks ? Shot(s.id, s.kind, dur: s.dur, speaker: s.speaker, line: given[s.id], ex: s.ex) : s,
    ], ep.sound, cast: ep.cast);
  }
  final src = [for (final s in talk) s.line!];
  final f = File('${(await _dir('tamil')).path}/${stableHash('ta|${src.join('\n')}')}.json');
  List<String> ta;
  if (await f.exists()) {
    ta = (jsonDecode(await f.readAsString()) as List).cast<String>();
  } else {
    onProgress?.call('Translating ${src.length} lines into Tamil…');
    try {
      ta = await translateLinesWithGemini(src, 'ta');
    } on CopyError catch (e) {
      throw GeminiVoiceError(e.message);
    }
    await f.writeAsString(jsonEncode(ta));
  }
  final byId = {for (var i = 0; i < talk.length; i++) talk[i].id: ta[i]};
  final shots = [
    for (final s in ep.shots)
      s.talks ? Shot(s.id, s.kind, dur: s.dur, speaker: s.speaker, line: byId[s.id], ex: s.ex) : s,
  ];
  return Episode('${ep.title} (Tamil)', shots, ep.sound, cast: ep.cast);
}

Wav _decode(Uint8List b) => _trim(_raw(b));

/// Cuts the silence Gemini leaves before and after the words (keeps 60 ms).
Wav _trim(Wav w) {
  final x = w.data;
  var a = 0, z = x.length - 1;
  while (a < z && x[a].abs() < 0.012) {
    a++;
  }
  while (z > a && x[z].abs() < 0.012) {
    z--;
  }
  final pad = (0.06 * w.rate).round();
  a = (a - pad).clamp(0, x.length);
  z = (z + pad).clamp(0, x.length - 1);
  return Wav(Float64List.sublistView(x, a, z + 1), w.rate);
}

Wav _raw(Uint8List b) {
  if (b.length > 12 && String.fromCharCodes(b.sublist(0, 4)) == 'RIFF') return readWav(b);
  // headerless 16-bit PCM, 24 kHz mono
  final bd = ByteData.sublistView(b);
  final n = b.length ~/ 2;
  final x = Float64List(n);
  for (var i = 0; i < n; i++) {
    x[i] = bd.getInt16(i * 2, Endian.little) / 32768.0;
  }
  return Wav(x, 24000);
}

class GeminiVoiceMaker {
  GeminiVoiceMaker({http.Client? client, this.cacheDir, this.key}) : _http = client ?? http.Client();
  final http.Client _http;
  final Directory? cacheDir; // tests
  final String? key; // tests
  bool _cancel = false;
  void cancel() => _cancel = true;
  String? _model;

  /// Returns shot id -> voice for every talking shot of [ep] (already in Tamil).
  Future<Map<String, Wav>> make(Episode ep, {Map<String, String> how = const {}, void Function(String)? onProgress}) async {
    final key = (this.key ?? (await AppSettings.load()).geminiKey ?? '').trim();
    if (key.isEmpty) throw GeminiVoiceError('Add your Gemini key in Settings first (it is free).');
    final cache = cacheDir ?? await _dir('voice_cache_ta');
    final talk = [for (final sh in ep.shots) if (sh.talks) sh];
    final out = <String, Wav>{};
    var done = 0;
    for (final sh in talk) {
      if (_cancel) throw StateError('Stopped.');
      final ch = ep.cast.byName(sh.speaker);
      if (ch == null) throw GeminiVoiceError('"${sh.speaker}" (shot ${sh.id}) is not in the cast yet.');
      final base = ch.taStyle.isEmpty ? 'natural and expressive' : ch.taStyle;
      final style = "$base, speaking natural everyday Chennai Tamil like in today's Tamil films"
          "${how[sh.id] != null ? ', ${how[sh.id]}' : ''}";
      final f = File('${cache.path}/${stableHash('gemini-ta|${ch.taVoice}|$style|${sh.line}')}.wav');
      if (!await f.exists()) {
        onProgress?.call('Tamil voice ${done + 1} of ${talk.length} (${sh.speaker})');
        final wav = await _speak(key, sh.line!, ch.taVoice, style);
        await f.writeAsBytes(wavBytes(wav.data, wav.rate));
      }
      out[sh.id] = readWav(await f.readAsBytes());
      done++;
    }
    return out;
  }

  Future<Wav> _speak(String key, String text, String voice, String style) async {
    var why = '';
    for (var attempt = 0; attempt < 8; attempt++) {
      if (_cancel) throw StateError('Stopped.');
      final models = _model != null ? [_model!] : _models;
      for (final m in models) {
        final newStyle = !m.startsWith('gemini-2.5');
        final body = {
          'contents': [
            {
              'role': 'user',
              'parts': [
                newStyle
                    ? {'text': text, 'speech_metadata': {'style': style}}
                    : {'text': 'Read this Tamil line aloud as $style: $text'}
              ]
            }
          ],
          'generationConfig': {
            'responseModalities': ['AUDIO'],
            'speechConfig': newStyle
                ? {'voiceConfig': {'voice': voice}, 'languageCode': 'ta-IN'}
                : {'voiceConfig': {'prebuiltVoiceConfig': {'voiceName': voice}}},
          },
        };
        http.Response r;
        try {
          r = await _http
              .post(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$m:generateContent'),
                  headers: {'Content-Type': 'application/json', 'x-goog-api-key': key}, body: jsonEncode(body))
              .timeout(const Duration(minutes: 2));
        } catch (e) {
          why = 'no connection ($e)';
          break;
        }
        final txt = utf8.decode(r.bodyBytes);
        if (r.statusCode == 200) {
          final d = jsonDecode(txt) as Map;
          final parts = (((d['candidates'] as List?)?.first as Map?)?['content'] as Map?)?['parts'] as List?;
          for (final p in parts ?? const []) {
            final inl = ((p as Map)['inlineData'] ?? p['inline_data']) as Map?;
            final data = inl?['data'] as String?;
            if (data != null) {
              _model = m;
              return _decode(base64Decode(data));
            }
          }
          why = 'Gemini sent no audio';
          break;
        }
        var msg = 'HTTP ${r.statusCode}';
        String? retry;
        try {
          final err = (jsonDecode(txt) as Map)['error'] as Map;
          msg = '$msg: ${err['message']}';
          for (final det in (err['details'] as List?) ?? const []) {
            final rd = (det as Map)['retryDelay'] as String?;
            if (rd != null) retry = rd;
          }
        } catch (_) {}
        why = msg;
        // this model doesn't exist for this key: try the next one
        if (r.statusCode == 404 || (r.statusCode == 400 && _model == null)) continue;
        if (r.statusCode == 429) {
          if (msg.toLowerCase().contains('per day') || msg.toLowerCase().contains('daily')) {
            throw GeminiVoiceError("Gemini's free daily limit is used up. The finished lines are kept: "
                'tap again tomorrow and it carries on.');
          }
          final secs = int.tryParse((retry ?? '').replaceAll(RegExp(r'[^0-9]'), '')) ?? 30;
          await Future<void>.delayed(Duration(seconds: secs + 2));
          break;
        }
        if (r.statusCode == 401 || r.statusCode == 403) {
          throw GeminiVoiceError('Gemini did not accept the key ($msg). Check it in Settings.');
        }
        break;
      }
      await Future<void>.delayed(Duration(seconds: 3 + attempt * 3));
    }
    throw GeminiVoiceError('Gemini could not make a Tamil voice ($why).');
  }
}
