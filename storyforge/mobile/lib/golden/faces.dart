// Natural heads. The face is modelled as relief: forehead, eye sockets, nose,
// cheeks, lips and chin have height, and the light of the place falls on them.
// Eyes have lids, an iris and a wet shine; brows and moustache are hair; lips
// have two halves and teeth behind them. Head turns move everything round the
// skull instead of sliding a flat drawing.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'arms.dart' show Pt;
import 'art.dart';
import 'cx.dart';
import 'wardrobe.dart';

/// Size of the head and where its middle is, in % of the height above the feet.
double headSize(String body) => body == 'bala' ? 14.0 : body == 'murugan' ? 13.2 : 13.6;
const headUp = 79.2;

/// How low the eyes sit: a little below the middle, as in a child's face.
const _eyeY = 0.2;

/// One eye shut for a wink (0..1), on the left of the picture.
double winkLeft = 0;

double _sin(double x) => math.sin(x);
double _cos(double x) => math.cos(x);
double _mix(double a, double b, double q) => a + (b - a) * q;
double _g(double d, double s) => math.exp(-d * d / (2 * s * s));
C3 _blend(C3 a, C3 b, double q) => C3(_mix(a.r, b.r, q), _mix(a.g, b.g, q), _mix(a.b, b.b, q));
ui.Color _col(C3 k, [double a = 1]) => col(k.r.clamp(0.0, 1.0), k.g.clamp(0.0, 1.0), k.b.clamp(0.0, 1.0), a.clamp(0.0, 1.0));
ui.Paint _fill(C3 k, [double a = 1]) => ui.Paint()..color = _col(k, a);
ui.Paint _soft(C3 k, double a, double blur) => ui.Paint()
  ..color = _col(k, a)
  ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, blur);
ui.Paint _pen(C3 k, double w, [double a = 1]) => ui.Paint()
  ..style = ui.PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = ui.StrokeCap.round
  ..strokeJoin = ui.StrokeJoin.round
  ..color = _col(k, a);
void _on(Cx c, void Function(ui.Canvas cv) draw) {
  c.cv.save();
  c.cv.transform(c.ctm.m4());
  draw(c.cv);
  c.cv.restore();
}

class _Kind {
  final double wide, taper, eye, eyeHigh, nose, lip, mouth, cheek, old;
  final bool lashes, stubble;
  const _Kind(this.wide, this.taper, this.eye, this.eyeHigh, this.nose, this.lip, this.mouth, this.cheek, this.old, {this.lashes = false, this.stubble = false});
}

_Kind _kind(CharLook lk) {
  final old = lk.hair.r + lk.hair.g + lk.hair.b > 1.8;
  final k = switch (lk.body) {
    'malli' => const _Kind(0.8, 0.02, 0.224, 0.2, 0.92, 0.72, 0.235, 1.2, 0, lashes: true),
    'bala' => const _Kind(0.83, 0.075, 0.216, 0.2, 1.08, 0.62, 0.235, 1.5, 0),
    'grandma' => _Kind(0.8, 0.03, 0.2, 0.172, 1.0, 0.68, 0.235, 1.15, old ? 1 : 0.1, lashes: true),
    _ => const _Kind(0.9, 0.02, 0.196, 0.172, 1.14, 0.66, 0.245, 1.1, 0.1, stubble: true),
  };
  final w = const {'oval': 0.94, 'wide': 1.06}[lk.faceShape] ?? 1.0, e = const {'big': 1.13, 'small': 0.88}[lk.eyes] ?? 1.0;
  return _Kind(k.wide * w, k.taper - (lk.faceShape == 'oval' ? 0.03 : 0), k.eye * e, k.eyeHigh * e * (lk.eyes == 'almond' ? 0.84 : 1), k.nose, k.lip, k.mouth, k.cheek, k.old, lashes: k.lashes, stubble: k.stubble);
}

/// Half the width of the head at height [y] (in head sizes, -1.1 crown .. 1.12 chin).
double _half(_Kind k, double y) {
  if (y < 0.08) return k.wide * math.sqrt(math.max(0, 1 - math.pow((y - 0.08) / 1.18, 2)));
  // full soft cheeks, then quickly in to a small round chin
  final t = math.min(1.0, (y - 0.08) / 1.04);
  return (k.wide + k.taper * _g(y - 0.52, 0.2)) * math.pow(math.max(0, 1 - math.pow(t, 2.9)), 0.56);
}

/// A place on the turned face: [x] as seen from straight ahead.
double _turned(double x, double turn) => _sin(math.asin((x / 0.98).clamp(-1.0, 1.0)) + turn * 0.3) * 0.98;
double _straight(double x, double turn) => _sin(math.asin((x / 0.98).clamp(-1.0, 1.0)) - turn * 0.3) * 0.98;

/// The height of the face at ([x], [y]): what sticks out and what lies deep.
double _relief(_Kind k, double x, double y, double smile) {
  final a = x.abs();
  var h = -0.05 * _g(a - 0.38, 0.19) * _g(y - _eyeY, 0.13); // eye sockets
  h += 0.014 * _g(a - 0.35, 0.2) * _g(y + 0.12, 0.08); // brows
  // the nose: a soft bridge, a round ball and two small wings
  h += 0.02 * k.nose * _g(x, 0.08) * _g(y - 0.28, 0.13);
  // cheeks, higher and rounder with a smile
  h += (0.05 + 0.035 * smile) * k.cheek * _g(a - 0.45, 0.18) * _g(y - (0.58 - 0.05 * smile), 0.15);
  h += 0.022 * _g(x, 0.17) * _g(y - 1.0, 0.1);
  if (k.old > 0.5) {
    for (final q in const [-0.3, -0.39, -0.48]) {
      h -= 0.003 * _g(y - q - 0.012 * _cos(x * 7), 0.024) * _g(x, 0.34);
    }
    h -= 0.008 * _g(a - 0.42, 0.13) * _g(y - 0.4, 0.03); // under the eyes
  }
  return h;
}

class _Relief {
  final Float32List n; // nx, ny, depth, red, beard per point
  final int cols, rows;
  _Relief(this.n, this.cols, this.rows);
}

final Map<String, _Relief> _known = {};

double _yOf(double v) => 0.01 - 1.11 * _cos(math.pi * v.clamp(0.0, 1.0));

_Relief _modelled(_Kind k, String key, double turn, double smile, int cols, int rows) {
  final id = '$key|${(turn * 12).round()}|${(smile * 3).round()}|$cols';
  final hit = _known[id];
  if (hit != null) return hit;
  if (_known.length > 160) _known.clear();
  final n = Float32List((cols + 1) * (rows + 1) * 5);
  final tn = (turn * 12).round() / 12, sm = (smile * 3).round() / 3;
  var i = 0;
  for (var j = 0; j <= rows; j++) {
    final y = _yOf(j / rows), w = _half(k, y);
    for (var q = 0; q <= cols; q++, i += 5) {
      final x = (q / cols * 2 - 1) * w;
      double at(double px, double py) => _relief(k, _straight(px, tn), py, sm);
      const e = 0.014;
      final h = at(x, y), dx = (at(x + e, y) - at(x - e, y)) / (2 * e), dy = (at(x, y + e) - at(x, y - e)) / (2 * e);
      final s = w < 0.02 ? 0.0 : x / w, xs = _straight(x, tn), a = xs.abs();
      n[i] = s * s.abs().clamp(0.4, 1.0) * 0.8 - dx * 0.85;
      n[i + 1] = (y < 0 ? y * 0.55 : y * 0.42) - dy * 0.85;
      n[i + 2] = math.min(0.0, h) * 2.6 - (k.stubble ? 0 : 0.3 * _g(y + 0.72, 0.17)); // deep places and under the hair
      n[i + 3] = 1.3 * _g(a - 0.5, 0.2) * _g(y - 0.53, 0.17) + 0.9 * _g(xs, 0.13) * _g(y - 0.52, 0.08) + 0.5 * _g(xs, 0.2) * _g(y - 1.0, 0.1);
      n[i + 4] = k.stubble ? (_g(math.max(0, 0.74 - y), 0.1) * (1 - 0.8 * _g(xs, 0.17) * _g(y - 0.76, 0.05)) + 0.8 * _g(xs, 0.2) * _g(y - 0.64, 0.04)) : 0;
    }
  }
  return _known[id] = _Relief(n, cols, rows);
}

void _skinMesh(Cx c, C3 skin, _Relief m, Pt Function(double f, double v) at, C3 line, double r) {
  final byRow = <int, C3>{};
  sheet(c, at, (f, v) {
    final j = (v * m.rows).round(), q = (f * m.cols).round(), i = (j * (m.cols + 1) + q) * 5, n = m.n;
    byRow.clear();
    final red = n[i + 3], beard = n[i + 4];
    var k = C3(skin.r * (1 + 0.1 * red), skin.g * (1 - 0.1 * red), skin.b * (1 - 0.1 * red));
    if (beard > 0.02) k = _blend(k, C3(skin.r * 0.62, skin.g * 0.68, skin.b * 0.78), beard * 0.16);
    final l = lit(c, k, n[i], n[i + 1], shine: 0.12, dark: 0.5), d = 1 + n[i + 2];
    return _glow(l, k, d);
  }, cols: m.cols, rows: m.rows, edge: r * 0.011, line: line);
}

/// Light goes into skin and comes out warm: shadows turn red-brown, not grey.
C3 _glow(C3 l, C3 k, double d) {
  final q = (l.r / math.max(0.01, k.r)).clamp(0.2, 1.0) * d.clamp(0.3, 1.0);
  return C3(l.r * math.min(1, d + 0.05), l.g * d * math.pow(q, 0.1), l.b * d * math.pow(q, 0.22));
}

// ------------------------------------------------------------------ parts

