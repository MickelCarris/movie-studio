// Takes a picture apart: the people in front, the place behind them (with what
// they hid filled in), and how far away everything is. Two small networks say
// where the people are and how deep the place is; the rest is done here. Pure
// Dart, so it can work beside the app (in an isolate) and in tests.
import 'dart:math' as math;
import 'dart:typed_data';

/// The grid on which the depth of the place is kept.
const deepNx = 97, deepNy = 55;

/// The small copy of the cut-out, to measure heads and bodies on.
const maskNx = 240, maskNy = 135;

class SplitPicture {
  final int w, h;
  final Uint8List? cut; // RGBA, colours already multiplied; null = nobody is cut out
  final Uint8List back; // RGBA
  final Float32List depth; // deepNx x deepNy: 1 = as near as the people, 0 = furthest
  final Uint8List mask; // maskNx x maskNy
  SplitPicture(this.w, this.h, this.cut, this.back, this.depth, this.mask);
}

double _s(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Reads a map of [w] x [h] numbers between its points; [u], [v] from 0 to 1.
double sampleMap(List<double> m, int w, int h, double u, double v) {
  final x = (u * w - 0.5).clamp(0.0, w - 1.0), y = (v * h - 0.5).clamp(0.0, h - 1.0);
  final x0 = x.floor(), y0 = y.floor(), x1 = math.min(w - 1, x0 + 1), y1 = math.min(h - 1, y0 + 1), fx = x - x0, fy = y - y0;
  final a = m[y0 * w + x0] * (1 - fx) + m[y0 * w + x1] * fx, b = m[y1 * w + x0] * (1 - fx) + m[y1 * w + x1] * fx;
  return a * (1 - fy) + b * fy;
}

Float32List _resize(List<double> m, int w, int h, int nw, int nh) {
  final out = Float32List(nw * nh);
  for (var y = 0; y < nh; y++) {
    for (var x = 0; x < nw; x++) {
      out[y * nw + x] = sampleMap(m, w, h, (x + 0.5) / nw, (y + 0.5) / nh);
    }
  }
  return out;
}

/// The mean of a square of side 2r+1 around every point.
Float32List boxBlur(Float32List a, int w, int h, int r) {
  final t = Float32List(w * h), out = Float32List(w * h);
  for (var y = 0; y < h; y++) {
    var sum = 0.0, n = 0;
    final o = y * w;
    for (var x = 0; x <= math.min(r, w - 1); x++) {
      sum += a[o + x];
      n++;
    }
    for (var x = 0; x < w; x++) {
      t[o + x] = sum / n;
      if (x + r + 1 < w) {
        sum += a[o + x + r + 1];
        n++;
      }
      if (x - r >= 0) {
        sum -= a[o + x - r];
        n--;
      }
    }
  }
  final sums = Float64List(w);
  var n = 0;
  for (var y = 0; y <= math.min(r, h - 1); y++) {
    for (var x = 0; x < w; x++) {
      sums[x] += t[y * w + x];
    }
    n++;
  }
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      out[y * w + x] = sums[x] / n;
    }
    if (y + r + 1 < h) {
      for (var x = 0; x < w; x++) {
        sums[x] += t[(y + r + 1) * w + x];
      }
      n++;
    }
    if (y - r >= 0) {
      for (var x = 0; x < w; x++) {
        sums[x] -= t[(y - r) * w + x];
      }
      n--;
    }
  }
  return out;
}

