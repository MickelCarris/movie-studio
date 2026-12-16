import 'dart:convert';
import 'package:http/http.dart' as http;

import 'app_settings.dart';
import 'kaggle_voices.dart' show isFunny;
import 'project_store.dart';

/// Sarvam AI Bulbul v3 (https://docs.sarvam.ai): native voices for Tamil and
/// other Indian languages, made on the phone, one real voice per character.
const _sarvamLang = {
  'ta': 'ta-IN', 'hi': 'hi-IN', 'te': 'te-IN', 'kn': 'kn-IN', 'ml': 'ml-IN',
  'bn': 'bn-IN', 'mr': 'mr-IN', 'gu': 'gu-IN', 'pa': 'pa-IN', 'od': 'od-IN', 'en': 'en-IN',
};
const _male = ['shubh', 'manan', 'aditya', 'kabir', 'rahul', 'vijay', 'gokul', 'rohan', 'varun', 'dev'];
const _female = ['ishita', 'shreya', 'kavya', 'priya', 'simran', 'ritu', 'neha', 'pooja'];
const _narrator = 'anand';

/// Sarvam voices, for the character dialog.
const sarvamChoices = <String, String>{
  'shubh': 'Shubh (man)', 'manan': 'Manan (man)', 'aditya': 'Aditya (man)', 'kabir': 'Kabir (man)',
  'rahul': 'Rahul (man)', 'vijay': 'Vijay (man)', 'gokul': 'Gokul (man)', 'rohan': 'Rohan (man)',
  'varun': 'Varun (man)', 'dev': 'Dev (man)', 'anand': 'Anand (man, narrator)',
  'ishita': 'Ishita (woman)', 'shreya': 'Shreya (woman)', 'kavya': 'Kavya (woman)', 'priya': 'Priya (woman)',
  'simran': 'Simran (woman)', 'ritu': 'Ritu (woman)', 'neha': 'Neha (woman)', 'pooja': 'Pooja (woman)',
};

class SarvamError implements Exception {
  final String message;
  SarvamError(this.message);
  @override
  String toString() => message;
}

/// Makes every line with Sarvam. Returns the number of lines made.
Future<int> makeSarvamVoices(String pid, {void Function(int done, int total)? onProgress}) async {
  final s = await AppSettings.load();
  final key = (s.sarvamKey ?? '').trim();
  final d = await ProjectStore.load(pid);
  final language = (d['voice_language'] ?? d['language'] ?? 'ta').toString();
  final code = _sarvamLang[language];
  if (code == null) throw SarvamError('Sarvam has no voices for this language.');

  // One voice per character (or the one chosen on the script page).
  final chars = ((d['characters'] as List?) ?? const []).cast<Map>();
  final voice = <String, String>{};
  final tone = <String, (double, double)>{}; // pace, pitch
  final phone = <String>{};
  final used = <String>{_narrator};
  for (final c in chars) {
    final name = c['name'].toString();
    final own = (c['sarvam_voice'] ?? '').toString();
    if (own == 'phone') {
      phone.add(name);
      continue;
    }
    tone[name] = _toneFor(c);
    if (sarvamChoices.containsKey(own)) {
      voice[name] = own;
      used.add(own);
      continue;
    }
    final pool = c['gender'] == 'female' ? _female : _male;
    voice[name] = pool.firstWhere((v) => !used.contains(v), orElse: () => pool[voice.length % pool.length]);
    used.add(voice[name]!);
  }

  final scenes = ((d['scenes'] as List?) ?? const []).cast<Map>();
  final todo = scenes.where((sc) =>
      (sc['narration'] ?? '').toString().trim().isNotEmpty && !phone.contains(sc['character']?.toString())).toList();
  if (todo.isEmpty) return 0; // everyone uses the phone voice
  if (key.isEmpty) throw SarvamError('Add your Sarvam key in Settings first (or set every character to Phone voice).');
  var done = 0;
  String? lastError;
  for (final sc in todo) {
    final n = sc['scene_number'] as int;
    final who = sc['character']?.toString();
    final speaker = (who != null ? voice[who] : null) ?? _narrator;
    final text = (sc['speech_text'] ?? sc['narration']).toString().trim();
    final (pace, pitch) = (who != null ? tone[who] : null) ?? (0.9, -0.1); // narrator: slow, low
    final vkey = 'sarvam|$speaker|$pace|$pitch|$text';
    final out = await ProjectStore.voiceFile(pid, n);
    if (sc['voice_key'] == vkey && sc['dub'] == 'sarvam' && await out.exists()) {
      done++; // already made: no credits spent again
      onProgress?.call(done, todo.length);
      continue;
    }
    try {
      final wav = await _speak(key, text.length > 2400 ? text.substring(0, 2400) : text, code, speaker, pace, pitch);
      await out.writeAsBytes(wav, flush: true);
      sc['voice_path'] = out.path;
      sc['voice_key'] = vkey;
      sc['dub'] = 'sarvam';
      done++;
    } catch (e) {
      lastError = e.toString();
      if (e is SarvamError && e.message.startsWith('Sarvam refused')) break;
    }
    onProgress?.call(done, todo.length);
  }
  final fresh = await ProjectStore.load(pid);
  final fs = ((fresh['scenes'] as List?) ?? const []).cast<Map>();
  for (final sc in fs) {
    final m = todo.where((t) => t['scene_number'] == sc['scene_number'] && t['voice_key'] != null);
    if (m.isEmpty) continue;
    sc['voice_path'] = m.first['voice_path'];
    sc['voice_key'] = m.first['voice_key'];
    sc['dub'] = 'sarvam';
  }
  fresh['voice_language'] = language;
  fresh['kaggle_voices'] = done > 0 ? 'sarvam' : fresh['kaggle_voices'];
  fresh.remove('kaggle_voices_error');
  fresh['sarvam_voices'] = done;
  await ProjectStore.save(pid, fresh);
  if (done == 0) throw SarvamError(lastError ?? 'Sarvam made no voices.');
  if (done < todo.length) throw SarvamError('Made $done of ${todo.length} lines. Last problem: $lastError');
  return done;
}

