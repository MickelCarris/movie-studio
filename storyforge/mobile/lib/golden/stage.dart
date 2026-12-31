// A small stage: any number of characters and things moving together.
//
// One moment is described as plain data (the same format Gemini answers with),
// so the app can act what a script says without a scene drawn for each line:
//   {"length": 3, "actors": [{"who": "A", "keys": [...]}], "things": [...], "fx": [...]}
// x: pixels from the middle (right is +). y: pixels above the ground.
// Hands: [forward, up] in % of the body height, or a spot: "B.ear", "head".
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'arms.dart';
import 'art.dart';
import 'bgs.dart' show drawPlace;
import 'cast.dart';
import 'cx.dart';
import 'gestures.dart' show gestureExprs;
import 'places4.dart' show shopCounter;
import 'scenes.dart';
import 'scenes5.dart' show handedThing;
import 'stage_scary.dart' show scaryThing, scaryThings;
import 'stage_tale.dart' show taleThing, taleThings;

const stageWays = {'stand', 'walk', 'run', 'sit', 'kneel', 'lie', 'back', 'fly'};
const stageSpots = {'head', 'ear', 'eye', 'mouth', 'shoulder', 'chest', 'belly', 'hand', 'neck', 'feet'};
const stageFx = {
  'rain', 'lightning', 'dark', 'mud', 'splash', 'dust', 'stars', 'zzz', 'tears', 'sparkle', 'shake', 'shooting star',
  'eyes', 'beam', 'dirt', 'notes', 'anger', 'hearts', 'burst', 'smoke', 'glow', 'fog', 'wisps', 'gloom', //
};

/// Approved stage actions made for this user's scripts, by verb ("juggles").
final Map<String, Map<String, Object?>> stageBook = {};

class StageError implements Exception {
  final String message;
  StageError(this.message);
  @override
  String toString() => message;
}

/// Checks an answer and keeps only what the stage can show.
Map<String, Object?> checkStage(Object? j) {
  if (j is! Map) throw StageError('The action is not a JSON object.');
  double num_(Object? v, String what, double lo, double hi) {
    final n = v is num ? v.toDouble() : double.tryParse('$v');
    if (n == null || !n.isFinite) throw StageError('$what must be a number.');
    return n.clamp(lo, hi).toDouble();
  }

  final length = num_(j['length'] ?? 3, 'length', 1.2, 7);
  final actors = j['actors'];
  if (actors is! List || actors.isEmpty || actors.length > 5) throw StageError('It needs 1 to 5 actors.');
  final ids = <String>{
    for (final a in actors)
      if (a is Map) '${a['who']}'
  };
  if (ids.any((i) => !RegExp(r'^[A-E]$').hasMatch(i)) || ids.length != actors.length) throw StageError('Actors are called A, B, C...');
  List<Map> keysOf(Object? raw, String what) {
    if (raw is! List || raw.isEmpty || raw.length > 24) throw StageError('$what needs 1 to 24 keys.');
    var last = -1.0;
    for (final k in raw) {
      if (k is! Map) throw StageError('$what: a key is not an object.');
      final t = num_(k['t'] ?? 0, '$what t', 0, length);
      if (t < last) throw StageError('$what: t must go up.');
      last = t;
    }
    return raw.cast<Map>();
  }

  Object? spot(Object? v, String what) {
    if (v == null || v == 'none' || v == '') return null;
    if (v is List && v.length == 2) return [num_(v[0], what, -45, 45), num_(v[1], what, 0, 125)];
    final p = '$v'.split('.');
    if (p.length == 1 && stageSpots.contains(p[0])) return p[0];
    if (p.length == 2 && ids.contains(p[0]) && stageSpots.contains(p[1])) return '$v';
    throw StageError('$what: "$v" is not a place for a hand.');
  }

  return {
    'length': length,
    'actors': [
      for (final a in actors.cast<Map>())
        {
          'who': '${a['who']}',
          'keys': [
            for (final k in keysOf(a['keys'], 'actor ${a['who']}'))
              {
                't': num_(k['t'] ?? 0, 't', 0, length),
                if (k['x'] != null) 'x': num_(k['x'], 'x', -520, 520),
                if (k['y'] != null) 'y': num_(k['y'], 'y', 0, 420),
                if (k['way'] != null) 'way': stageWays.contains('${k['way']}') ? '${k['way']}' : throw StageError('unknown way "${k['way']}".'),
                if (k['face'] != null) 'face': num_(k['face'], 'face', -1, 1),
                if (k['lean'] != null) 'lean': num_(k['lean'], 'lean', -180, 180),
                if (k['shake'] != null) 'shake': num_(k['shake'], 'shake', 0, 8),
                if (k['mouth'] != null) 'mouth': num_(k['mouth'], 'mouth', 0, 1),
                if (k['fade'] != null) 'fade': num_(k['fade'], 'fade', 0, 1),
                if (k['eyes'] != null) 'eyes': num_(k['eyes'], 'eyes', 0, 1),
                for (final n in const ['foot', 'foot_back', 'crouch'])
                  if (k[n] != null) n: num_(k[n], n, 0, 1),
                if (k['look_up'] != null) 'look_up': num_(k['look_up'], 'look_up', -1, 1),
                if (k['expr'] != null) 'expr': gestureExprs.contains('${k['expr']}') ? '${k['expr']}' : throw StageError('unknown expr "${k['expr']}".'),
                for (final n in const ['hand', 'hand_back'])
                  if (handPoses.contains('${k[n]}')) n: '${k[n]}',
                if (k.containsKey('front')) 'front': spot(k['front'], 'front'),
                if (k.containsKey('back')) 'back': spot(k['back'], 'back'),
              }
          ],
        }
    ],
    'things': [
      for (final a in ((j['things'] as List?) ?? const []).whereType<Map>().take(8))
        {
          'what': '${a['what'] ?? ''}'.trim().toLowerCase(),
          if (a['size'] != null) 'size': num_(a['size'], 'size', 6, 420),
          if (a['behind'] == true || a['behind'] == 1) 'behind': 1,
          'keys': [
            for (final k in keysOf(
                a['keys'] ??
                    const [
                      {'t': 0}
                    ],
                'thing'))
              {
                't': num_(k['t'] ?? 0, 't', 0, length),
                for (final n in const ['x', 'y', 'turn', 'open'])
                  if (k[n] != null) n: num_(k[n], n, -720, 720),
                if (k['in'] != null) 'in': spot(k['in'], 'in'),
                if (k['hide'] == true || k['hide'] == 1) 'hide': 1,
              }
          ],
        }
    ],
    'fx': [
      for (final f in ((j['fx'] as List?) ?? const []).whereType<Map>().take(10))
        if (stageFx.contains('${f['what']}'))
          {
            'what': '${f['what']}',
            'from': num_(f['from'] ?? 0, 'from', 0, length),
            'to': num_(f['to'] ?? length, 'to', 0, length),
            'x': num_(f['x'] ?? 0, 'x', -640, 640),
            'y': num_(f['y'] ?? 0, 'y', 0, 600),
            if (f['at'] != null) 'at': spot(f['at'], 'at'),
          }
    ],
    if (j['follow'] != null && ids.contains('${j['follow']}')) 'follow': '${j['follow']}',
    if (j['zoom'] != null) 'zoom': num_(j['zoom'], 'zoom', 1.05, 3),
    if (j['sounds'] is List)
      'sounds': [
        for (final s in (j['sounds'] as List).whereType<Map>().take(8)) {'t': num_(s['t'] ?? 0, 't', 0, length), 'what': '${s['what']}'}
      ],
  };
}

double _n(Map k, String n, double or) => (k[n] as num?)?.toDouble() ?? or;
double _hOf(CharLook lk) => lk.body == 'bala'
    ? 215.0
    : lk.body == 'malli'
        ? 205.0
        : 250.0;

/// Values stay until a later key changes them.
class _Now {
  final Map<String, Object?> a = {}, b = {}, was = {}; // now, next, before now
  double q = 0, ta = 0;
  final double t;
  double? tb;
  _Now(List keys, this.t) {
    for (final k in keys.cast<Map>()) {
      final kt = _n(k, 't', 0);
      if (kt <= t || a.isEmpty) {
        was
          ..clear()
          ..addAll(a);
        _add(a, k);
        ta = kt;
      } else {
        b
          ..addAll(a);
        _add(b, k);
        tb = kt;
        break;
      }
    }
    if (tb == null) {
      b.addAll(a);
    } else {
      q = ((t - ta) / math.max(0.001, tb! - ta)).clamp(0.0, 1.0);
    }
  }
  /// Hidden only while a key says so; an offset belongs to where the thing is.
  static void _add(Map<String, Object?> m, Map k) {
    m.remove('hide');
    if (k.containsKey('in')) {
      m
        ..remove('x')
        ..remove('y');
    }
    m.addAll(k.cast<String, Object?>());
  }

  double v(String n, double or, {bool linear = false}) {
    final x = _n(a, n, or), y = _n(b, n, or);
    return x + (y - x) * (linear ? q : ease(q));
  }
}

class _Body {
  final GoldenCharacter ch;
  final _Now now;
  double x = 0, y = 0, h = 200, lean = 0, face = 0, u = 2;
  _Body(this.ch, this.now);
  bool get crow_ => ch.kind == 'crow';

  (double, double) world(double dx, double dy) {
    final r = lean * math.pi / 180, c = math.cos(r), s = math.sin(r);
    return (x + dx * c - dy * s, y + dx * s + dy * c);
  }

