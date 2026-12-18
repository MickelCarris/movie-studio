// Lip sync for talking characters, on Kaggle's free GPU (LatentSync 1.5:
// Apache-2.0 code, OpenRAIL++ weights -- commercial use allowed). Runs after
// the video render: the notebook gets the rendered clips from the render
// notebook's output and each talking scene's voice from the app, and moves
// the speaker's mouth to the voice. Scenes where no face is found (often
// animal characters) keep their original clip. The original clip is kept as
// clips/orig_scene_NNN.mp4.
import 'dart:convert';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';

import 'kaggle.dart';
import 'kaggle_voices.dart';
import 'project_store.dart';

class LipSyncError implements Exception {
  final String message;
  LipSyncError(this.message);
  @override
  String toString() => message;
}

class LipSync {
  /// Talking scenes that can be lip synced now: a character speaks, the
  /// clip came from the Kaggle render, and the voice exists.
  /// Lip sync only for people: a crow's beak or a tree must not get human lips,
  /// and narrator lines have no face to sync.
  static Set<String> _humans(Map d) => {
        for (final c in ((d['characters'] as List?) ?? const []).cast<Map>())
          if ((c['kind'] ?? 'human') == 'human') c['name'].toString()
      };

  static Future<List<int>> candidates(String pid) async {
    final d = await ProjectStore.load(pid);
    final fromKaggle = ((d['kaggle_clips'] as List?) ?? const []).map((e) => e as int).toSet();
    final people = _humans(d);
    final out = <int>[];
    for (final s in ((d['scenes'] as List?) ?? const []).cast<Map>()) {
      final n = s['scene_number'] as int;
      if (!people.contains(s['character']) || !fromKaggle.contains(n)) continue;
      if (!await (await ProjectStore.voiceFile(pid, n)).exists()) continue;
      out.add(n);
    }
    return out;
  }

  /// Talking scenes whose voice exists (before any clip is rendered): what
  /// goes into the one-job film render.
  static Future<List<int>> voicedTalkingScenes(String pid) async {
    final d = await ProjectStore.load(pid);
    final people = _humans(d);
    final out = <int>[];
    for (final s in ((d['scenes'] as List?) ?? const []).cast<Map>()) {
      final n = s['scene_number'] as int;
      if (!people.contains(s['character'])) continue;
      if (!await (await ProjectStore.voiceFile(pid, n)).exists()) continue;
      out.add(n);
    }
    return out;
  }

  /// The voices of [scenes], small enough to go inside the notebook.
  static Future<List<Map<String, dynamic>>> voicePayload(String pid, List<int> scenes) async {
    final folder = await ProjectStore.folder(pid);
    final payload = <Map<String, dynamic>>[];
    for (final n in scenes) {
      final voice = await ProjectStore.voiceFile(pid, n);
      final small = File('${folder.path}/audio/lip_$n.m4a');
      final session = await FFmpegKit.executeWithArguments(
          ['-y', '-i', voice.path, '-ac', '1', '-ar', '24000', '-c:a', 'aac', '-b:a', '48k', small.path]);
      if (!ReturnCode.isSuccess(await session.getReturnCode())) {
        throw LipSyncError('Could not prepare the voice of scene $n.');
      }
      payload.add({'scene_number': n, 'voice_b64': base64Encode(await small.readAsBytes())});
      await small.delete();
    }
    return payload;
  }

  static Future<String> start(String pid) async {
    final d = await ProjectStore.load(pid);
    final renderRef = d['kaggle_kernel_ref'] as String?;
    if (renderRef == null || d['kaggle_fetched'] != true) {
      throw LipSyncError('Lip sync needs the Kaggle video clips first.');
    }
    final scenes = await candidates(pid);
    if (scenes.isEmpty) {
      throw LipSyncError('No talking scenes to lip sync. Make the voice first (step 2).');
    }
    // Small voice files (AAC 48 kb/s mono) go inside the notebook.
    final payload = await voicePayload(pid, scenes);
    final k = await Kaggle.fromSettings();
    final ref = await k.startLipSync(pid, renderRef, payload);
    final fresh = await ProjectStore.load(pid);
    fresh['lipsync_kernel_ref'] = ref;
    fresh['lipsync_state'] = 'making';
    fresh['lipsync_started_at'] = DateTime.now().millisecondsSinceEpoch;
    fresh['lipsync_kaggle_state'] = 'queued';
    fresh.remove('lipsync_running_since');
    fresh.remove('lipsync_error');
    fresh.remove('lipsync_combined');
    await ProjectStore.save(pid, fresh);
    return ref;
  }

