// AI voices on Kaggle (Indic Parler-TTS, Apache-2.0): every character gets a
// voice described in words (deep, calm, fast, old...) so a film with four men
// has four different Tamil voices. The lines are spoken in the same Kaggle
// job as the video (storyforge_film.ipynb); the phone voices made first stay
// as the backup and are replaced scene by scene when the AI voices arrive.
import 'dart:convert';
import 'dart:io';

import 'kaggle.dart';
import 'app_settings.dart';
import 'project_store.dart';

const _malePitch = ['deep', 'low-pitched', 'husky', 'slightly low', 'medium-pitched', 'rich'];
const _femalePitch = ['clear', 'soft', 'slightly high', 'warm', 'bright', 'gentle'];
const _pace = [
  'calm and measured',
  'fast and energetic',
  'slow and serious',
  'lively and friendly',
  'confident and steady',
  'quick and nervous',
];
// Indic Parler-TTS's own named Tamil speakers: a named speaker keeps the
// same voice in every line.
const _tamilNamed = ['Jaya', 'Kavitha'];

String _age(Object? a) => switch (a?.toString()) {
      'child' => 'young child',
      'young' => 'young',
      'old' => 'elderly',
      _ => 'adult',
    };

/// The voice description for character number [i] (also editable on the
/// script page as "AI voice").
String voiceDescription(Map c, int i, String language, {int femaleIndex = -1}) {
  final own = (c['voice_desc'] ?? '').toString().trim();
  if (own.isNotEmpty) return own;
  final g = c['gender']?.toString();
  final female = g == 'female';
  final who = female ? 'female' : (g == 'male' ? 'male' : (i.isEven ? 'male' : 'female'));
  final pitch = (who == 'female' ? _femalePitch : _malePitch)[i % 6];
  final pace = _pace[i % _pace.length];
  final traits = (c['personality'] ?? '').toString().trim();
  final named = language == 'ta' && who == 'female' && femaleIndex >= 0 && femaleIndex < _tamilNamed.length
      ? '${_tamilNamed[femaleIndex]}\'s voice is ' : '';
  final base = named.isNotEmpty
      ? '$named$pitch and $pace'
      : 'A ${_age(c['age'])} $who speaker with a $pitch voice speaks in a $pace way';
  return '$base${traits.isEmpty ? '' : ', sounding $traits'}. '
      'Very clear audio, close-up recording with no background noise.';
}

const narratorDescription = 'A male speaker with a deep, clear voice narrates slowly and '
    'dramatically, like a film trailer. Very clear audio with no background noise.';

// English: Chatterbox (Resemble AI, MIT) speaks every line with emotion,
// cloning a distinct Kokoro (Apache-2.0) voice per character, so each one
// sounds like a different real person. No Hugging Face key needed.
// American voices first: the channel's films sound like Hollywood.
const _kokoroMale = ['am_michael', 'am_fenrir', 'am_eric', 'am_puck', 'am_liam', 'am_echo', 'am_adam', 'bm_george', 'bm_lewis', 'bm_daniel'];
const _kokoroFemale = ['af_heart', 'af_bella', 'af_nicole', 'af_sky', 'af_sarah', 'af_nova', 'af_kore', 'af_river', 'bf_emma', 'bf_isabella'];
const _kokoroAll = [..._kokoroMale, ..._kokoroFemale, 'bm_fable', 'am_adam', 'af_kore', 'af_river'];
const narratorVoice = 'am_onyx'; // deep American trailer-style narrator

/// For the script page: every English AI voice with a plain label.
const kokoroChoices = <String, String>{
  'am_michael': 'Michael (US man, warm)',
  'am_fenrir': 'Fenrir (US man, deep)',
  'am_eric': 'Eric (US man, confident)',
  'am_liam': 'Liam (US young man)',
  'am_puck': 'Puck (US young man, playful)',
  'am_echo': 'Echo (US man, light)',
  'am_onyx': 'Onyx (US man, low)',
  'am_adam': 'Adam (US man)',
  'bm_george': 'George (British older man, deep)',
  'bm_lewis': 'Lewis (British man, serious)',
  'bm_daniel': 'Daniel (British man)',
  'bm_fable': 'Fable (British storyteller)',
  'af_heart': 'Heart (US woman, warm)',
  'af_bella': 'Bella (US woman, lively)',
  'af_nicole': 'Nicole (US woman, soft)',
  'af_sarah': 'Sarah (US woman)',
  'af_sky': 'Sky (US young woman, light)',
  'af_nova': 'Nova (US young woman)',
  'af_kore': 'Kore (US woman, calm)',
  'af_river': 'River (US woman)',
  'bf_emma': 'Emma (British woman, clear)',
  'bf_isabella': 'Isabella (British woman, mature)',
  'bf_alice': 'Alice (British woman)',
  'bf_lily': 'Lily (British young woman)',
};