  (double, double) spot(String s) {
    final f = face < 0 ? -1.0 : 1.0;
    if (crow_) return world(s == 'feet' ? 0 : f * 28, s == 'feet' ? 19 : -50);
    final sit = now.a['way'] == 'sit'
        ? 26 * u
        : now.a['way'] == 'kneel'
            ? kneelDrop(this) * u
            : 0.0;
    final (dx, dy) = switch (s) {
      'head' => (0.0, -95.0),
      'ear' => (f * 13, -77.0),
      'eye' => (f * 6, -76.0),
      'mouth' => (f * 4, -67.2),
      'shoulder' => (f * 10, -60.0),
      'neck' => (0.0, -62.0),
      'chest' => (f * 3, -50.0),
      'hand' => (f * 17, -40.0),
      'feet' => (0.0, 0.0),
      _ => (f * 4, -42.0),
    };
    return world(dx * u, dy * u + sit);
  }
}

(double, double) _lerp((double, double) a, (double, double) b, double q) => (a.$1 + (b.$1 - a.$1) * q, a.$2 + (b.$2 - a.$2) * q);

/// Which places the stage needs.
Set<(String, bool)> placesForStage(Shot s) => s.kind == 'stage' ? {((s.ex['place'] as String?) ?? 'square', false)} : const {};

Aff _v(double z, double cx, double cy) => Aff.identity.translate(640, 360).scale(z, z).translate(-cx, -cy);

bool paintStage(ui.Canvas cv, Planned s, double t, PlaceImages pl, CastBook? cast) {
  if (s.kind != 'stage') return false;
  final place = (s.ex['place'] as String?) ?? 'square', shop = place == 'shop';
  final spec = (s.ex['stage'] as Map).cast<String, Object?>();
  final names = [for (final n in (s.ex['who'] as List?) ?? const []) '$n'];
  final mid = place == 'village_night'
      ? 812.0
      : shop
          ? 540.0
          : 640.0;
  // the village well stands where the picture has it
  final atWell = spec['at'] == 'well' && place == 'village_night';
  drawStage(cv, spec, t, s.d, names.map((n) => cast?.byName(n)).toList(), mid: atWell ? 600 - _n(spec, 'wellX', 0) : mid, k: shop ? 1.5 : 1, gy: shop ? 700 : 660, background: (z, cx, cy) => drawPlace(cv, pl.get(place, false), z, cx, cy), front: shop ? shopCounter : null, roof: indoors.contains(place));
  return true;
}

/// Draws a moment. [who]: the characters playing A, B, C...
void drawStage(ui.Canvas cv, Map<String, Object?> spec, double t, double d, List<GoldenCharacter?> who, {double mid = 640, double gy = 660, double k = 1, required void Function(double z, double cx, double cy) background, void Function(Cx)? front, bool roof = false}) {
  final length = _n(spec, 'length', 3);
  final tt = math.min(t, length);
  final bodies = <String, _Body>{};
  final fx = ((spec['fx'] as List?) ?? const []).cast<Map>();
  var lo = 1e9, hi = -1e9, top = 0.0;
  for (final a in (spec['actors'] as List).cast<Map>()) {
    final i = '${a['who']}'.codeUnitAt(0) - 65;
    final ch = i < who.length ? who[i] : null;
    if (ch == null || ch.kind == 'voice') continue;
    final now = _Now(a['keys'] as List, tt), b = _Body(ch, now);
    final way = '${now.a['way'] ?? 'stand'}';
    b
      ..h = _hOf(ch.look) * k
      ..u = _hOf(ch.look) * k / 100
      ..x = mid + now.v('x', 0, linear: way == 'walk' || way == 'run' || way == 'fly') * k
      ..y = gy - now.v('y', 0) * k
      ..lean = now.v('lean', 0)
      ..face = now.v('face', 0);
    final sh = now.v('shake', 0);
    if (sh > 0) b.x += sh * math.sin(t * 43 + i);
    bodies['${a['who']}'] = b;
    for (final key in (a['keys'] as List).cast<Map>()) {
      if (key['x'] != null) {
        // someone lying takes up his whole length
        final lie = math.sin(_n(key, 'lean', 0) * math.pi / 180) * b.h / k * 0.8;
        lo = math.min(lo, _n(key, 'x', 0) + math.min(0, lie));
        hi = math.max(hi, _n(key, 'x', 0) + math.max(0, lie));
      }
      top = math.max(top, _n(key, 'y', 0) + (b.crow_ ? 60 : b.h / k));
    }
  }
  // too far for the arm: people lean in, they do not grow
  for (final b in bodies.values) {
    if (b.crow_ || b.lean.abs() > 45 || const {'walk', 'run', 'back', 'sit', 'lie'}.contains(b.now.a['way'])) continue;
    for (final front in const [true, false]) {
      final v = b.now.q > 0.4 ? b.now.b[front ? 'front' : 'back'] : b.now.a[front ? 'front' : 'back'];
      if (v is! String || !v.contains('.')) continue;
      final o = bodies[v.split('.').first], side = (b.face < 0 ? -1.0 : 1.0) * (front ? 1 : -1);
      if (o == null || o == b) continue;
      var to = o.spot(v.split('.').last);
      if (!o.crow_ && const {'shoulder', 'ear'}.contains(v.split('.').last)) to = (o.x + (to.$1 - o.x).abs() * (b.x < o.x ? -1 : 1), to.$2);
      final s = b.world(side * 11.2 * b.u, -59 * b.u + way(b));
      final far = math.sqrt(math.pow(to.$1 - s.$1, 2) + math.pow(to.$2 - s.$2, 2)) / b.u - armReach * 0.97;
      if (far <= 0) continue;
      final arrive = b.now.a[front ? 'front' : 'back'] == v ? 1.0 : ease(((b.now.q - 0.4) / 0.6).clamp(0.0, 1.0));
      // first half a step nearer, then a little lean
      final dir = to.$1 > b.x ? 1 : -1, k = arrive * (front ? 1 : 0.4);
      b.x += dir * math.min(9, far) * b.u * k;
      b.lean += dir * (far - 9).clamp(0, 8) * 0.95 * k;
    }
  }
  if (lo > hi) lo = hi = 0;
  final things = [for (final x in ((spec['things'] as List?) ?? const []).cast<Map>()) (x, _Now(x['keys'] as List, tt))];
  for (final (_, n) in things) {
    if (n.a['x'] != null && n.a['in'] == null) {
      lo = math.min(lo, _n(n.a, 'x', 0));
      hi = math.max(hi, _n(n.a, 'x', 0));
    }
  }
  final follow = bodies['${spec['follow']}'];
  final wide = follow != null ? 330.0 : hi - lo;
  final z = ((spec['zoom'] as num?)?.toDouble() ?? math.min(1280 / (wide + 330) / k, 560 / (top + 40) / k).clamp(1.08, 2.25).toDouble()) + 0.05 * (t / d);
  final edge = 640 / z;
  final cx = (follow != null ? follow.x : mid + (lo + hi) / 2 * k).clamp(edge, 1280 - edge).toDouble();
  final cy = math.max(360 / z, math.min(gy - math.min(top, 330) * k * 0.52, 719 - 360 / z));
  var jolt = 0.0;
  for (final f in fx) {
    if (f['what'] == 'shake' && t >= _n(f, 'from', 0) && t <= _n(f, 'to', length)) jolt = 5 * math.sin(t * 60);
  }
  background(z, cx, cy + jolt);
  final c = Cx(cv, _v(z, cx, cy + jolt));

  double on(Map f) {
    final a = _n(f, 'from', 0), b = _n(f, 'to', length);
    if (t < a || (t > b && b < length - 0.01)) return 0;
    return math.min(1, (t - a) / 0.18).clamp(0.0, 1.0).toDouble();
  }

  // where a thing is now
  (double, double) placeOf(Map<String, Object?> key) {
    if (key['in'] is String) {
      final p = '${key['in']}'.split('.');
      final b = bodies[p.first];
      if (b != null) {
        final hand = p.last == 'hand' ? _handNow(b, true, bodies) : null;
        final (x, y) = hand ?? b.spot(p.last);
        return (x + _n(key, 'x', 0) * k, y - _n(key, 'y', 0) * k);
      }
    }
    return (mid + _n(key, 'x', 0) * k, gy - _n(key, 'y', 0) * k);
  }

  void thing(Map x, _Now n) {
    if (n.a['hide'] != null) return;
    final (px, py) = _lerp(placeOf(n.a), placeOf(n.b), n.b['hide'] != null || n.a['in'] != n.b['in'] && n.a['in'] != null ? 0 : n.q); // held until it is really taken
    final size = _n(x, 'size', 46) * k, turn = n.v('turn', 0, linear: true);
    c.save();
    c.translate(px, py);
    c.rotate(turn * math.pi / 180);
    stageThing(c, '${x['what']}', size, t, n.v('open', 0));
    c.restore();
  }

  for (final f in fx) {
    if (const {'mud', 'glow', 'shooting star'}.contains(f['what'])) _fx(c, f, t, on(f), bodies, mid, gy, k);
  }
  for (final (x, n) in things) {
    if (x['behind'] != null) thing(x, n);
  }
  final order = bodies.entries.toList(), held = ((spec['things'] as List?) ?? const []).cast<Map>();
  // someone deep in a hole: only what is above its edge shows
  final sink = spec['sink'] as Map?;
  for (final e in order) {
    if (sink != null && sink['who'] == e.key) {
      final t0 = _n(sink, 'start', 0), q = ease(((t - t0) / (_n(sink, 'until', 1) - t0)).clamp(0.0, 1.0)), from = _n(sink, 'from', 0), deep = (from + (_n(sink, 'to', 0) - from) * q) * k;
      c.save();
      c.rectangle(e.value.x - 400, e.value.y - 600, 800, 600);
      c.clip();
      e.value.y += deep;
      final was = figureShadow;
      figureShadow = false;
      _drawBody(c, e.value, t, 66, bodies, who: e.key, things: held);
      figureShadow = was;
      c.restore();
      continue;
    }
    _drawBody(c, e.value, t, e.key.codeUnitAt(0), bodies, who: e.key, things: held);
  }
  if (spec['ropeTo'] is List && bodies.isNotEmpty) {
    // from the hands over the edge, and down
    final to = (spec['ropeTo'] as List).cast<num>(), p = _handNow(bodies['A']!, true, bodies) ?? bodies['A']!.spot('hand'), x = mid + to[0] * k, y = gy - to[1] * k;
    for (final (w, col_) in const [(7.0, C3(0.32, 0.22, 0.12)), (4.4, C3(0.78, 0.62, 0.4))]) {
      rgb(c, inAir(col_));
      c.setLineWidth(w * k);
      c.moveTo(p.$1, p.$2);
      c.curveTo((p.$1 * 2 + x) / 3, (p.$2 * 2 + y) / 3 + 5, (p.$1 + x * 2) / 3, y - 8, x, y);
      c.stroke();
    }
  }
  if (spec['rope'] != null && bodies.length > 1) {
    final p = _handNow(bodies['A']!, true, bodies) ?? bodies['A']!.spot('hand'), q = _handNow(bodies['B']!, true, bodies) ?? bodies['B']!.spot('hand');
    for (final (w, col_) in const [(7.0, C3(0.32, 0.22, 0.12)), (4.4, C3(0.78, 0.62, 0.4))]) {
      rgb(c, inAir(col_));
      c.setLineWidth(w * k);
      c.moveTo(p.$1, p.$2);
      c.curveTo((p.$1 * 2 + q.$1) / 3, (p.$2 * 2 + q.$2) / 3 + 6, (p.$1 + q.$1 * 2) / 3, (p.$2 + q.$2 * 2) / 3 + 6, q.$1, q.$2);
      c.stroke();
    }
  }
  for (final (x, n) in things) {
    if (x['behind'] == null) thing(x, n);
  }
  if (front != null) front(c);
  for (final f in fx) {
    if (!const {'mud', 'glow', 'shooting star', 'dark', 'rain', 'fog', 'gloom', 'lightning', 'eyes', 'beam'}.contains(f['what'])) _fx(c, f, t, on(f), bodies, mid, gy, k);
  }
  // over the whole picture
  for (final f in fx) {
    final a = on(f);
    if (a <= 0) continue;
    switch (f['what']) {
      case 'dark':
        paintDark(cv, a);
      case 'rain':
        if (!roof) paintRain(cv, t, a);
      case 'fog':
        paintFog(cv, t, a);
      case 'gloom':
        paintGloom(cv, a * _n(f, 'much', 1));
      case 'lightning':
        paintLightning(cv, t - _n(f, 'from', 0));
      case 'eyes' || 'beam':
        _fx(c, f, t, a, bodies, mid, gy, k);
    }
  }
}

