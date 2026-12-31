// Human arms: an upper arm and a forearm that never change their length, an
// elbow that bends the way elbows do, a wrist that follows, and hands that rest,
// point, hold or lie open. Every arm in the app is drawn here.
import 'dart:math' as math;

import 'art.dart';
import 'cx.dart';
import 'hands.dart';
import 'motion.dart' show lastFigure;
import 'wardrobe.dart' as wear show bangles, limb, sleeve, lit;

/// Length of the upper arm and the forearm, in % of the body height.
const upperArm = 12.0, foreArm = 11.2;
const armReach = upperArm + foreArm;

/// What a hand does. rest: hanging, fingers a little bent; open: palm and spread
/// fingers; flat: fingers together; offer: palm up, held out; pinch: thumb and
/// finger together, as when explaining; point; hold: closed round something; fist.
const handPoses = {'rest', 'open', 'flat', 'press', 'offer', 'pinch', 'point', 'hold', 'fist'};

typedef Pt = (double, double);
double _len(double x, double y) => math.sqrt(x * x + y * y);

/// Where the elbow is, for a hand at [h]. [side] is the side of the picture this
/// shoulder is on (1 = right). [hint]: a point the elbow should be near.
/// Returns the elbow and the hand (nearer, when [h] is out of reach).
(Pt, Pt) bendArm(Pt s, Pt h, double u, int side, {Pt? hint, double stretch = 1.06}) {
  var dx = h.$1 - s.$1, dy = h.$2 - s.$2, d = _len(dx, dy);
  final full = armReach * u * stretch;
  if (d > full && d > 0) {
    dx *= full / d;
    dy *= full / d;
    d = full;
  }
  final hand = (s.$1 + dx, s.$2 + dy);
  if (d < 0.5) return ((s.$1 + side * 6 * u, s.$2 + upperArm * u * 0.8), hand);
  final k = math.max(1.0, d / (armReach * u)), a = upperArm * u * k, b = foreArm * u * k;
  final along = (a * a - b * b + d * d) / (2 * d), out = math.sqrt(math.max(0, a * a - along * along));
  final nx = -dy / d, ny = dx / d; // square to the line from shoulder to hand
  // elbows point down and away from the body; a hand held up high sends them out
  final high = ((-dy / (armReach * u)) - 0.2).clamp(0.0, 1.0);
  var px = side * (0.62 + 0.5 * high), py = 0.78 - 0.9 * high;
  if (hint != null) {
    final hx = hint.$1 - (s.$1 + hand.$1) / 2, hy = hint.$2 - (s.$2 + hand.$2) / 2, hl = _len(hx, hy);
    if (hl > 1.2 * u) {
      px = hx / hl;
      py = hy / hl;
    }
  }
  // between the two ways of bending the elbow comes towards us instead of jumping
  final way = ((nx * px + ny * py) * 3.2).clamp(-1.0, 1.0);
  // a folded arm keeps its elbow at the side: it points at us, not out like a wing
  final wing = hint != null ? 0.0 : (nx * way * side).clamp(0.0, 1.0) * ((1 - d / (armReach * u)) * 2.4).clamp(0.0, 1.0) * (1 - high);
  final o = out * way * (1 - 0.75 * wing), sink = out * 0.35 * wing;
  final ex = s.$1 + dx * along / d + nx * o, ey = s.$2 + dy * along / d + ny * o + sink;
  if (hint != null) return ((ex, ey), hand);
  // a hand held before the body or beside it, below the shoulder: the upper arm
  // hangs, a little towards the hand, and the forearm comes forward to us
  final low = _soft(dy / u / 5), folded = _soft((1 - d / (armReach * u)) / 0.32), w = low * folded;
  final hx = s.$1 + side * 1.2 * u + (dx * 0.13).clamp(-1.6 * u, 2.2 * u), hy = s.$2 + upperArm * u * 0.97;
  final qx = ex + (hx - ex) * w, qy = ey + (hy - ey) * w, l = _len(qx - hand.$1, qy - hand.$2), most = foreArm * 1.28 * u * k;
  // but no longer than the forearm is
  if (w <= 0 || l <= most) return ((qx, qy), hand);
  return ((hand.$1 + (qx - hand.$1) * most / l, hand.$2 + (qy - hand.$2) * most / l), hand);
}

