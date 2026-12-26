// Episode 4 places, in the new detailed style: one light direction per place,
// shading on every surface, soft cast shadows, texture on walls and wood.
// Saved once and reused in every later episode (same set, same props).
import 'dart:math' as math;

import 'art.dart' show glow;
import 'cx.dart';
import 'pyrandom.dart';

const places4 = ['murugan_room', 'shop', 'tree_world', 'malli_night', 'tree_door'];

void _grad(Cx c, double x0, double y0, double x1, double y1, List<(double, C3, double)> s) {
  final g = LinearGradient(x0, y0, x1, y1);
  for (final (p, k, a) in s) {
    g.stopRgba(p, k.r, k.g, k.b, a);
  }
  c.setSource(g);
}

void _poly(Cx c, List<(double, double)> p) {
  c.newPath();
  c.moveTo(p[0].$1, p[0].$2);
  for (final q in p.skip(1)) {
    c.lineTo(q.$1, q.$2);
  }
  c.closePath();
}

/// Plaster wall: base gradient, light patch from the window, speckle texture.
void _plaster(Cx c, double y1, C3 top, C3 bottom, double lx, double ly, int seed) {
  _grad(c, 0, 0, 0, y1, [(0, top, 1), (1, bottom, 1)]);
  c.rectangle(0, 0, 1280, y1);
  c.fill();
  glow(c, lx, ly, 560, const C3(1, 0.93, 0.75), 0.45);
  final r = PyRandom(seed);
  for (var i = 0; i < 1600; i++) {
    final x = r.uniform(0, 1280), y = r.uniform(0, y1), rr = r.uniform(1, 3.6);
    c.setRgba(0.3, 0.18, 0.1, r.uniform(0.02, 0.06));
    c.arc(x, y, rr, 0, 2 * pi);
    c.fill();
  }
  // shadow line where the wall meets the floor
  _grad(c, 0, y1 - 30, 0, y1 + 4, [(0, const C3(0, 0, 0), 0), (1, const C3(0.15, 0.07, 0.03), 0.45)]);
  c.rectangle(0, y1 - 30, 1280, 34);
  c.fill();
}

/// Red-oxide floor with a warm light pool and faint sheen lines.
void _floor(Cx c, double y0, C3 near, C3 far, double lx, int seed) {
  _grad(c, 0, y0, 0, 720, [(0, far, 1), (1, near, 1)]);
  c.rectangle(0, y0, 1280, 720 - y0);
  c.fill();
  final g = RadialGradient(lx, y0 + 90, 10, lx, y0 + 90, 560)
    ..stopRgba(0, 1, 0.85, 0.65, 0.28)
    ..stopRgba(1, 1, 0.8, 0.6, 0);
  c.setSource(g);
  c.rectangle(0, y0, 1280, 720 - y0);
  c.fill();
  final r = PyRandom(seed);
  c.setLineWidth(1);
  for (var i = 0; i < 12; i++) {
    final y = y0 + 10 + i * (720 - y0) / 12 + r.uniform(-3, 3);
    c.setRgba(1, 0.9, 0.8, 0.05);
    c.moveTo(0, y);
    c.lineTo(1280, y + r.uniform(-5, 5));
    c.stroke();
  }
}

/// Soft shadow ellipse (blurred edge built from a radial gradient).
void softShadow(Cx c, double x, double y, double rx, double ry, [double a = 0.4]) {
  c.save();
  c.translate(x, y);
  c.scale(1, ry / rx);
  final g = RadialGradient(0, 0, 0, 0, 0, rx)
    ..stopRgba(0, 0.05, 0.02, 0.01, a)
    ..stopRgba(0.65, 0.05, 0.02, 0.01, a * 0.6)
    ..stopRgba(1, 0.05, 0.02, 0.01, 0);
  c.setSource(g);
  c.arc(0, 0, rx, 0, 2 * pi);
  c.fill();
  c.restore();
}

