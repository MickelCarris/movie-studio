// Takes a chosen picture apart on the phone, without internet: one small
// network finds the people (IS-Net, Apache 2.0), one the depth (Depth Anything
// V2 Small, Apache 2.0). Once for each picture; the films then only move the layers.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:onnxruntime_v2/onnxruntime_v2.dart';
import 'package:path_provider/path_provider.dart';

import '../golden/picture_face.dart';
import '../golden/picture_split.dart';
import '../golden/pictures.dart';

class DeepMaker {
  /// For tests: a folder that already holds the networks.
  static String? testModels;

  /// Why the last picture stayed flat, in words for the user.
  static String? problem;

  /// Seconds the last picture took.
  static double? seconds;

  static Future<void> _line = Future.value();

  /// Lets films take older pictures apart when they need them.
  static void install() => PictureReel.split = split;

  static Future<String> _model(String name) async {
    if (testModels != null) return '$testModels/$name';
    final d = Directory('${(await getApplicationSupportDirectory()).path}/models'), f = File('${d.path}/$name');
    final data = await rootBundle.load('assets/golden/models/$name');
    if (!await f.exists() || await f.length() != data.lengthInBytes) {
      await d.create(recursive: true);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
      await tmp.rename(f.path);
    }
    rootBundle.evict('assets/golden/models/$name');
    return f.path;
  }

  /// One after the other: two at once would not fit into the memory.
  static Future<bool> split(String file, {required bool people, required List<PicFace> faces}) {
    final done = Completer<bool>();
    _line = _line.then((_) async {
      final sw = Stopwatch()..start();
      try {
        await _split(file, people, [for (final f in faces) (f.midX, (f.eyeY + f.mouthY) / 2)]);
        seconds = sw.elapsedMilliseconds / 1000;
        problem = null;
        done.complete(true);
      } catch (e) {
        problem = e is FlutterError ? 'The networks for depth are missing in this app.' : 'The depth could not be worked out: $e';
        done.complete(false);
      }
    });
    return done.future;
  }

  /// Puts the mouth of every found face where a trained network sees it
  /// (MediaPipe Face Landmarker, Apache 2.0). A face it does not recognise is
  /// left out: then the user shows the app where it is. A wrong guess would open
  /// a mouth in the nose.
  static Future<List<PicFace>> sureFaces(ui.Image im, List<PicFace> faces) async {
    if (faces.isEmpty) return faces;
    final model = await _model('face.onnx'), w = im.width, h = im.height;
    final px = (await im.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
    final eyes = [for (final f in faces) (f.left.x, f.left.y, f.right.x, f.right.y)];
    final found = await Isolate.run(() async {
      OrtEnv.instance.init();
      final opt = OrtSessionOptions(), s = OrtSession.fromFile(File(model), opt), ro = OrtRunOptions(), out = <List<double>?>[];
      for (final (lx, ly, rx, ry) in eyes) {
        final f = math.sqrt(math.pow(rx - lx, 2) + math.pow(ry - ly, 2));
        List<double>? best;
        var top = 5.0; // below this it is guessing
        for (final k in const [2.7, 3.0, 3.4]) {
          final side = f * k, x0 = (lx + rx) / 2 - side / 2, y0 = (ly + ry) / 2 + f * 0.35 - side / 2, n = math.max(1, (side / 256).round());
          final x = Float32List(256 * 256 * 3);
          for (var j = 0; j < 256; j++) {
            for (var i = 0; i < 256; i++) {
              for (var c = 0; c < 3; c++) {
                var sum = 0;
                for (var q = 0; q < n * n; q++) {
                  final u = (x0 + (i + (q % n + 0.5) / n) * side / 256).floor().clamp(0, w - 1), v = (y0 + (j + (q ~/ n + 0.5) / n) * side / 256).floor().clamp(0, h - 1);
                  sum += px[(v * w + u) * 4 + c];
                }
                x[(j * 256 + i) * 3 + c] = sum / (n * n) / 255;
              }
            }
          }
          final t = OrtValueTensor.createTensorWithDataList(x, [1, 256, 256, 3]), r = s.run(ro, {s.inputNames.first: t});
          List<double> flat(Object? q) => q is List ? [for (final e in q) ...flat(e)] : [(q as num).toDouble()];
          final p = flat(r[0]!.value), score = flat(r[1]!.value).first;
          t.release();
          for (final q in r) {
            q?.release();
          }
          double px_(int i) => x0 + p[i * 3] * side / 256;
          double py_(int i) => y0 + p[i * 3 + 1] * side / 256;
          // it must look at the same eyes, and the mouth must be under the nose
          final off = (math.sqrt(math.pow(px_(468) - lx, 2) + math.pow(py_(468) - ly, 2)) + math.sqrt(math.pow(px_(473) - rx, 2) + math.pow(py_(473) - ry, 2))) / f;
          if (score <= top || off > 0.6 || py_(13) < py_(2)) continue;
          top = score;
          best = [
            px_(78), py_(78), px_(308), py_(308), py_(152), //
            for (final (iris, a, b, top, low) in const [(468, 33, 133, 159, 145), (473, 362, 263, 386, 374)]) ...[
              px_(iris), py_(iris), (px_(a) + px_(b)) / 2, (py_(top) + py_(low)) / 2, (px_(a) - px_(b)).abs() / 2, (py_(top) - py_(low)).abs() / 2, //
            ],
          ];
        }
        out.add(best);
      }
      ro.release();
      await s.release();
      opt.release();
      return out;
    });
    final pic = PicPixels(px, w, h), out = <PicFace>[];
    for (var i = 0; i < faces.length; i++) {
      final p = found[i];
      if (p == null) continue;
      final f = math.sqrt(math.pow(p[11] - p[5], 2) + math.pow(p[12] - p[6], 2));
      final a = faceFrom(pic, p[5], p[6], p[11], p[12], mouthL: (p[0], p[1]), mouthR: (p[2], p[3]), chin: math.min(p[4], math.max(p[1], p[3]) + f * 0.62));
      // an eye measured in the picture counts only where the network sees it too,
      // and both must have about one size
      final uneven = math.max(a.left.hw, a.right.hw) > 1.3 * math.min(a.left.hw, a.right.hw);
      PicEye eye(PicEye e, int o) {
        final off = math.sqrt(math.pow(e.x - p[o + 2], 2) + math.pow(e.y - p[o + 3], 2));
        if (uneven) return PicEye(p[o + 2], p[o + 1], f * 0.215, f * 0.118, p[o], p[o + 1], f * 0.095);
        if (off < f * 0.13 && e.hw > p[o + 4] * 0.7 && e.hw < p[o + 4] * 1.45) return PicEye(e.x, e.y, e.hw, math.max(e.hh, e.hw * 0.6), e.ix, e.iy, e.ir);
        final hh = math.max(p[o + 5], p[o + 4] * 0.6);
        return PicEye(p[o + 2], p[o + 3], p[o + 4], hh, p[o], p[o + 1], math.min(hh * 0.9, p[o + 4] * 0.5));
      }

      out.add(PicFace(eye(a.left, 5), eye(a.right, 11), a.x0, a.x1, a.lip, a.chin, a.lidLeft, a.lidRight, who: faces[i].who));
    }
    return out;
  }

  static Future<Uint8List> _small(ui.Image im, int w, int h) async {
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawImageRect(im, ui.Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()), ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.medium);
    final pic = rec.endRecording(), out = await pic.toImage(w, h), b = await out.toByteData(format: ui.ImageByteFormat.rawRgba);
    pic.dispose();
    out.dispose();
    return b!.buffer.asUint8List();
  }

