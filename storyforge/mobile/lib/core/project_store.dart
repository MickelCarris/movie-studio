// Projects live inside the app's own storage (no backend, no Termux).
// Same layout and the same project.json fields the old Python backend used,
// so the rest of the pipeline reads like the old one:
//   <app documents>/storyforge/projects/<id>/project.json
//                                            audio/voice_001.wav
//                                            clips/scene_001.mp4
//                                            assets/background.mp3
//                                            final_video.mp4
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';

class ProjectStore {
  static Directory? _root;

  static Future<Directory> root() async {
    if (_root != null) return _root!;
    final docs = await getApplicationDocumentsDirectory();
    final d = Directory('${docs.path}/storyforge/projects');
    await d.create(recursive: true);
    _root = d;
    return d;
  }

  static Future<Directory> folder(String pid) async {
    final r = await root();
    final d = Directory('${r.path}/$pid');
    for (final sub in ['audio', 'clips', 'assets', 'subtitles']) {
      await Directory('${d.path}/$sub').create(recursive: true);
    }
    return d;
  }

  /// Lower-case hex only: the Kaggle notebook slug is built from it.
  static String _newId() {
    final rnd = Random.secure();
    return List.generate(16, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  static Future<Map<String, dynamic>> create({
    required String title,
    required String story,
    required String language,
  }) async {
    final pid = _newId();
    final data = <String, dynamic>{
      'id': pid,
      'title': title,
      'story': story,
      'language': language,
      'scenes': <dynamic>[],
      'characters': <dynamic>[],
      'scene_engine': null,
      'created_at': DateTime.now().toIso8601String(),
    };
    await save(pid, data);
    return data;
  }

  static Future<bool> exists(String pid) async =>
      File('${(await root()).path}/$pid/project.json').exists();

  /// Rebuilds a film from the job inside its Kaggle render notebook (same
  /// id, so its Kaggle jobs and clips belong to it again). Voices are made
  /// again on the phone; the clips are downloaded from Kaggle.
  static Future<String> recover(Map<String, dynamic> job, String renderRef) async {
    final pid = job['project_id'].toString();
    final scenes = ((job['scenes'] as List?) ?? const []).cast<Map>();
    final characters = (job['characters'] as List?) ?? const [];
    final data = <String, dynamic>{
      'id': pid,
      'title': job['title'] ?? 'Recovered film',
      'story': scenes.map((s) => (s['narration'] ?? '').toString()).join('\n'),
      'language': job['language'] ?? 'en',
      'scenes': scenes,
      'characters': characters,
      'scene_engine': 'recovered',
      // The script page works from a screenplay: rebuild one from the shots.
      'screenplay': {
        'title': job['title'] ?? '',
        'characters': characters,
        'shots': [
          for (final s in scenes)
            {
              'speaker': s['character'],
              'text': s['narration'],
              'emotion': s['expression'],
              'location': s['location'],
              'time_of_day': s['time_of_day'],
              'camera': s['camera'],
              'action': '',
              'characters_in_shot': [if (s['character'] != null) s['character']],
              'mood': s['mood'],
              'music': s['music'],
            }
        ],
      },
      'kaggle_kernel_ref': renderRef,
      'kaggle_state': 'complete',
      'kaggle_fetched': false,
      'created_at': DateTime.now().toIso8601String(),
    };
    await save(pid, data);
    return pid;
  }

  static Future<Map<String, dynamic>> load(String pid) async {
    final f = File('${(await folder(pid)).path}/project.json');
    if (!await f.exists()) throw StateError('Project not found');
    return Map<String, dynamic>.from(jsonDecode(await f.readAsString()) as Map);
  }

  static Future<void> save(String pid, Map<String, dynamic> data) async {
    final f = File('${(await folder(pid)).path}/project.json');
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(data));
    await tmp.rename(f.path); // atomic: a crash never leaves half a file
  }

  static Future<void> delete(String pid) async {
    final d = Directory('${(await root()).path}/$pid');
    if (await d.exists()) await d.delete(recursive: true);
  }

  static Future<File> clipFile(String pid, int sceneNumber) async =>
      File('${(await folder(pid)).path}/clips/scene_${_pad(sceneNumber)}.mp4');

  static Future<File> voiceFile(String pid, int sceneNumber) async =>
      File('${(await folder(pid)).path}/audio/voice_${_pad(sceneNumber)}.wav');

  static Future<File> finalFile(String pid) async =>
      File('${(await folder(pid)).path}/final_video.mp4');

  static String _pad(int n) => n.toString().padLeft(3, '0');

  /// Summary rows for the home screen, newest first.
  static Future<List<ProjectSummary>> list() async {
    final r = await root();
    final out = <ProjectSummary>[];
    await for (final e in r.list()) {
      if (e is! Directory) continue;
      final pf = File('${e.path}/project.json');
      if (!await pf.exists()) continue;
      try {
        final d = jsonDecode(await pf.readAsString()) as Map;
        final scenes = (d['scenes'] as List?) ?? const [];
        var clips = 0;
        for (final s in scenes) {
          final n = (s as Map)['scene_number'];
          if (n is int && await File('${e.path}/clips/scene_${_pad(n)}.mp4').exists()) {
            clips++;
          }
        }
        out.add(ProjectSummary(
          id: d['id'] as String,
          title: (d['title'] ?? 'Untitled').toString(),
          language: (d['language'] ?? 'en').toString(),
          scenesTotal: scenes.length,
          clipsImported: clips,
          hasFinal: await File('${e.path}/final_video.mp4').exists(),
          renderState: d['kaggle_state']?.toString(),
          modified: await pf.lastModified(),
        ));
      } catch (_) {
        // A damaged project must not hide all the others.
      }
    }
    out.sort((a, b) => b.modified.compareTo(a.modified));
    return out;
  }
}

class ProjectSummary {
  final String id, title, language;
  final int scenesTotal, clipsImported;
  final bool hasFinal;
  final String? renderState;
  final DateTime modified;
  ProjectSummary({
    required this.id,
    required this.title,
    required this.language,
    required this.scenesTotal,
    required this.clipsImported,
    required this.hasFinal,
    required this.renderState,
    required this.modified,
  });
}