/// Wooden window with bars, sky behind and a sunbeam falling into the room.
void _window(Cx c, double x, double y, double w, double h, {bool night = false}) {
  _grad(c, 0, y, 0, y + h, night
      ? [(0, const C3(0.05, 0.07, 0.18), 1), (1, const C3(0.12, 0.14, 0.3), 1)]
      : [(0, const C3(0.52, 0.74, 0.98), 1), (1, const C3(0.86, 0.94, 1), 1)]);
  c.rectangle(x, y, w, h);
  c.fill();
  if (!night) {
    // distant palm silhouettes
    c.setRgba(0.36, 0.55, 0.42, 0.55);
    for (final px in [x + w * 0.2, x + w * 0.75]) {
      c.rectangle(px, y + h * 0.45, 5, h * 0.55);
      c.fill();
      for (var k = 0; k < 6; k++) {
        final a = pi + 0.3 + k * 0.48;
        c.moveTo(px + 2, y + h * 0.45);
        c.curveTo(px + math.cos(a) * 30, y + h * 0.45 + math.sin(a) * 20 - 6, px + math.cos(a) * 45,
            y + h * 0.45 + math.sin(a) * 22, px + math.cos(a) * 52, y + h * 0.5);
        c.setLineWidth(5);
        c.stroke();
      }
    }
  } else {
    c.setRgba(1, 0.97, 0.85, 0.9);
    c.arc(x + w * 0.7, y + h * 0.3, 16, 0, 2 * pi);
    c.fill();
    glow(c, x + w * 0.7, y + h * 0.3, 60, const C3(0.8, 0.85, 1), 0.35);
  }
  // frame: lit inner edge top-left, dark bottom-right
  _grad(c, x - 16, 0, x + w + 16, 0, [(0, const C3(0.55, 0.36, 0.2), 1), (1, const C3(0.3, 0.18, 0.09), 1)]);
  c.setLineWidth(18);
  c.rectangle(x, y, w, h);
  c.stroke();
  c.setLineWidth(7);
  for (var i = 1; i < 5; i++) {
    final bx = x + w * i / 5;
    _grad(c, bx - 4, 0, bx + 4, 0, [(0, const C3(0.4, 0.42, 0.45), 1), (0.4, const C3(0.75, 0.77, 0.8), 1), (1, const C3(0.25, 0.26, 0.28), 1)]);
    c.moveTo(bx, y);
    c.lineTo(bx, y + h);
    c.stroke();
  }
  // sill
  _grad(c, 0, y + h + 6, 0, y + h + 26, [(0, const C3(0.5, 0.33, 0.18), 1), (1, const C3(0.32, 0.2, 0.1), 1)]);
  c.rectangle(x - 22, y + h + 6, w + 44, 20);
  c.fill();
  if (!night) {
    for (var k = 0; k < 4; k++) {
      _grad(c, x, y, x + 300, 720, [(0, const C3(1, 0.95, 0.8), 0.16), (1, const C3(1, 0.95, 0.8), 0)]);
      c.moveTo(x + 20 + k * w / 4, y + h);
      c.lineTo(x + 20 + k * w / 4 + w / 8, y + h);
      c.lineTo(x + 260 + k * w / 2.4, 720);
      c.lineTo(x + 160 + k * w / 2.4, 720);
      c.closePath();
      c.fill();
    }
  }
}