/// Where the front (or back) hand is, or null when it hangs down.
(double, double)? _handNow(_Body b, bool front, Map<String, _Body> all, {double ago = 0}) {
  final n = front ? 'front' : 'back';
  final f = b.face < 0 ? -1.0 : 1.0;
  (double, double)? at(Object? v) {
    if (v is List)
      return b.world(
          f * (v[0] as num) * b.u,
          -(v[1] as num) * b.u +
              (b.now.a['way'] == 'sit'
                  ? 26 * b.u
                  : b.now.a['way'] == 'kneel'
                      ? kneelDrop(b) * b.u
                      : 0));
    if (v is String) {
      final p = v.split('.');
      final o = p.length == 2 ? all[p.first] : b;
      if (o == null) return null;
      final q = o.spot(p.last);
      // the shoulder or ear on this side, not the one behind the head
      return o != b && !o.crow_ && const {'shoulder', 'ear'}.contains(p.last) && (q.$1 - o.x).abs() > 1 ? (o.x + (q.$1 - o.x).abs() * (b.x < o.x ? -1 : 1), q.$2) : q;
    }
    return null;
  }

  final now = b.now, side = (front ? f : -f).toInt(), low = way(b);
  final s = b.world(side * 11.2 * b.u, -59 * b.u + low), rest = b.world(side * 14.9 * b.u, -37.4 * b.u + low);
  final from = at(now.a[n]), to = at(now.b[n]), a = from ?? rest, z = to ?? rest;
  (double, double) near((double, double) p) {
    // no arm is longer than it is
    final dx = p.$1 - s.$1, dy = p.$2 - s.$2, d = math.sqrt(dx * dx + dy * dy), m = armReach * 1.1 * b.u;
    return d <= m ? p : (s.$1 + dx * m / d, s.$2 + dy * m / d);
  }

  final span = now.tb, dist = math.sqrt(math.pow(z.$1 - a.$1, 2) + math.pow(z.$2 - a.$2, 2)) / b.u, t = now.t - ago;
  // it waits, then goes in time to be there: hands do not float about slowly
  final q = span == null || dist < 0.5 ? 0.0 : lateStart(t, now.ta, span, dist);
  if (from == null && q <= 0) {
    // just let go: the hand still has to come down
    final before = at(now.was[n]);
    if (before == null || t - now.ta > 0.05) return null;
  }
  if (q > 0) return near(swingHand(s, near(a), near(z), q, side));
  // the arm gives a little when it stops
  final p0 = at(now.was[n]) ?? (now.was.isEmpty ? null : rest), since = t - now.ta;
  if (p0 != null && since >= 0 && since < 0.5) {
    final dx = a.$1 - p0.$1, dy = a.$2 - p0.$2, k = 0.055 * math.sin(since * 17) * math.exp(-since * 9);
    if (dx.abs() + dy.abs() < 60 * b.u) return near((a.$1 + dx * k, a.$2 + dy * k));
  }
  return near(a);
}

/// How much lower somebody is on the knees (a boy in shorts kneels upright).
double kneelDrop(_Body b) => b.ch.look.body == 'bala' && b.ch.look.creature == null ? 7 : 17;

double way(_Body b) => b.now.a['way'] == 'sit'
    ? 26 * b.u
    : b.now.a['way'] == 'kneel'
        ? kneelDrop(b) * b.u
        : 0;

/// What the hand does there: told by the key ("hand": "point"), or by the place.
String _poseNow(_Body b, bool front, String who, List<Map> things) {
  final m = b.now.q > 0.5 ? b.now.b : b.now.a, v = m[front ? 'front' : 'back'], told = m[front ? 'hand' : 'hand_back'];
  if (told is String && handPoses.contains(told)) return told;
  if (front && things.any((x) => (_Now(x['keys'] as List, b.now.t).a['in']) == '$who.hand')) return 'hold';
  if (v is String) return const {'hand', 'neck', 'ear'}.contains(v.split('.').last) && v.contains('.') ? 'hold' : 'flat';
  if (v is List) {
    final x = (v[0] as num).abs(), y = v[1] as num;
    return y > 84 || x > 19 && y > 40 ? 'open' : 'rest';
  }
  return 'rest';
}

void _drawBody(Cx c, _Body b, double t, int seed, Map<String, _Body> all, {String who = '', List<Map> things = const []}) {
  final a = b.now.a, way = '${a['way'] ?? 'stand'}', lk = b.ch.look;
  final f = b.face < 0 ? -1.0 : 1.0;
  final mouth = b.now.v('mouth', 0) * (_n(a, 'mouth', 0) > 0.45 && _n(b.now.b, 'mouth', 0) > 0.45 ? 0.65 + 0.35 * math.sin(t * 13) : 1);
  final shut = b.now.v('eyes', 0), blink = shut > 0 ? shut : blinkAt(t, seed);
  final expr = '${(b.now.q > 0.5 ? b.now.b : a)['expr'] ?? 'smile'}';
  if (b.crow_) {
    crow(c, b.x, b.y - 21, 112, t, mouth: mouth, flap: way == 'fly' ? math.sin(t * 25) * 0.9 : 0, look: f, blink: blink);
    return;
  }
  final gone = b.now.v('fade', 0);
  if (gone > 0.98) return;
  if (gone > 0.01) c.pushOpacity(1 - gone);
  c.save();
  c.translate(b.x, b.y);
  c.rotate(b.lean * math.pi / 180);
  c.translate(-b.x, -b.y);
  final hands = {true: _handNow(b, true, all), false: _handNow(b, false, all)};
  // hands are given in the world: turn them back into the leaning body
  (double, double) local((double, double) p) {
    final r = -b.lean * math.pi / 180, dx = p.$1 - b.x, dy = p.$2 - b.y;
    return (b.x + dx * math.cos(r) - dy * math.sin(r), b.y + dx * math.sin(r) + dy * math.cos(r));
  }

  final lying = b.lean.abs() > 60, air = b.now.v('y', 0) > 4;
  final wasShadow = figureShadow;
  if (lying || air) figureShadow = false;
  if ((way == 'walk' || way == 'run') && !lying) {
    (double, double)? carry((double, double)? p) {
      if (p == null) return null;
      final q = local(p);
      return ((q.$1 - b.x) / b.u * f, (q.$2 - b.y) / b.u);
    }

    farCarry = carry(hands[false]);
    personSide(c, lk.body, b.x, b.y, b.h, t: t, phase: t * (way == 'run' ? 2.1 : 1.05), run: way == 'run', mouth: mouth, blink: blink, expr: expr, dirn: f, charLook: lk, carry: carry(hands[true]));
  } else if (way == 'sit') {
    personSit(c, lk.body, b.x, b.y, b.h,
        t: t,
        mouth: mouth,
        blink: blink,
        expr: expr,
        look: (b.face * 0.5, -b.now.v('look_up', 0) * 0.5),
        charLook: lk,
        arm: {
          for (final front in const [true, false])
            if (hands[front] != null) (front ? f : -f).toInt(): double.nan
        });
  } else if (way == 'back') {
    personBack(c, lk.body, b.x, b.y, b.h, t: t, charLook: lk, arms: hands[true] != null ? 2.6 : 0);
  } else {
    final side = f.toInt();
    person(c, lk.body, b.x, b.y, b.h, charLook: lk, t: t, mouth: mouth, blink: blink, expr: expr, pose: way == 'kneel' ? 'kneel' : 'stand', stick: false, feet: {side: b.now.v('foot', 0), -side: b.now.v('foot_back', 0)}, crouch: b.now.v('crouch', 0), turn: b.face * 0.85, look: (
      b.face * 0.55,
      -b.now.v('look_up', 0) * 0.6
    ), arm: {
      side: hands[true] != null ? double.nan : 0.14 + 0.03 * math.sin(t * 2 + seed),
      -side: hands[false] != null ? double.nan : 0.14 + 0.03 * math.sin(t * 2 + seed + 1),
    });
  }
  if (way != 'back' && !(way == 'walk' || way == 'run') || lying) {
    for (final front in const [false, true]) {
      final p = hands[front];
      if (p == null) continue;
      final side = (front ? f : -f).toInt();
      final s = shoulderPos[side] ?? (b.x + side * 11 * b.u, b.y - 60 * b.u);
      if (lk.creature != null && lk.creature!.plan != 'biped') continue;
      final (hx, hy) = local(p);
      final before = _handNow(b, front, all, ago: 0.05);
      // the hand trails a little behind the moving arm
      var lag = 0.0;
      if (before != null) {
        final (ox, oy) = local(before);
        final ax = hx - s.$1, ay = hy - s.$2, l = math.max(1.0, math.sqrt(ax * ax + ay * ay));
        lag = -(ax * (hy - oy) - ay * (hx - ox)) / l / b.u * 0.13;
      }
      handPos[side] = drawArm(c, lk, side, s, (hx, hy), b.u, pose: _poseNow(b, front, who, things), wrist: lag.clamp(-0.6, 0.6), air: true, stretch: 1.12, chub: lk.body == 'bala' ? 1.12 : 1);
    }
  }
  figureShadow = wasShadow;
  c.restore();
  if (gone > 0.01) c.popOpacity();
}

