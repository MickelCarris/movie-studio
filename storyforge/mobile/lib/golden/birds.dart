// A real crow: a body of overlapping feathers with a blue and violet gloss, a
// strong bent beak with bristles, scaled legs with claws, and wings that open
// feather by feather.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'cx.dart';
import 'wardrobe.dart';

double _mix(double a, double b, double q) => a + (b - a) * q;
ui.Color _col(C3 k, [double a = 1]) => col(k.r.clamp(0.0, 1.0), k.g.clamp(0.0, 1.0), k.b.clamp(0.0, 1.0), a.clamp(0.0, 1.0));
ui.Paint _fill(C3 k, [double a = 1]) => ui.Paint()..color = _col(k, a);
ui.Paint _pen(C3 k, double w, [double a = 1]) => ui.Paint()
  ..style = ui.PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = ui.StrokeCap.round
  ..strokeJoin = ui.StrokeJoin.round
  ..color = _col(k, a);
const _black = C3(0.055, 0.055, 0.075);

/// One long feather from ([x], [y]) towards [ang].
void _feather(ui.Canvas cv, double x, double y, double ang, double len, double w, double light, double u) {
  cv.save();
  cv.translate(x, y);
  cv.rotate(ang);
  final p = ui.Path()
    ..moveTo(0, -w * 0.3)
    ..cubicTo(len * 0.3, -w * 0.62, len * 0.8, -w * 0.58, len, -w * 0.05)
    ..cubicTo(len * 1.0, w * 0.3, len * 0.75, w * 0.52, len * 0.4, w * 0.5)
    ..lineTo(0, w * 0.3)
    ..close();
  cv.drawPath(p, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(0, -w * 0.6), ui.Offset(0, w * 0.55), [_col(C3(0.13 + 0.16 * light, 0.145 + 0.17 * light, 0.23 + 0.24 * light)), _col(C3(0.06 + 0.05 * light, 0.06 + 0.05 * light, 0.1 + 0.08 * light)), _col(const C3(0.022, 0.022, 0.032))], const [0, 0.42, 1]));
  cv.drawPath(p, _pen(const C3(0.01, 0.01, 0.015), 0.35 * u, 0.8));
  cv.drawLine(ui.Offset(0, 0), ui.Offset(len * 0.95, 0), _pen(const C3(0.34, 0.35, 0.42), 0.28 * u, 0.5));
  cv.restore();
}

