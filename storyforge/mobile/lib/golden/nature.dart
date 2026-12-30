// Nature is never one flat colour. Everything here grows out of noise at many
// sizes at once: clouds, hills full of trees, soil, plaster, old roofs. Painted
// once into the picture of a place, so the detail costs no film time.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'cx.dart';

double _hash(int x, int y) {
  var h = (x * 374761393 + y * 668265263) & 0xffffffff;
  h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff;
  return ((h ^ (h >> 16)) & 0xffff) / 65535;
}

/// Smooth noise 0..1.
double noise(double x, double y) {
  final xi = x.floor(), yi = y.floor(), fx = x - xi, fy = y - yi, u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
  final a = _hash(xi, yi), b = _hash(xi + 1, yi), c = _hash(xi, yi + 1), d = _hash(xi + 1, yi + 1);
  return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}

/// Noise of many sizes, 0..1.
double fbm(double x, double y, [int octaves = 5]) {
  var s = 0.0, a = 0.5, n = 0.0;
  for (var i = 0; i < octaves; i++) {
    s += a * noise(x, y);
    n += a;
    a *= 0.5;
    x = x * 2.03 + 17.1;
    y = y * 2.03 + 9.2;
  }
  return s / n;
}

double smooth(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

C3 mixC(C3 a, C3 b, double t) => C3(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t);

/// Paints every point of [r] (one each [step]) with its own colour and strength.
void field(ui.Canvas cv, ui.Rect r, double step, (C3, double) Function(double x, double y) at, {ui.BlendMode mode = ui.BlendMode.srcOver}) {
  final cols = math.max(1, (r.width / step).ceil()), rows = math.max(1, (r.height / step).ceil());
  const band = 40;
  for (var j0 = 0; j0 < rows; j0 += band) {
    final n = math.min(band, rows - j0), pos = Float32List((cols + 1) * (n + 1) * 2), ink = Int32List((cols + 1) * (n + 1)), idx = Uint16List(cols * n * 6);
    var i = 0;
    for (var j = 0; j <= n; j++) {
      for (var k = 0; k <= cols; k++, i++) {
        final x = r.left + r.width * k / cols, y = r.top + r.height * (j0 + j) / rows;
        final (c, a) = at(x, y);
        pos[i * 2] = x;
        pos[i * 2 + 1] = y;
        // vertices are blended with their strength already in the colour
        ink[i] = col(c.r.clamp(0.0, 1.0), c.g.clamp(0.0, 1.0), c.b.clamp(0.0, 1.0), a.clamp(0.0, 1.0)).value;
      }
    }
    var w = 0;
    for (var j = 0; j < n; j++) {
      for (var k = 0; k < cols; k++) {
        final q = j * (cols + 1) + k;
        for (final e in [q, q + 1, q + cols + 1, q + 1, q + cols + 2, q + cols + 1]) {
          idx[w++] = e;
        }
      }
    }
    final v = ui.Vertices.raw(ui.VertexMode.triangles, pos, colors: ink, indices: idx);
    cv.drawVertices(v, ui.BlendMode.dst, ui.Paint()..blendMode = mode);
    v.dispose();
  }
}

/// Darkens and lightens what is painted in [r], as age and weather do.
void weather(ui.Canvas cv, ui.Rect r, {double size = 60, double deep = 0.35, double step = 4, C3 tint = const C3(0.62, 0.52, 0.42), int seed = 0, double foot = 0, double streak = 0}) {
  field(cv, r, step, (x, y) {
    final a = fbm(x / size + seed * 7.3, y / size + seed * 3.1), b = fbm(x / 7 + seed, y / 7, 3);
    var d = smooth(0.42, 0.82, a) * deep + (b - 0.5) * deep * 0.45;
    if (streak > 0) d += streak * smooth(0.52, 0.8, fbm(x / 6 + seed, y / 130, 4)) * (1 - 0.6 * (y - r.top) / r.height);
    if (foot > 0) d += foot * math.pow((y - r.top) / r.height, 5) * (0.5 + fbm(x / 18, y / 18 + seed, 3));
    d = d.clamp(0.0, 0.8);
    return (mixC(const C3(1, 1, 1), tint, d), 1);
  }, mode: ui.BlendMode.multiply);
}

/// A dry stone wall: uneven courses, every stone with its own tone, moss and light.
void stoneWall(Cx c, double x, double y, double w, double h, double size) {
  final cv = c.cv;
  cv.save();
  cv.transform(c.ctm.m4());
  final r = ui.Rect.fromLTWH(x, y, w, h);
  cv.clipRect(r);
  cv.drawRect(r, ui.Paint()..color = const ui.Color(0xFF3B352F));
  var row = 0;
  for (var py = y; py < y + h; row++) {
    final hh = size * (0.62 + 0.3 * _hash(row, 5));
    for (var px = x - size * _hash(row, 9), i = 0; px < x + w; i++) {
      final ww = size * (0.8 + 1.1 * _hash(i, row + 20)), v = _hash(i, row + 50), k = mixC(const C3(0.42, 0.39, 0.35), const C3(0.64, 0.6, 0.53), v) * (py == y ? 1.12 : 1);
      final b = ui.RRect.fromRectAndRadius(ui.Rect.fromLTWH(px + 1.2, py + 1, ww - 2.4, hh - 2), ui.Radius.circular(size * (0.12 + 0.12 * _hash(i, row + 80))));
      final light = mixC(k, const C3(1, 0.96, 0.86), 0.2), dark = k * 0.58;
      cv.drawRRect(b, ui.Paint()..shader = ui.Gradient.linear(b.outerRect.topLeft, b.outerRect.bottomRight, [col(light.r, light.g, light.b), col(k.r, k.g, k.b), col(dark.r, dark.g, dark.b)], const [0, 0.4, 1]));
      for (var j = 0; j < 7; j++) {
        final q = size * 0.05 * (0.4 + _hash(i * 7 + j, row)), moss = v < 0.3;
        cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(px + ww * (0.1 + 0.8 * _hash(i * 9 + j, row + 3)), py + hh * (0.15 + 0.7 * _hash(i * 5 + j, row + 7))), width: q * 4, height: q * 2),
            ui.Paint()..color = moss ? col(0.3, 0.34, 0.18, 0.4) : j.isEven ? col(0.2, 0.18, 0.16, 0.22) : col(0.85, 0.82, 0.74, 0.2));
      }
      px += ww;
    }
    py += hh;
  }
  cv.restore();
}
