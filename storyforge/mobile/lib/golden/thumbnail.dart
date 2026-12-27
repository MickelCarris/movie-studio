// YouTube thumbnails from a finished film: a still from the film with up to
// three big words on it (yellow, thick black outline), 1280x720 PNG.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'encoder.dart';
import 'episode.dart' show Timeline;
import 'film_maker.dart' show subtitleFont;
import 'scenes.dart' show blinkAt;

const thumbW = 1280, thumbH = 720;

/// Keeps at most three words (thumbnails with more are hard to read on a phone).
String thumbnailWords(String s) {
  final w = s.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).take(3).join(' ');
  return RegExp(r'[A-Za-z]').hasMatch(w) ? w.toUpperCase() : w;
}

/// The most surprising moment of a film, for its thumbnail (seconds). The
/// ending is left out, so the thumbnail does not give the cliffhanger away.
double thumbnailMoment(Timeline tl) {
  const kinds = {'tree_eye': 6, 'sky_eye': 6, 'memory_bubble': 4, 'faint_any': 4, 'cu': 3, 'door_open': 3, 'give': 1};
  const faces = {'surprised': 3, 'worried': 2, 'angry': 2, 'confused': 1};
  var best = tl.shots.first, top = -1.0;
  for (var i = 0; i < tl.shots.length; i++) {
    final s = tl.shots[i];
    if (tl.shots.length > 4 && i >= tl.shots.length - 2) break;
    final score = (kinds[s.kind] ?? 0) + (faces[s.ex['expr']] ?? 0) + s.d.clamp(0, 5) * 0.05;
    if (score > top) {
      top = score;
      best = s;
    }
  }
  final seed = (best.shot.speaker ?? '').length;
  for (final f in const [0.5, 0.6, 0.4, 0.7]) {
    if (blinkAt(best.d * f, seed) == 0) return best.t0 + best.d * f; // eyes open
  }
  return best.t0 + best.d * 0.5;
}

/// The best 20 to 50 seconds for a Short, as first and last shot: the most
/// surprises, ending on a question when there is one. Null if the film is too short.
(int, int)? shortMoment(Timeline tl) {
  const kinds = {'tree_eye': 4, 'sky_eye': 4, 'memory_bubble': 3, 'faint_any': 3, 'cu': 1, 'door_open': 2, 'prop_move': 2, 'cheer': 1};
  const faces = {'surprised': 2, 'worried': 1, 'angry': 1};
  (int, int)? best;
  var top = -1.0;
  for (var a = 0; a < tl.shots.length; a++) {
    var score = 0.0;
    for (var b = a; b < tl.shots.length; b++) {
      final s = tl.shots[b];
      score += (kinds[s.kind] ?? 0) + (faces[s.ex['expr']] ?? 0);
      final len = s.t0 + s.d - tl.shots[a].t0;
      if (len > 50) break;
      if (len < 20 || !s.shot.talks) continue;
      final v = score / len * 10 + ('${s.shot.line}'.trim().endsWith('?') ? 3 : 0) + (tl.shots[a].shot.talks ? 1 : 0);
      if (v > top) {
        top = v;
        best = (a, b);
      }
    }
  }
  return best;
}

/// One still of [film] at [seconds] as a PNG file (FFmpeg).
Future<File> filmStill(FfRunner ff, String film, double seconds, String outPng) async {
  final r = await ff.run(['-y', '-v', 'error', '-ss', seconds.toStringAsFixed(2), '-i', film,
    '-frames:v', '1', '-vf', 'scale=$thumbW:$thumbH:force_original_aspect_ratio=increase,crop=$thumbW:$thumbH', outPng]);
  if (!r.ok || !File(outPng).existsSync()) throw EncodeError('Could not take a still from the film:\n${tailOf(r.log)}');
  return File(outPng);
}

/// The still with the [words] drawn big in the lower left, as PNG bytes.
Future<Uint8List> composeThumbnail(ui.Image still, String words) async {
  final rec = ui.PictureRecorder();
  final c = ui.Canvas(rec);
  const dst = ui.Rect.fromLTWH(0, 0, 1280, 720);
  c.drawImageRect(still, ui.Rect.fromLTWH(0, 0, still.width.toDouble(), still.height.toDouble()), dst,
      ui.Paint()..filterQuality = ui.FilterQuality.high);
  // darker at the bottom so the words stand out
  c.drawRect(
      dst,
      ui.Paint()
        ..shader = ui.Gradient.linear(const ui.Offset(0, 300), const ui.Offset(0, 720),
            [const ui.Color(0x00000000), const ui.Color(0xAA000000)]));
  final text = thumbnailWords(words);
  if (text.isNotEmpty) {
    var size = 150.0;
    late TextPainter fill, edge;
    TextPainter make(ui.Paint? stroke, ui.Color? color) => TextPainter(
        textDirection: TextDirection.ltr,
        maxLines: 2,
        text: TextSpan(
            text: text,
            style: TextStyle(
                fontFamily: subtitleFont,
                fontFamilyFallback: const ['GoldenSubTa'],
                fontSize: size,
                fontWeight: FontWeight.w900,
                height: 1.0,
                color: color,
                foreground: stroke)))
      ..layout(maxWidth: 1180);
    while (true) {
      fill = make(null, const ui.Color(0xFFFFD21F));
      if ((fill.height <= 330 && !fill.didExceedMaxLines) || size <= 60) break;
      size -= 10;
    }
    edge = make(
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = size * 0.12
          ..strokeJoin = ui.StrokeJoin.round
          ..color = const ui.Color(0xFF000000),
        null);
    final at = ui.Offset(50, 720 - 40 - fill.height);
    edge.paint(c, at);
    fill.paint(c, at);
  }
  final img = await rec.endRecording().toImage(thumbW, thumbH);
  final png = await img.toByteData(format: ui.ImageByteFormat.png);
  return png!.buffer.asUint8List();
}
