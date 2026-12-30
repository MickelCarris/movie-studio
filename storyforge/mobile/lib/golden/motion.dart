// Weight and follow-through. Every figure that is drawn frame after frame is
// watched here: how it really moves on the picture. From that come, by small
// springs and the drag of the air,
//  - clothes and hair that lag behind, swing on and settle,
//  - cloth that hangs straight down when the body leans, and is pushed by legs,
//  - an upper body that trails a start and tips over a stop, knees that give,
//  - steps as long as the way that is walked (feet do not slide).
// Nothing is watched outside a film (pictures, previews of a character): then
// everything hangs at rest, exactly as the characters are designed.
import 'dart:math' as math;

import 'arms.dart' show Pt;
import 'cx.dart';

class _Sim {
  double t = double.nan, dt = 0;
  final figures = <(Object, int), Figure>{};
  final count = <Object, int>{};
}

final Map<Object, _Sim> _sims = {};
_Sim? _now;

/// Starts frame [t] of [shot]. True: the shot was not at this moment before, so
/// the clothes need a run-up (see [runUp]).
bool enterFrame(Object shot, double t) {
  final known = _sims.remove(shot);
  final s = known ?? _Sim();
  _sims[shot] = s;
  while (_sims.length > 3) {
    _sims.remove(_sims.keys.first);
  }
  final step = t - s.t;
  final cold = !(step >= -1e-9 && step <= 0.4);
  if (cold) {
    s.figures.clear();
    s.dt = 0;
  } else {
    s.dt = step;
  }
  s.t = t;
  s.count.clear();
  _now = s;
  return cold && t > 0.1;
}

void leaveFrame() => _now = null;

/// The moments drawn (and thrown away) before a frame in the middle of a shot.
List<double> runUp(double t) => [for (var i = 9; i >= 1; i--) if (t - i * 0.08 >= 0) t - i * 0.08];

/// The figure drawn last: arms drawn afterwards belong to it.
Figure? lastFigure;

/// The movement of the figure standing at ([x], [y]); [u] = 1% of its height.
Figure watch(Cx c, Object look, double x, double y, double u) {
  final s = _now;
  if (s == null) return lastFigure = Figure._()..still = true;
  final n = s.count[look] = (s.count[look] ?? 0) + 1;
  final f = s.figures.putIfAbsent((look, n), Figure._);
  f._step(c.ctm, x, y, u, s.dt, s.t);
  return lastFigure = f;
}

class Figure {
  Figure._();
  bool still = false;
  double dt = 0, age = 0, t = 0;
  Aff _m = Aff.identity;
  double _k = 1, _u = 1; // picture units and drawn units per 1% of the height
  Pt? _at;

  /// Speed on the picture, in % of the height per second.
  double vx = 0, vy = 0;

  /// The upper body behind (-) or before (+) the feet on the picture, and how
  /// far the knees give, in % of the height.
  double lag = 0, dip = 0;
  double _lw = 0, _dw = 0;

  /// Walking: the step counted from the way, and how big the steps are (0..1.3).
  double? stepPhase;
  double stride = 1;
  double? _given;

  /// The air the figure feels when it walks on the spot.
  double air = 0;

  /// How high each arm is lifted (0..1): it pulls the shirt up with it.
  final Map<int, double> lift = {-1: 0, 1: 0}, _liftTo = {-1: 0, 1: 0};
  void noteArm(int side, double up) => _liftTo[side < 0 ? -1 : 1] = up;

  final Map<String, List<_Node>> _cloth = {};

  final Map<(Object, int, int), _HandNow> _hands = {};
  final Map<(Object, int), int> _drawn = {};