void _ear(ui.Canvas cv, double x, double y, double r, double s, C3 skin, double narrow) {
  cv.save();
  cv.translate(x, y);
  cv.scale(s * narrow, 1);
  final p = ui.Path()
    ..moveTo(-0.06 * r, -0.17 * r)
    ..cubicTo(0.02 * r, -0.33 * r, 0.2 * r, -0.3 * r, 0.2 * r, -0.1 * r)
    ..cubicTo(0.2 * r, 0.04 * r, 0.13 * r, 0.08 * r, 0.11 * r, 0.17 * r)
    ..cubicTo(0.09 * r, 0.27 * r, -0.02 * r, 0.29 * r, -0.06 * r, 0.19 * r)
    ..close();
  cv.drawPath(p, _pen(skin * 0.42, r * 0.035));
  cv.drawPath(p, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(-0.05 * r, 0), ui.Offset(0.2 * r, 0), [_col(skin * 0.62), _col(C3(skin.r * 1.04, skin.g * 0.93, skin.b * 0.9))]));
  cv.drawPath(
      ui.Path()
        ..moveTo(-0.01 * r, -0.16 * r)
        ..cubicTo(0.06 * r, -0.25 * r, 0.15 * r, -0.2 * r, 0.145 * r, -0.08 * r)
        ..cubicTo(0.14 * r, 0.02 * r, 0.07 * r, 0.05 * r, 0.06 * r, 0.13 * r),
      _pen(skin * 0.5, r * 0.026, 0.75));
  cv.drawPath(
      ui.Path()
        ..moveTo(0.02 * r, -0.08 * r)
        ..cubicTo(0.08 * r, -0.1 * r, 0.1 * r, -0.02 * r, 0.04 * r, 0.05 * r)
        ..cubicTo(0.0, 0.07 * r, -0.03 * r, 0.02 * r, 0.02 * r, -0.08 * r),
      _fill(skin * 0.42, 0.8));
  cv.restore();
}

/// One eye in its opening. [hw], [hh]: half width and height; [s]: which side.
void _eye(ui.Canvas cv, double x, double y, double r, double s, _Kind k, C3 skin, double narrow, double open, double tilt, Look look, {double squint = 0, double gold = 0}) {
  final hw = k.eye * r, hh = k.eyeHigh * r;
  cv.save();
  cv.translate(x, y);
  cv.scale(narrow, 1);
  final o = open.clamp(0.0, 1.35), shut = 0.78 * hh;
  final top = _mix(shut, -1.32 * hh, o), bot = _mix(shut, 1.12 * hh * (1 - 0.36 * squint), math.min(1, o * 1.6));
  // inner corner lower and pointed, outer corner a little higher
  final inn = ui.Offset(-s * hw * 0.98, 0.3 * hh), out = ui.Offset(s * hw * 1.02, 0.0);
  final t1 = tilt > 0 ? tilt * hh * 0.9 : 0.0, t2 = tilt < 0 ? -tilt * hh * 0.8 : 0.0; // angry: inside down; sad: outside down
  ui.Path upper([double up = 0]) => ui.Path()
    ..moveTo(inn.dx, inn.dy - up * 0.3)
    ..cubicTo(-s * hw * 0.74, top + t1 - up, s * hw * 0.62, top + t2 * 0.5 - up, out.dx, out.dy + t2 * 0.4 - up * 0.4);
  final hole = upper()..cubicTo(s * hw * 0.74, bot * 1.08, -s * hw * 0.72, bot * 1.14, inn.dx, inn.dy);
  if (o > 0.08) {
    cv.save();
    cv.clipPath(hole..close());
    cv.drawRect(ui.Rect.fromCenter(center: ui.Offset.zero, width: hw * 2.4, height: hh * 3.4),
        ui.Paint()..shader = ui.Gradient.linear(ui.Offset(0, top), ui.Offset(0, bot), [_col(const C3(0.74, 0.71, 0.7)), _col(const C3(0.99, 0.98, 0.96)), _col(const C3(0.97, 0.95, 0.93))], const [0, 0.38, 1]));
    for (final e in [inn, out]) {
      cv.drawCircle(e, hw * 0.42, ui.Paint()..shader = ui.Gradient.radial(e, hw * 0.42, [_col(const C3(0.8, 0.52, 0.48), 0.25), _col(const C3(0.72, 0.42, 0.38), 0)]));
    }
    final ir = math.min(hh * 0.84, hw * 0.68) * (open > 1.1 ? 0.88 : 1), ic = ui.Offset((look.$1 * 0.27).clamp(-0.3, 0.3) * hw / narrow.clamp(0.8, 1.0), look.$2 * hh * 0.4 + hh * 0.02);
    cv.drawCircle(ic, ir * 1.03, _fill(const C3(0.06, 0.035, 0.025)));
    cv.drawCircle(ic, ir * 0.95, ui.Paint()..shader = ui.Gradient.radial(ic.translate(0, ir * 0.35), ir * 1.25, [_col(const C3(0.6, 0.35, 0.18)), _col(const C3(0.34, 0.17, 0.08)), _col(const C3(0.1, 0.05, 0.03))], const [0, 0.55, 1]));
    if (r > 40) {
      final rays = ui.Path();
      for (var i = 0; i < 26; i++) {
        final a = i * math.pi / 13 + 0.1 * _sin(i * 5.0), q = 0.86 - 0.12 * ((i * 7) % 3) / 2;
        rays..moveTo(ic.dx + _cos(a) * ir * 0.54, ic.dy + _sin(a) * ir * 0.54)..lineTo(ic.dx + _cos(a) * ir * q, ic.dy + _sin(a) * ir * q);
      }
      cv.drawPath(rays, _pen(const C3(0.66, 0.42, 0.2), ir * 0.035, 0.3));
    }
    cv.drawCircle(ic, ir * 0.52, _fill(const C3(0.015, 0.01, 0.01)));
    if (gold > 0) {
      cv.drawCircle(ic, ir, ui.Paint()..shader = ui.Gradient.radial(ic, ir, [_col(const C3(1, 1, 0.8), gold), _col(const C3(1, 0.8, 0.22), gold), _col(const C3(0.8, 0.45, 0.05), gold)], const [0, 0.55, 1]));
    }
    // the shadow of the lid and its lashes
    cv.drawPath(upper(), _soft(const C3(0.07, 0.03, 0.02), 0.5, hh * 0.12)..style = ui.PaintingStyle.stroke..strokeWidth = hh * 0.3);
    // the wet shine: a window, and a glimmer below
    cv.drawOval(ui.Rect.fromCenter(center: ic.translate(-ir * 0.32, -ir * 0.36), width: ir * 0.44, height: ir * 0.42), _fill(const C3(1, 1, 1), 0.95));
    cv.drawOval(ui.Rect.fromCenter(center: ic.translate(ir * 0.36, ir * 0.4), width: ir * 0.2, height: ir * 0.17), _fill(const C3(1, 0.98, 0.94), 0.55));
    cv.drawPath(ui.Path()..moveTo(-s * hw * 0.7, bot * 0.72)..quadraticBezierTo(0, bot * 1.0, s * hw * 0.7, bot * 0.62), _pen(const C3(1, 0.95, 0.92), hh * 0.07, 0.5));
    // the pink corner by the nose
    cv.drawOval(ui.Rect.fromCenter(center: inn.translate(s * hw * 0.09, 0), width: hw * 0.13, height: hh * 0.16), _fill(const C3(0.86, 0.62, 0.57), 0.6));
    cv.restore();
    if (gold > 0) cv.drawCircle(ic, r * 0.4, ui.Paint()..shader = ui.Gradient.radial(ic, r * 0.4, [_col(const C3(1, 0.8, 0.3), 0.5 * gold), _col(const C3(1, 0.8, 0.3), 0)]));
    // the lower lid: a soft edge with a little light under it
    cv.drawPath(ui.Path()..moveTo(inn.dx, inn.dy)..cubicTo(-s * hw * 0.72, bot * 1.14, s * hw * 0.74, bot * 1.08, out.dx, out.dy), _pen(skin * 0.3, hh * 0.06, 0.75));
    cv.drawPath(ui.Path()..moveTo(-s * hw * 0.75, bot * 0.95)..quadraticBezierTo(0, bot * 1.42, s * hw * 0.8, bot * 0.75), _pen(C3(math.min(1, skin.r * 1.3), math.min(1, skin.g * 1.25), math.min(1, skin.b * 1.2)), hh * 0.09, 0.32));
  }
  // the edge of the upper lid, thickest towards the outside
  const liner = C3(0.055, 0.03, 0.025);
  final thick = hh * (k.lashes ? 0.24 : 0.15) * (o < 0.2 ? 1.1 : 1), edge = upper();
  edge.cubicTo(s * hw * 0.7, top + t2 * 0.5 - thick * 1.5, -s * hw * 0.72, top + t1 - thick * 0.9, inn.dx, inn.dy);
  cv.drawPath(edge..close(), _fill(liner, 0.95));
  // the fold above, where the lid goes in
  cv.drawPath(upper(hh * (0.3 + 0.1 * o)), _pen(skin * 0.45, hh * 0.05, o < 0.2 ? 0.0 : 0.45));
  if (k.lashes) {
    final lash = ui.Path();
    for (var i = 0; i < 7; i++) {
      final q = 0.6 + i * 0.062, v = 1 - q, px = v * v * v * inn.dx - 3 * v * v * q * s * hw * 0.74 + 3 * v * q * q * s * hw * 0.62 + q * q * q * out.dx;
      final py = v * v * v * inn.dy + 3 * v * v * q * (top + t1) + 3 * v * q * q * (top + t2 * 0.5) + q * q * q * out.dy;
      final l = hh * (0.3 + 0.045 * i), a = _mix(0.15, 0.95, q);
      final dy = o < 0.2 ? 0.75 : -0.8;
      lash
        ..moveTo(px - s * hh * 0.045, py)
        ..quadraticBezierTo(px + s * l * a * 0.5, py + dy * l * 0.35, px + s * l * a, py + dy * l * (1.1 - a * 0.6))
        ..quadraticBezierTo(px + s * l * a * 0.6, py + dy * l * 0.2, px + s * hh * 0.045, py)
        ..close();
    }
    cv.drawPath(lash, _fill(liner));
  }
  cv.restore();
}

