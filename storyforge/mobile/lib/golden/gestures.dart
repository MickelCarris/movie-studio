// Actions the app learns: anything new a script asks a character to do
// (waves, claps, points at the sky, covers her mouth, shrugs...) is written by
// Gemini as a few key poses in JSON; the app moves the character between them.
// Karthik previews it on Malli, approves it, and it is kept for good.
//
// The format:
// {"name": "waves", "length": 2.4, "loop": true,
//  "keys": [
//    {"t": 0,   "right": 10, "left": 10, "expr": "smile"},
//    {"t": 0.4, "right": 160, "left": 10, "mouth": 0.4},
//    {"t": 0.8, "right": 130},
//    {"t": 1.2, "right": 160}
//  ]}
// right / left: arm angle in degrees (0 = hanging down, 90 = straight out to the
// side, 180 = straight up), or "right_hand" / "left_hand": head | brow | mouth |
// ear | cheek | chin | chest | belly | hip | front | clasp | lap | floor (the hand
// goes there, elbow bent); right_x, right_y, left_x, left_y move it from there.
// lean: degrees, bends at the hips. crouch: the knees give. shift: a step to the
// side. right_foot / left_foot: lifted. tilt: the head to the side.
// jump: 0..0.35 of the height, turn: -1..1 (face left/right), look_up: -1..1,
// mouth: 0..1, expr: smile | angry | blank | confused | dazed | smug | surprised | worried.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'art.dart';
import 'cx.dart';
import 'scenes.dart' show blinkAt;
import 'scenes4.dart' show bentArm;

class GestureError implements Exception {
  final String message;
  GestureError(this.message);
  @override
  String toString() => message;
}

const gestureExprs = {'smile', 'angry', 'blank', 'confused', 'dazed', 'smug', 'surprised', 'worried', 'laugh'};
const handSpots = {'head', 'brow', 'mouth', 'ear', 'cheek', 'chin', 'chest', 'belly', 'hip', 'front', 'clasp', 'lap', 'floor'};
const _nums = {'right': (0.0, 180.0), 'left': (0.0, 180.0), 'lean': (-55.0, 55.0), 'jump': (0.0, 0.35),
  'right_x': (-35.0, 35.0), 'right_y': (-35.0, 35.0), 'left_x': (-35.0, 35.0), 'left_y': (-35.0, 35.0),
  'crouch': (0.0, 1.5), 'shift': (-60.0, 60.0), 'right_foot': (0.0, 16.0), 'left_foot': (0.0, 16.0), 'tilt': (-20.0, 20.0), 'eyes': (0.0, 1.0),
  'turn': (-1.0, 1.0), 'look_up': (-1.0, 1.0), 'mouth': (0.0, 1.0)};

class GestureKey {
  final double t;
  final Map<String, double> nums; // only the values this key sets
  final String? expr, rightHand, leftHand;
  final bool hasRightHand, hasLeftHand; // the key says where the hand goes (or frees it with "none")
  GestureKey(this.t, this.nums, {this.expr, this.rightHand, this.leftHand, this.hasRightHand = false, this.hasLeftHand = false});
}

/// One moment of a gesture.
class Pose {
  double right = 8, left = 8, lean = 0, jump = 0, turn = 0, lookUp = 0, mouth = 0;
  String expr = 'smile';
  String? rightHand, leftHand;

  /// The hand already on its way to its next place ([toRight] 0..1; next null = hanging free).
  String? nextRight, nextLeft;
  double toRight = 0, toLeft = 0;

  /// How far the hands are from their spot (hundredths of the height).
  double rightX = 0, rightY = 0, leftX = 0, leftY = 0;
  double crouch = 0, shift = 0, rightFoot = 0, leftFoot = 0, tilt = 0, eyes = 0;
}

class GestureDef {
  final String name;
  final double length;
  final bool loop;
  final List<GestureKey> keys;
  GestureDef(this.name, this.length, this.loop, this.keys);