  /// The hand of one arm on its way to [shape], at ([x], [y]) in % of the height,
  /// the forearm pointing to [ang]. Each finger follows a little after the one
  /// before it; the wrist is loose, so the hand trails the arm and swings on.
  (List<double>, double) hand((Object, int) arm, List<double> shape, double x, double y, double ang, double relaxed) {
    if (still) return (shape, relaxed);
    final k = _drawn[arm] = (_drawn[arm] ?? 0) + 1;
    final h = _hands.putIfAbsent((arm.$1, arm.$2, k), () => _HandNow(List.of(shape), relaxed));
    return (h.now, h.step(shape, x, y, ang, relaxed, dt));
  }

  /// Grows softly from the start of a shot.
  double get awake => still ? 0 : (age / 0.8).clamp(0.0, 1.0);

  /// Mirrored figures (walking to the left) swing the other way.
  double get mirror => _m.det() < 0 ? -1 : 1;

  Pt _world(double x, double y) => (_m.tx(x, y) / _k, _m.ty(x, y) / _k);

  void _step(Aff m, double x, double y, double u, double d, double time) {
    dt = d;
    t = time;
    _drawn.clear();
    _m = m;
    _u = u;
    _k = math.max(1e-6, math.sqrt(m.det().abs()) * u);
    final p = _world(x, y), was = _at;
    _at = p;
    if (d <= 0) return;
    age += d;
    vx = vy = 0;
    if (was != null) {
      final dx = p.$1 - was.$1, dy = p.$2 - was.$2;
      // further than anybody can run: another place, not a movement
      if (dx.abs() + dy.abs() < 9 + 270 * d) {
        vx = dx / d;
        vy = dy / d;
      }
    }
    final n = math.max(1, (d * 120).ceil()), h = d / n;
    for (var i = 0; i < n; i++) {
      _lw += (-150 * lag - 13 * (_lw - vx)) * h;
      lag += (_lw - vx) * h;
      _dw += (-300 * dip - 17 * (_dw - vy)) * h;
      dip += (_dw - vy) * h;
    }
    lag = lag.clamp(-3.6, 3.6);
    dip = dip.clamp(-1.6, 5.0);
    for (final s in const [-1, 1]) {
      lift[s] = lift[s]! + (_liftTo[s]! - lift[s]!) * (1 - math.exp(-12 * d));
      _liftTo[s] = 0;
    }
  }

  /// The phase of the walk for a figure given [phase]: as many steps as the way
  /// needs. [length] = the way of one full cycle at [stride] 1, in % of the height.
  double walk(double phase, double length, double slowest, double fastest) {
    if (still || dt <= 0) return stepPhase ?? phase;
    final given = _given == null ? 0.0 : (phase - _given!) / dt, v = vx.abs();
    _given = phase;
    var now = stepPhase ?? phase;
    double want, pace;
    if (v > 7) {
      // on its way: long quick steps when fast, short ones when slow
      want = math.sqrt(v / length).clamp(0.45, 1.22);
      pace = (v / (length * want)).clamp(slowest, fastest);
    } else if (given.abs() > 0.15) {
      want = 1; // walking with the picture, or on the spot
      pace = given;
    } else {
      want = 0; // stopped: the feet come together
      pace = 0;
    }
    air = v > 7 ? 0 : given.abs() > 0.15 ? -given.abs() * length * mirror : 0;
    stride += (want - stride) * (1 - math.exp(-9 * dt));
    now += pace * dt;
    return stepPhase = now;
  }

