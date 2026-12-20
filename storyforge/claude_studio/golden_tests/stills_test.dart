import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/ep1.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/scenes.dart';

Future<Map<String, Wav>> voices(Episode ep, String dir) async {
  final m = <String, Wav>{};
  for (final s in ep.shots) { if (s.talks) m[s.id] = await loadWav('$dir/${s.id}.wav'); }
  return m;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('stills', () async {
    final ids = (Platform.environment['IDS'] ?? 's06').split(',');
    final part = Platform.environment['PART'] ?? '1';
    final ep = part == '1' ? ep1Part1 : ep1Part2;
    final tl = planTimeline(ep.shots, await voices(ep, part == '1' ? '/home/claude/ep1/vo' : '/home/claude/ep1/vo2'));
    print('total ${tl.total}');
    final pl = await loadPlaces(Places(), ep.shots.where((s) => ids.contains(s.id)));
    for (final id in ids) {
      final s = tl.byId(id);
      final rec = ui.PictureRecorder();
      final cv = ui.Canvas(rec, const ui.Rect.fromLTWH(0, 0, 1280, 720));
      final sw = Stopwatch()..start();
      paintScene(cv, s, s.d * 0.6, pl);
      final img = await rec.endRecording().toImage(1280, 720);
      final ms = sw.elapsedMilliseconds;
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File('/tmp/dt_$id.png').writeAsBytesSync(png!.buffer.asUint8List());
      print('$id ${s.kind} d=${s.d.toStringAsFixed(3)} ${ms}ms');
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
