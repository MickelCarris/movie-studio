// Pictures with depth and people who act: taking a picture apart, the acting,
// the files beside a picture, and a film frame in Full HD.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/audio.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/lips.dart';
import 'package:gtest/golden/picture_act.dart';
import 'package:gtest/golden/picture_face.dart';
import 'package:gtest/golden/picture_split.dart';
import 'package:gtest/golden/pictures.dart';
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/scenes.dart';
import 'package:gtest/golden_ui/deep_maker.dart';
import 'package:gtest/golden_ui/pictures_page.dart';

const w = 480, h = 270;

/// A blue place with a brown person (head and body) in the middle and an arm
/// to the right that the first network is not sure about.
bool person(int x, int y) => math.pow(x - 240, 2) + math.pow(y - 90, 2) < 50 * 50 || (x - 240).abs() < 60 && y > 130;
bool arm(int x, int y) => x >= 300 && x < 360 && y >= 160 && y < 180;

Uint8List picture() {
  final p = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final c = person(x, y) || arm(x, y) ? (170, 110, 70) : (20, 40, 120 + x ~/ 8);
      p.setRange((y * w + x) * 4, (y * w + x) * 4 + 4, [c.$1, c.$2, c.$3, 255]);
    }
  }
  return p;
}

SplitPicture split({List<(double, double)> faces = const [(240, 90)]}) => splitPicture(
    picture(),
    w,
    h,
    Float32List.fromList([for (var i = 0; i < w * h; i++) person(i % w, i ~/ w) ? 1 : arm(i % w, i ~/ w) ? 0.25 : 0]),
    w,
    h,
    Float32List.fromList([for (var i = 0; i < w * h; i++) person(i % w, i ~/ w) ? 10 : arm(i % w, i ~/ w) ? 9 : 1 + 4 * (i ~/ w) / h]),
    w,
    h,
    faces: faces);

PicFace face() => PicFace(PicEye(220, 82, 9, 6, 220, 82, 4), PicEye(260, 82, 9, 6, 260, 82, 4), 228, 252, List.filled(9, 112.0), 132, 0xFF8A5A3A, 0xFF8A5A3A)..who = 'Malli';