/// Fills the points of weight 0 from their surroundings, near ones first.
/// [c] holds [k] numbers for each point.
Float32List fillHoles(Float32List c, Float32List weight, int w, int h, int k) {
  if (w <= 2 || h <= 2) {
    final mean = List.filled(k, 0.0);
    var sum = 0.0;
    for (var i = 0; i < w * h; i++) {
      sum += weight[i];
      for (var j = 0; j < k; j++) {
        mean[j] += c[i * k + j] * weight[i];
      }
    }
    return Float32List.fromList([
      for (var i = 0; i < w * h; i++)
        for (var j = 0; j < k; j++) sum == 0 ? 0 : mean[j] / sum
    ]);
  }
  final nw = (w + 1) ~/ 2, nh = (h + 1) ~/ 2, nc = Float32List(nw * nh * k), ww = Float32List(nw * nh);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = y * w + x, o = (y ~/ 2) * nw + x ~/ 2, q = weight[i];
      if (q == 0) continue;
      ww[o] += q;
      for (var j = 0; j < k; j++) {
        nc[o * k + j] += c[i * k + j] * q;
      }
    }
  }
  for (var o = 0; o < nw * nh; o++) {
    if (ww[o] == 0) continue;
    for (var j = 0; j < k; j++) {
      nc[o * k + j] /= ww[o];
    }
    ww[o] = math.min(1, ww[o]);
  }
  final small = fillHoles(nc, ww, nw, nh, k), out = Float32List(w * h * k);
  for (var y = 0; y < h; y++) {
    final v = ((y + 0.5) / 2 - 0.5).clamp(0.0, nh - 1.0), y0 = v.floor(), y1 = math.min(nh - 1, y0 + 1), fy = v - y0;
    for (var x = 0; x < w; x++) {
      final i = y * w + x, q = math.min(1.0, weight[i]);
      final u = ((x + 0.5) / 2 - 0.5).clamp(0.0, nw - 1.0), x0 = u.floor(), x1 = math.min(nw - 1, x0 + 1), fx = u - x0;
      for (var j = 0; j < k; j++) {
        final f = (small[(y0 * nw + x0) * k + j] * (1 - fx) + small[(y0 * nw + x1) * k + j] * fx) * (1 - fy) + (small[(y1 * nw + x0) * k + j] * (1 - fx) + small[(y1 * nw + x1) * k + j] * fx) * fy;
        out[i * k + j] = c[i * k + j] * q + f * (1 - q);
      }
    }
  }
  return out;
}

double _part(List<double> v, double p) {
  if (v.isEmpty) return 0;
  v.sort();
  return v[((v.length - 1) * p).round()];
}

