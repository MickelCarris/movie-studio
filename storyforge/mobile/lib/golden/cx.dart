// A small drawing layer with the same behaviour as cairo, so the Golden Seed
// characters (first drawn in Python with cairo) can be copied over line by line
// and look the same: paths are built in device space with the transform that
// is active while they are built, strokes use the transform active when they
// are drawn, gradients keep the transform active when they were set, and
// save()/restore() also keep colour, line width and clip, like cairo.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

const double pi = math.pi;

/// Affine matrix [a b c d e f]: x' = a*x + c*y + e, y' = b*x + d*y + f.
class Aff {
  final double a, b, c, d, e, f;
  const Aff(this.a, this.b, this.c, this.d, this.e, this.f);
  static const identity = Aff(1, 0, 0, 1, 0, 0);
  Aff mul(Aff m) => Aff(
        a * m.a + c * m.b,
        b * m.a + d * m.b,
        a * m.c + c * m.d,
        b * m.c + d * m.d,
        a * m.e + c * m.f + e,
        b * m.e + d * m.f + f,
      );
  Aff translate(double x, double y) => mul(Aff(1, 0, 0, 1, x, y));
  Aff scale(double x, double y) => mul(Aff(x, 0, 0, y, 0, 0));
  Aff rotate(double r) {
    final cs = math.cos(r), sn = math.sin(r);
    return mul(Aff(cs, sn, -sn, cs, 0, 0));
  }

  double det() => a * d - b * c;
  Aff inverse() {
    final dt = det();
    final ia = d / dt, ib = -b / dt, ic = -c / dt, id = a / dt;
    return Aff(ia, ib, ic, id, -(ia * e + ic * f), -(ib * e + id * f));
  }

  double tx(double x, double y) => a * x + c * y + e;
  double ty(double x, double y) => b * x + d * y + f;
  bool get isIdentity => a == 1 && b == 0 && c == 0 && d == 1 && e == 0 && f == 0;
  Float64List m4() => Float64List.fromList(
      [a, b, 0, 0, c, d, 0, 0, 0, 0, 1, 0, e, f, 0, 1]);
}

/// A colour as r,g,b in 0..1 (like the Python tuples).
class C3 {
  final double r, g, b;
  const C3(this.r, this.g, this.b);
  C3 operator *(double k) => C3(r * k, g * k, b * k);
}

ui.Color col(double r, double g, double b, [double a = 1]) => ui.Color.fromARGB(
    (a.clamp(0.0, 1.0) * 255).round(),
    (r.clamp(0.0, 1.0) * 255).round(),
    (g.clamp(0.0, 1.0) * 255).round(),
    (b.clamp(0.0, 1.0) * 255).round());

abstract class Pattern {
  ui.Shader shader(Aff toUser); // toUser maps pattern space -> drawing space
}

class LinearGradient extends Pattern {
  final double x0, y0, x1, y1;
  final List<double> stops = [];
  final List<ui.Color> colors = [];
  LinearGradient(this.x0, this.y0, this.x1, this.y1);
  void stopRgb(double o, double r, double g, double b) => stopRgba(o, r, g, b, 1);
  void stopRgba(double o, double r, double g, double b, double a) {
    stops.add(o);
    colors.add(col(r, g, b, a));
  }

  @override
  ui.Shader shader(Aff toUser) {
    final m = toUser;
    var p0 = ui.Offset(x0, y0), p1 = ui.Offset(x1, y1);
    if (p0 == p1) p1 = ui.Offset(x1 + 1e-3, y1);
    return ui.Gradient.linear(p0, p1, colors, stops, ui.TileMode.clamp, m.m4());
  }
}

class RadialGradient extends Pattern {
  final double cx0, cy0, r0, cx1, cy1, r1;
  final List<double> stops = [];
  final List<ui.Color> colors = [];
  RadialGradient(this.cx0, this.cy0, this.r0, this.cx1, this.cy1, this.r1);
  void stopRgb(double o, double r, double g, double b) => stopRgba(o, r, g, b, 1);
  void stopRgba(double o, double r, double g, double b, double a) {
    stops.add(o);
    colors.add(col(r, g, b, a));
  }

  @override
  ui.Shader shader(Aff toUser) {
    final m = toUser;
    final rr = math.max(r1, 1e-3);
    if (cx0 == cx1 && cy0 == cy1 && r0 == 0) {
      return ui.Gradient.radial(
          ui.Offset(cx1, cy1), rr, colors, stops, ui.TileMode.clamp, m.m4());
    }
    return ui.Gradient.radial(ui.Offset(cx1, cy1), rr, colors, stops,
        ui.TileMode.clamp, m.m4(), ui.Offset(cx0, cy0), r0);
  }
}

