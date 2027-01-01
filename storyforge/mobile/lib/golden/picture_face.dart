// Finds the faces in a picture: where the eyes are, where the lips meet, where
// the chin ends. Made for the round-eyed 3D cartoon faces of the series, seen
// from the front. Works on the phone, without internet.
import 'dart:math' as math;
import 'dart:typed_data';

/// One eye in picture points: middle, half width, half height, and the iris.
class PicEye {
  double x, y, hw, hh, ix, iy, ir;
  PicEye(this.x, this.y, this.hw, this.hh, this.ix, this.iy, this.ir);
  List<double> toJson() => [x, y, hw, hh, ix, iy, ir];
  static PicEye fromJson(List l) {
    final d = [for (final v in l) (v as num).toDouble()];
    return PicEye(d[0], d[1], d[2], d[3], d[4], d[5], d[6]);
  }
}

/// A face that can speak.
class PicFace {
  final PicEye left, right; // as we see them
  /// The line where the lips meet: from corner to corner, 9 heights.
  double x0, x1;
  List<double> lip;
  double chin;
  int lidLeft, lidRight; // colour of the skin above each eye (0xRRGGBB)
  String who; // whose face it is
  PicFace(this.left, this.right, this.x0, this.x1, this.lip, this.chin, this.lidLeft, this.lidRight, {this.who = ''});

  /// Distance between the eyes: the measure for everything else.
  double get size => math.sqrt(math.pow(right.x - left.x, 2) + math.pow(right.y - left.y, 2));
  double get midX => (left.x + right.x) / 2;
  double get eyeY => (left.y + right.y) / 2;
  double get mouthX => (x0 + x1) / 2;
  double get mouthY => lip[4];
  double lipAt(double x) {
    final q = ((x - x0) / math.max(1, x1 - x0) * 8).clamp(0.0, 8.0), i = math.min(7, q.floor());
    return lip[i] + (lip[i + 1] - lip[i]) * (q - i);
  }

  Map<String, Object> toJson() => {'l': left.toJson(), 'r': right.toJson(), 'x': [x0, x1], 'lip': lip, 'chin': chin, 'lids': [lidLeft, lidRight], 'who': who};
  static PicFace fromJson(Map j) => PicFace(PicEye.fromJson(j['l'] as List), PicEye.fromJson(j['r'] as List), ((j['x'] as List)[0] as num).toDouble(), ((j['x'] as List)[1] as num).toDouble(),
      [for (final v in j['lip'] as List) (v as num).toDouble()], (j['chin'] as num).toDouble(), (j['lids'] as List)[0] as int, (j['lids'] as List)[1] as int, who: '${j['who'] ?? ''}');
}

/// A picture as plain numbers, for looking at it.
class PicPixels {
  final Uint8List rgba;
  final int w, h;
  PicPixels(this.rgba, this.w, this.h);

  PicPixels smaller(int to) {
    if (w <= to) return this;
    final k = w / to, nh = (h / k).floor(), out = Uint8List(to * nh * 4);
    for (var y = 0; y < nh; y++) {
      final y0 = (y * k).floor(), y1 = math.max(y0 + 1, math.min(h, ((y + 1) * k).floor()));
      for (var x = 0; x < to; x++) {
        final x0 = (x * k).floor(), x1 = math.max(x0 + 1, math.min(w, ((x + 1) * k).floor()));
        var r = 0, g = 0, b = 0, n = 0;
        for (var yy = y0; yy < y1; yy++) {
          for (var xx = x0; xx < x1; xx++) {
            final i = (yy * w + xx) * 4;
            r += rgba[i];
            g += rgba[i + 1];
            b += rgba[i + 2];
            n++;
          }
        }
        final o = (y * to + x) * 4;
        out[o] = r ~/ n;
        out[o + 1] = g ~/ n;
        out[o + 2] = b ~/ n;
        out[o + 3] = 255;
      }
    }
    return PicPixels(out, to, nh);
  }

  /// 0..1: the white of an eye (bright, hardly any colour).
  double white(int x, int y) {
    if (x < 0 || y < 0 || x >= w || y >= h) return 0;
    final i = (y * w + x) * 4, r = rgba[i], g = rgba[i + 1], b = rgba[i + 2], hi = math.max(r, math.max(g, b)), lo = math.min(r, math.min(g, b));
    return ((lo - 80) / 45).clamp(0.0, 1.0) * (1 - ((hi - lo - 0.16 * hi) / 30).clamp(0.0, 1.0));
  }