/// Brass oil lamp (kuthuvilakku) with five flames; [flick] animates flames.
void brassLamp(Cx c, double lx, double floor, double s, {double flick = 0, bool lit = true}) {
  LinearGradient brass(double x0, double x1, [double dark = 0]) {
    final k = 1 - dark;
    final g = LinearGradient(x0, 0, x1, 0);
    for (final (o, r, gg, b) in const [
      (0.0, 0.36, 0.22, 0.05), (0.12, 0.62, 0.42, 0.12), (0.24, 1.0, 0.9, 0.55), (0.32, 0.95, 0.74, 0.3),
      (0.55, 0.72, 0.5, 0.16), (0.8, 0.45, 0.28, 0.07), (0.93, 0.6, 0.42, 0.15), (1.0, 0.3, 0.18, 0.04)
    ]) {
      g.stopRgb(o, r * k, gg * k, b * k);
    }
    return g;
  }

  void band(double y0, double y1, double w0, double w1) {
    _poly(c, [(lx - w0 * s, y0), (lx + w0 * s, y0), (lx + w1 * s, y1), (lx - w1 * s, y1)]);
    c.setSource(brass(lx - math.max(w0, w1) * s, lx + math.max(w0, w1) * s));
    c.fill();
  }

  void disc(double cy, double rx, double ry) {
    c.save();
    c.translate(lx, cy);
    c.scale(1, ry / rx);
    c.arc(0, 0, rx * s, 0, 2 * pi);
    c.restore();
    c.setSource(brass(lx - rx * s, lx + rx * s));
    c.fill();
  }

  softShadow(c, lx + 50 * s, floor, 100 * s, 16 * s, 0.4);
  band(floor - 8 * s, floor, 62, 64);
  disc(floor - 8 * s, 62, 12);
  band(floor - 22 * s, floor - 10 * s, 48, 52);
  disc(floor - 22 * s, 48, 9);
  band(floor - 34 * s, floor - 24 * s, 34, 40);
  disc(floor - 34 * s, 34, 7);
  final y = floor - 34 * s, top = y - 150 * s;
  band(top, y, 7, 11);
  for (final (ky, kr) in [(y - 30 * s, 16.0), (y - 75 * s, 13.0), (y - 118 * s, 15.0)]) {
    disc(ky, kr, kr * 0.55);
  }
  const bw = 58.0;
  c.newPath();
  c.moveTo(lx - bw * s, top - 6 * s);
  c.curveTo(lx - (bw - 6) * s, top + 26 * s, lx + (bw - 6) * s, top + 26 * s, lx + bw * s, top - 6 * s);
  c.closePath();
  c.setSource(brass(lx - bw * s, lx + bw * s));
  c.fill();
  disc(top - 6 * s, bw, bw * 0.2);
  c.save();
  c.translate(lx, top - 6 * s);
  c.scale(1, 0.16);
  c.arc(0, 0, bw * 0.85 * s, 0, 2 * pi);
  c.restore();
  c.setRgba(0.42, 0.28, 0.07);
  c.fill();
  band(top - 50 * s, top - 8 * s, 4, 6);
  disc(top - 58 * s, 11, 11);
  // crest
  c.newPath();
  c.moveTo(lx, top - 68 * s);
  c.curveTo(lx + 18 * s, top - 90 * s, lx + 8 * s, top - 110 * s, lx - 4 * s, top - 112 * s);
  c.curveTo(lx + 6 * s, top - 96 * s, lx - 2 * s, top - 82 * s, lx - 6 * s, top - 68 * s);
  c.closePath();
  c.setSource(brass(lx - 8 * s, lx + 18 * s));
  c.fill();
  if (!lit) return;
  var i = 0;
  for (final d in const [180.0, 140.0, 90.0, 40.0, 0.0]) {
    final th = d * pi / 180;
    final side = math.cos(th).abs() > 0.9;
    final fx = lx + math.cos(th) * bw * 1.02 * s + (side ? math.cos(th).sign * 12 * s : 0);
    final fy = top - 6 * s + math.sin(th) * bw * 0.2 * s - (side ? 8 : 3) * s;
    final h = (30 + 3 * math.sin(flick * 9 + i * 1.7)) * s;
    final sway = 2 * math.sin(flick * 7 + i) * s;
    glow(c, fx, fy - h * 0.4, 26 * s, const C3(1, 0.7, 0.3), 0.55);
    c.newPath();
    c.moveTo(fx, fy);
    c.curveTo(fx - 6 * s, fy - 8 * s, fx - 3 * s + sway, fy - h * 0.66, fx + sway, fy - h);
    c.curveTo(fx + 3 * s + sway, fy - h * 0.66, fx + 6 * s, fy - 8 * s, fx, fy);
    c.closePath();
    final g = LinearGradient(0, fy - h, 0, fy)
      ..stopRgb(0, 1, 0.6, 0.12)
      ..stopRgb(0.55, 1, 0.93, 0.6)
      ..stopRgb(0.9, 1, 1, 0.92)
      ..stopRgb(1, 0.45, 0.55, 1);
    c.setSource(g);
    c.fill();
    i++;
  }
  glow(c, lx, top - 20 * s, 380 * s, const C3(1, 0.72, 0.35), 0.18);
}

