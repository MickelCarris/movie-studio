// Moments of the Golden Tree's story: stolen shadows, golden veins, a visitor at
// the window, leaves with faces, a hand from the bark. Suspense, never wounds.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'art.dart';
import 'cx.dart';
import 'stage_acts.dart' show StageCue;

typedef _K = Map<String, Object?>;
_K _a(String who, List<_K> keys) => {'who': who, 'keys': keys};
_K _t(String what, double size, List<_K> keys, {bool behind = false}) => {'what': what, 'size': size, if (behind) 'behind': 1, 'keys': keys};
_K _f(String what, double from, double to, {double x = 0, double y = 0, String? at}) => {'what': what, 'from': from, 'to': to, 'x': x, 'y': y, if (at != null) 'at': at};
_K _s(double length, List<_K> actors, {List<_K> things = const [], List<_K> fx = const [], double? zoom, _K? sink}) =>
    {'length': length, 'actors': actors, 'things': things, 'fx': fx, if (zoom != null) 'zoom': zoom, if (sink != null) 'sink': sink};

/// How high the window sill is, and where the window stands.
const _sill = 96.0, _winX = 135.0;
const _K _atWindow = {'who': 'B', 'start': 0, 'until': 0.01, 'from': 92, 'to': 92};

/// The moment [text] describes, or null. [people] in the order of the line,
/// [present] everybody of the scene, [visitor] who may stand outside the window,
/// [outside] who does, [lastOne] who the lines before were about.
StageCue? taleFor(String text, {required List<String> people, required List<String> present, String? visitor, Set<String> outside = const {}, String? lastOne, String? place}) {
  // Bala's room has its own wide window: the visitor stands behind that one
  final room = place != null && place.startsWith('bedroom');
  final wx = room ? 62.0 : _winX, sill = room ? 220.0 : _sill, winX = room ? 0.0 : _winX, winBack = room ? 'room window' : 'night window', winBars = room ? 'room bars' : 'window bars', winSize = room ? 300.0 : 190.0, near = room ? 1.45 : 1.7, ax = room ? -215.0 : -125.0;
  final low = text.toLowerCase();
  bool has(String r) => RegExp('\\b(?:$r)\\b').hasMatch(low);
  int at(String r) => RegExp('\\b(?:$r)\\b').firstMatch(low)?.start ?? 1 << 20;
  final one = people.firstOrNull ?? present.where((n) => !outside.contains(n) && n != visitor).firstOrNull;
  String? other(String? than) => people.where((n) => n != than).firstOrNull ?? present.where((n) => n != than && !outside.contains(n)).firstOrNull;
  final hers = RegExp(r"\b([a-z][a-z ]*?)'s\b").allMatches(low).map((m) => m[1]!.trim()).toList();
  bool isOwner(String n) => hers.any((h) => h.endsWith(n.toLowerCase()));
  final doers = people.where((n) => !isOwner(n)).toList();

  // ---- at the window, at night
  if (has('knocks?|taps?|knocking|tapping') && has('window')) {
    final inside = present.where((n) => n != visitor && !people.contains(n)).firstOrNull ?? (visitor == null ? one : null);
    if (inside == null) return null;
    return StageCue(
        _s(4.0, [
          _a('A', [
            {'t': 0, 'x': ax, 'way': 'sit', 'eyes': 1, 'expr': 'blank', 'lean': 5},
            {'t': 1.0, 'eyes': 1},
            {'t': 2.2, 'eyes': 0.55, 'expr': 'dazed'},
            {'t': 3.0, 'eyes': 0.4, 'face': 0.7, 'expr': 'dazed'},
          ]),
          if (visitor != null)
            _a('B', [
              {'t': 0, 'x': wx, 'y': sill, 'fade': 1, 'expr': 'smile', 'face': -0.25},
              {'t': 0.4, 'front': [10, 78], 'fade': 0.35},
              for (final k in const [0.6, 1.3, 2.0]) ...[{'t': k, 'front': [14, 80]}, {'t': k + 0.1, 'front': [9, 80]}],
              {'t': 2.6, 'front': null, 'fade': 0},
            ])
        ], things: [
          _t(winBack, winSize, [{'t': 0, 'x': winX, 'y': sill}], behind: true),
          _t(winBars, winSize, [{'t': 0, 'x': winX, 'y': sill}]),
        ], fx: [
          {..._f('gloom', 0, 4.0), 'much': 0.5},
        ], zoom: near, sink: visitor == null ? null : _atWindow),
        [inside, if (visitor != null) visitor],
        sounds: const [(0.6, 'knock', 0.8), (1.3, 'knock', 0.9), (2.0, 'knock', 1.0)]);
  }
  if (has('lamp|moon|light') && has('behind') && has('shadows?') && has('floor|ground|throws?|casts?|bars') && !has('girl|child|braids?') && people.isNotEmpty) {
    final who = doers.firstOrNull ?? people.first, sees = other(who), win = outside.contains(who) || has('window');
    return StageCue(
        _s(5.0, [
          if (sees != null)
            _a('A', [
              {'t': 0, 'x': ax, 'face': 0.7, 'expr': 'blank'},
              {'t': 1.2, 'look_up': -0.8, 'face': 0.5, 'expr': 'worried'},
              {'t': 2.8, 'look_up': 0.1, 'face': 0.8},
              {'t': 3.3, 'expr': 'surprised', 'mouth': 0.35, 'x': ax - 15, 'shake': 1.5, 'front': [8, 58]},
            ]),
          _a(sees == null ? 'A' : 'B', [
            {'t': 0, 'x': wx, 'y': win ? sill : 0, 'expr': 'smile', 'face': -0.3},
          ])
        ], things: [
          if (win) _t(winBack, winSize, [{'t': 0, 'x': winX, 'y': sill, 'open': 1}], behind: true),
          if (win) _t(winBars, winSize, [{'t': 0, 'x': winX, 'y': sill}]),
          if (win) _t('bar shadows', room ? 300 : 230, [{'t': 0, 'x': wx - 40, 'y': 4, 'open': 0}, {'t': 0.6, 'open': 0}, {'t': 1.5, 'open': 1}], behind: true),
        ], fx: [
          {..._f('gloom', 0, 5.0), 'much': 0.5},
        ], zoom: near, sink: !win ? null : sees != null ? _atWindow : {..._atWindow, 'who': 'A'}),
        [if (sees != null) sees, who],
        sounds: const [(0, 'pulse', 0.6), (3.1, 'sting', 0.7)]);
  }
  if (has('blows? out|puts? out') && has('lamp|light|candle') && people.isNotEmpty && outside.contains(people.first)) {
    final sees = other(people.first);
    return StageCue(
        _s(3.8, [
          if (sees != null)
            _a('A', [
              {'t': 0, 'x': ax, 'face': 0.7, 'expr': 'worried'},
              {'t': 1.7, 'expr': 'surprised', 'mouth': 0.4, 'shake': 2},
            ]),
          _a(sees == null ? 'A' : 'B', [
            {'t': 0, 'x': wx, 'y': sill, 'expr': 'smile', 'face': -0.3},
            {'t': 0.7, 'face': 0.7, 'expr': 'blank'},
            {'t': 1.1, 'mouth': 0.3, 'face': 0.8},
            {'t': 1.4, 'mouth': 0, 'fade': 0},
            {'t': 2.0, 'fade': 1},
          ])
        ], things: [
          _t(winBack, winSize, [{'t': 0, 'x': winX, 'y': sill, 'open': 1}, {'t': 1.2, 'open': 1}, {'t': 1.4, 'open': 0}], behind: true),
          _t(winBars, winSize, [{'t': 0, 'x': winX, 'y': sill}]),
        ], fx: [
          {..._f('gloom', 0, 3.8), 'much': 0.5},
          _f('dark', 1.35, 3.8),
        ], zoom: near, sink: sees == null ? {..._atWindow, 'who': 'A'} : _atWindow),
        [if (sees != null) sees, people.first],
        sounds: const [(1.1, 'whoosh', 0.8), (2.2, 'step', 0.7), (2.7, 'step', 0.5), (3.2, 'step', 0.35)],
        weather: 'dark');
  }
  if (has('chews?|chewing') && has('stops?|snaps?') && one != null) {
    return StageCue(
        _s(4.4, [
          _a('A', [
            {'t': 0, 'x': 0, 'way': 'sit', 'eyes': 1, 'mouth': 0.1, 'expr': 'blank'},
            for (var i = 0; i < 6; i++) {'t': 0.3 + i * 0.25, 'mouth': i.isEven ? 0.4 : 0.06, 'eyes': 1},
            {'t': 1.9, 'mouth': 0.05, 'eyes': 1},
            {'t': 3.3, 'eyes': 1, 'expr': 'blank'},
            {'t': 3.42, 'eyes': 0, 'expr': 'surprised', 'mouth': 0.12},
          ])
        ], things: [
          _t('murukku', 30, [{'t': 0, 'in': 'A.mouth', 'x': 5, 'y': -5}])
        ], zoom: 2.25),
        [one],
        sounds: const [(0.3, 'crunch', 0.5), (0.8, 'crunch', 0.5), (1.3, 'crunch', 0.5), (3.4, 'cluster', 0.7)]);
  }

  // ---- shadows
  if (has('spins?|turns?|twirls?|circles?') && has('round and round|looking at the ground|looking behind|looking for|look for') && one != null) {
    final sees = other(one);
    return StageCue(
        _s(4.2, [
          _a('A', [
            for (var i = 0; i < 9; i++) {'t': i * 0.36, 'x': (sees == null ? 0 : 45) + 16.0 * math.sin(i * 1.57), 'way': i % 4 == 3 ? 'back' : 'stand', 'face': const [0.9, 0.0, -0.9, 0.0][i % 4], 'look_up': -0.9, 'expr': 'worried'},
            {'t': 3.3, 'x': sees == null ? 0 : 45, 'way': 'stand', 'face': -0.3, 'look_up': -0.9, 'expr': 'surprised', 'mouth': 0.7, 'front': [18, 70], 'back': [-18, 70]},
          ]),
          if (sees != null)
            _a('B', [
              {'t': 0, 'x': -115, 'face': 0.7, 'expr': 'confused'},
              {'t': 2.4, 'look_up': -0.6},
            ])
        ], zoom: 1.75),
        [one, if (sees != null) sees],
        sounds: const [(0.1, 'step', 0.5), (0.5, 'step', 0.5), (0.9, 'step', 0.5), (1.3, 'step', 0.5), (1.7, 'step', 0.5), (2.1, 'step', 0.5), (2.5, 'step', 0.5), (3.2, 'cluster', 0.5)]);
  }
  if (has('skips?|skipping') && doers.isNotEmpty) {
    final own = doers.first, away = has('away|off'), tail = has('shadow') && has('moustache|mustache');
    final sees = present.where((n) => n != own && !outside.contains(n)).take(2).toList();
    return StageCue(
        _s(3.6, [
          for (var i = 0; i < sees.length; i++)
            _a('BC'[i], [
              {'t': 0, 'x': (away ? -190.0 : -10.0) + (away ? -80 : 105) * i, 'face': away ? 0.7 : -0.8, 'expr': 'confused'},
              {'t': 1.6, 'face': 0.8},
              {'t': 2.6, 'expr': 'surprised'},
            ]),
          // she passes in front of them
          _a('A', [
            for (var i = 0; i < 13; i++) {'t': i * 0.3, 'x': (away ? -60.0 : -330.0) + i * (away ? 44 : 52), 'y': i.isEven ? 0 : 15, 'way': 'walk', 'face': 1, 'expr': 'smile', if (i == 0) 'mouth': 0.2},
          ]),
        ], things: [
          if (tail)
            _t('moustache shadow', 205, [for (var i = 0; i < 13; i++) {'t': i * 0.3, 'x': (away ? -60.0 : -330.0) + i * (away ? 44 : 52)}], behind: true)
        ], fx: [
          if (!tail) _f('notes', 0, 3.6, at: 'A.head')
        ], zoom: 1.45),
        [own, ...sees],
        sounds: const [(0, 'hum', 0.6), (0.3, 'jingle', 0.5), (0.9, 'jingle', 0.5), (1.5, 'jingle', 0.5), (2.1, 'jingle', 0.4), (2.7, 'jingle', 0.3)]);
  }
  if (has('covers?|hides?|steps? on') && has('foot|feet|toe') && one != null) {
    return StageCue(
        _s(3.6, const [], things: [
          _t('foot on shadow', 420, [{'t': 0, 'x': 0, 'y': 40, 'open': 0}, {'t': 1.0, 'open': 0}, {'t': 2.5, 'open': 1}, {'t': 3.6, 'open': 1}])
        ], zoom: 1.3),
        const [],
        sounds: const [(1.1, 'scrape', 0.5), (1.9, 'scrape', 0.4)]);
  }
  if (has('shadow') && has('moustache|mustache') && !has('tears?|runs?|jumps?|flies|returns?|salutes?') && one != null) {
    final own = visitor != null && people.contains(visitor) ? visitor : one, sees = present.where((n) => n != own).firstOrNull;
    return StageCue(
        _s(4.2, [
          _a('A', [
            {'t': 0, 'x': -150, 'face': 0.3, 'expr': 'smile'},
          ]),
          if (sees != null)
            _a('B', [
              {'t': 0, 'x': 235, 'face': -0.8, 'expr': 'blank'},
              {'t': 1.5, 'look_up': -0.8, 'expr': 'confused'},
              {'t': 2.8, 'expr': 'surprised', 'mouth': 0.4, 'front': [22, 40]},
            ])
        ], things: [
          _t('moustache shadow', 235, [{'t': 0, 'x': -150, 'y': 0}], behind: true)
        ], zoom: 1.75),
        [own, if (sees != null) sees],
        sounds: const [(0, 'glass', 0.5), (1.7, 'pluck', 0.5)]);
  }
  if (has('shadow') && has('tears? (?:itself )?(?:away|off|free|loose)|runs?|flies|jumps?|returns?|comes? back|goes back') && has('sticks?|back|salutes?|home|joins?|to') && people.isNotEmpty) {
    // the thief first, the owner last
    final owner = has('salutes?') ? people.reduce((a, b) => (at('salutes? ${RegExp.escape(a.toLowerCase())}') < at('salutes? ${RegExp.escape(b.toLowerCase())}')) ? a : b) : people.last;
    final thief = people.where((n) => n != owner).firstOrNull ?? visitor;
    return StageCue(
        _s(5.0, [
          if (thief != null)
            _a('B', [
              {'t': 0, 'x': -215, 'face': 0.4, 'expr': 'worried'},
              {'t': 0.8, 'expr': 'surprised', 'mouth': 0.6, 'lean': -8, 'front': [20, 40]},
              {'t': 1.4, 'lean': 0, 'mouth': 0.2, 'expr': 'worried'},
            ]),
          _a('A', [
            {'t': 0, 'x': 175, 'face': -0.6, 'expr': 'dazed', 'lean': 5},
            {'t': 2.2, 'look_up': -0.7, 'expr': 'surprised', 'lean': 0},
            {'t': 3.4, 'expr': 'smile', 'front': [16, 88]},
            {'t': 4.2, 'front': null, 'expr': 'smile', 'mouth': 0.3},
          ])
        ], things: [
          _t('man shadow', 250, [
            {'t': 0, 'x': -215, 'open': 0},
            {'t': 0.7, 'x': -205, 'open': 0.2},
            {'t': 1.0, 'x': -160, 'open': 0.5},
            {'t': 2.3, 'x': 5, 'open': 0.5},
            {'t': 2.6, 'x': 10, 'open': 1},
            {'t': 3.6, 'x': 10, 'open': 1},
            {'t': 4.2, 'x': 175, 'open': 0},
          ], behind: true)
        ], fx: [
          _f('sparkle', 4.1, 5.0, at: 'A.chest')
        ], zoom: 1.6),
        [owner, if (thief != null) thief],
        sounds: const [(0.6, 'whoosh', 0.9), (1.1, 'step', 0.4), (1.35, 'step', 0.4), (1.6, 'step', 0.4), (1.85, 'step', 0.4), (2.1, 'step', 0.4), (2.7, 'click', 0.8), (4.1, 'sparkle', 0.8)]);
  }
  if (has('shadow') && has('girl|child|boy|braids?|finger|turns? (?:its|her|his) head') && (has('rock|wall|bark|behind|finger|head|on the') || people.isNotEmpty) && one != null) {
    final moves = has('finger|turns?|by itself|looks?|moves?|waves?');
    final climbs = has('climbs?|light|rises?');
    return StageCue(
        _s(moves ? 4.8 : 4.6, [
          _a('A', [
            {'t': 0, 'x': -45, 'face': -0.3, 'expr': 'worried'},
            if (!moves) {'t': 1.4, 'expr': 'surprised', 'look_up': -0.3, 'shake': 1},
          ])
        ], things: [
          _t('great rock', 300, [{'t': 0, 'x': 125, 'open': climbs && !moves ? 0 : 1}, if (climbs && !moves) {'t': 1.2, 'open': 0}, if (climbs && !moves) {'t': 2.6, 'open': 1}], behind: true),
          _t('girl shadow', 190, [
            if (!moves) ...[{'t': 0, 'x': 125, 'y': 34, 'hide': climbs ? 1 : 0}, if (climbs) {'t': 1.7, 'x': 125, 'y': 34, 'open': 0, 'hide': 1}, if (climbs) {'t': 1.75, 'x': 125, 'y': 34, 'open': 0}],
            if (moves) ...[{'t': 0, 'x': 125, 'y': 34, 'open': 0}, {'t': 1.2, 'open': 0}, {'t': 2.2, 'open': 0.5}, {'t': 3.0, 'open': 0.5}, {'t': 3.7, 'open': 1}],
          ].map((k) => k['hide'] == 0 ? ({...k}..remove('hide')) : k).toList(), behind: true),
          _t('lamplight', 230, [
            if (climbs && !moves) ...[{'t': 0, 'x': -70, 'y': 0}, {'t': 2.6, 'x': 60, 'y': 130}],
            if (!climbs || moves) {'t': 0, 'x': 60, 'y': 120},
          ]),
        ], fx: [
          {..._f('gloom', 0, 4.8), 'much': 0.5},
        ], zoom: 2.0),
        [one],
        sounds: moves ? const [(0, 'musicbox', 0.8), (2.1, 'creak', 0.4), (3.6, 'sting', 0.9)] : const [(0, 'drone', 0.6), (2.4, 'cluster', 0.9)]);
  }

  // ---- the lamp
  if (has('stops? (?:above|over|near)|(?:cannot|can\'t|can not) (?:do|light)') && has('lamp|candle|light') && one != null) {
    return StageCue(
        _s(4.0, [
          _a('A', [
            {'t': 0, 'x': -40, 'way': 'kneel', 'face': 0.6, 'look_up': -0.5, 'expr': 'worried'},
            {'t': 0.9, 'front': [27, 24]},
            {'t': 1.2, 'front': [27, 24], 'shake': 1.6},
            {'t': 2.4, 'front': [22, 30], 'shake': 1.6, 'expr': 'worried'},
            {'t': 3.0, 'front': [10, 46], 'shake': 0, 'eyes': 0.9},
          ])
        ], things: [
          _t('lamp', 46, [{'t': 0, 'x': 34, 'y': 8, 'open': 0}])
        ], fx: [
          _f('tears', 2.7, 4.0, at: 'A.neck'),
          {..._f('gloom', 0, 4.0), 'much': 0.5},
        ], zoom: 2.1),
        [one],
        sounds: const [(0, 'pulse', 0.8)]);
  }
  if (has('lights?') && at('lights?') < at('lamp|candle|diya') && has('lamp|candle|diya') && has('roots?|faces?') && one != null) {
    return StageCue(
        _s(4.8, [
          _a('A', [
            {'t': 0, 'x': -120, 'way': 'kneel', 'face': 0.6, 'look_up': -0.5, 'expr': 'worried', 'front': [26, 26]},
            {'t': 1.2, 'front': [20, 40]},
            {'t': 2.2, 'way': 'stand', 'front': null, 'expr': 'worried', 'look_up': 0.4},
            {'t': 3.0, 'x': -150, 'expr': 'surprised', 'mouth': 0.7, 'shake': 1.5, 'front': [14, 66], 'back': [8, 60]},
          ])
        ], things: [
          _t('bark face', 150, [{'t': 0, 'x': 30, 'y': 235, 'open': 0}, {'t': 2.0, 'open': 0}, {'t': 3.6, 'open': 1}], behind: true),
          _t('bark face', 110, [{'t': 0, 'x': 165, 'y': 175, 'open': 0}, {'t': 2.5, 'open': 0}, {'t': 4.0, 'open': 1}], behind: true),
          _t('roots', 130, [{'t': 0, 'x': 80, 'open': 0}, {'t': 1.4, 'open': 0}, {'t': 3.4, 'x': 60, 'open': 0.8}]),
          _t('lamp', 46, [{'t': 0, 'x': -45, 'y': 8, 'open': 0}, {'t': 0.9, 'open': 0}, {'t': 1.3, 'open': 1}]),
        ], fx: [
          {..._f('gloom', 0, 4.8), 'much': 0.5},
          _f('shake', 2.2, 2.9),
        ], zoom: 1.45),
        [one],
        sounds: const [(1.0, 'crackle', 0.8), (1.5, 'rumble', 0.8), (2.2, 'creak', 1.0), (3.0, 'sting', 0.8)]);
  }
  if (has('turns?|swings?|raises?|lifts?|points?') && at('turns?|swings?|raises?|lifts?|points?') < at('lamp|light|torch') && has('lamp|torch') && !has('off|out') && doers.isNotEmpty) {
    final sees = other(doers.first);
    return StageCue(
        _s(4.0, [
          _a('A', [
            {'t': 0, 'x': -120, 'face': -0.7, 'expr': 'worried', 'front': [20, 46]},
            {'t': 0.8, 'face': -0.6},
            {'t': 3.0, 'face': 0.8},
          ]),
          if (sees != null)
            _a('B', [
              {'t': 0, 'x': 130, 'face': -0.6, 'expr': 'worried'},
              {'t': 2.2, 'x': 145, 'expr': 'surprised', 'front': [14, 66]},
            ])
        ], things: [
          _t('lamp', 38, [{'t': 0, 'in': 'A.hand', 'y': 6, 'open': 1}]),
          _t('lamplight', 210, [{'t': 0, 'x': -190, 'y': 70}, {'t': 0.8, 'x': -180, 'y': 70}, {'t': 3.2, 'x': 40, 'y': 40}]),
        ], fx: [
          {..._f('gloom', 0, 4.0), 'much': 0.5},
        ], zoom: 1.75),
        [doers.first, if (sees != null) sees],
        sounds: const [(0, 'pulse', 0.9), (0.6, 'creak', 0.4), (2.6, 'cluster', 0.5)]);
  }
  if (has('reach(?:es)? for|reaches out') && has('lamp|light|candle') && doers.isNotEmpty) {
    final me = doers.first, holder = people.where((n) => n != me).firstOrNull, tug = has('not let go|holds? on|pulls? back');
    if (tug && holder != null) {
      return StageCue(
          _s(4.0, [
            _a('A', [
              {'t': 0, 'x': -70, 'face': 0.7, 'expr': 'smile'},
              {'t': 0.8, 'front': 'B.hand'},
              {'t': 1.5, 'front': 'B.hand', 'x': -76, 'expr': 'confused'},
              {'t': 2.0, 'x': -66},
              {'t': 2.5, 'x': -76},
              {'t': 3.0, 'x': -70, 'look_up': 0.3, 'expr': 'worried'},
            ]),
            _a('B', [
              {'t': 0, 'x': 62, 'face': -0.7, 'expr': 'worried', 'front': [22, 45]},
              {'t': 1.5, 'x': 58, 'expr': 'blank'},
              {'t': 2.0, 'x': 68},
              {'t': 2.5, 'x': 60, 'look_up': -0.2},
              {'t': 3.0, 'x': 62, 'expr': 'blank'},
            ])
          ], things: [
            _t('lamp', 40, [{'t': 0, 'in': 'B.hand', 'y': 6, 'open': 0}])
          ], zoom: 2.1),
          [me, holder],
          sounds: const [(0.8, 'click', 0.5), (2.2, 'cluster', 0.4)]);
    }
    return StageCue(
        _s(3.2, [
          _a('A', [
            {'t': 0, 'x': -90, 'way': 'walk', 'face': 1, 'expr': 'worried'},
            {'t': 0.8, 'x': -40, 'way': 'kneel', 'face': 0.7, 'look_up': -0.5},
            {'t': 1.8, 'front': [27, 22]},
            {'t': 2.6, 'front': [30, 18]},
          ]),
          if (holder != null) _a('B', [{'t': 0, 'x': 170, 'face': -0.7, 'expr': 'worried'}, {'t': 1.8, 'expr': 'surprised', 'front': [16, 62]}])
        ], things: [
          _t('lamp', 44, [{'t': 0, 'x': 44, 'y': 8, 'open': 1}])
        ], fx: [
          {..._f('gloom', 0, 3.2), 'much': 0.5}
        ], zoom: 1.85),
        [me, if (holder != null) holder],
        sounds: const [(0, 'step', 0.5), (0.4, 'step', 0.5), (1.4, 'pulse', 0.7)]);
  }
  if (has('takes?|lifts?|pulls?|brings?') && has('from|out of') && has('trunk|chest|box') && has('lamp|book|letter|photo|key|bag') && doers.isNotEmpty) {
    final what = has('lamp') ? 'lamp' : has('letter|photo') ? 'letter' : 'account book';
    return StageCue(
        _s(3.8, [
          _a('A', [
            {'t': 0, 'x': -55, 'way': 'kneel', 'face': 0.6, 'look_up': -0.4, 'expr': 'worried', 'front': [24, 28], 'back': [30, 26]},
            {'t': 1.2, 'front': [22, 44], 'back': [26, 22]},
            {'t': 1.9, 'front': [28, 20]},
            {'t': 2.8, 'front': [20, 52], 'expr': 'worried', 'look_up': 0},
          ])
        ], things: [
          _t('tin trunk', 120, [{'t': 0, 'x': 45, 'open': 0}, {'t': 0.3, 'open': 0}, {'t': 1.2, 'open': 1}], behind: true),
          _t(what, 42, [{'t': 0, 'x': 45, 'y': 30, 'hide': 1}, {'t': 1.95, 'in': 'A.hand', 'y': 4, 'open': 0}]),
        ], fx: [
          _f('dust', 0.9, 2.0, x: 45, y: 40)
        ], zoom: 2.0),
        [doers.first],
        sounds: const [(0.3, 'creak', 0.9), (2.0, 'click', 0.5)]);
  }

  // ---- the tree and its prisoners
  if (has('leaf') && has('opens?|unfolds?|turns? over|has|shows?') && has('face') && one != null) {
    final sees = has('beside') ? one : (present.firstOrNull ?? one);
    return StageCue(
        _s(4.0, [
          _a('A', [
            {'t': 0, 'x': -120, 'face': -0.4, 'expr': 'worried'},
            {'t': 1.0, 'face': 0.8, 'look_up': 0.3},
            {'t': 2.4, 'expr': 'surprised', 'mouth': 0.6, 'x': -145, 'front': [12, 64], 'back': [6, 60], 'shake': 1},
          ])
        ], things: [
          _t('leaf face', 190, [{'t': 0, 'x': 80, 'y': 125, 'open': 0}, {'t': 0.7, 'open': 0}, {'t': 2.2, 'open': 1}], behind: true)
        ], fx: [
          {..._f('gloom', 0, 4.0), 'much': 0.5}
        ], zoom: 1.75),
        [sees],
        sounds: const [(0.6, 'rustle', 0.9), (1.4, 'creak', 0.5), (2.3, 'cluster', 0.8)]);
  }
  if (has('scratch(?:es|ed)?|lines|marks') && has('wall|hand|bark|lines') && has('feels?|finds?|sees?|touch(?:es)?|jumps?') && one != null) {
    return StageCue(
        _s(4.6, [
          _a('A', [
            {'t': 0, 'x': -100, 'face': -0.7, 'expr': 'surprised', 'mouth': 0.5},
            if (has('jumps?')) {'t': 0.35, 'x': -40, 'y': 26, 'lean': 6},
            {'t': 0.7, 'x': 0, 'y': 0, 'lean': 4, 'expr': 'worried'},
            {'t': 1.4, 'lean': 0, 'front': null, 'back': [-22, 58]},
            {'t': 2.2, 'face': 0.7, 'front': [24, 62], 'back': null, 'expr': 'confused'},
            {'t': 3.4, 'front': [28, 74], 'expr': 'surprised', 'look_up': 0.4},
          ])
        ], things: [
          _t('scratches', 300, [{'t': 0, 'x': 70, 'y': 40, 'open': 0}, {'t': 1.6, 'open': 0}, {'t': 3.8, 'open': 1}], behind: true)
        ], fx: [
          {..._f('gloom', 0, 4.6), 'much': 0.5}
        ], zoom: 1.8),
        [one],
        sounds: const [(0.7, 'thud', 0.8), (2.0, 'scrape', 0.4), (3.2, 'glass', 0.8)]);
  }
  if (has('lullaby|hums?|humming|sings?') && has('dark|child|voice|someone|somewhere') && doers.isEmpty && present.isNotEmpty) {
    return StageCue(
        _s(4.0, [
          _a('A', [
            {'t': 0, 'x': 0, 'face': 0, 'expr': 'worried'},
            {'t': 1.0, 'face': 0.8},
            {'t': 2.0, 'expr': 'surprised'},
            {'t': 2.8, 'expr': 'worried', 'face': 0.6, 'front': [6, 56]},
          ])
        ], fx: [
          {..._f('gloom', 0, 4.0), 'much': 0.5},
          _f('notes', 0.2, 4.0, x: 190, y: 120),
        ], zoom: 1.8),
        [present.first],
        sounds: const [(0, 'musicbox', 0.9)]);
  }
  if (has('leaf|leaves') && has('turns?|looks?|faces?|points?') && has('every|all|at once|towards|toward') && one != null) {
    return StageCue(
        _s(3.8, [
          _a('A', [
            {'t': 0, 'x': 0, 'face': 0.3, 'expr': 'worried'},
            {'t': 1.4, 'face': -0.6, 'expr': 'surprised'},
            {'t': 2.0, 'face': 0.6},
            {'t': 2.6, 'face': 0, 'front': [10, 62], 'back': [-10, 62], 'shake': 2, 'mouth': 0.4},
          ])
        ], things: [
          _t('watching leaves', 330, [{'t': 0, 'x': 0, 'y': 100, 'open': 0}, {'t': 1.0, 'open': 0}, {'t': 1.35, 'open': 1}], behind: true)
        ], fx: [
          {..._f('gloom', 0, 3.8), 'much': 0.5}
        ], zoom: 1.4),
        [one],
        sounds: const [(0, 'wind', 0.5), (1.0, 'rustle', 1.0), (1.35, 'sting', 0.8)]);
  }
  if (has('already|suddenly|now') && has('behind') && people.length > 1) {
    // the one behind is named before "behind", the one who does not know first or after
    final back = people.lastWhere((n) => at(RegExp.escape(n.toLowerCase())) < at('(?:right )?behind') && n != people.first, orElse: () => people.last), me = people.firstWhere((n) => n != back);
    return StageCue(
        _s(4.4, [
          _a('B', [
            {'t': 0, 'x': -62, 'fade': 1, 'expr': 'blank', 'face': 0.5},
            {'t': 1.6, 'fade': 1},
            {'t': 2.3, 'fade': 0},
            {'t': 3.0, 'expr': 'smile', 'x': -48},
          ]),
          _a('A', [
            {'t': 0, 'x': 35, 'face': 0.7, 'expr': 'worried', 'look_up': 0.1},
            {'t': 1.2, 'face': 0.9, 'look_up': 0.2},
            {'t': 3.6, 'expr': 'worried', 'shake': 1},
          ])
        ], fx: [
          {..._f('gloom', 0, 4.4), 'much': 0.5}
        ], zoom: 1.95),
        [me, back],
        sounds: const [(0, 'pulse', 0.9), (1.8, 'whispers', 0.5), (2.6, 'cluster', 0.7)]);
  }
  if (has('takes?') && has('sad|cries|tears|smiles?') && has('murukku|snack|laddu|flower|seed|leaf') && doers.isNotEmpty) {
    final me = doers.first, from = other(me);
    if (from == null) return null;
    final sad = has('sad|cries|tears');
    return StageCue(
        _s(4.4, [
          _a('A', [
            {'t': 0, 'x': 60, 'face': -0.7, 'expr': 'smile'},
            {'t': 0.9, 'front': 'B.hand'},
            {'t': 1.7, 'front': [12, 48]},
            {'t': 2.4, 'front': [10, 46], 'look_up': -0.8, 'face': -0.3, 'expr': sad ? 'worried' : 'smile'},
          ]),
          _a('B', [
            {'t': 0, 'x': -70, 'face': 0.7, 'expr': 'worried', 'front': [24, 50]},
            {'t': 1.2, 'front': [20, 48]},
            {'t': 1.8, 'front': null},
            {'t': 3.0, 'expr': sad ? 'worried' : 'smile'},
          ])
        ], things: [
          _t(has('murukku|snack') ? 'murukku' : 'laddu', 34, [{'t': 0, 'in': 'B.hand', 'y': 4}, {'t': 1.0, 'in': 'B.hand', 'y': 4}, {'t': 1.15, 'in': 'A.hand', 'y': 4}])
        ], zoom: 2.0),
        [me, from],
        sounds: const [(1.1, 'click', 0.5), (2.4, 'glass', 0.6)]);
  }
  if (has('bark|tree|trunk') && has('splits?|cracks?|opens?') && !has('door|eye') || has('dragged|pulled') && has('back|inside|away') && (has('bark|tree|slams?') || visitor != null || people.isNotEmpty) && !has('foot|feet|ear|towel') ||
      has('face') && has('crack') ||
      has('roots?') && has('arm|wrist|hand')) {
    final gone = has('dragged|pulled|slams?|shuts?|closes?'), grip = has('roots?'), hold = has('grabs?|holds?|catch(?:es)?');
    final inTree = has('hand') && !hold && doers.isEmpty ? null : people.where(isOwner).firstOrNull ?? (gone ? people.firstOrNull : null);
    final me = doers.where((n) => n != inTree).firstOrNull ?? present.where((n) => n != inTree && n != visitor).firstOrNull;
    final what = grip ? 'gripped crack' : 'bark crack';
    return StageCue(
        _s(gone ? 3.8 : 4.2, [
          if (me != null)
            _a('A', [
              if (!hold && !grip && !gone) ...[
                {'t': 0, 'x': -170, 'face': 0.7, 'expr': 'worried'},
                {'t': 1.2, 'expr': 'surprised', 'mouth': 0.5, 'x': -190, 'front': [12, 64]},
                {'t': 3.2, 'mouth': 0.8, 'front': null},
              ],
              if (hold) ...[
                {'t': 0, 'x': -190, 'way': 'run', 'face': 1, 'expr': 'surprised', 'mouth': 0.6},
                {'t': 0.7, 'x': -66, 'way': 'stand', 'face': 0.8, 'front': [26, 56]},
                {'t': 1.1, 'front': [33, 58], 'back': [30, 55], 'lean': -6},
                {'t': 3.8, 'lean': -10, 'shake': 1.5, 'mouth': 0.5},
              ],
              if (grip || gone) ...[
                {'t': 0, 'x': -66, 'face': 0.8, 'front': [33, 58], 'back': [30, 55], 'lean': -8, 'expr': 'surprised', 'mouth': 0.6, 'shake': 1.5},
                if (gone) {'t': 0.9, 'x': -48, 'lean': 6, 'front': [33, 58], 'back': [30, 55]},
                if (gone) {'t': 1.3, 'x': -90, 'lean': -14, 'front': [30, 60], 'back': null, 'mouth': 0.9, 'shake': 0},
                if (gone) {'t': 1.9, 'x': -105, 'lean': 0, 'front': null, 'mouth': 0.3, 'expr': 'worried'},
              ],
            ])
        ], things: [
          _t(what, 330, [
            if (!hold && !grip && !gone) ...[{'t': 0, 'x': 95, 'y': 10, 'open': 0}, {'t': 0.7, 'open': 0}, {'t': 1.1, 'open': 0.3}, {'t': 2.0, 'open': 0.32}, {'t': 2.8, 'open': 0.55}],
            if (hold) ...[{'t': 0, 'x': 95, 'y': 10, 'open': 0.55}, {'t': 1.6, 'open': 0.55}, {'t': 2.4, 'open': 1}],
            if (grip) ...[{'t': 0, 'x': 95, 'y': 10, 'open': 0}, {'t': 0.6, 'open': 0.1}, {'t': 3.0, 'open': 1}],
            if (gone) ...[{'t': 0, 'x': 95, 'y': 10, 'open': 1}, {'t': 0.9, 'open': 1}, {'t': 1.3, 'open': 0.3}, {'t': 1.45, 'open': 0}],
          ], behind: true)
        ], fx: [
          {..._f('gloom', 0, 4.2), 'much': 0.5},
          if (!hold && !grip) _f('shake', gone ? 1.35 : 0.7, gone ? 1.8 : 1.3),
          if (!hold && !grip) _f('dust', gone ? 1.4 : 0.8, gone ? 2.6 : 2.0, x: 95, y: 60),
        ], zoom: 1.7),
        [if (me != null) me],
        sounds: gone
            ? const [(0, 'creak', 0.8), (0.9, 'whoosh', 0.8), (1.4, 'thud', 1.0), (1.4, 'hit', 0.9)]
            : grip
                ? const [(0.4, 'creak', 1.0), (1.4, 'rustle', 1.0), (2.2, 'creak', 0.8)]
                : hold
                    ? const [(0.1, 'step', 0.7), (0.4, 'step', 0.7), (1.1, 'click', 0.7), (2.2, 'shimmer', 0.6)]
                    : const [(0.7, 'crunch', 1.0), (0.75, 'rumble', 0.8), (2.3, 'sting', 0.8)]);
  }
  if (has('crumbl(?:es?|ing)|falls? apart|turns? (?:in)?to (?:golden )?leaves|dissolv(?:es|ing)') && doers.isNotEmpty) {
    // the name right before the verb: "Behind Bala Copy is crumbling"
    final v = at('crumbl(?:es?|ing)|falls? apart|turns?|dissolv(?:es|ing)');
    final me = doers.where((n) => low.indexOf(n.toLowerCase()) < v).fold<String>(doers.first, (a, b) => low.indexOf(b.toLowerCase()) >= low.indexOf(a.toLowerCase()) ? b : a), rest = {...people.where((n) => n != me), ...present.where((n) => n != me)}.take(2).toList();
    // she looks at whoever the line says she smiles at
    final to = people.length > 1 ? people.last : rest.firstOrNull;
    if (to != null) rest.remove(to);
    final o = rest.where((n) => n != to).firstOrNull;
    return StageCue(
        _s(5.0, [
          _a('A', [
            {'t': 0, 'x': 20, 'face': 0.6, 'expr': 'blank'},
            {'t': 1.4, 'fade': 0, 'expr': 'smile'},
            {'t': 3.0, 'fade': 0.25, 'expr': 'smile', 'mouth': 0.05},
            {'t': 4.8, 'fade': 0.6},
          ]),
          if (to != null) _a('B', [{'t': 0, 'x': 200, 'face': -0.7, 'expr': 'worried'}, {'t': 2.0, 'expr': 'surprised', 'x': 212, 'front': [12, 60]}]),
          if (o != null) _a(to == null ? 'B' : 'C', [{'t': 0, 'x': -165, 'face': -0.8, 'expr': 'worried', 'look_up': -0.3}]),
        ], things: [
          _t('leaf swirl', 200, [{'t': 0, 'x': 20, 'open': 0}, {'t': 0.5, 'open': 0.1}, {'t': 4.6, 'open': 0.8}])
        ], fx: [
          {..._f('gloom', 0, 5.0), 'much': 0.5}
        ], zoom: 1.6),
        [me, if (to != null) to, if (o != null) o],
        sounds: const [(0.4, 'rustle', 0.8), (1.4, 'glass', 0.8), (2.6, 'rustle', 0.8), (3.8, 'rustle', 0.6)]);
  }
  if (has('leaves|leaf') && has('blows?|scatter|fly away|drift') && has('ground|gone|wind')) {
    final sees = present.where((n) => !people.contains(n)).take(2).toList();
    return StageCue(
        _s(3.6, [
          for (var i = 0; i < sees.length; i++)
            _a('AB'[i], [
              {'t': 0, 'x': i == 0 ? -150 : 170, 'face': i == 0 ? 0.6 : -0.6, 'look_up': -0.6, 'expr': 'worried'},
              {'t': 2.4, 'look_up': 0, 'face': i == 0 ? 0.8 : -0.8},
            ])
        ], things: [
          _t('leaf swirl', 170, [{'t': 0, 'x': 10, 'open': 0.85}, {'t': 3.4, 'x': 250, 'open': 1}])
        ], fx: [
          {..._f('gloom', 0, 3.6), 'much': 0.5}
        ], zoom: 1.6),
        sees,
        sounds: const [(0, 'wind', 0.9), (0.3, 'rustle', 0.8), (1.6, 'rustle', 0.6)]);
  }
  if (has('fingers?|hands?|grip') && has('tighten|tightens|grips?|clutch(?:es)?') && has('stick|staff|cane') && one != null) {
    return StageCue(
        _s(3.6, [
          _a('A', [
            {'t': 0, 'x': 0, 'face': -0.3, 'expr': 'blank', 'front': [17, 42]},
            {'t': 1.0, 'expr': 'worried', 'front': [17, 42]},
            {'t': 1.2, 'shake': 1.2, 'front': [16, 43]},
            {'t': 2.2, 'face': has('looks? away') ? -0.95 : -0.3, 'look_up': -0.4, 'front': [16, 43]},
          ])
        ], things: [
          _t('walking stick', 100, [{'t': 0, 'in': 'A.hand', 'y': -46}], behind: true)
        ], zoom: 2.2),
        [one],
        sounds: const [(0, 'pulse', 0.6), (1.1, 'creak', 0.5)]);
  }
  return null;
}