/// A brow of single hairs. [lift] up, [tilt] inner end down (angry) or up (sad).
void _brow(ui.Canvas cv, Pt Function(double x, double y) at, double r, double s, C3 hair, double thick, double lift, double tilt) {
  Pt mid(double q) {
    final x = _mix(0.165, 0.66, q);
    return at(s * x, -0.135 - 0.05 * _sin(math.pi * math.min(1, q * 1.05)) + 0.09 * math.pow(q, 3) - lift + tilt * (0.5 - q) * 0.24);
  }

  double wide(double q) => 0.054 * thick * r * (q < 0.06 ? 0.75 + 4.2 * q : q < 0.35 ? 1 : 1 - math.pow((q - 0.35) / 0.65, 1.5) * 0.9);
  final light = hair.r + hair.g + hair.b > 1.8, base = light ? const C3(0.52, 0.5, 0.48) : const C3(0.075, 0.045, 0.035);
  final body = ui.Path();
  for (var i = 0; i <= 14; i++) {
    final p = mid(i / 14);
    i == 0 ? body.moveTo(p.$1, p.$2 - wide(0)) : body.lineTo(p.$1, p.$2 - wide(i / 14));
  }
  for (var i = 14; i >= 0; i--) {
    final p = mid(i / 14);
    body.lineTo(p.$1, p.$2 + wide(i / 14));
  }
  cv.drawPath(body..close(), _soft(base, light ? 0.85 : 0.94, r * 0.006));
  final hairs = ui.Path();
  for (var i = 0; i < 34; i++) {
    final q = i / 34, p = mid(q), e = mid(math.min(1, q + 0.13)), w = wide(q), o = (((i * 7) % 5) / 4 - 0.5) * 1.5 * w, up = (1 - q) * 0.03 * r;
    hairs
      ..moveTo(p.$1, p.$2 + o + w * 0.35)
      ..quadraticBezierTo((p.$1 + e.$1) / 2, (p.$2 + e.$2) / 2 + o * 0.7 - up * 0.5, e.$1, e.$2 + o * 0.4 - up);
  }
  cv.drawPath(hairs, _pen(light ? base * 1.25 : C3(base.r + 0.12, base.g + 0.09, base.b + 0.07), r * 0.007, 0.5));
}

void _mouthFront(ui.Canvas cv, Pt Function(double x, double y) at, double r, _Kind k, C3 skin, double open, String expr) {
  final rd = mouthRound.clamp(0.0, 1.0), wd = mouthWide.clamp(0.0, 1.0), talking = open > 0.04, m = talking ? open : 0.0;
  final (cl, cr_) = switch (expr) { 'smile' => (-0.062, -0.062), 'smug' => (-0.004, -0.044), 'worried' => (0.026, 0.026), 'angry' => (0.022, 0.022), 'dazed' => (0.012, 0.02), 'confused' => (0.02, -0.014), 'surprised' => (0.006, 0.006), _ => (-0.024, -0.024) };
  final w = k.mouth * (expr == 'smile' ? 1.22 : expr == 'surprised' ? 0.86 : expr == 'angry' ? 0.94 : 1) * (1 + (talking ? 0.16 * wd - 0.36 * rd : 0));
  const y0 = 0.76;
  final drop = talking ? 0.02 + m * (0.17 - 0.06 * wd + 0.03 * rd) : 0.0;
  final up = drop * 0.28, dn = drop * 0.95;
  final lip = _blend(skin, const C3(0.7, 0.3, 0.27), k.lashes ? 0.55 : 0.4);
  ui.Offset p(double x, double y) {
    final q = at(x, y);
    return ui.Offset(q.$1, q.$2);
  }

  final a = p(-w, y0 + cl), b = p(w, y0 + cr_);
  final sag = expr == 'smile' ? 0.026 : expr == 'worried' || expr == 'angry' ? -0.018 : 0.016;
  // the line where the lips meet, or the two edges of the open mouth
  final u1 = p(-w * 0.5, y0 - up * 1.35 + sag), u2 = p(w * 0.5, y0 - up * 1.35 + sag), um = p(0, y0 - up + sag + 0.006);
  final d1 = p(-w * 0.62, y0 + dn * 1.3 + sag), d2 = p(w * 0.62, y0 + dn * 1.3 + sag);
  final th = 0.042 * k.lip * (1 - 0.25 * wd), tl = 0.092 * k.lip * (1 - 0.15 * m);
  final topLip = ui.Path()
    ..moveTo(a.dx, a.dy)
    ..cubicTo(p(-w * 0.6, y0 - up - th * 0.55 + cl * 0.4).dx, p(-w * 0.6, y0 - up - th * 0.55 + cl * 0.4).dy, p(-w * 0.34, y0 - up - th * 1.25).dx, p(-w * 0.34, y0 - up - th * 1.25).dy, p(-w * 0.2, y0 - up - th * 1.2).dx, p(-w * 0.2, y0 - up - th * 1.2).dy)
    ..quadraticBezierTo(p(-w * 0.07, y0 - up - th * 1.1).dx, p(0, y0 - up - th * 1.1).dy, p(0, y0 - up - th * 0.86).dx, p(0, y0 - up - th * 0.86).dy)
    ..quadraticBezierTo(p(w * 0.07, y0 - up - th * 1.1).dx, p(0, y0 - up - th * 1.1).dy, p(w * 0.2, y0 - up - th * 1.2).dx, p(w * 0.2, y0 - up - th * 1.2).dy)
    ..cubicTo(p(w * 0.34, y0 - up - th * 1.25).dx, p(w * 0.34, y0 - up - th * 1.25).dy, p(w * 0.6, y0 - up - th * 0.55 + cr_ * 0.4).dx, p(w * 0.6, y0 - up - th * 0.55 + cr_ * 0.4).dy, b.dx, b.dy)
    ..quadraticBezierTo(u2.dx, u2.dy, um.dx, um.dy)
    ..quadraticBezierTo(u1.dx, u1.dy, a.dx, a.dy)
    ..close();
  final low = y0 + dn + sag;
  final botLip = ui.Path()
    ..moveTo(a.dx, a.dy)
    ..cubicTo(d1.dx, d1.dy, d2.dx, d2.dy, b.dx, b.dy)
    ..cubicTo(p(w * 0.6, low + tl * 1.35).dx, p(w * 0.6, low + tl * 1.35).dy, p(-w * 0.6, low + tl * 1.35).dx, p(-w * 0.6, low + tl * 1.35).dy, a.dx, a.dy)
    ..close();
  if (talking) {
    final hole = ui.Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(u1.dx, u1.dy, um.dx, um.dy)
      ..quadraticBezierTo(u2.dx, u2.dy, b.dx, b.dy)
      ..cubicTo(d2.dx, d2.dy, d1.dx, d1.dy, a.dx, a.dy)
      ..close();
    cv.drawPath(hole, _fill(const C3(0.13, 0.03, 0.035)));
    cv.save();
    cv.clipPath(hole);
    if (m > 0.35 && rd < 0.6) {
      final t = p(0, low - 0.012);
      cv.drawOval(ui.Rect.fromCenter(center: t, width: w * r * 1.15, height: drop * r * 0.85), ui.Paint()..shader = ui.Gradient.linear(t.translate(0, -drop * r * 0.4), t.translate(0, drop * r * 0.4), [_col(const C3(0.66, 0.27, 0.27)), _col(const C3(0.45, 0.14, 0.15))]));
    }
    if (m > 0.12 || wd > 0.3) {
      // the upper teeth: a row in a bow, darker to the sides
      final t = p(0, y0 - up * 0.7 + sag), hh = (0.03 + 0.034 * m + 0.02 * wd) * r, ww = w * r * 1.5;
      final row = ui.Path()
        ..moveTo(t.dx - ww / 2, t.dy - hh * 2)
        ..lineTo(t.dx - ww / 2, t.dy)
        ..quadraticBezierTo(t.dx, t.dy + hh * 1.7, t.dx + ww / 2, t.dy)
        ..lineTo(t.dx + ww / 2, t.dy - hh * 2)
        ..close();
      cv.drawPath(row, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(t.dx - ww / 2, 0), ui.Offset(t.dx + ww / 2, 0), [_col(const C3(0.55, 0.5, 0.46)), _col(const C3(0.95, 0.92, 0.87)), _col(const C3(0.95, 0.92, 0.87)), _col(const C3(0.55, 0.5, 0.46))], const [0, 0.3, 0.7, 1]));
      for (var i = -3; i <= 3; i++) {
        cv.drawLine(ui.Offset(t.dx + i * ww * 0.115, t.dy - hh), ui.Offset(t.dx + i * ww * 0.115, t.dy + hh * 0.75), _pen(const C3(0.7, 0.64, 0.6), r * 0.005, 0.2));
      }
      cv.drawRect(ui.Rect.fromLTRB(t.dx - ww, t.dy - hh * 2, t.dx + ww, t.dy - hh * 0.1), _soft(const C3(0.1, 0.02, 0.02), 0.4, r * 0.015));
    }
    cv.restore();
  }
  final mid = p(0, low);
  cv.drawPath(botLip, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(0, mid.dy - 0.01 * r), ui.Offset(0, mid.dy + tl * r), [_col(lip * 0.82), _col(C3(math.min(1, lip.r * 1.12), lip.g * 1.05, lip.b * 1.05)), _col(lip * 0.8)], const [0, 0.5, 1]));
  cv.drawPath(topLip, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(0, p(0, y0 - up - th * 1.2).dy), ui.Offset(0, um.dy), [_col(lip * 0.88), _col(lip * 0.6)]));
  cv.drawOval(ui.Rect.fromCenter(center: p(-w * 0.16, low + tl * 0.42), width: w * r * 0.62, height: tl * r * 0.26), _soft(const C3(1, 0.86, 0.8), 0.24, r * 0.014));
  cv.drawOval(ui.Rect.fromCenter(center: p(0, low + tl * 1.5), width: w * r * 0.95, height: 0.035 * r), _soft(skin * 0.3, 0.3, r * 0.02));
  if (!talking) {
    cv.drawPath(ui.Path()..moveTo(a.dx, a.dy)..quadraticBezierTo(u1.dx, u1.dy, um.dx, um.dy)..quadraticBezierTo(u2.dx, u2.dy, b.dx, b.dy), _pen(lip * 0.42, r * 0.015, 0.8));
  }
  for (final (e, q) in [(a, -1.0), (b, 1.0)]) {
    cv.drawCircle(e.translate(q * r * 0.012, 0), r * 0.03, _soft(skin * 0.3, 0.5, r * 0.018));
  }
}

