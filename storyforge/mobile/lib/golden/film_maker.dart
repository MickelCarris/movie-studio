// Makes the finished film on the phone: draws every frame, mixes the sound,
// and joins them with FFmpeg. No Kaggle, no GPU hours, no internet.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'art.dart' show focusMarks;
import 'audio.dart';
import 'bgs.dart';
import 'cast.dart';
import 'encoder.dart';
import 'drama.dart';
import 'episode.dart';
import 'scenes.dart';

const subtitleFont = 'GoldenSub';

class FilmProgress {
  final String stage;
  final double fraction; // 0..1 of the whole job
  final String? detail;
  const FilmProgress(this.stage, this.fraction, [this.detail]);
}

class FilmCancelled implements Exception {
  @override
  String toString() => 'Stopped.';
}

List<String> wrapWords(String txt, [int n = 44]) {
  final lines = <String>[''];
  for (final w in txt.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
    if (lines.last.length + w.length + 1 > n && lines.last.isNotEmpty) {
      lines.add(w);
    } else {
      lines[lines.length - 1] = '${lines.last} $w'.trim();
    }
  }
  return lines;
}

void drawSubtitle(ui.Canvas cv, String txt) {
  final lines = wrapWords(txt);
  for (var i = 0; i < lines.length; i++) {
    ui.Paragraph para(ui.Paint fg) {
      final b = ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: ui.TextAlign.center, maxLines: 1))
        ..pushStyle(ui.TextStyle(
            fontFamily: subtitleFont,
            fontFamilyFallback: const ['GoldenSubTa'],
            fontSize: 34,
            fontWeight: ui.FontWeight.bold,
            foreground: fg))
        ..addText(lines[i]);
      return b.build()..layout(const ui.ParagraphConstraints(width: 1280));
    }

    final stroke = para(ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeJoin = ui.StrokeJoin.round
      ..color = const ui.Color.fromARGB(217, 0, 0, 0));
    final fill = para(ui.Paint()..color = const ui.Color(0xFFFFFFFF));
    final baseline = 720 - 40 - (lines.length - 1 - i) * 44.0;
    final top = baseline - fill.alphabeticBaseline;
    cv.drawParagraph(stroke, ui.Offset(0, top));
    cv.drawParagraph(fill, ui.Offset(0, top));
  }
}

const _sepia = <double>[
  0.36, 0.62, 0.15, 0, 18, //
  0.30, 0.55, 0.13, 0, 10,
  0.22, 0.42, 0.10, 0, 0,
  0, 0, 0, 1, 0,
];

/// Draws the scene at [t] as a 1280×720 picture (with the flashback look and
/// the short dip between shots), without subtitles.
ui.Picture _scenePicture(Timeline tl, double t, PlaceImages pl, CastBook? cast) {
  final rec = ui.PictureRecorder();
  final cv = ui.Canvas(rec, const ui.Rect.fromLTWH(0, 0, 1280, 720));
  final s = t < tl.total ? tl.at(t) : tl.shots.last;
  final lt = t - s.t0;
  final old = s.flag('old');
  if (old) {
    // Flashback: faded old-photo colours.
    cv.saveLayer(const ui.Rect.fromLTWH(0, 0, 1280, 720), ui.Paint()..colorFilter = const ui.ColorFilter.matrix(_sepia));
  }
  final look = s.ex['drama'] as String?;
  if (look == null) {
    paintScene(cv, s, lt, pl, cast);
  } else {
    // drawn first as usual; then lit again, now that we know where the faces are
    final inner = ui.PictureRecorder();
    final quiet = look == 'mind' && s.env != null ? Planned(s.shot, s.t0, s.d, s.lead, List<double>.filled(s.env!.length, 0)) : s;
    paintScene(ui.Canvas(inner, const ui.Rect.fromLTWH(0, 0, 1280, 720)), quiet, lt, pl, cast);
    final pic = inner.endRecording();
    paintDrama(cv, pic, look, lt, s.d, [...focusMarks], light: (s.ex['light'] as num?)?.toDouble());
  }
  if (old) {
    cv.restore();
    cv.drawRect(
        const ui.Rect.fromLTWH(0, 0, 1280, 720),
        ui.Paint()
          ..shader = ui.Gradient.radial(const ui.Offset(640, 360), 760,
              const [ui.Color(0x00000000), ui.Color(0x99301808)], const [0.55, 1.0]));
  }
  if (lt < 0.12 && !identical(s, tl.shots.first)) {
    final k = 0.55 + 0.45 * lt / 0.12;
    cv.drawRect(const ui.Rect.fromLTWH(0, 0, 1280, 720),
        ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, (1 - k).clamp(0.0, 1.0)));
  }
  return rec.endRecording();
}