/// Clay pot (round body, rim, painted bands, highlight, shadow).
void clayPot(Cx c, double px, double base, double s) {
  final py = base - 120 * s;
  softShadow(c, px + 40 * s, base, 110 * s, 18 * s, 0.45);
  c.newPath();
  c.moveTo(px - 38 * s, py - 92 * s);
  c.curveTo(px - 40 * s, py - 70 * s, px - 95 * s, py - 55 * s, px - 92 * s, py);
  c.curveTo(px - 90 * s, py + 70 * s, px - 50 * s, py + 118 * s, px, py + 120 * s);
  c.curveTo(px + 50 * s, py + 118 * s, px + 90 * s, py + 70 * s, px + 92 * s, py);
  c.curveTo(px + 95 * s, py - 55 * s, px + 40 * s, py - 70 * s, px + 38 * s, py - 92 * s);
  c.closePath();
  final g = RadialGradient(px - 40 * s, py - 20 * s, 8 * s, px + 10 * s, py + 10 * s, 140 * s)
    ..stopRgb(0, 0.93, 0.55, 0.33)
    ..stopRgb(0.45, 0.72, 0.34, 0.18)
    ..stopRgb(0.85, 0.40, 0.16, 0.08)
    ..stopRgb(1, 0.30, 0.12, 0.06);
  c.setSource(g);
  c.fill();
  for (final (yy, k) in [(py - 30 * s, const C3(0.95, 0.92, 0.85)), (py - 18 * s, const C3(0.15, 0.07, 0.04))]) {
    c.setLineWidth(4 * s);
    c.setRgba(k.r, k.g, k.b, 0.75);
    c.moveTo(px - 88 * s, yy);
    c.curveTo(px - 40 * s, yy + 14 * s, px + 40 * s, yy + 14 * s, px + 88 * s, yy);
    c.stroke();
  }
  glow(c, px - 45 * s, py - 15 * s, 30 * s, const C3(1, 0.95, 0.85), 0.55);
  c.save();
  c.translate(px, py - 92 * s);
  c.scale(1, 0.28);
  c.arc(0, 0, 44 * s, 0, 2 * pi);
  c.restore();
  _grad(c, px - 44 * s, 0, px + 44 * s, 0, [(0, const C3(0.9, 0.55, 0.34), 1), (1, const C3(0.4, 0.17, 0.08), 1)]);
  c.fill();
  c.save();
  c.translate(px, py - 92 * s);
  c.scale(1, 0.25);
  c.arc(0, 0, 33 * s, 0, 2 * pi);
  c.restore();
  c.setRgba(0.12, 0.05, 0.03);
  c.fill();
}

/// Steel ladle seen from the side, handle angle [ang] (radians), held at (x,y).
void ladle(Cx c, double x, double y, double s, double ang) {
  c.save();
  c.translate(x, y);
  c.rotate(ang);
  // handle
  _grad(c, 0, -5 * s, 0, 5 * s, [(0, const C3(0.55, 0.57, 0.6), 1), (0.35, const C3(0.95, 0.96, 0.98), 1), (1, const C3(0.35, 0.36, 0.4), 1)]);
  c.rectangle(-20 * s, -4 * s, 170 * s, 8 * s);
  c.fill();
  // bowl
  c.newPath();
  c.moveTo(150 * s, -6 * s);
  c.curveTo(150 * s, 40 * s, 220 * s, 40 * s, 220 * s, -6 * s);
  c.closePath();
  final g = LinearGradient(150 * s, -6 * s, 220 * s, 34 * s)
    ..stopRgb(0, 0.95, 0.96, 0.98)
    ..stopRgb(0.5, 0.6, 0.62, 0.66)
    ..stopRgb(1, 0.3, 0.31, 0.34);
  c.setSource(g);
  c.fill();
  c.setRgba(1, 1, 1, 0.8);
  c.setLineWidth(2 * s);
  c.moveTo(156 * s, -6 * s);
  c.lineTo(214 * s, -6 * s);
  c.stroke();
  c.restore();
}

