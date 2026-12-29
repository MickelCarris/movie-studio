// What the app can act by itself on the stage: common verbs of a comedy with
// people, things and weather. Anything else is asked from Gemini (stagePrompt).
import 'stage.dart';

class StageCue {
  final Map<String, Object?> spec;
  final List<String> who; // plays A, B, C...
  final List<(double, String, double)> sounds; // when, what, how loud
  final String? weather; // stays for the rest of the scene: rain, dry, dark, light
  StageCue(this.spec, this.who, {this.sounds = const [], this.weather});
}

typedef _K = Map<String, Object?>;
_K _a(String who, List<_K> keys) => {'who': who, 'keys': keys};
_K _t(String what, double size, List<_K> keys, {bool behind = false}) => {'what': what, 'size': size, if (behind) 'behind': 1, 'keys': keys};
_K _f(String what, double from, double to, {double x = 0, double y = 0, String? at}) => {'what': what, 'from': from, 'to': to, 'x': x, 'y': y, if (at != null) 'at': at};
_K _s(double length, List<_K> actors, {List<_K> things = const [], List<_K> fx = const [], String? follow, double? zoom}) =>
    {'length': length, 'actors': actors, 'things': things, 'fx': fx, if (follow != null) 'follow': follow, if (zoom != null) 'zoom': zoom};