void _moustache(ui.Canvas cv, Pt Function(double x, double y) at, double r, C3 hair, double open) {
  final light = hair.r + hair.g + hair.b > 1.8, k = light ? const C3(0.62, 0.6, 0.58) : const C3(0.06, 0.042, 0.036);
  final y0 = 0.665 - open * 0.02;
  Pt mid(double s, double q) => at(s * _mix(-0.03, 0.37, q), y0 + 0.028 * _sin(math.pi * q) + 0.012 * q - 0.085 * math.pow(q, 5));
  double wide(double q) => r * (0.042 + 0.022 * _sin(math.pi * math.min(1, q * 1.3))) * (1 - math.pow(q, 3) * 0.94);
  for (final s in const [-1.0, 1.0]) {
    final p = ui.Path();
    for (var i = 0; i <= 16; i++) {
      final m = mid(s, i / 16);
      i == 0 ? p.moveTo(m.$1, m.$2 - wide(0)) : p.lineTo(m.$1, m.$2 - wide(i / 16));
    }
    for (var i = 16; i >= 0; i--) {
      final m = mid(s, i / 16);
      p.lineTo(m.$1, m.$2 + wide(i / 16));
    }
    cv.drawPath(p.shift(ui.Offset(0, r * 0.02)), _soft(const C3(0.1, 0.03, 0.02), 0.45, r * 0.02));
    cv.drawPath(p..close(), _fill(k));
    for (var g = 0; g < 3; g++) {
      final hairs = ui.Path();
      for (var i = g; i < 48; i += 3) {
        final q = i / 48, m = mid(s, q), e = mid(s, math.min(1, q + 0.15)), w = wide(q), o = ((i * 5) % 9) / 8 - 0.5;
        hairs..moveTo(m.$1, m.$2 - w * (0.95 - 0.5 * o))..quadraticBezierTo((m.$1 + e.$1) / 2, m.$2 + w * o, e.$1, e.$2 + wide(math.min(1, q + 0.15)) * (0.9 * o + 0.5));
      }
      final v = 0.03 + g * 0.055;
      cv.drawPath(hairs, _pen(light ? k * (1.1 + g * 0.12) : C3(k.r + v, k.g + v * 0.85, k.b + v * 0.75), r * 0.009, 0.8));
    }
  }
}

void _spectacles(ui.Canvas cv, double lx, double rx, double y, double r, double nl, double nr, C3 k, double wide, double earL, double earR) {
  final w = 0.285 * r, h = 0.285 * r;
  final l = ui.RRect.fromRectAndRadius(ui.Rect.fromCenter(center: ui.Offset(lx, y), width: w * 2 * nl, height: h * 2), ui.Radius.circular(h * 0.92));
  final q = ui.RRect.fromRectAndRadius(ui.Rect.fromCenter(center: ui.Offset(rx, y), width: w * 2 * nr, height: h * 2), ui.Radius.circular(h * 0.92));
  cv.drawLine(ui.Offset(lx - w * nl, y - h * 0.2), ui.Offset(earL, y - h * 0.32), _pen(k * 0.8, r * 0.032));
  cv.drawLine(ui.Offset(rx + w * nr, y - h * 0.2), ui.Offset(earR, y - h * 0.32), _pen(k * 0.8, r * 0.032));
  final bridge = ui.Path()..moveTo(lx + w * nl, y - h * 0.12)..quadraticBezierTo((lx + rx) / 2, y - h * 0.5, rx - w * nr, y - h * 0.12);
  for (final e in [l, q]) {
    cv.drawRRect(e.shift(ui.Offset(r * 0.015, r * 0.05)), _soft(const C3(0.12, 0.04, 0.02), 0.3, r * 0.022)..style = ui.PaintingStyle.stroke..strokeWidth = r * 0.045);
    cv.save();
    cv.clipRRect(e);
    cv.drawRRect(e, ui.Paint()..shader = ui.Gradient.linear(e.outerRect.topLeft, e.outerRect.bottomRight, [_col(const C3(0.85, 0.94, 1), 0.1), _col(const C3(0.85, 0.94, 1), 0.02), _col(const C3(0.85, 0.94, 1), 0.05)], const [0, 0.5, 1]));
    final b = e.outerRect;
    cv.drawPath(ui.Path()..moveTo(b.left + b.width * 0.12, b.top + b.height * 0.52)..lineTo(b.left + b.width * 0.42, b.top)..lineTo(b.left + b.width * 0.58, b.top)..lineTo(b.left + b.width * 0.2, b.top + b.height * 0.7)..close(), _fill(const C3(1, 1, 1), 0.13));
    cv.restore();
  }
  for (final (o, wd, kk) in [(0.0, wide, k * 0.55), (-r * 0.006, wide * 0.62, k), (-r * 0.012, wide * 0.2, C3(math.min(1, k.r * 1.6 + 0.2), math.min(1, k.g * 1.6 + 0.2), math.min(1, k.b * 1.6 + 0.2)))]) {
    final p = _pen(kk, wd * r);
    cv.drawRRect(l.shift(ui.Offset(o, o)), p);
    cv.drawRRect(q.shift(ui.Offset(o, o)), p);
    cv.drawPath(bridge.shift(ui.Offset(o, o)), p);
  }
}

// ------------------------------------------------------------------ whole heads

/// The neck from the chin into the clothes.
void neck(Cx c, CharLook lk, double x, double hy, double shy, double r, double u) {
  final w = switch (lk.body) { 'murugan' => 8.8, 'bala' => 7.6, 'grandma' => 7.2, _ => 6.8 };
  limb(c, [(x, hy + r * 0.7, w * u), (x, shy - 1.5 * u, w * u), (x, shy + 1.5 * u, (w + 1.6) * u), (x, shy + 4 * u, (w + 5) * u)], lk.skin, u, edge: 0.3);
  _on(c, (cv) => cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, hy + r * 1.13), width: w * u * 1.15, height: r * 0.34), _soft(lk.skin * 0.2, 0.5, r * 0.07)));
}

