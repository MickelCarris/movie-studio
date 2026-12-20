import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/encoder.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/planner.dart';
import 'plan_test.dart' show testCast;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('plan film', () async {
    final f = FontLoader(subtitleFont)..addFont(Future.value(File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await f.load();
    final r = planEpisode(parseScript(File('/home/claude/plan_test/script.txt').readAsStringSync()), testCast());
    for (final s in r.episode.shots) print('${s.id} ${describeShot(s)}');
    final v = <String, Wav>{};
    for (final s in r.episode.shots) { if (s.talks) v[s.id] = await loadWav('/home/claude/plan_test/vo/${s.id}.wav'); }
    final work = Directory('/tmp/gworkp')..createSync(recursive: true);
    await FilmMaker(ProcessRunner(work), work).make(r.episode, v, '/tmp/plan_film.mp4');
  }, timeout: const Timeout(Duration(minutes: 30)));
}