// ------------------------------------------------------------ weather, light

void paintDark(ui.Canvas cv, double a) => cv.drawRect(const ui.Rect.fromLTWH(-200, -200, 1680, 1120), ui.Paint()..color = ui.Color.fromRGBO(4, 6, 22, 0.62 * a));

void paintRain(ui.Canvas cv, double t, double a) {
  cv.drawRect(const ui.Rect.fromLTWH(-200, -200, 1680, 1120), ui.Paint()..color = ui.Color.fromRGBO(26, 38, 60, 0.34 * a));
  for (var layer = 0; layer < 3; layer++) {
    final p = ui.Path(), len = 22.0 + 17 * layer, speed = 900.0 + 420 * layer;
    for (var i = 0; i < 90 - layer * 18; i++) {
      final x0 = ((i * 137.5 + layer * 61) % 1400) - 40, y = ((i * 211.3 + t * speed) % 800) - 50, x = x0 - y * 0.12;
      p
        ..moveTo(x, y)
        ..lineTo(x - len * 0.12, y + len);
    }
    cv.drawPath(
        p,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 1.1 + layer * 0.6
          ..color = ui.Color.fromRGBO(205, 222, 245, (0.26 + 0.1 * layer) * a));
  }
  for (var i = 0; i < 34; i++) {
    final q = (t * 2.6 + i * 0.37) % 1, x = (i * 173.0 + (t * 2.6 + i * 0.37).floor() * 97) % 1280, y = 610 + (i * 53) % 105;
    cv.drawOval(
        ui.Rect.fromCenter(center: ui.Offset(x, y.toDouble()), width: 26 * q, height: 7 * q),
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = ui.Color.fromRGBO(215, 230, 250, 0.5 * (1 - q) * a));
  }
}

/// Moonlit gloom: cold and deep, but faces stay readable on a small phone.
void paintGloom(ui.Canvas cv, double a) {
  const all = ui.Rect.fromLTWH(-200, -200, 1680, 1120);
  cv.drawRect(all, ui.Paint()
    ..blendMode = ui.BlendMode.multiply
    ..color = ui.Color.lerp(const ui.Color(0xFFFFFFFF), const ui.Color(0xFF97A3C8), a)!);
  cv.drawRect(
      all,
      ui.Paint()
        ..shader = ui.Gradient.radial(const ui.Offset(640, 400), 820, [const ui.Color(0x00000008), ui.Color.fromRGBO(2, 4, 16, 0.3 * a), ui.Color.fromRGBO(1, 2, 10, 0.72 * a)], const [0.3, 0.62, 1.0]));
}

void paintFog(ui.Canvas cv, double t, double a) {
  cv.drawRect(const ui.Rect.fromLTWH(-200, -200, 1680, 1120), ui.Paint()..color = ui.Color.fromRGBO(120, 136, 160, 0.13 * a));
  for (var i = 0; i < 13; i++) {
    final w = 620.0 + 90 * (i % 4), x = ((i * 233.0 + t * (12 + 5 * (i % 3))) % (1280 + w)) - w * 0.5, y = 420.0 + (i * 71) % 300;
    final r = ui.Rect.fromCenter(center: ui.Offset(x, y + 8 * math.sin(t * 0.4 + i)), width: w, height: 150.0 + 40 * (i % 3));
    cv.drawOval(
        r,
        ui.Paint()
          ..shader = ui.Gradient.radial(r.center, w / 2, [ui.Color.fromRGBO(196, 208, 226, 0.24 * a), const ui.Color.fromRGBO(196, 208, 226, 0)], null, ui.TileMode.clamp,
              Aff.identity.translate(r.center.dx, r.center.dy).scale(1, r.height / w).translate(-r.center.dx, -r.center.dy).m4()));
  }
}

/// The look of a frightening scene: colder, darker at the edges, the light held
/// back to the middle, and the edges closing in very slowly.
void paintDread(ui.Canvas cv, double t, double p) {
  const all = ui.Rect.fromLTWH(-200, -200, 1680, 1120);
  cv.drawRect(all, ui.Paint()
    ..blendMode = ui.BlendMode.multiply
    ..color = const ui.Color(0xFFCCD6E2));
  final breath = 0.5 + 0.5 * math.sin(t * 1.15);
  cv.drawRect(
      all,
      ui.Paint()
        ..shader = ui.Gradient.radial(const ui.Offset(640, 350), 900 - 70 * p - 18 * breath, const [ui.Color(0x00000006), ui.Color(0x24000308), ui.Color(0xC4000206)], const [0.36, 0.62, 1.0]));
}

void paintLightning(ui.Canvas cv, double t) {
  if (t < 0 || t > 0.9) return;
  final a = (t < 0.12
          ? 1.0
          : t < 0.2
              ? 0.25
              : t < 0.34
                  ? 0.85
                  : 0.85 * (1 - (t - 0.34) / 0.56))
      .clamp(0.0, 1.0);
  cv.drawRect(const ui.Rect.fromLTWH(-200, -200, 1680, 1120), ui.Paint()..color = ui.Color.fromRGBO(225, 235, 255, 0.55 * a));
  final p = ui.Path()..moveTo(760, -10), side = ui.Path();
  var x = 760.0;
  for (var i = 1; i <= 11; i++) {
    x += const [-34, 22, -46, 30, -18, -40, 34, -26, 18, -30, 8][i - 1];
    p.lineTo(x, i * 45.0);
    if (i == 5) {
      side
        ..moveTo(x, i * 45.0)
        ..lineTo(x + 60, i * 45.0 + 52)
        ..lineTo(x + 48, i * 45.0 + 96)
        ..lineTo(x + 104, i * 45.0 + 150);
    }
  }
  for (final (w, o, blur) in const [(26.0, 0.4, 12.0), (7.0, 1.0, 0.0)]) {
    for (final q in [p, side]) {
      cv.drawPath(
          q,
          ui.Paint()
            ..style = ui.PaintingStyle.stroke
            ..strokeJoin = ui.StrokeJoin.bevel
            ..strokeWidth = q == side ? w * 0.5 : w
            ..maskFilter = blur > 0 ? ui.MaskFilter.blur(ui.BlurStyle.normal, blur) : null
            ..color = ui.Color.fromRGBO(240, 246, 255, o * a));
    }
  }
}

void _star(Cx c, double x, double y, double r, double turn) {
  c.newPath();
  for (var i = 0; i < 10; i++) {
    final a = turn + i * math.pi / 5 - math.pi / 2, q = i.isEven ? r : r * 0.45;
    i == 0 ? c.moveTo(x + math.cos(a) * q, y + math.sin(a) * q) : c.lineTo(x + math.cos(a) * q, y + math.sin(a) * q);
  }
  c.closePath();
}

