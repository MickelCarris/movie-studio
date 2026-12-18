// Final film assembly with FFmpeg built into the app (no Termux). Same steps
// as the old backend's media.py, plus one improvement:
//   per scene: clip (looped to fit the voice) scaled/padded to 1280x720,
//              voice added, subtitle burned in (drawn by Flutter, which shapes
//              Tamil correctly; libass/drawtext as fallback);
//   a scene whose clip has not come back from Kaggle (yet) gets a plain
//              coloured card in its mood instead of blocking the whole film;
//   join all scenes, then mix background music under the voice.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path_provider/path_provider.dart';

import 'project_store.dart';
import 'translate.dart' show detectLang;

class FilmError implements Exception {
  final String message;
  FilmError(this.message);
  @override
  String toString() => message;
}

const _moodColour = {
  'calm': '0x1E3A5F', 'happy': '0x8A5A00', 'sad': '0x2B2D42',
  'action': '0x7A1F1F', 'suspense': '0x151515', 'surprise': '0x4B2A6B',
};

const _scriptFontWord = {
  'ta': 'Tamil', 'hi': 'Devanagari', 'ml': 'Malayalam', 'te': 'Telugu', 'kn': 'Kannada',
};

Future<double?> mediaDuration(String path) async {
  try {
    final s = await FFprobeKit.getMediaInformation(path);
    final d = s.getMediaInformation()?.getDuration();
    return d == null ? null : double.tryParse(d);
  } catch (_) {
    return null;
  }
}

String _tail(String s, [int n = 1500]) => s.length > n ? '…${s.substring(s.length - n)}' : s;

Future<void> _ffmpeg(List<String> args) async {
  final session = await FFmpegKit.executeWithArguments(args);
  final rc = await session.getReturnCode();
  if (!ReturnCode.isSuccess(rc)) {
    final logs = await session.getAllLogsAsString() ?? '';
    throw FilmError(_tail(logs));
  }
}

String _cleanText(String? t) =>
    (t ?? '').trim().replaceAll(RegExp('^["“”‘’\'`]+|["“”‘’\'`]+\$'), '').trim();

String _wrapLines(String text, {int width = 42, int maxLines = 3}) {
  final lines = <String>[];
  var cur = '';
  for (final w in text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
    if (cur.isNotEmpty && cur.length + 1 + w.length > width) {
      lines.add(cur);
      cur = w;
    } else {
      cur = cur.isEmpty ? w : '$cur $w';
    }
  }
  if (cur.isNotEmpty) lines.add(cur);
  return lines.take(maxLines).join('\n');
}

String _srtTime(double seconds) {
  final ms = (seconds * 1000).round();
  final h = ms ~/ 3600000, m = (ms % 3600000) ~/ 60000, s = (ms % 60000) ~/ 1000, r = ms % 1000;
  String p(int v, [int w = 2]) => v.toString().padLeft(w, '0');
  return '${p(h)}:${p(m)}:${p(s)},${p(r, 3)}';
}