  double light(int x, int y) {
    x = x.clamp(0, w - 1);
    y = y.clamp(0, h - 1);
    final i = (y * w + x) * 4;
    return (rgba[i] * 0.3 + rgba[i + 1] * 0.59 + rgba[i + 2] * 0.11) / 255;
  }

  /// 0..1: like skin (warm: red over green over blue).
  double skin(int x, int y) {
    if (x < 0 || y < 0 || x >= w || y >= h) return 0;
    final i = (y * w + x) * 4, r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
    if (r < 45 || r <= g || g < b - 4) return 0;
    return ((r - b) / r / 0.25).clamp(0.0, 1.0);
  }
}

class _Sum {
  final Float64List s;
  final int w, h;
  _Sum(this.w, this.h, double Function(int, int) f) : s = Float64List((w + 1) * (h + 1)) {
    for (var y = 0; y < h; y++) {
      var row = 0.0;
      for (var x = 0; x < w; x++) {
        row += f(x, y);
        s[(y + 1) * (w + 1) + x + 1] = s[y * (w + 1) + x + 1] + row;
      }
    }
  }
  double mean(double a, double b, double c, double d) {
    final x0 = a.floor().clamp(0, w), y0 = b.floor().clamp(0, h), x1 = c.ceil().clamp(0, w), y1 = d.ceil().clamp(0, h);
    if (x1 <= x0 || y1 <= y0) return 0;
    return (s[y1 * (w + 1) + x1] - s[y0 * (w + 1) + x1] - s[y1 * (w + 1) + x0] + s[y0 * (w + 1) + x0]) / ((x1 - x0) * (y1 - y0));
  }
}