  /// A piece of cloth or hair hanging from the line ([x0]..[x1], [y0]) down to
  /// ([X0]..[X1], [y1]) (as drawn at rest). Gives back where each of its points
  /// is now. [stiff]: how tight it sits; [drag]: how much air it catches; [g]:
  /// how straight it hangs down when the body leans; [calm]: how heavy and slow it is. [push]: how far legs press
  /// the edge out at a depth 0..1 (left edge, right edge), in drawn units. [legs]: how
  /// far left and right the legs are there: the cloth never lets them through.
  Cloth cloth(String part, double x0, double x1, double y0, double nx0, double nx1, double y1,
      {int cols = 4, double stiff = 95, double drag = 4.2, double g = 0.6, double most = 12, double calm = 2.2, (double, double) Function(double v)? push, (double, double) Function(double v)? legs}) {
    final out = Cloth._(x0, x1, y0, nx0, nx1, y1, cols);
    if (still) {
      if (push != null) {
        for (var i = 0; i < Cloth.rows; i++) {
          final (l, r) = push((i + 1) / Cloth.rows);
          for (var j = 0; j < cols; j++) {
            final f = cols == 1 ? 0.5 : j / (cols - 1);
            out._d[j * Cloth.rows + i] = (l * (1 - f) + r * f, 0);
          }
        }
      }
      return out;
    }
    final nodes = _cloth[part] ??= [for (var i = 0; i < cols * Cloth.rows; i++) _Node()];
    final inv = _m.inverse(), scale = _k, turned = math.atan2(_m.b, _m.a * mirror).abs();
    final hang = turned > 1.0 ? 0.0 : g;
    for (var j = 0; j < cols; j++) {
      final f = cols == 1 ? 0.5 : j / (cols - 1);
      final ax = x0 + (x1 - x0) * f, a = _world(ax, y0);
      var pdx = 0.0, pdy = 0.0;
      final edge = (f - 0.5).abs() * 2, tight = stiff * (1.12 - 0.24 * edge);
      for (var i = 0; i < Cloth.rows; i++) {
        final v = (i + 1) / Cloth.rows, node = nodes[j * Cloth.rows + i];
        final lx = ax + (nx0 + (nx1 - nx0) * f - ax) * v, ly = y0 + (y1 - y0) * v;
        final r = _world(lx, ly);
        // straight down from where it is fixed
        final gx = a.$1 + (lx - ax) * mirror / _u, gy = a.$2 + (ly - y0) / _u;
        var tx = r.$1 + (gx - r.$1) * hang, ty = r.$2 + (gy - r.$2) * hang;
        var need = 0.0;
        if (push != null) {
          final (l, rr) = push(v);
          need = (l * (1 - f) + rr * f) * mirror / _u;
          tx += need;
        }
        node.step(tx, ty, pdx, pdy, tight * (1 - 0.18 * i), drag, air + _gust(j * 0.7 + part.length), dt, most * v, calm);
        pdx = node.dx;
        pdy = node.dy;
        // swung out, it does not reach as far down
        final len = math.max(1.0, (ly - y0).abs() / _u), up = node.dx * node.dx / (2.4 * len);
        final wx = (tx + node.dx) * scale, wy = (ty + node.dy - up) * scale;
        var ox = inv.tx(wx, wy);
        if (legs != null && (f == 0 || f == 1)) {
          final (lo, hi) = legs(v);
          ox = f == 0 ? math.min(ox, lo) : math.max(ox, hi);
        }
        out._d[j * Cloth.rows + i] = (ox - lx, inv.ty(wx, wy) - ly);
      }
    }
    return out;
  }

  double _gust(double p) => 4.5 * math.sin(t * 1.35 + p) + 3 * math.sin(t * 2.9 + p * 1.7);
}

class _Node {
  double dx = 0, dy = 0, wx = 0, wy = 0;
  double? tx, ty;
  void step(double x, double y, double pdx, double pdy, double stiff, double drag, double air, double dt, double most, double calm) {
    final ox = tx, oy = ty;
    tx = x;
    ty = y;
    if (dt <= 0 || ox == null || oy == null) return;
    var vx = (x - ox) / dt, vy = (y - oy) / dt;
    if ((x - ox).abs() + (y - oy).abs() > 9 + 270 * dt) {
      vx = vy = 0; // another place, or turned round
      wx = wy = 0;
    }
    final n = math.max(1, (dt * 120).ceil()), h = dt / n;
    for (var i = 0; i < n; i++) {
      wx += (-stiff * (dx - 0.85 * pdx) - drag * (wx - air) - calm * (wx - vx)) * h;
      wy += (-stiff * 1.6 * (dy - 0.85 * pdy) - drag * wy - (5 + calm * 0.6) * (wy - vy)) * h;
      dx += (wx - vx) * h;
      dy += (wy - vy) * h;
    }
    if (dx.abs() > most) {
      dx = most * dx.sign;
      if ((wx - vx) * dx > 0) wx = vx;
    }
    if (dy.abs() > most * 0.45) {
      dy = most * 0.45 * dy.sign;
      if ((wy - vy) * dy > 0) wy = vy;
    }
  }
}

