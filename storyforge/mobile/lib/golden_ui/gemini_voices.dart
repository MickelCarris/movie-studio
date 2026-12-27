// Tamil voices for a Golden Seed episode, made on the phone with Gemini's
// text-to-speech (the free keys from Settings), the Episode 1 way:
// - ONE request per character with all of that character's lines and a
//   two-second pause between them, then split on the silences, so a character
//   sounds the same in every line (an episode needs about 9 requests);
// - the SAME model for every character and every episode (locked on first use);
// - a blocked answer (safety) is never retried, so no request is wasted;
// - every split line is checked (length against its text) and only bad lines
//   are recorded again, once;
// - each character's voice is compared with their first appearance (pitch and
//   speed) and any difference is reported before the film is made.
// Every finished line is kept on the phone, so if the daily limit is reached,
// tapping again tomorrow carries on; several keys can be given (one per line).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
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

/// Tamil voice models in order of preference. One is locked for good on first
/// use so voices never change between characters or episodes.
const voiceModels = ['gemini-3.1-flash-tts-preview', 'gemini-2.5-flash-preview-tts'];

/// The longest a single request may be (lines per character batch).
const maxBatch = 18;

class _Blocked implements Exception {
  final String why;
  _Blocked(this.why);
}

class _Daily implements Exception {}

class _KeyRefused implements Exception {
  final String why;
  _KeyRefused(this.why);
}

class _NoModel implements Exception {}

/// The keys: one key, or several separated by commas or spaces.
List<String> splitKeys(String? s) => (AppSettings()..geminiKey = s).geminiKeys;

/// Splits a batch recording into [n] lines on its [n]-1 longest silences.
/// Returns null when there are not enough silences to split on.
List<Wav>? splitOnSilences(Wav w, int n) {
  if (n == 1) return [w];
  final hop = (0.02 * w.rate).round();
  final e = <double>[];
  for (var i = 0; i + hop < w.data.length; i += hop) {
    var s = 0.0;
    for (var j = i; j < i + hop; j++) {
      s += w.data[j] * w.data[j];
    }
    e.add(math.sqrt(s / hop));
  }
  if (e.isEmpty) return null;
  final th = math.max(e.reduce(math.max) * 0.03, 1e-4);
  final runs = <List<int>>[]; // [length, start, end]
  var i = 0;
  while (i < e.length) {
    if (e[i] < th) {
      var j = i;
      while (j < e.length && e[j] < th) {
        j++;
      }
      if (i > 0 && j < e.length && (j - i) * 0.02 >= 0.35) runs.add([j - i, i, j]);
      i = j;
    } else {
      i++;
    }
  }
  if (runs.length < n - 1) return null;
  runs.sort((a, b) => b[0].compareTo(a[0]));
  final cuts = [for (final r in runs.take(n - 1)) ((r[1] + r[2]) ~/ 2) * hop]..sort();
  final edges = [0, ...cuts, w.data.length];
  return [
    for (var k = 0; k < n; k++) _trim(Wav(Float64List.sublistView(w.data, edges[k], edges[k + 1]), w.rate))
  ];
}

/// How long each line is compared with its share of the text (1.0 = as expected).
List<double> lengthRatios(List<Wav> segs, List<String> lines) {
  final exp = [for (final l in lines) l.replaceAll(RegExp(r'\s'), '').length.toDouble().clamp(1.0, 1e9)];
  final et = exp.reduce((a, b) => a + b);
  final gt = segs.fold<double>(0, (a, w) => a + w.seconds);
  return [for (var i = 0; i < segs.length; i++) segs[i].seconds / (exp[i] / et * gt)];
}

bool lineLooksRight(double ratio) => ratio >= 0.55 && ratio <= 1.8;