Lips lips(double s) => Lips([for (var i = 0; i < s * 30; i++) (open: i % 40 > 30 ? 0.0 : 0.5, wide: 1.0, teeth: 0.5, tongue: 0.0)], [0.4, 1.3, 2.2]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the person is cut out, with the arm, and the place behind is filled', () {
    final s = split();
    int alpha(int x, int y) => s.cut![(y * w + x) * 4 + 3];
    expect(alpha(240, 90), 255);
    expect(alpha(240, 250), 255);
    expect(alpha(330, 170), greaterThan(200), reason: 'the arm belongs to the person');
    expect(alpha(60, 90), 0);
    expect(alpha(400, 170), 0);
    final hole = (90 * w + 240) * 4;
    expect(s.back[hole], lessThan(60), reason: 'no person left in the place');
    expect(s.back[hole + 2], greaterThan(100));
    expect(s.depth.every((v) => v >= 0 && v <= 1.1), isTrue);
    expect(s.depth[(deepNy - 1) * deepNx + 5], greaterThan(s.depth[5]), reason: 'the ground in front is nearer');
  });

  test('a cut-out that misses the face is not used', () => expect(split(faces: [(40, 40)]).cut, isNull));

  test('everybody acts in every mood, without jerks', () {
    for (final mood in ['', 'smile', 'surprised', 'worried', 'angry', 'sad', 'confused', 'scared', 'smug']) {
      for (final (name, body, kind) in [('Malli', 'malli', ''), ('Bala', 'bala', ''), ('Grandma', 'grandma', ''), ('Murugan', 'murugan', ''), ('Kaakai', '', 'crow')]) {
        final style = ActStyle.of(name, body: body, kind: kind);
        for (final l in [lips(5), null]) {
          final a = Act.make(6.5, 11, expr: mood, lips: l, lead: 0.3, line: 'No! Where is she?', style: style), b = PicBody(960, 420, 630, 300, 0, 1920, 1080);
          var (px, py) = b.move(960, 380, a, 0, style);
          var lo = px, hi = px;
          for (var i = 1; i < 190; i++) {
            final (x, y) = b.move(960, 380, a, i / 30, style);
            expect(x.isFinite && y.isFinite, isTrue);
            final step = math.sqrt(math.pow(x - px, 2) + math.pow(y - py, 2));
            expect(step, lessThan(kind == 'crow' ? 48 : 24), reason: '$name $mood at ${i / 30}');
            (px, py) = (x, y);
            lo = math.min(lo, x);
            hi = math.max(hi, x);
          }
          expect(hi - lo, greaterThan(l == null ? 2 : 12), reason: '$name $mood must move');
          final (fx, fy) = b.move(700, 1900, a, 3, style);
          expect((fx - 700).abs() + (fy - 1900).abs(), lessThan(20), reason: 'the feet stand');
        }
      }
    }
  });

  group('files', () {
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('deep'));
    tearDown(() {
      PictureReel.split = null;
      DeepMaker.testModels = null;
      tmp.deleteSync(recursive: true);
    });

    Future<String> pic(Directory d) async {
      d.createSync(recursive: true);
      final im = await () async {
        final b = await ui.ImmutableBuffer.fromUint8List(picture()), c = await ui.ImageDescriptor.raw(b, width: w, height: h, pixelFormat: ui.PixelFormat.rgba8888).instantiateCodec();
        return (await c.getNextFrame()).image;
      }();
      final f = '${d.path}/1.pic';
      File(f).writeAsBytesSync((await im.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      return f;
    }

    test('a film frame with depth is Full HD, and people move in it', () async {
      final f = await pic(tmp);
      await saveDeep(f, split());
      final ep = Episode('t', [
        Shot('g001', 'cu', speaker: 'Malli', line: 'Where are we?', ex: {'bg': 'tree_world', 'expr': 'worried', 'pic': {'file': f, 'faces': [face().toJson()], 'move': 'in', 'side': 1, 'people': 1}}),
        Shot('g002', 'cu', speaker: 'Kaakai', line: 'Caw!', ex: {'bg': 'tree_world', 'pic': {'file': f, 'faces': const <Object>[], 'move': 'close', 'side': -1, 'people': 1}}),
      ], const [], cast: CastBook.builtIn());
      final tl = planTimeline(ep.shots, {for (final s in ep.shots) s.id: Wav(Float64List(48000)..fillRange(0, 48000, 0.2), 24000)}), pl = await loadPlaces(Places(), ep.shots);
      final a = await renderFrame(tl, 0.1, pl, cast: ep.cast, fullHd: true), b = await renderFrame(tl, 1.4, pl, cast: ep.cast, fullHd: true);
      expect(a.length, 1920 * 1080 * 4);
      expect(pl.reel.of(ep.shots.first)!.deep!.cut, isNotNull);
      var diff = 0;
      for (var i = 0; i < a.length; i += 400) {
        if ((a[i] - b[i]).abs() > 12) diff++;
      }
      expect(diff, greaterThan(300));
      expect((await renderFrame(tl, tl.shots.last.t0 + 1, pl, cast: ep.cast)).length, 1280 * 720 * 4);
      pl.reel.dispose();
    });

    test('without the networks a picture stays flat, and the reason is told', () async {
      final f = await pic(tmp);
      DeepMaker.testModels = '${tmp.path}/none';
      expect(await DeepMaker.split(f, people: true, faces: [face()]), isFalse);
      expect(DeepMaker.problem, isNotNull);
      expect(await openDeep(f), isNull);
    });

    test('a picture of an earlier episode is used again, and its layers go with it', () async {
      final slot = PictureSlot('say|malli|tree_world|2', 'Malli speaks', 'Malli', ''), d1 = Directory('${tmp.path}/100'), f = await pic(d1);
      await saveDeep(f, split());
      final one = PictureStore(d1, {'say|malli|tree_world|1': ChosenPicture(f, [face()]), 'say|bala|tree_world|1': ChosenPicture(f, const [])});
      await one.save();
      final two = await PictureStore.read(Directory('${tmp.path}/200'));
      final had = await two.before(slot);
      expect(had.length, 1);
      await two.reuse(slot, had.first.$1);
      final mine = two.chosen[slot.key]!.file;
      expect(await openDeep(mine), isNotNull);
      await two.remove(slot.key);
      expect([mine, ...deepFiles(mine)].any((x) => File(x).existsSync()), isFalse);
      expect(File(f).existsSync(), isTrue, reason: 'the earlier episode keeps its own');
    });
  });
}