/// The face from the front, turned by [turn] (-1..1). The hair comes on top.
void headFront(Cx c, CharLook lk, double hx, double hy, double r, {double turn = 0, double mouth = 0, double blink = 0, String expr = 'smile', double t = 0, Look look = (0, 0), double swing = 0}) {
  final k = _kind(lk), skin = lk.skin, tn = turn.clamp(-1.0, 1.0), smile = expr == 'smile' ? 1.0 : expr == 'smug' ? 0.6 : 0.0;
  final px = c.ctm.det().abs(), big = r * math.sqrt(px) > 60;
  Pt at(double x, double y) => (hx + _turned(x, tn) * r, hy + y * r);
  _on(c, (cv) {
    for (final s in const [-1.0, 1.0]) {
      _ear(cv, hx + (s * _half(k, 0.3) * 0.96 - tn * 0.13) * r, hy + 0.32 * r, r * 1.06, s, skin, (1 - 0.5 * math.max(0, tn * s)).clamp(0.3, 1.0));
    }
  });
  final m = _modelled(k, '${lk.body}${lk.faceShape}${k.old}', tn, smile, big ? 44 : 22, big ? 48 : 26);
  _skinMesh(c, skin, m, (f, v) {
    final y = _yOf(v);
    return (hx + (f * 2 - 1) * _half(k, y) * r + (v <= 0 || v >= 1 ? 0 : 0), hy + y * r + (v < 0 ? -0.02 * r : v > 1 ? 0.02 * r : 0));
  }, skin * 0.5, r);
  if (expr == 'confused') look = (look.$1 * 0.5 - 0.3, -0.55);
  final wide = const {'surprised': 1.22, 'dazed': 0.62, 'angry': 0.84, 'blank': 0.92, 'smug': 0.72, 'confused': 1.02, 'worried': 1.0, 'smile': 0.95}[expr] ?? 1.0;
  final tilt = const {'angry': 1.0, 'worried': -0.85, 'surprised': -0.15}[expr] ?? 0.0;
  _on(c, (cv) {
    final whole = ui.Path();
    for (var i = 0; i <= 48; i++) {
      final q = i / 24, y = _yOf(q <= 1 ? q : 2 - q), x = hx + (q <= 1 ? 1 : -1) * _half(k, y) * r;
      i == 0 ? whole.moveTo(x, hy + y * r) : whole.lineTo(x, hy + y * r);
    }
    cv.save();
    cv.clipPath(whole..close());
    // folds beside the mouth, soft lines round old eyes
    for (final s in const [-1.0, 1.0]) {
      final deep = 0.18 * k.old, a = at(s * 0.19, 0.52), b = at(s * 0.33, 0.62), e = at(s * 0.35, 0.76);
      if (deep > 0.05) cv.drawPath(ui.Path()..moveTo(a.$1, a.$2)..quadraticBezierTo(b.$1, b.$2, e.$1, e.$2), _pen(skin * 0.3, r * 0.03, deep)..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, r * 0.014));
      if (k.old < 0.5) continue;
      for (var i = -1; i <= 1; i++) {
        final p = at(s * 0.63, 0.17 + i * 0.04), q = at(s * 0.74, 0.16 + i * 0.09);
        cv.drawLine(ui.Offset(p.$1, p.$2), ui.Offset(q.$1, q.$2), _pen(skin * 0.4, r * 0.012, 0.24));
      }
      final u = at(s * 0.26, 0.22), v = at(s * 0.42, 0.29), w = at(s * 0.57, 0.2);
      cv.drawPath(ui.Path()..moveTo(u.$1, u.$2)..quadraticBezierTo(v.$1, v.$2, w.$1, w.$2), _pen(skin * 0.4, r * 0.012, 0.0));
    }
    // the nose: a round ball between two small wings, shaded from below
    {
      final n = k.nose, m = at(0, 0.505), ball = ui.Offset(m.$1, m.$2), warm = C3(math.min(1, skin.r * 1.1), skin.g * 0.92, skin.b * 0.84), lx = (c.lightX * (c.ctm.det() < 0 ? -1 : 1)).clamp(-1.0, 1.0) * 0.035 * r;
      ui.Offset q(double x, double y) => ui.Offset(m.$1 + x * n * r, m.$2 + y * n * r);
      // its soft shadow on the lip
      cv.drawOval(ui.Rect.fromCenter(center: q(0, 0.105), width: 0.27 * n * r, height: 0.075 * n * r), _soft(skin * 0.3, 0.45, r * 0.022));
      for (final s in const [-1.0, 1.0]) {
        final w = q(s * 0.112, 0.032);
        cv.drawOval(ui.Rect.fromCenter(center: w, width: 0.125 * n * r, height: 0.125 * n * r), ui.Paint()..shader = ui.Gradient.radial(w.translate(lx * 0.6, -0.02 * n * r), 0.078 * n * r, [_col(warm), _col(warm * 0.93), _col(skin * 0.66)], const [0, 0.55, 1])..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, r * 0.006));
        cv.drawPath(ui.Path()..moveTo(q(s * 0.15, -0.035).dx, q(0, -0.035).dy)..cubicTo(q(s * 0.196, 0.01).dx, q(0, 0.0).dy, q(s * 0.186, 0.085).dx, q(0, 0.08).dy, q(s * 0.125, 0.092).dx, q(0, 0.092).dy), _pen(skin * 0.4, r * 0.016, 0.34)..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, r * 0.006));
      }
      cv.drawOval(ui.Rect.fromCenter(center: ball, width: 0.24 * n * r, height: 0.2 * n * r), ui.Paint()..shader = ui.Gradient.radial(ball.translate(lx, -0.03 * n * r), 0.135 * n * r, [_col(C3(math.min(1, warm.r * 1.12), warm.g * 1.1, warm.b * 1.08)), _col(warm, 0.95), _col(warm * 0.86, 0.55), _col(warm * 0.8, 0)], const [0, 0.45, 0.8, 1]));
      cv.drawPath(ui.Path()..moveTo(q(-0.105, 0.088).dx, q(0, 0.088).dy)..cubicTo(q(-0.06, 0.072).dx, q(0, 0.074).dy, q(-0.05, 0.112).dx, q(0, 0.112).dy, q(0, 0.112).dx, q(0, 0.112).dy)..cubicTo(q(0.05, 0.112).dx, q(0, 0.112).dy, q(0.06, 0.074).dx, q(0, 0.074).dy, q(0.105, 0.088).dx, q(0, 0.088).dy), _pen(skin * 0.32, r * 0.016, 0.5)..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, r * 0.005));
      for (final s in const [-1.0, 1.0]) {
        cv.drawOval(ui.Rect.fromCenter(center: q(s * 0.066, 0.088), width: 0.06 * n * r, height: 0.022 * n * r), _soft(skin * 0.2, 0.6, r * 0.007));
      }
      cv.drawOval(ui.Rect.fromCenter(center: ball.translate(lx * 1.4, -0.04 * n * r), width: 0.075 * r, height: 0.05 * r), _soft(const C3(1, 0.92, 0.84), 0.42, r * 0.018));
    }
    // rosy cheeks
    for (final s in const [-1.0, 1.0]) {
      final q = at(s * 0.52, 0.53);
      cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(q.$1, q.$2), width: 0.34 * r, height: 0.24 * r), _soft(const C3(0.93, 0.36, 0.33), k.stubble ? 0.04 : 0.075, r * 0.1));
    }
    for (final s in const [-1.0, 1.0]) {
      final e = at(s * 0.39, _eyeY), far = 1 - 0.3 * math.max(0, tn * s);
      final wink = s < 0 ? winkLeft : 0.0, b = math.max(blink, wink);
      _eye(cv, e.$1, e.$2, r, s, k, skin, far, wide * (1 - b.clamp(0.0, 1.0)), tilt, (look.$1 + tn * 0.45, look.$2), squint: smile * 0.6, gold: eyeGold);
      final lift = expr == 'surprised' ? 0.1 : expr == 'smug' ? (s > 0 ? 0.075 : -0.02) : expr == 'confused' ? (s < 0 ? 0.09 : -0.03) : expr == 'angry' ? -0.05 : 0.0;
      // brows speak too: they rise a little with the voice, and sink with a blink
      _brow(cv, at, r, s, lk.hair, (lk.brows == 'thick' ? 1.5 : 1) * (k.stubble ? 1.3 : k.lashes ? 0.8 : 1.05), lift + 0.02 * mouth - 0.015 * blink, expr == 'confused' ? (s < 0 ? -0.35 : 0.5) : tilt * 0.75);
    }
    if (expr == 'dazed') {
      for (final s in const [-1.0, 1.0]) {
        final e = at(s * 0.39, _eyeY);
        for (var i = 1; i < 4; i++) {
          cv.drawArc(ui.Rect.fromCircle(center: ui.Offset(e.$1, e.$2), radius: r * 0.05 * i), t * 4 + i, 3.6, false, _pen(const C3(0.2, 0.1, 0.05), r * 0.02, 0.8));
        }
      }
    }
    _mouthFront(cv, at, r, k, skin, mouth, expr);
    if (lk.moustache) _moustache(cv, at, r, lk.hair, mouth);
    if (lk.dimples) {
      for (final s in const [-1.0, 1.0]) {
        final d = at(s * 0.38, 0.72);
        cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(d.$1, d.$2), width: 0.03 * r, height: 0.07 * r), _soft(skin * 0.35, 0.6, r * 0.012));
      }
    }
    if (lk.bindi) {
      final b = at(0, -0.17);
      cv.drawCircle(ui.Offset(b.$1, b.$2 + 0.008 * r), r * 0.05, _soft(skin * 0.2, 0.5, r * 0.012));
      cv.drawCircle(ui.Offset(b.$1, b.$2), r * 0.045, ui.Paint()..shader = ui.Gradient.radial(ui.Offset(b.$1 - r * 0.015, b.$2 - r * 0.015), r * 0.06, [_col(const C3(0.85, 0.14, 0.16)), _col(const C3(0.5, 0.03, 0.07))]));
    }
    cv.restore();
  });
  if (lk.earrings || lk.body == 'malli' || lk.body == 'grandma') {
    for (final s in const [-1.0, 1.0]) {
      if (tn * s > 0.7) continue;
      earring(c, hx + (s * _half(k, 0.3) * 1.04 - tn * 0.13) * r, hy + 0.6 * r, r * 0.8, lk.jewel, swing: swing);
    }
  }
}

/// Spectacles go over the hair at the temples.
void glassesFront(Cx c, CharLook lk, double hx, double hy, double r, double turn) {
  final k = _kind(lk), tn = turn.clamp(-1.0, 1.0);
  _on(c, (cv) => _spectacles(cv, hx + _turned(-0.39, tn) * r, hx + _turned(0.39, tn) * r, hy + (_eyeY + 0.01) * r, r, 1 - 0.25 * math.max(0, -tn), 1 - 0.25 * math.max(0, tn), lk.glassCol,
      lk.glassCol.r > 0.5 ? 0.03 : 0.034, hx - (_half(k, 0) * 0.97 + tn * 0.1) * r, hx + (_half(k, 0) * 0.97 - tn * 0.1) * r));
}

// ------------------------------------------------------------------ hair

List<Pt> _p(List<double> v) => [for (var i = 0; i < v.length; i += 2) (v[i], v[i + 1])];

/// Close enough to see single hairs.
bool _near = true;

/// A lock of hair from [a] over [b] to its tip [e].
void _lock(ui.Canvas cv, ui.Offset a, ui.Offset b, ui.Offset e, double w, C3 k, double light) {
  ui.Offset on(double t) => a * ((1 - t) * (1 - t)) + b * (2 * t * (1 - t)) + e * (t * t);
  ui.Offset nor(double t) {
    final d = (b - a) * (1 - t) + (e - b) * t, l = math.max(0.01, d.distance);
    return ui.Offset(-d.dy / l, d.dx / l);
  }

  // narrow at the root, full in the bend, a fine tip that turns up a little
  double wide(double t) => w * (0.55 + 0.55 * _sin(math.pi * math.min(1, t * 1.15 + 0.12))) * math.pow(math.max(0, 1 - math.pow(t, 3.2)), 0.8);
  ui.Path between(double f0, double f1) {
    final p = ui.Path();
    for (var i = 0; i <= 14; i++) {
      final t = i / 14, q = on(t) + nor(t) * (wide(t) * f0);
      i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
    }
    for (var i = 14; i >= 0; i--) {
      final t = i / 14, q = on(t) + nor(t) * (wide(t) * f1);
      p.lineTo(q.dx, q.dy);
    }
    return p..close();
  }

  final pale = k.r + k.g + k.b > 1.8;
  C3 add(double q) => pale ? k * (0.8 + 0.3 * q) : C3(k.r + 0.16 * q, k.g + 0.145 * q, k.b + 0.16 * q);
  final p = between(-1, 1);
  cv.drawPath(p, _soft(k * 0.25, 0.6, w * 0.06));
  cv.drawPath(p, ui.Paint()..shader = ui.Gradient.linear(a, e, [_col(k * 0.55), _col(add(light * 0.3)), _col(k * 0.85), _col(k * 0.6)], const [0, 0.42, 0.72, 1]));
  // the shine lies across the bend, broken up into strands
  final fine = _near ? 9 : 3;
  for (var i = 0; i < fine; i++) {
    final f = ((i + 0.5) / fine * 2 - 1) * 0.86, hot = (1 - (f + 0.25).abs()).clamp(0.0, 1.0), path = ui.Path();
    for (var j = 0; j <= 10; j++) {
      final t = 0.06 + 0.9 * j / 10, q = on(t) + nor(t) * (wide(t) * f);
      j == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
    }
    cv.drawPath(path, _pen(i.isEven ? k * 0.4 : add(0.4), w * 0.03, 0.4));
    cv.drawPath(path, ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeCap = ui.StrokeCap.round
      ..strokeWidth = w * (_near ? 0.09 : 0.2)
      ..shader = ui.Gradient.linear(a, e, [_col(add(2.4), 0), _col(add(2.8), 0.95 * light * hot * hot), _col(add(2.4), 0)], const [0.2, 0.42, 0.62]));
  }
}

