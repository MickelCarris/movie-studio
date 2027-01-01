// Takes a chosen picture apart on the phone, without internet: one small
// network finds the people (IS-Net, Apache 2.0), one the depth (Depth Anything
// V2 Small, Apache 2.0). Once for each picture; the films then only move the layers.
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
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