const taleThings = {
  'room window', 'room bars', 'night window', 'window bars', 'bar shadows', 'moustache shadow', 'man shadow', 'girl shadow', 'foot on shadow', 'great rock', 'lamplight', 'tin trunk', //
  'leaf face', 'scratches', 'watching leaves', 'bark crack', 'gripped crack', 'leaf swirl', 'walking stick', 'murukku', 'letter', 'account book',
};

double _r(int i, int k) {
  final v = math.sin(i * 91.7 + k * 233.1) * 43758.5453;
  return v - v.floorToDouble();
}

/// Someone as a shadow: only the shape, soft at the edges.
void _asShadow(Cx c, Aff lay, double blur, double a, void Function(Cx c) draw) {
  final wasL = figureLight, wasS = figureShadow, wasP = paintedFigures;
  c.cv.saveLayer(
      null,
      ui.Paint()
        ..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: ui.TileMode.decal)
        ..colorFilter = ui.ColorFilter.mode(ui.Color.fromRGBO(16, 7, 16, a), ui.BlendMode.srcIn));
  figureLight = null;
  figureShadow = false;
  paintedFigures = false;
  try {
    draw(Cx(c.cv, c.ctm.mul(lay)));
  } finally {
    figureLight = wasL;
    figureShadow = wasS;
    paintedFigures = wasP;
    c.cv.restore();
  }
}

