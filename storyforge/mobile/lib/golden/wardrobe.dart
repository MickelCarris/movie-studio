// The clothes. Every garment is a sheet of cloth with its own folds: light falls
// on each fold, silk shines, borders, motifs, seams and jewellery lie on the
// cloth and move with it. The colours come from the character's look, so new
// characters are dressed just as well.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'arms.dart' show Pt;
import 'art.dart';
import 'cx.dart';
import 'motion.dart';

typedef Place = Pt Function(double f, double v);

double _sin(double x) => math.sin(x);
double _cos(double x) => math.cos(x);
double _mix(double a, double b, double q) => a + (b - a) * q;
double _lum(C3 k) => k.r * 0.3 + k.g * 0.59 + k.b * 0.11;
Pt _bez(Pt a, Pt b, Pt c, Pt d, double t) {
  final s = 1 - t, k0 = s * s * s, k1 = 3 * s * s * t, k2 = 3 * s * t * t, k3 = t * t * t;
  return (a.$1 * k0 + b.$1 * k1 + c.$1 * k2 + d.$1 * k3, a.$2 * k0 + b.$2 * k1 + c.$2 * k2 + d.$2 * k3);
}

const zari = C3(0.87, 0.66, 0.24);

/// Gold thread, or a darker one on cloth that is nearly gold itself.
C3 _thread(C3 cloth, C3 accent) => (cloth.r - zari.r).abs() + (cloth.g - zari.g).abs() + (cloth.b - zari.b).abs() < 0.42 ? accent : zari;

void _on(Cx c, void Function(ui.Canvas cv) draw) {
  c.cv.save();
  c.cv.transform(c.ctm.m4());
  draw(c.cv);
  c.cv.restore();
}

ui.Color _col(C3 k, [double a = 1]) => col(k.r.clamp(0.0, 1.0), k.g.clamp(0.0, 1.0), k.b.clamp(0.0, 1.0), a);

/// [k] with the light falling on it; ([nx], [ny]) = which way the surface looks.
C3 lit(Cx c, C3 k, double nx, double ny, {double shine = 0, double dark = 0.4}) {
  final m = c.ctm.det() < 0 ? -1.0 : 1.0;
  final lx = (c.lightX * m).clamp(-1.0, 1.0) * 0.62, ly = -c.lightY.abs().clamp(0.2, 1.0) * 0.5, lz = math.sqrt(math.max(0.1, 1 - lx * lx - ly * ly));
  final n2 = nx * nx + ny * ny, s = n2 > 0.94 ? math.sqrt(0.94 / n2) : 1.0;
  final x = nx * s, y = ny * s, z = math.sqrt(math.max(0.06, 1 - x * x - y * y));
  final d = math.max(0.0, x * lx + y * ly + z * lz), a = dark + (1.16 - dark) * d;
  // shadows of coloured cloth stay full of colour
  double ch(double v) => a >= 1 ? v + (1 - v) * (a - 1) * 0.55 : v * math.pow(a, 1.25 - 0.45 * v).toDouble();
  var r = ch(k.r), g = ch(k.g), b = ch(k.b);
  if (shine > 0) {
    final hz = lz + 1, hl = math.sqrt(lx * lx + ly * ly + hz * hz), h = math.max(0.0, (x * lx + y * ly + z * hz) / hl);
    final sp = math.pow(h, 26).toDouble() * shine;
    r += (1 - r) * sp;
    g += (0.96 - g) * sp;
    b += (0.82 - b) * sp;
  }
  return C3(r, g, b);
}

ui.Path _rim(Place at, int cols, int rows) {
  final p = ui.Path();
  void to(Pt q, bool first) => first ? p.moveTo(q.$1, q.$2) : p.lineTo(q.$1, q.$2);
  for (var i = 0; i <= cols; i++) {
    to(at(i / cols, 0), i == 0);
  }
  for (var j = 1; j <= rows; j++) {
    to(at(1, j / rows), false);
  }
  for (var i = cols - 1; i >= 0; i--) {
    to(at(i / cols, 1), false);
  }
  for (var j = rows - 1; j > 0; j--) {
    to(at(0, j / rows), false);
  }
  return p..close();
}

/// A sheet of cloth: [at] gives its shape, [tint] the lit colour of each point.
/// [on] draws on the cloth (it is cut off at the edge of the sheet).
void sheet(Cx c, Place at, C3 Function(double f, double v) tint,
    {int cols = 26, int rows = 8, double edge = 0, C3? line, double a = 1, void Function(ui.Canvas cv)? on}) {
  // small on the picture: no more points than there is to see
  final p0 = at(0, 0.5), p1 = at(1, 0.5), p2 = at(0.5, 0), p3 = at(0.5, 1), px = math.sqrt(c.ctm.det().abs());
  double far(Pt a, Pt b) => math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2)) * px;
  cols = math.min(cols, math.max(6, (far(p0, p1) / 1.7).ceil()));
  rows = math.min(rows, math.max(4, (far(p2, p3) / 2.2).ceil()));
  final rim = _rim(at, cols, math.max(rows, 6));
  final n = (cols + 1) * (rows + 1), pos = Float32List(n * 2), ink_ = Int32List(n), idx = Uint16List(cols * rows * 6);
  var i = 0;
  for (var j = 0; j <= rows; j++) {
    for (var k = 0; k <= cols; k++, i++) {
      // a hair wider than the shape, whose smooth edge cuts it
      final f = k == 0 ? -0.012 : k == cols ? 1.012 : k / cols, v = j == 0 ? -0.012 : j == rows ? 1.012 : j / rows, p = at(f, v);
      pos[i * 2] = p.$1;
      pos[i * 2 + 1] = p.$2;
      ink_[i] = _col(tint(k / cols, j / rows), a).value;
    }
  }
  var w = 0;
  for (var j = 0; j < rows; j++) {
    for (var k = 0; k < cols; k++) {
      final q = j * (cols + 1) + k;
      for (final e in [q, q + 1, q + cols + 1, q + 1, q + cols + 2, q + cols + 1]) {
        idx[w++] = e;
      }
    }
  }
  _on(c, (cv) {
    cv.save();
    cv.clipPath(rim);
    final mesh = ui.Vertices.raw(ui.VertexMode.triangles, pos, colors: ink_, indices: idx);
    cv.drawVertices(mesh, ui.BlendMode.dst, ui.Paint());
    mesh.dispose();
    on?.call(cv);
    cv.restore();
    if (edge > 0) {
      cv.drawPath(
          rim,
          ui.Paint()
            ..style = ui.PaintingStyle.stroke
            ..strokeWidth = edge * 0.62 // a soft edge, not an ink line
            ..strokeJoin = ui.StrokeJoin.round
            ..color = _col(line ?? const C3(0.12, 0.07, 0.05), 0.72 * a));
    }
  });
}

ui.Path _along(Place at, double v, {double from = 0, double to = 1, int n = 26}) {
  final p = ui.Path();
  for (var i = 0; i <= n; i++) {
    final q = at(_mix(from, to, i / n), v);
    i == 0 ? p.moveTo(q.$1, q.$2) : p.lineTo(q.$1, q.$2);
  }
  return p;
}

ui.Path _down(Place at, double f, {double from = 0, double to = 1, int n = 12}) {
  final p = ui.Path();
  for (var i = 0; i <= n; i++) {
    final q = at(f, _mix(from, to, i / n));
    i == 0 ? p.moveTo(q.$1, q.$2) : p.lineTo(q.$1, q.$2);
  }
  return p;
}

ui.Paint _pen(C3 k, double w, [double a = 1]) => ui.Paint()
  ..style = ui.PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = ui.StrokeCap.round
  ..strokeJoin = ui.StrokeJoin.round
  ..color = _col(k, a);
ui.Paint _fill(C3 k, [double a = 1]) => ui.Paint()..color = _col(k, a);

/// Stitches: short dashes along a line of the cloth.
void _stitch(ui.Canvas cv, Place at, double v, double u, C3 k, {double from = 0, double to = 1, int n = 22}) {
  final p = ui.Path();
  for (var i = 0; i < n; i++) {
    final a = at(_mix(from, to, (i + 0.2) / n), v), b = at(_mix(from, to, (i + 0.75) / n), v);
    p
      ..moveTo(a.$1, a.$2)
      ..lineTo(b.$1, b.$2);
  }
  cv.drawPath(p, _pen(k, 0.22 * u, 0.7));
}

/// A woven border from [v0] to the hem: ground, gold lines, a row of motifs and
/// temple points standing on it.
void _border(ui.Canvas cv, Cx c, Place at, C3 Function(double f, double v, C3 k) tint, double v0, double u, C3 ground, C3 gold,
    {int motifs = 14, bool temple = true, double v1 = 1}) {
  final h = v1 - v0;
  const n = 40;
  // the ground, piece by piece, so every fold keeps its light
  for (var i = 0; i < n; i++) {
    final a = i / n, b = (i + 1.06) / n;
    final p = ui.Path()
      ..moveTo(at(a, v0).$1, at(a, v0).$2)
      ..lineTo(at(b, v0).$1, at(b, v0).$2)
      ..lineTo(at(b, v1 + 0.02).$1, at(b, v1 + 0.02).$2)
      ..lineTo(at(a, v1 + 0.02).$1, at(a, v1 + 0.02).$2)
      ..close();
    cv.drawPath(p, _fill(tint((a + b) / 2, 0.95, ground)));
  }
  void goldLine(double v, double w) {
    for (var i = 0; i < n; i += 2) {
      cv.drawPath(_along(at, v, from: i / n, to: (i + 2.1) / n, n: 2), _pen(tint((i + 1) / n, 0.95, gold), w));
    }
  }

  goldLine(v0, 0.55 * u);
  goldLine(v0 + h * 0.17, 0.28 * u);
  goldLine(v1 - h * 0.2, 0.28 * u);
  goldLine(v1 - h * 0.05, 0.8 * u);
  final mo = ui.Path(), tri = ui.Path();
  for (var i = 0; i < motifs; i++) {
    final f = (i + 0.5) / motifs, w = 0.33 / motifs, m = v0 + h * 0.48, d = h * 0.2;
    final a = at(f - w, m), b = at(f, m - d), e = at(f + w, m), g = at(f, m + d);
    mo
      ..moveTo(a.$1, a.$2)
      ..lineTo(b.$1, b.$2)
      ..lineTo(e.$1, e.$2)
      ..lineTo(g.$1, g.$2)
      ..close();
    if (!temple) continue;
    for (final o in const [-0.25, 0.25]) {
      final l = at(f + (o - 0.25) / motifs, v0), t = at(f + o / motifs, v0 - h * 0.34), r = at(f + (o + 0.25) / motifs, v0);
      tri
        ..moveTo(l.$1, l.$2)
        ..lineTo(t.$1, t.$2)
        ..lineTo(r.$1, r.$2)
        ..close();
    }
  }
  cv.drawPath(tri, _fill(tint(0.4, 0.9, ground)));
  cv.drawPath(tri, _pen(gold, 0.16 * u, 0.7));
  cv.drawPath(mo, _fill(gold, 0.95));
}

