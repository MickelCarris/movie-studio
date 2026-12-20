// Kaggle free-GPU render, driven straight from the app (no backend, no
// Termux, no kaggle CLI). Uses the same JSON API the official kaggle CLI
// 2.x uses under the hood (kagglesdk: POST https://api.kaggle.com/v1/
// kernels.KernelsApiService/<Method>, HTTP basic auth with the kaggle.json
// username + key), and pushes the same render notebook with the job
// embedded in it, exactly as backend/app/kaggle_auto.py did.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import 'app_settings.dart';
import 'char_pictures.dart';
import 'project_store.dart';

class KaggleError implements Exception {
  final String message;
  KaggleError(this.message);
  @override
  String toString() => message;
}

class KaggleStatus {
  /// queued | running | complete | error | cancelled | unknown
  final String state;
  final String? failureMessage;
  KaggleStatus(this.state, this.failureMessage);
}

class Kaggle {
  static const _base = 'https://api.kaggle.com/v1/kernels.KernelsApiService';

  final String username, key;
  Kaggle(this.username, this.key);

  static Future<Kaggle> fromSettings() async {
    final s = await AppSettings.load();
    if (!s.hasKaggle) {
      throw KaggleError('Add your Kaggle account first: gear icon → Kaggle account.');
    }
    return Kaggle(s.kaggleUsername!.trim(), s.kaggleKey!.trim());
  }

  /// One quiet retry when Kaggle answers 499 or 5xx (busy / request cut off).
  Future<Map<String, dynamic>> _call(String method, Map<String, dynamic> body) async {
    try {
      return await _call1(method, body);
    } on KaggleError catch (e) {
      if (!RegExp(r'Kaggle error (499|5\d\d) ').hasMatch(e.message)) rethrow;
      await Future.delayed(const Duration(seconds: 5));
      return _call1(method, body);
    }
  }

  Future<Map<String, dynamic>> _call1(String method, Map<String, dynamic> body) async {
    http.Response r;
    try {
      r = await http
          .post(
            Uri.parse('$_base/$method'),
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': 'kaggle-api/v1.7.0',
              'Authorization': 'Basic ${base64Encode(utf8.encode('$username:$key'))}',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 60));
    } on SocketException {
      throw KaggleError('No internet connection.');
    } catch (e) {
      throw KaggleError('Could not reach Kaggle ($e).');
    }
    Map<String, dynamic> d = {};
    try {
      final decoded = jsonDecode(utf8.decode(r.bodyBytes));
      if (decoded is Map) d = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    final code = d['code'];
    if (r.statusCode == 401 || r.statusCode == 403) {
      throw KaggleError('Kaggle refused the account (username or API key wrong, '
          'or the key was replaced). Check gear icon → Kaggle account.');
    }
    if (r.statusCode >= 400 || (code is int && code >= 400)) {
      final msg = (d['message'] ?? r.body).toString();
      throw KaggleError('Kaggle error ${r.statusCode} ($method): '
          '${msg.length > 300 ? msg.substring(0, 300) : msg}');
    }
    return d;
  }

  /// Cheap call that only succeeds with a valid username + key.
  Future<void> checkAccount() async {
    await _listKernels(pageSize: 1);
  }

  /// The same request the official kaggle CLI sends for `kernels list
  /// --mine` (it fills in every filter; leaving them out made Kaggle answer
  /// with error 499).
  Future<Map<String, dynamic>> _listKernels({String search = '', int pageSize = 20}) => _call('ListKernels', {
        'group': 'PROFILE',
        'user': username,
        'language': 'all',
        'kernelType': 'all',
        'outputType': 'all',
        'sortBy': 'DATE_RUN',
        'dataset': '',
        'competition': '',
        'parentKernel': '',
        'search': search,
        'pageSize': pageSize,
      });

  /// The user's StoryForge render notebooks on Kaggle (for recovering
  /// films after the app was reinstalled). Newest first, as Kaggle lists.
  Future<List<({String ref, String title})>> listRenders() async {
    final d = await _listKernels(search: 'StoryForge Render', pageSize: 100);
    final out = <({String ref, String title})>[];
    for (final k in ((d['kernels'] as List?) ?? const []).cast<Map>()) {
      final title = (k['title'] ?? '').toString();
      var ref = (k['ref'] ?? '').toString().replaceFirst(RegExp(r'^/?(code/)?'), '');
      if (!ref.contains('/')) ref = '$username/${k['slug'] ?? ref}';
      if (title.startsWith('StoryForge Render')) out.add((ref: ref, title: title));
    }
    return out;
  }

