import 'package:gtest/golden/scenes.dart';
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/planner.dart';
import 'package:gtest/golden/cast.dart';
void main() {
  test('new shot rules', () async {
    const script = '''TITLE: Test
SCENE 1 - Morning. Malli's bedroom, sunlight.
[Malli wakes up and sits up]
[Bala's face pops up at the window, munching]
[Malli's mat is empty]
[Golden dust sparkles on Malli's palm]
SCENE 2 - Sixty years ago. The square at night.
[The music box key turns]
[Malli kneels at the tree, light glowing]
[A tear rolls down Malli's face]
[Malli and Grandma hug together]
[A golden fruit hangs, glowing]
[Malli's reflection in the fruit winks]
[The calendar on the wall]
[The oil lamp flame flickers]
[The old trunk lid opens]
''';
    final ep = planEpisode(parseScript(script), CastBook(builtInCast())).episode;
    for (final s in ep.shots) {
      print('${s.id} ${s.kind} ${s.ex}');
    }
    final kinds = ep.shots.map((s) => s.kind).toList();
    for (final k in ['wake','window_peek','mat_empty','palm_cu','musicbox_cu','kneel_tree','two_shot','fruit_cu','reflection_cu','calendar_cu','lamp_cu','trunk_open']) {
      expect(kinds, contains(k));
    }
    expect(ep.shots.where((s) => s.ex['old'] == 1).length, greaterThan(5));
    expect(ep.check(), isEmpty);
    final f = FontLoader(subtitleFont)..addFont(Future.value(File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await f.load();
    final tl = planTimeline(ep.shots, <String, Wav>{});
    final pl = await loadPlaces(Places(), ep.shots);
    for (final s in tl.shots) {
      final b = await renderFrame(tl, s.t0 + s.d * 0.6, pl, cast: ep.cast);
      final c = Completer<ui.Image>();
      ui.decodeImageFromPixels(Uint8List.fromList(b), 1280, 720, ui.PixelFormat.rgba8888, c.complete);
      final img = await c.future;
      File('/tmp/pn_${s.id}.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    }
  });
}