/// Small woven flowers spread over the cloth.
void _buttas(ui.Canvas cv, Place at, double u, C3 k, {int across = 9, int down = 6, double from = 0.06, double to = 0.72, double size = 0.75, bool Function(double f)? where}) {
  final p = ui.Path(), o = ui.Path();
  for (var j = 0; j < down; j++) {
    for (var i = 0; i < across; i++) {
      final f = (i + (j.isEven ? 0.3 : 0.8)) / across, v = _mix(from, to, (j + 0.5) / down);
      if (f > 0.97 || where != null && !where(f)) continue;
      final (x, y) = at(f, v);
      final squeeze = math.max(0.35, _sin(math.pi * f)), s = size * u;
      for (final (dx, dy) in const [(0.0, -0.75), (0.62, 0.0), (0.0, 0.75), (-0.62, 0.0)]) {
        p.addOval(ui.Rect.fromCenter(center: ui.Offset(x + dx * s * squeeze, y + dy * s), width: s * (dx == 0 ? 0.55 : 0.85) * squeeze, height: s * (dx == 0 ? 0.85 : 0.55)));
      }
      o.addOval(ui.Rect.fromCircle(center: ui.Offset(x, y), radius: s * 0.2));
    }
  }
  cv.drawPath(p, _fill(k, 0.8));
  cv.drawPath(o, _fill(k * 0.55, 0.8));
}

/// Pleats falling round a body: how the cloth looks to the side at ([f], [v]).
double _pleat(double f, double v, int n, double deep) {
  final w = f + 0.012 * _sin(f * 19) + 0.006 * _sin(v * 5 + f * 31);
  return _sin(2 * math.pi * n * w + 0.7 * _sin(2 * math.pi * n * w)) * deep;
}

/// Round the body: 0..1 across the front to -1..1 on the picture.
double _round(double f) => _sin((f - 0.5) * math.pi * 0.94) / _sin(math.pi * 0.47);

/// Wrinkles of a loose shirt: pulled from the armpits, gathered at the waist.
(double, double) _wrinkle(double f, double v, double lift) {
  final s = (f - 0.5) * 2;
  final pit = _sin(13 * (v * 0.9 + s.abs() * 0.75) + 1.2) * s.abs() * math.exp(-math.pow((v - 0.34) / 0.3, 2)) * (0.32 + 0.4 * lift);
  final waist = _sin(9 * f * math.pi + 3 * v) * math.max(0.0, v - 0.55) * 0.42;
  final belly = _sin(7 * v + 4 * s + 0.6) * 0.1;
  return (pit * -s.sign + waist, pit * 0.8 + belly);
}

// ------------------------------------------------------------------ jewellery

void _necklace(ui.Canvas cv, double x, double y, double w, double deep, double u, C3 gold, {bool pendant = true, int rows = 1}) {
  for (var r = 0; r < rows; r++) {
    final d = deep * (1 + r * 0.55), n = 17 + 6 * r;
    for (var i = 0; i <= n; i++) {
      final q = i / n * 2 - 1, px = x + q * w, py = y + d * (1 - q * q);
      cv.drawCircle(ui.Offset(px, py), 0.42 * u, _fill(gold * 0.55));
      cv.drawCircle(ui.Offset(px - 0.08 * u, py - 0.08 * u), 0.33 * u, _fill(gold));
      cv.drawCircle(ui.Offset(px - 0.12 * u, py - 0.14 * u), 0.11 * u, _fill(const C3(1, 0.97, 0.8)));
    }
    if (pendant && r == rows - 1) {
      cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, y + d + 1.2 * u), width: 1.9 * u, height: 2.2 * u), _fill(gold * 0.6));
      cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, y + d + 1.1 * u), width: 1.6 * u, height: 1.9 * u), _fill(gold));
      cv.drawCircle(ui.Offset(x, y + d + 1.15 * u), 0.5 * u, _fill(const C3(0.75, 0.08, 0.14)));
      cv.drawCircle(ui.Offset(x - 0.15 * u, y + d + 1 * u), 0.15 * u, _fill(const C3(1, 0.8, 0.8)));
    }
  }
}

/// Bangles round a wrist: ([x], [y]) the wrist, [ang] where the forearm points.
void bangles(Cx c, double x, double y, double ang, double w, double u, List<C3> rings) {
  _on(c, (cv) {
    cv.translate(x, y);
    cv.rotate(ang);
    for (var i = 0; i < rings.length; i++) {
      final at = -i * 0.95 * u, r = ui.Rect.fromCenter(center: ui.Offset(at, 0), width: 1.5 * u, height: w + 0.8 * u);
      cv.drawArc(r, -math.pi / 2, math.pi, false, _pen(rings[i] * 0.5, 0.95 * u)..strokeCap = ui.StrokeCap.butt);
      cv.drawArc(r, -math.pi / 2, math.pi, false, _pen(rings[i], 0.62 * u)..strokeCap = ui.StrokeCap.butt);
      cv.drawArc(r, -0.75, 0.55, false, _pen(const C3(1, 0.98, 0.88), 0.26 * u, 0.9));
    }
  });
}

void earring(Cx c, double x, double y, double r, C3 gold, {double swing = 0}) {
  _on(c, (cv) {
    cv.drawCircle(ui.Offset(x, y), r * 0.075, _fill(gold * 0.6));
    cv.drawCircle(ui.Offset(x, y), r * 0.058, _fill(gold));
    cv.translate(x, y);
    cv.rotate(swing);
    final bell = ui.Path()
      ..moveTo(-r * 0.03, r * 0.07)
      ..cubicTo(-r * 0.12, r * 0.12, -r * 0.12, r * 0.2, -r * 0.13, r * 0.23)
      ..lineTo(r * 0.13, r * 0.23)
      ..cubicTo(r * 0.12, r * 0.2, r * 0.12, r * 0.12, r * 0.03, r * 0.07)
      ..close();
    cv.drawPath(bell, _fill(gold));
    cv.drawPath(bell, _pen(gold * 0.5, r * 0.018));
    for (var i = -2; i <= 2; i++) {
      cv.drawCircle(ui.Offset(i * r * 0.055, r * 0.265), r * 0.026, _fill(gold * 0.85));
    }
  });
}

// ------------------------------------------------------------------ limbs

/// A leg or an arm as one rounded shape through [line] (x, y, width).
void limb(Cx c, List<(double, double, double)> line, C3 k, double u, {double edge = 0.55, C3 Function(double f, double v, double nx, double ny)? tint, int cols = 8, int rows = 14}) {
  (Pt, Pt, double) cut(double v) {
    final q = v.clamp(0.0, 1.0) * (line.length - 1), i = math.min(q.floor(), line.length - 2), s = q - i;
    final a = line[i], b = line[i + 1], p = line[math.max(0, i - 1)], n = line[math.min(line.length - 1, i + 2)];
    double cr(double p0, double p1, double p2, double p3) => 0.5 * (2 * p1 + (p2 - p0) * s + (2 * p0 - 5 * p1 + 4 * p2 - p3) * s * s + (3 * p1 - p0 - 3 * p2 + p3) * s * s * s);
    double dr(double p0, double p1, double p2, double p3) => 0.5 * ((p2 - p0) + 2 * (2 * p0 - 5 * p1 + 4 * p2 - p3) * s + 3 * (3 * p1 - p0 - 3 * p2 + p3) * s * s);
    final x = cr(p.$1, a.$1, b.$1, n.$1), y = cr(p.$2, a.$2, b.$2, n.$2), w = cr(p.$3, a.$3, b.$3, n.$3);
    var dx = dr(p.$1, a.$1, b.$1, n.$1), dy = dr(p.$2, a.$2, b.$2, n.$2);
    final l = math.max(1e-6, math.sqrt(dx * dx + dy * dy));
    dx /= l;
    dy /= l;
    return ((x, y), (dx, dy), w);
  }

  Pt at(double f, double v) {
    final (p, d, w) = cut(v);
    final s = (0.5 - f) * w;
    return (p.$1 - d.$2 * s, p.$2 + d.$1 * s);
  }

  sheet(c, at, (f, v) {
    final (_, d, _) = cut(v);
    final s = (0.5 - f) * 1.7;
    return tint != null ? tint(f, v, -d.$2 * s, d.$1 * s) : lit(c, k, -d.$2 * s, d.$1 * s, shine: 0.1, dark: 0.42);
  }, cols: cols, rows: rows, edge: edge * u, line: k * 0.42);
}

/// A bare foot seen from the front, toes and all. [s]: the side it points to.
void footFront(Cx c, double x, double y, double s, double u, C3 k, {double turn = 0}) {
  _on(c, (cv) {
    cv.translate(x, y);
    cv.rotate(turn);
    cv.scale(s, 1);
    final p = ui.Path()
      ..moveTo(-2.1 * u, -3.4 * u)
      ..cubicTo(-3.1 * u, -1.5 * u, -3.3 * u, 0.3 * u, -2.6 * u, 1 * u)
      ..cubicTo(-1 * u, 1.9 * u, 2.6 * u, 1.7 * u, 4.1 * u, 0.8 * u)
      ..cubicTo(4.6 * u, -0.4 * u, 3.2 * u, -2.2 * u, 2 * u, -3.4 * u)
      ..close();
    final toes = [for (var i = 0; i < 5; i++) (ui.Offset((-1.95 + i * 1.36) * u, (1.05 + 0.16 * i - 0.09 * i * i) * u), (1.02 - i * 0.1) * u)];
    for (final (o, r) in toes) {
      cv.drawCircle(o, r + 0.28 * u, _fill(k * 0.42));
    }
    cv.drawPath(p, _pen(k * 0.42, 0.6 * u));
    cv.drawPath(p, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(0, -3.4 * u), ui.Offset(0, 1.6 * u), [_col(k * 0.78), _col(k * 1.12)]));
    for (final (o, r) in toes) {
      cv.drawCircle(o, r, _fill(k * 1.08));
      cv.drawOval(ui.Rect.fromCenter(center: o.translate(0, 0.1 * u), width: r * 1.05, height: r * 0.85), _fill(C3(math.min(1, k.r * 1.5), math.min(1, k.g * 1.45), math.min(1, k.b * 1.5)), 0.75));
    }
  });
}

/// The neck and chest that a neckline leaves free.
void _neckline(ui.Canvas cv, Cx c, double x, double y, double w, double deep, double u, C3 skin, C3 band, C3? gold, {double thick = 1.1}) {
  final p = ui.Path()
    ..moveTo(x - w * 0.8, y - 2.3 * u)
    ..cubicTo(x - w * 1.12, y + deep * 0.1, x - w * 0.8, y + deep, x, y + deep)
    ..cubicTo(x + w * 0.8, y + deep, x + w * 1.12, y + deep * 0.1, x + w * 0.8, y - 2.3 * u);
  cv.drawPath(ui.Path.from(p)..close(), ui.Paint()..shader = ui.Gradient.linear(ui.Offset(x, y - 1.8 * u), ui.Offset(x, y + deep), [_col(skin * 0.7), _col(skin * 0.86), _col(skin * 1.02)], const [0, 0.35, 1]));
  cv.drawPath(p, _pen(band * 0.4, (thick + 0.5) * u));
  cv.drawPath(p, _pen(band, thick * u));
  if (gold != null) cv.drawPath(p, _pen(gold, 0.32 * u));
}