/// Thick glossy boy's hair in big soft locks, combed over from the crown.
/// Each lock: root, bend, tip and width, in head sizes.
const _mopFront = <List<double>>[
  [-0.72, -0.5, -1.12, -0.42, -1.1, 0.06, 0.2], [0.72, -0.5, 1.14, -0.36, 1.0, 0.16, 0.22], [0.8, -0.2, 1.1, 0.0, 0.92, 0.32, 0.13], [-0.76, -0.2, -1.02, -0.04, -0.9, 0.22, 0.12],
  [-0.5, -0.92, -1.12, -0.96, -1.24, -0.44, 0.24], [0.6, -0.9, 1.2, -0.9, 1.26, -0.3, 0.26], [-0.2, -1.1, -0.82, -1.36, -1.1, -0.94, 0.22], [0.42, -1.1, 0.98, -1.32, 1.2, -0.8, 0.24],
  [0.05, -1.12, -0.36, -1.44, -0.66, -1.24, 0.17], [0.26, -1.12, 0.36, -1.46, 0.68, -1.4, 0.13], [0.34, -1.08, 0.66, -1.4, 0.94, -1.2, 0.15],
  [0.3, -1.0, -0.62, -1.24, -0.94, -0.26, 0.3], [0.34, -1.02, 0.92, -1.06, 0.93, -0.16, 0.32],
  [0.28, -0.98, -0.38, -1.12, -0.66, -0.3, 0.27], [0.34, -0.96, 0.7, -0.9, 0.7, -0.26, 0.24],
  [0.28, -0.94, -0.16, -0.98, -0.36, -0.32, 0.24], [0.3, -0.92, 0.06, -0.86, -0.06, -0.36, 0.2], [0.33, -0.94, 0.5, -0.84, 0.42, -0.4, 0.17],
];
const _mopSide = <List<double>>[
  [-0.7, -0.4, -1.12, -0.3, -1.12, 0.2, 0.22], [-0.66, 0.0, -0.98, 0.16, -0.9, 0.52, 0.2], [-0.42, 0.02, -0.56, 0.24, -0.5, 0.48, 0.18], [-0.6, -0.78, -1.14, -0.84, -1.22, -0.3, 0.26],
  [-0.4, -1.04, -0.9, -1.28, -1.16, -0.82, 0.24], [-0.2, -1.14, -0.42, -1.46, -0.76, -1.34, 0.16], [0.0, -1.14, 0.4, -1.42, 0.84, -1.04, 0.22],
  [-0.3, -1.0, -0.72, -0.7, -0.74, -0.02, 0.32], [-0.26, -1.0, -0.4, -0.6, -0.4, 0.04, 0.3], [-0.2, -1.0, -0.04, -0.66, -0.14, -0.12, 0.27],
  [-0.2, -1.04, 0.62, -1.22, 1.0, -0.46, 0.28], [-0.2, -1.0, 0.42, -1.02, 0.78, -0.4, 0.27], [-0.2, -0.98, 0.2, -0.9, 0.46, -0.38, 0.25], [-0.2, -0.98, 0.08, -0.8, 0.14, -0.32, 0.2],
];
const _mopBack = <List<double>>[
  [-0.7, 0.2, -1.0, 0.4, -0.72, 0.86, 0.24], [0.7, 0.2, 1.0, 0.4, 0.72, 0.86, 0.24], [-0.3, 0.3, -0.5, 0.6, -0.36, 1.02, 0.26], [0.3, 0.3, 0.5, 0.6, 0.36, 1.02, 0.26], [0.0, 0.3, 0.06, 0.7, 0.0, 1.06, 0.26],
  [-0.6, -0.6, -1.16, -0.4, -1.14, 0.2, 0.28], [0.6, -0.6, 1.16, -0.4, 1.14, 0.2, 0.28], [-0.4, -1.0, -1.0, -1.16, -1.22, -0.5, 0.26], [0.4, -1.0, 1.0, -1.16, 1.22, -0.5, 0.26],
  [-0.1, -1.1, -0.36, -1.42, -0.72, -1.2, 0.18], [0.1, -1.1, 0.4, -1.44, 0.74, -1.22, 0.18],
  [0.1, -0.7, -0.7, -0.6, -0.84, 0.24, 0.34], [0.1, -0.7, 0.8, -0.6, 0.84, 0.24, 0.34], [0.1, -0.68, -0.4, -0.4, -0.44, 0.4, 0.32], [0.1, -0.68, 0.5, -0.4, 0.44, 0.4, 0.32], [0.1, -0.68, 0.06, -0.2, 0.0, 0.46, 0.3],
];

void _tousled(Cx c, double x, double y, double r, C3 k, {bool side = false, bool back = false}) {
  _near = r * math.sqrt(c.ctm.det().abs()) > 30;
  if (back) {
    hairBack(c, x, y, r * 0.98, k, 0);
  } else {
    hairSheet(c, curveOf(x, y, r, side ? _p([0.8, -0.56, 0.74, -1.36, -1.2, -1.4, -1.0, 0.3]) : _p([-0.96, 0.1, -1.2, -1.46, 1.2, -1.46, 0.96, 0.1])),
        curveOf(x, y, r, side ? _p([0.8, -0.56, 0.35, -0.56, -0.1, -0.42, -0.22, -0.02]) : _p([-0.82, 0.1, -0.76, -1.0, 0.76, -1.0, 0.82, 0.1]), side ? _p([-0.22, -0.02, -0.34, 0.3, -0.6, 0.5, -1.0, 0.3]) : null), k, r, parted: false, strands: 0.7);
  }
  _on(c, (cv) {
    ui.Offset o(double px, double py) => ui.Offset(x + px * r, y + py * r);
    cv.drawOval(ui.Rect.fromCenter(center: o(side ? -0.1 : 0.1, -0.84), width: 1.5 * r, height: 0.62 * r), _fill(k * 0.8));
    final all = side ? _mopSide : back ? _mopBack : _mopFront;
    for (var i = 0; i < all.length; i++) {
      final l = all[i];
      _lock(cv, o(l[0], l[1]), o(l[2], l[3]), o(l[4], l[5]), r * l[6], k, 0.55 + 0.2 * _sin(i * 2.4));
    }
  });
}

void tousledBack(Cx c, double x, double y, double r, C3 k) => _tousled(c, x, y, r, k, back: true);

void _flowers(Cx c, double x, double y, double r) => _on(c, (cv) {
      for (var i = 0; i < 9; i++) {
        final a = -1.5 + i * 0.36, px = x + _cos(a) * r * 0.3 - r * 0.1, py = y + _sin(a) * r * 0.42 + r * 0.1;
        for (var k = 0; k < 5; k++) {
          final b = k * math.pi * 0.4 + i;
          cv.drawOval(ui.Rect.fromCircle(center: ui.Offset(px + _cos(b) * r * 0.04, py + _sin(b) * r * 0.04), radius: r * 0.034), _fill(k.isEven ? const C3(0.97, 0.96, 0.9) : const C3(0.88, 0.88, 0.8)));
        }
        cv.drawCircle(ui.Offset(px, py), r * 0.018, _fill(const C3(0.86, 0.83, 0.55)));
      }
    });