/// A small folder with only the fonts this text needs (Android keeps them in
/// /system/fonts). Pointing libass at all of /system/fonts would load
/// hundreds of MB of fonts.
Future<(String dir, String family, String file)?> _fontsFor(String text) async {
  final lang = detectLang(text);
  final word = _scriptFontWord[lang];
  final sys = Directory('/system/fonts');
  if (!await sys.exists()) return null;
  final names = <String>[];
  await for (final e in sys.list()) {
    if (e is File) names.add(e.path.split('/').last);
  }
  String? pick(bool Function(String) ok) {
    final hits = names.where(ok).toList()..sort((a, b) => a.length.compareTo(b.length));
    return hits.isEmpty ? null : hits.first;
  }

  String? file;
  if (word != null) {
    file = pick((n) =>
            n.contains(word) && n.contains('Sans') && !n.contains('Bold') && !n.contains('UI')) ??
        pick((n) => n.contains(word) && !n.contains('Bold')) ??
        pick((n) => n.contains(word));
    if (file == null) return null;
  } else {
    file = pick((n) => n == 'Roboto-Regular.ttf') ??
        pick((n) => n.startsWith('Roboto') && !n.contains('Bold')) ??
        pick((n) => n.startsWith('NotoSans-'));
    if (file == null) return null;
  }
  final cache = await getTemporaryDirectory();
  final dir = Directory('${cache.path}/sf_fonts_${lang}');
  await dir.create(recursive: true);
  final dest = File('${dir.path}/$file');
  if (!await dest.exists()) await File('/system/fonts/$file').copy(dest.path);
  // Latin letters (e.g. an English name above a Tamil line) as fallback.
  final latin = pick((n) => n == 'Roboto-Regular.ttf');
  if (latin != null && latin != file && !await File('${dir.path}/$latin').exists()) {
    await File('/system/fonts/$latin').copy('${dir.path}/$latin');
  }
  // "NotoSansTamil-Regular.otf" -> "Noto Sans Tamil"
  final stem = file.split('-').first.split('.').first;
  final family = stem.replaceAllMapped(RegExp(r'(?<=[a-z])(?=[A-Z])'), (_) => ' ');
  return (dir.path, family, dest.path);
}

String _speakerPrefix(Map scene) {
  final who = (scene['character'] ?? '').toString().trim();
  return who.isEmpty ? '' : '$who: ';
}

String _videoCodec = 'libx264';

List<String> _videoCodecArgs() => _videoCodec == 'libx264'
    ? ['-c:v', 'libx264', '-preset', 'superfast', '-crf', '22']
    : ['-c:v', 'mpeg4', '-q:v', '4'];

/// The subtitle (speaker's name in yellow, then the line) drawn by Flutter's
/// own text engine into a transparent PNG the size of the video. FFmpeg's
/// libass/drawtext in this build don't shape Tamil (vowel signs land in the
/// wrong place); Flutter shapes every script the phone can show.
Future<File?> _subtitlePng(String speaker, String text, int w, int h, File out) async {
  try {
    final size = h / 22;
    final painter = TextPainter(
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      text: TextSpan(children: [
        if (speaker.isNotEmpty)
          TextSpan(
              text: '$speaker\n',
              style: TextStyle(
                  color: const Color(0xFFFFD54F),
                  fontSize: size * 0.9,
                  fontWeight: FontWeight.w700,
                  height: 1.3)),
        TextSpan(
            text: text,
            style: TextStyle(color: const Color(0xFFFFFFFF), fontSize: size, height: 1.35)),
      ]),
    )..layout(maxWidth: w * 0.86);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const pad = 14.0;
    final left = (w - painter.width) / 2;
    final top = h - painter.height - h * 0.05;
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(left - pad, top - pad * 0.6, painter.width + pad * 2,
                painter.height + pad * 1.2),
            const Radius.circular(10)),
        Paint()..color = const Color(0x99000000));
    painter.paint(canvas, Offset(left, top));
    final image = await recorder.endRecording().toImage(w, h);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (png == null) return null;
    await out.writeAsBytes(png.buffer.asUint8List());
    return out;
  } catch (_) {
    return null; // FFmpeg's own subtitles are the fallback
  }
}