/// Median pitch (Hz) of the voiced parts, by autocorrelation (70-600 Hz).
double medianPitch(Wav w) {
  final x = w.data;
  final win = (0.04 * w.rate).round(), step = (0.02 * w.rate).round();
  final lo = (w.rate / 600).floor(), hi = (w.rate / 70).ceil();
  var peak = 0.0;
  for (final v in x) {
    peak = math.max(peak, v.abs());
  }
  final f0 = <double>[];
  for (var s = 0; s + win + hi < x.length; s += step) {
    var en = 0.0;
    for (var j = s; j < s + win; j++) {
      en += x[j] * x[j];
    }
    if (math.sqrt(en / win) < peak * 0.08) continue;
    var best = 0.0;
    var bl = 0;
    for (var lag = lo; lag <= hi; lag++) {
      var c = 0.0, e2 = 0.0;
      for (var j = s; j < s + win; j++) {
        c += x[j] * x[j + lag];
        e2 += x[j + lag] * x[j + lag];
      }
      final r = c / math.sqrt(en * e2 + 1e-12);
      if (r > best) {
        best = r;
        bl = lag;
      }
    }
    if (best > 0.5 && bl > 0) f0.add(w.rate / bl);
  }
  if (f0.isEmpty) return 0;
  f0.sort();
  return f0[f0.length ~/ 2];
}

/// Speaking speed: letters per second of speech.
double lettersPerSecond(List<Wav> ws, List<String> lines) {
  final letters = lines.fold<int>(0, (a, l) => a + l.replaceAll(RegExp(r'[\s\p{P}]', unicode: true), '').length);
  final secs = ws.fold<double>(0, (a, w) => a + w.seconds);
  return secs == 0 ? 0 : letters / secs;
}

/// Changes how fast a line is spoken without changing the voice's pitch
/// (WSOLA). [factor] > 1 makes it longer (slower), < 1 shorter (faster).
Wav stretchSpeech(Wav w, double factor) {
  if ((factor - 1).abs() < 0.01 || w.data.length < 4096) return w;
  final x = w.data;
  final win = (0.04 * w.rate).round() & ~1, hs = win ~/ 2, tol = (0.012 * w.rate).round();
  final ha = hs / factor;
  final n = (x.length * factor).round();
  final y = Float64List(n + win), norm = Float64List(n + win);
  final hann = Float64List.fromList([for (var i = 0; i < win; i++) 0.5 - 0.5 * math.cos(2 * math.pi * i / win)]);
  var prev = 0; // where the last frame was taken from
  for (var k = 0; k * hs < n; k++) {
    final target = (k * ha).round();
    var best = target.clamp(0, math.max(0, x.length - win)).toInt();
    if (k > 0) {
      // the frame that best continues the previous one (natural continuation at prev + hs)
      final nat = prev + hs;
      var bestScore = -1e18;
      for (var d = -tol; d <= tol; d += 2) {
        final c = target + d;
        if (c < 0 || c + win > x.length || nat + win > x.length) continue;
        var sc = 0.0;
        for (var i = 0; i < win; i += 4) {
          sc += x[c + i] * x[nat + i];
        }
        if (sc > bestScore) {
          bestScore = sc;
          best = c;
        }
      }
    }
    final at = k * hs;
    for (var i = 0; i < win && best + i < x.length && at + i < y.length; i++) {
      y[at + i] += x[best + i] * hann[i];
      norm[at + i] += hann[i];
    }
    prev = best;
  }
  final out = Float64List(n);
  for (var i = 0; i < n; i++) {
    out[i] = norm[i] > 1e-3 ? y[i] / norm[i] : y[i];
  }
  return Wav(out, w.rate);
}

/// How alike two lines are (0-1), letter by letter, ignoring spaces and punctuation.
double textSimilarity(String a, String b) {
  String clean(String s) => s.replaceAll(RegExp(r'[\s\p{P}]', unicode: true), '');
  final x = clean(a).runes.toList(), y = clean(b).runes.toList();
  if (x.isEmpty && y.isEmpty) return 1;
  if (x.isEmpty || y.isEmpty) return 0;
  var prev = List<int>.generate(y.length + 1, (j) => j);
  for (var i = 1; i <= x.length; i++) {
    final cur = List<int>.filled(y.length + 1, 0)..[0] = i;
    for (var j = 1; j <= y.length; j++) {
      cur[j] = math.min(math.min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1));
    }
    prev = cur;
  }
  return 1 - prev[y.length] / math.max(x.length, y.length);
}

