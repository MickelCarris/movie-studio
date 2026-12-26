import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/ep4.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/planner.dart';

void main() {
  test('Episode 5 stills', () async {
    final f = FontLoader(subtitleFont)
      ..addFont(Future.value(File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await f.load();
    final cast = CastBook([...builtInCast(), ...ep4Characters(),
      GoldenCharacter(name: 'Old Voice', kind: 'voice', enVoice: 'bf_isabella', taVoice: 'Sulafat', taStyle: 'x')]);
    for (final part in ['1', '2']) {
      final ep = planEpisode(parseScript(File('/home/claude/rel/storyforge/scripts/ep5/ep5_part$part.txt').readAsStringSync()), cast).episode;
      final voices = {for (final s in ep.shots) if (s.talks) s.id: Wav(Float64List(36000), 24000)};
      final tl = planTimeline(ep.shots, voices);
      final pl = await loadPlaces(Places(), ep.shots);
      for (final s in tl.shots) {
        final b = await renderFrame(tl, s.t0 + s.d * 0.6, pl, cast: ep.cast);
        final c = Completer<ui.Image>();
        ui.decodeImageFromPixels(Uint8List.fromList(b), 1280, 720, ui.PixelFormat.rgba8888, c.complete);
        final img = await c.future;
        File('/tmp/e5s/p${part}_${s.id}.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      }
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