/// The stage for [text], or null. [people]: persons named, in the order of the
/// line; [crow]: a crow named; [present]: who is in the scene ("they",
/// "everyone"); [thing]: finds the thing named in a piece of the line.
StageCue? stageFor(String text, {required List<String> people, required String? crow, required List<String> present, required String? Function(String) thing, bool night = false}) {
  final low = text.toLowerCase();
  bool has(String r) => RegExp('\\b(?:$r)\\b').hasMatch(low);
  int at(String r) => RegExp('\\b(?:$r)\\b').firstMatch(low)?.start ?? -1;
  var who = people;
  if (who.isEmpty && has('they|everyone|everybody|all')) who = present.take(has('they') ? 2 : 4).toList();
  final n = who.length;
  // is the crow the one who acts?
  final crowFirst = crow != null && (n == 0 || low.indexOf(crow.toLowerCase()) < low.indexOf(who.first.toLowerCase()));

  // ---- weather, with or without people
  if (has('rain|raining|rains') && has('starts?|begins?|falls?|pours?|heavy|raining|rains') && !has('stops?')) {
    final run = n > 0 && has('runs?|rush|rushes|shelter|under');
    final p = n > 0 ? who : present.take(2).toList();
    if (p.isEmpty) return null;
    return StageCue(
        _s(3.6, [
          for (var i = 0; i < p.length.clamp(1, 3); i++)
            _a('ABC'[i], [
              {'t': 0, 'x': -150.0 + i * 95, 'face': 0.2, 'look_up': 0.9, 'expr': 'surprised', 'front': [6, 62]},
              {'t': 1.2, 'x': -150.0 + i * 95, 'front': [2, 101], 'back': [-2, 101], 'face': 1},
              if (run) {'t': 1.3, 'way': 'run'},
              if (run) {'t': 3.0, 'x': 170.0 + i * 85, 'way': 'stand', 'look_up': 0.5, 'expr': 'worried'},
            ])
        ], things: [
          if (run) _t('coconut tree', 340, [{'t': 0, 'x': 250}], behind: true),
        ], fx: [
          _f('rain', 0.4, 3.6)
        ]),
        p.take(3).toList(),
        sounds: [(0.3, 'rain', 0.8), if (run) (1.4, 'steps', 0.7)],
        weather: 'rain');
  }
  if (has('lightning|thunder')) {
    final p = (n > 0 ? who : present).take(2).toList();
    if (p.isEmpty) return null;
    return StageCue(
        _s(2.8, [
          for (var i = 0; i < p.length; i++)
            _a('AB'[i], [
              {'t': 0, 'x': -70.0 + i * 130, 'face': i == 0 ? 0.5 : -0.5, 'look_up': 0.4, 'expr': 'worried'},
              {'t': 0.7, 'expr': 'surprised', 'mouth': 0.8, 'front': 'ear', 'back': [-9, 80], 'y': 14, 'look_up': 1},
              {'t': 1.0, 'y': 0, 'shake': 2, 'expr': 'worried'},
            ])
        ], fx: [
          _f('lightning', 0.6, 1.5),
          _f('shake', 0.75, 1.2)
        ], zoom: 1.25),
        p,
        sounds: [(0.6, 'hit', 1.0), (0.8, 'rumble', 1.0)]);
  }
  if (has('eyes?') && has('dark|darkness|bush|bushes|shadows?') && has('opens?|glows?|glowing|appears?|stares?|watch(?:es)?|red') && n == 0) {
    final p = present.take(2).toList();
    return p.isEmpty
        ? null
        : StageCue(
            _s(3.2, [
              for (var i = 0; i < p.length; i++)
                _a('AB'[i], [
                  {'t': 0, 'x': -175.0 + i * 85, 'face': 0.7, 'expr': 'worried'},
                  {'t': 1.1, 'expr': 'surprised', 'mouth': 0.5, 'shake': 2, 'front': [8, 60], 'back': [4, 58]},
                ])
            ], fx: [
              _f('dark', 0, 3.2),
              _f('eyes', 0.8, 3.2, x: 170, y: 170)
            ], zoom: 1.7),
            p,
            sounds: [(0.8, 'cluster', 0.9)]);
  }
  if (has('lamp|light|lights|candle') && has('goes out|go out|blows? out|dies|switches? off|turns? off')) {
    final p = (n > 0 ? who : present).take(2).toList();
    if (p.isEmpty) return null;
    return StageCue(
        _s(2.8, [
          for (var i = 0; i < p.length; i++)
            _a('AB'[i], [
              {'t': 0, 'x': -110.0 + i * 220, 'face': i == 0 ? 0.6 : -0.6},
              {'t': 1.0, 'expr': 'surprised', 'mouth': 0.5},
              {'t': 1.4, 'expr': 'worried', 'mouth': 0.2, 'shake': 1.5},
            ])
        ], things: [
          _t('lamp', 44, [{'t': 0, 'x': 0, 'y': 8, 'open': 1}, {'t': 0.7, 'open': 1}, {'t': 1.0, 'open': 0}])
        ], fx: [
          _f('dark', 0.95, 2.8),
          _f('smoke', 1.0, 2.6, y: 26)
        ]),
        p,
        sounds: [(0.8, 'whoosh', 0.7)],
        weather: 'dark');
  }
  if (has('shooting star|falling star')) {
    final p = (n > 0 ? who : present).take(2).toList();
    if (p.isEmpty) return null;
    return StageCue(
        _s(3.4, [
          for (var i = 0; i < p.length; i++)
            _a('AB'[i], [
              {'t': 0, 'x': -150.0 + i * 95, 'face': 0.5, 'look_up': 0.8},
              {'t': 0.7, if (i == 0) 'front': [22, 96], 'expr': 'surprised', 'mouth': 0.5, 'look_up': 1},
              {'t': 3.0, 'expr': 'smile', 'mouth': 0.2},
            ])
        ], fx: [
          _f('shooting star', 1.1, 2.4, x: 130, y: 400)
        ], zoom: 1.35),
        p,
        sounds: [(1.1, 'sparkle', 0.9)]);
  }

  // ---- the crow as a thief or a bomber
  final robbed = n > 0 ? who.first : present.where((p) => p != crow).firstOrNull;
  if (crowFirst && robbed != null && (n > 0 || thing(text) != null) && has('steals?|snatch(?:es)?|grabs?|takes?|picks?')) {
    final what = has('towel|shawl') ? 'towel' : thing(text) ?? 'laddu', worn = what == 'towel';
    return StageCue(
        _s(3.4, [
          _a('A', [
            {'t': 0, 'x': 60, 'face': worn ? -0.2 : 0.3, if (!worn) 'front': [16, 50]},
            {'t': 1.1, 'expr': 'surprised', 'mouth': 0.7, 'face': 0.6, 'look_up': 0.7},
            {'t': 1.6, 'way': 'stand', 'front': [20, 98], 'back': [8, 100], 'y': 0, 'expr': 'angry'},
            {'t': 1.95, 'y': 22},
            {'t': 2.3, 'y': 0},
            {'t': 2.65, 'y': 22},
            {'t': 3.0, 'y': 0, 'mouth': 0.7},
          ]),
          _a('B', [
            {'t': 0, 'x': -330, 'y': 330, 'way': 'fly', 'face': 1},
            {'t': 1.0, 'x': worn ? 45 : 92, 'y': worn ? 235 : 122},
            {'t': 1.25, 'x': 90, 'y': 262},
            {'t': 3.4, 'x': 330, 'y': 400},
          ])
        ], things: [
          _t(what, what == 'towel' ? 90 : 44, [
            {'t': 0, 'in': worn ? 'A.shoulder' : 'A.hand'},
            {'t': 1.0, 'in': 'B.feet'},
          ])
        ]),
        [robbed, crow],
        sounds: [(0, 'flap', 0.9), (1.0, 'whoosh', 0.8), (1.3, 'flap', 0.9)]);
  }
  if (crowFirst && n > 0 && has('drops?') && has('head')) {
    final what = thing(text) ?? 'stone';
    return StageCue(
        _s(3.0, [
          _a('A', [
            {'t': 0, 'x': 0, 'face': 0.2},
            {'t': 1.25, 'expr': 'smile'},
            {'t': 1.35, 'expr': 'dazed', 'mouth': 0.6, 'lean': 4, 'front': 'head'},
          ]),
          _a('B', [
            {'t': 0, 'x': -280, 'y': 330, 'way': 'fly', 'face': 1},
            {'t': 0.9, 'x': 0, 'y': 330},
            {'t': 3.0, 'x': 300, 'y': 370},
          ])
        ], things: [
          _t(what, 40, [
            {'t': 0, 'in': 'B.feet'},
            {'t': 0.9, 'in': 'B.feet'},
            {'t': 0.95, 'in': null, 'x': 0, 'y': 300},
            {'t': 1.3, 'x': 0, 'y': 205},
            {'t': 1.9, 'x': 70, 'y': 8, 'turn': 200},
          ])
        ], fx: [
          _f('stars', 1.35, 3.0, at: 'A.head')
        ]),
        [who.first, crow],
        sounds: [(0, 'flap', 0.8), (1.3, 'thud', 0.9)]);
  }

  if (n == 0) return null;
  // "A leaf falls on Murugan's head": the leaf falls, not Murugan
  if (people.isNotEmpty && RegExp(r'^(?:a|an|the|some|his|her|[a-z]+ing)\s').hasMatch(low)) return null;
  final a = who[0], b = n > 1 ? who[1] : null;

  // ---- one against the other
  if (has('chases?|chasing|runs? after|run after')) {
    final prey = b ?? crow;
    if (prey == null) return null;
    final bird = b == null, tool = has('broom') ? 'broom' : has('stick') ? 'broom' : has('ladle') ? 'ladle' : thing(text);
    final lead = crowFirst && b == null;
    return StageCue(
        _s(3.4, [
          _a('A', [
            {'t': 0, 'x': -470, 'way': lead ? 'fly' : 'run', 'face': 1, if (lead) 'y': 210, 'expr': 'angry', 'mouth': 0.6, if (tool != null) 'front': [14, 76]},
            {'t': 3.4, 'x': 300},
          ]),
          _a('B', [
            {'t': 0, 'x': -290, 'way': bird && !lead ? 'fly' : 'run', 'face': 1, if (bird && !lead) 'y': 235, 'expr': 'surprised', 'mouth': 0.7},
            {'t': 1.7, 'x': 85, if (bird && !lead) 'y': 275},
            {'t': 3.4, 'x': 470, if (bird && !lead) 'y': 245},
          ])
        ], things: [
          if (tool != null)
            _t(tool, tool == 'broom' ? 105 : 70, [
              for (var i = 0; i < 9; i++) {'t': i * 0.42, 'in': 'A.hand', 'turn': i.isEven ? 10 : 62},
            ])
        ], fx: [
          _f('dust', 0, 3.4, at: 'A.feet')
        ], follow: 'B'),
        lead ? [crow, a] : [a, prey],
        sounds: [(0, 'steps', 0.9), if (bird) (0.0, 'flap', 0.7)]);
  }
  if (has('slaps?|smacks?|swats?|hits?|knocks?|whacks?|beats?') && b != null && !has('door|bark|drum|kicks?|throws?|ball')) {
    if (has('hand') || has('away')) {
      return StageCue(
          _s(3.0, [
            _a('A', [
              {'t': 0, 'x': 62, 'face': -0.9, 'expr': 'blank', 'front': [8, 52]},
              {'t': 0.9, 'front': [10, 82], 'expr': 'angry'},
              {'t': 1.15, 'front': [22, 46], 'mouth': 0.6},
              {'t': 1.6, 'front': [10, 70], 'back': [-14, 38], 'mouth': 0.5},
            ]),
            _a('B', [
              {'t': 0, 'x': -66, 'face': 0.9, 'expr': 'smile'},
              {'t': 0.8, 'front': [25, 44], 'lean': 5},
              {'t': 1.15, 'front': [25, 44]},
              {'t': 1.3, 'front': [6, 58], 'back': [9, 56], 'expr': 'surprised', 'mouth': 0.8, 'lean': -7, 'shake': 2},
              {'t': 2.4, 'shake': 0, 'expr': 'worried', 'mouth': 0.1},
            ])
          ], things: [
            _t(thing(text) ?? 'plate', 62, [{'t': 0, 'x': 0, 'y': 84}])
          ], fx: [
            _f('burst', 9, 9)
          ]),
          [a, b],
          sounds: [(1.12, 'click', 1.0)]);
    }
    final tool = has('broom') ? 'broom' : has('ladle') ? 'ladle' : null;
    return StageCue(
        _s(2.8, [
          _a('A', [
            {'t': 0, 'x': -62, 'face': 0.9, 'expr': 'angry', 'front': [4, 92]},
            {'t': 0.7, 'front': [-2, 104]},
            {'t': 0.92, 'front': 'B.head', 'mouth': 0.7, 'lean': 5},
            {'t': 1.5, 'front': [10, 60], 'lean': 0},
          ]),
          _a('B', [
            {'t': 0, 'x': 58, 'face': -0.5},
            {'t': 0.9, 'expr': 'smile'},
            {'t': 1.0, 'expr': 'dazed', 'lean': 9, 'mouth': 0.7, 'front': 'head', 'back': [-8, 92]},
            {'t': 2.0, 'lean': 0},
          ])
        ], things: [
          if (tool != null) _t(tool, 80, [{'t': 0, 'in': 'A.hand', 'turn': -10}, {'t': 0.7, 'turn': -25}, {'t': 0.92, 'turn': 70}, {'t': 1.6, 'turn': 0}])
        ], fx: [
          _f('stars', 1.0, 2.8, at: 'B.head')
        ]),
        [a, b],
        sounds: [(0.95, 'thud', 0.9)]);
  }
  if (has('push(?:es)?|shoves?') && b != null) {
    return StageCue(
        _s(3.0, [
          _a('A', [
            {'t': 0, 'x': -70, 'face': 0.9, 'expr': 'angry', 'front': [8, 60], 'back': [6, 58]},
            {'t': 0.6, 'front': [4, 58]},
            {'t': 0.85, 'x': -44, 'front': [25, 58], 'back': [24, 54], 'lean': 9, 'mouth': 0.7},
            {'t': 1.6, 'lean': 0, 'front': null, 'back': null},
          ]),
          _a('B', [
            {'t': 0, 'x': 34, 'face': -0.7},
            {'t': 0.8, 'x': 34},
            {'t': 1.15, 'x': 90, 'y': 18, 'lean': 40, 'expr': 'surprised', 'mouth': 0.9, 'front': [16, 90], 'back': [-20, 86]},
            {'t': 1.45, 'x': 110, 'y': 16, 'lean': 86, 'expr': 'dazed'},
          ])
        ], fx: [
          _f('dust', 1.4, 2.8, x: 170),
          _f('shake', 1.42, 1.6)
        ]),
        [a, b],
        sounds: [(0.8, 'whoosh', 0.6), (1.42, 'thud', 1.0)]);
  }
  if (has('tickles?') && b != null) {
    return StageCue(
        _s(3.2, [
          _a('A', [
            {'t': 0, 'x': -58, 'face': 0.9, 'expr': 'smug'},
            for (var i = 0; i < 11; i++) {'t': 0.5 + i * 0.22, 'front': i.isEven ? 'B.belly' : 'B.chest', 'back': i.isEven ? 'B.chest' : 'B.belly', 'mouth': 0.4},
          ]),
          _a('B', [
            {'t': 0, 'x': 28, 'face': -0.4},
            for (var i = 0; i < 9; i++) {'t': 0.7 + i * 0.27, 'lean': i.isEven ? 10 : -4, 'mouth': 0.95, 'eyes': 0.9, 'expr': 'smile', 'front': [16, 80 + (i % 3) * 7], 'back': [-20, 84 - (i % 2) * 9]},
          ])
        ]),
        [a, b],
        sounds: [(0.5, 'rustle', 0.7)]);
  }
  if (has('ear') && has('twists?|pinch(?:es)?|pulls?|holds?|catch(?:es)?') && b != null) {
    return StageCue(
        _s(3.0, [
          _a('A', [
            {'t': 0, 'x': -52, 'face': 0.9, 'expr': 'angry'},
            {'t': 0.6, 'front': 'B.ear', 'mouth': 0.6},
          ]),
          _a('B', [
            {'t': 0, 'x': 34, 'face': -0.8},
            {'t': 0.7, 'lean': -8, 'expr': 'worried', 'mouth': 0.9},
            {'t': 0.95, 'lean': -14, 'y': 7},
            {'t': 1.3, 'lean': -8, 'y': 0},
            {'t': 1.65, 'lean': -14, 'y': 7, 'eyes': 0.9},
            {'t': 2.0, 'lean': -8, 'y': 0},
          ])
        ]),
        [a, b],
        sounds: [(0.6, 'creak', 0.4)]);
  }
  if (has('argues?|quarrels?|shouts? at each other|fights? with words|yells? at each other')) {
    if (b == null) return null;
    return StageCue(
        _s(3.6, [
          for (final (i, w) in const ['A', 'B'].indexed)
            _a(w, [
              for (var q = 0; q < 8; q++)
                {
                  't': q * 0.45,
                  'x': (i == 0 ? -1 : 1) * (82.0 - (q % 4 == (i == 0 ? 1 : 3) ? 16 : 0)),
                  'face': i == 0 ? 0.9 : -0.9,
                  'expr': 'angry',
                  // they take turns, finger in the other's face
                  'mouth': (q ~/ 2).isEven == (i == 0) ? 0.9 : 0.1,
                  'front': (q ~/ 2).isEven == (i == 0) ? [24, q.isEven ? 72 : 63] : [6, 46],
                  'back': (q ~/ 2).isEven == (i == 0) ? [-18, 62] : [-9, 40],
                  'lean': ((q ~/ 2).isEven == (i == 0) ? 6 : -3) * (i == 0 ? 1 : -1),
                }
            ])
        ], fx: [
          _f('anger', 0.3, 3.6, at: 'A.head'),
          _f('anger', 1.2, 3.6, at: 'B.head')
        ]),
        [a, b],
        sounds: [(0.2, 'hit', 0.3), (1.1, 'hit', 0.3), (2.0, 'hit', 0.3)]);
  }

  // ---- kindness
  if (b != null && has('wipes?') && has('tears?|eyes|face')) {
    return StageCue(
        _s(3.6, [
          _a('A', [
            {'t': 0, 'x': -52, 'face': 0.9, 'expr': 'worried'},
            {'t': 0.8, 'front': 'B.eye'},
            {'t': 1.4, 'front': 'B.mouth'},
            {'t': 1.9, 'front': 'B.eye', 'expr': 'smile'},
            {'t': 2.5, 'front': 'B.mouth'},
            {'t': 3.1, 'front': 'B.shoulder'},
          ]),
          _a('B', [
            {'t': 0, 'x': 40, 'face': -0.8, 'expr': 'worried', 'look_up': -0.4, 'eyes': 0.5},
            {'t': 2.2, 'expr': 'worried', 'eyes': 0.4},
            {'t': 2.9, 'expr': 'smile', 'look_up': 0, 'eyes': 0},
          ])
        ], fx: [
          _f('tears', 0, 1.8, at: 'B.eye')
        ]),
        [a, b],
        sounds: [(0.2, 'chimes', 0.4)]);
  }
  if (b != null && has('pulls?|drags?|lifts?|helps?') && has('out of') && has('hole|well|pit|mud')) {
    return StageCue(
        _s(3.8, [
          _a('B', [
            {'t': 0, 'x': 80, 'y': 0, 'face': -0.7, 'expr': 'worried', 'mouth': 0.5, 'front': [15, 84]},
            {'t': 2.8, 'x': 80, 'y': 0},
            {'t': 3.05, 'x': 130, 'y': 34, 'front': [16, 60]},
            {'t': 3.35, 'x': 186, 'y': 0, 'front': null, 'expr': 'smile', 'mouth': 0.2},
            {'t': 3.8, 'x': 186},
          ]),
          _a('A', [
            for (var i = 0; i < 6; i++) {'t': i * 0.5, 'x': -110.0 - i * 9, 'face': 0.9, 'lean': i.isEven ? -9 : -20, 'front': [i.isEven ? 24 : 14, 48], 'back': [i.isEven ? 14 : 23, 44], 'expr': 'angry', 'mouth': i.isEven ? 0.1 : 0.5},
            {'t': 3.2, 'lean': 0, 'expr': 'smile', 'front': null, 'back': null},
          ])
        ], things: [
          _t('rope', 1, [{'t': 0, 'in': 'A.hand'}]),
          _t('hole', 130, [{'t': 0, 'x': 80, 'y': 2}]),
        ])
          ..['sink'] = {'who': 'B', 'from': 150, 'to': 0, 'until': 2.8}
          ..['rope'] = 1,
        [a, b],
        sounds: [(0, 'creak', 0.6), (1.2, 'creak', 0.6), (2.7, 'rustle', 0.8)]);
  }
  if (b != null && has('helps?|lifts?|pulls?') && has('up')) {
    return StageCue(
        _s(3.6, [
          _a('A', [
            {'t': 0, 'x': -175, 'way': 'walk', 'face': 1, 'expr': has('laughs?|laughing') ? 'smile' : 'worried', 'mouth': has('laughs?|laughing') ? 0.8 : 0},
            {'t': 0.9, 'x': -62, 'way': 'stand', 'lean': 0},
            {'t': 1.4, 'front': 'B.hand', 'lean': 12, 'mouth': 0},
            {'t': 2.5, 'front': 'B.hand', 'lean': -4},
            {'t': 3.2, 'lean': 0, 'front': 'B.shoulder', 'expr': 'smile'},
          ]),
          _a('B', [
            {'t': 0, 'x': 45, 'y': 0, 'way': 'sit', 'face': -0.6, 'expr': 'worried'},
            {'t': 1.4, 'way': 'sit', 'front': [16, 52]},
            {'t': 1.75, 'way': 'kneel', 'front': [17, 50]},
            {'t': 2.3, 'way': 'stand', 'x': 30, 'front': [17, 46]},
            {'t': 3.1, 'expr': 'smile', 'front': null},
          ])
        ]),
        [a, b],
        sounds: [(1.6, 'rustle', 0.7)]);
  }
  if (b != null && has('whispers?|whispering')) {
    return StageCue(
        _s(3.2, [
          _a('A', [
            {'t': 0, 'x': -72, 'face': 0.9, 'expr': 'smug'},
            {'t': 0.6, 'x': -52, 'lean': 8, 'front': [15, 76], 'mouth': 0.2},
            for (var i = 0; i < 9; i++) {'t': 0.8 + i * 0.24, 'mouth': i.isEven ? 0.4 : 0.12},
          ]),
          _a('B', [
            {'t': 0, 'x': 30, 'face': -0.1},
            {'t': 0.7, 'face': 0.25, 'lean': -4},
            {'t': 1.9, 'expr': 'smile'},
            {'t': 2.2, 'expr': 'surprised', 'mouth': 0.5, 'look_up': 0.3},
          ])
        ], zoom: 2.2),
        [a, b],
        sounds: [(0.7, 'wind', 0.35)]);
  }
  if (b != null && has('jumps? into|leaps? into') && has('arms?')) {
    return StageCue(
        _s(3.0, [
          _a('B', [
            {'t': 0, 'x': 50, 'face': -0.6},
            {'t': 0.9, 'expr': 'surprised', 'front': [18, 52], 'back': [10, 40]},
            {'t': 1.4, 'lean': 7, 'front': [20, 44], 'back': [14, 32], 'mouth': 0.5},
            {'t': 2.4, 'lean': 3, 'expr': 'blank', 'mouth': 0},
          ]),
          _a('A', [
            {'t': 0, 'x': -300, 'way': 'run', 'face': 1, 'expr': 'surprised', 'mouth': 0.9},
            {'t': 0.8, 'x': -110, 'way': 'stand', 'y': 10},
            {'t': 1.1, 'x': -62, 'y': 70, 'lean': 44, 'front': 'B.neck', 'back': 'B.shoulder'},
            {'t': 1.4, 'x': -46, 'y': 58, 'lean': 60, 'shake': 2, 'expr': 'worried', 'eyes': 0.9, 'mouth': 0.3},
          ]),
        ]),
        [a, b],
        sounds: [(0, 'steps', 0.8), (1.15, 'thud', 0.6)]);
  }
  if (b != null && has('high-?fives?')) {
    return StageCue(
        _s(2.4, [
          for (final (i, w) in const ['A', 'B'].indexed)
            _a(w, [
              {'t': 0, 'x': (i == 0 ? -1 : 1) * 62.0, 'face': i == 0 ? 0.9 : -0.9},
              {'t': 0.6, 'front': [8, 98], 'mouth': 0.5},
              {'t': 0.85, 'front': [25, 86], 'y': 12},
              {'t': 1.2, 'front': [20, 90], 'y': 0, 'mouth': 0.7},
              {'t': 1.9, 'front': [8, 60]},
            ])
        ], fx: [
          _f('sparkle', 0.85, 1.7, y: 178)
        ]),
        [a, b],
        sounds: [(0.85, 'click', 1.0)]);
  }
  if (b != null && has('hold(?:s|ing)? hands|hand in hand')) {
    return StageCue(
        _s(3.6, [
          _a('A', [{'t': 0, 'x': -250, 'way': 'walk', 'face': 1, 'back': null, 'front': 'B.hand'}, {'t': 3.6, 'x': 120}]),
          _a('B', [{'t': 0, 'x': -168, 'way': 'walk', 'face': 1, 'back': 'A.hand'}, {'t': 3.6, 'x': 202}]),
        ], follow: 'B'),
        [a, b],
        sounds: [(0, 'walk', 0.6)]);
  }
  if (has('pours?|throws?|splash(?:es)?') && has('water') && b != null) {
    return StageCue(
        _s(3.0, [
          _a('A', [
            {'t': 0, 'x': -100, 'face': 0.9, 'expr': 'smug', 'front': [16, 50], 'back': [10, 46]},
            {'t': 0.8, 'front': [4, 62], 'back': [-2, 56], 'lean': -6},
            {'t': 1.1, 'front': [24, 74], 'back': [18, 66], 'lean': 8, 'mouth': 0.6},
          ]),
          _a('B', [
            {'t': 0, 'x': 90, 'face': -0.2},
            {'t': 1.3, 'expr': 'smile'},
            {'t': 1.45, 'expr': 'surprised', 'mouth': 0.9, 'eyes': 0.9, 'front': [18, 72], 'back': [-18, 72], 'shake': 2},
          ])
        ], things: [
          _t('bucket', 46, [{'t': 0, 'in': 'A.hand', 'y': -20}, {'t': 0.8, 'turn': -10}, {'t': 1.1, 'turn': 95}])
        ], fx: [
          {..._f('splash', 1.15, 2.2, at: 'B.chest'), 'colour': 'water'},
          {..._f('splash', 1.35, 2.4, at: 'B.head'), 'colour': 'water'},
        ]),
        [a, b],
        sounds: [(1.1, 'whoosh', 0.8), (1.3, 'bubbles', 1.0)]);
  }

  // ---- alone, falling about
  if (has('slips?|skids?')) {
    final on = has('banana') ? 'banana peel' : null;
    return StageCue(
        _s(3.2, [
          _a('A', [
            {'t': 0, 'x': -230, 'way': 'walk', 'face': 1},
            {'t': 1.2, 'x': 0, 'way': 'stand', 'expr': 'surprised', 'mouth': 0.9},
            {'t': 1.45, 'x': 40, 'y': 62, 'lean': -58, 'front': [18, 88], 'back': [-20, 84]},
            {'t': 1.75, 'x': 95, 'y': 16, 'lean': -88, 'front': [14, 80], 'back': [-14, 78]},
            {'t': 1.95, 'expr': 'dazed', 'mouth': 0.3},
          ])
        ], things: [
          if (on != null) _t(on, 40, [{'t': 0, 'x': 14, 'y': 3}, {'t': 1.25, 'x': 14, 'y': 3}, {'t': 1.7, 'x': 170, 'y': 110, 'turn': 260}, {'t': 2.1, 'x': 230, 'y': 3, 'turn': 370}])
        ], fx: [
          _f('dust', 1.75, 2.9, x: 10),
          _f('shake', 1.75, 1.95),
          _f('stars', 2.0, 3.2, at: 'A.head')
        ]),
        [a],
        sounds: [(0, 'walk', 0.7), (1.2, 'whoosh', 0.9), (1.75, 'thud', 1.0)]);
  }
  if (n == 1 && has('falls?|slips?|drops?|jumps?') && has('into') && has('well')) {
    // over the edge of the wall, and down behind it
    return StageCue(
        _s(3.2, [
          _a('A', [
            {'t': 0, 'x': -260, 'way': 'walk', 'face': 1, 'look_up': 0.4},
            {'t': 1.2, 'x': -118, 'way': 'stand', 'expr': 'surprised', 'mouth': 0.9, 'face': 0.7, 'y': 0},
            {'t': 1.35, 'x': -112, 'y': 0, 'lean': 10, 'front': [18, 80], 'back': [-20, 80]},
            {'t': 1.75, 'x': 20, 'y': 150, 'lean': 0, 'front': [16, 100], 'back': [-16, 100]},
            {'t': 1.95, 'x': 60, 'y': 100},
          ])
        ], things: [
          _t('well', 150, [{'t': 0, 'x': 60}])
        ])
          ..['sink'] = {'who': 'A', 'from': 0, 'to': 290, 'start': 1.95, 'until': 2.4},
        [a],
        sounds: [(0, 'walk', 0.7), (1.4, 'whoosh', 0.9), (2.4, 'thud', 0.6)]);
  }
  if (n == 1 && has('falls?|slips?|drops?') && has('into') && has('hole|pit|well')) {
    return StageCue(
        _s(3.2, [
          _a('A', [
            {'t': 0, 'x': -230, 'way': 'walk', 'face': 1, 'look_up': 0.4},
            {'t': 1.4, 'x': 60, 'way': 'stand', 'expr': 'surprised', 'mouth': 0.9, 'face': 0.3},
            {'t': 1.7, 'front': [16, 100], 'back': [-16, 100]},
          ])
        ], things: [
          _t('hole', 125, [{'t': 0, 'x': 60, 'y': 2}], behind: true)
        ], fx: [
          _f('dust', 2.1, 3.2, x: 60)
        ])
          ..['sink'] = {'who': 'A', 'from': 0, 'to': 290, 'start': 1.6, 'until': 2.1},
        [a],
        sounds: [(0, 'walk', 0.7), (1.6, 'whoosh', 0.9), (2.3, 'thud', 0.6)]);
  }
  if (has('trips?|stumbles?|falls? (?:down|into|in|on|over|flat|face)|falls?(?=\$|[.,;!])') && !has('falls? (?:asleep|in love)') && n == 1) {
    final mud = has('mud|puddle|water|river|drain'), hole = has('hole|well|pit');
    return StageCue(
        _s(3.2, [
          _a('A', [
            {'t': 0, 'x': -260, 'way': 'run', 'face': 1},
            {'t': 0.95, 'x': -40, 'way': 'stand', 'expr': 'surprised', 'mouth': 0.9, 'face': 0.8},
            {'t': 1.25, 'x': 0, 'y': 22, 'lean': 52, 'front': [20, 94], 'back': [-6, 96]},
            {'t': 1.5, 'x': 20, 'y': 14, 'lean': 87},
            if (mud) {'t': 1.9, 'expr': 'dazed', 'mouth': 0.2},
            if (!mud) {'t': 2.0, 'expr': 'dazed', 'mouth': 0.3},
          ])
        ], things: [
          if (hole) _t('hole', 90, [{'t': 0, 'x': 110}], behind: true),
          if (!mud && !hole) _t('stone', 26, [{'t': 0, 'x': -22, 'y': 8}]),
        ], fx: [
          if (mud) _f('mud', 0, 3.2, x: 130, y: 2),
          if (mud) _f('splash', 1.5, 2.6, x: 150, y: 12),
          if (!mud) _f('dust', 1.5, 2.8, x: 130),
          _f('shake', 1.5, 1.7),
          _f('stars', 1.9, 3.2, at: 'A.head')
        ]),
        [a],
        sounds: [(0, 'steps', 0.8), (1.0, 'whoosh', 0.6), (1.5, mud ? 'bubbles' : 'thud', 1.0)]);
  }
  if (b != null && has('hide and seek|hide-and-seek')) {
    return StageCue(
        _s(4.0, [
          _a('B', [
            {'t': 0, 'x': -150, 'way': 'run', 'face': 1, 'expr': 'smile', 'mouth': 0.5},
            {'t': 1.6, 'x': 165, 'way': 'kneel', 'face': -0.6},
            {'t': 2.6, 'y': 0},
            {'t': 3.0, 'way': 'kneel', 'y': 42, 'expr': 'smug'},
          ]),
          _a('A', [
            {'t': 0, 'x': -210, 'face': -0.6, 'front': 'eye', 'back': [2, 77], 'eyes': 1, 'mouth': 0.5},
            {'t': 2.4, 'front': 'eye', 'back': [2, 77], 'eyes': 1},
            {'t': 2.9, 'face': 0.8, 'front': null, 'back': null, 'eyes': 0, 'mouth': 0.2, 'expr': 'confused'},
          ])
        ], things: [
          _t('bush', 120, [{'t': 0, 'x': 175}])
        ]),
        [a, b],
        sounds: [(0, 'steps', 0.7), (1.6, 'rustle', 0.8), (3.0, 'rustle', 0.4)]);
  }
  if (b != null && has('(?:hides?|hiding|peeks?|peeps?|cowers?) behind (?:${RegExp.escape(b.toLowerCase())})')) {
    // behind someone: runs up, ducks down at the back, one eye looks out
    return StageCue(
        _s(3.6, [
          _a('A', [
            {'t': 0, 'x': -290, 'way': 'run', 'face': 1, 'expr': 'worried'},
            {'t': 1.1, 'x': -30, 'way': 'stand', 'face': 0.6},
            {'t': 1.5, 'x': -16, 'way': 'kneel', 'face': 0.5},
            {'t': 2.1, 'x': -16, 'face': 0.6},
            {'t': 2.6, 'x': -44, 'lean': -10, 'face': -0.4},
            {'t': 3.5, 'x': -42, 'lean': -8, 'face': 0.6},
          ]),
          _a('B', [
            {'t': 0, 'x': 20, 'face': 0.3},
            {'t': 0.8, 'face': -0.8, 'expr': 'surprised'},
            {'t': 1.5, 'face': -0.6, 'back': [-14, 34]},
            {'t': 2.2, 'face': 0.7, 'back': 'hip', 'expr': 'smile'},
          ]),
        ], zoom: 1.9),
        [a, b],
        sounds: [(0, 'steps', 0.8), (1.5, 'rustle', 0.7)]);
  }
  if (n > 0 && has('(?:hides?|hiding|crawls?|creeps?) (?:under|below|beneath)') && has('cot|bed|table')) {
    return StageCue(
        _s(3.6, [
          _a('A', [
            {'t': 0, 'x': -330, 'way': 'run', 'face': 1, 'expr': 'worried'},
            {'t': 1.0, 'x': -130, 'way': 'stand', 'face': 0.7, 'lean': 0},
            {'t': 1.5, 'x': -110, 'lean': 40, 'y': 0},
            {'t': 2.0, 'x': -78, 'lean': 88, 'y': 13, 'front': [16, 78]},
            {'t': 3.0, 'x': -78, 'face': 0.2, 'eyes': 0},
          ])
        ], things: [
          _t('cot', 230, [{'t': 0, 'x': 20}])
        ], zoom: 1.7),
        [a],
        sounds: [(0, 'steps', 0.8), (1.5, 'rustle', 0.7)]);
  }
  if (b != null && has('shakes? hands?|shaking hands')) {
    return StageCue(
        _s(2.8, [
          for (final (i, w) in const ['A', 'B'].indexed)
            _a(w, [
              {'t': 0, 'x': (i == 0 ? -1 : 1) * 57.0, 'face': i == 0 ? 0.9 : -0.9, 'expr': 'smile'},
              {'t': 0.6, 'front': [24, 48], 'lean': i == 0 ? 3 : -3},
              for (var q = 0; q < 6; q++) {'t': 0.85 + q * 0.22, 'front': [24, q.isEven ? 52 : 46], 'mouth': q.isEven ? 0.25 : 0.05},
              {'t': 2.4, 'front': [24, 48], 'mouth': 0},
            ])
        ]),
        [a, b]);
  }
  if (b != null && has('feeds?|feeding')) {
    final what = thing(low) ?? 'laddu';
    return StageCue(
        _s(3.2, [
          _a('A', [
            {'t': 0, 'x': -58, 'face': 0.9, 'expr': 'smile', 'front': [16, 48]},
            {'t': 0.9, 'front': 'B.mouth', 'lean': 4},
            {'t': 1.4, 'front': 'B.mouth'},
            {'t': 2.0, 'front': [16, 50], 'lean': 0},
          ]),
          _a('B', [
            {'t': 0, 'x': 44, 'face': -0.8, 'expr': 'smile'},
            {'t': 0.8, 'mouth': 0.7, 'lean': -4},
            {'t': 1.3, 'mouth': 0.7},
            {'t': 1.45, 'mouth': 0},
            for (var q = 0; q < 5; q++) {'t': 1.7 + q * 0.25, 'mouth': q.isEven ? 0.2 : 0.02, 'eyes': q < 3 ? 1 : 0, 'lean': 0},
          ])
        ], things: [
          _t(what, 34, [{'t': 0, 'in': 'A.hand'}, {'t': 1.45, 'in': 'A.hand'}, {'t': 1.46, 'hide': 1}])
        ], zoom: 2.2),
        [a, b],
        sounds: [(1.45, 'crunch', 0.7)]);
  }
  if (n > 0 && has('catch(?:es)?') && has('ball|stone|fruit|mango|coconut|murukku|laddu')) {
    final what = thing(low) ?? 'ball';
    return StageCue(
        _s(2.6, [
          _a('A', [
            {'t': 0, 'x': 0, 'face': -0.7, 'look_up': 0.6},
            {'t': 0.45, 'front': [20, 84], 'back': [-12, 84], 'expr': 'surprised', 'mouth': 0.4},
            {'t': 0.9, 'front': [14, 74], 'back': [-4, 74], 'lean': -4},
            {'t': 1.15, 'front': [9, 52], 'back': [-9, 52], 'lean': 5, 'look_up': 0},
            {'t': 1.7, 'expr': 'laugh', 'mouth': 0.6, 'lean': 0, 'front': [9, 54], 'back': [-9, 54]},
          ])
        ], things: [
          _t(what, what == 'ball' ? 42 : 32, [
            {'t': 0, 'x': -300, 'y': 200},
            {'t': 0.45, 'x': -150, 'y': 235, 'turn': -160},
            {'t': 0.92, 'x': -12, 'y': 160, 'turn': -320},
            {'t': 1.15, 'x': -2, 'y': 112, 'turn': -330},
            {'t': 1.7, 'x': 0, 'y': 116, 'turn': -330},
          ])
        ]),
        [a],
        sounds: [(0.2, 'whoosh', 0.6), (0.95, 'click', 0.8)]);
  }
  if (has('hides?|hiding') && !has('seek') || has('peeks?|peeps?') && has('behind|from')) {
    final cover = has('well|wall') ? 'well' : has('bush|bushes|plant|plants') ? 'bush' : has('tree') ? 'coconut tree' : has('pot|pots') ? 'pot' : has('cot|bed') ? 'cot' : has('box') ? 'box' : 'bush';
    final size = switch (cover) { 'coconut tree' => 430.0, 'pot' => 150.0, 'cot' => 170.0, 'box' => 150.0, 'bush' => 165.0, _ => 150.0 };
    final tree = cover == 'coconut tree', low_ = tree ? 0.0 : 104.0;
    return StageCue(
        _s(3.6, [
          _a('A', [
            {'t': 0, 'x': -270, 'way': 'run', 'face': 1, 'expr': 'worried'},
            {'t': 1.1, 'x': tree ? 34 : 0, 'way': 'stand', 'face': -0.3},
            {'t': 1.45, 'y': 0, 'lean': 0},
            {'t': 1.9, 'x': tree ? 14 : 0, 'way': 'kneel'},
            {'t': 2.3, 'x': tree ? -10 : 0},
            {'t': 2.7, 'way': 'kneel', 'lean': tree ? -14 : 0, 'expr': 'worried', 'face': -0.7, 'y': tree ? 0 : 34},
            {'t': 3.4, 'face': 0.7, 'lean': tree ? -14 : 0},
          ])
        ], things: [
          _t(cover, size - (low_ > 0 ? 0 : 0), [{'t': 0, 'x': 20}])
        ], zoom: 1.9),
        [a],
        sounds: [(0, 'steps', 0.8), (1.5, 'rustle', 0.7)]);
  }
  if (has('carr(?:y|ies|ying)|balances?') && has('head|shoulders?|back')) {
    final what = thing(low) ?? 'pot';
    return StageCue(
        _s(3.8, [
          _a('A', [
            {'t': 0, 'x': -260, 'way': 'walk', 'face': 1, 'expr': 'worried'},
            {'t': 3.8, 'x': 190},
          ])
        ], things: [
          _t(what, 66, [for (var i = 0; i < 9; i++) {'t': i * 0.47, 'in': has('head') ? 'A.head' : 'A.shoulder', 'y': has('head') ? -16 : -6, 'turn': i.isEven ? -5 : 5}])
        ], follow: 'A'),
        [a],
        sounds: [(0, 'walk', 0.7), (1.9, 'walk', 0.7)]);
  }
  if (n > 0 && has('rides?|riding|cycles|cycling|pedals?') && (has('bicycle|cycle|bike') || has('cycles|cycling')) && !has('crash(?:es)?|bumps?|falls?|hits?')) {
    return StageCue(
        _s(4.2, [
          _a('A', [
            {'t': 0, 'x': -380, 'y': 30, 'way': 'walk', 'face': 1, 'expr': 'smile', 'front': [21, 47]},
            {'t': 4.2, 'x': 330, 'y': 30},
          ])
        ], things: [
          _t('bicycle', 128, [{'t': 0, 'in': 'A.feet', 'y': -30}])
        ], fx: [
          _f('dust', 0, 4.2, at: 'A.feet')
        ], follow: 'A'),
        [a],
        sounds: [(0.2, 'jingle', 0.6), (2.4, 'jingle', 0.5)]);
  }
  if (has('crash(?:es)?|bumps?|collides?|runs? into|bangs? into')) {
    final ride = has('bicycle|cycle|bike|scooter'), into = has('well|wall') ? 'well' : has('tree') ? 'coconut tree' : has('pots?') ? 'pot' : has('bush') ? 'bush' : null;
    if (b != null) {
      final backwards = has('backwards?|back');
      return StageCue(
          _s(3.2, [
            _a('A', [
              {'t': 0, 'x': -210, 'way': backwards ? 'stand' : 'walk', 'face': backwards ? -0.8 : 1, 'expr': 'worried'},
              {'t': 1.6, 'x': -26, 'way': 'stand', 'expr': 'surprised', 'mouth': 0.8, 'y': 0},
              {'t': 1.75, 'x': -50, 'y': 16, 'face': backwards ? -0.8 : 0.9},
              {'t': 2.0, 'y': 0},
              {'t': 2.4, 'face': 0.9, 'mouth': 0.5},
            ]),
            _a('B', [
              {'t': 0, 'x': 42, 'face': backwards ? 0.7 : -0.6},
              {'t': 1.6, 'x': 42},
              {'t': 1.75, 'x': 66, 'lean': 9, 'expr': 'surprised', 'mouth': 0.7},
              {'t': 2.2, 'lean': 0, 'face': -0.9, 'expr': 'angry'},
            ])
          ], fx: [
            _f('stars', 1.65, 2.8, at: 'A.head')
          ]),
          [a, b],
          sounds: [(0, 'walk', 0.6), (1.62, 'thud', 0.8)]);
    }
    if (into != null) {
      return StageCue(
          _s(3.4, [
            _a('A', [
              {'t': 0, 'x': -330, 'y': ride ? 26 : 0, 'way': ride ? 'sit' : 'run', 'face': 1, 'expr': 'smile', if (ride) 'front': [22, 38]},
              {'t': 1.1, 'expr': 'surprised', 'mouth': 0.9},
              {'t': 1.4, 'x': 20, 'way': 'stand'},
              {'t': 1.7, 'x': 30, 'y': 80, 'lean': 40, 'front': [18, 92], 'back': [-14, 92]},
              {'t': 2.1, 'x': -60, 'y': 15, 'lean': 88, 'expr': 'dazed', 'mouth': 0.3},
            ])
          ], things: [
            _t(into, into == 'coconut tree' ? 430 : 140, [{'t': 0, 'x': 175}], behind: true),
            if (ride) _t('bicycle', 120, [{'t': 0, 'x': -330, 'y': 0}, {'t': 1.4, 'x': 20}, {'t': 1.8, 'x': -90, 'y': 90, 'turn': -50}, {'t': 2.1, 'x': -110, 'y': 72, 'turn': -84}]),
          ], fx: [
            _f('dust', 1.4, 3.0, x: 80),
            _f('shake', 1.4, 1.65),
            _f('stars', 2.1, 3.4, at: 'A.head')
          ]),
          [a],
          sounds: [if (!ride) (0, 'steps', 0.8), if (ride) (0.2, 'jingle', 0.6), (1.4, 'thud', 1.0), (1.45, 'crunch', 0.7)]);
    }
  }
  if (has('kolam|rangoli')) {
    return StageCue(
        _s(4.0, [
          _a('A', [
            for (var i = 0; i < 9; i++) {'t': i * 0.45, 'x': -70, 'way': 'kneel', 'face': 0.8, 'look_up': -0.6, 'lean': 10, 'front': [20 + (i % 3) * 3, i.isEven ? 26 : 32]},
          ])
        ], things: [
          _t('kolam', 95, [{'t': 0, 'x': 55, 'y': 4, 'open': 0}, {'t': 3.7, 'open': 1}], behind: true)
        ], zoom: 2.0),
        [a],
        sounds: [(0.2, 'scrape', 0.3), (2.0, 'scrape', 0.3), (3.6, 'chimes', 0.5)]);
  }
  if (has('ties?|tying') && has('rope|string') && has('tree|post|pole')) {
    return StageCue(
        _s(3.4, [
          _a('A', [
            {'t': 0, 'x': -70, 'face': 0.9},
            for (var i = 0; i < 6; i++) {'t': 0.3 + i * 0.4, 'front': [i.isEven ? 24 : 16, i.isEven ? 60 : 50], 'back': [i.isEven ? 14 : 24, i.isEven ? 50 : 60]},
            {'t': 2.8, 'front': [12, 48], 'back': [6, 44], 'lean': -8, 'expr': 'smile'},
          ])
        ], things: [
          _t('coconut tree', 460, [{'t': 0, 'x': 20}], behind: true),
          _t('rope knot', 60, [{'t': 0, 'x': 22, 'y': 118, 'open': 0}, {'t': 2.3, 'open': 1}]),
        ], zoom: 1.7),
        [a],
        sounds: [(0.4, 'rustle', 0.6), (1.6, 'rustle', 0.6), (2.7, 'creak', 0.5)]);
  }
  if (has('climbs?|climbing')) {
    final roof = has('ladder|wall|roof');
    return StageCue(
        _s(3.8, [
          _a('A', [
            {'t': 0, 'x': -40, 'way': 'back', 'front': [6, 100]},
            for (var i = 0; i < 7; i++) {'t': 0.3 + i * 0.5, 'x': -14.0 + i * 4, 'y': i * 26.0, 'way': 'back', 'front': [6, 100], 'lean': i.isEven ? 5 : -5},
          ])
        ], things: [
          if (roof) _t('high wall', 300, [{'t': 0, 'x': 60}], behind: true),
          _t(roof ? 'ladder' : 'coconut tree', roof ? 420 : 520, [{'t': 0, 'x': 0}], behind: true)
        ], zoom: 1.12),
        [a],
        sounds: [(0.3, 'rustle', 0.8), (1.6, 'rustle', 0.8), (2.8, 'rustle', 0.8)]);
  }
  if (has('throws?|hurls?|flings?|kicks?') && (!has('kicks?') || has('ball|stone|pot'))) {
    final kick = has('kicks?');
    final what = kick && has('ball') ? 'ball' : has('stone|rock|pebble') ? 'stone' : thing(low.substring(at('throws?|hurls?|flings?|kicks?'))) ?? 'stone';
    final breaks = has('breaks?|shatters?|smash(?:es)?|cracks?');
    if (b == null && !kick && !has('pot|window|tree|glass')) return null;
    return StageCue(
        _s(3.2, [
          _a('A', [
            if (kick) {'t': 0, 'x': -290, 'way': 'run', 'face': 1},
            if (kick) {'t': 0.7, 'x': -190, 'way': 'stand', 'lean': 4, 'foot': 0, 'front': [-12, 50], 'back': [18, 56]},
            if (kick) {'t': 0.9, 'x': -190, 'lean': -14, 'foot': 15, 'front': [-18, 60], 'back': [-20, 62]},
            if (kick) {'t': 1.3, 'x': -190, 'lean': -4, 'foot': 0, 'back': null},
            if (!kick) {'t': 0, 'x': -190, 'face': 0.9, 'front': [12, 46]},
            if (!kick) {'t': 0.7, 'front': [31, 76], 'back': [-14, 50], 'lean': -13, 'expr': 'angry'},
            if (!kick) {'t': 0.95, 'front': [33, 60], 'back': null, 'lean': 13, 'mouth': 0.6},
            {'t': 1.8, 'front': null, 'lean': 0, 'mouth': 0, 'expr': breaks ? 'surprised' : 'smug'},
          ]),
          if (b != null)
            _a('B', [
              {'t': 0, 'x': 170, 'face': -0.3},
              {'t': 1.4, 'expr': 'smile'},
              {'t': 1.5, 'expr': 'dazed', 'lean': 9, 'mouth': 0.8, 'front': 'head'},
            ])
        ], things: [
          if (b == null && has('pot') && what != 'pot') _t('pot', 120, [{'t': 0, 'x': 180}, if (breaks) {'t': 1.45, 'x': 180}, if (breaks) {'t': 1.46, 'hide': 1}]),
          if (b == null && has('pot') && breaks) _t('broken pot', 130, [{'t': 0, 'x': 180, 'hide': 1}, {'t': 1.46, 'x': 180}].map((k) => k['t'] == 0 ? k : {...k}).toList()),
          _t(what, what == 'ball' ? 42 : 30, [
            if (!kick) {'t': 0, 'in': 'A.hand'},
            if (!kick) {'t': 0.92, 'in': 'A.hand'},
            if (kick) {'t': 0, 'x': -150, 'y': 16},
            if (kick) {'t': 0.9, 'x': -150, 'y': 16},
            {'t': 0.94, 'in': null, 'x': kick ? -140 : -112, 'y': kick ? 24 : 122},
            {'t': 1.2, 'x': 30, 'y': kick ? 190 : 165, 'turn': 200},
            {'t': 1.45, 'x': 165, 'y': b == null ? 75 : 190, 'turn': 400},
            // it bounces off what it hits
            {'t': 1.9, 'x': kick && b == null && !has('pot') ? 260 : 98, 'y': 10, 'turn': 600},
          ])
        ], fx: [
          if (b != null) _f('stars', 1.5, 3.2, at: 'B.head'),
          if (breaks) _f('burst', 1.45, 2.5, x: 180, y: 60),
        ]),
        [a, if (b != null) b],
        sounds: [(0.9, 'whoosh', 0.8), (1.45, breaks ? 'crunch' : 'thud', 1.0)]);
  }
  if (has('steals?|sneaks? (?:a|the|some)|snatch(?:es)?|grabs?') && (thing(text) != null || has('laddu|laddus|sweets?|snacks?|food'))) {
    final what = has('laddus?|sweets?') ? 'laddu' : thing(text) ?? 'laddu';
    return StageCue(
        _s(4.0, [
          _a('A', [
            {'t': 0, 'x': -240, 'way': 'walk', 'face': 1, 'expr': 'smug', 'front': [10, 58], 'back': [4, 56]},
            {'t': 1.3, 'x': -46, 'way': 'stand', 'face': -0.8},
            {'t': 1.9, 'face': 0.9, 'front': [12, 56]},
            {'t': 2.3, 'front': [26, 46], 'lean': 5},
            {'t': 2.7, 'front': [8, 54], 'lean': 0, 'expr': 'smile', 'mouth': 0.4},
            {'t': 2.9, 'face': -1, 'way': 'run'},
            {'t': 4.0, 'x': -300},
          ])
        ], things: [
          _t('pot', 78, [{'t': 0, 'x': 34}]),
          if (what == 'laddu' || has('foods?|snacks?|murukku|mango(?:es)?')) _t('plate', 60, [{'t': 0, 'x': 34, 'y': 74}]),
          _t(what, 24, [{'t': 0, 'x': 24, 'y': 90}, {'t': 2.3, 'x': 24, 'y': 90}, {'t': 2.36, 'in': 'A.hand'}])
        ]),
        [a],
        sounds: [(0, 'walk', 0.4), (2.3, 'click', 0.5), (2.9, 'steps', 0.8)]);
  }
  if (has('stirs?|cooks?|cooking') && (n != 1 || has('tastes?|sips?|licks?|child|together')) && has('pot|sambar|curry|rice|food|soup|stew|payasam|stove|rasam|cooks?|cooking')) {
    final taste = has('tastes?|sips?|licks?');
    return StageCue(
        _s(taste ? 4.2 : 3.2, [
          _a('A', [
            {'t': 0, 'x': -72, 'face': 0.9, 'front': [27, 53]},
            for (var i = 0; i < 7; i++) {'t': 0.2 + i * 0.28, 'front': [i.isEven ? 25 : 31, i % 4 < 2 ? 54 : 51]},
            if (taste) {'t': 2.2, 'front': [28, 72]},
            if (taste) {'t': 2.6, 'front': [25, 66]},
            if (taste) {'t': 3.0, 'front': [29, 62], 'mouth': 0.5},
            if (taste) {'t': 3.5, 'mouth': 0, 'eyes': 1},
            if (taste) {'t': 4.0, 'eyes': 0, 'expr': 'smile'},
          ])
        ], things: [
          _t('cooking pot', 82, [{'t': 0, 'x': 0}]),
          _t('ladle', 66, [{'t': 0, 'in': 'A.hand', 'turn': 172, 'y': -4}, if (taste) {'t': 2.25, 'turn': 172}, if (taste) {'t': 2.6, 'turn': 200, 'y': 0}, if (taste) {'t': 3.0, 'turn': 262, 'y': 0}]),
          _t('pot front', 82, [{'t': 0, 'x': 0}]),
        ]),
        [a],
        sounds: [(0, 'bubbles', 0.8), if (taste) (3.0, 'drip', 0.8)]);
  }
  if (has('tastes?|sips?|drinks?|gulps?') && has('sambar|curry|soup|rasam|payasam|water|milk|tea|coffee|juice|buttermilk') && (n > 1 || !has('drinks?|sips?') || has('pots?|ladle|coconut'))) {
    return StageCue(
        _s(3.0, [
          _a('A', [
            {'t': 0, 'x': 0, 'face': 0.3, 'front': [12, 50]},
            {'t': 0.8, 'front': 'mouth', 'mouth': 0.4},
            {'t': 1.8, 'front': 'mouth', 'eyes': 1, 'look_up': 0.6},
            {'t': 2.4, 'front': [12, 52], 'eyes': 0, 'mouth': 0, 'expr': 'smile'},
          ])
        ], things: [
          _t(has('sambar|curry|soup|rasam|payasam') ? 'ladle' : 'pot', has('sambar|curry|soup|rasam|payasam') ? 56 : 30, [{'t': 0, 'in': 'A.hand', 'turn': 0}, {'t': 0.8, 'turn': -40}, {'t': 1.8, 'turn': -70}, {'t': 2.4, 'turn': 0}])
        ], zoom: 2.2),
        [a],
        sounds: [(0.9, 'drip', 0.9)]);
  }
  if (has('snores?|snoring|sleeps?|sleeping|falls? asleep|asleep')) {
    return StageCue(
        _s(3.4, [
          _a('A', [
            for (var i = 0; i < 5; i++) {'t': i * 0.85, 'x': 105, 'y': 15.0 + (i.isEven ? 0 : 3), 'lean': -89, 'eyes': 1, 'mouth': i.isEven ? 0.05 : 0.42, 'expr': 'smile', 'front': 'belly'},
          ])
        ], things: [
          if (has('tree')) _t('coconut tree', 430, [{'t': 0, 'x': -150}], behind: true),
          _t('mat', 135, [{'t': 0, 'x': 0, 'y': 3}], behind: true)
        ], fx: [
          _f('zzz', 0.2, 3.4, at: 'A.head')
        ], zoom: 1.9),
        [a],
        sounds: [(0.85, 'rumble', 0.35), (2.55, 'rumble', 0.35)]);
  }
  if (has('looks?|searches|checks?|peeks?|crawls?') && has('under') && has('cot|bed|table')) {
    return StageCue(
        _s(3.4, [
          _a('A', [
            {'t': 0, 'x': -190, 'way': 'walk', 'face': 1},
            {'t': 0.9, 'x': -118, 'way': 'stand', 'face': 0.9, 'stoop': 1, 'lean': 0},
            {'t': 1.5, 'lean': 58, 'front': [16, 16], 'back': [6, 12], 'expr': 'confused'},
            {'t': 2.3, 'lean': 64},
            {'t': 2.8, 'lean': 52, 'expr': 'surprised', 'mouth': 0.4},
          ])
        ], things: [
          _t('cot', 170, [{'t': 0, 'x': 130}])
        ]),
        [a],
        sounds: [(1.0, 'rustle', 0.7)]);
  }
  if (has('window|shutters?') && has('clos(?:es?|ing)|shuts?|opens?')) {
    final opens = has('opens?');
    return StageCue(
        _s(3.0, [
          _a('A', [
            {'t': 0, 'x': -110, 'face': 0.8},
            {'t': 0.7, 'x': -76, 'front': [20, 72], 'back': [12, 74]},
            {'t': 1.6, 'front': [26, 66], 'back': [17, 68], 'lean': 4},
            {'t': 2.3, 'front': null, 'back': null, 'lean': 0},
          ])
        ], things: [
          _t('window', 130, [{'t': 0, 'x': 40, 'y': 165, 'open': opens ? 0 : 1}, {'t': 0.8, 'open': opens ? 0 : 1}, {'t': 1.6, 'open': opens ? 1 : 0}], behind: true)
        ]),
        [a],
        sounds: [(0.8, 'creak', 0.8), if (!opens) (1.55, 'thud', 0.7)]);
  }
  if (has('digs?|digging') && (n != 1 || has('finds?|seed|discovers?|uncovers?'))) {
    final what = has('seed') ? 'seed' : thing(low.contains('find') ? low.substring(low.indexOf('find')) : '');
    return StageCue(
        _s(4.0, [
          _a('A', [
            {'t': 0, 'x': -64, 'way': 'kneel', 'face': 0.8, 'look_up': -0.6},
            for (var i = 0; i < 7; i++) {'t': 0.2 + i * 0.3, 'way': 'kneel', 'lean': i.isEven ? 16 : 9, 'front': [i.isEven ? 27 : 18, i.isEven ? 26 : 36], 'back': [i.isEven ? 16 : 25, i.isEven ? 36 : 26]},
            if (what != null) {'t': 2.6, 'way': 'kneel', 'lean': 8, 'front': [22, 34], 'back': [18, 32], 'expr': 'surprised'},
            if (what != null) {'t': 3.3, 'way': 'kneel', 'lean': 0, 'front': [15, 46], 'back': [10, 44], 'mouth': 0.5, 'look_up': -0.5},
          ])
        ], things: [
          _t('hole', 62, [{'t': 0, 'x': 14, 'y': 3}], behind: true),
          if (what != null) _t(what, 30, [{'t': 0, 'x': 14, 'hide': 1}, {'t': 2.4, 'x': 14, 'y': 4}, {'t': 2.6, 'in': 'A.hand'}]),
        ], fx: [
          _f('dirt', 0.2, 2.3, x: 14, y: 6),
          if (what != null) _f('sparkle', 2.8, 4.0, at: 'A.hand')
        ], zoom: 2.2),
        [a],
        sounds: [(0.2, 'scrape', 0.8), (0.9, 'scrape', 0.8), (1.6, 'scrape', 0.8), if (what != null) (2.7, 'sparkle', 0.8)]);
  }
  if (has('torch|flashlight')) {
    return StageCue(
        _s(3.2, [
          _a('A', [
            {'t': 0, 'x': -150, 'face': 0.9, 'expr': 'worried', 'front': [22, 56]},
            {'t': 1.2, 'front': [22, 66]},
            {'t': 2.2, 'front': [22, 52]},
            {'t': 3.0, 'front': [22, 62]},
          ])
        ], things: [
          _t('torch', 40, [{'t': 0, 'in': 'A.hand', 'turn': -4}])
        ], fx: [
          if (night) _f('dark', 0, 3.2),
          _f('beam', 0.4, 3.2, at: 'A.hand')
        ], zoom: 1.5),
        [a],
        sounds: [(0.35, 'click', 0.8)]);
  }
  if (has('lights?|lighting') && has('lamp|candle|diya|vilakku')) {
    return StageCue(
        _s(3.2, [
          _a('A', [
            {'t': 0, 'x': -66, 'way': 'kneel', 'face': 0.8, 'look_up': -0.4},
            {'t': 0.9, 'way': 'kneel', 'front': [26, 32], 'lean': 6},
            {'t': 1.7, 'way': 'kneel', 'front': [18, 38], 'lean': 0, 'expr': 'smile'},
          ])
        ], things: [
          _t('lamp', 46, [{'t': 0, 'x': 16, 'y': 8, 'open': 0}, {'t': 1.1, 'open': 0}, {'t': 1.6, 'open': 1}])
        ], zoom: 2.2),
        [a],
        sounds: [(1.1, 'crackle', 0.8), (1.3, 'chimes', 0.5)],
        weather: 'light');
  }
  if (has('danc(?:es?|ing)')) {
    final p = who.take(4).toList();
    return StageCue(
        _s(4.0, [
          for (var i = 0; i < p.length; i++)
            _a('ABCD'[i], [
              for (var q = 0; q < 10; q++)
                {
                  't': q * 0.42,
                  'x': (i - (p.length - 1) / 2) * 125 + (q % 4 < 2 ? -12 : 12),
                  'y': q.isOdd ? 13.0 : 0,
                  'lean': q % 4 < 2 ? -8 : 8,
                  'face': q % 4 < 2 ? -0.5 : 0.5,
                  'front': const [[18, 92], [20, 60], [10, 100], [22, 72]][(q + i) % 4],
                  'back': const [[-20, 60], [-18, 94], [-22, 72], [-8, 100]][(q + i) % 4],
                  'mouth': 0.4,
                },
            ])
        ], fx: [
          _f('notes', 0.2, 4.0, at: 'A.head')
        ]),
        p,
        sounds: [for (var q = 0; q < 9; q++) (q * 0.42, 'jingle', 0.5)]);
  }
  if (has('laughs?|laughing|giggles?') && (n > 1 || people.isEmpty) && !has('helps?')) {
    final p = who.take(4).toList();
    return StageCue(
        _s(3.0, [
          for (var i = 0; i < p.length; i++)
            _a('ABCD'[i], [
              for (var q = 0; q < 9; q++)
                {
                  't': q * 0.36,
                  'x': (i - (p.length - 1) / 2) * 112,
                  'face': i < p.length / 2 ? 0.4 : -0.4,
                  'lean': (q + i).isEven ? -7 : 4,
                  'y': (q + i).isEven ? 4 : 0,
                  'expr': 'laugh',
                  'mouth': q.isEven ? 0.9 : 0.6,
                  'eyes': q % 5 == 4 ? 0 : 1,
                  'front': i.isEven ? 'belly' : [10, 58],
                  if (i.isEven) 'back': [-4, 44],
                },
            ])
        ])
          ..['again'] = 0.0,
        p,
        sounds: [(0, 'pluck', 0.4)]);
  }
  if (has('sweeps?|sweeping') && n != 1) {
    return StageCue(
        _s(3.2, [
          _a('A', [
            for (var q = 0; q < 8; q++) {'t': q * 0.42, 'x': -50.0 + q * 9, 'face': 0.7, 'lean': q.isEven ? 6 : 11, 'front': [q.isEven ? 14 : 24, 44], 'back': [q.isEven ? 6 : 15, 52]},
          ])
        ], things: [
          _t('broom', 92, [for (var q = 0; q < 8; q++) {'t': q * 0.42, 'in': 'A.hand', 'turn': q.isEven ? 196 : 158}])
        ], fx: [
          _f('dust', 0.2, 3.2, x: 40)
        ]),
        [a],
        sounds: [for (var q = 0; q < 4; q++) (q * 0.84, 'scrape', 0.6)]);
  }
  if (has('opens?') && has('box|chest|trunk|parcel|suitcase')) {
    final out = thing(low.replaceAll(RegExp(r'\b(box|chest|trunk|parcel|suitcase)\b'), ''));
    return StageCue(
        _s(3.4, [
          _a('A', [
            {'t': 0, 'x': -78, 'way': 'kneel', 'face': 0.8, 'look_up': -0.4},
            {'t': 0.8, 'way': 'kneel', 'front': [26, 48], 'back': [20, 44]},
            {'t': 1.5, 'way': 'kneel', 'front': [22, 72], 'back': [14, 66], 'expr': 'surprised', 'mouth': 0.6},
          ])
        ], things: [
          _t('box', 90, [{'t': 0, 'x': 26, 'open': 0}, {'t': 0.9, 'open': 0}, {'t': 1.5, 'open': 1}]),
          if (out != null) _t(out, 44, [{'t': 0, 'x': 26, 'y': 40, 'hide': 1}, {'t': 1.4, 'x': 26, 'y': 60}, {'t': 2.2, 'x': 26, 'y': 135}]),
        ], fx: [
          _f('sparkle', 1.5, 3.4, x: 26, y: 100)
        ]),
        [a],
        sounds: [(0.9, 'creak', 0.8), (1.5, 'sparkle', 0.8)]);
  }
  return null;
}