/// Each character's voice in their first episode, measured from the finished
/// Tamil episodes (median pitch in Hz, letters per second; 0 = not measured).
/// Episode 1: Narrator, Malli, Bala, Grandma, Murugan, Kaakai, Tree.
/// Episode 3: Valli ("wife"), Kandasamy.
const firstVoices = <String, (double, double)>{
  'Narrator': (89.3, 5.12),
  'Malli': (360.6, 5.31),
  'Bala': (275.9, 5.48),
  'Grandma': (196.1, 5.43),
  'Murugan': (311.4, 4.84),
  'Kaakai': (81.0, 4.52),
  'Tree': (74.6, 2.63),
  'Valli': (306.5, 0),
  'Kandasamy': (132.4, 0),
};

class GeminiVoiceMaker {
  GeminiVoiceMaker(
      {http.Client? client, this.cacheDir, this.key, this.wait = Future.delayed, this.known = firstVoices})
      : _http = client ?? http.Client();
  final http.Client _http;
  final Directory? cacheDir; // tests
  final String? key; // tests (one key, or several separated by commas)
  final Future<void> Function(Duration) wait; // tests
  final Map<String, (double, double)> known; // first-appearance voices
  bool _cancel = false;
  void cancel() => _cancel = true;

  /// What the last [make] noticed: voices that differ from the character's first
  /// appearance, lines recorded again, characters Gemini refused.
  final List<String> notes = [];

  /// Requests that reached Gemini in the last [make] (each one counts against the daily limit).
  int requests = 0;

  late List<String> _keys;
  var _k = 0;
  late File _modelFile;
  String? _model;

  /// Returns shot id -> voice for every talking shot of [ep] (already in Tamil).
  /// When some characters cannot be made today, the others are kept and a
  /// [GeminiVoiceError] says which ones are missing and why.
  Future<Map<String, Wav>> make(Episode ep, {Map<String, String> how = const {}, void Function(String)? onProgress}) async {
    _keys = splitKeys(key ?? (await AppSettings.load()).geminiKey);
    if (_keys.isEmpty) throw GeminiVoiceError('Add your Gemini key in Settings first (it is free).');
    final cache = cacheDir ?? await _dir('voice_cache_ta');
    _modelFile = File('${cache.path}/voice_model.txt');
    _model = await _modelFile.exists() ? (await _modelFile.readAsString()).trim() : null;
    notes.clear();
    requests = 0;
    final talk = [for (final sh in ep.shots) if (sh.talks) sh];
    // group lines by character, in order of first line
    final by = <String, List<Shot>>{};
    for (final sh in talk) {
      final ch = ep.cast.byName(sh.speaker);
      if (ch == null) throw GeminiVoiceError('"${sh.speaker}" (shot ${sh.id}) is not in the cast yet.');
      by.putIfAbsent(ch.name, () => []).add(sh);
    }
    final out = <String, Wav>{};
    final missing = <String>[];
    var stopDaily = false;
    var n = 0;
    for (final e in by.entries) {
      n++;
      if (_cancel) throw StateError('Stopped.');
      final ch = ep.cast.byName(e.key)!;
      final style = ch.taStyle.isEmpty ? 'natural and expressive' : ch.taStyle;
      File fileOf(Shot sh) => File('${cache.path}/${stableHash('gemini-ta2|${_model ?? ''}|${ch.taVoice}|$style|${sh.line}')}.wav');
      final todo = <Shot>[];
      for (final sh in e.value) {
        final f = fileOf(sh);
        if (_model != null && await f.exists()) {
          out[sh.id] = readWav(await f.readAsBytes());
        } else {
          todo.add(sh);
        }
      }
      if (todo.isNotEmpty && !stopDaily) {
        onProgress?.call('Tamil voices: ${e.key} ($n of ${by.length} characters, ${todo.length} lines)');
        try {
          for (var b = 0; b < todo.length; b += maxBatch) {
            final part = todo.sublist(b, math.min(b + maxBatch, todo.length));
            final got = await _character(part.map((s) => s.line!).toList(), ch.taVoice, style, e.key);
            for (var i = 0; i < part.length; i++) {
              final f = fileOf(part[i]); // the model may have been locked just now
              await f.writeAsBytes(wavBytes(got[i].data, got[i].rate));
              out[part[i].id] = got[i];
            }
          }
        } on _Blocked catch (x) {
          missing.add('${e.key}: Gemini refused to read these lines (${x.why}); it was not asked again, '
              'so no more of your limit was used. Change a word in the line and tap again.');
        } on _Daily {
          stopDaily = true;
        }
      }
      if (stopDaily && e.value.any((sh) => !out.containsKey(sh.id))) {
        missing.add('${e.key}: the free daily limit of every key is used up');
        continue;
      }
      if (e.value.every((sh) => out.containsKey(sh.id))) {
        final fix = await _compareWithFirst(cache, ch.name, [for (final sh in e.value) out[sh.id]!], [for (final sh in e.value) sh.line!]);
        if (fix != 1.0) {
          for (final sh in e.value) {
            out[sh.id] = stretchSpeech(out[sh.id]!, fix);
          }
        }
      }
    }
    if (missing.isNotEmpty) {
      throw GeminiVoiceError('Some Tamil voices are not made yet (the finished ones are kept on the phone):\n'
          '${missing.map((m) => '• $m').join('\n')}\n'
          'Tap again after the limit resets (1:30 PM India time) and it carries on.');
    }
    return out;
  }

