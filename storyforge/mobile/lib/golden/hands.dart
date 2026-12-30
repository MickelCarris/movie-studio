// The hand: a palm that turns over with the forearm, four fingers with three
// joints each and a thumb that can come across. All of it is worked out in
// space and then seen from the front, so a hand opens, closes, turns and points
// the way hands do, with the thumb always on its proper side.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'cx.dart';
import 'wardrobe.dart' show lit, sheet;

/// A shape of the hand in 16 numbers: for each finger, from the forefinger to
/// the little one, spread, bend at the knuckle and bend of the joints; then the
/// thumb (away from the hand, across the palm, bend); last how far the palm is
/// turned: 0 = we see the back of the hand, pi = we look into the palm.
List<double> handShape(String pose) => switch (pose) {
      'open' => const [-0.27, 0.02, 0.1, -0.08, -0.03, 0.08, 0.1, 0.02, 0.11, 0.31, 0.08, 0.16, 0.98, 0.1, 0.05, 2.78],
      'flat' => const [-0.06, 0.1, 0.12, -0.01, 0.07, 0.1, 0.03, 0.1, 0.13, 0.1, 0.15, 0.18, 0.42, 0.15, 0.1, 0.3],
      // palm against palm (or about to be): each hand is seen from its edge
      'press' => const [-0.05, 0.03, 0.05, -0.01, 0.02, 0.05, 0.03, 0.03, 0.06, 0.08, 0.05, 0.08, 0.3, 0.05, 0.08, -1.36],
      'offer' => const [-0.13, 0.12, 0.2, -0.03, 0.2, 0.26, 0.06, 0.3, 0.33, 0.17, 0.4, 0.4, 0.85, 0.12, 0.12, 2.35],
      'pinch' => const [-0.02, 0.72, 0.78, 0.0, 0.5, 0.62, 0.05, 0.36, 0.5, 0.14, 0.24, 0.42, 0.42, 0.72, 0.42, 1.15],
      'point' => const [-0.03, 0.03, 0.06, 0.0, 1.3, 1.62, 0.02, 1.38, 1.65, 0.05, 1.42, 1.65, 0.12, 0.85, 0.75, 0.55],
      'hold' => const [-0.02, 0.92, 1.12, 0.0, 0.98, 1.18, 0.02, 1.04, 1.2, 0.05, 1.1, 1.22, 0.3, 0.95, 0.5, 0.5],
      'fist' => const [0.0, 1.4, 1.68, 0.0, 1.45, 1.7, 0.0, 1.48, 1.7, 0.02, 1.5, 1.7, 0.1, 1.0, 0.8, 0.4],
      _ => const [-0.07, 0.2, 0.32, -0.01, 0.3, 0.42, 0.05, 0.4, 0.5, 0.13, 0.48, 0.58, 0.45, 0.32, 0.22, 0.62],
    };

typedef _P3 = (double, double, double);

ui.Color _col(C3 k, [double a = 1]) => col(k.r.clamp(0.0, 1.0), k.g.clamp(0.0, 1.0), k.b.clamp(0.0, 1.0), a);

