import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/encoder.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/planner.dart';

const script = '''TITLE: Who Is Murugan?
SCENE 1 - Morning. The village square, golden leaves falling.
[Golden leaves fall over the village square]
[Murugan walks across the square]
Murugan: Good morning, boy! Do you know a man called Murugan?
Bala: Sir... you are Murugan.
Murugan: Me? Then who is the handsome man I see in the well every morning?
Bala: That's also you, sir.
[Kaakai lands on the wall]
Kaakai: Every morning. Same question. Same handsome man.
Murugan: A talking crow! Quick, boy, write it down before I forget!
Bala: Done, sir. I wrote it on my hand. Taking crow.
Kaakai: Talking. Not taking. I don't take things.
Murugan: Then who took my slippers?
Kaakai: ...That one was me.
''';
const dir = '/home/claude/short1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final mode = Platform.environment['MODE'] ?? 'lines';
  test('short $mode', () async {
    final cast = CastBook(builtInCast());
    final ep = planEpisode(parseScript(script), cast).episode;
    expect(ep.check(), isEmpty);
    if (mode == 'lines') {
      for (final s in ep.shots) print('${s.id} ${s.kind} ${s.speaker ?? ''} ${s.ex}');
      File('$dir/lines.json').writeAsStringSync(jsonEncode([
        for (final s in ep.shots)
          if (s.talks) {'id': s.id, 'text': cast.sayEnglish(s.line!), 'voice': cast.byName(s.speaker)!.enVoice,
            'speed': cast.byName(s.speaker)!.enSpeed}
      ]));
      return;
    }
    final v = <String, Wav>{};
    for (final s in ep.shots) { if (s.talks) v[s.id] = await loadWav('$dir/vo/${s.id}.wav'); }
    final f = FontLoader(subtitleFont)..addFont(Future.value(File('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf').readAsBytesSync().buffer.asByteData()));
    await f.load();
    if (mode == 'stills') {
      final tl = planTimeline(ep.shots, v);
      print('length ${tl.total.toStringAsFixed(1)} s');
      final pl = await loadPlaces(FilmMaker(ProcessRunner(Directory('/tmp')), Directory('/tmp')).places, ep.shots);
      final sf = ShortFrame(ep.title);
      for (final s in tl.shots) {
        final b = await renderFrame(tl, s.t0 + s.d * 0.6, pl, cast: ep.cast, short: sf);
        final c = Completer<ui.Image>();
        ui.decodeImageFromPixels(Uint8List.fromList(b), 1080, 1920, ui.PixelFormat.rgba8888, c.complete);
        final img = await c.future;
        File('/tmp/sh_${s.id}.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      }
      return;
    }
    final work = Directory('/tmp/gwork_short')..createSync(recursive: true);
    await FilmMaker(ProcessRunner(work), work).make(ep, v, '/tmp/short1.mp4', vertical: true);
  }, timeout: const Timeout(Duration(minutes: 60)));
}
