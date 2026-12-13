// What happens by itself after each Kaggle job, so the user doesn't have to
// press every button: video clips arrive -> lip sync (if on and the voice
// exists) -> AI music by mood (if chosen) -> ready to assemble.
import 'dart:io';

import 'lipsync.dart';
import 'music.dart';
import 'project_store.dart';

/// Call right after the render's clips were downloaded. Returns a note for
/// the user about what started next (or null).
Future<String?> afterClipsArrived(String pid, List<int> got) async {
  final d = await ProjectStore.load(pid);
  d['kaggle_clips'] = got;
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
