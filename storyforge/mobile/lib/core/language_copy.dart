// "Make a copy in another language": the same film (same video clips, same
// characters, same Kaggle render) with every spoken line translated, for a
// second channel in Tamil (or English). The original film stays as it is.
// After the copy: make the voice (phone, or AI voices on Kaggle - which also
// lip sync again), then assemble.
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'app_settings.dart';
import 'project_store.dart';
import 'translate.dart';

class CopyError implements Exception {
  final String message;
  CopyError(this.message);
  @override
  String toString() => message;
}

/// Gemini translates all lines in one go (keeps names, natural spoken style).
Future<List<String>?> _geminiTranslate(List<String> lines, String dst) async {
  final s = await AppSettings.load();
  final key = (s.geminiKey ?? '').trim();
  if (key.isEmpty) return null;
  final model = s.geminiModel.trim().isEmpty ? 'gemini-flash-latest' : s.geminiModel.trim();
  final lang = languageNames[dst] ?? dst;
  final prompt = 'Translate each line of this animated film\'s dialogue into natural, spoken $lang '
      '(how people really talk, not book style). Keep every character name as it is. '
      '${dst == 'en' ? 'Use English words for family/address words (brother, sister, grandma) and money in rupees or millions/billions, no Indian-language words. ' : ''}'
      'Answer with ONE JSON array of strings, exactly ${lines.length} items, same order, nothing else.\n\n'
      '${jsonEncode(lines)}';
  try {
    final r = await http
        .post(
          Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent'),
          headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
          body: jsonEncode({
            'contents': [
              {
                'role': 'user',
                'parts': [
                  {'text': prompt}
                ]
              }
            ],
            'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0.3},
          }),
        )
        .timeout(const Duration(minutes: 5));
    if (r.statusCode != 200) return null;
    final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    final parts = (((d['candidates'] as List?)?.first as Map?)?['content'] as Map?)?['parts'] as List?;
    final text = (parts ?? const []).map((p) => (p as Map)['text'] ?? '').join();
    final out = (jsonDecode(text) as List).map((e) => e.toString()).toList();
    return out.length == lines.length ? out : null;
  } catch (_) {
    return null;
  }
}

Future<void> _copyDir(Directory src, Directory dst, bool Function(String rel) keep, String root) async {
  await dst.create(recursive: true);
  await for (final e in src.list()) {
    final name = e.path.split('/').last;
    final rel = e.path.substring(root.length + 1);
    if (!keep(rel)) continue;
    if (e is Directory) {
      await _copyDir(e, Directory('${dst.path}/$name'), keep, root);
    } else if (e is File) {
      await e.copy('${dst.path}/$name');
    }
  }
}

/// Returns the new film's id.
Future<String> copyInLanguage(String pid, String dst, {void Function(String)? onProgress}) async {
  final d = await ProjectStore.load(pid);
  final scenes = ((d['scenes'] as List?) ?? const []).cast<Map>();
  if (scenes.isEmpty) throw CopyError('This film has no script yet.');
  final src = (d['language'] ?? 'en').toString();
  final lines = [for (final s in scenes) (s['narration'] ?? '').toString()];

  onProgress?.call('Translating ${lines.length} lines into ${languageNames[dst] ?? dst}…');
  var out = await _geminiTranslate(lines, dst);
  if (out == null) {
    out = <String>[];
    for (var i = 0; i < lines.length; i++) {
      onProgress?.call('Translating line ${i + 1}/${lines.length}…');
      out.add(lines[i].trim().isEmpty ? '' : await translateText(lines[i], src, dst));
    }
  }

  onProgress?.call('Copying the video clips…');
  final from = await ProjectStore.folder(pid);
  final created = await ProjectStore.create(
      title: '${d['title'] ?? 'Film'} (${languageNames[dst] ?? dst})', story: (d['story'] ?? '').toString(),
      language: dst);
  final nid = created['id'] as String;
  final to = await ProjectStore.folder(nid);
  // Clips, character pictures and AI music come along; voices and the
  // finished film are made again in the new language.
  await _copyDir(from, to, (rel) {
    if (rel == 'project.json' || rel.startsWith('audio') || rel == 'final_video.mp4') return false;
    if (rel.startsWith('subtitles')) return false;
    return true;
  }, from.path);

  final nd = Map<String, dynamic>.from(jsonDecode(jsonEncode(d)) as Map);
  nd['id'] = nid;
  nd['title'] = created['title'];
  nd['created_at'] = created['created_at'];
  nd['language'] = dst;
  nd['voice_language'] = dst;
  nd['copied_from'] = pid;
  final ns = (nd['scenes'] as List).cast<Map>();
  for (var i = 0; i < ns.length; i++) {
    ns[i]['narration'] = out[i];
    for (final k in ['speech_text', 'voice_key', 'voice_path']) {
      ns[i].remove(k);
    }
  }
  // The script page shows the screenplay: same lines, in the same order.
  final shots = (((nd['screenplay'] as Map?)?['shots'] as List?) ?? const []).cast<Map>();
  var j = 0;
  for (final sh in shots) {
    if ((sh['text'] ?? '').toString().trim().isEmpty) continue;
    if (j < out.length) sh['text'] = out[j++];
  }
  for (final k in [
    'kaggle_voices', 'kaggle_voices_ref', 'kaggle_voices_count', 'kaggle_voices_error',
    'lipsync_kernel_ref', 'lipsync_state', 'lipsynced', 'lipsync_skipped', 'lipsync_error',
    'lipsync_errors', 'lipsync_combined', 'lipsync_requested', 'lipsync_running_since',
    'script_kernel_ref', 'music_kernel_ref',
  ]) {
    nd.remove(k);
  }
  if (nd['music_state'] == 'making') nd.remove('music_state');
  await ProjectStore.save(nid, nd);
  return nid;
}