/// Tone by character: the comic is quicker and brighter, the old slower and
/// deeper, men a touch lower. (pace 0.5-2, pitch -0.5..0.5 in Sarvam.)
(double, double) _toneFor(Map c) {
  final all = [c['role'], c['personality'], c['description'], c['appearance'], c['voice_desc']].join(' ').toLowerCase();
  final age = int.tryParse(RegExp(r'(\d{2})').firstMatch('${c['age'] ?? ''} $all')?.group(1) ?? '') ?? 30;
  if (isFunny(c)) return (1.12, 0.12);
  if (age >= 50 || all.contains('old')) return (0.88, -0.15);
  if (c['gender'] == 'female') return (1.0, 0.04);
  return (0.96, -0.06);
}

/// Before dubbing: lines of characters now set to the phone voice are made
/// by the phone again (their Sarvam mark is removed).
Future<void> prepareDub(String pid) async {
  final d = await ProjectStore.load(pid);
  final phone = ((d['characters'] as List?) ?? const []).cast<Map>()
      .where((c) => c['sarvam_voice'] == 'phone').map((c) => c['name'].toString()).toSet();
  for (final sc in ((d['scenes'] as List?) ?? const []).cast<Map>()) {
    if (phone.contains(sc['character']?.toString()) && sc['dub'] == 'sarvam') {
      sc.remove('dub');
      sc.remove('voice_key');
    }
  }
  await ProjectStore.save(pid, d);
}

Future<List<int>> _speak(String key, String text, String code, String speaker, double pace, double pitch) async {
  for (var attempt = 0;; attempt++) {
    final r = await http
        .post(Uri.parse('https://api.sarvam.ai/text-to-speech'),
            headers: {'api-subscription-key': key, 'Content-Type': 'application/json'},
            body: jsonEncode({
              'text': text,
              'language_code': code,
              'speaker': speaker,
              'model': 'bulbul:v3',
              'pace': pace,
              'pitch': pitch,
              'speech_sample_rate': 24000,
            }))
        .timeout(const Duration(minutes: 1));
    if (r.statusCode == 200) {
      final audios = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['audios'] as List?;
      if (audios == null || audios.isEmpty) throw SarvamError('Sarvam sent no audio');
      return base64Decode(audios.first.toString());
    }
    var why = 'HTTP ${r.statusCode}';
    try {
      final e = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      final m = (e['error'] is Map ? (e['error'] as Map)['message'] : e['message'] ?? e['detail']);
      if (m != null) why = '$why: $m';
    } catch (_) {}
    if ((r.statusCode == 429 || r.statusCode >= 500) && attempt < 2) {
      await Future.delayed(Duration(seconds: 3 * (attempt + 1)));
      continue;
    }
    if (r.statusCode == 401 || r.statusCode == 403) throw SarvamError('Sarvam refused the key ($why). Check the key in Settings.');
    throw SarvamError('Sarvam: $why');
  }
}

/// True if this film's language has Sarvam voices.
bool sarvamSupports(String? language) => _sarvamLang.containsKey(language ?? '');