String? _subtitleAt(Timeline tl, double t) {
  final s = t < tl.total ? tl.at(t) : tl.shots.last;
  final lt = t - s.t0;
  final env = s.env;
  if (!s.shot.talks || env == null) return null;
  final vd = env.length / fps;
  return (s.lead - 0.05 <= lt && lt <= s.lead + vd + 0.25) ? s.shot.line : null;
}

Future<Uint8List> _bytes(ui.Picture pic, int w, int h) async {
  final img = await pic.toImage(w, h);
  final bd = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  img.dispose();
  pic.dispose();
  if (bd == null) throw StateError('Could not read the drawn frame');
  return bd.buffer.asUint8List(bd.offsetInBytes, bd.lengthInBytes);
}

/// Draws frame [t] (seconds into the film) as RGBA bytes: 1280×720, or
/// 1080×1920 for a vertical Short when [short] is given.
Future<Uint8List> renderFrame(Timeline tl, double t, PlaceImages pl,
    {bool subtitles = true, CastBook? cast, ShortFrame? short, bool fullHd = false}) async {
  focusMarks.clear();
  await pl.reel.ready((t < tl.total ? tl.at(t) : tl.shots.last).shot);
  final scene = _scenePicture(tl, t, pl, cast);
  final sub = subtitles ? _subtitleAt(tl, t) : null;
  if (short != null) {
    final s = t < tl.total ? tl.at(t) : tl.shots.last;
    final pic = short.compose(scene, s, t - s.t0, sub);
    scene.dispose();
    return _bytes(pic, 1080, 1920);
  }
  final rec = ui.PictureRecorder();
  final cv = ui.Canvas(rec);
  if (fullHd) cv.scale(1.5);
  cv.clipRect(const ui.Rect.fromLTWH(0, 0, 1280, 720));
  cv.drawPicture(scene);
  scene.dispose();
  if (sub != null) drawSubtitle(cv, sub);
  return fullHd ? _bytes(rec.endRecording(), 1920, 1080) : _bytes(rec.endRecording(), 1280, 720);
}

/// Shot kinds that show two things far apart: a Short shows the whole
/// picture instead of following one head.
const _wideKinds = {'sandals_cu', 'trunk_open', 'mat_empty', 'two_shot', 'village_night', 'lights_rise', 'square_leaves'};

/// Turns 1280×720 scene pictures into a 1080×1920 vertical Short: the camera
/// follows the characters' heads; when they are too far apart for a tall
/// frame, the whole picture is shown with a blurred copy behind it.
class ShortFrame {
  final String title;
  ShortFrame(this.title);
  final Map<String, bool> _wide = {};
  double? _cx;
  String? _lastShot;

  static const _cropW = 405.0; // 720 × 9/16

  (double, double)? _span() {
    if (focusMarks.isEmpty) return null;
    var lo = 1e9, hi = -1e9;
    for (final (x, _, r) in focusMarks) {
      lo = math.min(lo, x - r * 1.1);
      hi = math.max(hi, x + r * 1.1);
    }
    return (lo, hi);
  }

