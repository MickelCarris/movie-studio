import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/encoder.dart';
import 'package:gtest/golden/ep1.dart';
import 'package:gtest/golden/film_maker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('film', () async {
    final f = FontLoader(subtitleFont)..addFont(Future.value(File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await f.load();
    final part = Platform.environment['PART'] ?? '1';
    final ep = part == '1' ? ep1Part1 : ep1Part2;
    final dir = part == '1' ? '/home/claude/ep1/vo' : '/home/claude/ep1/vo2';
    final v = <String, Wav>{};
    for (final s in ep.shots) { if (s.talks) v[s.id] = await loadWav('$dir/${s.id}.wav'); }
    final work = Directory('/tmp/gwork$part')..createSync(recursive: true);
    final fm = FilmMaker(ProcessRunner(work), work);
    final log = File('/tmp/film$part.log');
    final sw = Stopwatch()..start();
    await fm.make(ep, v, '/tmp/golden_part$part.mp4', onProgress: (p) {
      log.writeAsStringSync('${sw.elapsed.inSeconds}s ${p.stage} ${(p.fraction*100).toStringAsFixed(1)}% ${p.detail ?? ''}\n', mode: FileMode.append);
    });
  }, timeout: const Timeout(Duration(minutes: 60)));
}