/// The hand on its way from [a] to [b] ([q] = 0..1): it swings round the shoulder
/// [s] in a curve, starts gently, is quickest in the middle and lands softly.
Pt swingHand(Pt s, Pt a, Pt b, double q, int side) {
  if (q <= 0) return a;
  if (q >= 1) return b;
  final e = q * q * q * (10 + q * (6 * q - 15));
  // angle from hanging straight down, growing outwards
  double ang(Pt p) => math.atan2((p.$1 - s.$1) * side, p.$2 - s.$2);
  var a0 = ang(a), a1 = ang(b);
  // up in front of the body to the mouth, but outside and over the head to the hair:
  // the shorter way, and the outer one when they are nearly the same
  if (a1 < 0 && a0 - a1 > a1 + 2 * math.pi - a0 - 0.6) a1 += 2 * math.pi;
  if (a0 < 0 && a1 - a0 > a0 + 2 * math.pi - a1 - 0.6) a0 += 2 * math.pi;
  final r0 = _len(a.$1 - s.$1, a.$2 - s.$2), r1 = _len(b.$1 - s.$1, b.$2 - s.$2);
  final an = a0 + (a1 - a0) * e, r = r0 + (r1 - r0) * e;
  final cx = s.$1 + math.sin(an) * r * side, cy = s.$2 + math.cos(an) * r;
  // very short ways are nearly straight
  final m = (_len(b.$1 - a.$1, b.$2 - a.$2) / math.max(1, (r0 + r1) * 0.35)).clamp(0.0, 1.0);
  final lx = a.$1 + (b.$1 - a.$1) * e, ly = a.$2 + (b.$2 - a.$2) * e;
  return (lx + (cx - lx) * m, ly + (cy - ly) * m);
}

/// How long a hand needs for a way of [dist] (in % of the body height).
double handTime(double dist) => (0.2 + dist * 0.0105).clamp(0.2, 0.62);

/// A hand that arrives at [t1] has waited before: 0 until it has to start.
/// Between keys [t0] and [t1], at time [t].
double lateStart(double t, double t0, double t1, double dist) {
  final d = math.min(t1 - t0, handTime(dist));
  return d <= 0 ? 1 : ((t - (t1 - d)) / d).clamp(0.0, 1.0);
}