// ------------------------------------------------------------------ front and back

/// What somebody wears, from the front or the back. ([hx], [shy]) is the middle
/// between the shoulders, ([x], [y]) where they stand.
void frontDress(Cx c, CharLook lk, Figure mo, double u,
    {required double hx, required double shy, required double x, required double y, required double hips, required double liftL, required double liftR,
    bool back = false, bool kneel = false, Map<int, double> knees = const {}}) {
  double breath(double f, double v) => (liftL * (1 - f) + liftR * f) * v;
  final line = lk.top * 0.3;
  switch (lk.body) {
    case 'malli':
      final wy = shy + 13 * u, hem = kneel ? y - 0.5 * u : y - 13 * u;
      final q = mo.cloth('skirt', hx - 9.5 * u, hx + 9.5 * u, wy, x - 19 * u, x + 19 * u, hem, stiff: 40, drag: 1.5, calm: 8.5, g: 0.45, most: 8);
      const n = 11;
      Pt skirt(double f, double v) {
        final s = _round(f), w = 9.6 + 9.2 * math.pow(v.clamp(0.0, 1.1), 0.85) + 1.3 * _sin(math.pi * math.min(1.0, math.max(0, v) * 2.4));
        final wave = _cos(2 * math.pi * n * f) * 0.55 * v;
        return q(_mix(hx, x, v) + s * w * u, _mix(wy, hem, v) + (2.4 * (1 - s * s) * v + wave) * u);
      }

      final red = lk.accent, gold = _thread(lk.bottom, lk.accent), sw = q.swing;
      C3 silk(double f, double v, C3 k) => lit(c, k, (f - 0.5) * 1.35 + _pleat(f, v, n, (0.3 + 0.4 * v) * (1 + 0.2 * sw)), 0.12 - 0.25 * (1 - v), shine: 0.42, dark: 0.36);
      // the dark inside of the skirt behind the legs is painted before the legs
      sheet(c, skirt, (f, v) => silk(f, v, lk.bottom), cols: 66, rows: 7, edge: 0.5 * u, line: lk.bottom * 0.32, on: (cv) {
        _buttas(cv, skirt, u, gold, across: 9, down: 4, from: 0.1, to: 0.7);
        _border(cv, c, skirt, silk, 0.79, u, red, zari, motifs: 15);
      });
      Pt top(double f, double v) {
        final s = (f - 0.5) * 2, w = 9.2 + 2.3 * _sin(math.pi * math.min(1.0, 0.12 + v * 0.62)) - 1.4 * math.max(0, v - 0.6);
        return (hx + s * w * u, shy - 0.9 * u * (1 - s * s) * (1 - v) + 14 * u * v - breath(f, v) * 0.5);
      }

      sheet(c, top, (f, v) {
        final (wx, wy_) = _wrinkle(f, v, math.max(liftL, liftR) / u);
        return lit(c, lk.top, (f - 0.5) * 1.5 + wx * 0.7 + _pleat(f, v, 7, 0.28 * math.max(0, v - 0.45)), -0.3 + 0.55 * v + wy_ * 0.6, shine: 0.34, dark: 0.38);
      }, cols: 30, rows: 10, edge: 0.5 * u, line: line, on: (cv) {
        _buttas(cv, top, u, gold, across: 6, down: 3, from: 0.42, to: 0.95, size: 0.55);
      });
      _on(c, (cv) {
        _neckline(cv, c, hx, shy, 5.4 * u, (back ? 6.2 : 4.6) * u, u, lk.skin, red, zari);
        if (back) {
          // a tied bow and its strings
          final by = shy + 5.4 * u;
          for (final s in const [-1.0, 1.0]) {
            cv.drawPath(ui.Path()..moveTo(hx, by)..cubicTo(hx + s * 2 * u, by + 2 * u, hx + s * 1 * u, by + 4 * u, hx + s * 1.6 * u, by + 6 * u), _pen(red, 0.5 * u));
            cv.drawCircle(ui.Offset(hx + s * 1.6 * u, by + 6.4 * u), 0.7 * u, _fill(zari));
          }
        } else {
          _necklace(cv, hx, shy - 0.6 * u, 4.6 * u, 3.5 * u, u, lk.jewel);
        }
      });
      Pt sash(double f, double v) {
        final a = top(f, 0.9), s = (f - 0.5) * 2;
        return (a.$1 + s * 0.35 * u, wy - 0.9 * u + (3.0 * v + 0.7 * (1 - s * s)) * u);
      }

      sheet(c, sash, (f, v) => lit(c, red, (f - 0.5) * 1.5, -0.5 + v, shine: 0.45), cols: 18, rows: 3, edge: 0.35 * u, line: red * 0.35, on: (cv) {
        cv.drawPath(_along(sash, 0.14), _pen(zari, 0.4 * u));
        cv.drawPath(_along(sash, 0.86), _pen(zari, 0.4 * u));
        for (var i = 0; i < 11; i++) {
          final p = sash((i + 0.5) / 11, 0.5);
          cv.drawCircle(ui.Offset(p.$1, p.$2), 0.32 * u, _fill(zari));
        }
      });

    case 'bala':
      // shorts: two legs, a seam, pockets and turned-up hems
      final wy = shy + 21 * u, base = lk.bottom;
      for (final s in const [-1.0, 1.0]) {
        final k = (knees[s.toInt()] ?? 0) * 0.8;
        Pt leg(double f, double v) {
          final e = v * v, l = _mix(0, 1.1 * u + (s > 0 ? k : -k), e), r = _mix(14.2 * u, 13.6 * u + (s > 0 ? k : -k), v);
          final f2 = s > 0 ? f : 1 - f;
          return (hips + s * (_mix(l, r, f2)), wy + 17 * u * v + _sin(math.pi * f) * 0.5 * u * v);
        }

        sheet(c, leg, (f, v) {
          final r = (f - 0.5) * 1.35;
          return lit(c, base, r + _sin(8 * v + 5 * f) * 0.16 + _pleat(f, v, 2, 0.2 * (1 - v)), _sin(11 * v + 3 * f * s) * 0.14, dark: 0.4);
        }, cols: 16, rows: 10, edge: 0.55 * u, line: base * 0.35, on: (cv) {
          for (var i = 0; i < 2; i++) {
            cv.drawPath(_along(leg, 0.86 + i * 0.012), _pen(i == 0 ? base * 0.45 : base * 1.35, (i == 0 ? 0.5 : 0.25) * u, 0.8));
          }
          _stitch(cv, leg, 0.95, u, base * 1.9);
          cv.drawPath(_down(leg, s > 0 ? 0.72 : 0.28, from: 0.3, to: 0.52), _pen(base * 0.4, 0.4 * u));
          final a = leg(s > 0 ? 0.72 : 0.28, 0.52), b = leg(s > 0 ? 0.99 : 0.01, 0.66);
          cv.drawLine(ui.Offset(a.$1, a.$2), ui.Offset(b.$1, b.$2), _pen(base * 0.4, 0.4 * u));
        });
      }
      final loose = mo.cloth('shirt', hx - 12 * u, hx + 12 * u, shy, x - 14 * u, x + 14 * u, shy + 27 * u, stiff: 130, drag: 2, calm: 9, g: 0.25, most: 3);
      Pt tee(double f, double v) {
        final s = (f - 0.5) * 2, vv = v.clamp(0.0, 1.0);
        final w = _bez((12, 0), (18, 0), (18.2, 0), (14.6, 0), vv).$1;
        final p = loose(_mix(hx, x, v) + s * w * u, shy + (-1.2 * (1 - s * s) * (1 - v) + 27.6 * v + 1.3 * (1 - s * s) * v) * u);
        return (p.$1, p.$2 - breath(f, v) * 2.4);
      }

      C3 knit(double f, double v, C3 k) {
        final (wx, wy_) = _wrinkle(f, v, math.max(liftL, liftR) / u);
        return lit(c, k, (f - 0.5) * 1.7 + wx, -0.42 + 0.95 * v + wy_, shine: 0.06, dark: 0.36);
      }

      sheet(c, tee, (f, v) => knit(f, v, lk.top), cols: 34, rows: 16, edge: 0.55 * u, line: line, on: (cv) {
        for (var i = 0; i < 5; i++) {
          // each stripe takes the light and the folds of the cloth under it
          final v0 = 0.17 + i * 0.176, v1 = v0 + 0.068;
          for (var j = 0; j < 24; j++) {
            final a = j / 24, b = (j + 1.08) / 24, p0 = tee(a, v0), p1 = tee(b, v0), p2 = tee(b, v1), p3 = tee(a, v1);
            cv.drawPath(ui.Path()..moveTo(p0.$1, p0.$2)..lineTo(p1.$1, p1.$2)..lineTo(p2.$1, p2.$2)..lineTo(p3.$1, p3.$2)..close(), _fill(knit((a + b) / 2, v0, lk.accent)));
          }
        }
        _stitch(cv, tee, 0.955, u, lk.top * 0.5, n: 30);
      });
      _on(c, (cv) {
        _neckline(cv, c, hx, shy, 6.6 * u, (back ? 1.4 : 3.2) * u, u, lk.skin, lk.top * 0.72, null, thick: 1.7);
        final p = ui.Path();
        for (var i = 1; i < 15; i++) {
          final q = i / 15 * 2 - 1, deep = (back ? 1.4 : 3.2) * u, px = hx + q * 6.6 * u, py = shy + deep * (1 - math.pow(q.abs(), 3.2));
          p
            ..moveTo(px, py - 0.7 * u)
            ..lineTo(px - q * 0.4 * u, py + 0.7 * u);
        }
        cv.drawPath(p, _pen(lk.top * 0.45, 0.2 * u, 0.7));
      });

    case 'grandma':
      final wy = shy + 18 * u, hem = y - 1.4 * u, gold = _thread(lk.top, lk.accent2);
      final hang = mo.cloth('saree', hx - 12.5 * u, hx + 12.5 * u, wy, x - 15 * u, x + 15 * u, hem, stiff: 62, drag: 2, calm: 9, g: 0.35, most: 6, legs: (_) => (x - 10.5 * u, x + 10.5 * u));
      C3 blouse(double f, double v) {
        final (wx, wy_) = _wrinkle(f, v, math.max(liftL, liftR) / u);
        return lit(c, lk.sleeve * 0.82, (f - 0.5) * 1.5 + wx * 0.6, -0.3 + 0.5 * v + wy_ * 0.5, shine: 0.25);
      }

      Pt top(double f, double v) {
        final s = (f - 0.5) * 2, w = 10 + 2.9 * _sin(math.pi * 0.5 * math.min(1.0, v * 1.5));
        return (hx + s * w * u, shy + (-1.0 * (1 - s * s) * (1 - v) + 20 * v) * u);
      }

      sheet(c, top, blouse, cols: 22, rows: 8, edge: 0.5 * u, line: line);
      _on(c, (cv) {
        _neckline(cv, c, hx, shy, 5.6 * u, (back ? 5.5 : 4.2) * u, u, lk.skin, lk.sleeve, gold, thick: 1.0);
        if (!back) _necklace(cv, hx - 0.4 * u, shy - 0.4 * u, 4.8 * u, 3.3 * u, u, lk.jewel, pendant: false, rows: 1);
      });
      bool front(double f) => !back && f > 0.34 && f < 0.66;
      Pt drape(double f, double v) {
        final s = _round(f), w = 12.9 + 2.5 * math.pow(v.clamp(0.0, 1.1), 1.4) - 0.5 * _sin(math.pi * v);
        final wave = front(f) ? _cos((f - 0.34) / 0.32 * 2 * math.pi * 5) * 0.4 * v : 0.0;
        final p = (_mix(hx, x, v) + s * w * u, _mix(wy, hem, v) + (1.6 * (1 - s * s) * v + wave) * u);
        return v <= 0 ? p : hang(p.$1, p.$2);
      }

      C3 silk(double f, double v, C3 k) {
        final body = (f - 0.5) * 1.45;
        // the pleats fall from the waist in front; round the hips the cloth is wrapped
        final fold_ = front(f) ? _sin((f - 0.34) / 0.32 * 2 * math.pi * 5) * (0.45 + 0.25 * v) : _sin(2 * math.pi * (2.1 * f + 1.5 * v) + 0.8) * 0.17 * (1 - 0.4 * v);
        return lit(c, k, body * (front(f) ? 0.6 : 1) + fold_, 0.05 - 0.2 * (1 - v), shine: 0.36, dark: 0.32);
      }

      sheet(c, drape, (f, v) => silk(f, v, lk.top), cols: 72, rows: 8, edge: 0.5 * u, line: line, on: (cv) {
        _buttas(cv, drape, u, gold, across: 11, down: 6, from: 0.08, to: 0.86, size: 0.6);
        _border(cv, c, drape, silk, 0.895, u, C3(lk.accent2.r * 0.92, lk.accent2.g * 0.9, lk.accent2.b), lk.top * 0.75, motifs: 18, temple: true);
        if (!back) {
          cv.drawPath(_down(drape, 0.662), _pen(lk.top * 0.3, 0.9 * u, 0.55));
          cv.drawPath(_down(drape, 0.652), _pen(gold, 0.75 * u));
        }
      });
      // the pallu: from the hip across the chest, over the shoulder, and down the back
      final a0 = back ? const [(-11.0, 1.0), (-12.5, 10.0), (-13.0, 20.0), (-13.5, 33.0)] : const [(2.6, -1.2), (0.0, 5.5), (-6.0, 9.0), (-12.9, 10.5)];
      final b0 = back ? const [(-1.0, -1.2), (0.0, 12.0), (1.0, 20.0), (1.0, 33.0)] : const [(10.4, 0.2), (12.6, 11.0), (6.0, 20.0), (-13.0, 22.5)];
      Pt at_(List<Pt> l, double v) => _bez(l[0], l[1], l[2], l[3], v.clamp(0.0, 1.0));
      final tail = back ? mo.cloth('pallu', hx - 12 * u, hx + 0.5 * u, shy + 4 * u, hx - 13 * u, hx + 1 * u, shy + 33 * u, stiff: 45, drag: 1.8, calm: 8, g: 0.6, most: 7) : null;
      Pt pallu(double f, double v) {
        final a = at_(a0, v), b = at_(b0, v), px = hx + _mix(a.$1, b.$1, f) * u, py = shy + _mix(a.$2, b.$2, f) * u;
        return tail == null ? (px, py) : tail(px, py);
      }

      C3 fall(double f, double v, C3 k) {
        final fo = _sin(2 * math.pi * 4.5 * f + 0.6 * _sin(5 * v)) * (0.5 - (back ? 0.1 : 0.22 * v));
        return lit(c, k, back ? fo : fo * 0.62 + 0.25 * (0.5 - v), back ? 0 : fo * 0.62 - 0.12, shine: 0.4, dark: 0.32);
      }

      _on(c, (cv) => cv.drawPath(_down(pallu, 1.0).shift(ui.Offset(0.3 * u, 0.8 * u)), _pen(const C3(0.08, 0.01, 0.02), 1.6 * u, 0.28)));
      sheet(c, pallu, (f, v) => fall(f, v, lk.accent), cols: 40, rows: 12, edge: 0.45 * u, line: line, on: (cv) {
        for (final f in back ? const [0.035, 0.965] : const [0.045, 0.955]) {
          for (var i = 0; i < 14; i++) {
            cv.drawPath(_down(pallu, f, from: i / 14, to: (i + 1.05) / 14, n: 2), _pen(fall(f, (i + 0.5) / 14, gold), 1.9 * u)..strokeCap = ui.StrokeCap.butt);
          }
          cv.drawPath(_down(pallu, f), _pen(lk.top * 0.7, 0.3 * u));
        }
        _buttas(cv, pallu, u, gold, across: 5, down: 8, from: 0.03, to: 0.97, size: 0.55, where: (f) => f > 0.12 && f < 0.9);
        if (back) _border(cv, c, pallu, fall, 0.8, u, C3(lk.accent2.r * 0.92, lk.accent2.g * 0.9, lk.accent2.b), lk.top * 0.75, motifs: 7);
      });

    case 'murugan':
      final wy = shy + 20 * u, hem = y - 1.8 * u;
      final q = mo.cloth('veshti', hx - 13 * u, hx + 13 * u, wy, x - 13 * u, x + 13 * u, hem, stiff: 58, drag: 2, calm: 9, g: 0.35, most: 6, legs: (_) => (x - 10.5 * u, x + 10.5 * u));
      Pt cloth_(double f, double v) {
        final s = _round(f), p = (_mix(hx, x, v) + s * (12.6 + 0.9 * _sin(math.pi * 0.7 * v)) * u, _mix(wy, hem, v) + (1.5 * (1 - s * s) * v + 0.3 * _cos(f * 34) * v) * u);
        return v <= 0 ? p : q(p.$1, p.$2);
      }

      C3 cotton(double f, double v, C3 k) {
        final soft = _sin(2 * math.pi * 4 * f + 1.4 * v) * 0.2 + _sin(2 * math.pi * 9 * f - v) * 0.12 * v, tuck = f > 0.5 && f < 0.72 ? _sin((f - 0.5) / 0.22 * 2 * math.pi * 3) * 0.32 * (1 - 0.3 * v) : 0.0;
        return lit(c, k, (f - 0.5) * 1.4 + soft + tuck, _sin(5 * v + 6 * f) * 0.08, dark: 0.4);
      }

      final stripe = lk.accent;
      sheet(c, cloth_, (f, v) => cotton(f, v, _white(lk.bottom)), cols: 60, rows: 8, edge: 0.5 * u, line: const C3(0.35, 0.32, 0.3), on: (cv) {
        for (final (v, w, k) in [(0.93, 1.7, zari), (0.955, 0.5, stripe), (0.905, 0.4, stripe)]) {
          for (var i = 0; i < 30; i++) {
            cv.drawPath(_along(cloth_, v, from: i / 30, to: (i + 1.05) / 30, n: 1), _pen(cotton((i + 0.5) / 30, v, k), w * u)..strokeCap = ui.StrokeCap.butt);
          }
        }
        if (!back) {
          // the end of the cloth, lapped over in front with its border
          Pt lap(double f, double v) => cloth_(_mix(0.6, 0.73, v * v * 0.8 + 0.1) + f, v);
          cv.drawPath(_down(lap, 0.02), _pen(const C3(0.2, 0.17, 0.2), 1.3 * u, 0.28));
          cv.drawPath(_down(lap, 0), _pen(zari * 0.95, 1.5 * u));
          cv.drawPath(_down(lap, -0.022), _pen(stripe, 0.45 * u));
        }
      });
      final loose = mo.cloth('shirt', hx - 12 * u, hx + 12 * u, shy, x - 14 * u, x + 14 * u, shy + 28 * u, stiff: 120, drag: 2, calm: 9, g: 0.25, most: 3.2);
      Pt shirt(double f, double v) {
        final s = (f - 0.5) * 2, w = _bez((12, 0), (15.4, 0), (15.6, 0), (14.4, 0), v.clamp(0.0, 1.0)).$1;
        // the shirt tail: longer in front, cut up at the sides
        final p = loose(_mix(hx, x, v) + s * w * u, shy + (-1.2 * (1 - s * s) * (1 - v) + (26.5 + 3.2 * (1 - math.pow(s.abs(), 2.6))) * v) * u);
        return (p.$1, p.$2 - breath(f, v) * 2.4);
      }

      C3 linen(double f, double v, C3 k) {
        final (wx, wy_) = _wrinkle(f, v, math.max(liftL, liftR) / u);
        return lit(c, k, (f - 0.5) * 1.55 + wx * 1.1, -0.32 + 0.75 * v + wy_ * 1.1, dark: 0.4);
      }

      final seam = const C3(0.42, 0.4, 0.42);
      sheet(c, shirt, (f, v) => linen(f, v, _white(lk.top)), cols: 34, rows: 16, edge: 0.5 * u, line: const C3(0.35, 0.32, 0.3), on: (cv) {
        _stitch(cv, shirt, 0.965, u, seam, n: 34);
        if (back) {
          cv.drawPath(_along(shirt, 0.17), _pen(seam, 0.35 * u, 0.7));
          cv.drawPath(_down(shirt, 0.47, from: 0.17), _pen(seam, 0.4 * u, 0.4));
          cv.drawPath(_down(shirt, 0.53, from: 0.17), _pen(seam, 0.4 * u, 0.4));
          return;
        }
        // the button strip, the buttons with their holes, the pocket with a pen
        for (final (f, a) in const [(0.445, 0.75), (0.555, 0.5)]) {
          cv.drawPath(_down(shirt, f, from: 0.06), _pen(seam, 0.32 * u, a));
        }
        for (var i = 0; i < 5; i++) {
          final p = shirt(0.5, 0.2 + i * 0.165), o = ui.Offset(p.$1, p.$2);
          cv.drawCircle(o.translate(0.2 * u, 0.3 * u), 0.85 * u, _fill(const C3(0.2, 0.18, 0.2), 0.35));
          cv.drawCircle(o, 0.8 * u, _fill(const C3(0.86, 0.84, 0.8)));
          cv.drawCircle(o, 0.8 * u, _pen(const C3(0.5, 0.47, 0.45), 0.18 * u));
          for (final (dx, dy) in const [(-0.2, -0.2), (0.2, -0.2), (-0.2, 0.2), (0.2, 0.2)]) {
            cv.drawCircle(o.translate(dx * u, dy * u), 0.11 * u, _fill(const C3(0.3, 0.27, 0.25)));
          }
        }
        final a = shirt(0.61, 0.33), b = shirt(0.78, 0.33), d = shirt(0.775, 0.53), e = shirt(0.695, 0.57), g = shirt(0.615, 0.53);
        final pocket = ui.Path()..moveTo(a.$1, a.$2)..lineTo(b.$1, b.$2)..lineTo(d.$1, d.$2)..lineTo(e.$1, e.$2)..lineTo(g.$1, g.$2)..close();
        final pen = shirt(0.655, 0.33);
        cv.drawLine(ui.Offset(pen.$1, pen.$2 - 1.6 * u), ui.Offset(pen.$1, pen.$2 + 0.8 * u), _pen(const C3(0.1, 0.22, 0.55), 0.8 * u));
        cv.drawPath(pocket, _fill(linen(0.66, 0.4, _white(lk.top)) * 0.97));
        cv.drawPath(pocket, _pen(seam, 0.32 * u, 0.85));
        cv.drawLine(ui.Offset(a.$1, a.$2 + 1.1 * u), ui.Offset(b.$1, b.$2 + 1.1 * u), _pen(seam, 0.24 * u, 0.7));
      });
      _on(c, (cv) {
        if (!back) {
          // the open neck and a collar with two points
          final neck = ui.Path()..moveTo(hx - 4.6 * u, shy - 1.8 * u)..lineTo(hx, shy + 4.6 * u)..lineTo(hx + 4.6 * u, shy - 1.8 * u)..close();
          cv.drawPath(neck, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(hx, shy - 1.5 * u), ui.Offset(hx, shy + 4.6 * u), [_col(lk.skin * 0.7), _col(lk.skin * 1.0)]));
        }
        for (final s in const [-1.0, 1.0]) {
          final col_ = back
              ? (ui.Path()..moveTo(hx, shy - 1.8 * u)..lineTo(hx + s * 7 * u, shy - 1.6 * u)..lineTo(hx + s * 7.4 * u, shy + 1.4 * u)..quadraticBezierTo(hx + s * 3 * u, shy + 2.6 * u, hx, shy + 2.6 * u)..close())
              : (ui.Path()..moveTo(hx + s * 4.4 * u, shy - 2 * u)..lineTo(hx + s * 0.2 * u, shy + 4.4 * u)..lineTo(hx + s * 4.9 * u, shy + 6.8 * u)..lineTo(hx + s * 8.2 * u, shy + 0.2 * u)..close());
          cv.drawPath(col_.shift(ui.Offset(0.3 * u, 0.7 * u)), _fill(const C3(0.2, 0.17, 0.2), 0.28));
          cv.drawPath(col_, _fill(linen(0.5 + s * 0.16, 0.06, _white(lk.top))));
          cv.drawPath(col_, _pen(seam, 0.4 * u, 0.9));
        }
      });
      // the towel over the shoulder: woven stripes and a fringe
      final m = back ? -1.0 : 1.0;
      final t = mo.cloth('towel', hx + m * 9 * u, hx + m * 9 * u, shy - 1 * u, hx + m * 12 * u, hx + m * 12 * u, shy + (back ? 17 : 25) * u, cols: 1, stiff: 38, drag: 1.7, calm: 7, g: 0.7, most: 8);
      Pt towel(double f, double v) {
        final p = _bez((hx + m * 7.5 * u, shy - 2 * u), (hx + m * 11.6 * u, shy + 3 * u), (hx + m * 12 * u, shy + 13 * u), (hx + m * 11.6 * u, shy + (back ? 17 : 25) * u), v.clamp(0.0, 1.0)), w = (5.4 + 1.2 * v) * u;
        return t(p.$1 + (f - 0.5) * w * m, p.$2 + (0.5 - f) * 2.2 * u * (1 - v) + (v > 1 ? (v - 1) * 24 * u : 0));
      }

      C3 weave(double f, double v, C3 k) => lit(c, k, (f - 0.5) * 0.9 * m + _sin(2 * math.pi * 1.5 * f + v) * 0.4, 0.1 - 0.5 * math.max(0, 0.25 - v), dark: 0.4);
      _on(c, (cv) {
        final fr = ui.Path();
        for (var i = 0; i < 12; i++) {
          final p = towel((i + 0.5) / 12, 1);
          fr..moveTo(p.$1, p.$2 - 0.2 * u)..lineTo(p.$1 + _sin(i * 2.3) * 0.3 * u, p.$2 + 1.9 * u);
        }
        cv.drawPath(fr, _pen(lk.accent * 0.75, 0.34 * u));
      });
      sheet(c, towel, (f, v) => weave(f, v, lk.accent), cols: 14, rows: 12, edge: 0.45 * u, line: lk.accent * 0.4, on: (cv) {
        for (final (v, w, k) in [(0.8, 1.0, zari), (0.86, 0.5, lk.accent * 0.5), (0.915, 1.0, zari)]) {
          cv.drawPath(_along(towel, v), _pen(k, w * u, 0.95));
        }
        for (final f in const [0.1, 0.9]) {
          cv.drawPath(_down(towel, f), _pen(zari, 0.4 * u, 0.9));
        }
      });
  }
}