  ui.Picture compose(ui.Picture scene, Planned s, double lt, String? sub) {
    final span = _span();
    final id = s.shot.id;
    final wide = _wide.putIfAbsent(
        id, () => (s.ex['pic'] == null && _wideKinds.contains(s.kind)) || (span != null && span.$2 - span.$1 > _cropW * 0.95));
    final rec = ui.PictureRecorder();
    final cv = ui.Canvas(rec, const ui.Rect.fromLTWH(0, 0, 1080, 1920));
    const sc = 1920 / 720;
    if (!wide) {
      var target = span == null ? 640.0 : (span.$1 + span.$2) / 2;
      target = target.clamp(_cropW / 2, 1280 - _cropW / 2);
      // follow smoothly inside a shot, cut straight to the new aim on a new shot
      _cx = (_lastShot == id && _cx != null) ? _cx! + (target - _cx!) * 0.25 : target;
      cv.save();
      cv.translate(540 - _cx! * sc, 0);
      cv.scale(sc);
      cv.drawPicture(scene);
      cv.restore();
    } else {
      cv.save();
      cv.translate(540 - 640 * sc, 0);
      cv.scale(sc);
      cv.saveLayer(const ui.Rect.fromLTWH(0, 0, 1280, 720),
          ui.Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 9, sigmaY: 9, tileMode: ui.TileMode.clamp));
      cv.drawPicture(scene);
      cv.restore();
      cv.restore();
      cv.drawRect(const ui.Rect.fromLTWH(0, 0, 1080, 1920), ui.Paint()..color = const ui.Color(0x73000000));
      const f = 1080 / 1280, top = (1920 - 720 * f) / 2;
      cv.save();
      cv.translate(0, top);
      cv.scale(f);
      cv.clipRect(const ui.Rect.fromLTWH(0, 0, 1280, 720));
      cv.drawPicture(scene);
      cv.restore();
    }
    _lastShot = id;
    // the title at the top, and big subtitles in the lower third
    if (title.isNotEmpty) _text(cv, title.toUpperCase(), 250, 74, const ui.Color(0xFFFFD60A), 18, maxChars: 18);
    if (sub != null) _text(cv, sub, 1470, 58, const ui.Color(0xFFFFFFFF), 12, maxChars: 26, fromBottom: true);
    return rec.endRecording();
  }

  static void _text(ui.Canvas cv, String txt, double y, double size, ui.Color col, double stroke,
      {int maxChars = 26, bool fromBottom = false}) {
    final lines = wrapWords(txt, maxChars);
    final gap = size * 1.25;
    for (var i = 0; i < lines.length; i++) {
      ui.Paragraph para(ui.Paint fg) {
        final b = ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: ui.TextAlign.center, maxLines: 1))
          ..pushStyle(ui.TextStyle(
              fontFamily: subtitleFont,
              fontFamilyFallback: const ['GoldenSubTa'],
              fontSize: size,
              fontWeight: ui.FontWeight.bold,
              foreground: fg))
          ..addText(lines[i]);
        return b.build()..layout(const ui.ParagraphConstraints(width: 1080));
      }

      final st = para(ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeJoin = ui.StrokeJoin.round
        ..color = const ui.Color(0xE6000000));
      final fill = para(ui.Paint()..color = col);
      final baseline = fromBottom ? y - (lines.length - 1 - i) * gap : y + i * gap;
      final topY = baseline - fill.alphabeticBaseline;
      cv.drawParagraph(st, ui.Offset(0, topY));
      cv.drawParagraph(fill, ui.Offset(0, topY));
    }
  }
}

Future<PlaceImages> loadPlaces(Places places, Iterable<Shot> shots) async {
  final need = <(String, bool)>{for (final s in shots) ...placesFor(s)};
  final m = <String, ui.Image>{};
  for (final (name, blur) in need) {
    m['$name|$blur'] = await places.get(name, blur: blur);
  }
  return PlaceImages(m);
}