void naturalCrow(Cx c, double x, double y, double s, double t, {double mouth = 0, double flap = 0, double blink = 0, double look = 1, bool silver = true}) {
  final u = s / 100;
  c.save();
  c.translate(x, y);
  c.scale(look < 0 ? -1 : 1, 1);
  void on(void Function(ui.Canvas cv) d) {
    c.cv.save();
    c.cv.transform(c.ctm.m4());
    d(c.cv);
    c.cv.restore();
  }

  final flying = flap != 0;
  // birds move in little jerks: the head is held, then turned
  final k0 = (t * 1.3).floor(), j = math.min(1.0, (t * 1.3 - k0) * 9);
  double rnd(int k) => (math.sin(k * 57.3) * 4375.85) % 1.0 - 0.5;
  final jerk = flying ? 0.0 : _mix(rnd(k0 - 1), rnd(k0), j), hx = 27 * u + jerk * 2.4 * u, hy = -48 * u - jerk * 1.6 * u;

  // plumage: rows of small feathers, each with a lit rim
  C3 plume(double f, double v, double nx, double ny, double n, double m) {
    final row = v * n, i = row.floor(), q = row - i, a = f * m + (i.isOdd ? 0.5 : 0.0), g = (a - a.floor()) * 2 - 1, d = q + 0.42 * g * g;
    final rim = math.exp(-math.pow((d - 0.94) / 0.13, 2)), dark = math.exp(-math.pow((d - 1.12) / 0.1, 2));
    final l = lit(c, C3(_black.r * 1.5, _black.g * 1.55, _black.b * 1.8), nx, ny, shine: 0.5, dark: 0.35), top = (0.35 - ny * 0.75).clamp(0.0, 1.0);
    final b = (0.8 + 0.65 * rim - 0.45 * dark), gloss = top * (0.35 + 0.65 * rim);
    return C3(l.r * b + 0.07 * gloss + 0.05 * gloss * math.sin(v * 5 + f * 3).abs(), l.g * b + 0.085 * gloss, l.b * b + 0.18 * gloss);
  }

  on((cv) {
    // tail
    for (var i = 5; i >= 0; i--) {
      _feather(cv, -25 * u, (-19 + i * 0.9) * u, math.pi - (flying ? 0.02 : 0.24) - (i - 2.5) * (flying ? 0.1 : 0.035), (43 - i * 0.8) * u, 6.2 * u, 0.55 - i * 0.07, u);
    }
    if (flying) {
      // the wing on the far side
      _spread(cv, 7 * u, -38 * u, flap * 0.92, u, 0.05, 0.9);
    }
    // legs: feathered thigh, scaled shank, toes with claws
    for (final (a, b, far) in [(-5.0, -6.5, true), (7.0, 8.0, false)]) {
      final k = far ? const C3(0.1, 0.09, 0.09) : const C3(0.17, 0.155, 0.15), fy = flying ? 4.0 : 9.0, back = flying ? -9.0 : 0.0;
      cv.drawPath(ui.Path()..moveTo((a - 5) * u, -13 * u)..quadraticBezierTo((a - 3.5) * u, -2 * u, (a - 0.8) * u, 0.5 * u)..quadraticBezierTo((a + 3.5) * u, -4 * u, (a + 5) * u, -13 * u)..close(), _fill(_black * (far ? 0.7 : 1.25)));
      cv.drawLine(ui.Offset(a * u, -0.5 * u), ui.Offset((b + back) * u, fy * u), _pen(k, 2.0 * u));
      cv.drawLine(ui.Offset((a - 0.5) * u, 0), ui.Offset((b - 0.5 + back) * u, fy * u), _pen(k * 2.0, 0.5 * u, 0.6));
      for (var i = 1; i < 6; i++) {
        final py = i / 6 * fy * u, px = (a + (b + back - a) * i / 6) * u;
        cv.drawLine(ui.Offset(px - 0.9 * u, py), ui.Offset(px + 0.9 * u, py + 0.3 * u), _pen(const C3(0.03, 0.03, 0.03), 0.25 * u, 0.7));
      }
      for (final (dx, dy) in const [(6.4, 1.6), (4.6, 2.6), (1.8, 2.4), (-4.6, 1.9)]) {
        final e = ui.Offset((b + back + (flying ? -dx.abs() * 0.7 : dx)) * u, (fy + dy) * u);
        cv.drawPath(ui.Path()..moveTo((b + back) * u, fy * u)..quadraticBezierTo((b + back + dx * 0.5) * u, (fy + 0.1) * u, e.dx, e.dy), _pen(k, 1.35 * u));
        cv.drawPath(ui.Path()..moveTo(e.dx, e.dy)..quadraticBezierTo(e.dx + dx.sign * 1.1 * u, e.dy - 0.3 * u, e.dx + dx.sign * 1.5 * u, e.dy + 0.9 * u), _pen(const C3(0.03, 0.03, 0.035), 0.7 * u));
      }
    }
  });
  // body and neck in one flowing shape
  limb(c, [(-34 * u, -16 * u, 9 * u), (-22 * u, -20 * u, 25 * u), (-4 * u, -25.5 * u, 37 * u), (12 * u, -32 * u, 37 * u), (21 * u + (hx - 27 * u) * 0.5, -42 * u, 29 * u), (hx, hy + 1 * u, 27 * u)], _black, u,
      edge: 0.5, cols: 34, rows: 56, tint: (f, v, nx, ny) => plume(f, v, nx, ny, 19, 9));
  // head: a flat crown, running into the beak
  limb(c, [(hx - 15.5 * u, hy + 5 * u, 1 * u), (hx - 13.5 * u, hy + 4 * u, 15 * u), (hx - 8 * u, hy + 1.6 * u, 26.5 * u), (hx + 3 * u, hy - 0.5 * u, 28.5 * u), (hx + 9.5 * u, hy + 0.5 * u, 22.5 * u), (hx + 14 * u, hy + 1.8 * u, 14 * u)], _black, u,
      edge: 0, cols: 26, rows: 26, tint: (f, v, nx, ny) => plume(f, v, nx, ny, 13, 11));
  on((cv) {
    // beak: upper half bent over the lower one
    final open = mouth * 6.5 * u, lift = mouth * 1.6 * u;
    final low = ui.Path()
      ..moveTo(hx + 11 * u, hy + 4.5 * u)
      ..cubicTo(hx + 20 * u, hy + 5 * u + open * 0.4, hx + 28 * u, hy + 5 * u + open * 0.9, hx + 33 * u, hy + 5.2 * u + open)
      ..cubicTo(hx + 27 * u, hy + 8.4 * u + open * 0.9, hx + 18 * u, hy + 9.2 * u + open * 0.4, hx + 11 * u, hy + 8.4 * u)
      ..close();
    if (mouth > 0.05) {
      cv.drawPath(ui.Path()..moveTo(hx + 11 * u, hy + 3 * u)..lineTo(hx + 30 * u, hy + 3.6 * u - lift)..lineTo(hx + 30 * u, hy + 5.4 * u + open)..lineTo(hx + 11 * u, hy + 6 * u)..close(), _fill(const C3(0.24, 0.06, 0.07)));
      cv.drawPath(ui.Path()..moveTo(hx + 12 * u, hy + 5 * u)..quadraticBezierTo(hx + 20 * u, hy + 4 * u + open * 0.4, hx + 26 * u, hy + 4.6 * u + open * 0.75), _pen(const C3(0.42, 0.16, 0.17), 1.5 * u));
    }
    cv.drawPath(low, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(0, hy + 4 * u), ui.Offset(0, hy + 9 * u + open), [_col(const C3(0.17, 0.165, 0.18)), _col(const C3(0.045, 0.045, 0.055))]));
    final top = ui.Path()
      ..moveTo(hx + 10 * u, hy - 5.6 * u)
      ..cubicTo(hx + 19 * u, hy - 6.4 * u - lift, hx + 30 * u, hy - 3.4 * u - lift, hx + 36.5 * u, hy + 5.6 * u - lift)
      ..cubicTo(hx + 33 * u, hy + 4.4 * u - lift, hx + 24 * u, hy + 4.6 * u - lift * 0.8, hx + 11 * u, hy + 5 * u)
      ..close();
    cv.drawPath(top, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(0, hy - 6 * u), ui.Offset(0, hy + 5 * u), [_col(const C3(0.3, 0.3, 0.33)), _col(const C3(0.12, 0.12, 0.14)), _col(const C3(0.05, 0.05, 0.06))], const [0, 0.4, 1]));
    cv.drawPath(top, _pen(const C3(0.015, 0.015, 0.02), 0.35 * u, 0.8));
    cv.drawPath(ui.Path()..moveTo(hx + 15 * u, hy - 4.4 * u - lift * 0.4)..cubicTo(hx + 22 * u, hy - 4.2 * u - lift, hx + 29 * u, hy - 1.6 * u - lift, hx + 33 * u, hy + 2.2 * u - lift), _pen(const C3(0.75, 0.77, 0.82), 0.8 * u, 0.42));
    // bristles over the nostril
    for (var i = 0; i < 9; i++) {
      final y0 = hy + (-4.8 + i * 0.75) * u;
      cv.drawPath(ui.Path()..moveTo(hx + 9.5 * u, y0)..quadraticBezierTo(hx + 14 * u, y0 - 0.3 * u, hx + (18.5 - (i % 3)) * u, y0 + (1.1 - i * 0.12) * u), _pen(const C3(0.03, 0.03, 0.04), 0.5 * u, 0.9));
    }
    // the eye
    final e = ui.Offset(hx + 5.6 * u, hy - 2.6 * u), er = 3.5 * u;
    if (silver) cv.drawCircle(e, 8 * u, ui.Paint()..shader = ui.Gradient.radial(e, 8 * u, [_col(const C3(0.8, 0.9, 1), 0.42), _col(const C3(0.8, 0.9, 1), 0)]));
    cv.drawCircle(e, er * 1.28, _fill(const C3(0.012, 0.012, 0.018)));
    if (blink < 0.6) {
      cv.save();
      cv.clipRect(ui.Rect.fromLTRB(e.dx - er * 2, e.dy - er * (1.05 - 1.6 * blink), e.dx + er * 2, e.dy + er * 2));
      cv.drawCircle(e, er, ui.Paint()..shader = ui.Gradient.radial(e.translate(0, er * 0.3), er * 1.2, silver ? [_col(const C3(0.98, 1, 1)), _col(const C3(0.72, 0.79, 0.86)), _col(const C3(0.33, 0.38, 0.45))] : [_col(const C3(0.4, 0.27, 0.16)), _col(const C3(0.24, 0.14, 0.08)), _col(const C3(0.08, 0.04, 0.03))], const [0, 0.62, 1]));
      cv.drawCircle(e, er * 0.5, _fill(const C3(0.01, 0.01, 0.015)));
      cv.drawCircle(e.translate(-er * 0.32, -er * 0.38), er * 0.22, _fill(const C3(1, 1, 1), 0.95));
      cv.restore();
    } else {
      cv.drawCircle(e, er, _fill(const C3(0.13, 0.13, 0.16)));
      cv.drawPath(ui.Path()..moveTo(e.dx - er, e.dy + er * 0.1)..quadraticBezierTo(e.dx, e.dy + er * 0.6, e.dx + er, e.dy + er * 0.1), _pen(const C3(0.02, 0.02, 0.03), 0.6 * u));
    }
    cv.drawPath(ui.Path()..moveTo(e.dx - er * 1.35, e.dy - er * 0.5)..quadraticBezierTo(e.dx, e.dy - er * 1.6, e.dx + er * 1.45, e.dy - er * 0.35), _pen(const C3(0.02, 0.02, 0.03), 1.1 * u));

    if (flying) {
      _spread(cv, 3 * u, -36 * u, flap, u, 0.55, 1);
      return;
    }
    // the folded wing: long feathers first, then the rows that cover them
    for (var i = 0; i < 7; i++) {
      _feather(cv, (-4 - i * 1.2) * u, (-19 - i * 1.6) * u, math.pi - 0.17 + i * 0.012, (45 - i * 3.6) * u, 5.4 * u, 0.25 + i * 0.09, u);
    }
    for (final (n, x0, y0, len, w, l) in const [(7, -9.0, -21.0, 20.0, 6.0, 0.55), (7, -2.0, -23.0, 14.0, 6.0, 0.7), (6, 5.0, -25.0, 10.0, 5.6, 0.85), (5, 11.0, -28.0, 7.5, 5.0, 1.0)]) {
      for (var i = 0; i < n; i++) {
        final q = i / (n - 1);
        _feather(cv, (x0 + 1.5 * q) * u, (y0 - 12.5 * q * (n / 7)) * u, math.pi - 0.24 + 0.1 * q, len * u, w * u, l * (0.45 + 0.55 * q), u);
      }
    }
  });
  c.restore();
}