/// How far below the waist the skirt's dark inside shows between the legs.
void skirtInside(Cx c, CharLook lk, double x, double y, double u) => _on(c, (cv) {
      cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, y - 13 * u), width: 22 * u, height: 4 * u), _fill(lk.bottom * 0.34));
    });

// ------------------------------------------------------------------ sleeves

/// The sleeve on an upper arm from [s] to the elbow [e].
void sleeve(Cx c, CharLook lk, Pt s, Pt e, double u, double chub, C3 Function(C3) air) {
  final (len, w0, w1, puff) = switch (lk.body) { 'malli' => (0.56, 7.6, 6.7, 2.6), 'grandma' => (0.66, 7.8, 6.5, 0.0), 'murugan' => (0.74, 8.6, 8.8, 0.3), _ => (0.6, 8.2, 8.6, 0.2) };
  final dx = e.$1 - s.$1, dy = e.$2 - s.$2, l = math.max(0.01, math.sqrt(dx * dx + dy * dy)), ux = dx / l, uy = dy / l;
  final long = math.max(l * len, 5.2 * u), r0 = w0 * chub * u / 2;
  Pt at(double f, double v) {
    // round over the shoulder, then down the arm
    final d = -r0 * 0.92 + (long + r0 * 0.92) * v, cap = d < 0 ? math.sqrt(math.max(0.0, 1 - math.pow(d / r0, 2))) : 1.0;
    final q = math.max(0.0, d / long), w = (_mix(w0, w1, q) + puff * _sin(math.pi * math.min(1.0, q * 1.05 + 0.12))) * chub * u * cap, o = (f - 0.5) * w;
    return (s.$1 + ux * d - uy * o, s.$2 + uy * d + ux * o + (v >= 0.98 ? 0 : 0));
  }

  final k = air(lk.body == 'grandma' ? lk.sleeve * 0.86 : _white(lk.sleeve)), silk = lk.body == 'malli' || lk.body == 'grandma';
  C3 tint(double f, double v, C3 q) {
    final o = (f - 0.5) * 1.75, g = lk.body == 'malli' ? _sin(2 * math.pi * 4 * f + 0.5) * 0.42 * (math.pow((v - 0.5).abs() * 2, 2)) : _sin(9 * v + 5 * f) * 0.17;
    return lit(c, q, -uy * o + ux * g * 0.4 - uy * (lk.body == 'malli' ? g : 0), ux * o + uy * g * 0.4 - (v < 0.25 ? 0.35 * (1 - v * 4) : 0), shine: silk ? 0.32 : 0.04, dark: _lum(q) > 0.82 ? 0.42 : 0.38);
  }

  sheet(c, at, (f, v) => tint(f, v, k), cols: 14, rows: 12, edge: 0.5 * u, line: _lum(k) > 0.8 ? const C3(0.35, 0.32, 0.3) : k * 0.33, on: (cv) {
    void band(double v0, double v1, C3 b) {
      for (var i = 0; i < 10; i++) {
        final a = i / 10, z = (i + 1.1) / 10, p0 = at(a, v0), p1 = at(z, v0), p2 = at(z, v1), p3 = at(a, v1);
        cv.drawPath(ui.Path()..moveTo(p0.$1, p0.$2)..lineTo(p1.$1, p1.$2)..lineTo(p2.$1, p2.$2)..lineTo(p3.$1, p3.$2)..close(), _fill(tint((a + z) / 2, 0.6, b)));
      }
    }

    switch (lk.body) {
      case 'malli':
        _buttas(cv, at, u, air(_thread(lk.sleeve, lk.accent)), across: 3, down: 2, from: 0.3, to: 0.78, size: 0.5);
        band(0.86, 1.03, air(lk.accent));
        cv.drawPath(_along(at, 0.87, n: 8), _pen(air(zari), 0.45 * u));
        cv.drawPath(_along(at, 0.965, n: 8), _pen(air(zari), 0.4 * u));
      case 'grandma':
        band(0.86, 1.03, air(lk.accent2));
        cv.drawPath(_along(at, 0.86, n: 8), _pen(air(lk.top * 0.7), 0.35 * u));
        cv.drawPath(_along(at, 0.94, n: 8), _pen(air(lk.top * 0.7), 0.25 * u));
      case 'bala':
        band(0.46, 0.62, air(lk.accent));
        cv.drawPath(_along(at, 0.89, n: 8), _pen(k * 0.45, 0.3 * u, 0.8));
        _stitch(cv, at, 0.93, u, k * 0.5, n: 9);
      default:
        cv.drawPath(_along(at, 0.86, n: 8), _pen(const C3(0.42, 0.4, 0.42), 0.32 * u, 0.7));
        _stitch(cv, at, 0.95, u, const C3(0.42, 0.4, 0.42), n: 9);
    }
  });
}