  /// All [lines] of one character in one request, split and checked; bad lines
  /// are recorded again one by one (once).
  Future<List<Wav>> _character(List<String> lines, String voice, String style, String name) async {
    final batchStyle = lines.length > 1
        ? '$style. There are ${lines.length} separate lines; leave a long silent pause of two seconds between each line'
        : style;
    final whole = await _speak(lines.join('\n\n'), voice, batchStyle);
    var segs = splitOnSilences(whole, lines.length);
    if (segs == null) {
      // not enough pauses: one more try of the whole batch
      notes.add('$name: the lines ran together, recorded again');
      segs = splitOnSilences(await _speak(lines.join('\n\n'), voice, batchStyle), lines.length);
      if (segs == null) throw _Blocked('Gemini did not leave pauses between the lines twice');
    }
    final r = lengthRatios(segs, lines);
    final redone = <int>{};
    for (var i = 0; i < segs.length; i++) {
      if (!lineLooksRight(r[i])) {
        notes.add('$name line ${i + 1}: length looked wrong (${r[i].toStringAsFixed(2)}), recorded again on its own');
        segs[i] = await _speak(lines[i], voice, style);
        redone.add(i);
      }
    }
    // hear-back: Gemini listens to every line and writes down what it hears;
    // a line whose words don't match the script is recorded again (once)
    final heard = await hearBack(segs, lines);
    for (var i = 0; i < segs.length; i++) {
      var sim = heard[i];
      if (sim != null && sim < 0.45 && !redone.contains(i)) {
        // many clips in one request can get mixed up: listen to this one alone before recording again
        sim = (await hearBack([segs[i]], [lines[i]])).first;
      }
      if (sim != null && sim < 0.45 && !redone.contains(i)) {
        notes.add('$name line ${i + 1}: the words did not match the script (heard back ${(sim * 100).round()}%), recorded again');
        segs[i] = await _speak(lines[i], voice, style);
      }
    }
    return segs;
  }

  /// [hearBack] outside [make] (tests): uses the first key.
  Future<List<double?>> testHearBack(List<Wav> segs, List<String> lines) {
    _keys = splitKeys(key);
    return hearBack(segs, lines);
  }

  /// Model that listens back to the lines (a text model: its free limit is separate from the voices').
  String hearModel = 'gemini-flash-lite-latest';

