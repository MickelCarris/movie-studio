// Mystery and fear on the stage: what stands behind you, what comes out of the
// tree, doors that open alone. Suspense, never blood or wounds.
import 'dart:math' as math;
import 'dart:ui' show StrokeCap;

import 'art.dart';
import 'cx.dart';
import 'stage_acts.dart' show StageCue;

const uiRound = StrokeCap.round;

typedef _K = Map<String, Object?>;
_K _a(String who, List<_K> keys) => {'who': who, 'keys': keys};
_K _t(String what, double size, List<_K> keys, {bool behind = false}) => {'what': what, 'size': size, if (behind) 'behind': 1, 'keys': keys};
_K _f(String what, double from, double to, {double x = 0, double y = 0, String? at}) => {'what': what, 'from': from, 'to': to, 'x': x, 'y': y, if (at != null) 'at': at};
_K _s(double length, List<_K> actors, {List<_K> things = const [], List<_K> fx = const [], double? zoom}) =>
    {'length': length, 'actors': actors, 'things': things, 'fx': fx, if (zoom != null) 'zoom': zoom};

/// Words that make a scene frightening.
final scaryWords = RegExp(
    r'\b(shadow|dark figure|silhouette|vanish\w*|disappear\w*|whispers?|haunted|horror|scary|creepy|eerie|terrif\w+|ghost\w*|scream\w*|creaks?|darkness|fog|mist|'
    r'by itself|swallow\w*|wraps? around|face in the|staring|footprints?|flicker\w*|shiver\w*|trembl\w*|frightened|terror|nightmare)\b',
    caseSensitive: false);