class CxState {
  Aff ctm;
  ui.Color? color;
  Pattern? pattern;
  Aff patternCtm;
  double lw;
  ui.StrokeCap cap;
  ui.StrokeJoin join;
  CxState(this.ctm, this.color, this.pattern, this.patternCtm, this.lw, this.cap, this.join);
  CxState copy() => CxState(ctm, color, pattern, patternCtm, lw, cap, join);
}

/// The cairo-like context. Coordinates and calls follow cairo exactly.
class Cx {
  final ui.Canvas cv;
  CxState s;
  final List<CxState> _stack = [];
  ui.Path _path = ui.Path();
  bool _has = false;

  Cx(this.cv, [Aff base = Aff.identity])
      : s = CxState(base, const ui.Color(0xFF000000), null, base, 2.0,
            ui.StrokeCap.butt, ui.StrokeJoin.miter);

  Aff get ctm => s.ctm;

  // ---- painted figures: every solid shape gets light, shade and a round edge
  /// On while a character is drawn. Shapes and colours stay exactly the same.
  bool painted = false;
  double lightX = -0.55, lightY = -0.83; // towards the light, on the screen
  C3 lightCol = const C3(1, 0.95, 0.84);
  bool _ink = false; // the black outline colour is set

  /// The colour of the shape being filled, when it can be shaded.
  ui.Color? get _solid {
    final p = s.pattern;
    if (p == null) return s.color;
    if (p is LinearGradient && p.colors.length == 2 && p.colors.every((k) => k.alpha == 255)) return p.colors.first;
    return null;
  }