/// One whole arm. [s] shoulder, [h] where the hand should be, [u] = 1% of the
/// height. [wrist]: extra bend of the wrist (radians). Returns where the hand is.
Pt drawArm(Cx c, CharLook lk, int side, Pt s, Pt h, double u,
    {Pt? hint, String pose = 'rest', double wrist = 0, double? palm, double chub = 1, bool air = false, double stretch = 1.06, bool edge = true}) {
  // a place that cannot be reckoned must never stop the film: the arm hangs then
  if (!(h.$1.isFinite && h.$2.isFinite)) h = (s.$1 + side * 3.6 * u, s.$2 + 21.5 * u);
  // a raised hand lifts the shoulder with it
  final up = ((s.$2 - h.$2) / (armReach * u)).clamp(0.0, 1.0);
  lastFigure?.noteArm(side, up);
  final sh = (s.$1 - side * 0.6 * u * up, s.$2 - 1.6 * u * up);
  final (e, p) = bendArm(sh, h, u, side, hint: hint, stretch: stretch);
  final skin = air ? inAir(lk.skin) : lk.skin, dark = air ? inAir(lk.skinD) : lk.skinD, sleeve = air ? inAir(lk.sleeve) : lk.sleeve;
  final fa = math.atan2(p.$2 - e.$2, p.$1 - e.$1);
  final wr = (p.$1 - math.cos(fa) * 1.4 * u, p.$2 - math.sin(fa) * 1.4 * u);

  // the middle line, rounded at the elbow
  final line = <(double, double, double)>[]; // x, y, width
  final ua = math.atan2(e.$2 - sh.$2, e.$1 - sh.$1), l1 = _len(e.$1 - sh.$1, e.$2 - sh.$2), l2 = _len(wr.$1 - e.$1, wr.$2 - e.$2);
  final cut = math.min(3.2 * u, math.min(l1, l2) * 0.42);
  final a = (e.$1 - math.cos(ua) * cut, e.$2 - math.sin(ua) * cut), b = (e.$1 + math.cos(fa) * cut, e.$2 + math.sin(fa) * cut);
  void add(Pt q, double w) => line.add((q.$1, q.$2, w * u));
  for (final q in const [0.0, 0.35, 0.7, 1.0]) {
    add((sh.$1 + (a.$1 - sh.$1) * q, sh.$2 + (a.$2 - sh.$2) * q), (6.3 - 1.1 * q) * chub);
  }
  for (final q in const [0.12, 0.24, 0.36, 0.48, 0.6, 0.72, 0.84]) {
    final v = 1 - q;
    add((v * v * a.$1 + 2 * v * q * e.$1 + q * q * b.$1, v * v * a.$2 + 2 * v * q * e.$2 + q * q * b.$2), 5.15 * chub);
  }
  // the forearm is fuller below the elbow and thin at the wrist
  for (final (q, w) in const [(0.0, 5.2), (0.3, 5.2), (0.65, 4.4), (1.0, 3.5)]) {
    add((b.$1 + (wr.$1 - b.$1) * q, b.$2 + (wr.$2 - b.$2) * q), w * (chub + (1 - chub) * q));
  }
  void tube(double grow) {
    final left = <Pt>[], right = <Pt>[];
    for (var i = 0; i < line.length; i++) {
      final p0 = line[math.max(0, i - 1)], p1 = line[math.min(line.length - 1, i + 1)];
      final dx = p1.$1 - p0.$1, dy = p1.$2 - p0.$2, l = math.max(0.001, _len(dx, dy)), w = line[i].$3 / 2 + grow;
      left.add((line[i].$1 - dy / l * w, line[i].$2 + dx / l * w));
      right.add((line[i].$1 + dy / l * w, line[i].$2 - dx / l * w));
    }
    final back = math.atan2(left.first.$2 - line.first.$2, left.first.$1 - line.first.$1);
    c.newPath();
    c.arc(line.first.$1, line.first.$2, line.first.$3 / 2 + grow, back, back + math.pi);
    for (final q in right.skip(1)) {
      c.lineTo(q.$1, q.$2);
    }
    for (final q in left.reversed) {
      c.lineTo(q.$1, q.$2);
    }
    c.closePath();
  }

  final was = c.painted;
  if (paintedFigures && figureLight != null) c.painted = true;
  if (paintedFigures) {
    var fold = (fa - ua).abs() % (2 * math.pi);
    if (fold > math.pi) fold = 2 * math.pi - fold;
    if (fold > 1.85 || math.min(l1, l2) < 3.4 * u) {
      // folded right up, or pointing at us: the forearm lies before the upper arm,
      // with a round elbow (one skin over both would crumple)
      final w = 5.3 * u * chub, ed = edge ? 0.45 : 0.0;
      List<(double, double, double)> bone(Pt q0, Pt q1, double w0, double w1) => [for (final q in const [0.0, 0.33, 0.67, 1.0]) (q0.$1 + (q1.$1 - q0.$1) * q, q0.$2 + (q1.$2 - q0.$2) * q, w0 + (w1 - w0) * q)];
      void elbow(double grow, C3 k) {
        rgb(c, k);
        c.newPath();
        c.arc(e.$1, e.$2, w / 2 + grow, 0, 2 * math.pi);
        c.fill();
      }

      if (edge) elbow(0.4 * u, dark * 0.5);
      if (l1 > 0.8 * u) wear.limb(c, bone(sh, e, 6.3 * u * chub, w), skin, u, edge: ed, cols: 10, rows: 10);
      if (l2 > 0.8 * u) wear.limb(c, bone(e, wr, w, 3.6 * u), skin, u, edge: ed, cols: 10, rows: 10);
      // no ball at the elbow: the plain colour of the skin, nothing more
      final lighted = c.painted;
      c.painted = false;
      elbow(-0.05 * u, wear.lit(c, skin, 0, 0));
      c.painted = lighted;
    } else {
      wear.limb(c, line, skin, u, edge: edge ? 0.45 : 0, cols: 10, rows: 26);
    }
  } else {
  if (edge) {
    final flat = c.painted;
    c.painted = false;
    rgb(c, dark * 0.45, flat ? 0.55 : 0.8);
    tube(0.42 * u);
    c.fill();
    c.painted = flat;
  }
  rgb(c, skin);
  tube(0);
  c.fill();
  }
  // the hand follows the forearm; the wrist gives a little
  final turn = palm ?? (fa - math.pi / 2 + wrist.clamp(-1.0, 1.0));
  if (paintedFigures) {
    // a hand at rest hangs down from its wrist
    final relaxed = pose == 'rest' && palm == null ? -turn * 0.62 * (1.5 - turn.abs()).clamp(0.0, 1.0) : 0.0;
    // fingers move one after the other, the palm turns over, the loose wrist trails
    final (shape, give) = lastFigure?.hand((lk, side), handShape(pose), p.$1 / u, p.$2 / u, fa, relaxed) ?? (handShape(pose), relaxed);
    final at = turn + (palm == null ? give : give * 0.25), r = 3.6 * u;
    // it hinges at the wrist, not in the middle of the palm
    drawHand(c, wr.$1 - math.sin(at) * r * 0.62, wr.$2 + math.cos(at) * r * 0.62, r, at, shape, skin, -side.toDouble());
  } else {
    poseHand(c, p.$1, p.$2, 3.15 * u, turn, pose, skin, dark, -side.toDouble());
  }
  if (paintedFigures && (lk.body == 'malli' || lk.body == 'grandma')) {
    final gold = air ? inAir(lk.jewel) : lk.jewel, glass = air ? inAir(lk.accent) : lk.accent;
    wear.bangles(c, wr.$1 - math.cos(fa) * 1.2 * u, wr.$2 - math.sin(fa) * 1.2 * u, fa, 3.7 * u, u, lk.body == 'malli' ? [gold, glass, gold] : [gold, gold]);
  }
  if (paintedFigures) {
    c.painted = was;
    wear.sleeve(c, lk, sh, e, u, chub, air ? inAir : (k) => k);
    return p;
  }
  // the sleeve sits on the upper arm and opens a little at its hem
  final q1 = 0.5, mx = sh.$1 + (e.$1 - sh.$1) * q1, my = sh.$2 + (e.$2 - sh.$2) * q1;
  if (edge) {
    final flat = c.painted;
    c.painted = false;
    taper(c, sh.$1, sh.$2, mx, my, 8.1 * u * chub + 0.8 * u, 7.2 * u * chub + 0.8 * u, sleeve * 0.4);
    c.painted = flat;
  }
  taper(c, sh.$1, sh.$2, mx, my, 8.1 * u * chub, 7.2 * u * chub, sleeve);
  c.painted = was;
  return p;
}