/// The frightening moment [text] describes, or null.
StageCue? scaryFor(String text, {required List<String> people, required List<String> present, String? place}) {
  final low = text.toLowerCase();
  bool has(String r) => RegExp('\\b(?:$r)\\b').hasMatch(low);
  final one = people.isNotEmpty ? people.first : present.isNotEmpty ? present.first : null;
  final own = people.isNotEmpty ? people.take(2).toList() : present.take(2).toList();

  if (has('fog|mist') && has('rolls?|comes?|fills?|covers?|spreads?|rises?|creeps?|surrounds?|thick')) {
    return StageCue(
        _s(3.6, [
          for (var i = 0; i < own.length; i++)
            _a('AB'[i], [
              {'t': 0, 'x': -60.0 + i * 100, 'face': 0.3},
              {'t': 1.4, 'face': i == 0 ? -0.7 : 0.7, 'expr': 'worried'},
              {'t': 2.6, 'face': i == 0 ? 0.7 : -0.5, 'shake': 1},
            ])
        ], fx: [
          _f('fog', 0, 3.6)
        ], zoom: 1.3),
        own,
        sounds: const [(0, 'wind', 0.8), (0.8, 'glass', 0.5)],
        weather: 'fog');
  }
  // something that is not a person: shadow, figure, stranger
  if (has('shadows?|dark figure|figure|silhouette|someone|something|stranger|dark shape') && !has('no shadow|without a shadow|his shadow|her shadow') && !has('knocks?|knocking')) {
    final behind = has('behind') && one != null;
    if (behind || one != null && has('watch(?:es|ing)?|follows?|moves?|passes|crosses|walks')) {
      return StageCue(
          _s(4.2, [
            _a('A', [
              {'t': 0, 'x': -20, 'face': 0.2, 'expr': 'blank'},
              {'t': 1.5, 'expr': 'worried', 'look_up': 0.1},
              {'t': 2.5, 'face': behind ? -0.7 : 0.8, 'expr': 'worried'},
              {'t': 3.0, 'expr': 'surprised', 'mouth': 0.35, 'shake': 1.5, 'front': [8, 56]},
            ])
          ], things: [
            _t('dark figure', 300, [
              if (behind) {'t': 0, 'x': 260, 'open': 0},
              if (behind) {'t': 1.4, 'x': 125, 'open': 0},
              if (behind) {'t': 2.2, 'x': 95, 'open': 1},
              if (behind) {'t': 2.75, 'x': 95, 'open': 1},
              if (behind) {'t': 2.85, 'x': 95, 'hide': 1},
              if (!behind) {'t': 0, 'x': -330, 'open': 0},
              if (!behind) {'t': 4.2, 'x': 330, 'open': 0.6},
            ], behind: true)
          ], fx: [
            _f('gloom', 0, 4.2)
          ], zoom: 1.75),
          [one],
          sounds: const [(0, 'pulse', 0.9), (0.6, 'whispers', 0.6), (2.75, 'sting', 0.9)]);
    }
    if (has('stands?|appears?|waits?|there|watches|stares?|comes?|at the')) {
      return StageCue(
          _s(3.8, const [], things: [
            _t('dark figure', 300, [{'t': 0, 'x': 0, 'open': 0}, {'t': 1.6, 'open': 0}, {'t': 2.4, 'x': 0, 'open': 1}, {'t': 3.8, 'x': 0, 'open': 1}])
          ], fx: [
            _f('fog', 0, 3.8),
            _f('gloom', 0, 3.8)
          ], zoom: 1.35),
          const [],
          sounds: const [(0, 'pulse', 0.8), (1.7, 'cluster', 0.7)]);
    }
  }
  if (has('hands?|arms?|branch(?:es)?|claws?') && has('tree|bark|ground|dark|darkness|wall|trunk') && has('comes?|reach(?:es)?|grabs?|bursts?|shoots?|pulls?') && !has('holds?')) {
    if (one == null || people.isEmpty && !has('comes?|reach(?:es)?')) return null;
    final grab = has('grabs?|pulls?|catch(?:es)?|takes?');
    return StageCue(
        _s(4.0, [
          _a('A', [
            {'t': 0, 'x': -90, 'face': 0.7, 'expr': 'worried'},
            {'t': 1.5, 'face': 0.8, 'expr': 'surprised', 'mouth': 0.3},
            if (grab) {'t': 1.9, 'x': -90, 'mouth': 0.9, 'lean': -8, 'front': [20, 84], 'back': [-22, 80]},
            if (grab) {'t': 2.4, 'x': -40, 'lean': -20},
            if (grab) {'t': 2.9, 'x': -48, 'lean': -14},
            if (grab) {'t': 3.8, 'x': 60, 'lean': -24, 'shake': 2},
            if (!grab) {'t': 2.2, 'x': -130, 'mouth': 0.9, 'front': [16, 70], 'back': [10, 66], 'lean': -10, 'shake': 2},
          ])
        ], things: [
          _t('root hand', 300, [
            {'t': 0, 'x': 235, 'y': 118, 'open': 0},
            {'t': 0.8, 'x': 235, 'open': 0.12},
            {'t': 1.3, 'x': 235, 'open': 0.3},
            {'t': 1.8, 'x': 235, 'open': grab ? 0.86 : 0.7},
            if (grab) {'t': 2.4, 'x': 235, 'open': 0.72},
            if (grab) {'t': 2.9, 'x': 235, 'open': 0.75},
            {'t': 3.8, 'x': 235, 'open': grab ? 0.36 : 0.8},
          ])
        ], fx: [
          _f('gloom', 0, 4.0),
          _f('dust', 0.9, 2.2, x: 235, y: 90)
        ], zoom: 1.45),
        [one],
        sounds: const [(0, 'pulse', 0.8), (0.8, 'creak', 0.9), (1.75, 'sting', 1.0), (2.4, 'rustle', 0.8)]);
  }
  if (has('roots?|vines?|creepers?|branches') && has('wraps?|crawls?|coils?|climbs?|grabs?|hold|holds|catch(?:es)?|creeps?|moves?')) {
    if (one == null) return null;
    return StageCue(
        _s(4.0, [
          _a('A', [
            {'t': 0, 'x': 0, 'face': 0.3},
            {'t': 1.2, 'look_up': -0.9, 'expr': 'worried'},
            {'t': 1.8, 'expr': 'surprised', 'mouth': 0.8, 'front': [18, 74], 'back': [-20, 70]},
            {'t': 2.3, 'lean': 7},
            {'t': 2.7, 'lean': -7},
            {'t': 3.1, 'lean': 6, 'shake': 2},
            {'t': 3.6, 'lean': -4},
          ])
        ], things: [
          _t('roots', 150, [{'t': 0, 'x': 0, 'open': 0}, {'t': 0.5, 'open': 0.1}, {'t': 2.6, 'x': 0, 'open': 1}])
        ], fx: [
          _f('gloom', 0, 4.0)
        ], zoom: 1.95),
        [one],
        sounds: const [(0, 'pulse', 0.8), (0.4, 'creak', 0.8), (1.4, 'rustle', 1.0), (1.8, 'sting', 0.6)]);
  }
  if (has('face') && has('bark|tree|trunk|wall|window|dark|darkness') && has('appears?|comes?|opens?|looks?|smiles?|watch(?:es)?|forms?')) {
    return StageCue(
        _s(4.2, [
          if (one != null)
            _a('A', [
              {'t': 0, 'x': -190, 'face': 0.7, 'expr': 'worried'},
              {'t': 2.0, 'expr': 'surprised', 'mouth': 0.5},
              {'t': 2.6, 'x': -225, 'shake': 2, 'front': [8, 60], 'back': [4, 56]},
            ])
        ], things: [
          _t('bark face', 235, [{'t': 0, 'x': 60, 'y': 215, 'open': 0}, {'t': 0.8, 'open': 0}, {'t': 2.4, 'open': 0.75}, {'t': 4.0, 'open': 1}], behind: true)
        ], fx: [
          _f('gloom', 0, 4.2)
        ], zoom: 1.35),
        [if (one != null) one],
        sounds: const [(0, 'drone', 0.8), (0.8, 'creak', 1.0), (2.2, 'sting', 0.8), (2.6, 'whispers', 0.8)]);
  }
  if (people.isNotEmpty && has('vanish(?:es|ed)?|disappears?|fades? away|is gone|swallow(?:s|ed)?')) {
    final into = has('tree|bark|trunk');
    final other = present.where((n) => n != people.first).firstOrNull ?? (people.length > 1 ? people[1] : null);
    return StageCue(
        _s(4.0, [
          _a('A', [
            {'t': 0, 'x': 45, 'face': -0.3, 'fade': 0},
            {'t': 1.0, 'expr': 'surprised', 'mouth': 0.5, 'fade': 0},
            {'t': 2.0, 'fade': 1, 'x': into ? 90 : 45, 'front': [18, 72]},
          ]),
          if (other != null)
            _a('B', [
              {'t': 0, 'x': -90, 'face': -0.4},
              {'t': 2.2, 'face': 0.8, 'expr': 'blank'},
              {'t': 2.7, 'expr': 'surprised', 'mouth': 0.8},
              {'t': 3.3, 'x': -70, 'face': 0.8, 'front': [22, 62], 'expr': 'worried', 'mouth': 0.6},
            ])
        ], fx: [
          _f('smoke', 1.0, 2.7, x: 45, y: 60),
          _f('gloom', 0, 4.0)
        ], zoom: 1.8),
        [people.first, if (other != null) other],
        sounds: const [(0, 'pulse', 0.6), (1.0, 'whoosh', 0.7), (1.3, 'glass', 0.8), (2.7, 'sting', 0.7)]);
  }
  if (has('door') && has('by itself|on its own|slowly opens|creaks?|creaking') && !has('tree door')) {
    return StageCue(
        _s(4.0, [
          if (one != null)
            _a('A', [
              {'t': 0, 'x': -170, 'face': -0.2},
              {'t': 1.1, 'face': 0.8, 'expr': 'worried'},
              {'t': 2.8, 'expr': 'surprised', 'mouth': 0.3, 'shake': 1.5, 'x': -190, 'front': [8, 56]},
            ])
        ], things: [
          _t('door', 270, [{'t': 0, 'x': 70, 'open': 0}, {'t': 0.8, 'open': 0}, {'t': 3.4, 'open': 1}], behind: true)
        ], fx: [
          _f('gloom', 0, 4.0)
        ], zoom: 1.55),
        [if (one != null) one],
        sounds: const [(0, 'pulse', 0.6), (0.8, 'creak', 1.0), (1.8, 'creak', 0.9), (2.9, 'whispers', 0.6)]);
  }
  if (has('knocks?|knocking|bangs?') && has('door') && people.isEmpty) {
    return StageCue(
        _s(3.6, [
          if (one != null)
            _a('A', [
              {'t': 0, 'x': -150, 'face': -0.1},
              {'t': 0.65, 'expr': 'surprised', 'y': 10, 'face': 0.8},
              {'t': 0.9, 'y': 0, 'expr': 'worried'},
              {'t': 2.6, 'x': -175, 'shake': 1.5, 'front': [8, 56]},
            ])
        ], things: [
          _t('door', 270, [
            {'t': 0, 'x': 80, 'open': 0},
            for (final k in const [0.5, 0.9, 1.3, 2.3, 2.7]) ...[{'t': k, 'x': 80}, {'t': k + 0.05, 'x': 85}, {'t': k + 0.12, 'x': 80}],
          ], behind: true)
        ], fx: [
          _f('gloom', 0, 3.6)
        ], zoom: 1.6),
        [if (one != null) one],
        sounds: const [(0.5, 'thud', 0.9), (0.9, 'thud', 0.9), (1.3, 'thud', 1.0), (2.3, 'thud', 1.0), (2.7, 'thud', 1.0)]);
  }
  if (has('flickers?|flickering')) {
    return StageCue(
        _s(3.6, [
          for (var i = 0; i < own.length; i++)
            _a('AB'[i], [
              {'t': 0, 'x': i == 0 ? -120 : 120, 'face': i == 0 ? 0.6 : -0.6},
              {'t': 1.0, 'look_up': 0.4, 'expr': 'worried'},
              {'t': 2.4, 'face': i == 0 ? -0.7 : 0.7, 'expr': 'worried', 'shake': 1},
            ])
        ], things: [
          _t('lamp', 46, [for (var i = 0; i < 15; i++) {'t': i * 0.25, 'x': 0, 'y': 8, 'open': const [1.0, 0.9, 0.25, 1.0, 0.1, 0.8, 0.15, 0.95, 0.05, 0.6, 0.1, 1.0, 0.3, 0.05, 0.8][i]}])
        ], fx: [
          for (final (a, b) in const [(0.45, 0.65), (0.95, 1.1), (1.45, 1.65), (1.95, 2.2), (2.45, 2.65), (3.15, 3.4)]) _f('dark', a, b),
        ]),
        own,
        sounds: const [(0, 'pulse', 0.6), (0.4, 'crackle', 0.8), (1.9, 'crackle', 0.8), (2.4, 'cluster', 0.4)]);
  }
  if (has('swing|rocking chair|chair|cradle') && has('by itself|on its own|alone|slowly')) {
    return StageCue(
        _s(4.0, [
          if (one != null)
            _a('A', [
              {'t': 0, 'x': -210, 'way': 'walk', 'face': 1},
              {'t': 1.3, 'x': -150, 'way': 'stand', 'face': 0.8, 'expr': 'worried'},
              {'t': 2.8, 'expr': 'surprised', 'shake': 1.5, 'mouth': 0.3},
            ])
        ], things: [
          _t('swing', 260, [{'t': 0, 'x': 90}], behind: true)
        ], fx: [
          _f('gloom', 0, 4.0)
        ], zoom: 1.55),
        [if (one != null) one],
        sounds: const [(0, 'creak', 0.6), (1.4, 'creak', 0.6), (2.8, 'creak', 0.6), (0, 'pulse', 0.5)]);
  }
  if (has('footprints?|footsteps')) {
    return StageCue(
        _s(4.0, [
          if (one != null)
            _a('A', [
              {'t': 0, 'x': -200, 'face': 0.7, 'look_up': -0.7, 'expr': 'blank'},
              {'t': 2.0, 'expr': 'worried'},
              {'t': 3.0, 'expr': 'surprised', 'mouth': 0.5, 'x': -225, 'shake': 1.5},
            ])
        ], things: [
          _t('footprints', 330, [{'t': 0, 'x': 40, 'y': -6, 'open': 0}, {'t': 0.4, 'open': 0}, {'t': 3.2, 'open': 1}], behind: true)
        ], fx: [
          _f('gloom', 0, 4.0)
        ], zoom: 1.6),
        [if (one != null) one],
        sounds: const [(0.4, 'step', 0.6), (0.9, 'step', 0.6), (1.4, 'step', 0.7), (1.9, 'step', 0.8), (2.4, 'step', 0.9), (2.9, 'sting', 0.6)]);
  }
  if (has('whispers?|voices?|calls? (?:his|her|out)') && (people.isEmpty && has('tree|voices?|dark|wind') || has('hears?|listens?'))) {
    if (one == null) return null;
    return StageCue(
        _s(3.8, [
          _a('A', [
            {'t': 0, 'x': 0, 'face': 0, 'expr': 'blank'},
            {'t': 0.8, 'face': -0.8, 'expr': 'worried'},
            {'t': 1.7, 'face': 0.8},
            {'t': 2.4, 'face': 0.1, 'front': [15, 80], 'back': [-15, 80], 'eyes': 0.9, 'shake': 1.5},
          ])
        ], fx: [
          _f('gloom', 0, 3.8),
          _f('wisps', 0.2, 3.8, at: 'A.head')
        ], zoom: 2.1),
        [one],
        sounds: const [(0, 'whispers', 1.0), (1.2, 'whispers', 1.0), (2.4, 'whispers', 1.0), (0, 'pulse', 0.5)]);
  }
  if (people.isNotEmpty && has('touch(?:es)?|presses|lays|puts') && has('bark|tree|trunk') && (has('hand|palm|touch(?:es)?'))) {
    return StageCue(
        _s(3.8, [
          _a('A', [
            {'t': 0, 'x': -170, 'way': 'walk', 'face': 1, 'expr': 'blank'},
            {'t': 1.1, 'x': -40, 'way': 'stand', 'face': 0.7},
            {'t': 1.9, 'front': [25, 66], 'face': 0.7},
            {'t': 2.6, 'front': [25, 66], 'expr': 'surprised', 'mouth': 0.3},
            {'t': 3.4, 'front': [25, 66], 'shake': 1},
          ])
        ], things: [
          _t('tree heart', 150, [{'t': 0, 'x': 24, 'y': 138, 'open': 0}, {'t': 1.9, 'open': 0}, {'t': 2.8, 'open': 1}], behind: true)
        ], zoom: 1.9),
        [people.first],
        sounds: const [(1.9, 'shimmer', 0.7), (1.9, 'pulse', 1.0)]);
  }
  if (has('tree|bark|trunk') && has('breathes?|breathing|heartbeat|heart beats?|pulses?|beats? like')) {
    return StageCue(
        _s(4.0, [
          for (var i = 0; i < own.length; i++)
            _a('AB'[i], [
              {'t': 0, 'x': -190.0 + i * 85, 'face': 0.6},
              {'t': 1.6, 'expr': 'worried', 'look_up': 0.5},
              {'t': 2.8, 'x': -205.0 + i * 85, 'expr': 'surprised', 'shake': 1},
            ])
        ], things: [
          _t('tree heart', 330, [{'t': 0, 'x': 40, 'y': 225, 'open': 0.2}, {'t': 2.0, 'open': 1}], behind: true)
        ], fx: [
          _f('gloom', 0, 4.0)
        ], zoom: 1.3),
        own,
        sounds: const [(0, 'pulse', 1.0), (0.3, 'wind', 0.6), (2.0, 'creak', 0.6)]);
  }
  if (people.isNotEmpty && has('mirror') && has('reflection|smiles?|looks?|sees?|stares?|moves?|waves?')) {
    final smile = has('smil\w+|grins?|laughs?');
    return StageCue(
        _s(4.2, [
          _a('B', [
            {'t': 0, 'x': 70, 'y': 26, 'face': -0.35, 'expr': 'blank', 'eyes': 0.001},
            {'t': 2.0, 'expr': 'blank', 'face': -0.35},
            {'t': 2.3, 'expr': smile ? 'smug' : 'blank', 'face': -0.1, 'mouth': smile ? 0.06 : 0},
            {'t': 3.2, if (has('waves?|moves?')) 'front': [14, 88], 'expr': smile ? 'smug' : 'blank'},
          ]),
          _a('A', [
            {'t': 0, 'x': -75, 'face': 0.7, 'expr': 'blank'},
            {'t': 2.6, 'expr': 'worried'},
            {'t': 3.1, 'x': -100, 'expr': 'surprised', 'mouth': 0.7, 'shake': 1.5, 'back': [6, 58]},
          ])
        ], things: [
          _t('mirror', 270, [{'t': 0, 'x': 70, 'y': 8}], behind: true)
        ], fx: [
          _f('gloom', 0, 4.2)
        ], zoom: 1.85),
        [people.first, people.first],
        sounds: const [(0, 'drone', 0.6), (2.2, 'glass', 0.8), (2.9, 'sting', 0.8)]);
  }
  if (people.isNotEmpty && has('turns?') && has('around|back|round') && has('slowly')) {
    return StageCue(
        _s(3.4, [
          _a('A', [
            {'t': 0, 'x': 0, 'way': 'back'},
            {'t': 1.5, 'way': 'stand', 'face': -1, 'expr': 'blank'},
            {'t': 2.2, 'face': 0, 'expr': 'blank'},
            {'t': 2.5, 'expr': has('smil\w+') ? 'smug' : 'worried'},
          ])
        ], zoom: 2.2),
        [people.first],
        sounds: const [(0, 'pulse', 0.8), (1.4, 'cluster', 0.5)]);
  }
  if (people.isNotEmpty && has('blanket|bed ?sheet') && has('hides?|under|covers?|pulls?')) {
    return StageCue(
        _s(3.6, [
          _a('A', [
            {'t': 0, 'x': 0, 'way': 'kneel', 'expr': 'worried', 'shake': 1},
            {'t': 1.2, 'way': 'kneel', 'shake': 2, 'front': [8, 60], 'back': [-8, 60]},
            {'t': 2.6, 'way': 'kneel', 'expr': 'surprised'},
          ])
        ], things: [
          _t('blanket', 175, [{'t': 0, 'x': 0, 'open': 0}, {'t': 0.3, 'open': 0.2}, {'t': 1.0, 'open': 1}, {'t': 2.4, 'open': 1}, {'t': 2.9, 'open': 0.72}])
        ], fx: [
          _f('gloom', 0, 3.6)
        ], zoom: 2.1),
        [people.first],
        sounds: const [(0.2, 'rustle', 0.9), (0.8, 'pulse', 0.9)]);
  }
  if (people.isNotEmpty && has('stares?|staring') && (has('without blinking|wall|nothing|empty|blankly|darkness'))) {
    return StageCue(
        _s(3.8, [
          _a('A', [
            {'t': 0, 'x': 0, 'face': 0, 'expr': 'blank', 'eyes': 0.001},
            {'t': 2.6, 'expr': 'blank', 'eyes': 0.001},
            {'t': 3.2, 'expr': 'smug', 'eyes': 0.001},
          ])
        ], fx: [
          _f('gloom', 0, 3.8)
        ], zoom: 2.25),
        [people.first],
        sounds: const [(0, 'drone', 0.7), (2.6, 'cluster', 0.6)]);
  }
  return null;
}