/// Strong feelings get more expressive speech.
double exaggerationFor(Object? emotion) {
  final e = (emotion ?? '').toString().toLowerCase();
  if (RegExp(r'angr|shock|scare|fear|excit|surpris|panic|shout|terrif|happy|joy|laugh').hasMatch(e)) return 0.75;
  if (RegExp(r'sad|calm|whisper|tired|soft|quiet|gentle|serious').hasMatch(e)) return 0.35;
  return 0.5;
}

/// A different Kokoro voice for every character (old men get the deeper
/// British voices first, children the lighter ones).
Map<String, String> englishVoices(List<Map> chars, [Map<String, String> remembered = const {}]) {
  final used = <String>{narratorVoice};
  final out = <String, String>{};
  for (final c in chars) {
    var own = (c['ai_voice'] ?? '').toString().trim();
    if (own.isEmpty) own = remembered[c['name'].toString().toLowerCase()] ?? '';
    if (_kokoroAll.contains(own)) {
      out[c['name'].toString()] = own;
      used.add(own);
      continue;
    }
    final female = c['gender'] == 'female';
    var pool = female ? _kokoroFemale : _kokoroMale;
    // A funny character gets the lively, bright voice first.
    if (isFunny(c)) pool = female ? ['af_sky', 'af_nova', ...pool] : ['am_puck', 'am_echo', ...pool];
    final age = c['age']?.toString();
    if (age == 'old') pool = female ? ['bf_isabella', 'bf_alice', ...pool] : ['bm_george', 'bm_lewis', ...pool];
    if (age == 'child' || age == 'young') pool = female ? ['af_sky', 'af_nova', ...pool] : ['am_puck', 'am_echo', ...pool];
    final v = pool.firstWhere((x) => !used.contains(x), orElse: () => pool[out.length % pool.length]);
    used.add(v);
    out[c['name'].toString()] = v;
  }
  return out;
}

/// The lines for the film job, or null when there is nothing to say.
Future<Map<String, dynamic>?> buildTtsJob(String pid, String hfToken) async {
  final d = await ProjectStore.load(pid);
  final language = (d['voice_language'] ?? d['language'] ?? 'ta').toString();
  if (language == 'en') {
    // Voices chosen in this film are remembered for the next episodes too.
    final st = await AppSettings.load();
    for (final c in ((d['characters'] as List?) ?? const []).cast<Map>()) {
      final v = (c['ai_voice'] ?? '').toString();
      if (_kokoroAll.contains(v)) st.characterVoices[(c['name'] ?? '').toString().toLowerCase()] = v;
    }
    await st.save();
    return _englishJob(d, st.characterVoices);
  }
  // Other languages are dubbed on the phone (Sarvam AI / phone voices), never on Kaggle.
  return null;
  final chars = ((d['characters'] as List?) ?? const []).cast<Map>();
  final desc = <String, (String, int)>{};
  var females = 0;
  for (var i = 0; i < chars.length; i++) {
    final c = chars[i];
    final fi = c['gender'] == 'female' ? females++ : -1;
    desc[c['name'].toString()] = (voiceDescription(c, i, language, femaleIndex: fi), 1000 + i);
  }
  final lines = <Map<String, dynamic>>[];
  for (final sc in ((d['scenes'] as List?) ?? const []).cast<Map>()) {
    final text = (sc['speech_text'] ?? sc['narration'] ?? '').toString().trim();
    if (text.isEmpty) continue;
    final who = sc['character']?.toString();
    final v = who != null ? desc[who] : null;
    lines.add({
      'scene_number': sc['scene_number'],
      'text': text,
      'description': v?.$1 ?? narratorDescription,
      'seed': v?.$2 ?? 999,
    });
  }
  if (lines.isEmpty) return null;
  return {'hf_token': hfToken, 'language': language, 'lines': lines};
}

