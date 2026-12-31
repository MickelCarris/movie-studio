// Everyday moments any story uses: leaning over a well, climbing down on a rope,
// fainting into somebody's arms, a tap on the shoulder, a finger on the lips.
import 'stage_acts.dart' show StageCue;

typedef _K = Map<String, Object?>;
_K _a(String who, List<_K> keys) => {'who': who, 'keys': keys};
_K _t(String what, double size, List<_K> keys, {bool behind = false}) => {'what': what, 'size': size, if (behind) 'behind': 1, 'keys': keys};
_K _f(String what, double from, double to, {double x = 0, double y = 0, String? at}) => {'what': what, 'from': from, 'to': to, 'x': x, 'y': y, if (at != null) 'at': at};
_K _s(double length, List<_K> actors, {List<_K> things = const [], List<_K> fx = const [], double? zoom, _K? sink, bool rope = false}) =>
    {'length': length, 'actors': actors, 'things': things, 'fx': fx, if (things.any((t) => t['what'] == 'well front')) ...{'at': 'well', 'wellX': ((things.firstWhere((t) => t['what'] == 'well front')['keys'] as List).first as Map)['x']}, if (zoom != null) 'zoom': zoom, if (sink != null) 'sink': sink, if (rope) 'rope': 1};

/// The village well: its mouth behind the people, its front before them.
List<_K> _well(double x) => [_t('well mouth', 190, [{'t': 0, 'x': x}], behind: true), _t('well front', 190, [{'t': 0, 'x': x}])];