// ------------------------------------------------------------------ from the side

/// The torso and what hangs from it, walking to the right. ([tx], [ty]) is the
/// hip; [legsAt] tells how far the legs reach at a height.
void sideDress(Cx c, CharLook lk, Figure mo, double u, double tx, double ty, double hem, (double, double) Function(double y) legsAt, List<(double, double, double, double)> shins) {
  final line = lk.top * 0.3, top0 = lk.sideCloth.$1, bot = lk.sideCloth.$2;
  Place body(List<Pt> back, List<Pt> front) => (f, v) {
        final a = _bez(back[0], back[1], back[2], back[3], v.clamp(0.0, 1.0)), b = _bez(front[0], front[1], front[2], front[3], v.clamp(0.0, 1.0));
        return (tx + _mix(a.$1, b.$1, f) * u, ty + (_mix(a.$2, b.$2, f) - 1.2 * _sin(math.pi * f) * (1 - v)) * u);
      };
  // a long skirt over moving legs
  Place long(Cloth q, double b0, double f0, double b1, double f1, double waist, double bottom, int waves) => (f, v) {
        final k = 0.5 + 0.5 * _round(f), px = tx + _mix(_mix(b0, f0, k), _mix(b1, f1, k), v) * u;
        final py = _mix(waist, bottom, v) + (1.5 * _sin(math.pi * f) + 0.45 * _cos(2 * math.pi * waves * f)) * u * math.max(0, v);
        return v <= 0 ? (px, py) : q(px, py);
      };
  switch (lk.body) {
    case 'malli':
      final waist = ty - 7.5 * u, end = hem - 11 * u, red = lk.accent, gold = _thread(bot, red);
      final q = mo.cloth('skirt', tx - 6.6 * u, tx + 7.2 * u, waist, tx - 14 * u, tx + 14.5 * u, end, stiff: 40, drag: 1.5, calm: 8.5, g: 0.35, most: 8, push: (v) {
        final (lo, hi) = legsAt(waist + (end - waist) * v);
        return (math.min(0.0, lo - 4.5 * u - (tx - (6.6 + 7.4 * v) * u)), math.max(0.0, hi + 4.5 * u - (tx + (7.2 + 7.3 * v) * u)));
      }, legs: (v) {
        final (lo, hi) = legsAt(waist + (end - waist) * v);
        return (lo - 3.6 * u, hi + 3.6 * u);
      });
      const n = 9;
      final skirt = long(q, -6.6, 7.2, -14, 14.5, waist, end, n);
      C3 silk(double f, double v, C3 k) => lit(c, k, (f - 0.5) * 1.35 + _pleat(f, v, n, 0.3 + 0.38 * v), 0.12 - 0.25 * (1 - v), shine: 0.42, dark: 0.36);
      sheet(c, skirt, (f, v) => silk(f, v, bot), cols: 56, rows: 7, edge: 0.5 * u, line: bot * 0.32, on: (cv) {
        _buttas(cv, skirt, u, gold, across: 7, down: 4, from: 0.1, to: 0.7);
        _border(cv, c, skirt, silk, 0.79, u, red, zari, motifs: 12);
      });
      final bodice = body(const [(-5.6, -26.2), (-8, -21), (-7.6, -13), (-6.4, -6.5)], const [(4.6, -26.6), (8.6, -22), (8.2, -13), (7, -6.5)]);
      sheet(c, bodice, (f, v) {
        final (wx, wy) = _wrinkle(f, v, 0.3);
        return lit(c, top0, (f - 0.5) * 1.6 + wx * 0.6 + _pleat(f, v, 5, 0.26 * math.max(0, v - 0.45)), -0.3 + 0.5 * v + wy * 0.5, shine: 0.34, dark: 0.38);
      }, cols: 24, rows: 9, edge: 0.5 * u, line: line, on: (cv) => _buttas(cv, bodice, u, gold, across: 5, down: 4, from: 0.2, to: 0.86, size: 0.55));
      Pt sash(double f, double v) => (tx + _mix(-6.9, 7.5, f) * u, waist + (-1.9 + 3 * v + 0.5 * _sin(math.pi * f)) * u);
      sheet(c, sash, (f, v) => lit(c, red, (f - 0.5) * 1.6, -0.5 + v, shine: 0.45), cols: 14, rows: 3, edge: 0.35 * u, line: red * 0.35, on: (cv) {
        for (final v in const [0.14, 0.86]) {
          cv.drawPath(_along(sash, v), _pen(zari, 0.4 * u));
        }
        for (var i = 0; i < 8; i++) {
          final p = sash((i + 0.5) / 8, 0.5);
          cv.drawCircle(ui.Offset(p.$1, p.$2), 0.32 * u, _fill(zari));
        }
      });
    case 'bala':
      final tee = body(const [(-8.6, -26.4), (-12.4, -18), (-12, -6), (-9.4, 1.6)], const [(4.8, -26.8), (13.2, -21), (14, -6), (10.4, 2.4)]);
      C3 knit(double f, double v, C3 k) {
        final (wx, wy) = _wrinkle(f, v, 0.3);
        return lit(c, k, (f - 0.5) * 1.7 + wx, -0.42 + 0.95 * v + wy, shine: 0.06, dark: 0.36);
      }

      sheet(c, tee, (f, v) => knit(f, v, top0), cols: 28, rows: 14, edge: 0.55 * u, line: line, on: (cv) {
        for (var i = 0; i < 5; i++) {
          final v0 = 0.15 + i * 0.178, v1 = v0 + 0.07;
          for (var j = 0; j < 18; j++) {
            final a = j / 18, b = (j + 1.08) / 18, p0 = tee(a, v0), p1 = tee(b, v0), p2 = tee(b, v1), p3 = tee(a, v1);
            cv.drawPath(ui.Path()..moveTo(p0.$1, p0.$2)..lineTo(p1.$1, p1.$2)..lineTo(p2.$1, p2.$2)..lineTo(p3.$1, p3.$2)..close(), _fill(knit((a + b) / 2, v0, lk.accent)));
          }
        }
        _stitch(cv, tee, 0.95, u, top0 * 0.5, n: 24);
      });
    default:
      final old = lk.body == 'grandma', w = 9.0, waist = ty - 8 * u, end = hem, k = old ? bot : lk.bottom, gold = old ? _thread(bot, lk.accent2) : zari;
      final q = mo.cloth('drape', tx - w * 0.85 * u, tx + w * 0.95 * u, waist, tx - w * 1.05 * u, tx + w * 1.12 * u, end, stiff: 62, drag: 1.8, calm: 9, g: 0.25, most: 7, push: (v) {
        final (lo, hi) = legsAt(waist + (end - waist) * v);
        final ease = (3.6 - 0.8 * v) * u;
        return (math.min(0.0, math.max(-13 * u, lo - ease - (tx - w * (0.85 + 0.2 * v) * u))), math.max(0.0, math.min(14 * u, hi + ease - (tx + w * (0.95 + 0.17 * v) * u))));
      }, legs: (v) {
        final (lo, hi) = legsAt(waist + (end - waist) * v);
        return (math.max(tx - 19 * u, lo - 3.2 * u), math.min(tx + 21 * u, hi + 3.2 * u));
      });
      final drape = long(q, -w * 0.85, w * 0.95, -w * 1.05, w * 1.12, waist, end, old ? 8 : 5);
      final knee = shins.fold(shins.first, (a, b) => b.$1 > a.$1 ? b : a), pull = ((knee.$1 - tx) / (9 * u)).clamp(0.0, 1.0);
      C3 fall(double f, double v, C3 b) {
        // pleats in front, and creases pulled from the hip to the knee
        final front = ((f - 0.55) / 0.2).clamp(0.0, 1.0), pl = _sin(2 * math.pi * (old ? 9 : 6) * f) * (0.12 + 0.36 * front) * (0.7 + 0.3 * v);
        final tug = _sin(2 * math.pi * (2.2 * f - 2.6 * v)) * 0.34 * pull * math.exp(-math.pow((v - 0.42) / 0.26, 2));
        return lit(c, b, (f - 0.5) * 1.4 + pl + tug, 0.05 - 0.2 * (1 - v) - tug * 0.5, shine: old ? 0.36 : 0, dark: old ? 0.32 : 0.42);
      }

      sheet(c, drape, (f, v) => fall(f, v, old ? k : _white(k)), cols: 56, rows: 9, edge: 0.5 * u, line: old ? line : const C3(0.35, 0.32, 0.3), on: (cv) {
        if (old) {
          _buttas(cv, drape, u, gold, across: 8, down: 6, from: 0.08, to: 0.86, size: 0.6);
          _border(cv, c, drape, fall, 0.89, u, C3(lk.accent2.r * 0.92, lk.accent2.g * 0.9, lk.accent2.b), lk.top * 0.75, motifs: 12);
        } else {
          for (final (v, wd, b) in [(0.93, 1.7, zari), (0.957, 0.5, lk.accent), (0.903, 0.4, lk.accent)]) {
            for (var i = 0; i < 26; i++) {
              cv.drawPath(_along(drape, v, from: i / 26, to: (i + 1.05) / 26, n: 1), _pen(fall((i + 0.5) / 26, v, b), wd * u)..strokeCap = ui.StrokeCap.butt);
            }
          }
          Pt lap(double f, double v) => drape(_mix(0.62, 0.82, v) + f, v);
          cv.drawPath(_down(lap, 0.03), _pen(const C3(0.2, 0.17, 0.2), 1.2 * u, 0.25));
          cv.drawPath(_down(lap, 0), _pen(zari * 0.95, 1.4 * u));
          cv.drawPath(_down(lap, -0.03), _pen(lk.accent, 0.45 * u));
        }
      });
      final torso = body(const [(-7.2, -26), (-9.6, -20), (-9.4, -8), (-7.6, 1.6)], const [(4, -26.8), (10.4, -22), (10, -8), (9, 2.2)]);
      final tc = old ? lk.sleeve * 0.82 : _white(top0);
      sheet(c, (f, v) => torso(f, old ? v * 0.72 : v), (f, v) {
        final (wx, wy) = _wrinkle(f, v, 0.3);
        return lit(c, tc, (f - 0.5) * 1.55 + wx * 1.1, -0.3 + 0.6 * v + wy, shine: old ? 0.25 : 0, dark: old ? 0.38 : 0.42);
      }, cols: 24, rows: 12, edge: 0.5 * u, line: old ? line : const C3(0.35, 0.32, 0.3), on: (cv) {
        if (old) return;
        const seam = C3(0.42, 0.4, 0.42);
        cv.drawPath(_down(torso, 0.86, from: 0.05), _pen(seam, 0.32 * u, 0.7));
        for (var i = 0; i < 4; i++) {
          final p = torso(0.93, 0.2 + i * 0.19);
          cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(p.$1, p.$2), width: 1.0 * u, height: 1.5 * u), _fill(const C3(0.84, 0.82, 0.78)));
          cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(p.$1, p.$2), width: 1.0 * u, height: 1.5 * u), _pen(const C3(0.5, 0.47, 0.45), 0.2 * u));
        }
        _stitch(cv, torso, 0.95, u, seam);
      });
      if (old) {
        // over the chest to the shoulder, then free down the back
        Pt chest(double f, double v) {
          final a = _bez((-7.4, -25.5), (-4, -20), (2, -12), (8.8, -9), v.clamp(0.0, 1.0)), b = _bez((3.2, -27.2), (8, -24), (10.2, -20), (9.9, -14), v.clamp(0.0, 1.0));
          return (tx + _mix(a.$1, b.$1, f) * u, ty + _mix(a.$2, b.$2, f) * u);
        }

        C3 cloth_(double f, double v, C3 b) {
          final fo = _sin(2 * math.pi * 4 * f + 0.5 * _sin(5 * v)) * 0.5;
          return lit(c, b, fo * 0.8, fo * 0.35 - 0.1, shine: 0.4, dark: 0.32);
        }

        sheet(c, chest, (f, v) => cloth_(f, v, lk.accent), cols: 24, rows: 8, edge: 0.45 * u, line: line, on: (cv) {
          for (final f in const [0.05, 0.95]) {
            cv.drawPath(_down(chest, f), _pen(gold, 1.3 * u));
          }
          _buttas(cv, chest, u, gold, across: 4, down: 4, from: 0.1, to: 0.95, size: 0.5);
        });
        final p = mo.cloth('pallu', tx - 5 * u, tx - 5 * u, ty - 24 * u, tx - 13 * u, tx - 13 * u, ty + 13 * u, cols: 1, stiff: 42, drag: 1.8, calm: 7, g: 0.6, most: 10);
        Pt tail(double f, double v) {
          final a = _bez((-8.2, -25.5), (-14, -14), (-16.5, 0), (-17.5, 12), v.clamp(0.0, 1.0)), b = _bez((1.5, -27.6), (-2, -18), (-6.5, -4), (-8.8, 14), v.clamp(0.0, 1.0));
          return p(tx + _mix(a.$1, b.$1, f) * u, ty + _mix(a.$2, b.$2, f) * u);
        }

        sheet(c, tail, (f, v) => cloth_(f, v, lk.accent), cols: 32, rows: 12, edge: 0.45 * u, line: line, on: (cv) {
          for (final f in const [0.05, 0.95]) {
            cv.drawPath(_down(tail, f), _pen(gold, 1.3 * u));
          }
          _buttas(cv, tail, u, gold, across: 4, down: 7, from: 0.05, to: 0.76, size: 0.55, where: (f) => f > 0.12 && f < 0.9);
          _border(cv, c, tail, cloth_, 0.8, u, C3(lk.accent2.r * 0.92, lk.accent2.g * 0.9, lk.accent2.b), lk.top * 0.75, motifs: 6);
        });
      } else {
        final p = mo.cloth('towel', tx - 4 * u, tx - 4 * u, ty - 26 * u, tx - 9 * u, tx - 9 * u, ty - 6 * u, cols: 1, stiff: 40, drag: 1.7, calm: 7, g: 0.7, most: 8);
        for (final front in const [true, false]) {
          Pt towel(double f, double v) {
            final a = front ? _bez((-3.5, -27.4), (3, -26), (5.4, -20), (5.6, -12), v.clamp(0.0, 1.0)) : _bez((-1, -27.8), (-8, -26.6), (-10, -18), (-10.4, -7), v.clamp(0.0, 1.0));
            final x = tx + (a.$1 + (front ? 1 : -1) * (f - 0.5) * (4.6 + v)) * u, y = ty + (a.$2 + (f - 0.5) * 3 * (1 - v)) * u;
            return front ? (x, y) : p(x, y);
          }

          C3 weave(double f, double v) => lit(c, lk.accent, (f - 0.5) * 0.9 + _sin(2 * math.pi * 1.5 * f + v) * 0.4, 0.1 - 0.5 * math.max(0, 0.25 - v), dark: 0.4);
          _on(c, (cv) {
            final fr = ui.Path();
            for (var i = 0; i < 10; i++) {
              final e = towel((i + 0.5) / 10, 1);
              fr..moveTo(e.$1, e.$2 - 0.2 * u)..lineTo(e.$1 + _sin(i * 2.3) * 0.3 * u, e.$2 + 1.8 * u);
            }
            cv.drawPath(fr, _pen(lk.accent * 0.75, 0.34 * u));
          });
          sheet(c, towel, weave, cols: 12, rows: 10, edge: 0.45 * u, line: lk.accent * 0.4, on: (cv) {
            for (final v in const [0.78, 0.9]) {
              cv.drawPath(_along(towel, v), _pen(zari, 1.0 * u));
            }
          });
        }
      }
  }
}