/// Where the points of a hanging piece are now: call it with a point as drawn at rest.
class Cloth {
  static const rows = 3;
  final double x0, x1, y0, nx0, nx1, y1;
  final int cols;
  final List<Pt> _d;
  Cloth._(this.x0, this.x1, this.y0, this.nx0, this.nx1, this.y1, this.cols) : _d = List.filled(cols * rows, (0.0, 0.0));

  Pt off(double x, double y) {
    final v = y1 == y0 ? 0.0 : ((y - y0) / (y1 - y0)).clamp(0.0, 1.1);
    if (v == 0) return (0, 0);
    final l = x0 + (nx0 - x0) * v, r = x1 + (nx1 - x1) * v;
    final f = cols == 1 || (r - l).abs() < 1e-6 ? 0.0 : ((x - l) / (r - l)).clamp(0.0, 1.0) * (cols - 1);
    final j = math.min(f.floor(), math.max(0, cols - 2)), fj = f - j;
    Pt at(int row) {
      if (row < 0) return (0, 0);
      final a = _d[j * rows + row], b = cols == 1 ? a : _d[(j + 1) * rows + row];
      return (a.$1 + (b.$1 - a.$1) * fj, a.$2 + (b.$2 - a.$2) * fj);
    }

    final q = v * rows - 1, i = math.min(q.floor(), rows - 2), k = q - i;
    final a = at(i), b = at(i + 1);
    return (a.$1 + (b.$1 - a.$1) * k, a.$2 + (b.$2 - a.$2) * k);
  }

  Pt call(double x, double y) {
    final o = off(x, y);
    return (x + o.$1, y + o.$2);
  }

  /// How strongly the hem is swinging out, for deeper folds (0..1).
  double get swing => (_d.fold(0.0, (double m, p) => math.max(m, p.$1.abs())) / math.max(1.0, (y1 - y0).abs()) * 3).clamp(0.0, 1.0);
}

class _HandNow {
  final List<double> now, _v;
  double? _x, _y;
  double wrist, _wv = 0, _drag = 0;
  _HandNow(this.now, this.wrist) : _v = List.filled(now.length, 0);

  double step(List<double> to, double x, double y, double ang, double relaxed, double dt) {
    final ox = _x, oy = _y;
    _x = x;
    _y = y;
    if (dt <= 0 || ox == null || oy == null) return wrist;
    final far = (x - ox).abs() + (y - oy).abs() > 6 + 180 * dt;
    if (far) {
      // another moment, not a movement
      now.setAll(0, to);
      _v.fillRange(0, _v.length, 0);
      _wv = _drag = 0;
      return wrist = relaxed;
    }
    final across = (-math.sin(ang) * (x - ox) + math.cos(ang) * (y - oy)) / dt, n = math.max(1, (dt * 120).ceil()), h = dt / n;
    for (var i = 0; i < n; i++) {
      _drag += ((-across * 0.0115).clamp(-0.62, 0.62) - _drag) * (1 - math.exp(-26 * h));
      _wv += (210 * (_drag + relaxed - wrist) - 13.5 * _wv) * h;
      wrist += _wv * h;
      for (var j = 0; j < now.length; j++) {
        // forefinger first, little finger last; the thumb and the palm in between
        final w = j < 12 ? 24.0 - 3.0 * (j ~/ 3) : j < 15 ? 21.0 : 15.0;
        _v[j] += (w * w * (to[j] - now[j]) - 1.75 * w * _v[j]) * h;
        now[j] += _v[j] * h;
      }
    }
    return wrist;
  }
}