  factory GestureDef.fromJson(Object? j) {
    if (j is! Map) throw GestureError('The action is not a JSON object.');
    final name = (j['name'] ?? '').toString().trim().toLowerCase();
    if (name.isEmpty || name.length > 40) throw GestureError('The action needs a short name.');
    final length = _n(j['length'] ?? 2.5, 'length');
    if (length < 0.3 || length > 6) throw GestureError('length must be 0.3 to 6 seconds.');
    final raw = j['keys'];
    if (raw is! List || raw.length < 2 || raw.length > 24) throw GestureError('An action needs 2 to 24 key poses.');
    final keys = <GestureKey>[];
    var last = -1.0;
    for (var i = 0; i < raw.length; i++) {
      final k = raw[i];
      if (k is! Map) throw GestureError('Key ${i + 1} is not an object.');
      final t = _n(k['t'] ?? 0, 'key ${i + 1} t');
      if (t < 0 || t > length + 0.01 || t < last) throw GestureError('Key ${i + 1}: t must go up from 0 to the length.');
      last = t;
      final nums = <String, double>{};
      for (final e in _nums.entries) {
        if (k[e.key] == null) continue;
        final v = _n(k[e.key], 'key ${i + 1} ${e.key}');
        nums[e.key] = v.clamp(e.value.$1, e.value.$2).toDouble();
      }
      final expr = k['expr']?.toString();
      if (expr != null && !gestureExprs.contains(expr)) throw GestureError('Key ${i + 1}: unknown expr "$expr".');
      String? spot(String key) {
        final v = k[key]?.toString();
        if (v == null || v == 'none' || v.isEmpty) return null;
        if (!handSpots.contains(v)) throw GestureError('Key ${i + 1}: $key "$v" must be one of ${handSpots.join(', ')}.');
        return v;
      }

      keys.add(GestureKey(t, nums,
          expr: expr,
          rightHand: spot('right_hand'),
          leftHand: spot('left_hand'),
          hasRightHand: k.containsKey('right_hand'),
          hasLeftHand: k.containsKey('left_hand')));
    }
    return GestureDef(name, length, j['loop'] == true, keys);
  }

  Map<String, Object?> toJson() => {
        'name': name,
        'length': length,
        'loop': loop,
        'keys': [
          for (final k in keys)
            {
              't': k.t,
              ...k.nums,
              if (k.expr != null) 'expr': k.expr,
              if (k.hasRightHand) 'right_hand': k.rightHand ?? 'none',
              if (k.hasLeftHand) 'left_hand': k.leftHand ?? 'none',
            }
        ],
      };

  /// The pose at time [t] (seconds): numbers glide between keys, faces and
  /// hand spots change at their key.
  late final bool _turns = keys.any((k) => k.nums.containsKey('turn'));
  late final double _hop = keys.fold(0.0, (a, k) => math.max(a, k.nums['jump'] ?? 0));

  Pose at(double t) {
    var tt = t;
    if (loop && length > 0) {
      tt = t % length;
    } else {
      tt = t.clamp(0, length).toDouble();
    }
    final p = Pose();
    // the value of each number at every key (carried forward from earlier keys)
    final values = <String, List<(double, double)>>{};
    final cur = <String, double>{'right': 8, 'left': 8, 'lean': 0, 'jump': 0, 'turn': 0, 'look_up': 0, 'mouth': 0};
    for (final n in _nums.keys) {
      cur[n] ??= 0;
    }
    for (final k in keys) {
      cur.addAll(k.nums);
      for (final e in cur.entries) {
        (values[e.key] ??= []).add((k.t, e.value));
      }
      if (k.t <= tt) {
        if (k.expr != null) p.expr = k.expr!;
        if (k.hasRightHand) p.rightHand = k.rightHand;
        if (k.hasLeftHand) p.leftHand = k.leftHand;
      }
    }
    // a hand leaves a little before the key that says where it goes, and is there in time
    for (var i = 1; i < keys.length; i++) {
      if (keys[i].t <= tt) continue;
      final k = keys[i], gap = k.t - keys[i - 1].t, go = math.min(0.42, gap);
      final q = go <= 0 ? 1.0 : ease(((tt - (k.t - go)) / go).clamp(0.0, 1.0));
      if (k.hasRightHand && k.rightHand != p.rightHand) {
        p.nextRight = k.rightHand;
        p.toRight = q;
      }
      if (k.hasLeftHand && k.leftHand != p.leftHand) {
        p.nextLeft = k.leftHand;
        p.toLeft = q;
      }
      break;
    }
    double value(String key) {
      final v = values[key]!;
      if (tt <= v.first.$1) return v.first.$2;
      for (var i = 1; i < v.length; i++) {
        if (tt <= v[i].$1) {
          final span = v[i].$1 - v[i - 1].$1;
          final f = span <= 0 ? 1.0 : ease((tt - v[i - 1].$1) / span);
          return v[i - 1].$2 + (v[i].$2 - v[i - 1].$2) * f;
        }
      }
      return v.last.$2;
    }

    p
      ..right = value('right')
      ..left = value('left')
      ..lean = value('lean')
      ..jump = value('jump')
      ..turn = value('turn')
      ..lookUp = value('look_up')
      ..mouth = value('mouth')
      ..rightX = value('right_x')
      ..rightY = value('right_y')
      ..leftX = value('left_x')
      ..leftY = value('left_y')
      ..crouch = value('crouch')
      ..shift = value('shift')
      ..rightFoot = value('right_foot')
      ..leftFoot = value('left_foot')
      ..tilt = value('tilt')
      ..eyes = value('eyes');
    return p;
  }
}