/// White cloth keeps room for light: not painted as pure white.
C3 _white(C3 k) => _lum(k) > 0.85 ? C3(k.r * 0.93, k.g * 0.925, k.b * 0.925) : k;

/// The neckline round a neck seen from the side.
void sideNeck(Cx c, CharLook lk, double x, double y, double u) => _on(c, (cv) {
      final p = ui.Path()..moveTo(x - 4.6 * u, y - 1.4 * u)..quadraticBezierTo(x + 0.4 * u, y + 2.6 * u, x + 4.8 * u, y + 0.2 * u);
      if (lk.body == 'murugan') {
        final k = ui.Path()..moveTo(x - 4.8 * u, y - 2.6 * u)..lineTo(x + 4 * u, y - 1.4 * u)..lineTo(x + 6.4 * u, y + 3.6 * u)..lineTo(x + 1.6 * u, y + 2.6 * u)..lineTo(x - 5 * u, y + 0.6 * u)..close();
        cv.drawPath(k, _fill(_white(lk.top)));
        cv.drawPath(k, _pen(const C3(0.42, 0.4, 0.42), 0.4 * u));
        return;
      }
      final band = lk.body == 'bala' ? lk.top * 0.72 : lk.body == 'malli' ? lk.accent : lk.sleeve;
      cv.drawPath(p, _pen(band * 0.4, (lk.body == 'bala' ? 2.1 : 1.6) * u));
      cv.drawPath(p, _pen(band, (lk.body == 'bala' ? 1.7 : 1.1) * u));
      if (lk.body != 'bala') cv.drawPath(p, _pen(zari, 0.32 * u));
    });

