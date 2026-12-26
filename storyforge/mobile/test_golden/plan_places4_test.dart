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
  test('scripts can use the detailed places and the head-scratch', () async {
    const script = '''TITLE: Test
SCENE 1 - Morning. Kandasamy's shop.
[Kandasamy walks in]
[Kandasamy and Bala stand in the shop]
Kandasamy: Money first, talk later.
SCENE 2 - Day. Murugan's house.
[Murugan scratches his head, confused]
Murugan: One, two... what comes after two?
[Murugan salutes]
[Valli stands with her hands on her hips, angry]
SCENE 3 - Night. The tree door.
[Bala walks to the tree]
[Malli knocks on the bark]
[A door in the bark glows and opens]
Bala: Is anybody inside?
SCENE 4 - The world inside the tree.
[Malli and Bala look around]
Malli: Everything here is golden.
SCENE 5 - Night. Outside Malli's house.
[Kaakai flies in]
Kaakai: Nobody remembers her. Nobody.
''';
    final cast = CastBook([...builtInCast(), ...ep4Characters()]);
    final ep = planEpisode(parseScript(script), cast).episode;
    for (final s in ep.shots) {
      print('${s.id} ${s.kind} ${s.ex}');
    }
    final places = ep.shots.map((s) => s.ex['place'] ?? s.ex['bg']).toSet();
    for (final p in ['shop', 'murugan_room', 'tree_door_night', 'tree_world', 'malli_night']) {
      expect(places, contains(p));
    }
    expect(ep.shots.any((s) => s.kind == 'cu' && s.ex['scratch'] == 1 && s.ex['expr'] == 'confused'), isTrue);
    expect(ep.shots.any((s) => s.kind == 'cu' && s.ex['salute'] == 1), isTrue);
    expect(ep.shots.any((s) => s.kind == 'cu' && s.ex['hips'] == 1 && s.ex['expr'] == 'angry'), isTrue);
    expect(ep.shots.any((s) => s.kind == 'knock' && s.ex['who'] == 'Malli'), isTrue);
    expect(ep.shots.any((s) => s.kind == 'door_open'), isTrue);
    expect(ep.check(), isEmpty);
    final f = FontLoader(subtitleFont)
      ..addFont(Future.value(File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await f.load();
    final voices = <String, Wav>{
      for (final s in ep.shots)
        if (s.talks) s.id: Wav(Float64List.fromList([for (var i = 0; i < 48000; i++) 0.3 * ((i ~/ 60) % 2 == 0 ? 1 : -1) * ((i ~/ 4800) % 2)]), 24000)
    };
    final tl = planTimeline(ep.shots, voices);
    final pl = await loadPlaces(Places(), ep.shots);
    for (final s in tl.shots) {
      final b = await renderFrame(tl, s.t0 + s.d * 0.6, pl, cast: ep.cast);
      final c = Completer<ui.Image>();
      ui.decodeImageFromPixels(Uint8List.fromList(b), 1280, 720, ui.PixelFormat.rgba8888, c.complete);
      final img = await c.future;
      File('/tmp/p4_${s.id}.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    }
  });
}