/// The faces of the picture, from left to right.
List<PicFace> findFaces(PicPixels full, {int atMost = 4}) {
  final p = full.smaller(960), k = full.w / p.w;
  final white = _Sum(p.w, p.h, p.white), dark = _Sum(p.w, p.h, (x, y) => ((0.42 - p.light(x, y)) / 0.2).clamp(0.0, 1.0)), skin = _Sum(p.w, p.h, p.skin);
  final shine = _Sum(p.w, p.h, p.light), shine2 = _Sum(p.w, p.h, (x, y) => p.light(x, y) * p.light(x, y));
  // a cheek is smooth; a board with letters is not
  bool rough(double a, double b, double c, double d) {
    final m = shine.mean(a, b, c, d);
    return m < 0.3 && math.sqrt(math.max(0, shine2.mean(a, b, c, d) - m * m)) > 0.31 * m;
  }

  /// How alike two patches are (-1..1), the second one seen in a mirror or not.
  double alike(double ax, double ay, double bx, double by, double hw, double hh, {bool mirror = true, double y0 = -1, double y1 = 1}) {
    const n = 13, m = 11;
    var sa = 0.0, sb = 0.0, aa = 0.0, bb = 0.0, ab = 0.0;
    for (var j = 0; j < m; j++) {
      final v = (y0 + (y1 - y0) * j / (m - 1)) * hh;
      for (var i = 0; i < n; i++) {
        final u = (i / (n - 1) * 2 - 1) * hw;
        final a = p.light((ax + u).round(), (ay + v).round()), b = p.light((bx + (mirror ? -u : u)).round(), (by + v).round());
        sa += a;
        sb += b;
        aa += a * a;
        bb += b * b;
        ab += a * b;
      }
    }
    const c = n * m;
    final va = aa - sa * sa / c, vb = bb - sb * sb / c;
    return va < 1e-4 || vb < 1e-4 ? 0 : (ab - sa * sb / c) / math.sqrt(va * vb);
  }

  final eyes = <(double, double, double, double)>[]; // score, x, y, r
  for (var r = 2.5; r < 40; r *= 1.18) {
    final step = math.max(1, (r / 4).floor());
    for (var y = (r * 2).ceil(); y < p.h - r * 2; y += step) {
      for (var x = (r * 2).ceil(); x < p.w - r * 2; x += step) {
        final d = dark.mean(x - r * 0.62, y - r * 0.62, x + r * 0.62, y + r * 0.62);
        if (d < 0.38) continue;
        final a = white.mean(x - r * 1.7, y - r * 0.45, x - r * 1.12, y + r * 0.45), b = white.mean(x + r * 1.12, y - r * 0.45, x + r * 1.7, y + r * 0.45);
        if (math.max(a, b) < 0.13) continue;
        // skin above and below, a round iris (not a stripe that goes on)
        final s = skin.mean(x - r, y + r * 1.8, x + r, y + r * 3.0) * 0.6 + skin.mean(x - r, y - r * 3.4, x + r, y - r * 2.0) * 0.4;
        if (s < 0.2) continue;
        // white and dark lie inside skin, a letter lies on a board: right above and below the iris there is no white
        if (white.mean(x - r * 0.5, y + r * 1.5, x + r * 0.5, y + r * 2.4) > 0.6 || white.mean(x - r * 0.5, y - r * 2.6, x + r * 0.5, y - r * 1.6) > 0.6) continue;
        final v = d + math.min(a, b) * 1.1 + math.max(a, b) * 0.5 + s * 0.6;
        eyes.add((v, x.toDouble(), y.toDouble(), r));
      }
    }
  }
  eyes.sort((a, b) => b.$1.compareTo(a.$1));
  final best = <(double, double, double, double)>[];
  for (final e in eyes) {
    if (best.length >= 420) break;
    if (best.every((o) => (o.$2 - e.$2).abs() > math.max(o.$4, e.$4) * 0.9 || (o.$3 - e.$3).abs() > math.max(o.$4, e.$4) * 0.9)) best.add(e);
  }
  final pairs = <(double, (double, double, double, double), (double, double, double, double))>[];
  for (final a in best) {
    for (final b in best) {
      final dx = b.$2 - a.$2, dy = (b.$3 - a.$3).abs(), r = (a.$4 + b.$4) / 2;
      if (dx < p.w * 0.024 || dx < r * 3.4 || dx > r * 14 || dy > dx * 0.4) continue;
      final ratio = math.max(a.$4, b.$4) / math.min(a.$4, b.$4);
      if (ratio > 2.3) continue;
      final mx = (a.$2 + b.$2) / 2, my = (a.$3 + b.$3) / 2;
      final nose = skin.mean(mx - dx * 0.12, my - dx * 0.05, mx + dx * 0.12, my + dx * 0.4), cheeks = skin.mean(mx - dx * 0.4, my + dx * 0.4, mx + dx * 0.4, my + dx * 0.6);
      if (nose < 0.3 || cheeks < 0.25) continue;
      // dark wood with letters is no cheek
      final coarse = [for (final e in [a, b]) rough(e.$2 - dx * 0.12, e.$3 + dx * 0.45, e.$2 + dx * 0.12, e.$3 + dx * 0.65)].every((q) => q) ? 1.0 : 0.0;
      // two eyes of one face are alike, and so are its two halves: the rim of a
      // pair of glasses, hair or a lamp beside an eye is not
      final twin = math.max(alike(a.$2, a.$3, b.$2, b.$3, dx * 0.3, dx * 0.22), alike(a.$2, a.$3, b.$2, b.$3, dx * 0.3, dx * 0.22, mirror: false));
      if (twin < -0.1) continue;
      final half = alike(mx - dx * 0.45, my, mx + dx * 0.45, my, dx * 0.45, dx, y0: -0.5, y1: 1.1);
      double under(double x, double y) => dark.mean(x - dx * 0.16, y - dx * 0.08, x + dx * 0.16, y + dx * 0.08);
      final brow = math.min(under(a.$2, a.$3 - dx * 0.42), under(b.$2, b.$3 - dx * 0.42)), bag = math.max(under(a.$2, a.$3 + dx * 0.35), under(b.$2, b.$3 + dx * 0.35)), fore = skin.mean(mx - dx * 0.5, my - dx * 0.95, mx + dx * 0.5, my - dx * 0.65);
      double lid(double x, double y) => white.mean(x - dx * 0.3, y - dx * 0.16, x + dx * 0.3, y + dx * 0.16);
      final w1 = lid(a.$2, a.$3), w2 = lid(b.$2, b.$3);
      // how much each sign says was measured on pictures with known faces, with and
      // without glasses, old and young, seen from the front and a little from the side
      final wide = dx / r;
      final v = 1.98 * (a.$1 + b.$1) + 4.22 * math.min(a.$1, b.$1) + 3.00 * nose + 1.42 * cheeks + 0.54 * twin + 4.03 * half + 2.96 * twin * half -
          1.73 * ratio - 7.03 * dy / dx + 0.25 * wide + 0.04 * math.log(r) + 3.37 * brow - 4.72 * bag + 3.26 * fore +
          1.25 * math.min(w1, w2) - 7.19 * math.max(w1, w2) - 0.45 * coarse;
      // when unsure it says so, and the user points at the eyes: that is better than
      // a mouth that opens on a cheek
      if (v > 23.5) pairs.add((v, a, b));
    }
  }
  pairs.sort((a, b) => b.$1.compareTo(a.$1));
  final out = <PicFace>[];
  final taken = <(double, double, double)>[];
  for (final (v, a, b) in pairs) {
    if (out.length >= atMost) break;
    if (v < pairs.first.$1 - 9) break; // far less sure than of the best one
    final mx = (a.$2 + b.$2) / 2, my = (a.$3 + b.$3) / 2, d = b.$2 - a.$2;
    if (taken.any((t) => (t.$1 - mx).abs() < math.max(d, t.$3) * 1.3 && (t.$2 - my).abs() < math.max(d, t.$3) * 3)) continue; // a collar under a chin is no second face
    var f = faceFrom(full, a.$2 * k, a.$3 * k, b.$2 * k, b.$3 * k);
    if (f.size < d * k * 0.75 || f.size > d * k * 1.35 || math.max(f.left.hw, f.right.hw) > math.min(f.left.hw, f.right.hw) * 1.9) {
      // the white of one eye was hidden (glasses, tears, a shadow): both eyes get
      // the same size, where the pair was seen
      PicEye eye((double, double, double, double) e) => PicEye(e.$2 * k, e.$3 * k, d * k * 0.19, d * k * 0.115, e.$2 * k, e.$3 * k, d * k * 0.1);
      f = PicFace(eye(a), eye(b), f.x0, f.x1, f.lip, f.chin, f.lidLeft, f.lidRight);
    }
    if (f.left.hw + f.right.hw > f.size * 0.95) continue;
    taken.add((mx, my, d));
    out.add(f);
  }
  return out..sort((a, b) => a.midX.compareTo(b.midX));
}

