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
  test('any two characters can hand things over; anyone can faint', () async {
    const script = '''TITLE: Give
SCENE 1 - Day. Kandasamy's shop.
[Murugan gives the money to Kandasamy]
SCENE 2 - Evening. The village square.
[Bala hands the murukku to Malli]
[Grandma gives Malli a letter]
[Malli passes the parcel to Bala]
[Murugan faints]
[Malli, Bala and Grandma jump for joy]
[Bala holds the murukku up]
[Murugan walks to the tree with Young Grandma]
SCENE 3 - Night. The world inside the tree.
[A golden memory bubble floats past with Bala laughing inside it]
''';
    final cast = CastBook([...builtInCast(), ...ep4Characters()]);
    final ep = planEpisode(parseScript(script), cast).episode;
    for (final s in ep.shots) {
      print('${s.id} ${s.kind} ${s.ex}');
    }
    expect(ep.shots[0].ex, {'place': 'shop', 'who': ['Murugan', 'Kandasamy'], 'thing': 'money'});
    expect(ep.shots[1].ex['who'], ['Bala', 'Malli']);
    expect(ep.shots[1].ex['thing'], 'murukku');
    expect(ep.shots[2].ex['who'], ['Grandma', 'Malli']);
    expect(ep.shots[2].ex['thing'], 'letter');
    expect(ep.shots[3].ex['thing'], 'parcel');
    expect(ep.shots[4].kind, 'faint_any');
    expect(ep.shots[5].kind, 'cheer');
    expect(ep.shots[5].ex['who'], ['Malli', 'Bala', 'Grandma']);
    expect(ep.shots[6].ex['hold'], {'Bala': 'murukku'});
    expect(ep.shots[7].ex['who'], 'Murugan');
    expect(ep.shots[7].ex['with'], 'Young Grandma');
    expect(ep.shots[7].ex['tree'], 450);
    expect(ep.shots[8].kind, 'memory_bubble');
    expect(ep.check(), isEmpty);
    final f = FontLoader(subtitleFont)
      ..addFont(Future.value(File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await f.load();
    final tl = planTimeline(ep.shots, <String, Wav>{});
    final pl = await loadPlaces(Places(), ep.shots);
    for (final s in tl.shots) {
      for (final fr in [0.15, 0.4, 0.75]) {
        final b = await renderFrame(tl, s.t0 + s.d * fr, pl, cast: ep.cast);
        final c = Completer<ui.Image>();
        ui.decodeImageFromPixels(Uint8List.fromList(b), 1280, 720, ui.PixelFormat.rgba8888, c.complete);
        final img = await c.future;
        File('/tmp/give_${s.id}_${(fr * 100).round()}.png')
            .writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      }
    }
  });
}