Map<String, double>? _parseLoudnorm(String log) {
  final i = log.lastIndexOf('{');
  final j = log.lastIndexOf('}');
  if (i < 0 || j < i) return null;
  try {
    final m = jsonDecode(log.substring(i, j + 1)) as Map<String, dynamic>;
    double? g(String k) => double.tryParse('${m[k]}');
    final v = {
      'i': g('input_i'),
      'tp': g('input_tp'),
      'lra': g('input_lra'),
      'thresh': g('input_thresh'),
      'offset': g('target_offset'),
    };
    if (v.values.any((x) => x == null || x.isInfinite || x.isNaN)) return null;
    return v.map((k, x) => MapEntry(k, x!));
  } catch (_) {
    return null;
  }
}

class FilmMaker {
  final FfRunner ff;
  final Directory work;
  final int? threads;
  final Places places = Places();
  bool _cancel = false;
  VideoWriter? _writer;

  FilmMaker(this.ff, this.work, {this.threads});

  void cancel() {
    _cancel = true;
    _writer?.abort();
  }

  void _check() {
    if (_cancel) throw FilmCancelled();
  }

  /// Makes [ep] into [outPath]. [guard] is awaited every second of video
  /// (it waits while the phone is too hot or the battery is low).
  Future<File> make(Episode ep, Map<String, Wav> voices, String outPath,
      {void Function(FilmProgress)? onProgress,
      Future<void> Function()? guard,
      bool subtitles = true,
      bool vertical = false}) async {
    void say(String s, double f, [String? d]) => onProgress?.call(FilmProgress(s, f, d));
    final problems = ep.check();
    if (problems.isNotEmpty) throw StateError(problems.join('\n'));
    await work.create(recursive: true);
    say('Planning the shots', 0.0);
    await readLips(ep.shots, voices);
    final tl = planTimeline(ep.shots, voices);
    _check();

    say('Mixing voices and sound effects', 0.02);
    final mix = mixEpisode(ep, tl, voices);
    final mixPath = '${work.path}/mix.wav';
    await File(mixPath).writeAsBytes(wavBytes(mix, sr), flush: true);
    _check();

    say('Painting the places', 0.06);
    final pl = await loadPlaces(places, ep.shots);
    _check();

    final videoPath = '${work.path}/video_only.mp4';
    final total = (tl.total * fps).round();
    // pictures are rich in detail: their films are made in Full HD
    final fullHd = !vertical && ep.shots.any((s) => s.ex['pic'] is Map);
    final writer = vertical
        ? VideoWriter(ff, videoPath, w: 1080, h: 1920, threads: threads)
        : fullHd
            ? VideoWriter(ff, videoPath, w: 1920, h: 1080, threads: threads)
            : VideoWriter(ff, videoPath, threads: threads);
    final short = vertical ? ShortFrame(ep.title) : null;
    _writer = writer;
    await writer.start();
    final sw = Stopwatch()..start();
    try {
      Future<void>? pending;
      for (var fi = 0; fi < total; fi++) {
        _check();
        if (fi % fps == 0) {
          if (guard != null) await guard();
          _check();
          final done = fi / total;
          String? eta;
          if (fi > 0) {
            final left = sw.elapsedMilliseconds / fi * (total - fi) / 1000;
            eta = '${(left / 60).floor()} min ${(left % 60).round()} s left';
          }
          say('Drawing the film', 0.08 + 0.84 * done, 'Frame $fi of $total${eta == null ? '' : ' · $eta'}');
        }
        final bytes = await renderFrame(tl, fi / fps, pl, subtitles: subtitles, cast: ep.cast, short: short, fullHd: fullHd);
        if (pending != null) await pending;
        pending = writer.add(bytes);
      }
      if (pending != null) await pending;
      await writer.finish();
    } catch (e) {
      await writer.abort();
      if (_cancel) throw FilmCancelled();
      rethrow;
    } finally {
      _writer = null;
      pl.reel.dispose();
    }
    _check();

    say('Joining picture and sound', 0.93);
    final measure = await ff.run(['-hide_banner', '-nostats', '-v', 'info', '-i', mixPath,
      '-af', 'loudnorm=I=-16:TP=-1.5:LRA=11:print_format=json', '-f', 'null', '-']);
    final ln = measure.ok ? _parseLoudnorm(measure.log) : null;
    final af = ln == null
        ? 'loudnorm=I=-16:TP=-1.5:LRA=11'
        : 'loudnorm=I=-16:TP=-1.5:LRA=11:measured_I=${ln['i']}:measured_TP=${ln['tp']}'
            ':measured_LRA=${ln['lra']}:measured_thresh=${ln['thresh']}:offset=${ln['offset']}:linear=true';
    final tmpOut = '${work.path}/final_tmp.mp4';
    final r = await ff.run(['-y', '-v', 'error', '-i', videoPath, '-i', mixPath,
      '-map', '0:v:0', '-map', '1:a:0', '-c:v', 'copy', '-af', af,
      '-c:a', 'aac', '-b:a', '192k', '-ar', '48000', '-shortest', '-movflags', '+faststart', tmpOut]);
    if (!r.ok || !File(tmpOut).existsSync()) {
      throw EncodeError('Could not join picture and sound:\n${tailOf(r.log)}');
    }
    final out = File(outPath);
    await out.parent.create(recursive: true);
    if (out.existsSync()) await out.delete();
    final f = await File(tmpOut).rename(outPath).catchError((_) async {
      await File(tmpOut).copy(outPath);
      await File(tmpOut).delete();
      return File(outPath);
    });
    try {
      await File(videoPath).delete();
    } catch (_) {}
    say('Done', 1.0, 'Made in ${(sw.elapsed.inSeconds / 60).toStringAsFixed(1)} min');
    return f;
  }