/// Measures a face whose eyes are at the two points; [mouthL], [mouthR] when
/// the user has pointed at the corners of the mouth.
PicFace faceFrom(PicPixels p, double lx, double ly, double rx, double ry, {(double, double)? mouthL, (double, double)? mouthR, double? chin}) {
  final f = math.max(12.0, math.sqrt((rx - lx) * (rx - lx) + (ry - ly) * (ry - ly)));
  final a = _eye(p, lx, ly, f), b = _eye(p, rx, ry, f);
  final mx = (lx + rx) / 2, my = (ly + ry) / 2, tilt = (ry - ly) / math.max(1, rx - lx);
  // ---- the lips: a dark thread from left to right under the nose
  final fromUser = mouthL != null && mouthR != null;
  final x0 = fromUser ? mouthL.$1 : mx - f * 0.62, x1 = fromUser ? mouthR.$1 : mx + f * 0.62;
  final n = 49, rows = 80;
  double base(double x) => fromUser ? mouthL.$2 + (mouthR.$2 - mouthL.$2) * (x - x0) / math.max(1, x1 - x0) : my + tilt * (x - mx) + f * 0.76;
  final span = fromUser ? 0.07 : 0.22; // how far up and down it may lie
  final g = f / 60; // how thick a lip line is
  double val(double x, double y) {
    var s = 0.0;
    for (var i = -1; i <= 1; i++) {
      s += p.light((x + i * g).round(), y.round());
    }
    return s / 3;
  }

  final valley = [
    for (var i = 0; i < n; i++)
      () {
        final x = x0 + (x1 - x0) * i / (n - 1), y0 = base(x);
        return [
          for (var j = 0; j < rows; j++)
            () {
              final y = y0 + (j / (rows - 1) * 2 - 1) * span * f, c = val(x, y);
              return math.min(val(x, y - 3.2 * g), val(x, y + 3.2 * g)) - c;
            }()
        ];
      }()
  ];
  var cost = List<double>.filled(rows, 0);
  final back = <List<int>>[];
  for (var i = 0; i < n; i++) {
    final u = (i / (n - 1) * 2 - 1).abs(), next = List<double>.filled(rows, 0), from = List<int>.filled(rows, 0);
    for (var j = 0; j < rows; j++) {
      var b0 = -1e9, at = j;
      for (var d = -2; d <= 2; d++) {
        final q = j + d;
        if (q < 0 || q >= rows) continue;
        final v = cost[q] - d.abs() * 0.006;
        if (v > b0) {
          b0 = v;
          at = q;
        }
      }
      next[j] = b0 + valley[i][j].clamp(-0.02, 0.16) * (fromUser ? 1 : 1.25 - 0.7 * u) - (fromUser ? 0 : ((j / (rows - 1) * 2 - 1).abs() * 0.004));
      from[j] = at;
    }
    cost = next;
    back.add(from);
  }
  var j = 0;
  for (var q = 1; q < rows; q++) {
    if (cost[q] > cost[j]) j = q;
  }
  final path = List<int>.filled(n, 0);
  for (var i = n - 1; i >= 0; i--) {
    path[i] = j;
    j = back[i][j];
  }
  double yOf(int i) => base(x0 + (x1 - x0) * i / (n - 1)) + (path[i] / (rows - 1) * 2 - 1) * span * f;
  double strength(int i) => valley[i][path[i]];
  var c0 = 0, c1 = n - 1;
  if (!fromUser) {
    final mid = [for (var i = 16; i <= 32; i++) strength(i)]..sort();
    final enough = math.max(0.006, mid[mid.length ~/ 2] * 0.3);
    var gap = 0;
    c0 = c1 = n ~/ 2;
    for (var i = n ~/ 2; i >= 0 && gap < 3; i--) {
      if (strength(i) > enough) {
        c0 = i;
        gap = 0;
      } else {
        gap++;
      }
    }
    gap = 0;
    for (var i = n ~/ 2; i < n && gap < 3; i++) {
      if (strength(i) > enough) {
        c1 = i;
        gap = 0;
      } else {
        gap++;
      }
    }
    // a mouth is never tiny, and about even on both sides of the nose
    final half = math.max(12, math.min(22, (math.min(n ~/ 2 - c0, c1 - n ~/ 2) * 1.15).round()));
    c0 = math.max(c0, n ~/ 2 - half);
    c1 = math.min(c1, n ~/ 2 + half);
    if (c1 - c0 < 18) {
      c0 = n ~/ 2 - 14;
      c1 = n ~/ 2 + 14;
    }
  }
  final xa = x0 + (x1 - x0) * c0 / (n - 1), xb = x0 + (x1 - x0) * c1 / (n - 1);
  // a smooth curve through what was found
  final lip = _smooth([
    for (var q = 0; q <= 16; q++)
      () {
        final i = c0 + (c1 - c0) * q / 16, i0 = i.floor(), t = i - i0;
        return yOf(i0) + (yOf(math.min(n - 1, i0 + 1)) - yOf(i0)) * t;
      }()
  ]);
  final low = lip.reduce(math.max);
  int lid(PicEye e) {
    var r = 0.0, g = 0.0, b = 0.0, n = 0;
    for (var y = e.y - e.hh * 2.05; y < e.y - e.hh * 1.6; y += math.max(1, f / 100)) {
      for (var x = e.x - e.hw * 0.5; x < e.x + e.hw * 0.5; x += math.max(1, f / 100)) {
        final xi = x.round(), yi = y.round();
        if (p.skin(xi, yi) < 0.3) continue;
        final i = (yi * p.w + xi) * 4;
        r += p.rgba[i];
        g += p.rgba[i + 1];
        b += p.rgba[i + 2];
        n++;
      }
    }
    return n < 4 ? 0x9A6446 : (r / n).round() << 16 | (g / n).round() << 8 | (b / n).round();
  }

  return PicFace(a, b, xa, xb, lip, chin ?? low + f * 0.36, lid(a), lid(b));
}