const scaryThings = {'dark figure', 'root hand', 'roots', 'bark face', 'door', 'swing', 'footprints', 'blanket', 'mirror', 'tree heart'};

double _r(int i, int k) {
  final v = math.sin(i * 127.1 + k * 311.7) * 43758.5453;
  return v - v.floorToDouble();
}

/// A gnarled root through [p], thick at the start; lit along its upper edge.
void _root(Cx c, List<(double, double)> p, double w, {double from = 1, double to = 0.25}) {
  const bark = C3(0.34, 0.2, 0.1);
  final n = p.length;
  for (final (grow, m, dy) in const [(5.0, 0.28, 0.0), (0.0, 1.0, 0.0), (-0.55, 1.75, -0.22)]) {
    final k = inAir(bark * m);
    c.setRgba(math.min(1, k.r), math.min(1, k.g), math.min(1, k.b), 1);
    c.setLineCap(uiRound);
    for (var i = 0; i + 1 < n; i++) {
      final q = i / (n - 1), ww = w * (from + (to - from) * q);
      c.setLineWidth(math.max(0.8, grow > 0 ? ww + grow : grow == 0 ? ww : ww * 0.24));
      c.moveTo(p[i].$1, p[i].$2 + dy * ww);
      c.lineTo(p[i + 1].$1, p[i + 1].$2 + dy * ww);
      c.stroke();
    }
  }
}