/// An open wing from the shoulder ([x], [y]); [flap] up (+) or down (-).
void _spread(ui.Canvas cv, double x, double y, double flap, double u, double light, double size) {
  cv.save();
  cv.translate(x, y);
  // the arm rises first, the tips follow
  final arm = -0.35 - flap * 1.15, wx = -math.cos(arm) * 17 * u * size, wy = math.sin(arm) * 17 * u * size, hand = arm - 0.25 - flap * 0.35;
  for (var i = 0; i < 9; i++) {
    final q = i / 8, a = math.pi - (_mix(hand + 1.0, hand - 0.12, q)) * -1 - 0.0;
    _feather(cv, wx * (0.92 + 0.08 * q), wy * (0.92 + 0.08 * q), a, _mix(33, 47, math.sin(q * 2.2)) * u * size, 6 * u, light * (0.4 + 0.5 * q), u);
  }
  for (var i = 0; i < 8; i++) {
    final q = i / 7;
    _feather(cv, wx * (1 - q * 0.95), wy * (1 - q * 0.95), math.pi + _mix(arm + 1.05, 0.35, q), (30 - 3 * q) * u * size, 6.4 * u, light * 0.7, u);
  }
  for (final (n, l, w, b) in const [(8, 17.0, 6.0, 0.85), (8, 10.0, 5.4, 1.15)]) {
    for (var i = 0; i < n; i++) {
      final q = i / (n - 1);
      _feather(cv, wx * (1.05 - q * 1.05), wy * (1.05 - q * 1.05) - 1 * u, math.pi + _mix(arm + 0.75, 0.4, q), l * u * size, w * u, light * b, u);
    }
  }
  cv.restore();
}
