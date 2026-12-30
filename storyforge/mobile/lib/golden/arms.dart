// Human arms: an upper arm and a forearm that never change their length, an
// elbow that bends the way elbows do, a wrist that follows, and hands that rest,
// point, hold or lie open. Every arm in the app is drawn here.
import 'dart:math' as math;

import 'art.dart';
import 'cx.dart';
import 'motion.dart' show lastFigure;
import 'wardrobe.dart' as wear show bangles, sleeve;

/// Length of the upper arm and the forearm, in % of the body height.
const upperArm = 12.0, foreArm = 11.2;
const armReach = upperArm + foreArm;

/// What a hand does. rest: hanging, fingers a little bent; open: palm and spread
/// fingers; flat: fingers together; point; hold: closed round something; fist.
const handPoses = {'rest', 'open', 'flat', 'point', 'hold', 'fist'};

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
  return ((s.$1 + dx * along / d + nx * o, s.$2 + dy * along / d + ny * o + sink), hand);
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
  // the hand follows the forearm; the wrist gives a little
  final turn = palm ?? (fa - math.pi / 2 + wrist.clamp(-1.0, 1.0));
  poseHand(c, p.$1, p.$2, 3.15 * u, turn, pose, skin, dark, -side.toDouble());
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
  // for each finger: turn at the knuckle, how much it bends, how long it looks
  final (List<double> turn, List<double> bend, List<double> long, double tTurn, double tLong) = switch (pose) {
    'open' => (const [-0.34, -0.1, 0.12, 0.36], const [0.05, 0.03, 0.04, 0.08], const [0.94, 1.06, 1.0, 0.82], 0.95, 0.9),
    'flat' => (const [-0.05, -0.01, 0.02, 0.07], const [0.05, 0.03, 0.04, 0.06], const [0.92, 1.04, 0.98, 0.8], 0.3, 0.75),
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
/// (outwards, down), and what they do. People talk with their hands: a beat with
/// each phrase, the palm open for a question, both hands when it matters.
/// [m] is the voice (0..1), [d] the length of the line. Null: the arm hangs.
(double, double, String)? talkingHand(int side, double t, double d, String line, int seed) {
  if (d < 1.0) return null;
  final n = seed * 7 + line.length, main = n.isEven ? 1 : -1; // the hand that speaks first
  final q = line.trimRight().endsWith('?'), strong = line.contains('!'), you = RegExp(r'\b(you|your|there|that|look)\b', caseSensitive: false).hasMatch(line);
  final both = strong && n % 3 != 0 || q && n % 4 == 0;
  if (side != main && !both) return null;
  // one phrase of the line after the other, each with its own small gesture
  final start = 0.1 + (side == main ? 0 : 0.13), stop = math.max(start + 0.7, d - 0.45), phrase = strong ? 1.15 : 1.5;
  if (t < start || t > stop + 0.55) return null;
  const hang = (3.6, 21.5, 'rest');
  (double, double, String) shape(int i) {
    if (i < 0) return hang;
    final h = (n * 31 + i * 17) % 5;
    if (side != main) return (7.5 + h * 0.5, 9.0 + h * 0.6, strong ? 'open' : 'rest'); // the other one helps, lower
    if (i == 0 && you) return (12.5, 5.0, 'flat');
    if (q) return const [(11.5, 6.5, 'open'), (8.5, 8.5, 'open'), (10.5, 4.5, 'open'), (6.0, 11.0, 'rest'), (12.0, 8.0, 'open')][h];
    if (strong) return const [(9.0, 1.5, 'open'), (10.5, 5.0, 'flat'), (7.0, 4.0, 'fist'), (11.5, 3.0, 'open'), (6.0, -1.0, 'point')][h];
    return const [(6.5, 10.0, 'rest'), (9.5, 7.0, 'open'), (-3.0, 9.0, 'flat'), (8.0, 11.5, 'rest'), (10.0, 5.5, 'flat')][h];
  }

  final since = t - start, i = (since / phrase).floor(), into = since - i * phrase;
  final a = shape(i - 1), b = shape(i), e = _soft(into / (i == 0 ? 0.45 : 0.36));
  // on the word that matters the hand gives a short beat, then it rests in the air
  final beat = math.sin(math.min(1.0, math.max(0.0, into - 0.5) / 0.42) * math.pi) * (strong ? 2.6 : 1.5);
  var x = a.$1 + (b.$1 - a.$1) * e + 0.4 * math.sin(t * 1.7 + seed), y = a.$2 + (b.$2 - a.$2) * e + beat - 1.4 * math.sin(e * math.pi);
  final down = _soft((t - stop) / 0.5);
  x += (hang.$1 - x) * down;
  y += (hang.$2 - y) * down;
  return (x, y, down > 0.45 ? 'rest' : e > 0.5 ? b.$3 : a.$3);
}

double _soft(double q) {
  final v = q.clamp(0.0, 1.0);
  return v * v * v * (10 + v * (6 * v - 15));
}