/// The everyday moment [text] describes, or null. [people] in the order of the
/// line; [crow] a crow named; [present] everybody in the scene; [thing] what is
/// named in it ("murukku"); [place] where it happens.
StageCue? dailyFor(String text, {required List<String> people, required List<String> present, String? crow, String? thing, String? place, bool night = false}) {
  final low = text.toLowerCase();
  bool has(String r) => RegExp('\\b(?:$r)\\b').hasMatch(low);
  bool owns(String n) => low.contains("${n.toLowerCase()}'s");
  final doers = people.where((n) => !owns(n)).toList();
  final one = doers.firstOrNull, two = people.where((n) => n != one).firstOrNull;
  final watcher = present.where((n) => !people.contains(n)).firstOrNull;
  final dim = night ? [{..._f('gloom', 0, 7), 'much': 0.35}] : const <_K>[];
  final well = has('well');
  if (has('while') && doers.length > 1) return null; // each is busy with something else

  if (one != null && two != null && has('faints?|falls?|collapses?|jumps?|leaps?|runs?') && has("arms|lap") && has('into|in')) {
    final faint = has('faints?|collapses?');
    return StageCue(
        _s(3.6, [
          // the one who falls lies in front of the one who holds
          _a('B', [
            {'t': 0, 'x': 75, 'face': -0.6},
            {'t': 1.0, 'expr': 'surprised', 'mouth': 0.5, 'front': [20, 52]},
            {'t': 1.6, 'x': 68, 'front': 'A.shoulder', 'back': 'A.chest', 'expr': faint ? 'worried' : 'smile', 'look_up': -0.4},
          ]),
          _a('A', [
            {'t': 0, 'x': faint ? -45 : -190, 'face': faint ? 0 : 1, 'way': faint ? 'stand' : 'run', 'expr': faint ? 'dazed' : 'worried'},
            if (faint) {'t': 0.8, 'x': -45, 'lean': -4, 'eyes': 0.6},
            if (faint) {'t': 1.5, 'x': -60, 'lean': 28, 'crouch': 1.2, 'eyes': 1, 'expr': 'dazed'},
            if (faint) {'t': 3.4, 'x': -62, 'lean': 30, 'crouch': 1.5, 'eyes': 1},
            if (!faint) {'t': 1.1, 'x': -8, 'way': 'stand', 'face': 0.8, 'front': 'B.shoulder', 'back': 'B.chest', 'eyes': 0.9},
          ]),
        ], fx: [
          if (faint) _f('stars', 1.6, 3.6, at: 'A.head'),
          ...dim,
        ], zoom: 1.95),
        [one, two],
        sounds: faint ? const [(0.7, 'chimes', 0.4), (1.5, 'thud', 0.5)] : const [(0, 'steps', 0.6), (1.1, 'rustle', 0.5)]);
  }

  // ---- the well
  if (one != null && thing != null && has('drops?|throws?|loses?|tosses|knocks?') && has('into|in|down') && (well || place == 'well' && has('water'))) {
    return StageCue(
        _s(3.8, [
          _a('A', [
            {'t': 0, 'x': -112, 'face': 0.7, 'front': [18, 52], 'expr': 'smile'},
            {'t': 0.9, 'front': [22, 54], 'expr': has('throws?|tosses') ? 'blank' : 'surprised'},
            {'t': 1.2, 'front': [27, 60], 'mouth': 0.6, 'expr': has('throws?|tosses') ? 'smile' : 'surprised', 'lean': 5},
            {'t': 2.0, 'front': [24, 52], 'look_up': -0.9, 'lean': 8},
            {'t': 3.0, 'front': null, 'lean': 0, 'expr': 'worried', 'mouth': 0},
          ])
        ], things: [
          _t(thing, 36, [{'t': 0, 'in': 'A.hand', 'y': 5}, {'t': 0.95, 'in': 'A.hand', 'y': 5}, {'t': 1.0, 'x': -55, 'y': 128}, {'t': 1.3, 'x': -8, 'y': 150, 'turn': 90}, {'t': 1.75, 'x': 6, 'y': 76, 'turn': 240}, {'t': 1.8, 'x': 6, 'y': 70, 'hide': 1}], behind: false),
          ..._well(0),
        ], fx: [
          {..._f('splash', 2.1, 3.0, y: 78), 'colour': 'water'},
          ...dim,
        ], zoom: 1.75),
        [one],
        sounds: const [(1.0, 'whoosh', 0.5), (2.1, 'drip', 1.0), (2.15, 'bubbles', 0.7)]);
  }
  if ((well || place == 'well') && has('throws?|flies|comes?|shoots?|tosse[sd]?') && has('back|out|up') && (people.isEmpty || has('hand')) && thing != null) {
    final w = watcher ?? present.firstOrNull ?? two;
    return StageCue(
        _s(3.6, [
          if (w != null)
            _a('A', [
              {'t': 0, 'x': -130, 'face': 0.7, 'look_up': -0.5, 'expr': 'worried'},
              {'t': 1.2, 'look_up': 0.8, 'expr': 'surprised', 'mouth': 0.5},
              {'t': 2.1, 'x': -120, 'front': [18, 70], 'back': [14, 66]},
              {'t': 2.5, 'front': [14, 50], 'back': [16, 46], 'look_up': -0.5, 'expr': 'confused'},
            ])
        ], things: [
          _t(thing, 36, [
            {'t': 0, 'x': 70, 'y': 40, 'hide': 1},
            {'t': 1.0, 'x': 70, 'y': 60},
            {'t': 1.6, 'x': 10, 'y': 260, 'turn': 300},
            {'t': 2.2, 'in': 'A.hand', 'y': 6, 'turn': 720},
          ]),
          ..._well(75)
        ], fx: [
          {..._f('splash', 0.3, 1.3, x: 75, y: 80), 'colour': 'water'},
          ...dim,
        ], zoom: 1.6),
        [if (w != null) w],
        sounds: const [(0.3, 'drip', 1.0), (0.4, 'bubbles', 0.7), (1.0, 'whoosh', 0.8), (2.2, 'click', 0.6)]);
  }
  if (one != null && has('leans?|peers?|peeks?|looks?|bends?') && (has('over the edge|over the side|down the well') || well && has('into|over|down|in'))) {
    final n = doers.take(2).toList();
    return StageCue(
        _s(3.8, [
          for (var i = 0; i < n.length; i++)
            _a('AB'[i], [
              {'t': 0, 'x': (i == 0 ? -165.0 : 165.0), 'way': 'walk', 'face': i == 0 ? 1 : -1},
              {'t': 0.8, 'x': (i == 0 ? -82.0 : 82.0), 'way': 'stand', 'face': i == 0 ? 0.8 : -0.8, 'look_up': -0.6},
              {'t': 1.6, 'lean': i == 0 ? 20 : -20, 'front': [20, 44], 'look_up': -1, 'expr': 'blank'},
              {'t': 2.8, 'lean': i == 0 ? 25 : -25, 'expr': 'worried', 'mouth': 0.15},
            ])
        ], things: [
          ..._well(0)
        ], fx: [
          ...dim,
          if (has('eyes')) _f('eyes', 1.9, 3.8, y: 79),
        ], zoom: 1.75),
        n,
        sounds: const [(0, 'step', 0.5), (0.4, 'step', 0.5), (2.2, 'drip', 0.9)]);
  }
  if (one != null && has('climbs?|goes|lowers?|comes?|slides?') && has('down') && (well || has('rope|hole|dark|darkness|pit|shaft')) && !has('tree|stairs|steps|ladder')) {
    final h = people.where((n) => n != one).firstOrNull ?? watcher;
    return StageCue(
        _s(4.4, [
          _a('A', [
            {'t': 0, 'x': 0, 'y': 78, 'face': -0.4, 'expr': 'worried', 'front': [6, 88], 'back': [4, 80]},
            {'t': 3.6, 'x': 0, 'y': 78, 'face': 0, 'look_up': 0.5, 'front': [6, 92], 'back': [4, 84]},
          ]),
          if (h != null)
            _a('B', [
              {'t': 0, 'x': 175, 'face': -0.8, 'expr': 'worried', 'front': [20, 50], 'back': [16, 44], 'lean': 4},
              {'t': 2.0, 'look_up': -0.6, 'lean': 7},
              {'t': 3.4, 'shake': 1, 'lean': 5},
            ])
        ], things: [
          ..._well(0),
        ], fx: dim, zoom: 1.6, sink: const {'who': 'A', 'start': 0.4, 'until': 3.4, 'from': 0, 'to': 240}, rope: h != null),
        [one, if (h != null) h],
        sounds: const [(0.4, 'creak', 0.6), (1.4, 'creak', 0.6), (2.4, 'creak', 0.5), (3.4, 'drip', 0.8)]);
  }
  if (one != null && has('comes? up|climbs? (?:up|out)|rises?|crawls? out') && (well || has('rope|hole|instead|dark'))) {
    final h = people.where((n) => n != one).firstOrNull ?? watcher;
    // "Bala pulls. Meena comes up instead": the one who comes is named right before it
    final up = people.lastWhere((n) => low.indexOf(n.toLowerCase()) < low.indexOf(RegExp('comes? up|climbs? (?:up|out)|rises?|crawls? out')), orElse: () => one);
    final puller = people.where((n) => n != up).firstOrNull ?? h;
    return StageCue(
        _s(4.4, [
          _a('A', [
            {'t': 0, 'x': 0, 'y': 78, 'face': 0.5, 'expr': has('smil\\w+') ? 'smile' : 'worried', 'front': [6, 90]},
            {'t': 3.2, 'x': 0, 'y': 78, 'face': 0.6, 'expr': has('smil\\w+') ? 'smile' : 'worried'},
          ]),
          if (puller != null)
            _a('B', [
              for (var i = 0; i < 4; i++) ...[{'t': i * 0.7, 'x': 170, 'face': -0.8, 'lean': 4, 'front': [22, 52], 'back': [18, 46], 'expr': 'worried'}, {'t': i * 0.7 + 0.4, 'x': 178, 'lean': 16, 'front': [16, 48]}],
              {'t': 3.0, 'x': 178, 'lean': 0, 'expr': 'surprised', 'mouth': 0.6},
              {'t': 3.6, 'x': 190, 'shake': 1.5},
            ])
        ], things: [
          ..._well(0),
        ], fx: dim, zoom: 1.6, sink: const {'who': 'A', 'start': 0.3, 'until': 3.0, 'from': 240, 'to': 78}, rope: puller != null),
        [up, if (puller != null) puller],
        sounds: const [(0, 'creak', 0.7), (0.7, 'creak', 0.7), (1.4, 'creak', 0.7), (2.1, 'creak', 0.7), (3.0, 'cluster', 0.7)]);
  }
  if (has('rope') && has('stops?|slides?|pulls?|jerks?|tugs?|moves?|shakes?|tightens?|goes') && !doers.any((n) => RegExp('${RegExp.escape(n.toLowerCase())} (?:pulls?|tugs?|ties|holds?)').hasMatch(low))) {
    final h = two ?? people.firstOrNull ?? watcher ?? present.firstOrNull;
    if (h == null) return null;
    final tugs = has('four times') ? 4 : has('three times') ? 3 : has('twice') ? 2 : has('pulls?|jerks?|tugs?') ? 1 : 0, slides = has('slides?|goes|runs?');
    return StageCue(
        _s(3.0 + tugs * 0.55, [
          _a('A', [
            {'t': 0, 'x': 120, 'face': -0.8, 'front': [20, 50], 'back': [16, 44], 'expr': 'worried'},
            if (slides) for (var i = 0; i < 8; i++) {'t': 0.3 + i * 0.3, 'front': [i.isEven ? 23 : 17, 50], 'back': [i.isEven ? 13 : 19, 44]},
            if (tugs > 0) {'t': 0.9, 'expr': 'blank'},
            for (var i = 0; i < tugs; i++) ...[
              {'t': 1.2 + i * 0.75, 'x': 120, 'lean': 0},
              {'t': 1.3 + i * 0.75, 'x': 108, 'lean': -9, 'expr': i > 1 ? 'surprised' : 'worried', 'mouth': i > 1 ? 0.4 : 0.1},
              {'t': 1.65 + i * 0.75, 'x': 120, 'lean': 0},
            ],
          ])
        ], things: [
          ..._well(-60),
        ], fx: dim, zoom: 1.8, rope: true)
          ..['ropeTo'] = [-60, 92],
        [h],
        sounds: [if (slides) (0.2, 'scrape', 0.6), if (slides) (1.2, 'scrape', 0.6), for (var i = 0; i < tugs; i++) (1.28 + i * 0.75, 'creak', 0.9), if (tugs > 2) (1.3 + (tugs - 1) * 0.75, 'cluster', 0.8)]);
  }
  if (one != null && has('ties|tie|tying|knots?') && has('rope') && has('waist|around|round|tree|end|holds?')) {
    final h = two ?? watcher;
    return StageCue(
        _s(3.8, [
          _a('A', [
            {'t': 0, 'x': -75, 'face': 0.3, 'look_up': -0.7, 'front': [10, 42], 'back': [-8, 42]},
            for (var i = 0; i < 6; i++) {'t': 0.4 + i * 0.35, 'front': [i.isEven ? 13 : 5, 42], 'back': [i.isEven ? -4 : -11, 42]},
            {'t': 2.8, 'front': [8, 43], 'back': null, 'look_up': 0.1, 'face': 0.7, 'expr': 'blank'},
          ]),
          if (h != null) _a('B', [{'t': 0, 'x': 105, 'face': -0.8, 'front': [20, 48], 'back': [16, 42], 'expr': 'worried'}, {'t': 3.0, 'look_up': -0.2}])
        ], things: [
          _t('rope knot', 40, [{'t': 0, 'in': 'A.belly', 'y': -2}])
        ], fx: dim, zoom: 1.9, rope: h != null),
        [one, if (h != null) h],
        sounds: const [(0.4, 'rustle', 0.6), (1.3, 'rustle', 0.6), (2.4, 'creak', 0.4)]);
  }

  // ---- small human things
  if (one != null && has('points?|pointing') && !has('points? out|gun|stick')) {
    final up = has('sky|up|moon|stars?|sun|tree|roof|bird|crow'), down = has('ground|down|floor|footprints?|shadow|feet'), at = two;
    final (double, double) aim = up ? (25.0, 82.0) : down ? (22.0, 38.0) : (29.0, 66.0);
    return StageCue(
        _s(3.0, [
          _a('A', [
            {'t': 0, 'x': at == null ? 0 : -75, 'face': 0.4, 'expr': 'blank'},
            {'t': 0.8, 'front': [aim.$1, aim.$2], 'hand': 'point', 'face': 0.75, 'look_up': up ? 0.8 : down ? -0.8 : 0.1, 'expr': 'surprised', 'mouth': 0.3},
            {'t': 1.5, 'front': [aim.$1 - 2, aim.$2 - 1.5], 'hand': 'point', 'mouth': 0.1},
            {'t': 1.8, 'front': [aim.$1 + 0.5, aim.$2 + 0.5], 'hand': 'point', 'mouth': 0.3},
          ]),
          if (at != null) _a('B', [{'t': 0, 'x': 85, 'face': -0.6}, {'t': 1.3, 'expr': 'surprised'}]),
        ], fx: dim, zoom: at == null ? 2.1 : 1.9),
        [one, if (at != null) at],
        sounds: const [(0.6, 'whoosh', 0.3)]);
  }
  if (doers.isNotEmpty && has('finger') && has('lips|mouth') || doers.isNotEmpty && has('shush(?:es)?|hush(?:es)?')) {
    final n = doers.take(3).toList();
    return StageCue(
        _s(3.0, [
          for (var i = 0; i < n.length; i++)
            _a('ABC'[i], [
              {'t': 0, 'x': (i - (n.length - 1) / 2) * 120, 'face': 0, 'expr': 'blank'},
              {'t': 1.4, 'front': [5, 66], 'hand': 'point', 'expr': has('smil\\w+') || n.length > 1 ? 'smile' : 'blank'},
              {'t': 2.8, 'front': [5, 66]},
            ])
        ], fx: dim, zoom: n.length > 1 ? 1.8 : 2.2),
        n,
        sounds: const [(1.3, 'whispers', 0.6)]);
  }
  if (doers.isNotEmpty && has('covers?|covering|hides?|shuts?|holds?') && has('mouth|eyes|ears|face') && !has('blanket|with (?:the|a)|lamp|foot')) {
    final n = doers.take(2).toList(), mouth = has('mouth'), eyes = has('eyes|face');
    return StageCue(
        _s(3.2, [
          for (var i = 0; i < n.length; i++)
            _a('AB'[i], [
              {'t': 0, 'x': n.length == 1 ? 0 : i == 0 ? -75 : 75, 'face': 0.1, 'expr': 'surprised', if (mouth) 'mouth': 0.5},
              {'t': 0.7, 'front': mouth ? [2, 67] : eyes ? [6, 78] : [13, 77], if (!mouth) 'back': eyes ? [-6, 78] : [-13, 77], 'hand': 'flat', 'hand_back': 'flat', 'expr': 'worried', 'mouth': 0, if (!mouth) 'eyes': eyes ? 1 : 0.8},
              {'t': 1.6, 'shake': 0.8},
            ])
        ], fx: dim, zoom: n.length == 1 ? 2.25 : 1.95),
        n,
        sounds: const [(0.5, 'rustle', 0.4)]);
  }
  if (one != null && two != null && has('taps?|pats?|touch(?:es)?|pokes?') && has('shoulder|back|arm|head')) {
    return StageCue(
        _s(3.6, [
          _a('A', [
            {'t': 0, 'x': -200, 'way': 'walk', 'face': 1},
            {'t': 1.1, 'x': -72, 'way': 'stand', 'face': 0.8},
            {'t': 1.5, 'front': 'B.shoulder'},
            {'t': 1.7, 'front': [18, 66]},
            {'t': 1.9, 'front': 'B.shoulder'},
            {'t': 2.3, 'front': null, 'expr': 'smile'},
          ]),
          _a('B', [
            {'t': 0, 'x': 25, 'face': 0.6},
            {'t': 2.0, 'expr': 'surprised'},
            {'t': 2.5, 'face': -0.8, 'expr': 'surprised', 'mouth': 0.3},
          ])
        ], fx: dim, zoom: 1.85),
        [one, two],
        sounds: const [(0, 'walk', 0.5), (1.5, 'click', 0.5), (1.9, 'click', 0.5)]);
  }
  if (one != null && has('dries|drying|wipes?|wiping|rubs?') && has('hair|face|head|hands?|towel')) {
    final stops = has('stops?'), b = two ?? (stops ? watcher : null);
    return StageCue(
        _s(3.2, [
          _a('A', [
            for (var i = 0; i < 7; i++) {'t': i * 0.22, 'x': b == null ? 0 : -65, 'face': 0.1, 'lean': i.isEven ? 3 : -3, 'front': [i.isEven ? 9 : 14, 90], 'back': [i.isEven ? -14 : -9, 90], 'look_up': -0.4},
            if (stops) {'t': 1.8, 'lean': 0, 'front': [12, 62], 'back': null, 'face': 0.8, 'look_up': 0.1, 'expr': 'surprised'},
          ]),
          if (b != null) _a('B', [{'t': 0, 'x': 75, 'face': -0.7}])
        ], things: [
          _t('towel', 54, [{'t': 0, 'in': 'A.head', 'y': -7, 'turn': 90}, if (stops) {'t': 1.75, 'in': 'A.head', 'y': -7, 'turn': 90}, if (stops) {'t': 1.8, 'in': 'A.hand', 'y': -8, 'turn': 0}])
        ], fx: dim, zoom: 1.95),
        [one, if (b != null) b],
        sounds: const [(0, 'rustle', 0.6), (0.8, 'rustle', 0.5)]);
  }
  if (one != null && has('rolls?') && has('eyes')) {
    return StageCue(
        _s(2.4, [
          _a('A', [
            {'t': 0, 'x': 0, 'face': 0.3, 'expr': 'blank', 'look_up': 0},
            {'t': 0.5, 'look_up': 0.9, 'face': 0.7},
            {'t': 1.1, 'look_up': 1, 'face': -0.6, 'expr': 'smug'},
            {'t': 1.8, 'look_up': 0, 'face': 0, 'lean': -4, 'eyes': 0.5},
          ])
        ], zoom: 2.25),
        [one],
        sounds: const [(0.5, 'whoosh', 0.3)]);
  }
  if (people.isNotEmpty && has('hands?|fingers?|legs?|knees|voice') && has('shak(?:es?|ing)|trembl(?:es?|ing)|shiver(?:s|ing)?') && !has("holds?|holding|gives?|lifts?|in (?:his|her|\\w+'s) hands?")) {
    return StageCue(
        _s(2.8, [
          _a('A', [
            {'t': 0, 'x': 0, 'face': 0.2, 'look_up': -0.7, 'expr': 'worried', 'front': [14, 50], 'back': [-4, 50], 'shake': 1.6},
            {'t': 1.6, 'look_up': 0.1, 'mouth': 0.2, 'shake': 2},
          ])
        ], fx: dim, zoom: 2.2),
        [people.first],
        sounds: const [(0, 'pulse', 0.6)]);
  }
  if (one != null && has('notice|poster|paper|sign|photo|letter') && has('nails?|sticks?|hangs?|puts? up|pins?|tears?|rips?|pulls?') && !has('pulls? out|puts? away')) {
    final off = has('tears?|rips?|down');
    return StageCue(
        _s(3.6, [
          _a('A', [
            {'t': 0, 'x': -45, 'face': 0.6, 'expr': 'angry'},
            if (!off) for (var i = 0; i < 5; i++) ...[{'t': 0.5 + i * 0.5, 'front': [10, 84], 'back': [24, 66]}, {'t': 0.7 + i * 0.5, 'front': [23, 76], 'back': [24, 66]}],
            if (off) {'t': 1.0, 'front': [25, 74], 'expr': 'blank'},
            if (off) {'t': 1.5, 'front': [10, 44], 'lean': -7, 'expr': 'angry'},
            if (off) {'t': 2.4, 'lean': 0, 'front': [14, 46], 'expr': 'blank'},
          ])
        ], things: [
          _t('coconut tree', 470, [{'t': 0, 'x': 34}], behind: true),
          _t('letter', 70, [{'t': 0, 'x': 40, 'y': 188}, if (off) {'t': 1.2, 'x': 40, 'y': 188}, if (off) {'t': 1.5, 'in': 'A.hand', 'turn': 24}], )
        ], zoom: 1.9),
        [one],
        sounds: off ? const [(1.2, 'crunch', 0.8), (1.3, 'rustle', 0.8)] : const [(0.7, 'thud', 0.7), (1.2, 'thud', 0.7), (1.7, 'thud', 0.7), (2.2, 'thud', 0.7), (2.7, 'thud', 0.7)]);
  }
  if (crow != null && has('lands?|sits?|perch(?:es)?|stands?') && has('head|shoulder|bald') && (people.isNotEmpty || watcher != null)) {
    final on = people.firstOrNull ?? watcher!, spot = has('shoulder') ? 'A.shoulder' : 'A.head';
    return StageCue(
        _s(3.6, [
          _a('A', [
            {'t': 0, 'x': 0, 'face': 0.2},
            {'t': 1.3, 'expr': 'surprised', 'look_up': 0.9, 'lean': 0},
            {'t': 1.45, 'lean': 3},
            {'t': 1.7, 'lean': 0},
            {'t': 2.6, 'expr': 'angry', 'look_up': 1},
          ]),
          _a('B', [
            {'t': 0, 'x': 260, 'y': 330, 'way': 'fly', 'face': -1},
            {'t': 1.3, 'x': spot == 'A.head' ? 0 : 26, 'y': spot == 'A.head' ? 221 : 140, 'way': 'stand', 'face': -0.6},
            {'t': 3.4, 'x': spot == 'A.head' ? 0 : 26, 'y': spot == 'A.head' ? 221 : 140, 'face': 0.6},
          ])
        ], zoom: 1.75),
        [on, crow],
        sounds: const [(0, 'flap', 0.9), (1.3, 'thud', 0.4)]);
  }
  if (has('candle|lamp|lantern') && has('is lit|lights up|lights itself|starts? burning|glows?|burns?|appears?') && people.isEmpty) {
    final w = present.take(2).toList();
    return StageCue(
        _s(4.2, [
          for (var i = 0; i < w.length; i++)
            _a('AB'[i], [
              {'t': 0, 'x': i == 0 ? -150 : -235, 'face': 0.5, 'expr': 'worried'},
              {'t': 1.9, 'face': 0.8, 'expr': 'surprised'},
              {'t': 2.8, 'x': i == 0 ? -165 : -245, 'expr': 'worried', 'shake': 1},
            ])
        ], things: [
          _t('lamp', 50, [{'t': 0, 'x': 110, 'y': 8, 'open': 0}, {'t': 1.6, 'open': 0}, {'t': 2.0, 'open': 1}])
        ], fx: [
          if (has('go out|goes out|thunder|dark')) _f('lightning', 0.1, 1.0),
          _f('dark', has('go out|goes out|thunder|dark') ? 0.7 : 0, 4.2),
        ], zoom: 1.6),
        w,
        sounds: const [(0.1, 'rumble', 0.8), (1.8, 'crackle', 0.7), (2.0, 'cluster', 0.6)]);
  }
  if (one != null && two != null && has('turns? to|turns? towards?|faces?|looks? at') && !has('light|lamp|leaf|leaves|slowly|tree|sky|ground|hand|shadow')) {
    return StageCue(
        _s(2.6, [
          _a('A', [
            {'t': 0, 'x': -70, 'face': -0.5},
            {'t': 1.0, 'face': 0.8, 'expr': 'surprised'},
            {'t': 2.2, 'expr': 'worried'},
          ]),
          _a('B', [{'t': 0, 'x': 70, 'face': -0.6}, {'t': 1.4, 'look_up': 0.1, 'expr': 'blank'}])
        ], fx: dim, zoom: 2.0),
        [one, two],
        sounds: const [(0.8, 'rustle', 0.3)]);
  }
  if (one != null && two != null && has('turns? (?:around|round|back)') && has('there|standing|behind')) {
    return StageCue(
        _s(4.0, [
          _a('B', [
            {'t': 0, 'x': -85, 'face': 0.6, 'expr': 'smile', 'fade': 1},
            {'t': 0.9, 'fade': 1},
            {'t': 1.5, 'fade': 0},
          ]),
          _a('A', [
            {'t': 0, 'x': 45, 'face': 0.7, 'expr': 'worried'},
            {'t': 1.6, 'face': 0.7},
            {'t': 2.3, 'face': -0.8, 'expr': 'surprised', 'mouth': 0.7},
            {'t': 2.8, 'x': 80, 'shake': 1.5, 'front': [10, 62]},
          ])
        ], fx: dim, zoom: 1.85),
        [one, two],
        sounds: const [(0, 'pulse', 0.7), (2.2, 'sting', 0.8)]);
  }
  return null;
}