/// A hand with a palm, four jointed fingers and a thumb. ([x], [y]) is the middle
/// of the palm; at [ang] 0 the fingers point down. [thumb] = side of the thumb.
void poseHand(Cx c, double x, double y, double r, double ang, String pose, C3 k, C3 dark, double thumb) {
  if (paintedFigures) return drawHand(c, x, y, r * 1.1, ang, handShape(pose), k, thumb);
  // for each finger: turn at the knuckle, how much it bends, how long it looks
  final (List<double> turn, List<double> bend, List<double> long, double tTurn, double tLong) = switch (pose) {
    'open' || 'offer' => (const [-0.34, -0.1, 0.12, 0.36], const [0.05, 0.03, 0.04, 0.08], const [0.94, 1.06, 1.0, 0.82], 0.95, 0.9),
    'flat' || 'press' => (const [-0.05, -0.01, 0.02, 0.07], const [0.05, 0.03, 0.04, 0.06], const [0.92, 1.04, 0.98, 0.8], 0.3, 0.75),
    'point' => (const [-0.04, 0.0, 0.02, 0.05], const [0.02, 2.5, 2.5, 2.5], const [1.12, 0.62, 0.6, 0.54], -0.35, 0.62),
    'hold' => (const [-0.02, 0.0, 0.02, 0.04], const [1.9, 1.9, 1.9, 1.9], const [0.74, 0.78, 0.74, 0.64], 0.2, 0.8),
    'fist' => (const [0.0, 0.0, 0.0, 0.0], const [2.6, 2.6, 2.6, 2.6], const [0.6, 0.62, 0.6, 0.54], -0.5, 0.66),
    _ => (const [-0.08, -0.01, 0.06, 0.13], const [0.42, 0.52, 0.6, 0.7], const [0.86, 0.94, 0.88, 0.72], 0.34, 0.78),
  };
  c.save();
  c.translate(x, y);
  c.rotate(ang);
  // the index finger is on the thumb's side
  const fx = [-0.42, -0.14, 0.14, 0.4];
  void parts(double grow, C3 col, bool nails) {
    rgb(c, col);
    c.newPath();
    c.moveTo(-r * 0.4 - grow, -r * 0.92);
    c.curveTo(-r * 0.44 - grow, -r * 0.6, -r * 0.62 - grow, -r * 0.3, -r * 0.55 - grow, r * 0.3 + grow);
    c.curveTo(-r * 0.2, r * 0.46 + grow, r * 0.2, r * 0.46 + grow, r * 0.55 + grow, r * 0.3 + grow);
    c.curveTo(r * 0.62 + grow, -r * 0.3, r * 0.44 + grow, -r * 0.6, r * 0.4 + grow, -r * 0.92);
    c.curveTo(r * 0.2, -r * 1.02, -r * 0.2, -r * 1.02, -r * 0.4 - grow, -r * 0.92);
    c.closePath();
    c.fill();
    for (var i = 3; i >= 0; i--) {
      final s = -thumb, bx = s * fx[i] * r, by = r * (0.27 - 0.08 * (fx[i].abs() > 0.3 ? 1 : 0));
      final a0 = s * turn[i], l = long[i] * r * 1.18, w = r * (i == 3 ? 0.25 : 0.285);
      // two joints: the second half bends towards the palm (and looks shorter)
      final l1 = l * 0.52, l2 = l * 0.48, b = bend[i];
      final mx = bx + math.sin(a0) * l1, my = by + math.cos(a0) * l1;
      final a1 = a0 - s * math.min(b, 0.9) * 0.75, fold = b > 1.2 ? -0.35 : 1 - 0.22 * b;
      final ex = mx + math.sin(a1) * l2 * (b > 1.2 ? 0.2 : 1), ey = my + math.cos(a1) * l2 * fold;
      taper(c, bx, by - r * 0.1, mx, my, w + grow * 2, w * 0.95 + grow * 2, col);
      taper(c, mx, my, ex, ey, w * 0.95 + grow * 2, w * 0.8 + grow * 2, col);
      if (nails && b < 1.2 && r > 24) {
        rgb(c, C3(math.min(1, k.r * 1.3), math.min(1, k.g * 1.25), math.min(1, k.b * 1.3)), 0.6);
        c.save();
        c.translate(ex, ey);
        c.rotate(-a1);
        ell(c, 0, 0, w * 0.24, w * 0.3);
        c.fill();
        c.restore();
      }
    }
    // the thumb: from the base of the palm, two joints
    final ta = thumb * tTurn, tl = tLong * r, tx = thumb * r * 0.44, ty = -r * 0.24;
    final m1x = tx + math.sin(ta + thumb * 0.25) * tl * 0.55, m1y = ty + math.cos(ta + thumb * 0.25) * tl * 0.55;
    final e1x = m1x + math.sin(ta - thumb * 0.2) * tl * 0.5, e1y = m1y + math.cos(ta - thumb * 0.2) * tl * 0.5;
    taper(c, tx, ty, m1x, m1y, r * 0.4 + grow * 2, r * 0.34 + grow * 2, col);
    taper(c, m1x, m1y, e1x, e1y, r * 0.34 + grow * 2, r * 0.27 + grow * 2, col);
  }

  final was = c.painted;
  c.painted = false;
  parts(r * 0.085, dark * 0.45, false);
  c.painted = was;
  parts(0, k, true);
  // soft lines between the fingers
  rgb(c, dark * 0.55, 0.5);
  c.setLineWidth(math.max(0.5, r * 0.055));
  for (var i = 0; i < 3; i++) {
    final m = (fx[i] + fx[i + 1]) / 2 * r;
    c.moveTo(m, r * 0.22);
    c.lineTo(m * 1.04, r * (pose == 'open' ? 0.42 : 0.58));
    c.stroke();
  }
  c.restore();
}