  /// The job the app embedded in a render notebook: title, language,
  /// scenes, characters and the film's own id.
  Future<Map<String, dynamic>?> renderJob(String ref) async {
    final (user, slug) = _split(ref);
    final d = await _call('GetKernel', {'userName': user, 'kernelSlug': slug});
    final src = (((d['blob'] as Map?) ?? const {})['source'] ?? '').toString();
    final m = RegExp(r"EMBEDDED_JOB_B64 = '([A-Za-z0-9+/=\\]+)'").firstMatch(src);
    if (m == null) return null;
    final b64 = m.group(1)!.replaceAll('\\', '');
    return Map<String, dynamic>.from(jsonDecode(utf8.decode(base64Decode(b64))) as Map);
  }

  static String kernelSlugFor(String pid) => 'storyforge-render-${pid.substring(0, 8).toLowerCase()}';
  static String scriptSlugFor(String pid) => 'storyforge-script-${pid.substring(0, 8).toLowerCase()}';
  static String musicSlugFor(String pid) => 'storyforge-music-${pid.substring(0, 8).toLowerCase()}';
  static String lipSlugFor(String pid) => 'storyforge-lipsync-${pid.substring(0, 8).toLowerCase()}';
  static String voiceSlugFor(String pid) => 'storyforge-voices-${pid.substring(0, 8).toLowerCase()}';

  /// New AI voices (and lip sync to them) for a film whose video is already
  /// made: the film notebook with the video step off, reading the clips from
  /// the render notebook's output ([renderRef]).
  Future<String> startRevoice(String pid, String renderRef,
      {Map<String, dynamic>? tts, List<Map<String, dynamic>> lipsync = const []}) {
    return _push(
      asset: 'assets/storyforge_film.ipynb',
      slug: voiceSlugFor(pid),
      title: 'StoryForge Voices ${pid.substring(0, 8).toLowerCase()}',
      job: {
        'video': false,
        'title': 'voices',
        'scenes': <Map<String, dynamic>>[],
        'characters': <Map<String, dynamic>>[],
        if (tts != null) 'tts': tts,
        if (lipsync.isNotEmpty) 'lipsync': {'scenes': lipsync},
      },
      kernelSources: [renderRef],
    );
  }

  /// Pushes the lip-sync notebook. It reads the clips from the render
  /// notebook's output ([renderRef]); [scenes]: [{scene_number, voice_b64}].
  Future<String> startLipSync(String pid, String renderRef, List<Map<String, dynamic>> scenes) {
    return _push(
      asset: 'assets/storyforge_lipsync.ipynb',
      slug: lipSlugFor(pid),
      title: 'StoryForge Lipsync ${pid.substring(0, 8).toLowerCase()}',
      job: {'scenes': scenes},
      kernelSources: [renderRef],
    );
  }

  /// Pushes the music notebook (ACE-Step on Kaggle's GPU): one instrumental
  /// track per mood. [tracks]: [{mood, prompt, seconds}].
  Future<String> startMusic(String pid, List<Map<String, dynamic>> tracks) {
    return _push(
      asset: 'assets/storyforge_music.ipynb',
      slug: musicSlugFor(pid),
      title: 'StoryForge Music ${pid.substring(0, 8).toLowerCase()}',
      job: {'tracks': tracks},
    );
  }

  /// Downloads the output files whose name matches [pattern] to the paths
  /// [destFor] gives (null = skip). Returns the names downloaded.
  Future<List<String>> downloadOutputs(String ref, RegExp pattern, Future<File?> Function(String name) destFor,
      {void Function(String note)? onProgress}) async {
    final wanted = (await _outputs(ref))
        .where((f) => pattern.hasMatch((f['fileName'] ?? '').toString()))
        .toList();
    final done = <String>[];
    for (var i = 0; i < wanted.length; i++) {
      final name = wanted[i]['fileName'].toString();
      final dest = await destFor(name);
      if (dest == null) continue;
      onProgress?.call('Downloading ${i + 1}/${wanted.length}…');
      await _download(wanted[i]['url'].toString(), dest, name);
      done.add(name);
    }
    return done;
  }

  /// All output files of a run: [{fileName, url}].
  Future<List<Map>> outputFiles(String ref) => _outputs(ref);

  Future<void> downloadFile(String url, File dest, String name) => _download(url, dest, name);

  Future<void> _download(String url, File dest, String name) async {
    await dest.parent.create(recursive: true);
    final tmp = File('${dest.path}.part');
    final client = http.Client();
    try {
      final resp = await client.send(http.Request('GET', Uri.parse(url))).timeout(const Duration(minutes: 2));
      if (resp.statusCode != 200) {
        throw KaggleError('Download of $name failed (HTTP ${resp.statusCode}).');
      }
      await resp.stream.pipe(tmp.openWrite());
      final len = await tmp.length();
      if (resp.contentLength != null && resp.contentLength! > 0 && len != resp.contentLength) {
        await tmp.delete();
        throw KaggleError('Download of $name was cut off. Try again.');
      }
      await tmp.rename(dest.path);
    } finally {
      client.close();
    }
  }