double _n(Object? v, String what) {
  final d = v is num ? v.toDouble() : double.tryParse('$v');
  if (d == null || !d.isFinite) throw GestureError('$what is not a number.');
  return d;
}

/// Actions available while a film is drawn (loaded from the library first).
final Map<String, GestureDef> gestureBook = {};

/// Draws [lk] doing [g] at time [t], feet at ([x], [gy]), [h] pixels tall.
/// [talk]: mouth movement from the voice (added to the gesture's own mouth).
/// [dirn]: -1 = the action goes to the left. [after]: what he did just before
/// (else he starts from standing). [turn]: where he faces when the action does
/// not say. [empty]: false when the scene puts a thing in the hand itself.
/// Afterwards handPos holds the hands; the acting one is [dirn].
void paintGesture(Cx c, CharLook lk, GestureDef g, double x, double gy, double h, double t,
    {double talk = 0, int seed = 1, double dirn = 1, GestureDef? after, double turn = 0, bool empty = true, bool alone = false, double? face, double? time}) {
  final u = h / 100, rad = math.pi / 180, d = dirn < 0 ? -1 : 1;
  // no two people move in step, and nobody repeats a movement like a clock
  final tt = seed > 1 && g.loop ? t * (0.93 + 0.05 * (seed % 4)) + 0.05 * math.sin(t * 1.7 + seed) : t;
  final p = g.at(tt), was = after?.at(after.length) ?? Pose();
  final on = ease((t / 0.38).clamp(0.0, 1.0)); // from the pose before into this one
  double mix(double a, double b) => a + (b - a) * on;
  // when the action is over he stays alive: weight from foot to foot, the arms loose
  final rest = g.loop ? 0.0 : ease(((t - g.length) / 0.8).clamp(0.0, 1.0));
  final sway = math.sin(t * 1.25 + seed * 1.9);
  final hop = g._hop >= 0.03;
  final jump = hop ? mix(was.jump, p.jump) : 0.0;
  // knees bend before a jump and catch the landing
  final spring = hop ? math.max(0.0, math.max(g.at(tt + 0.13).jump, g.at(math.max(0, tt - 0.13)).jump) - p.jump) * (p.jump < 0.03 ? 7 : 0) : 0.0;
  final lean = mix(was.lean, p.lean) * d + 0.7 * sway * rest;
  final crouch = mix(was.crouch, p.crouch) + math.min(0.6, spring) + math.max(0.0, lean.abs() - 16) / 45 + (hop ? 0 : (g._hop - p.jump) * 9);
  face ??= mix((after != null && after._turns ? was.turn : turn) * d, (g._turns ? p.turn : turn) * d);
  final up = mix(was.lookUp, p.lookUp);
  final shift = mix(was.shift, p.shift) * d;
  // stepping aside: one foot after the other
  final moving = ((g.at(tt + 0.06).shift - g.at(math.max(0, tt - 0.06)).shift).abs() / 2.5).clamp(0.0, 1.0);
  final step = math.sin(math.pi * p.shift / 13);
  double foot(int side) => mix(side == d ? was.rightFoot : was.leftFoot, side == d ? p.rightFoot : p.leftFoot) + moving * 4.5 * math.max(0.0, step * side);
  final bx = x + shift * u, by = gy - jump * h;
  // each hand: its angle, and the spot it is at or going to
  final hands = {
    d: (ang: mix(was.right, p.right) + 2 * sway * rest, from: p.rightHand, to: p.nextRight, q: p.toRight, wasSpot: was.rightHand, dx: mix(was.rightX, p.rightX), dy: mix(was.rightY, p.rightY)),
    -d: (ang: mix(was.left, p.left) - 2 * sway * rest, from: p.leftHand, to: p.nextLeft, q: p.toLeft, wasSpot: was.leftHand, dx: mix(was.leftX, p.leftX), dy: mix(was.leftY, p.leftY)),
  };
  // hands on a spot, on their way, or above the head are drawn after the head
  bool own(int s) {
    final a = hands[s]!;
    if (s == d && g.name.startsWith('point')) return true;
    return a.from != null || a.to != null && a.q > 0 || on < 1 && a.wasSpot != null || a.ang > 115;
  }

  // the door is there first: he stands before it
  if (alone && (g.name == 'opens door' || g.name == 'knocks')) {
    _door(c, x + d * 47 * u, gy - 3 * u, u, d, g.name == 'knocks' ? 0 : ease(((t - 0.8) / 1.2).clamp(0.0, 1.0)));
  }
  // people have a back that bends; a four-legged body tilts as one
  final biped = lk.creature == null;
  c.save();
  if (!biped) {
    c.translate(bx, by);
    c.rotate(lean.clamp(-25.0, 25.0) * rad);
    c.translate(-bx, -by);
  }
  posed(
      bend: biped ? lean * rad : 0,
      crouch: crouch,
      tilt: mix(was.tilt, p.tilt) * d * rad,
      pitch: -up * 0.8,
      feet: {1: foot(1), -1: foot(-1)},
      () => person(c, lk.body, bx, by, h,
              charLook: lk,
              t: (time ?? t) + seed * 0.7,
              mouth: math.max(talk, p.mouth * (0.35 + 0.65 * on)),
              blink: math.max(blinkAt(time ?? t, seed), mix(was.eyes, p.eyes)),
              expr: on < 0.5 && after != null ? was.expr : p.expr,
              turn: face!,
              stick: false,
              look: (face * 0.45, -up * 0.75),
              arm: {
                for (final s in const [1, -1]) s: own(s) ? double.nan : hands[s]!.ang * rad,
              }));
  final bend = biped ? lean * rad : 0.0, low = crouch.clamp(0.0, 1.5) * 11;
  (double, double) body(double dx, double dy) {
    final (px, py) = bentPoint(dx, dy, bend);
    return (bx + px * u, by + (py + low) * u);
  }

  (double, double) at(int s, String? spot) {
    final a = hands[s]!;
    final (sx, sy) = shoulderPos[s] ?? body(s * 11, -60);
    if (spot == null) {
      final r = a.ang * rad + 0.03 * math.sin((t + seed * 0.7) * 1.3 + s), reach = (g.name.startsWith('point') && s == d ? 22.6 : 21.2 * (1 - 0.07 * math.sin(r).abs())) * u;
      // the arm hangs from a bent back, it does not turn with it
      return (sx + s * math.sin(r) * reach, sy + math.cos(r) * reach + u);
    }
    final (hx, hy) = headPos;
    final (mx, my) = mouthPos;
    final (px, py) = switch (spot) {
      'head' => (hx + s * 7 * u, hy - 11 * u),
      'brow' => (hx + s * 6 * u, hy - 5 * u),
      'mouth' => (mx + s * 1.6 * u, my + 1 * u),
      'chin' => (mx + s * 1.4 * u, my + 5.5 * u),
      'cheek' => (hx + s * 9 * u, hy + 5.5 * u),
      'ear' => (hx + s * 14 * u, hy - 1 * u),
      'chest' => body(s * 1.5, -50),
      'belly' => body(s * 4, -43),
      'clasp' => body(s * 1.3, -47),
      'front' => body(s * 9, -46),
      'lap' => body(s * 8, -33),
      'floor' => (bx + (d * 15 + s * 3) * u, gy - 6 * u),
      _ => body(s * 11.5, -42), // hip
    };
    return (px + d * a.dx * u, py - a.dy * u);
  }

  final spots = <int, (double, double)>{};
  for (final s in const [1, -1]) {
    final a = hands[s]!;
    var (px, py) = at(s, a.from);
    if (a.to != a.from && a.q > 0) {
      final (qx, qy) = at(s, a.to);
      final arc = math.sin(a.q * math.pi) * 3 * u; // hands travel in a curve, not on a ruler
      px += (qx - px) * a.q + s * arc;
      py += (qy - py) * a.q;
    }
    if (on < 1) {
      final (qx, qy) = at(s, a.wasSpot);
      px = qx + (px - qx) * on;
      py = qy + (py - qy) * on;
    }
    // no arm is longer than an arm
    final (sx, sy) = shoulderPos[s] ?? body(s * 11, -60);
    final dx = px - sx, dy = py - sy, far = math.sqrt(dx * dx + dy * dy), most = 23.6 * u;
    spots[s] = far > most ? (sx + dx * most / far, sy + dy * most / far) : (px, py);
  }
  if (empty) _tool(c, g.name, t, spots[d]!, spots[-d]!, d, bx, gy, u);
  for (final s in [-d, d]) {
    if (own(s)) {
      final busy = const {'sweeps', 'digs', 'pulls'}.contains(g.name) || s == d && (!empty || const {'stirs', 'cooks', 'drinks', 'writes', 'knocks'}.contains(g.name));
      bentArm(c, lk, s, spots[s]!, spots[s]!, u,
          grip: (busy ? 0.85 : s == d && g.name.startsWith('point') ? -1 : 0) * on,
          // palms together, fingers up
          aim: hands[s]!.from == 'clasp' && hands[s]!.to == null ? switch (g.name) { 'prays' || 'bows' => math.pi - s * 0.08, 'claps' => math.pi - s * 0.45, _ => null } : null);
      handPos[s] = spots[s]!;
    }
  }
  if (empty) _toolFront(c, g.name, t, spots[d]!, spots[-d]!, d, u);
  c.restore();
}