/// Draws one of [scaryThings] at (0, 0), foot or middle there. False: not known.
bool scaryThing(Cx c, String what, double s, double t, double open) {
  switch (what) {
    case 'dark figure':
      // tall, too thin, without a face; at last two pale eyes
      final sway = 3 * math.sin(t * 0.9);
      glow(c, 0, -s * 0.5, s * 0.75, const C3(0.02, 0.02, 0.06), 0.55);
      for (final (g, a) in const [(1.16, 0.18), (1.08, 0.3), (1.0, 0.94)]) {
        // it has no feet: below the knees it is only darkness
        void dark() => c.setSource(LinearGradient(0, -s * 0.42, 0, -s * 0.02)
          ..stopRgba(0, 0.012, 0.012, 0.03, a)
          ..stopRgba(1, 0.012, 0.012, 0.03, 0));
        dark();
        c.newPath();
        c.moveTo(-s * 0.13 * g, 0);
        c.curveTo(-s * 0.15 * g, -s * 0.3, -s * 0.17 * g + sway, -s * 0.62, -s * 0.12 * g + sway, -s * 0.74);
        c.curveTo(-s * 0.06 * g + sway, -s * 0.79, -s * 0.045 * g + sway, -s * 0.79, -s * 0.045 * g + sway, -s * 0.8);
        c.curveTo(-s * 0.12 * g + sway * 1.4, -s * 0.87, -s * 0.09 * g + sway * 1.4, -s * 1.02 * g, sway * 1.4, -s * 1.02 * g);
        c.curveTo(s * 0.09 * g + sway * 1.4, -s * 1.02 * g, s * 0.12 * g + sway * 1.4, -s * 0.87, s * 0.045 * g + sway, -s * 0.8);
        c.curveTo(s * 0.045 * g + sway, -s * 0.79, s * 0.06 * g + sway, -s * 0.79, s * 0.12 * g + sway, -s * 0.74);
        c.curveTo(s * 0.17 * g + sway, -s * 0.62, s * 0.15 * g, -s * 0.3, s * 0.13 * g, 0);
        c.closePath();
        c.fill();
        for (final d in const [-1.0, 1.0]) {
          // arms that reach below the knees
          c.setLineWidth(s * 0.034 * g);
          c.setLineCap(uiRound);
          c.moveTo(d * s * 0.115 + sway, -s * 0.71);
          c.curveTo(d * s * 0.2 + sway, -s * 0.55, d * s * 0.19, -s * 0.35, d * s * 0.165, -s * 0.2);
          c.stroke();
        }
      }
      if (open > 0.02) {
        for (final d in const [-1.0, 1.0]) {
          final x = d * s * 0.03 + sway * 1.4, y = -s * 0.925;
          glow(c, x, y, s * 0.05 * open, const C3(0.85, 0.95, 1), 0.7 * open);
          c.setRgba(0.92, 0.98, 1, open);
          ell(c, x, y, s * 0.011, s * 0.011 * open);
          c.fill();
        }
      }
    case 'root hand':
      // a hand of roots reaching to the left; open: how far out and spread
      if (open <= 0.01) return true;
      // the bark is torn open where it comes from
      final torn = (open / 0.12).clamp(0.0, 1.0);
      for (final (g, k) in const [(1.35, C3(0.2, 0.11, 0.05)), (1.0, C3(0.02, 0.01, 0.01))]) {
        final q = inAir(k);
        c.setRgba(q.r, q.g, q.b, 1);
        c.newPath();
        for (var i = 0; i < 16; i++) {
          final a = i * math.pi / 8, r = (0.8 + 0.4 * _r(i, 5)) * g * torn;
          i == 0 ? c.moveTo(math.cos(a) * s * 0.1 * r, math.sin(a) * s * 0.17 * r) : c.lineTo(math.cos(a) * s * 0.1 * r, math.sin(a) * s * 0.17 * r);
        }
        c.closePath();
        c.fill();
      }
      final l = s * open, wx = -l, wy = math.sin(t * 3) * 3;
      _root(c, [for (var i = 0; i <= 14; i++) (-l * i / 14, math.sin(i * 0.9 + 1) * s * 0.03 * (1 - i / 20) + wy * i / 14)], s * 0.12, to: 0.62);
      for (var f = 0; f < 5; f++) {
        final a = math.pi + (f - 2) * (0.16 + 0.24 * open), ln = s * const [0.24, 0.33, 0.37, 0.32, 0.24][f] * (0.55 + 0.45 * open);
        final bend = (f - 2) * -0.34 * open + 0.2 * math.sin(t * 4 + f) * 0.3;
        final pts = <(double, double)>[];
        for (var i = 0; i <= 7; i++) {
          final q = i / 7;
          pts.add((wx + math.cos(a + bend * q) * ln * q + _r(f, i) * 3, wy + math.sin(a + bend * q) * ln * q + (_r(i, f) - 0.5) * 5));
        }
        _root(c, pts, s * 0.052, to: 0.16);
      }
    case 'roots':
      // up around the legs, one coil after the other
      for (var r = 0; r < 3; r++) {
        final d = r.isEven ? 1.0 : -1.0, pts = <(double, double)>[], end = open * 34;
        for (var i = 0; i <= end; i++) {
          final q = i / 34;
          if (q < 0.3) {
            pts.add((d * s * (1.5 - q / 0.3 * 1.25), -2 - r * 3 + math.sin(i * 1.1 + r) * 4));
          } else {
            final p = (q - 0.3) / 0.7, a = p * math.pi * (3.2 + r * 0.5);
            pts.add((d * math.cos(a) * s * (0.27 - 0.05 * p + 0.06 * _r(i ~/ 5, r)), -s * (0.04 + 0.62 * p + 0.05 * _r(i ~/ 6, r + 3)) - r * 7 + math.sin(a) * s * 0.03));
          }
        }
        if (pts.length > 1) _root(c, pts, s * 0.075, to: 0.3 + 0.5 * (1 - open));
      }
    case 'bark face':
      // hollows deepen in the wood until they are eyes and a mouth
      if (open <= 0.01) return true;
      void hollow(double x, double y, double w, double h, double turn) {
        c.save();
        c.translate(x * s, y * s);
        c.rotate(turn);
        for (final (g, a) in const [(1.5, 0.18), (1.25, 0.32), (1.0, 0.85)]) {
          c.setRgba(0.05, 0.02, 0.01, a * open);
          c.newPath();
          c.moveTo(-w * s * g, 0);
          c.curveTo(-w * s * 0.5 * g, -h * s * g * 1.1, w * s * 0.6 * g, -h * s * g, w * s * g, h * s * 0.1);
          c.curveTo(w * s * 0.5 * g, h * s * g, -w * s * 0.6 * g, h * s * g * 0.9, -w * s * g, 0);
          c.closePath();
          c.fill();
        }
        c.restore();
      }

      hollow(-0.24, -0.16, 0.15, 0.085, 0.24);
      hollow(0.24, -0.16, 0.15, 0.085, -0.24);
      hollow(0, 0.27, 0.27 + 0.05 * math.sin(t * 1.6), 0.05 + 0.1 * math.max(0, open - 0.5), 0);
      for (final d in const [-1.0, 1.0]) {
        // embers of sap deep in the eyes, following slowly
        final x = d * 0.24 * s + 7 * math.sin(t * 0.8), g = math.max(0.0, open - 0.35) / 0.65;
        glow(c, x, -0.155 * s, s * 0.12 * g + 0.1, const C3(1, 0.62, 0.15), g);
        glow(c, x, -0.155 * s, s * 0.26 * g + 0.1, const C3(1, 0.5, 0.1), 0.35 * g);
        c.setRgba(1, 0.86, 0.45, g);
        ell(c, x, -0.155 * s, s * 0.024, s * 0.03);
        c.fill();
        // the brow: a ridge of bark
        _root(c, [for (var i = 0; i <= 6; i++) (d * s * (0.06 + 0.065 * i), -s * (0.235 + 0.02 * math.sin(i * 0.6)) + d * d * i * s * 0.008)], s * 0.055 * open, to: 0.3);
      }
      _root(c, [(0, -0.12 * s), (-0.02 * s, 0.0), (0.02 * s, 0.08 * s), (0.055 * s, 0.13 * s)], s * 0.06 * open, to: 0.9);
    case 'door':
      final w = s * 0.46;
      c.rectangle(-w * 0.62, -s * 1.05, w * 1.24, s * 1.05);
      fillStroke(c, inAir(const C3(0.36, 0.21, 0.11)), lw: 2);
      c.rectangle(-w * 0.5, -s * 0.98, w, s * 0.98);
      c.setRgba(0.008, 0.008, 0.02, 1);
      c.fill();
      if (open > 0.4) {
        // cold air, and the feeling that something looks out
        glow(c, 0, -s * 0.45, s * 0.4, const C3(0.3, 0.42, 0.7), 0.22 * open);
      }
      final dw = w * (1 - 0.86 * open), lift = s * 0.05 * open;
      c.newPath();
      c.moveTo(-w * 0.5, -s * 0.98);
      c.lineTo(-w * 0.5 + dw, -s * 0.98 - lift);
      c.lineTo(-w * 0.5 + dw, lift * 0.8);
      c.lineTo(-w * 0.5, 0);
      c.closePath();
      fillStroke(c, inAir(const C3(0.5, 0.3, 0.16) * (1 - 0.35 * open)), lw: 2);
      for (var i = 0; i < 6; i++) {
        final k = inAir(const C3(0.22, 0.12, 0.06));
        c.setRgba(k.r, k.g, k.b, 0.8);
        c.setLineWidth(i.isEven ? 2.2 : 1.1);
        final x = -w * 0.5 + dw * (i + 0.7) / 6.4;
        c.moveTo(x, -s * 0.97);
        c.lineTo(x, -s * 0.01);
        c.stroke();
      }
      for (final y in const [-0.8, -0.2]) {
        c.rectangle(-w * 0.5, y * s, dw, s * 0.045);
        fillStroke(c, inAir(const C3(0.3, 0.29, 0.3)), lw: 1);
      }
      ell(c, -w * 0.5 + dw * 0.86, -s * 0.47, s * 0.02, s * 0.028);
      fillStroke(c, inAir(const C3(0.8, 0.62, 0.28)), lw: 1);
    case 'swing':
      final a = 0.34 * math.sin(t * 1.9), k = inAir(const C3(0.42, 0.26, 0.14));
      for (final x in const [-0.42, 0.42]) {
        c.setRgba(k.r, k.g, k.b, 1);
        c.setLineWidth(s * 0.035);
        c.moveTo(x * s, 0);
        c.lineTo(x * s * 0.86, -s);
        c.stroke();
      }
      c.setLineWidth(s * 0.04);
      c.moveTo(-s * 0.42, -s * 0.98);
      c.lineTo(s * 0.42, -s * 0.98);
      c.stroke();
      c.save();
      c.translate(0, -s * 0.97);
      c.rotate(a);
      final rope = inAir(const C3(0.72, 0.58, 0.38));
      for (final x in const [-0.13, 0.13]) {
        c.setRgba(rope.r, rope.g, rope.b, 1);
        c.setLineWidth(3);
        c.moveTo(x * s, 0);
        c.lineTo(x * s, s * 0.72);
        c.stroke();
      }
      c.rectangle(-s * 0.17, s * 0.71, s * 0.34, s * 0.03);
      fillStroke(c, inAir(const C3(0.6, 0.4, 0.22)), lw: 1.5);
      c.restore();
    case 'footprints':
      final n = (open * 9).ceil();
      for (var i = 0; i < n; i++) {
        final q = i / 8, age = (open * 9 - i).clamp(0.0, 1.0), k = 0.55 + 0.45 * (1 - q), side = i.isEven ? -1.0 : 1.0;
        c.save();
        c.translate(s * (0.5 - q) , -s * 0.05 * q + side * s * 0.02);
        c.scale(1, 0.45);
        c.rotate(-math.pi / 2 - 0.1);
        final wet = inAir(const C3(0.1, 0.07, 0.08));
        c.setRgba(wet.r, wet.g, wet.b, 0.8 * age);
        ell(c, 0, s * 0.035 * k, s * 0.018 * k, s * 0.026 * k);
        c.fill();
        ell(c, side * s * 0.003, -s * 0.012 * k, s * 0.025 * k, s * 0.03 * k);
        c.fill();
        for (var j = 0; j < 5; j++) {
          ell(c, (j - 2) * s * 0.0115 * k, -s * (0.052 - 0.003 * (j - 2).abs()) * k, s * 0.0062 * k, s * 0.009 * k);
          c.fill();
        }
        c.restore();
      }
    case 'mirror':
      c.rectangle(-s * 0.27, -s, s * 0.54, s);
      fillStroke(c, inAir(const C3(0.45, 0.27, 0.13)), lw: 2.5);
      c.rectangle(-s * 0.23, -s * 0.965, s * 0.46, s * 0.93);
      c.setSource(LinearGradient(-s * 0.23, -s, s * 0.23, 0)
        ..stopRgba(0, 0.42, 0.5, 0.6, 1)
        ..stopRgba(1, 0.13, 0.17, 0.25, 1));
      c.fill();
      for (final x in const [-0.12, 0.02]) {
        c.newPath();
        c.moveTo(x * s, -s * 0.965);
        c.lineTo((x + 0.06) * s, -s * 0.965);
        c.lineTo((x - 0.08) * s, -s * 0.035);
        c.lineTo((x - 0.14) * s, -s * 0.035);
        c.closePath();
        c.setRgba(1, 1, 1, 0.08);
        c.fill();
      }
    case 'tree heart':
      // light under the bark, beating: twice, then a rest
      final q = (t * 1.05) % 1, beat = math.exp(-q * 9) + 0.7 * math.exp(-math.pow((q - 0.28) * 9, 2).toDouble());
      glow(c, 0, 0, s * (0.75 + 0.25 * beat), const C3(1, 0.66, 0.2), open * (0.3 + 0.5 * beat));
      for (var i = 0; i < 9; i++) {
        final a = i * 0.7 + 0.2, l = s * (0.35 + 0.35 * _r(i, 1)) * open;
        c.setRgba(1, 0.86, 0.45, open * (0.35 + 0.6 * beat));
        c.setLineWidth(s * 0.012 * (1 + beat));
        c.moveTo(0, 0);
        c.curveTo(math.cos(a) * l * 0.4 + 8, math.sin(a) * l * 0.4, math.cos(a + 0.3) * l * 0.7, math.sin(a + 0.3) * l * 0.7, math.cos(a) * l, math.sin(a) * l);
        c.stroke();
      }
    case 'blanket':
      if (open <= 0.02) return true;
      final top = -s * 0.98 * open, k = const C3(0.42, 0.24, 0.42), a = inAir(k * 1.35), b = inAir(k * 0.5);
      final shiver = 1.6 * math.sin(t * 31);
      c.newPath();
      c.moveTo(-s * 0.46, 3);
      c.curveTo(-s * 0.44 + shiver, top * 0.42, -s * 0.24 + shiver, top * 0.62, -s * 0.2 + shiver, top * 0.8);
      c.curveTo(-s * 0.16 + shiver, top * 1.02, s * 0.16 + shiver, top * 1.02, s * 0.2 + shiver, top * 0.8);
      c.curveTo(s * 0.24 + shiver, top * 0.62, s * 0.44 + shiver, top * 0.42, s * 0.46, 3);
      c.closePath();
      c.setSource(LinearGradient(-s * 0.5, top, s * 0.5, 0)
        ..stopRgba(0, a.r, a.g, a.b, 1)
        ..stopRgba(1, b.r, b.g, b.b, 1));
      c.fill();
      for (var i = -3; i <= 3; i++) {
        fold(c, i * s * 0.05 + shiver, top * (0.8 - i.abs() * 0.08), i * s * 0.085, top * 0.4, i * s * 0.13, 0, s * 0.02, a: 0.3);
      }
    default:
      return false;
  }
  return true;
}