  /// null while still working; when done: (synced scenes, skipped scene -> reason).
  static Future<(List<int>, Map<String, String>)?> check(String pid,
      {void Function(String note)? onProgress}) async {
    final d = await ProjectStore.load(pid);
    final ref = d['lipsync_kernel_ref'] as String?;
    if (ref == null) return null;
    final k = await Kaggle.fromSettings();
    final st = await k.status(ref);
    if (st.state == 'error' || st.state == 'cancelled') {
      await _fail(pid, 'The lip sync job on Kaggle ${st.state == 'error' ? 'failed' : 'was cancelled'}'
          '${st.failureMessage != null ? ': ${st.failureMessage}' : ''}. The clips stay as they were.');
    }
    if (st.state != 'complete') {
      // Remember what Kaggle says, so the app can show waiting vs working.
      final cur = await ProjectStore.load(pid);
      if (cur['lipsync_kaggle_state'] != st.state) {
        cur['lipsync_kaggle_state'] = st.state;
        if (st.state == 'running') cur['lipsync_running_since'] = DateTime.now().millisecondsSinceEpoch;
        await ProjectStore.save(pid, cur);
      }
      return null;
    }
    // Same job as the video: swap clips only after the video clips are in.
    if (d['lipsync_combined'] == true && d['kaggle_fetched'] != true) return null;
    // New AI voices from this same job go in first, so lips and voice match.
    if (d['kaggle_voices'] == 'making' && d['kaggle_voices_ref'] == ref) {
      try {
        await applyKaggleVoices(pid);
      } catch (err) {
        final e = await ProjectStore.load(pid);
        e['kaggle_voices'] = 'error';
        e['kaggle_voices_error'] = err.toString();
        await ProjectStore.save(pid, e);
      }
    }
    if (d['lipsync_requested'] == false) {
      // A voices-only job (lip sync switched off): nothing to swap.
      final fresh = await ProjectStore.load(pid);
      fresh['lipsync_state'] = 'done';
      fresh.remove('lipsync_requested');
      await ProjectStore.save(pid, fresh);
      return (<int>[], <String, String>{});
    }

    final text = await k.fetchText(ref, 'lipsync.json');
    final manifest = text == null ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(text) as Map);
    final skipped = Map<String, String>.from(
        ((manifest['skipped'] as Map?) ?? const {}).map((k, v) => MapEntry(k.toString(), v.toString())));
    final folder = await ProjectStore.folder(pid);
    final synced = <int>[];
    await k.downloadOutputs(ref, RegExp(r'(?:^|/)lipsync/scene_(\d+)\.mp4$'), (name) async {
      final n = int.parse(RegExp(r'scene_(\d+)\.mp4$').firstMatch(name)!.group(1)!);
      return File('${folder.path}/clips/lip_scene_${n.toString().padLeft(3, '0')}.mp4');
    }, onProgress: onProgress);
    // Swap in the lip-synced clips, keeping each original once.
    await for (final f in Directory('${folder.path}/clips').list()) {
      final m = RegExp(r'lip_scene_(\d+)\.mp4$').firstMatch(f.path);
      if (f is! File || m == null) continue;
      final n = int.parse(m.group(1)!);
      final clip = await ProjectStore.clipFile(pid, n);
      final orig = File('${folder.path}/clips/orig_scene_${m.group(1)}.mp4');
      if (!await orig.exists() && await clip.exists()) await clip.rename(orig.path);
      await f.rename(clip.path);
      synced.add(n);
    }
    if (synced.isEmpty && manifest['error'] != null) {
      await _fail(pid, '${manifest['error']} The clips stay as they were.');
    }
    final fresh = await ProjectStore.load(pid);
    fresh['lipsync_state'] = 'done';
    fresh['lipsynced'] = synced..sort();
    fresh['lipsync_skipped'] = skipped;
    fresh['lipsync_errors'] = manifest['errors'] ?? {};
    await ProjectStore.save(pid, fresh);
    return (synced, skipped);
  }

  static Future<Never> _fail(String pid, String msg) async {
    final d = await ProjectStore.load(pid);
    d['lipsync_state'] = 'error';
    d['lipsync_error'] = msg;
    await ProjectStore.save(pid, d);
    throw LipSyncError(msg);
  }
}