/// A wooden door in its frame, [open] 0..1, the hinges on the far side.
void _door(Cx c, double x, double gy, double u, int d, double open) {
  void box(double l, double t, double r, double b, C3 k) {
    c.rectangle(l, t, r - l, b - t);
    fillStroke(c, inAir(k), lw: 0.6 * u);
  }

  final w = 21 * u, top = gy - 112 * u;
  // the door stands in the wall of a house, not alone in a field
  final near = x - d * (w + 13 * u), far = x + d * 420 * u, l = math.min(near, far), r = math.max(near, far);
  c.setSource(LinearGradient(near, 0, near + d * 150 * u, 0)
    ..stopRgb(0, inAir(const C3(0.95, 0.88, 0.74)).r, inAir(const C3(0.95, 0.88, 0.74)).g, inAir(const C3(0.95, 0.88, 0.74)).b)
    ..stopRgb(1, inAir(const C3(0.82, 0.72, 0.56)).r, inAir(const C3(0.82, 0.72, 0.56)).g, inAir(const C3(0.82, 0.72, 0.56)).b));
  c.rectangle(l, gy - 420 * u, r - l, 420 * u);
  c.fill();
  // the shaded edge, and the red and white stripes at its foot
  rgb(c, inAir(const C3(0.6, 0.48, 0.34)), 0.8);
  c.rectangle(near - (d > 0 ? 0 : 1.6 * u), gy - 420 * u, 1.6 * u, 420 * u);
  c.fill();
  for (var i = 0; i < 42; i++) {
    rgb(c, inAir(i.isEven ? const C3(0.72, 0.2, 0.14) : const C3(0.94, 0.9, 0.84)));
    c.rectangle(near + d * i * 10 * u - (d > 0 ? 0 : 10 * u), gy - 11 * u, 10 * u, 11 * u);
    c.fill();
  }
  box(x - w - 5 * u, top - 6 * u, x + w + 5 * u, gy, const C3(0.5, 0.29, 0.15));
  c.setSource(LinearGradient(x, top, x, gy)
    ..stopRgb(0, 0.1, 0.06, 0.05)
    ..stopRgb(1, 0.42, 0.27, 0.13));
  c.rectangle(x - w, top, 2 * w, gy - top);
  c.fill();
  c.save();
  c.translate(x + d * w, 0);
  c.scale(1 - 0.78 * open, 1);
  c.translate(-x - d * w, 0);
  box(x - w, top, x + w, gy, const C3(0.62, 0.37, 0.2));
  for (final (a, b) in const [(0.06, 0.32), (0.38, 0.64), (0.7, 0.94)]) {
    for (final s in const [-1.0, 0.0]) {
      box(x + s * w + 2.5 * u, top + (gy - top) * a, x + (s + 1) * w - 2.5 * u, top + (gy - top) * b, const C3(0.55, 0.32, 0.17));
    }
  }
  ell(c, x - d * (w - 3.4 * u), gy - 51 * u, 1.6 * u, 1.6 * u);
  fillStroke(c, inAir(const C3(0.86, 0.68, 0.28)), lw: 0.4 * u);
  c.restore();
}

