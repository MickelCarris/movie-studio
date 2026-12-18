// What happens by itself after each Kaggle job, so the user doesn't have to
// press every button: video clips arrive -> lip sync (if on and the voice
// exists) -> AI music by mood (if chosen) -> ready to assemble.
import 'dart:convert';
import 'dart:io';

import 'char_pictures.dart';
import 'kaggle.dart';
import 'kaggle_voices.dart';
import 'lipsync.dart';
import 'music.dart';
import 'project_store.dart';

/// Call right after the render's clips were downloaded. Returns a note for
/// the user about what started next (or null).
Future<String?> afterClipsArrived(String pid, List<int> got) async {
  await _fetchCharacterPictures(pid);
  // AI voices from the same job replace the phone voices first, so the
  // lip-synced clips and the film use the same voice.
  if ((await ProjectStore.load(pid))['kaggle_voices'] == 'making') {
    try {
      await applyKaggleVoices(pid);
    } catch (_) {
      final d0 = await ProjectStore.load(pid);
      d0['kaggle_voices'] = 'error';
      await ProjectStore.save(pid, d0);
    }
  }
  final d = await ProjectStore.load(pid);
  d['kaggle_clips'] = got;
  if (d['lipsync_combined'] == true && d['lipsync_kernel_ref'] == d['kaggle_kernel_ref']) {
    // Lip sync ran in the same Kaggle job: its clips are ready to swap in.
    for (final k in ['lipsynced', 'lipsync_skipped', 'lipsync_error']) {
      d.remove(k);
    }
    d['lipsync_state'] = 'making';
    d['auto_music_pending'] = false;
    await ProjectStore.save(pid, d);
    final folder = await ProjectStore.folder(pid);
    await for (final f in Directory('${folder.path}/clips').list()) {
      if (f is File && f.path.contains('/orig_scene_')) await f.delete();
    }
    return '👄 Getting the lip-synced scenes from the same Kaggle job…';
  }
  // New clips: any earlier lip sync belonged to the old ones.
  for (final k in ['lipsync_kernel_ref', 'lipsync_state', 'lipsynced', 'lipsync_skipped', 'lipsync_error']) {
    d.remove(k);
  }
  final autoMusic = d['music_state'] == null &&
      (d['music_mode'] == null ? d['music_path'] == null : d['music_mode'] == 'ai');
  d['auto_music_pending'] = autoMusic;
  await ProjectStore.save(pid, d);
  final folder = await ProjectStore.folder(pid);
  await for (final f in Directory('${folder.path}/clips').list()) {
    if (f is File && f.path.contains('/orig_scene_')) await f.delete();
  }

  if (d['lipsync_on'] != false && (await LipSync.candidates(pid)).isNotEmpty) {
    try {
      await LipSync.start(pid);
      return '👄 Lip sync started on Kaggle for the talking scenes (about 1–2 min per scene).';
    } catch (e) {
      final note = '⚠️ Lip sync not started: $e';
      final music = await _startPendingMusic(pid);
      return music == null ? note : '$note\n$music';
    }
  }
  return _startPendingMusic(pid);
}

/// The reference picture Kaggle drew for each character (used to keep them
/// looking the same): saved under assets/characters/ and shown on the script
/// page. Optional: a failure here changes nothing else.
Future<void> _fetchCharacterPictures(String pid) async {
  try {
    final d = await ProjectStore.load(pid);
    final ref = d['kaggle_kernel_ref'] as String?;
    if (ref == null) return;
    final k = await Kaggle.fromSettings();
    final text = await k.fetchText(ref, 'characters.json');
    if (text == null) return;
    final names = Map<String, dynamic>.from(jsonDecode(text) as Map);
    final folder = await ProjectStore.folder(pid);
    final got = <String, String>{};
    await k.downloadOutputs(ref, RegExp(r'(?:^|/)characters/(char_\d+\.png)$'), (name) async {
      final file = RegExp(r'(char_\d+\.png)$').firstMatch(name)!.group(1)!;
      final who = names[file]?.toString();
      if (who == null) return null;
      got[who] = 'assets/characters/$file';
      return File('${folder.path}/assets/characters/$file');
    });
    // Kept for the next episodes: the same character keeps the same picture.
    for (final e in got.entries) {
      await CharPictures.remember(e.key, File('${folder.path}/${e.value}'));
    }
    if (got.isEmpty) return;
    final fresh = await ProjectStore.load(pid);
    for (final list in [fresh['characters'], (fresh['screenplay'] as Map?)?['characters']]) {
      for (final c in ((list as List?) ?? const []).cast<Map>()) {
        final img = got[c['name']?.toString()];
        if (img != null) c['image'] = img;
      }
    }
    await ProjectStore.save(pid, fresh);
  } catch (_) {}
}

/// Call after the lip sync job ended (done or failed).
Future<String?> afterLipSync(String pid) => _startPendingMusic(pid);

Future<String?> _startPendingMusic(String pid) async {
  final d = await ProjectStore.load(pid);
  if (d['auto_music_pending'] != true) return null;
  d['auto_music_pending'] = false;
  await ProjectStore.save(pid, d);
  try {
    await MoodMusic.start(pid);
    return '🎵 AI music by mood started on Kaggle.';
  } catch (e) {
    return '⚠️ AI music not started: $e';
  }
}

/// For when the app is opened again: moves any finished lip sync / music
/// job along. Returns notes for the user.
Future<List<String>> continueJobs(String pid, String title) async {
  final notes = <String>[];
  var d = await ProjectStore.load(pid);
  if (d['lipsync_state'] == 'making') {
    try {
      final r = await LipSync.check(pid);
      if (r != null) {
        notes.add('$title: lip sync done for ${r.$1.length} scenes');
        final next = await afterLipSync(pid);
        if (next != null) notes.add('$title: $next');
      }
    } on LipSyncError catch (e) {
      notes.add('$title: $e');
      final next = await afterLipSync(pid);
      if (next != null) notes.add('$title: $next');
    } catch (_) {}
  }
  d = await ProjectStore.load(pid);
  if (d['music_state'] == 'making') {
    try {
      final made = await MoodMusic.check(pid);
      if (made != null) notes.add('$title: AI music ready (${made.join(', ')})');
    } on MusicError catch (e) {
      notes.add('$title: $e');
    } catch (_) {}
  }
  return notes;
}