/// Comedian / joker of the story (from the character's description).
bool isFunny(Map c) => RegExp(r'funn|comic|comed|joke|humou?r|clown|silly|playful|witty|cheeky')
    .hasMatch([c['role'], c['personality'], c['description'], c['voice_desc']].join(' ').toLowerCase());

Map<String, dynamic>? _englishJob(Map d, [Map<String, String> remembered = const {}]) {
  final chars = ((d['characters'] as List?) ?? const []).cast<Map>();
  final voices = englishVoices(chars, remembered);
  final lines = <Map<String, dynamic>>[];
  for (final sc in ((d['scenes'] as List?) ?? const []).cast<Map>()) {
    final text = (sc['speech_text'] ?? sc['narration'] ?? '').toString().trim();
    if (text.isEmpty) continue;
    final who = sc['character']?.toString();
    lines.add({
      'scene_number': sc['scene_number'],
      'text': text,
      'voice': (who != null ? voices[who] : null) ?? narratorVoice,
      'exaggeration': who == null ? 0.45 : exaggerationFor(sc['emotion']),
      // A funny character talks a little quicker and brighter; the rest slow and clear.
      'speed': who != null && chars.any((c) => c['name'] == who && isFunny(c)) ? 1.08 : 0.92,
    });
  }
  if (lines.isEmpty) return null;
  // Kokoro speaks each character with its own preset voice, so every
  // character sounds clearly different. (Chatterbox cloning made the men
  // sound alike, and the women alike.)
  return {'engine': 'kokoro', 'language': 'en', 'lines': lines};
}

/// After the film job: put the AI voices in place of the phone voices.
/// Returns a note for the user.
Future<String> applyKaggleVoices(String pid) async {
  final d = await ProjectStore.load(pid);
  final ref = (d['kaggle_voices_ref'] ?? d['kaggle_kernel_ref']) as String?;
  if (ref == null) return '';
  final k = await Kaggle.fromSettings();
  String? error;
  try {
    final text = await k.fetchText(ref, 'voices.json');
    if (text != null) {
      final m = jsonDecode(text) as Map;
      if (m['ok'] != true) error = (m['error'] ?? '').toString();
    }
  } catch (e) {
    error = 'could not read voices.json ($e)';
  }
  final got = <int>[];
  final failed = <String>[];
  final pattern = RegExp(r'(?:^|/)voices/scene_(\d+)\.wav$');
  final files = (await k.outputFiles(ref))
      .where((f) => pattern.hasMatch((f['fileName'] ?? '').toString()))
      .toList();
  for (final f in files) {
    final name = f['fileName'].toString();
    final n = int.parse(pattern.firstMatch(name)!.group(1)!);
    // Into a side file first: a failed download never breaks the phone voice.
    final dest = await ProjectStore.voiceFile(pid, n);
    final tmp = File('${dest.path}.ai');
    try {
      await k.downloadFile(f['url'].toString(), tmp, name);
      if (await tmp.length() < 1000) throw 'empty file';
      await tmp.rename(dest.path);
      got.add(n);
    } catch (e) {
      failed.add('scene $n: $e');
      if (await tmp.exists()) await tmp.delete();
    }
  }
  if (files.isEmpty && (error == null || error.isEmpty)) {
    error = 'Kaggle made no voice files';
  }
  if (got.isEmpty && failed.isNotEmpty) error = 'download failed (${failed.first})';
  final fresh = await ProjectStore.load(pid);
  for (final sc in ((fresh['scenes'] as List?) ?? const []).cast<Map>()) {
    if (got.contains(sc['scene_number'])) {
      sc['voice_key'] = 'kaggle-ai';
      sc['voice_path'] = (await ProjectStore.voiceFile(pid, sc['scene_number'] as int)).path;
    }
  }
  fresh['kaggle_voices'] = got.isEmpty ? 'error' : 'done';
  fresh['kaggle_voices_count'] = got.length;
  fresh.remove('kaggle_voices_error');
  if (got.isEmpty && error != null && error.isNotEmpty) fresh['kaggle_voices_error'] = error;
  await ProjectStore.save(pid, fresh);
  if (got.isEmpty) {
    return '⚠️ AI voices didn\'t work${error == null || error.isEmpty ? '' : ': $error'} — '
        'the phone voices are used.';
  }
  return '🗣 AI voices for ${got.length} scenes.';
}

/// Small helper for tests/debugging: does this project use AI voices?
bool usesKaggleVoices(Map d) => d['kaggle_voices'] != null;