/// What is needed for the work: nobody sweeps or stirs with bare hands.
void _tool(Cx c, String name, double t, (double, double) a, (double, double) b, int d, double x, double gy, double u) {
  void rod((double, double) p, (double, double) q, double w, C3 k) {
    for (final (m, col) in [(1.45, ink), (1.0, inAir(k))]) {
      rgb(c, col);
      c.setLineWidth(w * m * u);
      c.setLineCap(ui.StrokeCap.round);
      c.moveTo(p.$1, p.$2);
      c.lineTo(q.$1, q.$2);
      c.stroke();
    }
  }

  // from the upper hand through the lower one, down to the ground
  (double, double) through((double, double) p, (double, double) q, double y) {
    final dy = q.$2 - p.$2;
    if (dy < 4 * u) return (q.$1 + d * 6 * u, y);
    final m = ((q.$1 - p.$1) / dy).clamp(-0.75, 0.75);
    return (p.$1 + m * (y - p.$2), y);
  }

  final hi = a.$2 < b.$2 ? a : b, lo = a.$2 < b.$2 ? b : a;
  switch (name) {
    case 'sweeps':
      final e = through(hi, lo, gy - 13 * u);
      final (vx, vy) = (hi.$1 - e.$1, hi.$2 - e.$2);
      rod((hi.$1 + vx * 0.22, hi.$2 + vy * 0.22), e, 1.5, const C3(0.66, 0.47, 0.26));
      // coconut-leaf ribs, dragging behind the stroke
      for (var i = -8; i <= 8; i++) {
        final tone = 0.75 + 0.25 * math.sin(i * 5.1);
        rgb(c, inAir(C3(0.78 * tone, 0.62 * tone, 0.34 * tone)));
        c.setLineWidth(0.75 * u);
        c.moveTo(e.$1 + i * 0.13 * u, e.$2);
        c.curveTo(e.$1 + i * 0.4 * u, e.$2 + 5 * u, e.$1 + i * 0.75 * u - vx * 0.1, gy - 5 * u, e.$1 + i * 1.0 * u - vx * 0.2, gy - (i.abs() % 3) * 0.7 * u);
        c.stroke();
      }
      rod((e.$1 - 1.4 * u, e.$2 + 1.2 * u), (e.$1 + 1.4 * u, e.$2 + 1.2 * u), 1.3, const C3(0.6, 0.16, 0.12));
      for (var i = 0; i < 6; i++) {
        final q = (t * 0.9 + i / 6) % 1;
        c.setRgba(0.8, 0.68, 0.5, 0.3 * (1 - q));
        ell(c, e.$1 + (i - 2.5) * 5 * u + d * 8 * q * u, gy - (1 + 7 * q) * u, (1.5 + 4 * q) * u, (1 + 2.4 * q) * u);
        c.fill();
      }
    case 'digs':
      final e = through(hi, lo, math.min(gy - 1 * u, lo.$2 + 22 * u));
      rod(hi, e, 1.6, const C3(0.6, 0.42, 0.24));
      final an = math.atan2(e.$2 - hi.$2, e.$1 - hi.$1) - math.pi / 2;
      c.save();
      c.translate(e.$1, e.$2);
      c.rotate(an);
      c.moveTo(-4 * u, -7 * u);
      c.lineTo(4 * u, -7 * u);
      c.curveTo(4.2 * u, -1 * u, 2.6 * u, 2.5 * u, 0, 4 * u);
      c.curveTo(-2.6 * u, 2.5 * u, -4.2 * u, -1 * u, -4 * u, -7 * u);
      c.closePath();
      fillStroke(c, inAir(const C3(0.5, 0.52, 0.56)), lw: 0.6 * u);
      c.restore();
      ell(c, x + d * 27 * u, gy + 0.5 * u, 11 * u, 3.4 * u);
      fillStroke(c, inAir(const C3(0.42, 0.27, 0.15)), lw: 0.4 * u);
    case 'stirs' || 'cooks':
      // the pot on its stove in front, the ladle in the hand
      final px = x + d * 21 * u, py = gy - 31 * u;
      c.rectangle(px - 13 * u, gy - 17 * u, 26 * u, 17 * u);
      fillStroke(c, inAir(const C3(0.62, 0.36, 0.24)), lw: 0.6 * u);
      ell(c, px, gy - 5 * u, 6 * u, 5 * u);
      fillStroke(c, const C3(0.2, 0.08, 0.05), lw: 0.4 * u);
      for (var i = -2; i <= 2; i++) {
        final f = (4 + 2 * math.sin(t * 11 + i * 2)) * u;
        c.moveTo(px + (i * 2 - 1.2) * u, gy - 1.5 * u);
        c.curveTo(px + (i * 2 - 1.2) * u, gy - 3 * u, px + i * 2 * u, gy - 1.5 * u - f * 0.7, px + i * 2 * u, gy - 1.5 * u - f);
        c.curveTo(px + i * 2 * u, gy - 1.5 * u - f * 0.7, px + (i * 2 + 1.2) * u, gy - 3 * u, px + (i * 2 + 1.2) * u, gy - 1.5 * u);
        c.closePath();
        rgb(c, i.isEven ? const C3(1, 0.62, 0.15) : const C3(1, 0.85, 0.35));
        c.fill();
      }
      ell(c, px, py, 13.5 * u, 3.6 * u);
      fillStroke(c, inAir(const C3(0.3, 0.3, 0.33)), lw: 0.6 * u);
      ell(c, px, py + 0.3 * u, 11.6 * u, 2.6 * u);
      fillStroke(c, inAir(const C3(0.86, 0.5, 0.16)), lw: 0);
      rod((a.$1 - (px - a.$1) * 0.12, a.$2 - (py - a.$2) * 0.35), (a.$1 + (px - a.$1) * 0.75, py + 1 * u), 1.1, const C3(0.74, 0.76, 0.8));
      c.moveTo(px - 13.5 * u, py);
      c.curveTo(px - 14.5 * u, py + 9 * u, px - 9 * u, py + 14.5 * u, px, py + 14.5 * u);
      c.curveTo(px + 9 * u, py + 14.5 * u, px + 14.5 * u, py + 9 * u, px + 13.5 * u, py);
      c.curveTo(px + 11 * u, py + 4.6 * u, px - 11 * u, py + 4.6 * u, px - 13.5 * u, py);
      c.closePath();
      fillStroke(c, inAir(const C3(0.55, 0.55, 0.6)), lw: 0.6 * u);
      for (var i = 0; i < 4; i++) {
        final q = (t * 0.45 + i / 4) % 1;
        c.setRgba(1, 1, 1, 0.22 * math.sin(q * math.pi));
        ell(c, px + (i - 1.5) * 4 * u + 2 * u * math.sin(q * 5 + i), py - (4 + 24 * q) * u, (2 + 4 * q) * u, (3 + 5 * q) * u);
        c.fill();
      }
    case 'reads' || 'unfolds' || 'writes' || 'counts':
      if (name == 'counts') return;
      // a book lying open in both hands
      final mx = (a.$1 + b.$1) / 2, my = (a.$2 + b.$2) / 2 - 3 * u;
      for (final s in const [-1.0, 1.0]) {
        c.moveTo(mx, my + 3 * u);
        c.curveTo(mx + s * 4 * u, my + 0.6 * u, mx + s * 9 * u, my + 1 * u, mx + s * 12 * u, my + 2.4 * u);
        c.lineTo(mx + s * 11 * u, my - 8 * u);
        c.curveTo(mx + s * 8 * u, my - 9.4 * u, mx + s * 4 * u, my - 9.6 * u, mx, my - 7.4 * u);
        c.closePath();
        fillStroke(c, inAir(const C3(0.97, 0.94, 0.85)), lw: 0.6 * u);
        for (var l = 0; l < 4; l++) {
          c.setRgba(0.4, 0.34, 0.3, 0.6);
          c.setLineWidth(0.35 * u);
          c.moveTo(mx + s * 1.8 * u, my - (5.8 - l * 2) * u);
          c.lineTo(mx + s * 9.4 * u, my - (6.6 - l * 2) * u);
          c.stroke();
        }
      }
  }
}