/// Hair over the face from the front.
void hairFront(Cx c, CharLook lk, double x, double y, double r, String style, double turn) {
  final w = _kind(lk).wide, k = lk.hair, a = lk.body == 'murugan' ? 1.02 : 1.08, hx = x;
  final part = (turn * 0.16).clamp(-0.2, 0.2);
  switch (lk.body) {
    case 'bala':
      if (style == 'neat') {
        hairSheet(c, curveOf(hx, y, r, _p([-a, 0.02, -1.17 * a, -0.85, -0.62, -1.27, 0, -1.23]), _p([0, -1.23, 0.62, -1.27, 1.17 * a, -0.85, a, 0.02])),
            curveOf(hx, y, r, _p([-0.95 * w, 0.0, -0.93 * w, -0.38, -0.7, -0.62, -0.35, -0.68]), _p([-0.35, -0.68, 0.4, -0.5, 0.9 * w, -0.5, 0.95 * w, 0.0])), k, r, parted: false, strands: 0.8);
      } else {
        _tousled(c, hx, y, r * w, k);
      }
    case 'murugan':
      if (style == 'full') {
        hairSheet(c, curveOf(hx, y, r, _p([-a, 0.12, -1.18 * a, -0.82, -0.62, -1.27, 0, -1.22]), _p([0, -1.22, 0.62, -1.27, 1.18 * a, -0.82, a, 0.12])),
            curveOf(hx, y, r, _p([-0.94 * w, 0.12, -0.9 * w, -0.4, -0.7, -0.62, 0, -0.66]), _p([0, -0.66, 0.7, -0.7, 0.9 * w, -0.42, 0.94 * w, 0.12])), k, r, parted: false, strands: 0.8);
      } else {
        for (final s in const [-1.0, 1.0]) {
          hairSheet(c, curveOf(hx, y, r, _p([s * 0.6, -0.8, s * 1.02, -0.86, s * 1.2, -0.3, s * 0.95, 0.3])), curveOf(hx, y, r, _p([s * 0.6, -0.8, s * 0.74, -0.5, s * 0.78, -0.2, s * 0.86, 0.28])), k, r, parted: false, strands: 0.45);
        }
        // a few last hairs over the crown, and its shine
        _on(c, (cv) {
          for (var i = 0; i < 9; i++) {
            cv.drawPath(ui.Path()..moveTo(hx - 0.74 * r, y - (0.5 + i * 0.022) * r)..cubicTo(hx - 0.42 * r, y - (0.9 + i * 0.026) * r, hx + 0.3 * r, y - (0.98 + i * 0.022) * r, hx + 0.7 * r, y - (0.56 + i * 0.02) * r), _pen(k, r * 0.007, 0.16));
          }
          cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(hx - 0.26 * r, y - 0.76 * r), width: 0.5 * r, height: 0.2 * r), _soft(const C3(1, 0.93, 0.85), 0.42, r * 0.08));
        });
      }
    default:
      if (style == 'bob') {
        hairSheet(c, curveOf(hx, y, r, _p([-1.12 * w, 0.85, -1.45 * w, -1.0, -0.7, -1.26, 0, -1.22]), _p([0, -1.22, 0.7, -1.26, 1.45 * w, -1.0, 1.12 * w, 0.85])),
            curveOf(hx, y, r, _p([-0.84 * w, 0.85, -0.93 * w, 0.1, -0.88 * w, -0.4, 0, -0.42]), _p([0, -0.42, 0.88 * w, -0.4, 0.93 * w, 0.1, 0.84 * w, 0.85])), k, r, strands: 0.8);
        return;
      }
      hairSheet(c, curveOf(hx, y, r, _p([-0.93 * a, 0.4, -1.2 * a, -0.72, -0.72, -1.4, part, -1.19]), _p([part, -1.19, 0.72, -1.4, 1.2 * a, -0.72, 0.93 * a, 0.4])),
          curveOf(hx, y, r, _p([-1.13 * w, 0.34, -0.96 * w, -0.32, -0.42, -0.57, part * 1.5, -0.68]), _p([part * 1.5, -0.68, 0.42, -0.57, 0.96 * w, -0.32, 1.13 * w, 0.34])), k, r, strands: 0.8);
      _on(c, (cv) {
        cv.drawPath(ui.Path()..moveTo(hx + part * r, y - 1.16 * r)..lineTo(hx + part * 1.5 * r, y - 0.68 * r), _pen(lk.skin * 0.7, r * 0.016, 0.8));
        // a few fine hairs that will not stay in the plait
        for (final s in k.r + k.g + k.b > 1.8 ? const <double>[] : const [-1.0, 1.0]) {
          for (var i = 0; i < 3; i++) {
            final x0 = part * 1.5 + s * (0.06 + 0.05 * i), y0 = -0.66 + 0.03 * i;
            cv.drawPath(ui.Path()..moveTo(hx + x0 * r, y + y0 * r)..cubicTo(hx + (x0 + s * 0.16) * r, y + (y0 + 0.17) * r, hx + (x0 + s * 0.4) * r, y + (y0 + 0.24) * r, hx + (x0 + s * (0.46 + 0.05 * i)) * r, y + (y0 + 0.42) * r), _pen(k, r * 0.01, 0.7));
          }
        }
      });
      if (lk.flower) _flowers(c, hx + 0.86 * r, y - 0.72 * r, r);
  }
}

// ------------------------------------------------------------------ profile

const _profile = [(-1.1, -0.1), (-1.0, 0.36), (-0.78, 0.64), (-0.5, 0.8), (-0.25, 0.862), (-0.05, 0.865), (0.13, 0.825), (0.28, 0.84), (0.38, 0.895), (0.455, 0.965), (0.52, 0.985), (0.575, 0.955), (0.615, 0.88), (0.66, 0.862), (0.71, 0.885), (0.75, 0.882), (0.775, 0.858), (0.81, 0.878), (0.855, 0.855), (0.91, 0.81), (0.98, 0.78), (1.05, 0.67), (1.12, 0.4)];
double _frontAt(double y, _Kind k) {
  if (y < -0.16) return 0.866 * math.sqrt(math.max(0, 1 - math.pow((y + 0.16) / 0.95, 2)));
  for (var i = 1; i < _profile.length; i++) {
    final a = _profile[i - 1], b = _profile[i];
    if (y <= b.$1) {
      final q = ((y - a.$1) / (b.$1 - a.$1)).clamp(0.0, 1.0), e = q * q * (3 - 2 * q);
      var x = _mix(a.$2, b.$2, e);
      if (y > 0.13 && y < 0.605) x = 0.85 + (x - 0.85) * k.nose;
      if (y > 0.605 && k.cheek > 1.1) x = 0.5 + (x - 0.5) * 0.92; // a child's small chin
      return x;
    }
  }
  return 0.45;
}

const _nape = [(0.42, -0.88), (0.58, -0.74), (0.74, -0.5), (0.88, -0.24), (1.0, 0.0), (1.07, 0.14), (1.12, 0.32)];
double _backAt(double y) {
  if (y < 0.42) return -0.99 * math.sqrt(math.max(0, 1 - math.pow((y + 0.06) / 1.05, 2)));
  for (var i = 1; i < _nape.length; i++) {
    if (y <= _nape[i].$1) return _mix(_nape[i - 1].$2, _nape[i].$2, (y - _nape[i - 1].$1) / (_nape[i].$1 - _nape[i - 1].$1));
  }
  return 0.42;
}