  void dispose() => places.dispose();
}

/// Puts the channel [intro] before [film] and the [outro] after it, at 1920x1080,
/// 30 fps, stereo 48 kHz (whatever sizes and sounds the pieces have), so the
/// film is ready to upload. Writes [outPath].
Future<File> addIntroOutro(FfRunner ff, Directory work, String film, String outPath,
    {String? intro, String? outro, FilmFinish finish = const FilmFinish()}) async {
  final parts = [if (intro != null) intro, film, if (outro != null) outro];
  final filmAt = intro != null ? 1 : 0;
  // the finishing touch goes on the film itself, not on the channel's intro and outro
  final secs = finish.isNone ? 0.0 : await videoSeconds(ff, film);
  final fv = finish.video(secs), fa = finish.audio(secs);
  final f = StringBuffer();
  for (var i = 0; i < parts.length; i++) {
    final extraV = i == filmAt && fv.isNotEmpty ? ',${fv.join(',')}' : '';
    final extraA = i == filmAt && fa.isNotEmpty ? ',${fa.join(',')}' : '';
    f.write('[$i:v]scale=1920:1080:force_original_aspect_ratio=decrease:flags=lanczos,'
        'pad=1920:1080:(ow-iw)/2:(oh-ih)/2,setsar=1,fps=30,format=yuv420p$extraV[v$i];'
        '[$i:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo$extraA[a$i];');
  }
  for (var i = 0; i < parts.length; i++) {
    f.write('[v$i][a$i]');
  }
  f.write('concat=n=${parts.length}:v=1:a=1[v][a]');
  await work.create(recursive: true);
  final tmp = '${work.path}/with_intro_tmp.mp4';
  final r = await ff.run([
    '-y', '-v', 'error',
    for (final p in parts) ...['-i', p],
    '-filter_complex', f.toString(), '-map', '[v]', '-map', '[a]',
    '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '18', '-pix_fmt', 'yuv420p',
    '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', tmp,
  ]);
  if (!r.ok || !File(tmp).existsSync()) {
    throw EncodeError('Could not add the intro and outro:\n${tailOf(r.log)}');
  }
  final out = File(outPath);
  await out.parent.create(recursive: true);
  if (out.existsSync()) await out.delete();
  try {
    return await File(tmp).rename(outPath);
  } catch (_) {
    await File(tmp).copy(outPath);
    await File(tmp).delete();
    return File(outPath);
  }
}

