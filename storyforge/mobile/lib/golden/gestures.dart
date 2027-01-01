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
// ear | chest | hip (the hand goes there, elbow bent). lean: degrees (-25..25),
// jump: 0..0.35 of the height, turn: -1..1 (face left/right), look_up: -1..1,
// mouth: 0..1, expr: smile | angry | blank | confused | dazed | smug | surprised | worried.
import 'dart:math' as math;

import 'arms.dart';
import 'art.dart';
import 'cx.dart';
import 'scenes.dart' show blinkAt;

class GestureError implements Exception {
  final String message;
  GestureError(this.message);
  @override
  String toString() => message;
}

const gestureExprs = {'smile', 'angry', 'blank', 'confused', 'dazed', 'smug', 'surprised', 'worried'};
const handSpots = {'head', 'brow', 'mouth', 'ear', 'chest', 'hip', 'apart', 'eye'};
const _nums = {'right': (0.0, 180.0), 'left': (0.0, 180.0), 'lean': (-25.0, 25.0), 'jump': (0.0, 0.35),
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
    if (name.isEmpty || name.length > 200) throw GestureError('The action needs a short name.');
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

  double _clock(double t) => loop && length > 0 ? t % length : t.clamp(0, length).toDouble();

  /// Each key's hand: a spot on the body, or an angle.
  List<(double, String?, double)> _hands(int side) {
    var a = 8.0;
    String? s;
    return [
      for (final k in keys)
        () {
          a = k.nums[side == 1 ? 'right' : 'left'] ?? a;
          if (side == 1 ? k.hasRightHand : k.hasLeftHand) s = side == 1 ? k.rightHand : k.leftHand;
          return (k.t, s, a);
        }()
    ];
  }

  /// The spot a hand is at or on its way to.
  String? spotAt(double t, int side) {
    final k = _hands(side), tt = _clock(t);
    final i = k.lastIndexWhere((e) => e.$1 <= tt + 1e-6);
    final now = k[math.max(0, i)], next = i + 1 < k.length ? k[i + 1] : now;
    return next.$1 > now.$1 && (tt - now.$1) / (next.$1 - now.$1) > 0.6 ? next.$2 : now.$2;
  }

  /// Where the hand is, from the shoulder, in % of the height: outwards and down;
  /// then the bend of the wrist, and whether the hand is at the face or the hip.
  (double, double, double, bool) handAt(double t, int side) {
    final k = _hands(side), tt = _clock(t);
    (double, double) place((double, String?, double) e) => switch (e.$2) {
          'head' => (-1.5, -26.0),
          'brow' => (-4.5, -22.0),
          'mouth' => (-8.5, -10.1),
          'ear' => (1.5, -18.0),
          'chest' => name == 'prays' ? (-10.35, 9.5) : name == 'claps' ? (-10.3, 10.0) : (-9.8, 8.0),
          'apart' => (-5.0, 11.8), // before the chest, a little away from the other hand
          'eye' => (-6.0, -18.5),
          'hip' => (1.0, 20.5),
          _ => (e.$3 <= 35 ? math.sin(e.$3 * math.pi / 180) * 20.4 + 0.9 : math.sin(e.$3 * math.pi / 180) * 21.2, math.cos(e.$3 * math.pi / 180) * (e.$3 <= 35 ? 21.8 : 21.2)),
        };
    (double, double) at(double tm) {
      final i = math.max(0, k.lastIndexWhere((e) => e.$1 <= tm + 1e-6));
      final a = place(k[i]);
      if (i + 1 >= k.length) return a;
      final b = place(k[i + 1]), d = math.sqrt(math.pow(b.$1 - a.$1, 2) + math.pow(b.$2 - a.$2, 2));
      if (d < 0.3) return a;
      return swingHand((0, 0), a, b, lateStart(tm, k[i].$1, k[i + 1].$1, d), 1);
    }

    final p = at(tt), o = at(math.max(0, tt - 0.05)), l = math.max(1.0, math.sqrt(p.$1 * p.$1 + p.$2 * p.$2));
    final lag = -(p.$1 * (p.$2 - o.$2) - p.$2 * (p.$1 - o.$1)) / l * 0.13;
    final spot = spotAt(t, side);
    return (p.$1, p.$2, lag.clamp(-0.6, 0.6), spot != null);
  }

  /// The pose at time [t] (seconds): numbers glide between keys, faces and
  /// hand spots change at their key.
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
      ..mouth = value('mouth');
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
void paintGesture(Cx c, CharLook lk, GestureDef g, double x, double gy, double h, double t, {double talk = 0, int seed = 1}) {
  final p = g.at(t);
  final u = h / 100;
  final rad = math.pi / 180;
  final lift = p.jump * h;
  final front = const {'claps', 'prays'}.contains(g.name); // both hands before the chest
  final hands = {for (final side in const [1, -1]) side: g.handAt(t, side)};
  String pose(int side) => switch (g.spotAt(t, side)) {
        'hip' => 'fist',
        'mouth' || 'head' || 'brow' => 'flat',
        'eye' => 'flat',
        'apart' => front ? 'press' : 'flat',
        'chest' => front ? 'press' : 'rest',
        'ear' => 'open',
        _ => RegExp(r'^(?:holds|picks|takes|grabs|drinks|throws|pulls|digs|sweeps|reads|unfolds|lifts|shows)').hasMatch(g.name)
            ? 'hold'
            : g.name.startsWith('points') && side == 1
                ? 'point'
                : hands[side]!.$2 > 15
                    ? 'rest'
                    : 'open',
      };
  c.save();
  c.translate(x, gy - lift);
  c.rotate(p.lean * rad);
  c.translate(-x, -(gy - lift));
  person(c, lk.body, x, gy - lift, h,
      charLook: lk,
      t: t,
      mouth: math.max(talk, p.mouth),
      blink: blinkAt(t, seed),
      expr: p.expr,
      turn: p.turn,
      look: (p.turn * 0.4, -p.lookUp * 0.5),
      arm: const {1: double.nan, -1: double.nan},
      hands: {
        for (final side in const [1, -1])
          if (!front && hands[side]!.$2 > -8 && !hands[side]!.$4) side: (hands[side]!.$1, hands[side]!.$2, pose(side)),
      });
  // raised arms and hands at the face are drawn after the head, so it does not hide them
  if (lk.creature != null && lk.creature!.plan != 'biped') {
    c.restore();
    return;
  }
  for (final side in const [-1, 1]) {
    final (ox, oy, lag, face) = hands[side]!;
    if (!front && oy > -8 && !face) continue;
    final s = shoulderPos[side] ?? (x + side * 11.2 * u, gy - lift - 59 * u);
    handPos[side] = drawArm(c, lk, side, s, (s.$1 + side * ox * u, s.$2 + oy * u), u,
        pose: pose(side), palm: g.name == 'prays' && g.spotAt(t, side) == 'chest' ? math.pi + side * 0.06 : g.name == 'claps' ? math.pi - side * 0.32 : null, wrist: side * lag, air: true, stretch: 1.16, chub: lk.body == 'bala' ? 1.12 : 1, hint: g.spotAt(t, side) == 'hip' ? (s.$1 + side * 13 * u, s.$2 + 10 * u) : null);
  }
  c.restore();
}

/// The prompt that asks Gemini for the action [name].
String gesturePrompt(String name) => '''You animate a 2D cartoon character (a person standing, facing us) with a few key poses, as JSON.
Action: "$name"
Values in each key pose (only give the ones that change):
- "t": time in seconds (the first key is 0; times go up; the last is at most "length").
- "right", "left": arm angle in degrees: 0 = hanging down, 90 = straight out to the side, 180 = straight up.
- "right_hand", "left_hand": put the hand on the body instead: head, brow, mouth, ear, chest or hip (elbow bends);
  "none" frees it again (then the angle is used).
- "lean": body tilt in degrees (-25 to 25). "jump": 0 to 0.35 (part of the height). "turn": -1 to 1 (face left/right).
- "look_up": -1 to 1. "mouth": 0 to 1 (open). "expr": smile, angry, blank, confused, dazed, smug, surprised or worried.
Make it clear and lively, 3 to 12 key poses, 1.5 to 4 seconds. "loop": true for repeated actions (waving, clapping).
Answer with ONLY the JSON: {"name": "...", "length": 2.5, "loop": false, "keys": [ ... ]}''';
