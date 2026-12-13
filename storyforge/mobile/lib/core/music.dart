// AI background music by mood. The film's scenes are grouped by mood (calm,
// happy, sad, action, suspense, surprise); Kaggle's free GPU makes one
// instrumental track per mood with ACE-Step 1.5 (MIT licence -- fine for
// YouTube monetisation), using the script writer's music notes. At assembly
// each scene gets the track of its own mood (film.dart).
import 'dart:convert';
import 'dart:io';

import 'kaggle.dart';
import 'project_store.dart';

class MusicError implements Exception {
  final String message;
  MusicError(this.message);
  @override
  String toString() => message;
}

const _moodMusic = {
  'calm': 'gentle bansuri flute, soft strings and light veena, peaceful, slow tempo',
  'happy': 'cheerful bright melody, light tabla and hand percussion, flute and mandolin, upbeat',
  'sad': 'slow emotional piano and cello with soft violin, melancholic, tender',
  'action': 'energetic orchestral drums, brass and fast strings, intense, driving rhythm',
  'suspense': 'dark ambient tension, low strings, soft pulsing drums, mysterious',
  'surprise': 'playful pizzicato strings with sudden orchestral hits, curious and lively',
};

List<Map<String, dynamic>> musicTracksFor(List<Map> scenes) {
  final seconds = <String, double>{};
  final notes = <String, String>{};
  for (final s in scenes) {
    final mood = (s['mood'] ?? 'calm').toString();
    final m = _moodMusic.containsKey(mood) ? mood : 'calm';
    seconds[m] = (seconds[m] ?? 0) + ((s['duration_seconds'] ?? 5) as num).toDouble();
    final note = (s['music'] ?? '').toString().trim();
    if (note.isNotEmpty && !notes.containsKey(m)) notes[m] = note;
  }
  return [
    for (final m in seconds.keys)
      {
        'mood': m,
        // Room for longer voice lines; the app loops/cuts it to fit anyway.
        'seconds': (seconds[m]! * 1.4 + 10).clamp(30, 180).round(),
        'prompt': '${notes[m] != null ? '${notes[m]}, ' : ''}${_moodMusic[m]}, '
            'instrumental background score for an animated short film, no vocals, '
            'soft enough to sit under dialogue',
      }
  ];
}

class MoodMusic {
  static Future<String> start(String pid) async {
    final d = await ProjectStore.load(pid);
    final scenes = ((d['scenes'] as List?) ?? const []).cast<Map>();
    if (scenes.isEmpty) throw MusicError('Write the script first.');
    final k = await Kaggle.fromSettings();
    final ref = await k.startMusic(pid, musicTracksFor(scenes));
    d['music_kernel_ref'] = ref;
    d['music_state'] = 'making';
    d['music_started_at'] = DateTime.now().millisecondsSinceEpoch;
    d.remove('music_error');
    await ProjectStore.save(pid, d);
    return ref;
  }

  /// null while Kaggle is still working; the moods made when done.
  static Future<List<String>?> check(String pid) async {
    final d = await ProjectStore.load(pid);
    final ref = d['music_kernel_ref'] as String?;
    if (ref == null) return null;
    final k = await Kaggle.fromSettings();
    final st = await k.status(ref);
    if (st.state == 'error' || st.state == 'cancelled') {
      await _fail(pid, 'The music job on Kaggle ${st.state == 'error' ? 'failed' : 'was cancelled'}'
          '${st.failureMessage != null ? ': ${st.failureMessage}' : ''}.');
    }
    if (st.state != 'complete') return null;

    final manifestText = await k.fetchText(ref, 'music.json');
    final manifest = manifestText == null ? const {} : jsonDecode(manifestText) as Map;
    final folder = await ProjectStore.folder(pid);
    final made = <String, String>{};
    await k.downloadOutputs(ref, RegExp(r'(?:^|/)music_(\w+)\.flac$'), (name) async {
      final mood = RegExp(r'music_(\w+)\.flac$').firstMatch(name)!.group(1)!;
      made[mood] = 'assets/music/$mood.flac';
      return File('${folder.path}/assets/music/$mood.flac');
    });
    if (made.isEmpty) {
      await _fail(pid, (manifest['error'] ?? 'Kaggle made no music.').toString());
    }
    final fresh = await ProjectStore.load(pid);
    fresh['ai_music'] = made;
    fresh['music_state'] = 'done';
    fresh['music_mode'] = 'ai';
    fresh.remove('music_error');
    await ProjectStore.save(pid, fresh);
    return made.keys.toList();
  }

  static Future<Never> _fail(String pid, String msg) async {
    final d = await ProjectStore.load(pid);
    d['music_state'] = 'error';
    d['music_error'] = msg;
    await ProjectStore.save(pid, d);
    throw MusicError(msg);
  }
}