/// Where the hands of somebody talking are, in % of the height from the shoulder
/// (outwards, down), and what they do. A gesture is made as people make it: the
/// hand gets ready a little above, strikes with the word that matters, rebounds,
/// rests in the air, sometimes beats once more, and goes on or sinks down.
/// [d] is the length of the line. Null: the arm hangs.
(double, double, String)? talkingHand(int side, double t, double d, String line, int seed) {
  if (d < 1.0) return null;
  final n = seed * 7 + line.length, main = n.isEven ? 1 : -1; // the hand that speaks first
  final q = line.trimRight().endsWith('?'), strong = line.contains('!'), you = RegExp(r'\b(you|your|there|that|look)\b', caseSensitive: false).hasMatch(line);
  final me = RegExp(r"\b(i|my|me|mine)\b", caseSensitive: false).hasMatch(line);
  final both = strong && n % 3 != 0 || q && n % 4 == 0 || n % 7 == 0;
  if (side != main && !both) return null;
  double rnd(int k) => (math.sin((n * 13 + k) * 78.233) * 43758.5453) % 1.0;
  // the second hand is never exactly together with the first
  final start = 0.08 + (side == main ? 0 : 0.17), stop = math.max(start + 0.75, d - 0.72);
  if (t < start || t > stop + 0.75) return null;
  const hang = (3.6, 21.5, 'rest');
  (double, double, String) shape(int i) {
    if (i < 0) return hang;
    final h = (rnd(i) * 6).floor(), dx = (rnd(i + 40) - 0.5) * 2.2, dy = (rnd(i + 80) - 0.5) * 2.2;
    final (double x, double y, String p) = i == 0 && you
        ? (12.0, 6.5, 'offer')
        : i == 0 && me && !q
            ? (-5.5, 7.5, 'flat') // to the own chest
            : q
                ? const [(11.5, 7.5, 'offer'), (9.0, 9.0, 'offer'), (10.5, 4.5, 'open'), (-8.0, 12.5, 'rest'), (12.0, 8.5, 'offer'), (7.5, 8.0, 'pinch')][h]
                : strong
                    ? const [(9.5, 2.5, 'open'), (10.5, 6.0, 'flat'), (7.0, 5.0, 'fist'), (11.0, 4.0, 'open'), (6.5, 1.0, 'point'), (8.5, 6.5, 'offer')][h]
                    : const [(-7.8, 13.0, 'rest'), (9.5, 8.0, 'offer'), (7.6, 4.5, 'pinch'), (-7.0, 11.0, 'offer'), (10.0, 6.5, 'open'), (-6.5, 8.0, 'pinch')][h];
    if (side != main) return (x < 0 ? x + dx * 0.4 : x * 0.8 + 1.5 + dx * 0.5, y + 2.2 + dy * 0.5, p == 'point' || p == 'fist' ? 'rest' : p);
    return (x + dx, y + dy, p);
  }

  // phrases of different length
  var i = 0, from = start, long = 0.0;
  while (true) {
    long = (strong ? 1.05 : 1.3) + 0.85 * rnd(i + 200);
    if (t < from + long || from + long > stop - 0.4) break;
    from += long;
    i++;
  }
  final into = t - from, a = shape(i - 1), b = shape(i);
  final far = _len(b.$1 - a.$1, b.$2 - a.$2), ready = 0.26 + 0.016 * far, high = (strong ? 3.0 : 1.9) * (0.7 + 0.5 * rnd(i + 300));
  // getting ready: over to the place, a little above it, in a curve
  final e = _soft(into / ready);
  var x = a.$1 + (b.$1 - a.$1) * e, y = a.$2 + (b.$2 - high - a.$2) * e;
  x += math.sin(e * math.pi) * (0.12 * far + 0.4) * (a.$2 > b.$2 ? 1 : -0.6);
  // from one side to the other the forearm goes over the elbow, not through it
  if (a.$1 * b.$1 < 0 && a.$2 < 18) y -= math.sin(e * math.pi) * 5.5;
  // the stroke, and the small rebound after it
  final hit = into - ready * 0.86;
  double stroke(double q, double deep) {
    if (q <= 0) return 0;
    const fall = 0.17;
    if (q < fall) return deep * (q / fall) * (q / fall) * (3 - 2 * q / fall);
    final z = q - fall;
    return deep * (1 + 0.42 * math.exp(-7.5 * z) * math.sin(13 * z));
  }

  y += stroke(hit, high);
  // a second, smaller beat
  final again = hit - (0.55 + 0.35 * rnd(i + 400));
  if (rnd(i + 500) < 0.6 && again > 0 && again < 0.62) y -= math.sin(again / 0.62 * math.pi * 2) * (again < 0.31 ? 1.1 : 0.8) * (strong ? 1.5 : 1);
  // a hand in the air is never dead still
  x += 0.3 * math.sin(t * 1.3 + n) + 0.14 * math.sin(t * 3.1 + n * 2);
  y += 0.28 * math.sin(t * 1.7 + n * 3) + 0.12 * math.sin(t * 4.1 + n);
  final down = _soft((t - stop) / 0.7);
  x += (hang.$1 + 1.2 * math.sin(down * math.pi) - x) * down;
  y += (hang.$2 - y) * down;
  return (x, y, down > 0.25 ? 'rest' : into > ready * 0.3 ? b.$3 : a.$3);
}

double _soft(double q) {
  final v = q.clamp(0.0, 1.0);
  return v * v * v * (10 + v * (6 * v - 15));
}