/// Draws a hand. ([x], [y]) is the middle of the palm, [r] half its length; at
/// [ang] 0 the fingers point down. [thumb]: the side of the thumb when we see
/// the back of the hand.
void drawHand(Cx c, double x, double y, double r, double ang, List<double> shape, C3 skin, double thumb) {
  final rot = shape[15], cr = math.cos(rot), sr = math.sin(rot), px = r * math.sqrt(c.ctm.det().abs());
  c.save();
  c.translate(x, y);
  c.rotate(ang);
  // from the hand's own space (towards the thumb, along the fingers, out of the
  // palm) to the picture: place and nearness
  _P3 see(_P3 p) => (thumb * (p.$1 * cr + p.$3 * sr) * r, p.$2 * r, p.$1 * sr - p.$3 * cr);
  // the palm is lighter and warmer than the back
  final inside = C3(skin.r + (0.88 - skin.r) * 0.42, skin.g + (0.63 - skin.g) * 0.4, skin.b + (0.52 - skin.b) * 0.38), seen = ((0.12 - cr) / 0.5).clamp(0.0, 1.0);
  C3 tone(double q) => C3(skin.r + (inside.r - skin.r) * q, skin.g + (inside.g - skin.g) * q, skin.b + (inside.b - skin.b) * q);
  final line = skin * 0.4;

  final bones = <(double, ui.Offset, ui.Offset, double, double, bool, int)>[]; // nearness, from, to, widths, last one, finger
  void chain(_P3 at, double side, double up, List<double> long, List<double> bend, double w0, double w1, int finger) {
    var p = at, a = 0.0;
    for (var i = 0; i < 3; i++) {
      a += bend[i];
      final s = math.sin(side), l = long[i], q = (p.$1 + s * math.cos(a) * l, p.$2 + math.cos(side) * math.cos(a) * l * up, p.$3 + math.sin(a) * l);
      final f = see(p), g = see(q), wa = w0 + (w1 - w0) * i / 3, wb = w0 + (w1 - w0) * (i + 1) / 3;
      bones.add(((f.$3 + g.$3) / 2, ui.Offset(f.$1, f.$2), ui.Offset(g.$1, g.$2), wa * r, wb * r, i == 2, finger));
      p = q;
    }
  }

  const across = [0.4, 0.135, -0.13, -0.385], knuckle = [0.4, 0.46, 0.41, 0.29], total = [1.1, 1.22, 1.12, 0.88], wide = [0.31, 0.315, 0.3, 0.26];
  for (var i = 0; i < 4; i++) {
    final b2 = shape[i * 3 + 2], l = total[i];
    chain((across[i], knuckle[i] - 0.06, 0), -shape[i * 3], 1, [l * 0.45, l * 0.3, l * 0.25], [shape[i * 3 + 1], b2, b2 * 0.68], wide[i], wide[i] * 0.74, i);
  }
  // the thumb: from the wrist side, out, and across the palm
  {
    final away = shape[12], over = shape[13], bend = shape[14];
    var p = (0.3, -0.52, 0.06), out = 0.35 + away * 0.75, z = over * 0.75;
    const long = [0.5, 0.42, 0.34], w = [0.43, 0.35, 0.31, 0.25];
    for (var i = 0; i < 3; i++) {
      final l = long[i], q = (p.$1 + math.sin(out) * math.cos(z) * l, p.$2 + math.cos(out) * math.cos(z) * l, p.$3 + math.sin(z) * l), f = see(p), g = see(q);
      bones.add(((f.$3 + g.$3) / 2 + (i == 0 ? 0 : 0.05), ui.Offset(f.$1, f.$2), ui.Offset(g.$1, g.$2), w[i] * r, w[i + 1] * r, i == 2, 4));
      p = q;
      out -= bend * 0.75 + over * 0.35;
      z += over * 0.2;
    }
  }
  // skin over the bones: first the soft edge of a whole finger, then its flesh,
  // so no joint shows a line across
  void flesh(ui.Canvas cv, (double, ui.Offset, ui.Offset, double, double, bool, int) b, ui.Paint paint, double grow, {bool root = true}) {
    final (_, p, q, wa, wb, _, _) = b;
    final d = q - p, l = d.distance, n = l < 1e-6 ? const ui.Offset(1, 0) : ui.Offset(-d.dy / l, d.dx / l), ra = wa / 2 + grow, rb = wb / 2 + grow;
    if (root) cv.drawCircle(p, ra, paint);
    cv.drawCircle(q, rb, paint);
    // a little fuller between two joints
    final m = (p + q) / 2, rm = (ra + rb) / 2 * 1.03;
    cv.drawPath(
        ui.Path()
          ..moveTo(p.dx + n.dx * ra, p.dy + n.dy * ra)
          ..quadraticBezierTo(m.dx + n.dx * rm, m.dy + n.dy * rm, q.dx + n.dx * rb, q.dy + n.dy * rb)
          ..lineTo(q.dx - n.dx * rb, q.dy - n.dy * rb)
          ..quadraticBezierTo(m.dx - n.dx * rm, m.dy - n.dy * rm, p.dx - n.dx * ra, p.dy - n.dy * ra)
          ..close(),
        paint);
  }

  void fingers(bool front) {
    final cv = c.cv, k = tone(seen), dim = front ? 1.0 : 0.84;
    cv.save();
    cv.transform(c.ctm.m4());
    // whole fingers, the farthest first
    final order = [for (var i = 0; i < 5; i++) i]..sort((a, b) {
        double near(int f) => bones.where((e) => e.$7 == f).fold(0.0, (s, e) => s + e.$1);
        return near(a).compareTo(near(b));
      });
    for (final f in order) {
      final mine = [for (final b in bones) if (b.$7 == f && (b.$1 >= 0) == front) b];
      if (mine.isEmpty) continue;
      final edge = ui.Paint()..color = _col(line, front ? 0.62 : 0.72);
      for (final b in mine) {
        flesh(cv, b, edge, r * 0.03, root: !front && f != 4);
      }
      for (final b in mine) {
        final (_, p, q, wa, wb, tip, _) = b;
        final d = q - p, l = d.distance, n = l < r * 0.02 ? ui.Offset(thumb, 0) : ui.Offset(-d.dy / l, d.dx / l), mid = (p + q) / 2, w = math.max(wa, wb) / 2;
        final e1 = lit(c, k, n.dx * 0.7, n.dy * 0.7, dark: 0.45) * dim, e2 = lit(c, k, 0, -0.1, shine: 0.05, dark: 0.45) * dim, e3 = lit(c, k, -n.dx * 0.7, -n.dy * 0.7, dark: 0.45) * dim;
        flesh(cv, b, ui.Paint()..shader = ui.Gradient.linear(mid + n * w, mid - n * w, [_col(e1), _col(e2), _col(e3)], const [0, 0.5, 1]), 0);
        if (px < 11 || l < r * 0.13) continue;
        if (!tip) {
          // the skin over a joint
          final m = wb * 0.24;
          cv.drawPath(
              ui.Path()
                ..moveTo(q.dx + n.dx * m, q.dy + n.dy * m)
                ..quadraticBezierTo(q.dx + d.dx / l * wb * 0.1, q.dy + d.dy / l * wb * 0.1, q.dx - n.dx * m, q.dy - n.dy * m),
              ui.Paint()
                ..style = ui.PaintingStyle.stroke
                ..strokeCap = ui.StrokeCap.round
                ..strokeWidth = r * 0.02
                ..color = _col(line, 0.24));
        } else if (cr > 0.2) {
          cv.save();
          cv.translate(q.dx + d.dx / l * wb * 0.06, q.dy + d.dy / l * wb * 0.06);
          cv.rotate(math.atan2(d.dy, d.dx) - math.pi / 2);
          final nail = ui.RRect.fromRectAndRadius(ui.Rect.fromCenter(center: ui.Offset(thumb * sr * wb * (f == 4 ? 0 : -0.16), 0), width: wb * 0.54 * cr.clamp(0.5, 1.0), height: wb * 0.72), ui.Radius.circular(wb * 0.26));
          cv.drawRRect(nail, ui.Paint()..color = _col(C3(math.min(1, skin.r * 1.22 + 0.04), math.min(1, skin.g * 1.18 + 0.02), math.min(1, skin.b * 1.2 + 0.02)), 0.8));
          cv.restore();
        }
      }
    }
    cv.restore();
  }

  fingers(false);
  // the palm, thick when it is seen from its edge
  double half(double v) {
    final w = v < 0.35 ? 0.4 + 0.14 * math.sin(v / 0.35 * math.pi / 2) : 0.54 + 0.03 * math.sin((v - 0.35) / 0.65 * math.pi);
    return math.sqrt(math.pow(w * cr, 2) + math.pow((0.25 + 0.05 * math.sin(math.pi * v)) * sr, 2));
  }

  (double, double) at(double f, double v) {
    final s = f * 2 - 1, h = half(v.clamp(0.0, 1.0)), slope = thumb * cr * s * 0.07 * v;
    return (s * h * r * (v > 0.93 ? 0.97 : 1), (-0.98 + 1.42 * v + (0.05 * (1 - s * s) + slope) * v) * r);
  }

  // only the two sides of the palm have an edge; it runs into wrist and fingers
  if (px > 5) {
    final cv = c.cv;
    cv.save();
    cv.transform(c.ctm.m4());
    for (final f in const [0.0, 1.0]) {
      final p = ui.Path();
      for (var i = 0; i <= 8; i++) {
        final q = at(f, i / 8 * 0.92);
        i == 0 ? p.moveTo(q.$1, q.$2) : p.lineTo(q.$1, q.$2);
      }
      cv.drawPath(p, ui.Paint()..style = ui.PaintingStyle.stroke..strokeCap = ui.StrokeCap.round..strokeWidth = r * 0.06..color = _col(line, 0.62));
    }
    cv.restore();
  }
  sheet(c, at, (f, v) {
    final s = f * 2 - 1, side = s * thumb * (cr < 0 ? -1 : 1); // +1 where the thumb is
    var nx = s * 0.72, ny = -0.12 + 0.3 * v;
    if (seen < 0.5) {
      // sinews running to the knuckles
      nx += 0.13 * math.sin(s * 9.5) * v * cr.abs();
      ny -= 0.26 * math.exp(-math.pow((v - 0.93) / 0.07, 2)) * math.cos(s * 9.5);
    } else {
      // the ball of the thumb and the soft edge, with the hollow between
      final a = math.exp(-math.pow((side - 0.5) / 0.32, 2) - math.pow((v - 0.35) / 0.28, 2)), b = math.exp(-math.pow((side + 0.6) / 0.28, 2) - math.pow((v - 0.45) / 0.32, 2));
      nx += (side - 0.5) * thumb * (cr < 0 ? -1 : 1) * a * 0.9 + (side + 0.6) * thumb * (cr < 0 ? -1 : 1) * b * 0.7;
      ny += (v - 0.35) * a * 1.3;
    }
    return lit(c, tone(seen), nx, ny, shine: 0.05, dark: 0.42);
  }, cols: 14, rows: 12, on: (cv) {
    if (px < 14 || cr > -0.35) return;
    // the lines of the palm
    ui.Offset p(double side, double v) {
      final q = at((side * thumb * -1 + 1) / 2, v);
      return ui.Offset(q.$1, q.$2);
    }

    final pen = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeCap = ui.StrokeCap.round
      ..strokeWidth = r * 0.024
      ..color = _col(inside * 0.6, 0.45);
    for (final (a, m, b) in [(p(0.85, 0.62), p(0.1, 0.5), p(0.12, 0.05)), (p(0.88, 0.66), p(0.1, 0.62), p(-0.75, 0.5)), (p(-0.95, 0.76), p(-0.1, 0.72), p(0.42, 0.93))]) {
      cv.drawPath(ui.Path()..moveTo(a.dx, a.dy)..quadraticBezierTo(m.dx, m.dy, b.dx, b.dy), pen);
    }
  });
  fingers(true);
  c.restore();
}