/// The finishing touch on a whole film (taken from the movie-studio export):
/// a colour grade, soft film grain, a fade in and out, and even loudness.
class FilmFinish {
  final String grade; // none | warm | cold | film
  final bool grain;
  final double fadeIn, fadeOut; // seconds
  final bool evenLoudness;
  const FilmFinish({this.grade = 'none', this.grain = false, this.fadeIn = 0, this.fadeOut = 0, this.evenLoudness = false});

  static const grades = {'none': 'None', 'warm': 'Warm (golden)', 'cold': 'Cool (night, mystery)', 'film': 'Old film'};

  bool get isNone => grade == 'none' && !grain && fadeIn <= 0 && fadeOut <= 0 && !evenLoudness;

  /// Video filters for a film [secs] long.
  List<String> video(double secs) => [
        if (grade == 'warm') 'colorbalance=rs=0.06:bs=-0.06:rm=0.1:bm=-0.1:rh=0.05:bh=-0.05',
        if (grade == 'cold') 'colorbalance=rs=-0.06:gs=0.01:bs=0.07:rm=-0.08:bm=0.1:rh=-0.04:bh=0.06',
        if (grade == 'film') ...["curves=master='0/0.0627 1/0.9216'", 'hue=s=0.85', 'format=yuv420p'],
        if (grain) 'noise=c0s=8:c0f=t+u',
        if (fadeIn > 0) 'fade=t=in:st=0:d=${fadeIn.toStringAsFixed(3)}',
        if (fadeOut > 0) 'fade=t=out:st=${math.max(0, secs - fadeOut).toStringAsFixed(3)}:d=${fadeOut.toStringAsFixed(3)}',
      ];

  /// Sound filters for a film [secs] long.
  List<String> audio(double secs) => [
        if (evenLoudness) 'dynaudnorm=f=200:g=5',
        if (fadeIn > 0) 'afade=t=in:ss=0:d=${fadeIn.toStringAsFixed(3)}',
        if (fadeOut > 0) 'afade=t=out:st=${math.max(0, secs - fadeOut).toStringAsFixed(3)}:d=${fadeOut.toStringAsFixed(3)}',
      ];
}

/// How long a video file is, read from FFmpeg's own report.
Future<double> videoSeconds(FfRunner ff, String path) async {
  final r = await ff.run(['-hide_banner', '-i', path]);
  final m = RegExp(r'Duration: (\d+):(\d+):([\d.]+)').firstMatch(r.log);
  if (m == null) throw EncodeError('Could not read the length of $path');
  return int.parse(m.group(1)!) * 3600 + int.parse(m.group(2)!) * 60 + double.parse(m.group(3)!);
}

/// Applies [finish] to [film] on its own (when there is no intro or outro).
Future<File> finishFilm(FfRunner ff, Directory work, String film, String outPath, FilmFinish finish) async {
  final secs = await videoSeconds(ff, film);
  await work.create(recursive: true);
  final tmp = '${work.path}/finish_tmp.mp4';
  final v = finish.video(secs), a = finish.audio(secs);
  final r = await ff.run([
    '-y', '-v', 'error', '-i', film,
    if (v.isNotEmpty) ...['-vf', v.join(',')],
    if (a.isNotEmpty) ...['-af', a.join(',')],
    '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '18', '-pix_fmt', 'yuv420p',
    if (a.isNotEmpty) ...['-c:a', 'aac', '-b:a', '192k'] else ...['-c:a', 'copy'],
    '-movflags', '+faststart', tmp,
  ]);
  if (!r.ok || !File(tmp).existsSync()) throw EncodeError('Could not add the finishing touch:\n${tailOf(r.log)}');
  final out = File(outPath);
  if (out.existsSync()) await out.delete();
  try {
    return await File(tmp).rename(outPath);
  } catch (_) {
    await File(tmp).copy(outPath);
    await File(tmp).delete();
    return File(outPath);
  }
}