/// The seat of a pair of shorts, joining the two legs at the hips.
void seatOfShorts(Cx c, CharLook lk, double hx, double hy, double u) => _on(c, (cv) {
      final k = lk.sideCloth.$2;
      final r = ui.Rect.fromCenter(center: ui.Offset(hx, hy + 1.2 * u), width: 16 * u, height: 12 * u);
      cv.drawOval(r, ui.Paint()..shader = ui.Gradient.linear(r.topLeft, r.bottomRight, [_col(k * 1.05), _col(k * 0.72)]));
    });

/// One leg of a pair of shorts round a moving thigh.
void shortsLeg(Cx c, CharLook lk, double hx, double hy, double kx, double ky, double u, {double shade = 1}) {
  final k = lk.sideCloth.$2 * shade, dx = kx - hx, dy = ky - hy, l = math.max(0.01, math.sqrt(dx * dx + dy * dy)), ux = dx / l, uy = dy / l;
  Pt at(double f, double v) {
    final d = -4 * u + (l * 0.74 + 4 * u) * v, w = (v < 0.3 ? 10.5 + 13 * v : 15.5 - 3.6 * v) * u;
    return (hx + ux * d + uy * (f - 0.5) * w, hy + uy * d - ux * (f - 0.5) * w);
  }

  sheet(c, at, (f, v) => lit(c, k, (f - 0.5) * 1.6 + _sin(8 * v + 5 * f) * 0.18, _sin(10 * v + 3 * f) * 0.16, dark: 0.38), cols: 14, rows: 9, edge: 0.55 * u, line: k * 0.35, on: (cv) {
    cv.drawPath(_along(at, 0.86), _pen(k * 0.45, 0.45 * u, 0.8));
    _stitch(cv, at, 0.94, u, k * 1.9, n: 14);
    cv.drawPath(_down(at, 0.5, from: 0.3, to: 0.86), _pen(k * 0.5, 0.35 * u, 0.7));
  });
}

/// A bare foot from the side; ([x], [y]) the ankle, toes to the right.
void footSide(Cx c, double x, double y, double turn, double u, C3 k) => _on(c, (cv) {
      cv.translate(x, y);
      cv.rotate(turn);
      final p = ui.Path()
        ..moveTo(-2.2 * u, -2.6 * u)
        ..cubicTo(-3.4 * u, -0.6 * u, -3.4 * u, 1.9 * u, -1.6 * u, 2.2 * u)
        ..cubicTo(1.4 * u, 1.7 * u, 3.4 * u, 2.4 * u, 6 * u, 2.2 * u)
        ..cubicTo(7.4 * u, 2.1 * u, 7.3 * u, 0.5 * u, 6.2 * u, 0.3 * u)
        ..cubicTo(4.4 * u, -0.2 * u, 3 * u, -1.2 * u, 1.9 * u, -2.8 * u)
        ..close();
      cv.drawPath(p, _pen(k * 0.42, 1.0 * u));
      cv.drawPath(p, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(0, -2.8 * u), ui.Offset(0, 2.3 * u), [_col(k * 1.02), _col(k * 1.1), _col(k * 0.66)], const [0, 0.45, 1]));
      cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(6.3 * u, 0.85 * u), width: 1.1 * u, height: 0.6 * u), _fill(C3(math.min(1, k.r * 1.5), math.min(1, k.g * 1.45), math.min(1, k.b * 1.5)), 0.8));
      cv.drawPath(ui.Path()..moveTo(4.9 * u, 0.5 * u)..quadraticBezierTo(4.6 * u, 1.2 * u, 5 * u, 1.9 * u), _pen(k * 0.5, 0.25 * u, 0.7));
      cv.drawCircle(ui.Offset(-0.4 * u, -1.1 * u), 0.7 * u, _fill(k * 1.2, 0.5));
    });

// ------------------------------------------------------------------ hair

/// The light on hair: many fine strands (counted across them by [across]) with a
/// band of shine where [along] is in the middle of [band].
C3 strandLight(Cx c, C3 k, double across, double along, {double band = 0.5, double nx = 0}) {
  final light = _lum(k) > 0.6, m = c.ctm.det() < 0 ? -1.0 : 1.0;
  final fine = 0.5 + 0.5 * _sin(across * 97 + 2.1 * _sin(across * 41)), broad = 0.5 + 0.5 * _sin(across * 23 + 1.3 * _sin(across * 9));
  final day = 0.72 + 0.4 * (nx * m * c.lightX).clamp(-1.0, 1.0);
  final s = math.exp(-math.pow((along - band) / 0.16, 2)) * (0.35 + 0.65 * fine) * (0.55 + 0.45 * broad);
  if (light) return C3(k.r, k.g, k.b) * (0.5 + 0.42 * day + 0.1 * (fine - 0.6) + 0.1 * (broad - 0.6) + 0.1 * s);
  // black and glossy: deep between the strands, a cool shine across the bend
  final a = day * (0.36 + 0.42 * fine * broad + 0.16 * broad), g = math.exp(-math.pow((along - band) / 0.07, 2)) * fine * broad * 0.2;
  return C3(k.r * a + 0.25 * s + g + 0.018 * broad, k.g * a + 0.245 * s + g + 0.018 * broad, k.b * a + 0.28 * s + g * 1.1 + 0.026 * broad);
}

/// Hair lying on the head between its outline and the hairline: both from one
/// side (0) to the other (1).
void hairSheet(Cx c, Pt Function(double f) outer, Pt Function(double f) inner, C3 k, double r, {bool parted = true, double strands = 1}) {
  Pt at(double f, double v) {
    final a = outer(f), b = inner(f), q = v.clamp(-0.05, 1.05);
    // full in the middle: hair has body
    return (_mix(a.$1, b.$1, q), _mix(a.$2, b.$2, q));
  }

  sheet(c, at, (f, v) => strandLight(c, k, v * strands + f * 0.05, parted ? (f - 0.5).abs() * 2 : f, band: parted ? 0.5 : 0.42, nx: (f - 0.5) * 2),
      cols: 26, rows: 30, edge: r * 0.035, line: _lum(k) > 0.6 ? k * 0.55 : k * 0.4);
}