void _fx(Cx c, Map f, double t, double a, Map<String, _Body> bodies, double mid, double gy, double k) {
  if (a <= 0) return;
  final from = _n(f, 'from', 0), dt = t - from;
  var x = mid + _n(f, 'x', 0) * k, y = gy - _n(f, 'y', 0) * k;
  if (f['at'] is String) {
    final p = '${f['at']}'.split('.');
    final b = bodies[p.first] ?? bodies.values.firstOrNull;
    if (b != null) (x, y) = b.spot(p.last);
  }
  switch (f['what']) {
    case 'mud':
      final m = inAir(const C3(0.3, 0.19, 0.11));
      for (final (w, h, q) in const [(118.0, 17.0, 1.0), (92.0, 11.0, 1.35)]) {
        c.setRgba(m.r * q, m.g * q, m.b * q, 1);
        ell(c, x, y + 4, w * k, h * k);
        c.fill();
      }
      c.setRgba(0.9, 0.95, 1, 0.25);
      ell(c, x - 30, y + 1, 30, 3);
      c.fill();
    case 'splash' || 'dirt' || 'burst':
      final col_ = switch (f['what']) { 'splash' => f['colour'] == 'water' ? const C3(0.65, 0.82, 0.95) : const C3(0.33, 0.21, 0.12), 'dirt' => const C3(0.45, 0.29, 0.16), _ => const C3(0.68, 0.33, 0.2) };
      final m = inAir(col_), loop = f['what'] == 'dirt';
      for (var i = 0; i < 26; i++) {
        final q = loop ? (dt * 1.6 + i / 26) % 1 : dt / 0.9;
        if (q > 1) continue;
        final an = -math.pi * (0.1 + 0.8 * ((i * 0.618) % 1)), v = (90 + 130 * ((i * 0.377) % 1)) * k;
        final px = x + math.cos(an) * v * q, py = y + math.sin(an) * v * q + 190 * k * q * q;
        c.setRgba(m.r, m.g, m.b, 1);
        final r = (3 + 5 * ((i * 0.713) % 1)) * k;
        if (f['what'] == 'burst') {
          c.newPath();
          for (var j = 0; j < 3; j++) {
            final b = q * 9 + i + j * 2.1;
            j == 0 ? c.moveTo(px + math.cos(b) * r * 2, py + math.sin(b) * r * 2) : c.lineTo(px + math.cos(b) * r * 1.7, py + math.sin(b) * r * 1.7);
          }
          c.closePath();
        } else {
          ell(c, px, py, r, r * 0.8);
        }
        c.fill();
      }
    case 'dust' || 'smoke':
      final m = inAir(f['what'] == 'dust' ? const C3(0.86, 0.75, 0.6) : const C3(0.75, 0.75, 0.78));
      for (var i = 0; i < 7; i++) {
        final q = (dt * 1.2 + i / 7) % 1;
        c.setRgba(m.r, m.g, m.b, 0.42 * (1 - q));
        ell(c, x + (i - 3) * 16 * k + 24 * math.sin(i * 2.4) * q, y - 6 - 44 * k * q, (8 + 22 * q) * k, (6 + 15 * q) * k);
        c.fill();
      }
    case 'stars':
      for (var i = 0; i < 5; i++) {
        final an = t * 4 + i * math.pi * 2 / 5;
        c.setRgba(1, 0.85, 0.25, 1);
        _star(c, x + math.cos(an) * 40 * k, y - 16 * k + math.sin(an) * 12 * k, 8 * k, t * 3 + i);
        fillStroke(c, const C3(1, 0.85, 0.25), lw: 1.4);
      }
    case 'zzz':
      for (var i = 0; i < 3; i++) {
        final q = (dt * 0.45 + i / 3) % 1, s = (9 + 15 * q) * k, px = x + (18 + 62 * q + 6 * math.sin(q * 9)) * k, py = y - (14 + 84 * q) * k;
        c.setRgba(1, 1, 1, math.sin(q * math.pi));
        c.setLineWidth(4.2 * k);
        c.moveTo(px - s / 2, py - s / 2);
        c.lineTo(px + s / 2, py - s / 2);
        c.lineTo(px - s / 2, py + s / 2);
        c.lineTo(px + s / 2, py + s / 2);
        c.stroke();
      }
    case 'tears':
      for (var i = 0; i < 4; i++) {
        final q = (dt * 0.9 + i / 4) % 1;
        c.setRgba(0.72, 0.88, 1, 0.95 * (1 - q * q));
        ell(c, x + (i.isEven ? 0 : -11) * k, y + (2 + 44 * q) * k, 2.6 * k, 4.2 * k);
        c.fill();
      }
    case 'sparkle':
      for (var i = 0; i < 12; i++) {
        final q = (dt * 0.8 + i * 0.29) % 1, an = i * 2.4, r = (14 + 46 * ((i * 0.618) % 1)) * k;
        c.setRgba(1, 0.92, 0.55, math.sin(q * math.pi));
        _star(c, x + math.cos(an) * r, y + math.sin(an) * r - 14 * q, 6.5 * k, t);
        c.fill();
      }
    case 'hearts' || 'notes':
      for (var i = 0; i < 4; i++) {
        final q = (dt * 0.55 + i / 4) % 1, px = x + (24 * math.sin(i * 2.2 + q * 4)) * k, py = y - (10 + 80 * q) * k, s = 7 * k;
        if (f['what'] == 'hearts') {
          c.setRgba(0.95, 0.3, 0.42, math.sin(q * math.pi));
          c.newPath();
          c.moveTo(px, py + s);
          c.curveTo(px - s * 2, py - s * 0.4, px - s * 0.7, py - s * 1.6, px, py - s * 0.4);
          c.curveTo(px + s * 0.7, py - s * 1.6, px + s * 2, py - s * 0.4, px, py + s);
          c.fill();
        } else {
          c.setRgba(1, 0.95, 0.75, math.sin(q * math.pi));
          ell(c, px, py, s * 0.75, s * 0.55);
          c.fill();
          c.setLineWidth(2 * k);
          c.moveTo(px + s * 0.65, py);
          c.lineTo(px + s * 0.65, py - s * 2.6);
          c.lineTo(px + s * 1.5, py - s * 2);
          c.stroke();
        }
      }
    case 'anger':
      c.setLineWidth(4 * k);
      final g = 1 + 0.12 * math.sin(t * 14);
      c.setRgba(0.9, 0.16, 0.12, 1);
      for (var i = 0; i < 4; i++) {
        final an = i * math.pi / 2 + math.pi / 4;
        c.moveTo(x + math.cos(an - 0.45) * 13 * k * g, y - 8 + math.sin(an - 0.45) * 13 * k * g);
        c.curveTo(x + math.cos(an) * 5 * k, y - 8 + math.sin(an) * 5 * k, x + math.cos(an) * 5 * k, y - 8 + math.sin(an) * 5 * k, x + math.cos(an + 0.45) * 13 * k * g, y - 8 + math.sin(an + 0.45) * 13 * k * g);
        c.stroke();
      }
    case 'wisps':
      // breath-thin voices circling the head
      for (var i = 0; i < 7; i++) {
        final q = (dt * 0.35 + i / 7) % 1, an = i * 1.9 + dt * 0.9, r = (96 - 52 * q) * k;
        c.setRgba(0.75, 0.85, 1, 0.55 * math.sin(q * math.pi) * a);
        c.setLineWidth(2.4 * k);
        c.moveTo(x + math.cos(an) * r, y + 10 * k + math.sin(an) * r * 0.55);
        c.curveTo(x + math.cos(an + 0.35) * r * 1.12, y + 10 * k + math.sin(an + 0.35) * r * 0.7, x + math.cos(an + 0.7) * r * 0.9, y + 10 * k + math.sin(an + 0.7) * r * 0.45, x + math.cos(an + 1.05) * r, y + 10 * k + math.sin(an + 1.05) * r * 0.55);
        c.stroke();
      }
    case 'glow':
      glow(c, x, y, 130 * k, const C3(1, 0.85, 0.45), 0.75 * a);
    case 'shooting star':
      final q = (dt / 1.1).clamp(0.0, 1.0);
      if (q >= 1) return;
      final px = x + 330 * k * (q - 0.5), py = y + 150 * k * (q - 0.5);
      for (var i = 0; i < 26; i++) {
        c.setRgba(1, 0.95, 0.75, (1 - i / 26) * 0.75);
        ell(c, px - i * 7.5 * k, py - i * 3.4 * k, (5 - i * 0.17) * k, (5 - i * 0.17) * k);
        c.fill();
      }
      glow(c, px, py, 46 * k, const C3(1, 0.96, 0.75), 0.9);
      _star(c, px, py, 12 * k, t * 5);
      c.setRgba(1, 1, 0.9, 1);
      c.fill();
    case 'eyes':
      final open = (dt / 0.35).clamp(0.0, 1.0) * ((t % 2.3) > 2.15 ? 0.1 : 1.0);
      for (final s in const [-1.0, 1.0]) {
        glow(c, x + s * 27 * k, y, 40 * k, const C3(1, 0.12, 0.06), 0.7 * open);
        c.setRgba(1, 0.2, 0.1, 1);
        ell(c, x + s * 27 * k, y, 17 * k, 12 * k * open + 0.1);
        c.fill();
        c.setRgba(1, 0.86, 0.35, 1);
        ell(c, x + s * 27 * k, y, 9 * k, 9 * k * open + 0.1);
        c.fill();
        c.setRgba(0.05, 0, 0, 1);
        ell(c, x + s * 27 * k + 3 * math.sin(t * 1.4), y, 2.6 * k, 9 * k * open + 0.1);
        c.fill();
      }
    case 'beam':
      final b = bodies.values.firstOrNull, dir = (b?.face ?? 1) < 0 ? -1.0 : 1.0;
      c.newPath();
      c.moveTo(x, y - 5 * k);
      c.lineTo(x + dir * 520 * k, y - 150 * k);
      c.lineTo(x + dir * 520 * k, y + 90 * k);
      c.lineTo(x, y + 5 * k);
      c.closePath();
      c.setSource(RadialGradient(x, y, 6, x, y, 540 * k)
        ..stopRgba(0, 1, 0.97, 0.8, 0.8)
        ..stopRgba(1, 1, 0.93, 0.65, 0.05));
      c.fill();
  }
}