  static Future<void> _split(String file, bool people, List<(double, double)> faces) async {
    final who = people ? await _model('people.onnx') : null, far = await _model('depth.onnx');
    final im = await openPicture(await File(file).readAsBytes());
    final w = im.width, h = im.height;
    // the depth network wants sides of whole 14s
    final dw = w >= h ? 700 : 392, dh = ((dw * h / w / 14).round() * 14).clamp(196, 980);
    final big = (await im.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
    final a = people ? await _small(im, 1024, 1024) : null, b = await _small(im, dw, dh);
    im.dispose();
    final out = await Isolate.run(() async {
      OrtEnv.instance.init();
      Future<Float32List> run(String model, Uint8List px, int w, int h, List<double> mean, List<double> dev) async {
        final x = Float32List(w * h * 3);
        for (var c = 0; c < 3; c++) {
          final o = c * w * h;
          for (var i = 0; i < w * h; i++) {
            x[o + i] = (px[i * 4 + c] / 255 - mean[c]) / dev[c];
          }
        }
        final opt = OrtSessionOptions()
          ..setIntraOpNumThreads(4)
          ..setSessionGraphOptimizationLevel(GraphOptimizationLevel.ortEnableAll);
        final s = OrtSession.fromFile(File(model), opt), t = OrtValueTensor.createTensorWithDataList(x, [1, 3, h, w]), ro = OrtRunOptions();
        final r = s.run(ro, {s.inputNames.first: t}), v = Float32List(w * h);
        var i = 0;
        void flat(Object? q) {
          if (q is List) {
            for (final e in q) {
              flat(e);
            }
          } else if (i < v.length) {
            v[i++] = (q as num).toDouble();
          }
        }

        flat(r.first!.value);
        for (final q in r) {
          q?.release();
        }
        t.release();
        ro.release();
        await s.release(); // waited for: else the network stays in memory for ever
        opt.release();
        if (i != v.length) throw StateError('the network answered with $i points');
        return v;
      }

      final d = await run(far, b, dw, dh, const [0.485, 0.456, 0.406], const [0.229, 0.224, 0.225]);
      Float32List? m;
      if (who != null) {
        m = await run(who, a!, 1024, 1024, const [0.5, 0.5, 0.5], const [1, 1, 1]);
        var top = 0.0;
        for (final v in m) {
          if (v > top) top = v;
        }
        if (top < 0.5) m = null; // it sees nobody
      }
      return splitPicture(big, w, h, m, 1024, 1024, d, dw, dh, faces: faces);
    });
    await saveDeep(file, out);
  }
}
