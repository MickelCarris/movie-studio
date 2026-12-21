import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/encoder.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/ep2.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/scenes.dart';

Episode part(String p) {
  final ep = p == '1' ? ep2Part1() : ep2Part2();
  if (Platform.environment['TA'] != '1') return ep;
  return Episode(ep.title, [
    for (final s in ep.shots)
      s.talks ? Shot(s.id, s.kind, dur: s.dur, speaker: s.speaker, line: ep2Tamil[s.id], ex: s.ex) : s,
  ], ep.sound, cast: ep.cast);
}
const dir = '/home/claude/ep2';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final p = Platform.environment['PART'] ?? '1';
  final mode = Platform.environment['MODE'] ?? 'lines';
  test('ep2 $mode', () async {
    final ep = part(p);
    expect(ep.check(), isEmpty);
    if (mode == 'lines') {
      final lines = [for (final s in ep.shots) if (s.talks) {'id': s.id, 'text': ep.cast.sayEnglish(s.line!),
        'voice': ep.cast.byName(s.speaker)!.enVoice, 'speed': ep.cast.byName(s.speaker)!.enSpeed}];
      Directory(dir).createSync(recursive: true);
      File('$dir/lines$p.json').writeAsStringSync(jsonEncode(lines));
      return;
    }
    final v = <String, Wav>{};
    for (final s in ep.shots) { if (s.talks) v[s.id] = await loadWav('$dir/${Platform.environment['TA'] == '1' ? 'vo_ta' : 'vo'}/${s.id}.wav'); }
    final f = FontLoader(subtitleFont)..addFont(Future.value(File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await f.load();
    final ta = FontLoader('GoldenSubTa')..addFont(Future.value(File('/home/claude/rel/storyforge/mobile/assets/golden/fonts/MuktaMalar-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await ta.load();
    if (mode == 'stills') {
      final tl = planTimeline(ep.shots, v);
      print('length ${tl.total.toStringAsFixed(1)} s');
      final pl = await loadPlaces(Places(), ep.shots);
      for (final s in tl.shots) {
        final bytes = await renderFrame(tl, s.t0 + s.d * 0.6, pl, cast: ep.cast);
        final img = await decodeRgba(bytes);
        File('/tmp/e2${Platform.environment['TA'] == '1' ? 'ta' : ''}_${s.id}.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      }
      return;
    }
    final work = Directory('/tmp/gwork_e2$p')..createSync(recursive: true);
    await FilmMaker(ProcessRunner(work), work).make(ep, v, '/tmp/ep2${Platform.environment['TA'] == '1' ? 'ta' : ''}_part$p.mp4');
  }, timeout: const Timeout(Duration(minutes: 60)));
}

Future<ui.Image> decodeRgba(List<int> b) {
  final c = Completer<ui.Image>();
  ui.decodeImageFromPixels(Uint8List.fromList(b), 1280, 720, ui.PixelFormat.rgba8888, c.complete);
  return c.future;
}