/// Small things that lie in front of the fingers.
void _toolFront(Cx c, String name, double t, (double, double) a, (double, double) b, int d, double u) {
  switch (name) {
    case 'combs':
      c.save();
      c.translate(a.$1 - d * 1.5 * u, a.$2);
      c.rotate(d * 1.35);
      for (var i = 0; i < 9; i++) {
        c.rectangle((-4 + i) * 1.05 * u, 0, 0.45 * u, 2.8 * u);
        fillStroke(c, inAir(const C3(0.45, 0.26, 0.12)), lw: 0.15 * u);
      }
      c.rectangle(-5 * u, -1.4 * u, 10 * u, 1.6 * u);
      fillStroke(c, inAir(const C3(0.55, 0.32, 0.15)), lw: 0.3 * u);
      c.restore();
    case 'drinks':
      // a steel tumbler; it tips as he drinks
      final (mx, my) = mouthPos;
      final near = (1 - math.sqrt(math.pow(a.$1 - mx, 2) + math.pow(a.$2 - my, 2)) / (14 * u)).clamp(0.0, 1.0);
      c.save();
      c.translate(a.$1 - d * 0.6 * u, a.$2 - 1.5 * u);
      c.rotate(-d * 0.85 * near);
      c.moveTo(-3 * u, -4.6 * u);
      c.lineTo(3 * u, -4.6 * u);
      c.lineTo(2.3 * u, 3.6 * u);
      c.lineTo(-2.3 * u, 3.6 * u);
      c.closePath();
      fillStroke(c, inAir(const C3(0.76, 0.78, 0.82)), lw: 0.5 * u);
      ell(c, 0, -4.6 * u, 3.3 * u, 0.9 * u);
      fillStroke(c, inAir(const C3(0.45, 0.28, 0.16)), lw: 0.45 * u);
      c.setRgba(1, 1, 1, 0.7);
      c.setLineWidth(0.5 * u);
      c.moveTo(-1.6 * u, -3 * u);
      c.lineTo(-1.3 * u, 2.4 * u);
      c.stroke();
      c.restore();
    case 'writes':
      c.setLineCap(ui.StrokeCap.round);
      for (final (w, k) in [(1.5, ink), (1.0, const C3(0.85, 0.6, 0.15))]) {
        rgb(c, k);
        c.setLineWidth(w * u);
        c.moveTo(a.$1 - d * 2.6 * u, a.$2 + 1.6 * u);
        c.lineTo(a.$1 + d * 3.4 * u, a.$2 - 6 * u);
        c.stroke();
      }
  }
}