/// The head seen from the side, looking to +x.
void headSide(Cx c, CharLook lk, double hx, double hy, double r, {double mouth = 0, double blink = 0, String expr = 'smile', double swing = 0}) {
  final k = _kind(lk), skin = lk.skin, smile = expr == 'smile' ? 1.0 : 0.0;
  Pt at(double x, double y) => (hx + x * r, hy + y * r);
  sheet(c, (f, v) {
    final y = _yOf(v), a = _backAt(y), b = _frontAt(y, k);
    return at(_mix(a, b, f), y + (v < 0 ? -0.01 : v > 1 ? 0.01 : 0));
  }, (f, v) {
    final y = _yOf(v), x = _mix(_backAt(y), _frontAt(y, k), f);
    // round to the back, round to the profile, with the cheek, the socket and the jaw
    var nx = -0.75 * math.pow(1 - f, 2.2) + 0.55 * math.pow(f, 5), ny = y < 0 ? y * 0.62 : y * 0.42, d = 1.0;
    double bump(double x0, double y0, double sx, double sy, double a) {
      final g = a * _g(x - x0, sx) * _g(y - y0, sy);
      nx += g * (x - x0) / (sx * sx);
      ny += g * (y - y0) / (sy * sy);
      return g;
    }

    d += 1.2 * bump(0.6, _eyeY, 0.15, 0.14, -0.035);
    bump(0.48, 0.55, 0.18, 0.16, 0.045 * k.cheek + 0.02 * smile);
    bump(0.86, 0.52, 0.07, 0.06, 0.035 * k.nose);
    d += bump(0.79, 0.57, 0.03, 0.05, -0.012);
    bump(0.76, 0.94, 0.1, 0.09, 0.03);
    d -= 0.3 * _g(y - 0.98, 0.1) * (1 - f) + 0.25 * _g(y + 0.85, 0.18);
    final red = 1.3 * _g(x - 0.48, 0.18) * _g(y - 0.55, 0.15) + 0.5 * _g(x - 0.96, 0.09) * _g(y - 0.5, 0.08);
    var q = C3(skin.r * (1 + 0.1 * red), skin.g * (1 - 0.1 * red), skin.b * (1 - 0.1 * red));
    if (k.stubble && y > 0.62) q = _blend(q, C3(skin.r * 0.62, skin.g * 0.68, skin.b * 0.78), 0.14 * ((y - 0.62) / 0.2).clamp(0.0, 1.0) * (x > 0.0 ? 1 : 0.4));
    final l = lit(c, q, nx, ny, shine: 0.12, dark: 0.5);
    return _glow(l, q, d);
  }, cols: 34, rows: 46, edge: r * 0.011, line: skin * 0.5);
  _on(c, (cv) {
    _ear(cv, hx - 0.1 * r, hy + 0.32 * r, r * 1.06, -1, skin, 1);
    // the eye: round and big, flat to the front, with the iris seen from the side
    final open = (const {'surprised': 1.12, 'angry': 0.8}[expr] ?? 0.97) * (1 - blink.clamp(0.0, 1.0)), hh = k.eyeHigh * r;
    final fx = hx + 0.735 * r, y0 = hy + _eyeY * r, back = ui.Offset(hx + 0.47 * r, y0 + 0.12 * hh);
    final top = _mix(0.7 * hh, -0.98 * hh, open), bot = _mix(0.7 * hh, 0.86 * hh, math.min(1, open * 1.5));
    void over(ui.Path p) => p.cubicTo(hx + 0.485 * r, y0 + top * 1.02, hx + 0.64 * r, y0 + top * 1.3, fx, y0 + top * 0.72);
    final hole = ui.Path()..moveTo(back.dx, back.dy);
    over(hole);
    hole
      ..quadraticBezierTo(fx + 0.05 * r, y0 + (top + bot) / 2, fx - 0.012 * r, y0 + bot * 0.74)
      ..cubicTo(hx + 0.64 * r, y0 + bot * 1.24, hx + 0.49 * r, y0 + bot * 1.05, back.dx, back.dy)
      ..close();
    if (open > 0.1) {
      cv.save();
      cv.clipPath(hole);
      cv.drawRect(hole.getBounds(), ui.Paint()..shader = ui.Gradient.linear(ui.Offset(0, y0 + top), ui.Offset(0, y0 + bot), [_col(const C3(0.76, 0.73, 0.72)), _col(const C3(0.99, 0.98, 0.96)), _col(const C3(0.96, 0.94, 0.92))], const [0, 0.4, 1]));
      final i = ui.Rect.fromCenter(center: ui.Offset(fx - 0.062 * r, y0 + 0.01 * r), width: hh * 0.96, height: hh * 1.4);
      cv.drawOval(i, _fill(const C3(0.06, 0.035, 0.025)));
      cv.drawOval(i.deflate(hh * 0.05), ui.Paint()..shader = ui.Gradient.linear(i.topCenter, i.bottomCenter, [_col(const C3(0.12, 0.06, 0.035)), _col(const C3(0.5, 0.29, 0.13))]));
      cv.drawOval(ui.Rect.fromCenter(center: i.center.translate(hh * 0.09, 0), width: hh * 0.46, height: hh * 0.76), _fill(const C3(0.015, 0.01, 0.01)));
      cv.drawOval(ui.Rect.fromCenter(center: i.center.translate(-hh * 0.08, -hh * 0.28), width: hh * 0.34, height: hh * 0.4), _fill(const C3(1, 1, 1), 0.95));
      cv.drawOval(ui.Rect.fromCenter(center: i.center.translate(hh * 0.2, hh * 0.3), width: hh * 0.15, height: hh * 0.18), _fill(const C3(1, 0.98, 0.94), 0.75));
      cv.restore();
      cv.drawPath(hole, _pen(skin * 0.3, hh * 0.05, 0.6));
    }
    final lid = ui.Path()..moveTo(back.dx, back.dy);
    over(lid);
    cv.drawPath(lid, _pen(const C3(0.055, 0.03, 0.025), hh * 0.15));
    if (k.lashes) {
      for (var i = 0; i < 4; i++) {
        final a = ui.Offset(fx - i * 0.035 * r, y0 + top * (0.74 + 0.07 * i));
        cv.drawPath(ui.Path()..moveTo(a.dx, a.dy)..quadraticBezierTo(a.dx + 0.05 * r, a.dy + (open < 0.2 ? 0.02 : -0.01) * r, a.dx + (0.085 - i * 0.012) * r, a.dy + (open < 0.2 ? 0.045 : -0.05) * r), _pen(const C3(0.055, 0.03, 0.025), r * 0.014));
      }
    }
    final light = lk.hair.r + lk.hair.g + lk.hair.b > 1.8, bk = light ? const C3(0.52, 0.5, 0.48) : const C3(0.075, 0.045, 0.035);
    final tilt = const {'angry': 0.06, 'worried': -0.06}[expr] ?? 0.0, up = expr == 'surprised' ? 0.07 : 0.0;
    for (var i = 0; i < 18; i++) {
      final q = i / 18, x = hx + _mix(0.84, 0.44, q) * r, y = hy + (-0.11 - 0.05 * _sin(math.pi * math.min(1, q * 1.15)) - up + tilt * (0.5 - q)) * r;
      cv.drawPath(ui.Path()..moveTo(x, y)..quadraticBezierTo(x - 0.03 * r, y - 0.004 * r, x - 0.06 * r, y + 0.002 * r), _pen(bk, r * (0.075 - 0.045 * q) * (k.stubble ? 1.25 : 1), 0.9));
    }
    // nostril, wing, lips
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(hx + (0.8 + 0.1 * k.nose) * r, hy + 0.578 * r), width: 0.05 * r, height: 0.026 * r), _soft(skin * 0.25, 0.5, r * 0.008));
    cv.drawPath(ui.Path()..moveTo(hx + 0.8 * r, hy + 0.48 * r)..quadraticBezierTo(hx + 0.745 * r, hy + 0.56 * r, hx + 0.81 * r, hy + 0.6 * r), _pen(skin * 0.42, r * 0.014, 0.25));
    final lip = _blend(skin, const C3(0.62, 0.24, 0.23), k.lashes ? 0.36 : 0.18), m = mouth > 0.04 ? 0.02 + mouth * 0.12 : 0.0;
    final corner = ui.Offset(hx + 0.685 * r, hy + (0.77 - 0.065 * smile + (expr == 'worried' || expr == 'angry' ? 0.03 : 0)) * r);
    ui.Offset p(double x, double y) => ui.Offset(hx + (x - 0.028) * r, hy + (y + 0.11) * r);
    ui.Path quad(List<ui.Offset> q) {
      final o = ui.Path()..moveTo(q[0].dx, q[0].dy);
      for (var i = 1; i + 1 < q.length; i += 2) {
        o.quadraticBezierTo(q[i].dx, q[i].dy, q[i + 1].dx, q[i + 1].dy);
      }
      return o;
    }

    if (m > 0) {
      cv.drawPath(quad([corner, p(0.78, 0.66), p(0.89, 0.642), p(0.895, 0.66), p(0.872, 0.67 + m), p(0.77, 0.7 + m), corner])..close(), _fill(const C3(0.13, 0.03, 0.035)));
      cv.drawPath(quad([p(0.75, 0.643), p(0.8, 0.655), p(0.885, 0.643), p(0.886, 0.655), p(0.88, 0.668), p(0.81, 0.68), p(0.75, 0.643)])..close(), _fill(const C3(0.95, 0.92, 0.87)));
    }
    cv.drawPath(quad([corner, p(0.82, 0.618), p(0.908, 0.603), p(0.925, 0.626), p(0.888, 0.645), p(0.79, 0.66), corner])..close(), _fill(lip * 0.86));
    cv.drawPath(quad([corner, p(0.78, 0.69 + m), p(0.876, 0.662 + m), p(0.918, 0.69 + m), p(0.882, 0.715 + m), p(0.79, 0.726 + m * 0.9), corner])..close(), _fill(lip));
    if (m == 0) cv.drawPath(quad([corner, p(0.78, 0.68), p(0.89, 0.65)]), _pen(skin * 0.27, r * 0.017, 0.9));
    if (lk.moustache) {
      cv.save();
      cv.translate(-0.028 * r, 0.12 * r);
      final mk = light ? const C3(0.62, 0.6, 0.58) : const C3(0.06, 0.042, 0.036);
      final p = ui.Path()..moveTo(hx + 0.9 * r, hy + 0.48 * r)..cubicTo(hx + 0.8 * r, hy + 0.5 * r, hx + 0.68 * r, hy + 0.55 * r, hx + 0.58 * r, hy + 0.5 * r)..cubicTo(hx + 0.62 * r, hy + 0.62 * r, hx + 0.82 * r, hy + 0.63 * r, hx + 0.93 * r, hy + 0.58 * r)..close();
      cv.drawPath(p, _fill(mk));
      for (var i = 0; i < 14; i++) {
        final q = i / 14;
        cv.drawPath(ui.Path()..moveTo(hx + _mix(0.93, 0.68, q) * r, hy + (0.49 + 0.03 * q) * r)..quadraticBezierTo(hx + _mix(0.9, 0.64, q) * r, hy + 0.55 * r, hx + _mix(0.86, 0.6, q) * r, hy + (0.6 - 0.07 * q) * r), _pen(C3(mk.r + 0.1, mk.g + 0.085, mk.b + 0.075), r * 0.01, 0.7));
      }
      cv.restore();
    }
    if (lk.bindi) cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(hx + 0.852 * r, hy - 0.16 * r), width: 0.035 * r, height: 0.09 * r), _fill(const C3(0.7, 0.07, 0.11)));
  });
}

void hairSide(Cx c, CharLook lk, double hx, double hy, double r) {
  final k = lk.hair;
  switch (lk.body) {
    case 'bala':
      lk.hairStyle == 'neat'
          ? hairSheet(c, curveOf(hx, hy, r, _p([0.8, -0.6, 0.85, -1.4, -1.2, -1.4, -1.03, 0.4])), curveOf(hx, hy, r, _p([0.8, -0.6, 0.4, -0.7, 0.0, -0.6, -0.24, -0.2]), _p([-0.24, -0.2, -0.3, 0.12, -0.6, 0.42, -1.03, 0.4])), k, r, parted: false, strands: 0.8)
          : _tousled(c, hx, hy, r, k, side: true);
    case 'murugan':
      lk.hairStyle == 'full'
          ? hairSheet(c, curveOf(hx, hy, r, _p([0.8, -0.58, 0.86, -1.42, -1.2, -1.4, -1.03, 0.45])), curveOf(hx, hy, r, _p([0.8, -0.58, 0.42, -0.7, 0.0, -0.6, -0.24, -0.22]), _p([-0.24, -0.22, -0.3, 0.12, -0.6, 0.45, -1.03, 0.45])), k, r, parted: false, strands: 0.8)
          : hairSheet(c, curveOf(hx, hy, r, _p([-0.12, -0.62, -0.82, -0.78, -1.14, -0.25, -1.0, 0.5])), curveOf(hx, hy, r, _p([-0.12, -0.62, 0.05, -0.42, -0.22, -0.26, -0.24, 0.02]), _p([-0.24, 0.02, -0.34, 0.32, -0.7, 0.5, -1.0, 0.5])), k, r, parted: false, strands: 0.8);
    default:
      final old = lk.body == 'grandma';
      if (old) bun(c, hx - r * 1.1, hy - r * 0.16, r * 0.4, k);
      if (lk.hairStyle == 'bob') {
        hairSheet(c, curveOf(hx, hy, r, _p([0.78, -0.62, 0.85, -1.45, -1.35, -1.45, -1.16, 0.9])), curveOf(hx, hy, r, _p([0.78, -0.62, 0.5, -0.75, 0.2, -0.4, 0.08, 0.9])), k, r, parted: false, strands: 0.8);
        return;
      }
      hairSheet(c, curveOf(hx, hy, r, _p([0.78, -0.62, 0.86, -1.42, -1.2, -1.42, -1.04, 0.42])), curveOf(hx, hy, r, _p([0.78, -0.62, 0.45, -0.78, 0.02, -0.62, -0.24, -0.16]), _p([-0.24, -0.16, -0.3, 0.16, -0.66, 0.45, -1.04, 0.42])), k, r, parted: false, strands: 0.8);
  }
}

void glassesSide(Cx c, CharLook lk, double hx, double hy, double r) => _on(c, (cv) {
      final k = lk.glassCol, w = (k.r > 0.5 ? 0.034 : 0.052) * r, e = ui.Rect.fromCenter(center: ui.Offset(hx + 0.715 * r, hy + (_eyeY + 0.01) * r), width: 0.3 * r, height: 0.56 * r);
      cv.drawOval(e, _fill(const C3(0.85, 0.94, 1), 0.12));
      for (final (q, wd) in [(k * 0.55, w), (k, w * 0.6)]) {
        cv.drawOval(e, _pen(q, wd));
        cv.drawLine(e.centerLeft.translate(0, -0.05 * r), ui.Offset(hx - 0.08 * r, hy - 0.02 * r), _pen(q, wd));
        cv.drawLine(e.centerRight.translate(-0.01 * r, -0.06 * r), ui.Offset(hx + 0.88 * r, hy + 0.0 * r), _pen(q, wd));
      }
    });
