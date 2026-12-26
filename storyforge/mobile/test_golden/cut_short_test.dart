import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/ep2.dart';
import 'package:gtest/golden/episode.dart';

void main() {
  test('a Short cut from an episode keeps only its sounds and stays valid', () {
    final ep = ep2Part1();
    expect(ep.check(), isEmpty);
    for (final (a, b) in [(0, 4), (3, 9), (ep.shots.length - 6, ep.shots.length - 1), (5, 5)]) {
      final s = cutForShort(ep, a, b);
      expect(s.shots.map((x) => x.id), ep.shots.sublist(a, b + 1).map((x) => x.id));
      expect(s.check(), isEmpty, reason: 'cut $a-$b');
      final ids = s.shots.map((x) => x.id).toSet();
      for (final e in s.sound) {
        expect(ids.contains(e['shot']), isTrue);
        if (e['to'] != null) expect(ids.contains(e['to']), isTrue);
      }
    }
    // a background sound that spans the cut is kept, trimmed to the Short
    final amb = ep.sound.firstWhere((e) => e['type'] == 'amb' && e['to'] != null && e['to'] != e['shot']);
    final ia = ep.shots.indexWhere((x) => x.id == amb['shot']);
    final ib = ep.shots.indexWhere((x) => x.id == amb['to']);
    if (ib - ia >= 2) {
      final s = cutForShort(ep, ia + 1, ia + 1);
      expect(s.sound.any((e) => e['type'] == 'amb' && e['fx'] == amb['fx']), isTrue);
    }
  });
}