/// The prompt that asks Gemini for the action [name].
String gesturePrompt(String name) => '''You animate a 2D cartoon character (a person standing, facing us) with a few key poses, as JSON.
Action: "$name"
Values in each key pose (only give the ones that change):
- "t": time in seconds (the first key is 0; times go up; the last is at most "length").
- "right", "left": arm angle in degrees: 0 = hanging down, 90 = straight out to the side, 180 = straight up.
- "right_hand", "left_hand": put the hand on the body instead: head, brow, mouth, ear, cheek, chin, chest, belly, hip,
  front (held out before the body), clasp (hands together), lap or floor (elbow bends); "none" frees it again (then the angle is used).
- "right_x", "right_y", "left_x", "left_y": move that hand away from its spot, -35 to 35 (y up), for stirring, rubbing, knocking.
- "lean": the back bends at the hips, in degrees (-45 to 45, positive = the way he faces when "turn" is positive).
- "crouch": 0 to 1.5 (knees bend; use it to pick things up, to brace, before a jump). "tilt": head to the side, -20 to 20.
- "shift": steps sideways, -60 to 60. "right_foot", "left_foot": lifts that foot, 0 to 16. "eyes": 0 to 1 (1 = shut).
- "jump": 0 to 0.35 (part of the height). "turn": -1 to 1 (face left/right).
- "look_up": -1 to 1. "mouth": 0 to 1 (open). "expr": smile, angry, blank, confused, dazed, smug, surprised, worried or laugh.
Move like a real person: get ready first, then act, then settle; use the back and the knees, not only the arms;
arms rarely stay straight. Make it clear and lively, 3 to 12 key poses, 1.5 to 4 seconds. "loop": true for repeated actions (waving, clapping).
Answer with ONLY the JSON: {"name": "...", "length": 2.5, "loop": false, "keys": [ ... ]}''';
