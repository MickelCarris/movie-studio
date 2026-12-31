// People can come straight at us, not only walk by from the side.
import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/art.dart' show focusMarks;
import 'package:gtest/golden/bgs.dart';
import 'package:gtest/golden/cast.dart';
import 'package:gtest/golden/episode.dart';
import 'package:gtest/golden/film_maker.dart';
import 'package:gtest/golden/planner.dart';

void main() {
  PlanResult plan(String line) => planEpisode(parseScript('TITLE: T\nSCENE 1 - Night. Village square.\n[$line]'), CastBook.builtIn());
  bool toward(String line) => plan(line).episode.shots.any((s) => s.kind == 'walk' && s.ex['toward'] == 1);

  test('the script decides whether they come at us or walk by', () {
    expect(toward('Malli walks towards us'), isTrue);
    expect(toward('Bala runs towards the camera'), isTrue);
    expect(toward('Malli and Bala run away from the tree'), isTrue);
    expect(toward('Malli walks'), isFalse);
    expect(toward('Murugan walks to the tree'), isFalse);
  });

  test('they come nearer from second to second', () async {
    for (final line in ['Malli walks towards us', 'Malli and Bala run away from the tree', 'Grandma walks towards us']) {
      final ep = plan(line).episode, tl = planTimeline(ep.shots, {}), places = Places();
      final pl = await loadPlaces(places, ep.shots), s = tl.shots.firstWhere((s) => s.kind == 'walk');
      var before = 0.0;
      for (final at in const [0.2, 1.1, 2.0]) {
        final f = await renderFrame(tl, s.t0 + at, pl, cast: ep.cast);
        expect(f.length, 1280 * 720 * 4);
        expect(focusMarks.isNotEmpty, isTrue);
        final r = focusMarks.last.$3;
        expect(r, greaterThan(before), reason: '$line at $at');
        before = r;
      }
      places.dispose();
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