  void _shade(ui.Path path) {
    final k = _solid;
    if (k == null || k.alpha < 250 || _ink) return;
    final b = path.getBounds(), small = math.min(b.width, b.height);
    if (small < 9 || !small.isFinite) return; // too small to see
    final r = k.red / 255, g = k.green / 255, bl = k.blue / 255, lum = r * 0.3 + g * 0.6 + bl * 0.1;
    final w = (small * 0.2).clamp(1.6, 46.0);
    cv.save();
    cv.clipPath(path);
    // the side away from the light turns into its own deep colour
    cv.drawPath(
        path.shift(ui.Offset(lightX * w * 0.95, lightY * w * 0.95)),
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = w * 1.9
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, w * 0.55)
          ..color = col(r * 0.3 + 0.03, g * 0.22, bl * 0.24 + 0.02, lum > 0.75 ? 0.4 : 0.55));
    // and the side facing it catches a soft edge of light
    cv.drawPath(
        path.shift(ui.Offset(-lightX * w * 0.62, -lightY * w * 0.62)),
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = w * 0.9
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, w * 0.4)
          ..color = col(r + (lightCol.r - r) * 0.6, g + (lightCol.g - g) * 0.6, bl + (lightCol.b - bl) * 0.6, lum < 0.15 ? 0.1 : lum > 0.75 ? 0.5 : 0.36));
    cv.restore();
  }

  // ---- state
  void save() {
    _stack.add(s.copy());
    cv.save();
  }

  void restore() {
    s = _stack.removeLast();
    cv.restore();
  }

  /// Everything drawn until [popOpacity] is see-through ([a] = 0..1).
  void pushOpacity(double a) =>
      cv.saveLayer(null, ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, a.clamp(0.0, 1.0)));
  void popOpacity() => cv.restore();

  void translate(double x, double y) => s.ctm = s.ctm.translate(x, y);
  void scale(double x, double y) => s.ctm = s.ctm.scale(x, y);
  void rotate(double r) => s.ctm = s.ctm.rotate(r);

  void setRgba(double r, double g, double b, [double a = 1]) {
    _ink = painted && r == 0.12 && g == 0.07 && b == 0.05;
    // the hard black line becomes a thin, dark edge of paint
    s.color = _ink ? col(0.2, 0.1, 0.07, a * 0.78) : col(r, g, b, a);
    s.pattern = null;
  }

  void setSource(Pattern p) {
    _ink = false;
    s.pattern = p;
    s.patternCtm = s.ctm;
    s.color = null;
  }

  void setLineWidth(double w) => s.lw = w;
  void setLineCap(ui.StrokeCap c) => s.cap = c;
  void setLineJoin(ui.StrokeJoin j) => s.join = j;

  // ---- path
  void newPath() {
    _path = ui.Path();
    _has = false;
  }

  void moveTo(double x, double y) {
    final dx = s.ctm.tx(x, y), dy = s.ctm.ty(x, y);
    _path.moveTo(dx, dy);
    _has = true;
  }

  void lineTo(double x, double y) {
    if (!_has) return moveTo(x, y);
    final dx = s.ctm.tx(x, y), dy = s.ctm.ty(x, y);
    _path.lineTo(dx, dy);
  }

  void curveTo(double x1, double y1, double x2, double y2, double x3, double y3) {
    if (!_has) moveTo(x1, y1);
    final m = s.ctm;
    _path.cubicTo(m.tx(x1, y1), m.ty(x1, y1), m.tx(x2, y2), m.ty(x2, y2), m.tx(x3, y3), m.ty(x3, y3));
  }

  void closePath() {
    if (!_has) return;
    _path.close();
  }

  void rectangle(double x, double y, double w, double h) {
    moveTo(x, y);
    lineTo(x + w, y);
    lineTo(x + w, y + h);
    lineTo(x, y + h);
    closePath();
  }

  /// cairo_arc: from angle a1 to a2 (increasing), joined to the current point.
  void arc(double xc, double yc, double r, double a1, double a2) {
    while (a2 < a1) {
      a2 += 2 * pi;
    }
    final sx = xc + r * math.cos(a1), sy = yc + r * math.sin(a1);
    if (_has) {
      lineTo(sx, sy);
    } else {
      moveTo(sx, sy);
    }
    final total = a2 - a1;
    if (total <= 0 || r <= 0) return;
    final n = math.max(1, (total / (pi / 2)).ceil());
    final step = total / n;
    final k = 4 / 3 * math.tan(step / 4);
    var a = a1;
    for (var i = 0; i < n; i++) {
      final b = a + step;
      final c0 = math.cos(a), s0 = math.sin(a), c1 = math.cos(b), s1 = math.sin(b);
      curveTo(xc + r * (c0 - k * s0), yc + r * (s0 + k * c0), xc + r * (c1 + k * s1),
          yc + r * (s1 - k * c1), xc + r * c1, yc + r * s1);
      a = b;
    }
  }

  // ---- drawing
  ui.Paint _paint(Aff drawSpace) {
    final p = ui.Paint()..isAntiAlias = true;
    if (s.pattern != null) {
      // pattern space -> device = patternCtm; device -> draw space = drawSpace^-1
      final m = drawSpace.isIdentity ? s.patternCtm : drawSpace.inverse().mul(s.patternCtm);
      p.shader = s.pattern!.shader(m);
    } else {
      p.color = s.color ?? const ui.Color(0xFF000000);
    }
    return p;
  }

  void fillPreserve() {
    if (!_has) return;
    cv.drawPath(_path, _paint(Aff.identity)..style = ui.PaintingStyle.fill);
    if (painted) _shade(_path);
  }

  void fill() {
    fillPreserve();
    newPath();
  }

  void strokePreserve() {
    if (!_has) return;
    final m = s.ctm;
    final p = _paint(m)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = _ink ? s.lw * 0.62 : s.lw
      ..strokeCap = s.cap
      ..strokeJoin = s.join
      ..strokeMiterLimit = 10;
    if (m.isIdentity) {
      cv.drawPath(_path, p);
    } else {
      // Pen lives in user space (cairo): draw the device path back in user
      // space with the canvas transformed by the current matrix.
      cv.save();
      cv.transform(m.m4());
      cv.drawPath(_path.transform(m.inverse().m4()), p);
      cv.restore();
    }
  }

  void stroke() {
    strokePreserve();
    newPath();
  }

  void paint() => cv.drawPaint(_paint(Aff.identity));

  void clip() {
    cv.clipPath(_path, doAntiAlias: true);
    newPath();
  }
}

// ---- helpers shared by the drawing code (same names as art.py)
void rgb(Cx c, C3 k, [double a = 1]) => c.setRgba(k.r, k.g, k.b, a);

void ell(Cx c, double x, double y, double rx, double ry) {
  c.save();
  c.translate(x, y);
  c.scale(math.max(rx, 0.01), math.max(ry, 0.01));
  c.arc(0, 0, 1, 0, 2 * pi);
  c.restore();
}

double ease(double x) {
  x = x.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

/// Python's round() (halves go to the even number).
double pyRound(double x) {
  final f = x.floorToDouble();
  final d = x - f;
  if (d > 0.5) return f + 1;
  if (d < 0.5) return f;
  return (f % 2 == 0) ? f : f + 1;
}