Future<void> _processShot({
  required File? clip,
  required File? voice,
  required Map scene,
  required File out,
  required int w,
  required int h,
}) async {
  var duration = ((scene['duration_seconds'] ?? 5) as num).toDouble();
  if (voice != null) {
    final vd = await mediaDuration(voice.path);
    // The shot lasts the line plus a short breath (not the planned length).
    if (vd != null) duration = vd + 0.45 < 2.2 ? 2.2 : vd + 0.45;
  }

  final base = 'scale=$w:$h:force_original_aspect_ratio=decrease,'
      'pad=$w:$h:(ow-iw)/2:(oh-ih)/2,fps=24,format=yuv420p';

  final text = _cleanText(scene['narration']?.toString());
  // Who is speaking: shown as a name label above the line, so viewers never
  // have to remember who is who (AI video can't write a readable badge).
  final speaker = (scene['character'] ?? '').toString().trim();
  String? subsVf;
  String? drawVf;
  File? overlay;
  if (text.isNotEmpty) {
    overlay = await _subtitlePng(speaker, text, w, h, File('${out.path}.png'));
    final fonts = await _fontsFor('$speaker $text');
    final srt = File('${out.path}.srt');
    final label = speaker.isEmpty ? '' : '<font color="#FFD54F">$speaker</font>\n';
    await srt.writeAsString(
        '1\n${_srtTime(0)} --> ${_srtTime(duration)}\n$label${_wrapLines(text)}\n');
    final txt = File('${out.path}.txt');
    await txt.writeAsString(_wrapLines(speaker.isEmpty ? text : '$speaker: $text'));
    if (fonts != null) {
      final (dir, family, file) = fonts;
      subsVf = "subtitles=filename='${srt.path}':fontsdir='$dir'"
          ":force_style='FontName=$family,FontSize=16,PrimaryColour=&H00FFFFFF,"
          "BackColour=&H99000000,OutlineColour=&H99000000,BorderStyle=3,Outline=3,Shadow=0,MarginV=18'";
      drawVf = "drawtext=fontfile='$file':textfile='${txt.path}'"
          ':fontcolor=white:fontsize=${(h / 24).round()}:line_spacing=6'
          ':box=1:boxcolor=black@0.6:boxborderw=10:x=(w-text_w)/2:y=h-text_h-40';
    } else {
      subsVf = "subtitles=filename='${srt.path}':force_style='FontSize=16,BorderStyle=3,Outline=3'";
    }
  }

  List<String> build(String vf, {File? png}) {
    final args = <String>['-y'];
    if (clip != null) {
      args.addAll(['-stream_loop', '-1', '-i', clip.path]);
    } else {
      final c = _moodColour[scene['mood']] ?? '0x1E3A5F';
      args.addAll(['-f', 'lavfi', '-i', 'color=c=$c:s=${w}x$h:r=24']);
    }
    if (voice != null) {
      args.addAll(['-i', voice.path]);
    } else {
      args.addAll(['-f', 'lavfi', '-i', 'anullsrc=r=44100:cl=stereo']);
    }
    if (png != null) {
      args.addAll(['-i', png.path, '-filter_complex',
          '[0:v]$vf[b];[b][2:v]overlay=0:0,format=yuv420p[v];[1:a]apad[a]',
          '-map', '[v]', '-map', '[a]', '-t', duration.toStringAsFixed(2)]);
    } else {
      // apad: the sound runs the whole shot (silence after the line), so the
      // joined film has no holes where the music would drop out.
      args.addAll(['-map', '0:v', '-map', '1:a', '-vf', vf, '-af', 'apad', '-t', duration.toStringAsFixed(2)]);
    }
    args.addAll(_videoCodecArgs());
    args.addAll(['-c:a', 'aac', '-ar', '44100', '-ac', '2', out.path]);
    return args;
  }

  Future<void> tryRun(String vf, {File? png}) async {
    try {
      await _ffmpeg(build(vf, png: png));
    } on FilmError catch (e) {
      if (_videoCodec == 'libx264' && e.message.toLowerCase().contains('libx264')) {
        _videoCodec = 'mpeg4'; // this FFmpeg build has no x264: use mpeg4
        await _ffmpeg(build(vf, png: png));
      } else {
        rethrow;
      }
    }
  }

  // Subtitles if at all possible, but never lose the scene over them.
  if (overlay != null) {
    try {
      await tryRun(base, png: overlay);
      return;
    } on FilmError {
      // fall back to FFmpeg's own subtitles below
    }
  }
  for (final vf in [
    if (subsVf != null) '$base,$subsVf',
    if (drawVf != null) '$base,$drawVf',
  ]) {
    try {
      await tryRun(vf);
      return;
    } on FilmError {
      // try the next way
    }
  }
  await tryRun(base);
}

