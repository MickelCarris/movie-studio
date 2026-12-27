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

const gestureExprs = {'smile', 'angry', 'blank', 'confused', 'dazed', 'smug', 'surprised', 'worried'};
const handSpots = {'head', 'brow', 'mouth', 'ear', 'chest', 'hip'};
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
      arm: {
        // raised arms are drawn after the head (below), so the head does not hide them
        1: p.rightHand != null || p.right > 130 ? double.nan : p.right * rad,
        -1: p.leftHand != null || p.left > 130 ? double.nan : p.left * rad,
      });
  for (final (side, ang, spot) in [(1, p.right, p.rightHand), (-1, p.left, p.leftHand)]) {
    if (spot != null || ang <= 130) continue;
    final (sx, sy) = shoulderPos[side] ?? (x + side * 12 * u, gy - lift - 62 * u);
    final a = ang * rad;
    final hand = (sx + side * math.sin(a) * 21 * u, sy + math.cos(a) * 21 * u);
    final elbow = (sx + side * math.sin(a) * 10.5 * u + side * 1.5 * u, sy + math.cos(a) * 10.5 * u);
    bentArm(c, lk, side, elbow, hand, u);
  }
  // hands that go to a spot on the body: the arm bends at the elbow
  final headY = gy - lift - 77 * u;
  for (final (side, spot) in [(1, p.rightHand), (-1, p.leftHand)]) {
    if (spot == null) continue;
    final (sx, sy) = shoulderPos[side] ?? (x + side * 12 * u, gy - lift - 62 * u);
    final hand = switch (spot) {
      'head' => (x + side * 4 * u, headY - 12 * u),
      'brow' => (x + side * 6 * u, headY - 5 * u),
      'mouth' => (x + side * 2 * u, headY + 6 * u),
      'ear' => (x + side * 12 * u, headY),
      'chest' => (x + side * 2 * u, sy + 12 * u),
      _ => (sx + side * 3 * u, sy + 31 * u), // hip
    };
    final elbow = spot == 'hip'
        ? (sx + side * 16 * u, sy + 16 * u)
        : (sx + side * 12 * u, (sy + hand.$2) / 2 + 10 * u);
    bentArm(c, lk, side, elbow, hand, u);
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