void _chart(Cx c, double x, double y, double w, double h) {
  // paper with curled corner, tape, hand-drawn drawings
  softShadow(c, x + w / 2 + 8, y + h + 6, w * 0.55, 10, 0.25);
  _grad(c, x, y, x + w, y + h, [(0, const C3(0.99, 0.97, 0.9), 1), (1, const C3(0.9, 0.86, 0.76), 1)]);
  _poly(c, [(x, y), (x + w, y + 4), (x + w - 6, y + h), (x + 4, y + h - 3)]);
  c.fill();
  c.setRgba(1, 0.95, 0.7, 0.55);
  c.rectangle(x + w / 2 - 30, y - 10, 60, 20);
  c.fill();
  // drawing 1: smiling woman face
  c.setLineWidth(4);
  c.setRgba(0.15, 0.2, 0.55);
  final fx = x + w * 0.27, fy = y + h * 0.36;
  c.arc(fx, fy, 40, 0, 2 * pi);
  c.stroke();
  c.arc(fx, fy - 46, 16, 0, 2 * pi);
  c.stroke();
  c.arc(fx - 14, fy - 8, 4, 0, 2 * pi);
  c.fill();
  c.arc(fx + 14, fy - 8, 4, 0, 2 * pi);
  c.fill();
  c.arc(fx, fy + 6, 18, 0.3, pi - 0.3);
  c.stroke();
  // drawing 2: ladle
  c.setRgba(0.6, 0.1, 0.1);
  final lx = x + w * 0.72, ly = y + h * 0.22;
  c.moveTo(lx, ly);
  c.lineTo(lx, ly + 90);
  c.stroke();
  c.arc(lx, ly + 108, 20, 0, pi);
  c.stroke();
  // arrows + "= PAIN" stars
  c.setRgba(0.1, 0.1, 0.1);
  for (final (ax, ay) in [(fx + 50, fy), (lx - 46, ly + 60)]) {
    c.moveTo(ax, ay);
    c.lineTo(ax + 30, ay);
    c.moveTo(ax + 22, ay - 7);
    c.lineTo(ax + 30, ay);
    c.lineTo(ax + 22, ay + 7);
    c.stroke();
  }
  c.setRgba(0.75, 0.1, 0.1);
  for (var k = 0; k < 3; k++) {
    final sx = lx - 40 + k * 40.0, sy = y + h * 0.86;
    for (var j = 0; j < 5; j++) {
      final a = j * 2 * pi / 5 - pi / 2;
      c.moveTo(sx, sy);
      c.lineTo(sx + math.cos(a) * 14, sy + math.sin(a) * 14);
    }
    c.stroke();
  }
}

void _woodBlock(Cx c, double x, double y, double w, double h, {C3 lit = const C3(0.6, 0.36, 0.18), C3 dark = const C3(0.3, 0.16, 0.07)}) {
  _grad(c, x, y, x, y + h, [(0, lit, 1), (1, dark, 1)]);
  c.rectangle(x, y, w, h);
  c.fill();
  final r = PyRandom((x * 7 + y).toInt());
  c.setLineWidth(1);
  for (var i = 0; i < (h / 4).ceil(); i++) {
    final yy = y + r.uniform(2, h - 2);
    c.setRgba(0.1, 0.04, 0.01, 0.12);
    c.moveTo(x, yy);
    c.curveTo(x + w * 0.3, yy + r.uniform(-3, 3), x + w * 0.7, yy + r.uniform(-3, 3), x + w, yy + r.uniform(-2, 2));
    c.stroke();
  }
  c.setRgba(1, 0.9, 0.7, 0.4);
  c.moveTo(x, y + 1);
  c.lineTo(x + w, y + 1);
  c.stroke();
}

void _jar(Cx c, double x, double base, double w, double h, C3 k, C3 fill) {
  softShadow(c, x + w * 0.3, base, w * 0.7, 6, 0.3);
  _grad(c, x - w / 2, 0, x + w / 2, 0, [(0, k * 0.55, 1), (0.3, k, 1), (0.45, const C3(1, 1, 1), 0.9), (0.6, k, 1), (1, k * 0.4, 1)]);
  c.rectangle(x - w / 2, base - h, w, h);
  c.fill();
  c.setRgba(fill.r, fill.g, fill.b, 0.85);
  c.rectangle(x - w / 2 + 3, base - h * 0.7, w - 6, h * 0.7 - 3);
  c.fill();
  c.setRgba(0.35, 0.2, 0.1);
  c.rectangle(x - w / 2 - 2, base - h - 8, w + 4, 9);
  c.fill();
}