/// One music track as long as the film: consecutive scenes with the same
/// mood share a stretch of that mood's track (looped if short), with short
/// fades where the mood changes. A mood Kaggle couldn't make stays silent.
Future<File> _moodMusicTrack(Directory folder, List<Map> scenes, List<File> shots,
    Map<String, dynamic> trackByMood) async {
  final segs = <(String mood, double seconds)>[];
  for (var i = 0; i < scenes.length; i++) {
    final mood = (scenes[i]['mood'] ?? 'calm').toString();
    final d = await mediaDuration(shots[i].path) ??
        ((scenes[i]['duration_seconds'] ?? 5) as num).toDouble();
    if (segs.isNotEmpty && segs.last.$1 == mood) {
      segs[segs.length - 1] = (mood, segs.last.$2 + d);
    } else {
      segs.add((mood, d));
    }
  }
  final parts = <File>[];
  final offset = <String, double>{}; // continue a mood's track where it stopped
  for (var i = 0; i < segs.length; i++) {
    final (mood, secs) = segs[i];
    final part = File('${folder.path}/assets/music_part_$i.wav');
    final rel = trackByMood[mood]?.toString();
    final src = rel == null ? null : File('${folder.path}/$rel');
    final fade = secs > 3 ? 0.8 : secs / 4;
    final common = ['-t', secs.toStringAsFixed(2), '-ar', '44100', '-ac', '2', '-c:a', 'pcm_s16le', part.path];
    if (src != null && await src.exists()) {
      final start = offset[mood] ?? 0;
      offset[mood] = start + secs;
      final len = await mediaDuration(src.path) ?? 60;
      await _ffmpeg([
        '-y', '-stream_loop', '-1', '-ss', (start % len).toStringAsFixed(2), '-i', src.path,
        '-af', 'afade=t=in:d=${fade.toStringAsFixed(2)},'
            'afade=t=out:st=${(secs - fade).toStringAsFixed(2)}:d=${fade.toStringAsFixed(2)}',
        ...common,
      ]);
    } else {
      await _ffmpeg(['-y', '-f', 'lavfi', '-i', 'anullsrc=r=44100:cl=stereo', ...common]);
    }
    parts.add(part);
  }
  final list = File('${folder.path}/assets/music_parts.txt');
  await list.writeAsString(parts.map((p) => "file '${p.path}'\n").join());
  final full = File('${folder.path}/assets/music_full.wav');
  await _ffmpeg(['-y', '-f', 'concat', '-safe', '0', '-i', list.path, '-c', 'copy', full.path]);
  for (final p in parts) {
    await p.delete();
  }
  await list.delete();
  return full;
}

/// Builds final_video.mp4. [onProgress] gets a short status line.
/// Bump when the way a shot is made changes (old cached shots are then remade).
const _shotVersion = 2;