  /// How well each line matches its script (0-1), heard back by Gemini in one
  /// request; null for a line when the check could not be done (the line is kept).
  Future<List<double?>> hearBack(List<Wav> segs, List<String> lines) async {
    final none = List<double?>.filled(segs.length, null);
    if (segs.length != lines.length || segs.isEmpty) return none;
    final parts = <Map<String, Object>>[
      {
        'text': 'You will hear ${segs.length} short Tamil audio clips, in order. Write down exactly what is said in each, '
            'in Tamil script. Answer with ONLY a JSON list of ${segs.length} strings.'
      },
      for (var i = 0; i < segs.length; i++) ...[
        {'text': 'Clip ${i + 1}:'},
        {
          'inlineData': {'mimeType': 'audio/wav', 'data': base64Encode(wavBytes(segs[i].data, segs[i].rate))}
        },
      ],
    ];
    try {
      final r = await _http
          .post(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$hearModel:generateContent'),
              headers: {'Content-Type': 'application/json', 'x-goog-api-key': _keys[_k]},
              body: jsonEncode({
                'contents': [
                  {'role': 'user', 'parts': parts}
                ],
                'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0},
              }))
          .timeout(const Duration(minutes: 4));
      if (r.statusCode != 200) {
        notes.add('Hear-back check skipped (HTTP ${r.statusCode}); the lines were checked by length only');
        return none;
      }
      final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      final text = (((((d['candidates'] as List?)?.firstOrNull as Map?)?['content'] as Map?)?['parts'] as List?) ?? const [])
          .map((p) => (p as Map)['text'] ?? '')
          .join();
      final i = text.indexOf('['), j = text.lastIndexOf(']');
      final got = (jsonDecode(text.substring(i, j + 1)) as List).map((e) => '$e').toList();
      if (got.length != lines.length) {
        notes.add('Hear-back check skipped (it heard ${got.length} clips, not ${lines.length})');
        return none;
      }
      return [for (var k = 0; k < lines.length; k++) textSimilarity(lines[k], got[k])];
    } catch (e) {
      notes.add('Hear-back check skipped ($e); the lines were checked by length only');
      return none;
    }
  }

  /// Compares a character's voice with their first appearance (kept on the
  /// phone) and notes any big difference. The first time, it becomes the reference.
  /// Returns how much to stretch the lines so the speed matches the first
  /// appearance (1.0 = leave them as they are).
  Future<double> _compareWithFirst(Directory cache, String name, List<Wav> ws, List<String> lines) async {
    final f = File('${cache.path}/first_voice_${stableHash(name)}.json');
    final pitches = [for (final w in ws) medianPitch(w)].where((p) => p > 0).toList()..sort();
    final pitch = pitches.isEmpty ? 0.0 : pitches[pitches.length ~/ 2];
    final speed = lettersPerSecond(ws, lines);
    if (!await f.exists()) {
      final first = known[name];
      if (first == null) {
        // a new character: this episode is their first appearance
        await f.writeAsString(jsonEncode({'name': name, 'pitch': pitch, 'speed': speed}));
        return 1.0;
      }
      await f.writeAsString(jsonEncode({'name': name, 'pitch': first.$1, 'speed': first.$2 == 0 ? speed : first.$2}));
    }
    final ref = jsonDecode(await f.readAsString()) as Map;
    final rp = (ref['pitch'] as num).toDouble(), rs = (ref['speed'] as num).toDouble();
    if (rp > 0 && pitch > 0 && (pitch / rp - 1).abs() > 0.12) {
      notes.add('$name sounds ${pitch > rp ? 'higher' : 'lower'} than in their first episode '
          '(${pitch.round()} Hz, first ${rp.round()} Hz)');
    }
    if (rs > 0 && speed > 0 && (speed / rs - 1).abs() > 0.12) {
      final f = (speed / rs).clamp(0.7, 1.5).toDouble();
      notes.add('$name spoke ${speed > rs ? 'faster' : 'slower'} than in their first episode '
          '(${speed.toStringAsFixed(1)} letters/s, first ${rs.toStringAsFixed(1)}): '
          'corrected to the first episode\'s speed');
      return f;
    }
    return 1.0;
  }

