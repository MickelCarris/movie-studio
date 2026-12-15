// AI voices on Kaggle (Indic Parler-TTS, Apache-2.0): every character gets a
// voice described in words (deep, calm, fast, old...) so a film with four men
// has four different Tamil voices. The lines are spoken in the same Kaggle
// job as the video (storyforge_film.ipynb); the phone voices made first stay
// as the backup and are replaced scene by scene when the AI voices arrive.
import 'dart:convert';

import 'kaggle.dart';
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

/// The lines for the film job, or null when there is nothing to say.
Future<Map<String, dynamic>?> buildTtsJob(String pid, String hfToken) async {
  final d = await ProjectStore.load(pid);
  final language = (d['voice_language'] ?? d['language'] ?? 'ta').toString();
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

/// After the film job: put the AI voices in place of the phone voices.
/// Returns a note for the user.
Future<String> applyKaggleVoices(String pid) async {
  final d = await ProjectStore.load(pid);
  final ref = d['kaggle_kernel_ref'] as String?;
  if (ref == null) return '';
  final k = await Kaggle.fromSettings();
  String? error;
  try {
    final text = await k.fetchText(ref, 'voices.json');
    if (text != null) {
      final m = jsonDecode(text) as Map;
      if (m['ok'] != true) error = (m['error'] ?? '').toString();
    }
  } catch (_) {}
  final got = <int>[];
  await k.downloadOutputs(ref, RegExp(r'(?:^|/)voices/scene_(\d+)\.wav$'), (name) async {
    final n = int.parse(RegExp(r'scene_(\d+)\.wav$').firstMatch(name)!.group(1)!);
    got.add(n);
    return ProjectStore.voiceFile(pid, n);
  });
  final fresh = await ProjectStore.load(pid);
  for (final sc in ((fresh['scenes'] as List?) ?? const []).cast<Map>()) {
    if (got.contains(sc['scene_number'])) {
      sc['voice_key'] = 'kaggle-ai';
      sc['voice_path'] = (await ProjectStore.voiceFile(pid, sc['scene_number'] as int)).path;
    }
  }
  fresh['kaggle_voices'] = got.isEmpty ? 'error' : 'done';
  fresh['kaggle_voices_count'] = got.length;
  if (error != null && error.isNotEmpty) fresh['kaggle_voices_error'] = error;
  await ProjectStore.save(pid, fresh);
  if (got.isEmpty) {
    return '⚠️ AI voices didn\'t work${error == null || error.isEmpty ? '' : ': $error'} — '
        'the phone voices are used.';
  }
  return '🗣 AI voices for ${got.length} scenes.';
}

/// Small helper for tests/debugging: does this project use AI voices?
bool usesKaggleVoices(Map d) => d['kaggle_voices'] != null;