Future<File> assembleFilm(String pid, {void Function(String note)? onProgress}) async {
  final data = await ProjectStore.load(pid);
  final folder = await ProjectStore.folder(pid);
  final scenes = ((data['scenes'] as List?) ?? const []).cast<Map>();
  if (scenes.isEmpty) throw FilmError('Plan the scenes first.');
  const w = 1280, h = 720;

  // Faster: a shot whose clip, voice and line are unchanged since the last
  // assembly is reused as it is, and two shots are made at the same time.
  final shots = List<File?>.filled(scenes.length, null);
  var made = 0;
  Future<void> one(int i) async {
    final s = scenes[i];
    final n = s['scene_number'] as int;
    final clip = await ProjectStore.clipFile(pid, n);
    final voice = await ProjectStore.voiceFile(pid, n);
    final out = File('${folder.path}/clips/proc_scene_${n.toString().padLeft(3, '0')}.mp4');
    final keyFile = File('${out.path}.key');
    Future<String> stamp(File f) async =>
        await f.exists() ? '${(await f.stat()).modified.millisecondsSinceEpoch}:${await f.length()}' : '-';
    final key = [await stamp(clip), await stamp(voice), s['narration'], s['character'],
        s['duration_seconds'], s['mood'], _shotVersion].join('|');
    final reuse = await out.exists() && await keyFile.exists() && await keyFile.readAsString() == key;
    if (!reuse) {
      if (await keyFile.exists()) await keyFile.delete();
      await _processShot(
        clip: await clip.exists() ? clip : null,
        voice: await voice.exists() ? voice : null,
        scene: s,
        out: out,
        w: w,
        h: h,
      );
      await keyFile.writeAsString(key);
    }
    shots[i] = out;
    made++;
    onProgress?.call('Putting scenes together: $made/${scenes.length}…');
  }
  for (var i = 0; i < scenes.length; i += 2) {
    await Future.wait([one(i), if (i + 1 < scenes.length) one(i + 1)]);
  }

  onProgress?.call('Joining scenes…');
  final concat = File('${folder.path}/concat.txt');
  await concat.writeAsString(shots.map((p) => "file '${p!.path}'\n").join());
  final silent = File('${folder.path}/joined.mp4');
  await _ffmpeg(['-y', '-f', 'concat', '-safe', '0', '-i', concat.path,
      '-c', 'copy', '-movflags', '+faststart', silent.path]);

  final out = await ProjectStore.finalFile(pid);
  // Background music: AI music by mood (each scene gets its mood's track),
  // or the user's own track, or none -- as chosen in step 4.
  final mode = (data['music_mode'] ??
          (data['music_path'] != null ? 'file' : 'none'))
      .toString();
  File? music;
  if (mode == 'ai' && data['ai_music'] is Map && (data['ai_music'] as Map).isNotEmpty) {
    onProgress?.call('Placing the AI music under each scene…');
    music = await _moodMusicTrack(folder, scenes, shots.cast<File>(), Map<String, dynamic>.from(data['ai_music'] as Map));
  } else if (mode == 'file' && data['music_path'] != null) {
    final f = File('${folder.path}/${data['music_path']}');
    if (await f.exists()) music = f;
  }
  if (music != null) {
    onProgress?.call('Adding background music…');
    // Music volume from step 4 (0..1 on the slider; 0.5 = default). The music
    // dips under the voices by itself (ducking) and comes up in the pauses.
    final level = ((data['music_volume'] as num?) ?? 0.5).toDouble().clamp(0.0, 1.0);
    final vol = (0.08 + level * 0.72).toStringAsFixed(2);
    List<String> mix(String graph) => [
          '-y', '-i', silent.path, '-stream_loop', '-1', '-i', music!.path,
          '-filter_complex', graph,
          '-map', '0:v', '-map', '[a]', '-c:v', 'copy', '-c:a', 'aac', '-shortest',
          '-movflags', '+faststart', out.path,
        ];
    try {
      await _ffmpeg(mix('[0:a]asplit=2[va][sc];[1:a]volume=$vol[mu];'
          '[mu][sc]sidechaincompress=threshold=0.03:ratio=6:attack=20:release=400[md];'
          '[va][md]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.95[a]'));
    } on FilmError {
      // No ducking filter in this FFmpeg build: plain quieter music.
      final plain = (0.06 + level * 0.3).toStringAsFixed(2);
      await _ffmpeg(mix('[0:a]volume=1.0[va];[1:a]volume=$plain[mu];'
          '[va][mu]amix=inputs=2:duration=first:normalize=0[a]'));
    }
    await silent.delete();
  } else {
    if (await out.exists()) await out.delete();
    await silent.rename(out.path);
  }

  // Subtitles file for YouTube, timed from the shots actually made.
  final buf = StringBuffer();
  var t = 0.0;
  for (var i = 0; i < scenes.length; i++) {
    final d = await mediaDuration(shots[i]!.path) ??
        ((scenes[i]['duration_seconds'] ?? 5) as num).toDouble();
    buf.write('${i + 1}\n${_srtTime(t)} --> ${_srtTime(t + d)}\n'
        '${_speakerPrefix(scenes[i])}${_wrapLines(_cleanText(scenes[i]['narration']?.toString()), maxLines: 99)}\n\n');
    t += d;
  }
  await File('${folder.path}/subtitles/subtitles.srt').writeAsString(buf.toString());

  for (final s in shots) {
    for (final extra in ['.srt', '.txt']) {
      final f = File('${s!.path}$extra');
      if (await f.exists()) await f.delete();
    }
  }
  return out;
}