/// A plait along the curve [p] (four points), [w] wide, tied with a bow.
void plait(Cx c, List<Pt> p, double w, C3 k, C3 ribbon, {int turns = 8, bool bow = true}) {
  Pt mid(double v) => _bez(p[0], p[1], p[2], p[3], v);
  (double, double) dir(double v) {
    final a = mid(math.max(0, v - 0.02)), b = mid(math.min(1, v + 0.02)), dx = b.$1 - a.$1, dy = b.$2 - a.$2, l = math.max(1e-6, math.sqrt(dx * dx + dy * dy));
    return (dx / l, dy / l);
  }

  final (ex, ey) = dir(1);
  final end = mid(1);
  _on(c, (cv) {
    // the loose end under the ribbon
    for (var i = -3; i <= 3; i++) {
      cv.drawPath(
          ui.Path()
            ..moveTo(end.$1 - ey * i * w * 0.07, end.$2 + ex * i * w * 0.07)
            ..quadraticBezierTo(end.$1 + ex * w * 0.5 - ey * i * w * 0.17, end.$2 + ey * w * 0.5 + ex * i * w * 0.17, end.$1 + ex * w * 0.95 - ey * i * w * 0.07, end.$2 + ey * w * 0.95 + ex * i * w * 0.07),
          _pen(_lum(k) > 0.6 ? k * (0.75 + 0.06 * (i % 3)) : C3(k.r + 0.05 * (i % 3), k.g + 0.04 * (i % 3), k.b + 0.04 * (i % 3)), w * 0.15));
    }
  });
  Pt at(double f, double v) {
    final q = v.clamp(0.0, 1.0), m = mid(q);
    final (dx, dy) = dir(q);
    final wide = turns == 0 ? w * (0.75 + 0.45 * _sin(math.pi * math.min(1, q * 1.1 + 0.1))) : w * (1.08 - 0.34 * q) * (0.84 + 0.16 * _sin(2 * math.pi * turns * q).abs());
    final o = (0.5 - f) * wide;
    return (m.$1 - dy * o, m.$2 + dx * o);
  }

  sheet(c, at, (f, v) {
    if (turns == 0) return strandLight(c, k, f * 1.4, v, band: 0.3, nx: (f - 0.5) * 2);
    // strands crossing over each other: a V, left over right over left
    final s = (f - 0.5) * 2, q = v * turns * 2 + s.abs() * 0.9 + (s > 0 ? 1.0 : 0.0), part = q % 2 / 2, bulge = _sin(math.pi * part);
    final n = strandLight(c, k, part * 0.5 + 0.13 * (q ~/ 2), 1 - part, band: 0.45, nx: s);
    return n * (0.42 + 0.68 * bulge);
  }, cols: 12, rows: turns == 0 ? 16 : turns * 8, edge: w * 0.07, line: _lum(k) > 0.6 ? k * 0.5 : k * 0.4);
  if (!bow) return;
  _on(c, (cv) {
    cv.translate(end.$1, end.$2);
    cv.rotate(math.atan2(ey, ex) - math.pi / 2);
    for (final s in const [-1.0, 1.0]) {
      final loop = ui.Path()..moveTo(0, 0)..cubicTo(s * w * 0.35, -w * 0.55, s * w * 0.95, -w * 0.5, s * w * 0.85, -w * 0.05)..cubicTo(s * w * 0.8, w * 0.3, s * w * 0.35, w * 0.25, 0, 0)..close();
      final tail = ui.Path()..moveTo(0, 0)..lineTo(s * w * 0.5, w * 0.75)..lineTo(s * w * 0.28, w * 0.7)..lineTo(s * w * 0.16, w * 0.82)..close();
      for (final q in [tail, loop]) {
        cv.drawPath(q, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(0, 0), ui.Offset(s * w * 0.9, -w * 0.2), [_col(ribbon * 0.62), _col(ribbon), _col(ribbon * 0.82)], const [0, 0.55, 1]));
        cv.drawPath(q, _pen(ribbon * 0.4, w * 0.05));
      }
    }
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset.zero, width: w * 0.36, height: w * 0.32), _fill(ribbon * 0.9));
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset.zero, width: w * 0.36, height: w * 0.32), _pen(ribbon * 0.4, w * 0.05));
  });
}

/// A knot of hair.
void bun(Cx c, double x, double y, double r, C3 k) {
  sheet(c, (f, v) {
    final a = (v * 2 - 1).clamp(-1.0, 1.0), w = math.sqrt(math.max(0, 1 - a * a));
    return (x + (f * 2 - 1) * w * r * 1.1, y + a * r);
  }, (f, v) {
    final a = f * 2 - 1, b = v * 2 - 1, d = math.sqrt(a * a + b * b), t = math.atan2(b, a);
    return strandLight(c, k, d * 0.32 + t * 0.03, (t / math.pi + 1) / 2, band: 0.3, nx: a);
  }, cols: 20, rows: 20, edge: r * 0.09, line: _lum(k) > 0.6 ? k * 0.55 : k * 0.4);
}

/// The back of a head covered with hair, combed to [to] (0 the neck, 1 a bun, 2 a parting).
void hairBack(Cx c, double x, double y, double r, C3 k, int to) {
  sheet(c, (f, v) {
    final a = (v * 2 - 1).clamp(-1.0, 1.0), w = math.sqrt(math.max(0, 1 - a * a));
    return (x + (f * 2 - 1) * w * r * 1.05, y - r * 0.02 + a * r * 1.09);
  }, (f, v) {
    final a = (f * 2 - 1) * math.sqrt(math.max(0, 1 - (v * 2 - 1) * (v * 2 - 1))), b = v * 2 - 1;
    final (cx, cy) = switch (to) { 1 => (0.0, 0.28), 2 => (a < 0 ? -0.42 : 0.42, 1.5), _ => (0.0, 1.9) };
    final t = math.atan2(b - cy, a - cx), d = math.sqrt(math.pow(a - cx, 2) + math.pow(b - cy, 2));
    final s = strandLight(c, k, t * (to == 1 ? 0.3 : 0.8), to == 1 ? d * 0.8 : v, band: to == 1 ? 0.55 : 0.3, nx: a);
    return to == 2 && a.abs() < 0.025 && b < 0.62 ? s * 0.5 : s;
  }, cols: 40, rows: 24, edge: r * 0.035, line: _lum(k) > 0.6 ? k * 0.55 : k * 0.4);
}

Pt Function(double) curveOf(double x, double y, double r, List<Pt> a, [List<Pt>? b]) => (f) {
      final q = f.clamp(0.0, 1.0), p = b == null ? _bez(a[0], a[1], a[2], a[3], q) : q < 0.5 ? _bez(a[0], a[1], a[2], a[3], q * 2) : _bez(b[0], b[1], b[2], b[3], q * 2 - 1);
      return (x + p.$1 * r, y + p.$2 * r);
    };

/// Spiky hair seen from behind.
void spikesBack(Cx c, double x, double y, double r, C3 k) {
  _on(c, (cv) {
    final p = ui.Path()..moveTo(x - r, y + r * 0.2);
    for (var i = 0; i < 9; i++) {
      final a = math.pi * 0.97 + i * math.pi * 1.06 / 8;
      p.lineTo(x + _cos(a) * r * 1.2, y - r * 0.12 + _sin(a) * r * 1.14);
      p.lineTo(x + _cos(a + math.pi / 16) * r * 0.95, y - r * 0.14 + _sin(a + math.pi / 16) * r * 0.92);
    }
    cv.drawPath(p..close(), _fill(k * 0.9));
  });
  hairBack(c, x, y + r * 0.03, r * 0.95, k, 0);
}

/// The lap of somebody sitting cross-legged, in their own cloth.
void lap(Cx c, CharLook lk, double x, double y, double u) {
  if (lk.body == 'bala') {
    // the seat, both thighs, then the shins crossed in front of them
    Pt seat(double f, double v) {
      final t = (v * 2 - 1).clamp(-1.0, 1.0), w = math.sqrt(math.max(0, 1 - t * t));
      return (x + (f * 2 - 1) * w * 17 * u, y + (-8.5 + t * 7) * u);
    }

    sheet(c, seat, (f, v) => lit(c, lk.bottom, (f - 0.5) * 0.8 + _sin(9 * f + 6 * v) * 0.16, -0.3 + 0.7 * v, dark: 0.36), cols: 18, rows: 12, edge: 0.55 * u, line: lk.bottom * 0.35);
    for (final s in const [-1.0, 1.0]) {
      limb(c, [(x + s * 1.5 * u, y - 10.5 * u, 6 * u), (x + s * 6 * u, y - 11.5 * u, 11 * u), (x + s * 13 * u, y - 10.5 * u, 11.5 * u), (x + s * 18.5 * u, y - 7.5 * u, 9.5 * u), (x + s * 21.5 * u, y - 5 * u, 4 * u)], lk.bottom, u);
    }
    for (final s in const [1.0, -1.0]) {
      limb(c, [(x + s * 22.5 * u, y - 6.5 * u, 2.5 * u), (x + s * 20 * u, y - 5.2 * u, 6.8 * u), (x + s * 13 * u, y - 3.4 * u, 6.6 * u), (x + s * 4 * u, y - 2.2 * u, 5.4 * u), (x - s * 4 * u, y - 1.7 * u, 4 * u)], lk.skin, u);
      _on(c, (cv) {
        cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x - s * 7 * u, y - 1.3 * u), width: 8.6 * u, height: 4 * u), _fill(lk.skin * 0.42));
        cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x - s * 7 * u, y - 1.4 * u), width: 7.8 * u, height: 3.2 * u), ui.Paint()..shader = ui.Gradient.linear(ui.Offset(x, y - 3 * u), ui.Offset(x, y + 0.4 * u), [_col(lk.skin * 1.12), _col(lk.skin * 0.75)]));
        for (var i = 0; i < 4; i++) {
          cv.drawCircle(ui.Offset(x - s * (10.7 + 0.15 * i) * u, y + (-2.4 + 0.75 * i) * u), 0.5 * u, _fill(lk.skin * 1.1));
        }
      });
    }
    return;
  }
  final k = _white(lk.sideCloth.$2), silk = lk.body != 'murugan';
  Pt at(double f, double v) {
    final s = _round(f), hump = math.pow(math.max(0.0, 1 - s * s), 0.32).toDouble();
    final up = -2.5 - 13.5 * hump + 1.6 * math.exp(-s * s * 18), down = -1 + 2.6 * math.max(0, 1 - s * s) + 0.35 * _cos(f * 60);
    return (x + s * 24 * u, y + _mix(up, down, v) * u);
  }

  C3 cloth_(double f, double v, C3 b) {
    final s = _round(f), fo = _sin(2 * math.pi * (3.2 * s.abs() + 1.1 * v)) * 0.34 + _sin(2 * math.pi * 7 * f) * 0.16 * v;
    return lit(c, b, s * 0.55 + fo * s.sign, -0.5 + 0.9 * v + fo * 0.5, shine: silk ? 0.36 : 0, dark: 0.36);
  }

  sheet(c, at, (f, v) => cloth_(f, v, k), cols: 48, rows: 9, edge: 0.5 * u, line: silk ? k * 0.32 : const C3(0.35, 0.32, 0.3), on: (cv) {
    if (silk) {
      _buttas(cv, at, u, _thread(k, lk.accent), across: 11, down: 4, from: 0.1, to: 0.72, size: 0.6);
      _border(cv, c, at, cloth_, 0.74, u, lk.body == 'malli' ? lk.accent : C3(lk.accent2.r * 0.92, lk.accent2.g * 0.9, lk.accent2.b), lk.body == 'malli' ? zari : lk.top * 0.75, motifs: 18);
    } else {
      cv.drawPath(_along(at, 0.86, n: 40), _pen(zari * 0.95, 1.6 * u));
      cv.drawPath(_along(at, 0.94, n: 40), _pen(lk.accent, 0.45 * u));
    }
  });
}