/// 17 heights in, 9 smooth ones out (a curve of the fourth degree).
List<double> _smooth(List<double> y) {
  const m = 5;
  final a = [for (var i = 0; i < m; i++) List<double>.filled(m + 1, 0)];
  for (var q = 0; q < y.length; q++) {
    final u = q / (y.length - 1) * 2 - 1;
    for (var i = 0; i < m; i++) {
      for (var j = 0; j < m; j++) {
        a[i][j] += math.pow(u, i + j);
      }
      a[i][m] += math.pow(u, i) * y[q];
    }
  }
  for (var i = 0; i < m; i++) {
    for (var r = 0; r < m; r++) {
      if (r == i) continue;
      final k = a[r][i] / a[i][i];
      for (var c = i; c <= m; c++) {
        a[r][c] -= k * a[i][c];
      }
    }
  }
  return [
    for (var q = 0; q < 9; q++)
      () {
        final u = q / 4 - 1;
        var v = 0.0;
        for (var i = 0; i < m; i++) {
          v += a[i][m] / a[i][i] * math.pow(u, i);
        }
        return v;
      }()
  ];
}

PicEye _eye(PicPixels p, double x, double y, double f) {
  // the white of the eye around the iris, joined together
  final r = f * 0.42, n = 64, step = 2 * r / n;
  final on = [
    for (var j = 0; j < n; j++) [for (var i = 0; i < n; i++) p.white((x - r + i * step).round(), (y - r + j * step).round()) > 0.35]
  ];
  final seen = [for (var j = 0; j < n; j++) List<bool>.filled(n, false)];
  var best = <(int, int)>[], second = <(int, int)>[];
  for (var j = 0; j < n; j++) {
    for (var i = 0; i < n; i++) {
      if (!on[j][i] || seen[j][i]) continue;
      final part = <(int, int)>[(i, j)];
      seen[j][i] = true;
      for (var q = 0; q < part.length; q++) {
        final (a, b) = part[q];
        for (final (dx, dy) in const [(1, 0), (-1, 0), (0, 1), (0, -1)]) {
          final u = a + dx, v = b + dy;
          if (u < 0 || v < 0 || u >= n || v >= n || seen[v][u] || !on[v][u]) continue;
          seen[v][u] = true;
          part.add((u, v));
        }
      }
      // near the iris, not the glint in it
      final cx = part.fold(0, (a, e) => a + e.$1) / part.length, cy = part.fold(0, (a, e) => a + e.$2) / part.length;
      if (part.length < 14 || (cy - n / 2).abs() > n * 0.28 || (cx - n / 2).abs() < n * 0.06 && part.length < 160) continue;
      if (part.length > best.length) {
        second = best;
        best = part;
      } else if (part.length > second.length) {
        second = part;
      }
    }
  }
  if (best.isEmpty) return PicEye(x, y, f * 0.26, f * 0.18, x, y, f * 0.15);
  final all = [...best, if (second.length > best.length * 0.12) ...second];
  final xs = [for (final e in all) e.$1]..sort(), ys = [for (final e in all) e.$2]..sort();
  int at(List<int> l, double q) => l[(l.length * q).floor().clamp(0, l.length - 1)];
  final l = x - r + at(xs, 0.005) * step, h = x - r + (at(xs, 0.995) + 1) * step, t = y - r + at(ys, 0.01) * step, b = y - r + (at(ys, 0.99) + 1) * step;
  final hw = ((h - l) / 2).clamp(f * 0.16, f * 0.36), hh = ((b - t) / 2).clamp(f * 0.09, f * 0.3);
  // the iris: the middle of the dark disc
  var sx = 0.0, sy = 0.0, sn = 0.0;
  for (var yy = t; yy < b; yy += step) {
    for (var xx = l; xx < h; xx += step) {
      if (p.light(xx.round(), yy.round()) < 0.33 && math.pow((xx - (l + h) / 2) / hw, 2) + math.pow((yy - (t + b) / 2) / hh, 2) < 0.8) {
        sx += xx;
        sy += yy;
        sn++;
      }
    }
  }
  final ir = sn < 6 ? hh * 0.75 : math.sqrt(sn * step * step / math.pi).clamp(hh * 0.5, hh * 1.0);
  return PicEye((l + h) / 2, (t + b) / 2, hw, hh, sn < 6 ? x : sx / sn, sn < 6 ? y : sy / sn, ir);
}