  /// Pushes the render notebook (job embedded) and starts it on a free GPU.
  /// Returns "username/slug".
  /// [lipsync] (talking scenes' voices) and [musicTracks] go into the same
  /// Kaggle job (storyforge_film.ipynb), so the film waits in the queue once.
  Future<String> startRender(String pid, Map<String, dynamic> project,
      {List<Map<String, dynamic>> lipsync = const [],
      List<Map<String, dynamic>> musicTracks = const [],
      Map<String, dynamic>? tts}) async {
    final settings = await AppSettings.load();
    final job = {
      'video_model': settings.videoModel,
      'project_id': pid,
      'title': project['title'],
      'language': project['language'] ?? 'en',
      'models': {
        'primary': 'THUDM/CogVideoX-5b',
        'fallback': 'Wan-AI/Wan2.1-T2V-1.3B-Diffusers',
      },
      'scenes': project['scenes'],
      // Each character's model picture goes with the job (same look every scene).
      'characters': await CharPictures.withPictures(pid, (project['characters'] as List?) ?? const []),
      if (lipsync.isNotEmpty) 'lipsync': {'scenes': lipsync},
      if (musicTracks.isNotEmpty) 'music': {'tracks': musicTracks},
      if (tts != null) 'tts': tts,
    };
    return _push(
      asset: 'assets/storyforge_film.ipynb',
      slug: kernelSlugFor(pid),
      title: 'StoryForge Render ${pid.substring(0, 8).toLowerCase()}',
      job: job,
    );
  }

  /// Golden Seed voices: Kokoro on Kaggle's CPU (no GPU hours). [job]:
  /// {lines: [{id, text, voice, speed, lang}]}. Returns "username/slug".
  Future<String> startGoldenVoices(Map<String, dynamic> job) => _push(
        asset: 'assets/golden/golden_voices.ipynb',
        slug: 'golden-seed-voices',
        title: 'Golden Seed Voices',
        job: job,
        gpu: false,
      );

  /// Pushes the script-writer notebook (an open LLM on Kaggle's GPU).
  Future<String> startScriptWriter(String pid,
      {required String system, required String user, required String language}) {
    return _push(
      asset: 'assets/storyforge_script_writer.ipynb',
      slug: scriptSlugFor(pid),
      title: 'StoryForge Script ${pid.substring(0, 8).toLowerCase()}',
      job: {'system': system, 'user': user, 'language': language},
    );
  }

  Future<String> _push({
    required String asset,
    required String slug,
    required String title,
    required Map<String, dynamic> job,
    List<String> kernelSources = const [],
    bool gpu = true,
  }) async {
    final jobB64 = base64Encode(utf8.encode(jsonEncode(job)));
    final nb = Map<String, dynamic>.from(jsonDecode(await rootBundle.loadString(asset)) as Map);
    const placeholder = "EMBEDDED_JOB_B64 = ''";
    var embedded = false;
    for (final cell in (nb['cells'] as List).cast<Map>()) {
      final src = cell['source'];
      var text = src is List ? src.join() : src.toString();
      if (text.contains(placeholder)) {
        text = text.replaceFirst(placeholder, "EMBEDDED_JOB_B64 = '$jobB64'");
        embedded = true;
      }
      // Same clean-up the kaggle CLI does before pushing: one source string,
      // no stored outputs.
      cell['source'] = text;
      if (cell['cell_type'] == 'code') cell['outputs'] = [];
    }
    if (!embedded) throw KaggleError('Notebook is missing its job placeholder.');

    final ref = '$username/$slug';
    final d = await _call('SaveKernel', {
      'slug': ref,
      'newTitle': title,
      'text': jsonEncode(nb),
      'language': 'python',
      'kernelType': 'notebook',
      'isPrivate': true,
      'enableGpu': gpu,
      'enableInternet': true,
      'datasetDataSources': <String>[],
      'competitionDataSources': <String>[],
      // Another notebook's output, mounted under /kaggle/input.
      'kernelDataSources': kernelSources,
      'modelDataSources': <String>[],
      'categoryIds': <String>[],
    });
    final err = (d['error'] ?? '').toString();
    if (err.isNotEmpty) throw KaggleError('Kaggle did not accept the notebook: $err');
    // The slug is fixed by the title above, so this is the notebook's ref.
    return ref;
  }