// ------------------------------------------------------------ things

const stageThings = {
  'broom', 'banana peel', 'stone', 'laddu', 'pot', 'broken pot', 'torch', 'towel', 'bucket', 'cot', 'window', 'coconut tree', 'well', 'well mouth', 'well front', 'wall', 'bush', //
  'ladder', 'ball', 'rope', 'rope knot', 'kolam', 'bicycle', 'plate', 'cooking pot', 'mat', 'box', 'hole', 'umbrella', 'lamp', ...scaryThings, ...taleThings,
};

/// A thing at (0, 0): what is held has its middle there, what stands has its foot there.
void stageThing(Cx c, String what, double s, double t, double open) {
  void fill(C3 k, {double lw = 1.6}) => fillStroke(c, inAir(k), lw: lw);
  void line(double x1, double y1, double x2, double y2, double w, C3 k) {
    for (final (ww, m) in [(w + 2.6, 0.35), (w, 1.0), (w * 0.35, 1.35)]) {
      final q = inAir(k * m);
      c.setRgba(math.min(1, q.r), math.min(1, q.g), math.min(1, q.b), 1);
      c.setLineWidth(ww);
      c.moveTo(x1, y1);
      c.lineTo(x2, y2);
      c.stroke();
    }
  }

  void poly(List<(double, double)> p) {
    c.newPath();
    c.moveTo(p[0].$1 * s, p[0].$2 * s);
    for (final q in p.skip(1)) {
      c.lineTo(q.$1 * s, q.$2 * s);
    }
    c.closePath();
  }

  if (scaryThings.contains(what) && scaryThing(c, what, s, t, open)) return;
  if (taleThings.contains(what) && taleThing(c, what, s, t, open)) return;
  switch (what) {
    case 'broom':
      line(0, s * 0.35, 0, -s * 0.5, s * 0.05, const C3(0.6, 0.42, 0.24));
      for (var i = -5; i <= 5; i++) {
        line(i * s * 0.012, -s * 0.45, i * s * 0.05, -s * (1.0 - i.abs() * 0.012), s * 0.018, C3(0.82, 0.68 - 0.02 * i.abs(), 0.36));
      }
      line(-s * 0.09, -s * 0.52, s * 0.09, -s * 0.52, s * 0.035, const C3(0.75, 0.2, 0.15));
    case 'banana peel':
      for (final (a, l) in const [(-1.15, 0.8), (-0.35, 0.55), (0.45, 0.6), (1.2, 0.85)]) {
        c.newPath();
        c.moveTo(-s * 0.1, -s * 0.22);
        c.curveTo(math.sin(a) * s * l * 0.6, -s * 0.3, math.sin(a) * s * l, -s * 0.12, math.sin(a) * s * l, s * 0.02);
        c.curveTo(math.sin(a) * s * l * 0.7, -s * 0.08, math.sin(a) * s * 0.3, -s * 0.08, s * 0.1, -s * 0.22);
        c.closePath();
        fill(const C3(0.96, 0.8, 0.2));
      }
      ell(c, 0, -s * 0.28, s * 0.07, s * 0.1);
      fill(const C3(0.45, 0.32, 0.12));
    case 'stone' || 'rock':
      poly(const [(-0.5, 0.1), (-0.3, -0.35), (0.2, -0.42), (0.5, -0.05), (0.32, 0.32), (-0.28, 0.35)]);
      fill(const C3(0.55, 0.53, 0.52));
      ell(c, -s * 0.05, -s * 0.18, s * 0.2, s * 0.1);
      c.setRgba(1, 1, 1, 0.25);
      c.fill();
    case 'laddu' || 'laddus' || 'sweet' || 'sweets':
      for (final (x, y) in what.endsWith('s') ? const [(-0.4, 0.0), (0.4, 0.0), (0.0, -0.55)] : const [(0.0, 0.0)]) {
        c.setSource(RadialGradient(x * s - s * 0.12, y * s - s * 0.14, s * 0.04, x * s, y * s, s * 0.42)
          ..stopRgba(0, 1, 0.85, 0.42, 1)
          ..stopRgba(1, 0.86, 0.5, 0.1, 1));
        ell(c, x * s, y * s, s * 0.4, s * 0.4);
        c.fillPreserve();
        c.setRgba(0.4, 0.2, 0.04, 1);
        c.setLineWidth(1.4);
        c.stroke();
        for (var i = 0; i < 9; i++) {
          c.setRgba(0.7, 0.36, 0.06, 0.7);
          ell(c, x * s + math.cos(i * 2.4) * s * 0.06 * math.sqrt(i * 3), y * s + math.sin(i * 2.4) * s * 0.06 * math.sqrt(i * 3), s * 0.035, s * 0.035);
          c.fill();
        }
      }
    case 'pot' || 'bucket' || 'cooking pot':
      final k = what == 'pot'
          ? const C3(0.72, 0.36, 0.2)
          : what == 'bucket'
              ? const C3(0.35, 0.5, 0.72)
              : const C3(0.5, 0.5, 0.54);
      if (what == 'cooking pot') {
        // on a clay stove with a fire
        for (final x in const [-0.42, 0.42]) {
          c.rectangle(x * s - s * 0.13, -s * 0.34, s * 0.26, s * 0.34);
          fill(const C3(0.55, 0.32, 0.2));
        }
        for (var i = -2; i <= 2; i++) {
          final h = s * (0.26 + 0.07 * math.sin(t * 12 + i * 2));
          c.newPath();
          c.moveTo(i * s * 0.1 - s * 0.07, 0);
          c.curveTo(i * s * 0.1 - s * 0.05, -h * 0.6, i * s * 0.1, -h * 0.7, i * s * 0.1, -h);
          c.curveTo(i * s * 0.1 + s * 0.05, -h * 0.6, i * s * 0.1 + s * 0.07, -h * 0.4, i * s * 0.1 + s * 0.07, 0);
          c.closePath();
          c.setRgba(1, 0.55 + 0.1 * i.abs(), 0.12, 0.95);
          c.fill();
        }
        glow(c, 0, -s * 0.12, s * 0.9, const C3(1, 0.55, 0.2), 0.4);
        c.save();
        c.translate(0, -s * 0.3);
      } else {
        c.save();
      }
      c.newPath();
      if (what == 'bucket') {
        c.moveTo(-s * 0.4, -s * 0.8);
        c.lineTo(s * 0.4, -s * 0.8);
        c.lineTo(s * 0.3, 0);
        c.lineTo(-s * 0.3, 0);
      } else {
        c.moveTo(-s * 0.26, -s * 0.86);
        c.curveTo(-s * 0.24, -s * 0.72, -s * 0.55, -s * 0.68, -s * 0.55, -s * 0.38);
        c.curveTo(-s * 0.55, -s * 0.08, -s * 0.28, 0, 0, 0);
        c.curveTo(s * 0.28, 0, s * 0.55, -s * 0.08, s * 0.55, -s * 0.38);
        c.curveTo(s * 0.55, -s * 0.68, s * 0.24, -s * 0.72, s * 0.26, -s * 0.86);
      }
      c.closePath();
      final a = inAir(k * 1.35), b = inAir(k * 0.45);
      c.setSource(RadialGradient(-s * 0.18, -s * 0.52, s * 0.05, 0, -s * 0.35, s * 0.72)
        ..stopRgba(0, math.min(1, a.r), math.min(1, a.g), math.min(1, a.b), 1)
        ..stopRgba(1, b.r, b.g, b.b, 1));
      c.fillPreserve();
      c.setRgba(b.r * 0.6, b.g * 0.6, b.b * 0.6, 1);
      c.setLineWidth(2);
      c.stroke();
      ell(c, 0, -s * (what == 'bucket' ? 0.8 : 0.87), s * (what == 'bucket' ? 0.4 : 0.32), s * 0.09);
      fill(what == 'bucket'
          ? const C3(0.6, 0.8, 0.95)
          : what == 'cooking pot'
              ? const C3(0.85, 0.5, 0.16)
              : k * 0.4);
      if (what == 'cooking pot') {
        for (var i = 0; i < 4; i++) {
          final q = (t * 0.5 + i / 4) % 1;
          c.setRgba(1, 1, 1, 0.28 * (1 - q));
          ell(c, s * 0.12 * math.sin(i * 2 + q * 5), -s * (0.95 + 0.85 * q), s * (0.08 + 0.14 * q), s * (0.07 + 0.1 * q));
          c.fill();
        }
      }
      c.restore();
    case 'broken pot':
      for (final (x, r, w) in const [(-0.5, -0.5, 0.34), (-0.1, 0.35, 0.42), (0.35, -0.2, 0.36), (0.62, 0.7, 0.24), (-0.78, 0.4, 0.2)]) {
        c.save();
        c.translate(x * s, -s * 0.08);
        c.rotate(r);
        c.newPath();
        c.moveTo(-w * s * 0.5, s * 0.06);
        c.curveTo(-w * s * 0.4, -w * s * 0.6, w * s * 0.1, -w * s * 0.8, w * s * 0.5, -w * s * 0.5);
        c.lineTo(w * s * 0.3, -w * s * 0.05);
        c.lineTo(w * s * 0.45, s * 0.06);
        c.lineTo(0, s * 0.02);
        c.closePath();
        fill(const C3(0.72, 0.36, 0.2));
        c.restore();
      }
    case 'torch':
      c.rectangle(-s * 0.4, -s * 0.09, s * 0.62, s * 0.18);
      fill(const C3(0.3, 0.32, 0.36));
      poly(const [(0.2, -0.09), (0.45, -0.17), (0.45, 0.17), (0.2, 0.09)]);
      fill(const C3(0.72, 0.18, 0.14));
      ell(c, s * 0.45, 0, s * 0.05, s * 0.16);
      c.setRgba(1, 0.97, 0.75, 1);
      c.fill();
    case 'towel' || 'shawl' || 'cloth':
      c.newPath();
      c.moveTo(-s * 0.16, -s * 0.1);
      c.lineTo(s * 0.16, -s * 0.1);
      final w = math.sin(t * 7) * s * 0.1;
      c.curveTo(s * 0.2 + w, s * 0.3, s * 0.08 - w, s * 0.6, s * 0.2 + w, s * 0.95);
      c.lineTo(-s * 0.18 + w, s * 0.9);
      c.curveTo(-s * 0.26 - w, s * 0.6, -s * 0.08 + w, s * 0.3, -s * 0.16, -s * 0.1);
      c.closePath();
      fill(const C3(0.95, 0.5, 0.16));
    case 'plate':
      ell(c, 0, 0, s * 0.62, s * 0.13);
      fill(const C3(0.72, 0.74, 0.78));
      stageThing(c..save(), 'laddus', s * 0.4, t, 0);
      c.restore();
    case 'cot' || 'bed':
      for (final x in const [-0.92, 0.92]) {
        c.rectangle(x * s - s * 0.045, -s * 0.52, s * 0.09, s * 0.52);
        fill(const C3(0.42, 0.25, 0.13));
      }
      c.rectangle(-s * 0.98, -s * 0.42, s * 1.96, s * 0.1);
      fill(const C3(0.5, 0.31, 0.17));
      c.rectangle(-s * 0.94, -s * 0.52, s * 1.88, s * 0.11);
      fill(const C3(0.86, 0.8, 0.68));
      c.rectangle(-s * 0.9, -s * 0.62, s * 0.4, s * 0.12);
      fill(const C3(0.95, 0.94, 0.9));
    case 'rope':
      return;
    case 'rope knot':
      for (var i = 0; i < 4 * open + 0.5; i++) {
        line(-s * 0.5, -i * s * 0.12, s * 0.5, -i * s * 0.12 - s * 0.05, s * 0.08, const C3(0.8, 0.63, 0.4));
      }
      if (open > 0.8) line(-s * 0.4, 0, -s * 0.7, s * 0.7, s * 0.07, const C3(0.8, 0.63, 0.4));
    case 'kolam':
      c.save();
      c.scale(1, 0.34);
      final n = (72 * open).floor();
      c.setLineWidth(4);
      for (var loop = 0; loop < 2; loop++) {
        c.setRgba(1, 1, 1, 0.95);
        for (var i = 0; i <= n; i++) {
          final a = i / 72 * math.pi * 2, r = s * (0.62 + 0.3 * math.cos(a * 4 + loop * math.pi));
          i == 0 ? c.moveTo(math.cos(a) * r, math.sin(a) * r) : c.lineTo(math.cos(a) * r, math.sin(a) * r);
        }
        c.stroke();
      }
      for (var i = 0; i < 9; i++) {
        c.setRgba(1, 0.95, 0.9, 1);
        ell(c, i == 8 ? 0 : math.cos(i * math.pi / 4) * s * 0.58, i == 8 ? 0 : math.sin(i * math.pi / 4) * s * 0.58, 5, 5);
        c.fill();
      }
      c.restore();
    case 'bicycle' || 'cycle' || 'bike':
      for (final x in const [-0.52, 0.52]) {
        ell(c, x * s, -s * 0.33, s * 0.32, s * 0.32);
        c.setRgba(0.12, 0.12, 0.14, 1);
        c.setLineWidth(s * 0.05);
        c.stroke();
        for (var i = 0; i < 6; i++) {
          final a = i * math.pi / 6 + t * 9;
          c.setRgba(0.6, 0.62, 0.66, 1);
          c.setLineWidth(1.1);
          c.moveTo(x * s - math.cos(a) * s * 0.3, -s * 0.33 - math.sin(a) * s * 0.3);
          c.lineTo(x * s + math.cos(a) * s * 0.3, -s * 0.33 + math.sin(a) * s * 0.3);
          c.stroke();
        }
      }
      const f = C3(0.2, 0.42, 0.72);
      for (final (x1, y1, x2, y2) in const [(-0.52, -0.33, -0.18, -0.75), (-0.18, -0.75, 0.38, -0.78), (0.38, -0.78, 0.0, -0.33), (0.0, -0.33, -0.18, -0.75), (-0.52, -0.33, 0.0, -0.33), (0.52, -0.33, 0.36, -0.95)]) {
        line(x1 * s, y1 * s, x2 * s, y2 * s, s * 0.045, f);
      }
      line(s * 0.24, -s * 0.98, s * 0.42, -s * 0.94, s * 0.04, const C3(0.3, 0.3, 0.33));
      ell(c, -s * 0.2, -s * 0.82, s * 0.14, s * 0.045);
      fill(const C3(0.3, 0.18, 0.12));
    case 'ladder':
      for (final x in const [-0.09, 0.09]) {
        line(x * s, 0, x * s * 0.8, -s, s * 0.018, const C3(0.6, 0.42, 0.24));
      }
      for (var i = 1; i < 11; i++) {
        line(-s * 0.09, -i * s * 0.09, s * 0.09, -i * s * 0.09, s * 0.013, const C3(0.68, 0.5, 0.3));
      }
    case 'ball':
      c.setSource(RadialGradient(-s * 0.15, -s * 0.18, s * 0.03, 0, 0, s * 0.52)
        ..stopRgba(0, 1, 0.62, 0.5, 1)
        ..stopRgba(1, 0.62, 0.1, 0.1, 1));
      ell(c, 0, 0, s * 0.5, s * 0.5);
      c.fill();
      c.setRgba(1, 1, 1, 0.85);
      c.setLineWidth(s * 0.07);
      c.moveTo(-s * 0.47, 0);
      c.curveTo(-s * 0.2, s * 0.2, s * 0.2, s * 0.2, s * 0.47, 0);
      c.stroke();
    case 'mat':
      poly(const [(-1.0, -0.06), (1.0, -0.06), (1.08, 0.08), (-1.08, 0.08)]);
      fill(const C3(0.8, 0.62, 0.36));
    case 'window':
      c.rectangle(-s * 0.5, -s * 0.5, s, s);
      fill(const C3(0.42, 0.25, 0.13));
      c.rectangle(-s * 0.42, -s * 0.42, s * 0.84, s * 0.84);
      c.setRgba(0.12, 0.17, 0.38, 1);
      c.fill();
      for (final (x, y) in const [(-0.2, -0.2), (0.15, -0.28), (0.24, 0.02)]) {
        c.setRgba(1, 1, 0.9, 0.9);
        ell(c, x * s, y * s, 2, 2);
        c.fill();
      }
      for (final side in const [-1.0, 1.0]) {
        // two wooden shutters; open: 1 = folded outside
        final w = s * 0.42 * (1 - 2 * open.clamp(0.0, 1.0));
        c.rectangle(math.min(side * s * 0.42, side * s * 0.42 - side * w), -s * 0.42, w.abs(), s * 0.84);
        fill(const C3(0.55, 0.35, 0.19));
      }
    case 'coconut tree':
      c.save();
      // a round trunk that bends a little, with the rings old leaves left
      double tx(double q) => s * 0.1 * q * q;
      double tw(double q) => s * (0.05 - 0.016 * q + 0.018 * math.exp(-q * 14));
      c.newPath();
      c.moveTo(tx(0) - tw(0), 0);
      for (var i = 1; i <= 24; i++) {
        c.lineTo(tx(i / 24) - tw(i / 24), -s * i / 24);
      }
      for (var i = 24; i >= 0; i--) {
        c.lineTo(tx(i / 24) + tw(i / 24), -s * i / 24);
      }
      c.closePath();
      final ta = inAir(const C3(0.72, 0.6, 0.45)), tb = inAir(const C3(0.36, 0.27, 0.19));
      c.setSource(LinearGradient(-s * 0.05, 0, s * 0.1, 0)
        ..stopRgba(0, ta.r, ta.g, ta.b, 1)
        ..stopRgba(1, tb.r, tb.g, tb.b, 1));
      c.fillPreserve();
      c.setRgba(0.12, 0.08, 0.06, 0.9);
      c.setLineWidth(1.8);
      c.stroke();
      for (var i = 1; i < 34; i++) {
        final q = i / 34, y = -s * q, w = tw(q) * 0.96, x = tx(q);
        for (final (lw, dy, k, al) in const [(2.4, 0.0, C3(0.24, 0.17, 0.12), 0.55), (1.2, 2.2, C3(0.9, 0.78, 0.6), 0.3)]) {
          rgb(c, inAir(k), al);
          c.setLineWidth(lw);
          c.moveTo(x - w, y + dy);
          c.curveTo(x - w * 0.4, y + s * 0.012 + dy, x + w * 0.4, y + s * 0.012 + dy, x + w, y + dy);
          c.stroke();
        }
      }
      for (var i = 0; i < 11; i++) {
        final a = -math.pi * (-0.12 + 1.24 * i / 10), l = s * 0.5, sway = 0.05 * math.sin(t * 1.4 + i);
        final ex = s * 0.1 + math.cos(a + sway) * l, ey = -s + math.sin(a + sway) * l * 0.62 + s * 0.2;
        final mx = s * 0.1 + math.cos(a) * l * 0.55, my = -s + math.sin(a) * l * 0.75 - s * 0.05;
        c.newPath();
        c.moveTo(s * 0.1, -s);
        c.curveTo(mx, my - s * 0.05, mx, my - s * 0.05, ex, ey);
        c.curveTo(mx, my + s * 0.08, mx, my + s * 0.08, s * 0.1, -s);
        c.closePath();
        fill(i.isEven ? const C3(0.3, 0.52, 0.2) : const C3(0.22, 0.42, 0.16), lw: 1);
      }
      for (final (x, y) in const [(0.04, -0.95), (0.13, -0.93), (0.18, -0.97)]) {
        ell(c, x * s, y * s, s * 0.042, s * 0.048);
        fill(const C3(0.45, 0.55, 0.2));
      }
      c.restore();
    case 'well' || 'well mouth' || 'well front':
      // round, of stone; people stand between its mouth and its front
      final w = s * 0.5, h = s * 0.42, ry = s * 0.115;
      if (what != 'well front') {
        ell(c, 0, -h, w, ry);
        fillStroke(c, inAir(const C3(0.72, 0.7, 0.68)), lw: 1.6);
        ell(c, 0, -h + 2, w * 0.82, ry * 0.76);
        c.setRgba(0.015, 0.02, 0.05, 1);
        c.fill();
      }
      if (what != 'well mouth') {
        ui.Path arc(double y0, double y1) => ui.Path()
          ..moveTo(-w, y0)
          ..arcToPoint(ui.Offset(w, y0), radius: ui.Radius.elliptical(w, ry), clockwise: false)
          ..lineTo(w, y1)
          ..arcToPoint(ui.Offset(-w, y1), radius: ui.Radius.elliptical(w, ry))
          ..close();
        c.cv.save();
        c.cv.transform(c.ctm.m4());
        c.cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(s * 0.04, ry * 0.6), width: s * 1.2, height: ry * 2.2), ui.Paint()
          ..color = const ui.Color(0x59100810)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 6));
        c.cv.save();
        c.cv.clipPath(arc(-h, 0));
        final dark = inAir(const C3(0.27, 0.25, 0.26));
        c.cv.drawRect(ui.Rect.fromLTRB(-w, -h - ry, w, ry * 1.2), ui.Paint()..color = col(dark.r, dark.g, dark.b));
        for (var row = 0; row < 6; row++) {
          for (var i = -1; i < 10; i++) {
            final a0 = ((i + (row.isOdd ? 0.5 : 0)) / 9).clamp(0.0, 1.0), a1 = ((i + 1 + (row.isOdd ? 0.5 : 0)) / 9 - 0.012).clamp(0.0, 1.0);
            if (a1 <= a0) continue;
            final x0 = -w * math.cos(a0 * math.pi), x1 = -w * math.cos(a1 * math.pi), y = -h + row * h * 0.2 + ry * math.sin((a0 + a1) / 2 * math.pi) - 2, lit = (1.06 - 0.62 * (a0 + a1) / 2) * (0.84 + 0.24 * (((i + 5) * (row + 3) * 37) % 10) / 10);
            final k = inAir(const C3(0.66, 0.63, 0.6) * lit);
            c.cv.drawRRect(ui.RRect.fromRectAndRadius(ui.Rect.fromLTRB(x0 + 1, y, x1 - 1, y + h * 0.18), const ui.Radius.circular(3)), ui.Paint()..color = col(math.min(1, k.r), math.min(1, k.g), math.min(1, k.b)));
          }
        }
        c.cv.restore();
        final rim = inAir(const C3(0.76, 0.74, 0.71));
        final edge = ui.Path()..addArc(ui.Rect.fromCenter(center: ui.Offset(0, -h), width: w * 1.86, height: ry * 1.8), 0, math.pi);
        c.cv.drawPath(edge, ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = s * 0.05
          ..color = const ui.Color(0xFF18121A));
        c.cv.drawPath(edge, ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = s * 0.038
          ..color = col(rim.r, rim.g, rim.b));
        c.cv.restore();
      }
    case 'wall':
      for (var r = 0; r < 3; r++) {
        for (var i = -3; i < 4; i++) {
          c.rectangle((i - (r.isOdd ? 0.5 : 0.0)) * s * 0.3 - s * 0.15, -s * (0.26 * (r + 1)), s * 0.29, s * 0.25);
          final v = 0.86 + 0.22 * (((i + 5) * (r + 3) * 37) % 10) / 10;
          fill(const C3(0.6, 0.56, 0.52) * v, lw: 1.5);
        }
      }
      c.rectangle(-s * 1.12, -s * 0.87, s * 2.24, s * 0.1);
      fill(const C3(0.7, 0.66, 0.6));
    case 'bush' || 'tree trunk':
      // leaf by leaf, dark inside and lit on top
      ell(c, 0, -s * 0.44, s * 0.8, s * 0.46);
      fill(const C3(0.1, 0.2, 0.06), lw: 0);
      for (var i = 0; i < 420; i++) {
        final q = i / 420, a = i * 2.39996, h = math.sin(i * 127.1) * 43758.5, r = math.sqrt(h - h.floorToDouble());
        final up = math.sin(a) * r, x = math.cos(a) * r * s * (0.98 + 0.1 * math.sin(a * 5)), y = -s * 0.5 + up * s * (up > 0 ? 0.5 : 0.56 + 0.07 * math.sin(a * 7));
        final l = (0.42 + 0.75 * q) * (1.05 - 0.45 * (y / s + 1)), k = inAir(C3(0.3 + 0.1 * ((i * 7) % 5) / 5, 0.52, 0.17) * l);
        c.save();
        c.translate(x, y + 1.2 * math.sin(t * 1.6 + i));
        c.rotate(a);
        c.setRgba(k.r, k.g, k.b, 1);
        ell(c, 0, 0, s * 0.075, s * 0.034);
        c.fill();
        c.restore();
      }
    case 'hole':
      // a rim of loose earth, and the dark inside
      ell(c, 0, 0, s * 0.92, s * 0.2);
      fill(const C3(0.5, 0.33, 0.19), lw: 0);
      for (var i = 0; i < 40; i++) {
        final a = i * 2.4, k = 0.8 + 0.35 * ((i * 7) % 10) / 10;
        ell(c, math.cos(a) * s * 0.82, math.sin(a) * s * 0.17, s * 0.09, s * 0.04);
        fill(const C3(0.52, 0.34, 0.2) * k, lw: 0);
      }
      c.setSource(RadialGradient(0, s * 0.04, s * 0.05, 0, 0, s * 0.7)
        ..stopRgba(0, 0.04, 0.02, 0.01, 1)
        ..stopRgba(1, 0.2, 0.12, 0.07, 1));
      ell(c, 0, 0, s * 0.7, s * 0.13);
      c.fill();
    case 'box':
      c.rectangle(-s * 0.55, -s * 0.6, s * 1.1, s * 0.6);
      fill(const C3(0.55, 0.33, 0.17));
      c.rectangle(-s * 0.55, -s * 0.42, s * 1.1, s * 0.07);
      fill(const C3(0.85, 0.66, 0.28));
      if (open > 0.05) {
        glow(c, 0, -s * 0.7, s * 1.3 * open, const C3(1, 0.86, 0.45), 0.8 * open);
        poly([(-0.55, -0.6), (0.55, -0.6), (0.62, -0.6 - 0.5 * open), (-0.62, -0.6 - 0.5 * open)]);
      } else {
        poly(const [(-0.6, -0.6), (0.6, -0.6), (0.52, -0.8), (-0.52, -0.8)]);
      }
      fill(const C3(0.62, 0.39, 0.2));
    case 'umbrella':
      line(0, s * 0.5, 0, -s * 0.5, s * 0.04, const C3(0.35, 0.3, 0.28));
      c.newPath();
      c.moveTo(-s * 0.7, -s * 0.35);
      c.curveTo(-s * 0.55, -s * 1.0, s * 0.55, -s * 1.0, s * 0.7, -s * 0.35);
      for (var i = 0; i < 4; i++) {
        final x0 = s * (0.7 - i * 0.35);
        c.curveTo(x0 - s * 0.08, -s * 0.44, x0 - s * 0.27, -s * 0.44, x0 - s * 0.35, -s * 0.35);
      }
      c.closePath();
      fill(const C3(0.22, 0.24, 0.32));
    case 'lamp':
      c.newPath();
      c.moveTo(-s * 0.4, -s * 0.18);
      c.curveTo(-s * 0.3, s * 0.12, s * 0.3, s * 0.12, s * 0.4, -s * 0.18);
      c.closePath();
      fill(const C3(0.62, 0.34, 0.2));
      if (open > 0.02) {
        final h = s * 0.6 * open * (1 + 0.08 * math.sin(t * 15));
        glow(c, s * 0.2, -s * 0.4, s * 2.8 * open, const C3(1, 0.72, 0.3), 0.42);
        c.newPath();
        c.moveTo(s * 0.08, -s * 0.2);
        c.curveTo(s * 0.06, -s * 0.2 - h * 0.5, s * 0.2, -s * 0.2 - h * 0.7, s * 0.2, -s * 0.2 - h);
        c.curveTo(s * 0.24, -s * 0.2 - h * 0.6, s * 0.36, -s * 0.2 - h * 0.4, s * 0.32, -s * 0.2);
        c.closePath();
        c.setRgba(1, 0.75, 0.25, 1);
        c.fill();
      }
    case 'seed':
      glow(c, 0, 0, s * 2.4, const C3(1, 0.82, 0.35), 0.8);
      c.setSource(RadialGradient(-s * 0.1, -s * 0.15, s * 0.03, 0, 0, s * 0.5)
        ..stopRgba(0, 1, 0.98, 0.7, 1)
        ..stopRgba(1, 0.9, 0.58, 0.1, 1));
      ell(c, 0, 0, s * 0.34, s * 0.46);
      c.fill();
    default:
      handedThing(c, what, 0, 0, s, 0);
  }
}