/// Murugan's proud moustache, wide enough to be known by its shadow alone.
void _bigMoustache(Cx c, double x, double y, double s) {
  c.setRgba(0, 0, 0, 1);
  for (final f in const [-1.0, 1.0]) {
    c.newPath();
    c.moveTo(x, y - s * 0.06);
    c.curveTo(x + f * s * 0.3, y - s * 0.2, x + f * s * 0.62, y + s * 0.02, x + f * s * 0.86, y - s * 0.3);
    c.curveTo(x + f * s * 0.95, y - s * 0.45, x + f * s * 0.72, y - s * 0.52, x + f * s * 0.7, y - s * 0.38);
    c.curveTo(x + f * s * 1.02, y - s * 0.62, x + f * s * 1.16, y - s * 0.22, x + f * s * 0.82, y + s * 0.1);
    c.curveTo(x + f * s * 0.5, y + s * 0.32, x + f * s * 0.16, y + s * 0.2, x, y + s * 0.1);
    c.closePath();
    c.fill();
  }
}

/// Draws one of [taleThings] at (0, 0).
bool taleThing(Cx c, String what, double s, double t, double open) {
  switch (what) {
    case 'room window':
      // the lamp out there, seen in the room's own window
      if (open > 0.02) {
        c.save();
        c.rectangle(-s * 0.57, -s * 0.97, s * 1.14, s * 0.95);
        c.clip();
        glow(c, s * 0.3, -s * 0.45, s * 0.8, const C3(1, 0.66, 0.26), 0.85 * open * (0.94 + 0.06 * math.sin(t * 9)));
        c.restore();
      }
    case 'room bars':
      final iron = inAir(const C3(0.2, 0.19, 0.22)), sillK = inAir(const C3(0.42, 0.26, 0.15));
      for (var i = 0; i < 6; i++) {
        final x = (-0.5 + i * 0.2) * s;
        for (final (lw, k) in [(7.0, iron * 0.5), (5.0, iron), (1.5, iron * 1.9)]) {
          rgb(c, k);
          c.setLineWidth(lw);
          c.moveTo(x, -s * 0.97);
          c.lineTo(x, -s * 0.01);
          c.stroke();
        }
      }
      rgb(c, sillK);
      c.rectangle(-s * 0.6, -s * 0.03, s * 1.2, s * 0.03);
      c.fill();
    case 'night window':
      // the night outside; open = the lamp out there burns
      final w = s * 0.82, h = s;
      c.save();
      c.rectangle(-w / 2, -h, w, h);
      c.clip();
      c.setSource(LinearGradient(0, -h, 0, 0)
        ..stopRgba(0, 0.05, 0.07, 0.2, 1)
        ..stopRgba(1, 0.12, 0.16, 0.3, 1));
      c.rectangle(-w / 2, -h, w, h);
      c.fill();
      for (var i = 0; i < 14; i++) {
        c.setRgba(0.9, 0.93, 1, 0.35 + 0.4 * _r(i, 1));
        ell(c, (_r(i, 2) - 0.5) * w, -h * (0.35 + 0.62 * _r(i, 3)), 1, 1);
        c.fill();
      }
      if (open > 0.02) glow(c, w * 0.18, -h * 0.45, h * 0.75, const C3(1, 0.66, 0.26), 0.85 * open * (0.94 + 0.06 * math.sin(t * 9)));
      c.restore();
    case 'window bars':
      final w = s * 0.82, h = s, wood = inAir(const C3(0.36, 0.22, 0.13)), dark = inAir(const C3(0.2, 0.12, 0.08)), iron = inAir(const C3(0.2, 0.19, 0.22));
      for (var i = 0; i < 4; i++) {
        final x = -w / 2 + w * (i + 0.5) / 4 + (i < 2 ? -w * 0.05 : w * 0.05);
        for (final (lw, k) in [(6.0, iron * 0.5), (4.2, iron), (1.3, iron * 1.9)]) {
          rgb(c, k);
          c.setLineWidth(lw * s / 190);
          c.moveTo(x, -h);
          c.lineTo(x, 0);
          c.stroke();
        }
      }
      for (final (lw, k) in [(17.0, dark), (12.0, wood)]) {
        rgb(c, k);
        c.setLineWidth(lw * s / 190);
        c.rectangle(-w / 2, -h, w, h);
        c.stroke();
      }
      rgb(c, dark);
      c.rectangle(-w * 0.6, -3, w * 1.2, 15 * s / 190);
      c.fill();
      rgb(c, wood * 1.15);
      c.rectangle(-w * 0.6, -4, w * 1.2, 7 * s / 190);
      c.fill();
    case 'bar shadows':
      // light from the window on the floor, and the bars across it
      c.cv.save();
      c.cv.transform(c.ctm.mul(const Aff(1, 0, -0.9, 0.3, 0, 0)).m4());
      final w = s * 0.72, h = s * 0.85;
      final soft = ui.MaskFilter.blur(ui.BlurStyle.normal, 5);
      c.cv.drawRect(ui.Rect.fromLTWH(-w / 2, -h, w, h), ui.Paint()
        ..color = ui.Color.fromRGBO(255, 196, 104, 0.5 * open)
        ..maskFilter = soft);
      for (var i = 0; i < 4; i++) {
        c.cv.drawRect(ui.Rect.fromLTWH(-w / 2 + w * (i + 0.5) / 4 - 5, -h, 10, h), ui.Paint()
          ..color = ui.Color.fromRGBO(16, 7, 16, 0.75 * open)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 2));
      }
      c.cv.restore();
    case 'moustache shadow':
      _asShadow(c, const Aff(1, 0, -0.95, 0.62, 0, 0), 1.3, 0.68, (q) {
        person(q, 'malli', 0, 0, s, charLook: CharLook.malli, t: t, stick: false);
        _bigMoustache(q, 0, -s * 0.7, s * 0.4);
      });
    case 'man shadow':
      // 0 = lies at his feet, 0.5 = runs, 1 = salutes
      final run = open > 0.15 && open < 0.75, salute = ((open - 0.75) / 0.25).clamp(0.0, 1.0);
      _asShadow(c, Aff(1, 0, -1.25 + 1.05 * math.min(1, open * 2), 0.4 + 0.48 * math.min(1, open * 2), 0, 0), 1.4, 0.72, (q) {
        if (run) {
          personSide(q, 'murugan', 0, 0, s, t: t, phase: t * 2.4, run: true, dirn: 1, charLook: CharLook.murugan);
          _bigMoustache(q, s * 0.12, -s * 0.7, s * 0.14);
        } else {
          person(q, 'murugan', 0, 0, s, charLook: CharLook.murugan, t: t, stick: false, arm: {-1: 0.14, 1: salute > 0 ? double.nan : 0.14});
          if (salute > 0) {
            final u = s / 100;
            q.setRgba(0, 0, 0, 1);
            q.setLineWidth(6 * u);
            q.moveTo(11 * u, -58 * u);
            q.lineTo(25 * u, -(58 + 6 * salute) * u);
            q.lineTo(9 * u, -(58 + 26 * salute) * u);
            q.stroke();
          }
          _bigMoustache(q, 0, -s * 0.7, s * 0.25);
        }
      });
    case 'girl shadow':
      // on the rock: a little girl with two braids. 0.5 = she looks at us, 1 = finger on her lips
      final look = math.min(1.0, open * 2), hush = ((open - 0.5) * 2).clamp(0.0, 1.0), u = s / 100, sway = math.sin(t * 1.6) * 0.8 * u;
      _asShadow(c, Aff.identity, 1.8, 0.78, (q) {
        q.setRgba(0, 0, 0, 1);
        // dress, neck, legs
        q.newPath();
        q.moveTo(-9 * u, -62 * u);
        q.lineTo(9 * u, -62 * u);
        q.curveTo(12 * u, -40 * u, 17 * u, -28 * u, 20 * u, -16 * u);
        q.lineTo(-20 * u, -16 * u);
        q.curveTo(-17 * u, -28 * u, -12 * u, -40 * u, -9 * u, -62 * u);
        q.closePath();
        q.fill();
        for (final f in const [-1.0, 1.0]) {
          q.rectangle(f * 6 * u - 2.6 * u, -18 * u, 5.2 * u, 18 * u);
          q.fill();
        }
        q.rectangle(-3.4 * u, -68 * u, 6.8 * u, 9 * u);
        q.fill();
        final hx = sway - 2 * u * look;
        ell(q, hx, -80 * u, (14 - 1.5 * (1 - look)) * u, 14.5 * u);
        q.fill();
        if (look < 0.6) {
          // from the side: a small nose and chin
          q.newPath();
          q.moveTo(hx + 11 * u, -86 * u);
          q.lineTo(hx + 17.5 * u, -78.5 * u);
          q.lineTo(hx + 11 * u, -73 * u);
          q.closePath();
          q.fill();
        }
        for (final f in const [-1.0, 1.0]) {
          // braids: three beads and a ribbon each
          for (var i = 0; i < 4; i++) {
            ell(q, hx + f * (13 + i * 2.6 + math.sin(t * 1.6 + i) * 0.6) * u, (-76 + i * 8.5) * u, (4.2 - i * 0.5) * u, 5.2 * u);
            q.fill();
          }
          ell(q, hx + f * 22 * u, -45 * u, 5 * u, 2.4 * u);
          q.fill();
        }
        // arms
        q.setLineWidth(4.6 * u);
        q.moveTo(-9 * u, -58 * u);
        q.lineTo(-15 * u, -36 * u);
        q.stroke();
        final ex = 15 + 3 * hush, ey = -36 - 14 * hush, hxx = 15 - 12.5 * hush, hy = -34 - 33 * hush;
        q.moveTo(9 * u, -58 * u);
        q.lineTo(ex * u, ey * u);
        q.lineTo(hxx * u + sway, hy * u);
        q.stroke();
        if (hush > 0.4) {
          q.setLineWidth(2.3 * u);
          q.moveTo(hxx * u + sway, hy * u);
          q.lineTo(1 * u + sway, -76 * u);
          q.stroke();
        }
      });
      // two lights where her eyes are, once she looks
      if (look > 0.7) {
        for (final f in const [-1.0, 1.0]) {
          c.setRgba(1, 0.86, 0.5, 0.85 * (look - 0.7) / 0.3 * (math.sin(t * 0.9) > 0.985 ? 0 : 1));
          ell(c, sway - 2 * u + f * 5 * u, -81 * u, 1.7 * u, 2.1 * u);
          c.fill();
        }
      }
    case 'foot on shadow':
      // looking down at the ground: the shadow's head, its moustache, and a small foot
      c.cv.save();
      c.cv.transform(c.ctm.m4());
      const big = ui.Rect.fromLTWH(-900, -900, 1800, 1800);
      final g1 = inAir(const C3(0.86, 0.62, 0.42)), g2 = inAir(const C3(0.62, 0.4, 0.26));
      c.cv.drawRect(big, ui.Paint()..shader = ui.Gradient.radial(const ui.Offset(-80, -120), 620, [col(g1.r, g1.g, g1.b), col(g2.r, g2.g, g2.b)]));
      for (var i = 0; i < 70; i++) {
        final x = (_r(i, 1) - 0.5) * 1150, y = (_r(i, 2) - 0.55) * 640, w = 3 + 9 * _r(i, 3);
        c.cv.drawOval(ui.Rect.fromLTWH(x + 1.5, y + 2, w, w * 0.6), ui.Paint()..color = const ui.Color(0x55301808));
        c.cv.drawOval(ui.Rect.fromLTWH(x, y, w, w * 0.6), ui.Paint()..color = i.isEven ? const ui.Color(0xFFB98A62) : const ui.Color(0xFF9A6C4A));
      }
      final p = ui.Paint()
        ..color = const ui.Color(0xB01A0C10)
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, s * 0.009);
      final head = ui.Path()..addOval(ui.Rect.fromCenter(center: ui.Offset(0, -s * 0.14), width: s * 0.66, height: s * 0.6));
      ui.Path both(ui.Path a, ui.Path b) => ui.Path.combine(ui.PathOperation.union, a, b);
      var all = head;
      for (final f in const [-1.0, 1.0]) {
        all = both(all, ui.Path()..addOval(ui.Rect.fromCenter(center: ui.Offset(f * s * 0.35, -s * 0.12), width: s * 0.13, height: s * 0.17)));
        all = both(all, ui.Path()..addRRect(ui.RRect.fromRectAndRadius(ui.Rect.fromLTWH(f * s * 0.33 - s * 0.055, -s * 0.05, s * 0.11, s * 0.7), ui.Radius.circular(s * 0.05))));
      }
      all = both(all, ui.Path()..addRRect(ui.RRect.fromRectAndRadius(ui.Rect.fromLTWH(-s * 0.2, s * 0.1, s * 0.4, s * 0.6), ui.Radius.circular(s * 0.06))));
      c.cv.drawPath(all, p);
      c.cv.restore();
      // the moustache, darker, with both proud curls outside the head
      c.save();
      c.translate(0, s * 0.02);
      c.pushOpacity(0.86);
      _bigMoustache(c, 0, 0, s * 0.52);
      c.popOpacity();
      c.restore();
      final q = open, fx = -s * 0.95 + s * 0.95 * q, lk = CharLook.malli;
      c.setRgba(0.06, 0.03, 0.05, 0.4);
      ell(c, fx + s * 0.05, s * 0.115, s * 0.3, s * 0.035);
      c.fill();
      // leg from above, then the foot on the ground
      taper(c, fx - s * 0.13, -s * 1.2, fx - s * 0.11, -s * 0.02, s * 0.17, s * 0.125, inAir(lk.skin));
      c.newPath();
      c.moveTo(fx - s * 0.185, -s * 0.06);
      c.curveTo(fx - s * 0.22, s * 0.06, fx - s * 0.2, s * 0.115, fx - s * 0.12, s * 0.115);
      c.lineTo(fx + s * 0.27, s * 0.115);
      c.curveTo(fx + s * 0.35, s * 0.115, fx + s * 0.35, s * 0.045, fx + s * 0.27, s * 0.03);
      c.curveTo(fx + s * 0.1, s * 0.0, fx - s * 0.02, -s * 0.03, fx - s * 0.045, -s * 0.09);
      c.closePath();
      fillStroke(c, inAir(lk.skin), line: inAir(lk.skinD), lw: 2.2);
      for (var i = 0; i < 4; i++) {
        c.setRgba(0.3, 0.16, 0.1, 0.5);
        c.setLineWidth(1.8);
        c.moveTo(fx + s * (0.235 + i * 0.022), s * (0.036 + i * 0.006));
        c.lineTo(fx + s * (0.265 + i * 0.022), s * (0.058 + i * 0.008));
        c.stroke();
      }
      // the anklet
      c.setLineWidth(s * 0.02);
      rgb(c, inAir(lk.jewel));
      c.moveTo(fx - s * 0.185, -s * 0.075);
      c.curveTo(fx - s * 0.14, -s * 0.035, fx - s * 0.09, -s * 0.04, fx - s * 0.045, -s * 0.095);
      c.stroke();
    case 'great rock':
      final a = inAir(const C3(0.5, 0.47, 0.46)), b = inAir(const C3(0.22, 0.2, 0.24));
      const out = [(-0.5, 0.02), (-0.53, -0.2), (-0.44, -0.46), (-0.36, -0.7), (-0.16, -0.86), (0.08, -0.9), (0.3, -0.8), (0.42, -0.56), (0.53, -0.3), (0.56, -0.08), (0.54, 0.02)];
      void poly(List<(double, double)> p) {
        c.newPath();
        c.moveTo(p[0].$1 * s, p[0].$2 * s);
        for (final q in p.skip(1)) {
          c.lineTo(q.$1 * s, q.$2 * s);
        }
        c.closePath();
      }

      poly(out);
      c.setSource(LinearGradient(-s * 0.4, -s * 0.8, s * 0.45, 0)
        ..stopRgba(0, a.r, a.g, a.b, 1)
        ..stopRgba(1, b.r, b.g, b.b, 1));
      c.fillPreserve();
      c.setRgba(0.08, 0.06, 0.09, 1);
      c.setLineWidth(2);
      c.stroke();
      // broken faces along the edges, flat in the middle
      for (final (pts, light, k) in const [
        ([(-0.5, 0.02), (-0.53, -0.2), (-0.44, -0.46), (-0.34, -0.3), (-0.37, 0.02)], true, 0.13),
        ([(-0.44, -0.46), (-0.36, -0.7), (-0.16, -0.86), (-0.2, -0.72), (-0.34, -0.3)], true, 0.2),
        ([(-0.16, -0.86), (0.08, -0.9), (0.3, -0.8), (0.16, -0.76), (-0.2, -0.72)], true, 0.26),
        ([(0.3, -0.8), (0.42, -0.56), (0.53, -0.3), (0.4, -0.34), (0.16, -0.76)], false, 0.2),
        ([(0.53, -0.3), (0.56, -0.08), (0.54, 0.02), (0.38, 0.02), (0.4, -0.34)], false, 0.32),
      ]) {
        poly(pts);
        light ? c.setRgba(1, 0.94, 0.85, k) : c.setRgba(0.03, 0.02, 0.06, k);
        c.fill();
      }
      for (var i = 0; i < 60; i++) {
        final x = (_r(i, 7) - 0.5) * 0.86, y = -0.03 - 0.72 * _r(i, 8);
        if (x.abs() > 0.5 + y * 0.18) continue;
        i.isEven ? c.setRgba(1, 0.95, 0.88, 0.1) : c.setRgba(0.05, 0.03, 0.06, 0.18);
        ell(c, x * s, y * s, 1.5 + 4 * _r(i, 9), 1 + 2 * _r(i, 6));
        c.fill();
      }
      c.setRgba(0.07, 0.05, 0.08, 0.6);
      c.setLineWidth(1.7);
      for (final l in const [
        [(-0.3, -0.6), (-0.25, -0.5), (-0.29, -0.38), (-0.24, -0.27)],
        [(0.33, -0.5), (0.27, -0.38), (0.33, -0.26), (0.29, -0.12)],
        [(0.27, -0.38), (0.2, -0.32)],
      ]) {
        c.moveTo(l[0].$1 * s, l[0].$2 * s);
        for (final q in l.skip(1)) {
          c.lineTo(q.$1 * s, q.$2 * s);
        }
        c.stroke();
      }
      for (var i = 0; i < 16; i++) {
        final x = (-0.5 + i * 0.07) * s;
        rgb(c, inAir(const C3(0.24, 0.36, 0.16)));
        c.newPath();
        c.moveTo(x - 6, 5);
        c.lineTo(x + (_r(i, 4) - 0.5) * 12, -8 - 14 * _r(i, 5));
        c.lineTo(x + 6, 5);
        c.closePath();
        c.fill();
      }
      if (open > 0.02) glow(c, -s * 0.02, -s * 0.42, s * 0.56, const C3(1, 0.68, 0.3), 0.62 * open);
    case 'lamplight':
      glow(c, 0, 0, s * (1 + 0.03 * math.sin(t * 11)), const C3(1, 0.7, 0.32), 0.5);
    case 'tin trunk':
      final body = inAir(const C3(0.24, 0.38, 0.44)), edge = inAir(const C3(0.14, 0.22, 0.27)), brass = inAir(const C3(0.85, 0.66, 0.28));
      final w = s, h = s * 0.42, up = open * 1.9;
      // the lid, hinged at the back
      c.save();
      c.translate(-w * 0.46, -h);
      c.rotate(-up * 0.62);
      c.rectangle(0, -h * 0.34, w * 0.92, h * 0.34);
      fillStroke(c, body * 1.12, line: edge, lw: 2.4);
      c.rectangle(w * 0.42, -h * 0.16, w * 0.08, h * 0.2);
      fillStroke(c, brass, lw: 1.4);
      c.restore();
      if (open > 0.1) {
        c.rectangle(-w * 0.45, -h * 1.08, w * 0.9, h * 0.2);
        c.setRgba(0.05, 0.03, 0.05, 1);
        c.fill();
        glow(c, 0, -h * 1.1, w * 0.4 * open, const C3(1, 0.8, 0.45), 0.4);
      }
      c.rectangle(-w * 0.48, -h, w * 0.96, h);
      fillStroke(c, body, line: edge, lw: 2.6);
      for (final f in const [-0.36, 0.0, 0.36]) {
        c.rectangle((f - 0.03) * w, -h, w * 0.06, h);
        fillStroke(c, edge * 1.5, line: edge, lw: 1);
      }
      for (var i = 0; i < 5; i++) {
        rgb(c, inAir(const C3(0.86, 0.36, 0.3)), 0.8);
        ell(c, (-0.19 + (i % 2) * 0.03 + i * 0.0) * w + (i < 3 ? 0 : w * 0.36), -h * (0.3 + 0.12 * (i % 3)), 3, 3);
        c.fill();
      }
    case 'leaf face':
      // a rolled golden leaf opens: somebody sleeps in it
      final o = 0.12 + 0.88 * ease(open), len = s, half = s * 0.42 * o;
      ui.Path shape(double k) => ui.Path()
        ..moveTo(0, len * 0.5 * k)
        ..cubicTo(-half * 1.35 * k, len * 0.28 * k, -half * 1.2 * k, -len * 0.3 * k, 0, -len * 0.62 * k)
        ..cubicTo(half * 1.2 * k, -len * 0.3 * k, half * 1.35 * k, len * 0.28 * k, 0, len * 0.5 * k)
        ..close();
      glow(c, 0, 0, s * 0.75, const C3(1, 0.78, 0.3), 0.4 + 0.2 * open);
      c.cv.save();
      c.cv.transform(c.ctm.m4());
      c.cv.drawPath(shape(1), ui.Paint()..shader = ui.Gradient.linear(ui.Offset(-half, -len * 0.4), ui.Offset(half, len * 0.4), const [ui.Color(0xFFFFE08A), ui.Color(0xFFE0A52E), ui.Color(0xFFA86A14)], const [0, 0.5, 1]));
      c.cv.clipPath(shape(0.97));
      final vein = ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = s * 0.012
        ..color = const ui.Color(0x99955A10);
      c.cv.drawLine(ui.Offset(0, len * 0.5), ui.Offset(0, -len * 0.6), vein);
      for (var i = 0; i < 7; i++) {
        final y = len * (0.36 - i * 0.13);
        c.cv.drawLine(ui.Offset(0, y), ui.Offset(-half, y - len * 0.12), vein);
        c.cv.drawLine(ui.Offset(0, y), ui.Offset(half, y - len * 0.12), vein);
      }
      c.cv.restore();
      if (open > 0.35) {
        final a = ((open - 0.35) / 0.65).clamp(0.0, 1.0);
        c.cv.save();
        c.cv.save();
        c.cv.transform(c.ctm.m4());
        final edge = shape(0.93).transform(c.ctm.m4());
        c.cv.restore();
        c.cv.clipPath(edge);
        final wasL = figureLight, wasS = figureShadow;
        figureLight = null;
        figureShadow = false;
        c.pushOpacity(a);
        // only the head shows: the rest of him is the leaf
        final q = Cx(c.cv, c.ctm.translate(0, 0).scale(o, 1));
        final hh = s * 2.15;
        q.rectangle(-s, -s, s * 2, s * 1.17);
        q.clip();
        person(q, 'murugan', 0, hh * 0.74, hh, charLook: CharLook.murugan, t: t, blink: 0.82, expr: 'dazed', stick: false, mouth: 0.08 + 0.06 * math.sin(t * 2));
        figureLight = wasL;
        figureShadow = wasS;
        c.popOpacity();
        c.cv.restore();
        c.cv.save();
        c.cv.transform(c.ctm.m4());
        c.cv.drawPath(shape(0.97), ui.Paint()
          ..blendMode = ui.BlendMode.srcOver
          ..color = ui.Color.fromRGBO(255, 190, 60, 0.26 * a));
        c.cv.restore();
      }
      c.cv.save();
      c.cv.transform(c.ctm.m4());
      c.cv.drawPath(shape(1), ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = s * 0.016
        ..color = const ui.Color(0xFF7A4A0C));
      c.cv.restore();
    case 'scratches':
      // somebody has counted the days here, in fives
      final rows = 7, cols = 8, all = rows * cols, n = (all * open).ceil();
      for (var i = 0; i < n; i++) {
        final k = (i * 23) % all, x = (k % cols - cols / 2 + 0.5) * s * 0.12 + (_r(k, 1) - 0.5) * 6, y = -(k ~/ cols) * s * 0.115 - s * 0.04 + (_r(k, 2) - 0.5) * 6, h = s * 0.062;
        for (var j = 0; j < 5; j++) {
          final x1 = j == 4 ? x - h * 0.75 : x + (j - 1.5) * h * 0.36, x2 = j == 4 ? x + h * 0.75 : x1 + (_r(k, j + 3) - 0.5) * 2;
          for (final (lw, kk) in const [(3.0, C3(0.12, 0.06, 0.03)), (1.4, C3(0.98, 0.78, 0.42))]) {
            rgb(c, kk, 0.85);
            c.setLineWidth(lw * s / 300);
            c.moveTo(x1, y + (j == 4 ? h * 0.32 : h * 0.5));
            c.lineTo(x2, y - (j == 4 ? h * 0.32 : h * 0.5));
            c.stroke();
          }
        }
      }
    case 'watching leaves':
      for (var i = 0; i < 44; i++) {
        final an = _r(i, 1) * math.pi * 2, d = (0.5 + 0.62 * _r(i, 2)) * s, x = math.cos(an) * d * 1.45, y = math.sin(an) * d * 0.72 - s * 0.12;
        if (y > s * 0.22) continue;
        final to = math.atan2(-y, -x), from = to + math.pi * (0.5 + _r(i, 3)) * (i.isEven ? 1 : -1), q = ease((open * 1.25 - 0.25 * _r(i, 4)).clamp(0.0, 1.0));
        final ang = from + (to - from) * q + 0.04 * math.sin(t * 2 + i) * (1 - q), l = s * (0.13 + 0.07 * _r(i, 5));
        leaf(c, x - math.cos(ang) * l / 2, y - math.sin(ang) * l / 2, l, ang, k: C3(0.95, 0.72 + 0.1 * _r(i, 6), 0.24));
      }
    case 'bark crack' || 'gripped crack':
      // the bark splits (to 0.3), a small hand comes out (0.55), then her face (1)
      final grip = what == 'gripped crack', o = grip ? 1.0 : open;
      if (o <= 0.01) return true;
      final wide = math.min(1.0, o / 0.3), w = s * (0.035 * wide + 0.13 * ((o - 0.3) / 0.7).clamp(0.0, 1.0)), h = s * 0.82;
      ui.Path crack(double g) {
        final p = ui.Path()..moveTo(0, -h - g);
        const jag = [0.35, 0.72, 0.6, 1.0, 0.85, 1.0, 0.7, 0.8, 0.4];
        for (var i = 0; i < jag.length; i++) {
          p.lineTo(-w * jag[i] - g, -h + h * (i + 1) / (jag.length + 1));
        }
        p.lineTo(-w * 0.1, g);
        for (var i = jag.length - 1; i >= 0; i--) {
          p.lineTo(w * jag[(i + 2) % jag.length] + g, -h + h * (i + 0.6) / (jag.length + 1));
        }
        return p..close();
      }
      glow(c, 0, -h * 0.55, s * 0.5 * wide, const C3(1, 0.72, 0.25), 0.55);
      c.cv.save();
      c.cv.transform(c.ctm.m4());
      c.cv.drawPath(crack(s * 0.016), ui.Paint()..color = const ui.Color(0xFF1E0F07));
      c.cv.drawPath(crack(0), ui.Paint()..shader = ui.Gradient.radial(ui.Offset(0, -h * 0.5), h * 0.6, const [ui.Color(0xFFFFE6A0), ui.Color(0xFFE8A030), ui.Color(0xFF7A3E0A)], const [0, 0.45, 1]));
      c.cv.restore();
      final fa = ((o - 0.6) / 0.4).clamp(0.0, 1.0);
      if (fa > 0) {
        c.cv.save();
        c.cv.clipPath(crack(0).transform(c.ctm.m4()));
        final wasS = figureShadow;
        figureShadow = false;
        c.pushOpacity(fa);
        final hh = s * 0.98;
        person(c, 'malli', s * 0.02, hh * 0.24, hh, charLook: CharLook.malli, t: t, expr: 'worried', mouth: 0.4 + 0.3 * math.sin(t * 9).abs(), turn: -0.5, look: (-0.4, 0), stick: false, blink: 0);
        c.popOpacity();
        figureShadow = wasS;
        c.cv.restore();
      }
      final out = ((o - 0.3) / 0.25).clamp(0.0, 1.0);
      if (out > 0) {
        // her arm, reaching for somebody
        final wave = math.sin(t * 7) * 3 * (1 - fa), hx = -s * (0.04 + 0.24 * out), hy = -s * 0.36 + wave;
        final lk = CharLook.malli, ax = s * 0.02, ay = -s * 0.37;
        taper(c, ax, ay, hx * 0.45, (ay + hy) / 2 + 2, s * 0.085, s * 0.07, inAir(lk.sleeve));
        taper(c, hx * 0.42, (ay + hy) / 2 + 2, hx, hy, s * 0.052, s * 0.04, inAir(lk.skin));
        hand(c, hx - s * 0.02, hy, s * 0.045, math.pi / 2, inAir(lk.skin), 1, fa * 0.5);
        if (grip) {
          for (var i = 0; i < 5; i++) {
            final q = (open * 1.6 - i * 0.13).clamp(0.0, 1.0);
            if (q <= 0) continue;
            final x = hx * (0.28 + i * 0.15), y = ay + (hy - ay) * (0.3 + i * 0.15), rr = s * 0.045;
            for (final (lw, k) in const [(8.0, C3(0.13, 0.07, 0.03)), (5.6, C3(0.4, 0.24, 0.12)), (1.6, C3(0.7, 0.48, 0.26))]) {
              rgb(c, inAir(k));
              c.setLineWidth(lw * s / 330);
              c.moveTo(x + rr * 1.8 + s * 0.05, y + s * 0.07);
              c.curveTo(x + rr, y + rr * 2.2, x - rr * 0.6 * q, y + rr * 1.3 * q, x - rr * 0.5 * q, y);
              c.curveTo(x - rr * 0.4 * q, y - rr * 1.5 * q, x + rr * 0.9, y - rr * 1.3 * q, x + rr * 0.9, y + rr * (1 - q));
              c.stroke();
            }
          }
        }
      }
    case 'leaf swirl':
      // golden leaves leave the ground and whirl up; at 1 they are blown away
      for (var i = 0; i < 46; i++) {
        final born = _r(i, 1) * 0.8;
        if (open < born) continue;
        final q = ((open - born) / (1 - born * 0.6)).clamp(0.0, 1.0), an = i * 2.4 + t * (1.2 + _r(i, 2)), rr = s * (0.1 + 0.34 * _r(i, 3)) * (0.6 + q);
        final x = math.cos(an) * rr, y = -s * (0.05 + 0.95 * _r(i, 4)) * (1 - 0.55 * q * (open > 0.84 ? 1 : 0)) + math.sin(an) * rr * 0.25;
        leaf(c, x, y, s * (0.045 + 0.035 * _r(i, 5)), an * 1.7, k: C3(1, 0.74 + 0.12 * _r(i, 6), 0.24), vein: false, a: math.min(1, q * 6));
      }
    case 'walking stick':
      for (final (w, k) in const [(7.0, C3(0.16, 0.09, 0.05)), (4.6, C3(0.5, 0.31, 0.17)), (1.4, C3(0.78, 0.55, 0.34))]) {
        rgb(c, inAir(k));
        c.setLineWidth(w * s / 100);
        c.moveTo(0, s * 0.42);
        c.lineTo(0, -s * 0.5);
        c.curveTo(0, -s * 0.66, s * 0.16, -s * 0.66, s * 0.16, -s * 0.52);
        c.stroke();
      }
    default:
      return false;
  }
  return true;
}