  /// Output files of a finished notebook run.
  Future<List<Map>> _outputs(String ref) async {
    final (user, slug) = _split(ref);
    final files = <Map>[];
    String? token;
    for (var page = 0; page < 20; page++) {
      final d = await _call('ListKernelSessionOutput', {
        'userName': user,
        'kernelSlug': slug,
        'pageSize': 100,
        if (token != null) 'pageToken': token,
      });
      files.addAll(((d['files'] as List?) ?? const []).cast<Map>());
      token = (d['nextPageToken'] ?? '').toString();
      if (token.isEmpty) break;
    }
    return files;
  }

  /// Downloads one small output file (e.g. script.json) as text.
  Future<String?> fetchText(String ref, String fileName) async {
    for (final f in await _outputs(ref)) {
      final name = (f['fileName'] ?? '').toString();
      if (name == fileName || name.endsWith('/$fileName')) {
        final r = await http.get(Uri.parse(f['url'].toString())).timeout(const Duration(minutes: 1));
        if (r.statusCode != 200) throw KaggleError('Download of $fileName failed (HTTP ${r.statusCode}).');
        return utf8.decode(r.bodyBytes);
      }
    }
    return null;
  }

  static (String, String) _split(String ref) {
    final parts = ref.split('/');
    if (parts.length < 2) throw KaggleError('Bad notebook reference: $ref');
    return (parts[parts.length - 2], parts.last);
  }

  Future<KaggleStatus> status(String ref) async {
    final (user, slug) = _split(ref);
    final d = await _call('GetKernelSessionStatus', {'userName': user, 'kernelSlug': slug});
    final raw = (d['status'] ?? '').toString().toLowerCase();
    // Enum names, possibly prefixed (KERNEL_WORKER_STATUS_COMPLETE).
    final String state;
    if (raw.contains('cancel')) {
      state = 'cancelled';
    } else if (raw.contains('error')) {
      state = 'error';
    } else if (raw.contains('complete')) {
      state = 'complete';
    } else if (raw.contains('running')) {
      state = 'running';
    } else if (raw.contains('queued') || raw.contains('new_script') || raw.isEmpty) {
      // An empty status is the enum default, QUEUED.
      state = 'queued';
    } else {
      state = 'unknown';
    }
    var why = (d['failureMessage'] ?? '').toString().trim();
    if (state == 'error') {
      // Kaggle's own message is usually empty: show the end of the run's log.
      try {
        final tail = await errorFromLog(ref);
        if (tail != null) why = why.isEmpty ? tail : '$why\n$tail';
      } catch (_) {}
    }
    return KaggleStatus(state, why.isEmpty ? null : why);
  }

  /// The last error lines of a finished run's log (Traceback / Error).
  Future<String?> errorFromLog(String ref) async {
    final (user, slug) = _split(ref);
    final d = await _call('ListKernelSessionOutput', {'userName': user, 'kernelSlug': slug, 'pageSize': 1});
    final raw = (d['log'] ?? '').toString();
    if (raw.isEmpty) return null;
    final text = StringBuffer();
    try {
      final entries = jsonDecode(raw.trim().startsWith('[') ? raw : '[$raw]') as List;
      for (final e in entries) {
        if (e is Map) text.write(e['data'] ?? '');
      }
    } catch (_) {
      text.write(raw);
    }
    final lines = text.toString().split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.isEmpty) return null;
    var i = lines.lastIndexWhere((l) => l.contains('Traceback') || l.contains('Error') || l.contains('error:'));
    if (i < 0) i = lines.length - 6;
    final start = (i - 2).clamp(0, lines.length);
    final end = (i + 8).clamp(0, lines.length);
    final out = lines.sublist(start, end).join('\n');
    return 'Kaggle log: ${out.length > 900 ? out.substring(out.length - 900) : out}';
  }

  /// Downloads every scene_NNN.mp4 the notebook produced into the project.
  /// Returns the scene numbers imported.
  Future<List<int>> fetchClips(String ref, String pid,
      {void Function(String note)? onProgress}) async {
    final files = await _outputs(ref);
    final re = RegExp(r'(?:^|/)scene_(\d+)\.mp4$');
    final imported = <int>[];
    // Not the lip-synced copies (lipsync/scene_NNN.mp4) of the same job.
    final wanted = files.where((f) {
      final name = (f['fileName'] ?? '').toString();
      return re.hasMatch(name) && !name.contains('lipsync/');
    }).toList();
    for (var i = 0; i < wanted.length; i++) {
      final f = wanted[i];
      final name = f['fileName'].toString();
      final n = int.parse(re.firstMatch(name)!.group(1)!);
      onProgress?.call('Downloading clip ${i + 1}/${wanted.length}…');
      final dest = await ProjectStore.clipFile(pid, n);
      await _download(f['url'].toString(), dest, name);
      imported.add(n);
    }
    return imported;
  }
}