void paintPlace4(Cx c, String name) {
  switch (name) {
    case 'murugan_room':
      _plaster(c, 560, const C3(0.70, 0.58, 0.46), const C3(0.84, 0.70, 0.52), 980, 250, 41);
      _floor(c, 560, const C3(0.34, 0.13, 0.09), const C3(0.52, 0.23, 0.16), 900, 42);
      _window(c, 860, 130, 300, 250);
      _chart(c, 330, 140, 330, 300);
      // wooden shelf with a brass pot
      softShadow(c, 160, 300, 120, 8, 0.3);
      _woodBlock(c, 40, 270, 260, 22);
      _jar(c, 110, 270, 46, 60, const C3(0.85, 0.62, 0.2), const C3(0.85, 0.62, 0.2));
      _jar(c, 200, 270, 34, 44, const C3(0.6, 0.62, 0.66), const C3(0.6, 0.62, 0.66));
      // sleeping mat
      _grad(c, 0, 600, 0, 690, [(0, const C3(0.78, 0.62, 0.36), 1), (1, const C3(0.6, 0.45, 0.24), 1)]);
      _poly(c, [(120, 610), (760, 610), (820, 690), (60, 690)]);
      c.fill();
      c.setLineWidth(2);
      for (var i = 0; i < 18; i++) {
        c.setRgba(0.45, 0.32, 0.15, 0.35);
        c.moveTo(120 + i * 35.6, 610);
        c.lineTo(60 + i * 42.2, 690);
        c.stroke();
      }
      clayPot(c, 1150, 640, 0.55);
    case 'shop':
      _plaster(c, 520, const C3(0.62, 0.66, 0.58), const C3(0.76, 0.78, 0.66), 300, 200, 51);
      _floor(c, 520, const C3(0.30, 0.22, 0.16), const C3(0.46, 0.35, 0.25), 400, 52);
      // shelves of jars
      for (var row = 0; row < 3; row++) {
        final y = 180.0 + row * 110;
        softShadow(c, 950, y + 4, 300, 8, 0.25);
        _woodBlock(c, 680, y, 560, 18);
        for (var i = 0; i < 7; i++) {
          final hues = [const C3(0.9, 0.7, 0.2), const C3(0.8, 0.35, 0.2), const C3(0.5, 0.65, 0.3), const C3(0.95, 0.9, 0.8)];
          _jar(c, 720 + i * 76.0, y, 46, 70, const C3(0.78, 0.86, 0.9), hues[(i + row) % 4]);
        }
      }
      // calendar
      c.setRgba(0.98, 0.97, 0.94);
      c.rectangle(380, 120, 150, 200);
      c.fill();
      c.setRgba(0.75, 0.12, 0.1);
      c.rectangle(380, 120, 150, 50);
      c.fill();
      c.setRgba(0.3, 0.3, 0.3, 0.5);
      for (var r = 0; r < 4; r++) {
        for (var k = 0; k < 5; k++) {
          c.rectangle(392.0 + k * 27, 185.0 + r * 32, 18, 18);
          c.fill();
        }
      }
      // counter (front), lit top edge, money box and scale
      softShadow(c, 520, 700, 520, 20, 0.45);
      _woodBlock(c, 0, 520, 1040, 40, lit: const C3(0.62, 0.38, 0.2), dark: const C3(0.42, 0.24, 0.1));
      _woodBlock(c, 0, 560, 1040, 160, lit: const C3(0.42, 0.24, 0.1), dark: const C3(0.24, 0.12, 0.05));
      for (var i = 0; i < 4; i++) {
        c.setRgba(0.15, 0.07, 0.02, 0.6);
        c.rectangle(40 + i * 250.0, 590, 200, 110);
        c.setLineWidth(5);
        c.stroke();
      }
      _woodBlock(c, 760, 470, 150, 50, lit: const C3(0.55, 0.15, 0.12), dark: const C3(0.3, 0.06, 0.05));
    case 'tree_world':
      // inside the tree: golden mist, glowing roots, mountains of lost things
      _grad(c, 0, 0, 0, 720, [(0, const C3(0.32, 0.18, 0.06), 1), (0.55, const C3(0.75, 0.52, 0.18), 1), (1, const C3(0.5, 0.3, 0.1), 1)]);
      c.paint();
      glow(c, 640, 330, 700, const C3(1, 0.85, 0.45), 0.5);
      final r = PyRandom(61);
      // root arches
      for (var i = 0; i < 9; i++) {
        final x0 = r.uniform(-100, 1380), w = r.uniform(120, 260);
        c.setLineWidth(r.uniform(18, 34));
        c.setRgba(0.36, 0.2, 0.08, 0.75);
        c.moveTo(x0, 0);
        c.curveTo(x0 + w * 0.3, 160, x0 + w * 0.6, 220, x0 + w, r.uniform(260, 420));
        c.stroke();
        c.setLineWidth(3);
        c.setRgba(1, 0.85, 0.4, 0.5);
        c.moveTo(x0 + 6, 0);
        c.curveTo(x0 + w * 0.3 + 6, 160, x0 + w * 0.6 + 6, 220, x0 + w + 4, r.uniform(260, 420));
        c.stroke();
      }
      // mountains of lost slippers, umbrellas, keys (left and right heaps)
      void heap(double cx, double base, double w, double h, int seed, String kind) {
        final q = PyRandom(seed);
        _grad(c, 0, base - h, 0, base, [(0, const C3(0.45, 0.3, 0.14), 1), (1, const C3(0.26, 0.15, 0.06), 1)]);
        c.newPath();
        c.moveTo(cx - w, base);
        c.curveTo(cx - w * 0.5, base - h * 0.9, cx + w * 0.4, base - h * 1.05, cx + w, base);
        c.closePath();
        c.fill();
        for (var i = 0; i < 70; i++) {
          final u = q.uniform(-0.92, 0.92), x = cx + u * w;
          final top = base - h * (1 - u * u) * 0.95;
          final y = q.uniform(top, base - 6);
          final hue = q.uniform(0, 1);
          final k = hue < 0.3 ? const C3(0.75, 0.2, 0.15) : hue < 0.55 ? const C3(0.2, 0.35, 0.6) : hue < 0.8 ? const C3(0.15, 0.12, 0.1) : const C3(0.85, 0.7, 0.3);
          c.save();
          c.translate(x, y);
          c.rotate(q.uniform(-1.2, 1.2));
          if (kind == 'slippers') {
            _grad(c, 0, -8, 0, 8, [(0, k * 1.2, 1), (1, k * 0.6, 1)]);
            ell(c, 0, 0, 22, 9);
            c.fill();
            c.setRgba(0.95, 0.95, 0.9, 0.8);
            c.setLineWidth(2.5);
            c.moveTo(-4, -7);
            c.curveTo(2, 2, 8, 2, 12, -6);
            c.stroke();
          } else {
            // closed umbrellas and keys
            if (hue < 0.7) {
              _grad(c, -6, 0, 6, 0, [(0, k * 0.6, 1), (0.4, k * 1.2, 1), (1, k * 0.5, 1)]);
              _poly(c, [(-6, -30), (6, -30), (3, 24), (-3, 24)]);
              c.fill();
              c.setRgba(0.25, 0.15, 0.08);
              c.setLineWidth(3);
              c.arc(-6, 30, 7, 0, pi);
              c.stroke();
            } else {
              c.setRgba(0.95, 0.78, 0.3);
              c.setLineWidth(3);
              c.arc(0, -8, 6, 0, 2 * pi);
              c.stroke();
              c.moveTo(0, -2);
              c.lineTo(0, 14);
              c.lineTo(5, 14);
              c.stroke();
            }
          }
          c.restore();
        }
        glow(c, cx - w * 0.3, base - h * 0.7, w * 0.6, const C3(1, 0.85, 0.45), 0.18);
      }

      // misty golden ground
      _grad(c, 0, 600, 0, 720, [(0, const C3(0.9, 0.7, 0.35), 1), (1, const C3(0.55, 0.36, 0.14), 1)]);
      c.rectangle(0, 610, 1280, 110);
      c.fill();
      glow(c, 640, 640, 500, const C3(1, 0.95, 0.7), 0.35);
      heap(170, 650, 300, 260, 62, 'slippers');
      heap(1120, 660, 280, 230, 63, 'umbrellas');
    case 'malli_night':
      _plaster(c, 560, const C3(0.20, 0.15, 0.13), const C3(0.30, 0.22, 0.17), 300, 380, 71);
      _floor(c, 560, const C3(0.14, 0.07, 0.05), const C3(0.24, 0.12, 0.08), 300, 72);
      _window(c, 880, 140, 260, 220, night: true);
      glow(c, 300, 420, 650, const C3(1, 0.62, 0.25), 0.35);
      brassLamp(c, 300, 640, 0.75, lit: false);
    case 'tree_door':
      // the golden tree trunk close, with a door-shaped glow in the bark
      _grad(c, 0, 0, 0, 720, [(0, const C3(0.62, 0.78, 0.95), 1), (1, const C3(0.92, 0.85, 0.65), 1)]);
      c.paint();
      _grad(c, 300, 0, 980, 0, [(0, const C3(0.3, 0.17, 0.07), 1), (0.35, const C3(0.62, 0.4, 0.16), 1), (0.6, const C3(0.48, 0.3, 0.12), 1), (1, const C3(0.22, 0.12, 0.05), 1)]);
      c.rectangle(300, 0, 680, 720);
      c.fill();
      final q = PyRandom(81);
      c.setLineWidth(3);
      for (var i = 0; i < 60; i++) {
        final x = q.uniform(310, 970);
        c.setRgba(0.15, 0.08, 0.02, q.uniform(0.15, 0.4));
        c.moveTo(x, 0);
        c.curveTo(x + q.uniform(-20, 20), 240, x + q.uniform(-20, 20), 480, x + q.uniform(-15, 15), 720);
        c.stroke();
      }
      // bark ridges catch the light on their left edges
      for (var i = 0; i < 26; i++) {
        final x = q.uniform(320, 960);
        c.setRgba(1, 0.85, 0.5, q.uniform(0.08, 0.2));
        c.setLineWidth(2);
        c.moveTo(x, 0);
        c.curveTo(x + q.uniform(-20, 20), 240, x + q.uniform(-20, 20), 480, x + q.uniform(-15, 15), 720);
        c.stroke();
      }
      _grad(c, 0, 600, 0, 720, [(0, const C3(0.45, 0.55, 0.25), 1), (1, const C3(0.3, 0.38, 0.15), 1)]);
      c.rectangle(0, 610, 1280, 110);
      c.fill();
      // roots flaring into the ground
      for (final (x0, dx) in const [(320.0, -200.0), (420.0, -90.0), (860.0, 90.0), (960.0, 210.0)]) {
        _grad(c, x0, 560, x0 + dx, 700, [(0, const C3(0.5, 0.32, 0.13), 1), (1, const C3(0.25, 0.14, 0.05), 1)]);
        c.newPath();
        c.moveTo(x0 - 40, 540);
        c.curveTo(x0, 600, x0 + dx * 0.6, 630, x0 + dx, 660);
        c.lineTo(x0 + dx * 0.9, 676);
        c.curveTo(x0 + dx * 0.4, 660, x0 + 20, 650, x0 + 60, 600);
        c.closePath();
        c.fill();
      }
      softShadow(c, 640, 690, 520, 30, 0.35);
      // golden canopy edge at the top
      for (var i = 0; i < 160; i++) {
        final x = q.uniform(-40, 1320), y = q.uniform(-30, 90);
        final g = RadialGradient(x - 6, y - 6, 2, x, y, 30)
          ..stopRgb(0, 1, 0.92, 0.55)
          ..stopRgb(1, 0.78, 0.55, 0.12);
        c.setSource(g);
        ell(c, x, y, 30, 18);
        c.fill();
      }
      glow(c, 640, 60, 600, const C3(1, 0.85, 0.4), 0.3);
    default:
      throw ArgumentError('Unknown place: $name');
  }
}