/// Asks Gemini to stage a line the app can't act yet.
String stagePrompt(String line, List<String> who, {String detail = ''}) => '''You animate 2D cartoon characters on a small stage, as JSON data. Stage exactly this line of a script:
"$line"
Actors: ${[for (var i = 0; i < who.length; i++) '${'ABCDE'[i]} = ${who[i]}'].join(', ')}.
${detail.isEmpty ? '' : 'Important, it must be like this: $detail\n'}Measures: x = pixels from the middle (right is +, keep -300..300). y = pixels above the ground (0 = standing). Children are 205 tall, adults 250. People standing next to each other are about 110 apart, touching about 80.
Format: {"length": seconds 2..6, "actors": [{"who": "A", "keys": [KEY, ...]}], "things": [THING, ...], "fx": [FX, ...]}
KEY: {"t": seconds, ...only what changes; values glide to the next key}
- "x", "y"; "way": stand, walk, run, sit, kneel, lie, back (seen from behind) or fly (birds only);
- "face": -1 left, 0 to us, 1 right. Two people doing something together face each other.
- "lean": degrees, turns the whole body around the feet (90 = lying on the right side; use y 15 when lying).
- "front", "back": where the hand is. front = the hand on the side they face. Either [forward, up] in % of body height
  (hanging [14,34], chest [6,55], pointing ahead [24,60], above the head [8,100]; an arm reaches about 26 from the shoulder at [10,60]),
  or a spot on the body: "head", "mouth", "belly", or on someone else: "B.ear", "B.hand". null = let it hang.
- "expr": smile, angry, blank, confused, dazed, smug, surprised or worried; "mouth": 0..1; "eyes": 1 = closed; "look_up": -1..1; "shake": 0..4.
THING: {"what": name, "size": pixels, "behind": true if it stands behind people, "keys": [{"t", "x", "y", "turn": degrees, "in": "A.hand" (held; null = let go), "hide": true, "open": 0..1}]}
- names the app can draw: ${(stageThings.toList()..sort()).join(', ')}, ladle, book, money, letter, murukku. Other names only if the line needs them.
FX: {"what", "from", "to", "x", "y" or "at": "A.head"}: ${(stageFx.toList()..sort()).join(', ')}.
Make it clear and lively with a start, the action and a reaction: 4 to 14 keys per actor.
Answer with ONLY the JSON.''';
