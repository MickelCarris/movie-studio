// 2.5D: painted places come in layers that keep their size in memory, and the
// old flat places are still there when asked for.
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/rich_places.dart';
import 'package:gtest/golden/scenes.dart';

void main() {
  test('the background moves by itself, and every place can be painted both ways', () async {
    const still = Shot('a', 'talk', dur: 4, ex: {'place': 'square', 'who': <String>[]});
    final tl = planTimeline([still], {});
    final places = Places();
    final pl = await loadPlaces(places, [still]);
    final a = await renderFrame(tl, 0.5, pl, cast: CastBook.builtIn()), b = await renderFrame(tl, 3.5, pl, cast: CastBook.builtIn());
    var moved = 0;
    for (var i = 0; i < 1280 * 200 * 4; i += 4) {
      if ((a[i] - b[i]).abs() > 2) moved++;
    }
    expect(moved, greaterThan(5000));
    for (final flat in [false, true]) {
      richPlaces = !flat;
      for (final n in richPlaceNames) {
        final img = await places.get(n);
        expect(img.width, 1920);
      }
    }
    richPlaces = true;
    places.dispose();
  }, timeout: const Timeout(Duration(minutes: 3)));
}