  /// One request with the locked model. Changes key on the daily limit, never
  /// retries a blocked answer, waits on the per-minute limit.
  Future<Wav> _speak(String text, String voice, String style) async {
    while (true) {
      if (_cancel) throw StateError('Stopped.');
      final models = _model != null ? [_model!] : voiceModels;
      try {
        for (final m in models) {
          try {
            final w = await _ask(m, text, voice, style);
            if (_model != m) {
              _model = m;
              await _modelFile.writeAsString(m);
            }
            return w;
          } on _NoModel {
            if (_model != null) {
              throw GeminiVoiceError('The Tamil voice model "$_model" that your episodes use is not available '
                  'any more. Ask for help before changing it: voices would change.');
            }
          }
        }
        throw GeminiVoiceError('No Gemini voice model works with this key.');
      } on _Daily {
        if (++_k >= _keys.length) rethrow;
      } on _KeyRefused catch (x) {
        notes.add('A key was not accepted (${x.why})');
        if (++_k >= _keys.length) throw GeminiVoiceError('Gemini did not accept the key (${x.why}). Check it in Settings.');
      }
    }
  }

  Future<Wav> _ask(String m, String text, String voice, String style) async {
    final body = {
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': 'Read the following Tamil text aloud as $style. Only speak the Tamil text:\n$text'}
          ]
        }
      ],
      'generationConfig': {
        'responseModalities': ['AUDIO'],
        'speechConfig': {
          'voiceConfig': {'prebuiltVoiceConfig': {'voiceName': voice}}
        },
      },
    };
    for (var attempt = 0; attempt < 4; attempt++) {
      http.Response r;
      try {
        r = await _http
            .post(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$m:generateContent'),
                headers: {'Content-Type': 'application/json', 'x-goog-api-key': _keys[_k]}, body: jsonEncode(body))
            .timeout(const Duration(minutes: 4));
      } catch (e) {
        if (attempt == 3) throw GeminiVoiceError('No connection to Gemini ($e). The finished voices are kept.');
        await wait(Duration(seconds: 5 + attempt * 5));
        continue;
      }
      final txt = utf8.decode(r.bodyBytes);
      if (r.statusCode == 200) {
        requests++;
        final d = jsonDecode(txt) as Map;
        final cand = (d['candidates'] as List?)?.cast<Map>();
        for (final p in ((cand?.firstOrNull?['content'] as Map?)?['parts'] as List?) ?? const []) {
          final inl = ((p as Map)['inlineData'] ?? p['inline_data']) as Map?;
          final data = inl?['data'] as String?;
          if (data != null) return _decode(base64Decode(data));
        }
        final why = cand?.firstOrNull?['finishReason'] ?? (d['promptFeedback'] as Map?)?['blockReason'] ?? 'no audio';
        throw _Blocked('$why');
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
      final low = msg.toLowerCase();
      if (r.statusCode == 404 || (r.statusCode == 400 && low.contains('model'))) throw _NoModel();
      if (r.statusCode == 429) {
        if (low.contains('per day') || low.contains('daily') || low.contains('perday')) throw _Daily();
        final secs = int.tryParse((retry ?? '').replaceAll(RegExp(r'[^0-9]'), '')) ?? 30;
        await wait(Duration(seconds: secs + 2));
        continue;
      }
      if (r.statusCode == 400 || r.statusCode == 401 || r.statusCode == 403) throw _KeyRefused(msg);
      if (r.statusCode >= 500 && attempt < 3) {
        await wait(Duration(seconds: 10 + attempt * 10));
        continue;
      }
      throw GeminiVoiceError('Gemini could not make a Tamil voice ($msg).');
    }
    throw GeminiVoiceError('Gemini kept asking to wait (per-minute limit). Tap again in a few minutes.');
  }
}