/// [rgba] is the picture; [who] says for [ww] x [wh] points how surely a person
/// is there, [far] for [dw] x [dh] points how near things are (bigger = nearer).
/// [faces] are points that must lie on a cut-out person; if they do not, or if
/// nobody is found, the picture stays in one piece and only its depth is used.
SplitPicture splitPicture(Uint8List rgba, int w, int h, Float32List? who, int ww, int wh, Float32List far, int dw, int dh, {List<(double, double)> faces = const []}) {
  // ---- depth, without single wild points
  final f0 = _resize(far, dw, dh, maskNx, maskNy), sorted = [for (var i = 0; i < f0.length; i += 3) f0[i].toDouble()];
  final lo = _part(sorted, 0.01), hi = math.max(lo + 1e-6, _part(sorted, 0.99));
  var near = hi; // where the people stand

  double rel(double d) => (d - lo) / (near - lo);
  // where the one network hesitates (a plait before a dark tree, an arm on
  // bark), the other one tells whether it is as near as the person
  // the skin of the faces: an arm has the same colour
  final skin = <(double, double)>[];
  for (final (fx, fy) in faces) {
    var cr = 0.0, cg = 0.0, n = 0.0;
    final x0 = fx.round().clamp(8, w - 9), y0 = fy.round().clamp(8, h - 9);
    for (var y = y0 - 8; y <= y0 + 8; y += 2) {
      for (var x = x0 - 8; x <= x0 + 8; x += 2) {
        final i = (y * w + x) * 4;
        cr += rgba[i];
        cg += rgba[i + 1];
        n += rgba[i] + rgba[i + 1] + rgba[i + 2];
      }
    }
    if (n > 0) skin.add((cr / n, cg / n));
  }
  double isSkin(double u, double v) {
    final i = ((v * h).floor().clamp(0, h - 1) * w + (u * w).floor().clamp(0, w - 1)) * 4, sum = rgba[i] + rgba[i + 1] + rgba[i + 2];
    if (sum < 90) return 0;
    var best = 0.0;
    for (final (a, b) in skin) {
      final d = math.sqrt(math.pow(rgba[i] / sum - a, 2) + math.pow(rgba[i + 1] / sum - b, 2));
      best = math.max(best, 1 - _s(0.035, 0.075, d));
    }
    return best;
  }

  double surer(double q, double r, double u, double v) {
    if (q > 0.015 && skin.isNotEmpty) q = math.max(q, 0.95 * _s(0.015, 0.045, q) * isSkin(u, v) * _s(0.5, 0.6, r));
    if (q > 0.12) {
      q = math.max(q, 0.95 * _s(0.60, 0.70, r));
    } else if (q > 0.05) {
      q = math.max(q, 0.9 * _s(0.80, 0.90, r));
    }
    return q * _s(0.35, 0.6, r);
  }

  Float32List? a; // the cut-out, small
  var closed = Float32List(0); // the same with narrow gaps closed (a plait that vanished for a moment)
  if (who != null) {
    var m = _resize(who, ww, wh, maskNx, maskNy);
    final on = [for (var i = 0; i < m.length; i++) if (m[i] > 0.8) f0[i].toDouble()];
    if (on.length > m.length * 0.006) {
      near = math.max(lo + (hi - lo) * 0.15, _part(on, 0.5));
      for (var i = 0; i < m.length; i++) {
        if (m[i] > 0.015 && m[i] < 0.97) m[i] = surer(m[i], rel(f0[i]), (i % maskNx + 0.5) / maskNx, (i ~/ maskNx + 0.5) / maskNy);
      }
      Float32List most(Float32List q, double k) {
        // the largest (k = 1) or smallest (k = -1) value within 3 points
        var out = q;
        for (final (dx, dy) in [(1, 0), (0, 1)]) {
          final from = out, to = Float32List(from.length);
          for (var y = 0; y < maskNy; y++) {
            for (var x = 0; x < maskNx; x++) {
              var v = -9.0;
              for (var j = -3; j <= 3; j++) {
                v = math.max(v, k * from[(y + j * dy).clamp(0, maskNy - 1) * maskNx + (x + j * dx).clamp(0, maskNx - 1)]);
              }
              to[y * maskNx + x] = k * v;
            }
          }
          out = to;
        }
        return out;
      }

      closed = most(most(m, 1), -1);
      for (var i = 0; i < m.length; i++) {
        // only where it is as near as the people: the place seen under an arm stays open
        closed[i] *= _s(0.72, 0.84, rel(f0[i]));
        m[i] = math.max(m[i], closed[i]);
      }
      // the largest pieces are people, crumbs are not
      final seen = Int32List(m.length)..fillRange(0, m.length, -1), sizes = <int>[];
      for (var i = 0; i < m.length; i++) {
        if (m[i] < 0.3 || seen[i] >= 0) continue;
        final id = sizes.length, todo = <int>[i];
        seen[i] = id;
        var n = 0;
        while (todo.isNotEmpty) {
          final p = todo.removeLast(), x = p % maskNx, y = p ~/ maskNx;
          n++;
          for (final (qx, qy) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]) {
            if (qx < 0 || qy < 0 || qx >= maskNx || qy >= maskNy) continue;
            final q = qy * maskNx + qx;
            if (seen[q] < 0 && m[q] >= 0.3) {
              seen[q] = id;
              todo.add(q);
            }
          }
        }
        sizes.add(n);
      }
      final big = sizes.isEmpty ? 0 : sizes.reduce(math.max);
      a = Float32List(m.length);
      for (var i = 0; i < m.length; i++) {
        a[i] = seen[i] >= 0 && sizes[seen[i]] > big * 0.12 ? m[i] : math.min(m[i], 0.29);
      }
      final cleaned = a;
      if (faces.any((p) => sampleMap(cleaned, maskNx, maskNy, p.$1 / w, p.$2 / h) < 0.5)) a = null;
    }
  }

  // ---- the people, as large as the picture
  Uint8List? cut;
  final keep = Float32List(w * h); // 1 = place, 0 = person
  Float32List? al;
  if (a != null && who != null) {
    final keepPiece = boxBlur(Float32List.fromList([for (final v in a) v >= 0.3 ? 1 : 0]), maskNx, maskNy, 2);
    final raw = Float32List(w * h), grey = Float32List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = y * w + x, u = (x + 0.5) / w, v = (y + 0.5) / h;
        grey[i] = (rgba[i * 4] * 0.3 + rgba[i * 4 + 1] * 0.59 + rgba[i * 4 + 2] * 0.11) / 255;
        var q = sampleMap(who, ww, wh, u, v);
        if (q > 0.015 && q < 0.97) {
          q = surer(q, rel(sampleMap(far, dw, dh, u, v)), u, v);
        }
        q = math.max(q, sampleMap(closed, maskNx, maskNy, u, v) * 0.96);
        raw[i] = q * math.min(1, sampleMap(keepPiece, maskNx, maskNy, u, v) * 3);
      }
    }
    // the edge follows the picture (hair, cloth)
    final r = math.max(3, (w / 400).round()), mg = boxBlur(grey, w, h, r), mp = boxBlur(raw, w, h, r);
    final gg = Float32List(w * h), gp = Float32List(w * h);
    for (var i = 0; i < gg.length; i++) {
      gg[i] = grey[i] * grey[i];
      gp[i] = grey[i] * raw[i];
    }
    final cgg = boxBlur(gg, w, h, r), cgp = boxBlur(gp, w, h, r);
    for (var i = 0; i < gg.length; i++) {
      final k = (cgp[i] - mg[i] * mp[i]) / (cgg[i] - mg[i] * mg[i] + 2e-4);
      gg[i] = k;
      gp[i] = mp[i] - k * mg[i];
    }
    final ka = boxBlur(gg, w, h, r), kb = boxBlur(gp, w, h, r);
    al = Float32List(w * h);
    for (var i = 0; i < al.length; i++) {
      al[i] = _s(0.30, 0.74, ka[i] * grey[i] + kb[i]);
    }
    // soft edges get the colour of the person, not of the place behind
    final qw = (w + 3) ~/ 4, qh = (h + 3) ~/ 4, sum = Float32List(qw * qh * 3), sw = Float32List(qw * qh);
    for (var y = 2; y < h - 2; y++) {
      for (var x = 2; x < w - 2; x++) {
        final i = y * w + x;
        if (al[i] < 0.98 || al[i - 2] < 0.98 || al[i + 2] < 0.98 || al[i - 2 * w] < 0.98 || al[i + 2 * w] < 0.98) continue;
        final o = (y ~/ 4) * qw + x ~/ 4;
        sw[o] += 1;
        for (var j = 0; j < 3; j++) {
          sum[o * 3 + j] += rgba[i * 4 + j];
        }
      }
    }
    for (var o = 0; o < sw.length; o++) {
      if (sw[o] == 0) continue;
      for (var j = 0; j < 3; j++) {
        sum[o * 3 + j] /= sw[o];
      }
      sw[o] = 1;
    }
    final own = fillHoles(sum, sw, qw, qh, 3);
    cut = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = y * w + x, q = al[i];
        if (q <= 0.004) continue;
        final o = (y ~/ 4) * qw + x ~/ 4, mix = q > 0.98 ? 1.0 : 0.25 + 0.6 * q * q;
        for (var j = 0; j < 3; j++) {
          cut[i * 4 + j] = ((rgba[i * 4 + j] * mix + own[o * 3 + j] * (1 - mix)) * q).round().clamp(0, 255);
        }
        cut[i * 4 + 3] = (q * 255).round();
      }
    }
  }

  // ---- the place behind them
  var back = rgba;
  final mask = Uint8List(maskNx * maskNy);
  if (al != null) {
    final wide = boxBlur(al, w, h, math.max(4, w ~/ 110));
    for (var i = 0; i < keep.length; i++) {
      keep[i] = 1 - _s(0.004, 0.05, wide[i]);
    }
    // feet stand still: the ground (or the branch) around them stays as it is
    var top = h, low = 0;
    for (var i = 0; i < al.length; i += 3) {
      if (al[i] < 0.6) continue;
      top = math.min(top, i ~/ w);
      low = math.max(low, i ~/ w);
    }
    if (low < h * 0.985 || faces.isEmpty) {
      final from = low - (low - top) * 0.16;
      final tight = boxBlur(al, w, h, math.max(1, w ~/ 900));
      for (var y = math.max(0, from.floor()); y < h; y++) {
        final g = _s(from, from + (low - top) * 0.07, y.toDouble());
        for (var x = 0; x < w; x++) {
          final i = y * w + x;
          keep[i] += (1 - _s(0.02, 0.3, tight[i]) - keep[i]) * g;
        }
      }
    }
    const k = 3;
    final sw = (w + k - 1) ~/ k, sh = (h + k - 1) ~/ k, c = Float32List(sw * sh * 3), q = Float32List(sw * sh);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = y * w + x, o = (y ~/ k) * sw + x ~/ k;
        if (keep[i] < 0.9) continue;
        q[o] += 1;
        for (var j = 0; j < 3; j++) {
          c[o * 3 + j] += rgba[i * 4 + j];
        }
      }
    }
    for (var o = 0; o < q.length; o++) {
      if (q[o] == 0) continue;
      for (var j = 0; j < 3; j++) {
        c[o * 3 + j] /= q[o];
      }
      q[o] = 1;
    }
    final full = fillHoles(c, q, sw, sh, 3);
    back = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      final v = ((y + 0.5) / k - 0.5).clamp(0.0, sh - 1.0), y0 = v.floor(), y1 = math.min(sh - 1, y0 + 1), fy = v - y0;
      for (var x = 0; x < w; x++) {
        final i = y * w + x, m = keep[i];
        back[i * 4 + 3] = 255;
        if (m >= 1) {
          back[i * 4] = rgba[i * 4];
          back[i * 4 + 1] = rgba[i * 4 + 1];
          back[i * 4 + 2] = rgba[i * 4 + 2];
          continue;
        }
        final u = ((x + 0.5) / k - 0.5).clamp(0.0, sw - 1.0), x0 = u.floor(), x1 = math.min(sw - 1, x0 + 1), fx = u - x0;
        for (var j = 0; j < 3; j++) {
          final f = (full[(y0 * sw + x0) * 3 + j] * (1 - fx) + full[(y0 * sw + x1) * 3 + j] * fx) * (1 - fy) + (full[(y1 * sw + x0) * 3 + j] * (1 - fx) + full[(y1 * sw + x1) * 3 + j] * fx) * fy;
          back[i * 4 + j] = (rgba[i * 4 + j] * m + f * (1 - m)).round().clamp(0, 255);
        }
      }
    }
    for (var y = 0; y < maskNy; y++) {
      for (var x = 0; x < maskNx; x++) {
        mask[y * maskNx + x] = (al[((y + 0.5) / maskNy * h).floor() * w + ((x + 0.5) / maskNx * w).floor()] * 255).round();
      }
    }
  }

  // ---- how deep the place is, also where a person stood before it
  final dc = Float32List(maskNx * maskNy), dq = Float32List(maskNx * maskNy);
  for (var y = 0; y < maskNy; y++) {
    for (var x = 0; x < maskNx; x++) {
      final i = y * maskNx + x;
      dc[i] = rel(f0[i]).clamp(0.0, 1.08);
      dq[i] = al == null || keep[((y + 0.5) / maskNy * h).floor() * w + ((x + 0.5) / maskNx * w).floor()] > 0.97 ? 1 : 0;
    }
  }
  final smooth = boxBlur(boxBlur(fillHoles(dc, dq, maskNx, maskNy, 1), maskNx, maskNy, 2), maskNx, maskNy, 2);
  final depth = Float32List(deepNx * deepNy);
  for (var j = 0; j < deepNy; j++) {
    for (var i = 0; i < deepNx; i++) {
      depth[j * deepNx + i] = sampleMap(smooth, maskNx, maskNy, i / (deepNx - 1), j / (deepNy - 1));
    }
  }
  return SplitPicture(w, h, cut, back, depth, mask);
}
