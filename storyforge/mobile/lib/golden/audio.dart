// Golden Seed sound: WAV files, filters, the Episode 1 sound effects and eerie
// score (ported from sfx.py / score.py), the Tree's voice effect, and the
// mixer (voices on top, effects and music ducked under them).
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'sos24.dart';

const int sr = 24000;
const double _tau = 2 * math.pi;

// ------------------------------------------------------------------ WAV
class Wav {
  final Float64List data; // mono, -1..1
  final int rate;
  Wav(this.data, this.rate);
  double get seconds => data.length / rate;
}

Wav readWav(Uint8List b) {
  final bd = ByteData.sublistView(b);
  String tag(int o) => String.fromCharCodes(b.sublist(o, o + 4));
  if (b.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
    throw const FormatException('Not a WAV file');
  }
  var o = 12;
  int fmt = 1, ch = 1, rate = 24000, bits = 16;
  Uint8List? pcm;
  while (o + 8 <= b.length) {
    final id = tag(o);
    var len = bd.getUint32(o + 4, Endian.little);
    final start = o + 8;
    if (start + len > b.length) len = b.length - start;
    if (id == 'fmt ') {
      fmt = bd.getUint16(start, Endian.little);
      ch = bd.getUint16(start + 2, Endian.little);
      rate = bd.getUint32(start + 4, Endian.little);
      bits = bd.getUint16(start + 14, Endian.little);
      if (fmt == 0xFFFE && len >= 26) fmt = bd.getUint16(start + 24, Endian.little);
    } else if (id == 'data') {
      pcm = b.sublist(start, start + len);
    }
    o = start + len + (len & 1);
  }
  if (pcm == null) throw const FormatException('WAV has no audio data');
  final pd = ByteData.sublistView(pcm);
  final bps = bits ~/ 8;
  final frames = pcm.length ~/ (bps * ch);
  final out = Float64List(frames);
  for (var i = 0; i < frames; i++) {
    var s = 0.0;
    for (var c = 0; c < ch; c++) {
      final p = (i * ch + c) * bps;
      double v;
      if (fmt == 3) {
        v = bits == 64 ? pd.getFloat64(p, Endian.little) : pd.getFloat32(p, Endian.little);
      } else if (bits == 16) {
        v = pd.getInt16(p, Endian.little) / 32768.0;
      } else if (bits == 24) {
        var x = pcm[p] | (pcm[p + 1] << 8) | (pcm[p + 2] << 16);
        if (x & 0x800000 != 0) x -= 0x1000000;
        v = x / 8388608.0;
      } else if (bits == 32) {
        v = pd.getInt32(p, Endian.little) / 2147483648.0;
      } else if (bits == 8) {
        v = (pcm[p] - 128) / 128.0;
      } else {
        throw FormatException('Unsupported WAV ($bits bit)');
      }
      s += v;
    }
    out[i] = s / ch;
  }
  return Wav(out, rate);
}

Uint8List wavBytes(List<double> x, int rate) {
  final n = x.length;
  final b = ByteData(44 + n * 2);
  void s(int o, String t) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(o + i, t.codeUnitAt(i));
    }
  }

  s(0, 'RIFF');
  b.setUint32(4, 36 + n * 2, Endian.little);
  s(8, 'WAVE');
  s(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  s(36, 'data');
  b.setUint32(40, n * 2, Endian.little);
  for (var i = 0; i < n; i++) {
    final v = (x[i].clamp(-1.0, 1.0) * 32767).round();
    b.setInt16(44 + i * 2, v, Endian.little);
  }
  return b.buffer.asUint8List();
}

Future<Wav> loadWav(String path) async => readWav(await File(path).readAsBytes());

/// Cubic (Catmull-Rom) resampling: output length = len * up / down.
Float64List resample(Float64List a, int up, int down) {
  final n = (a.length * up / down).ceil();
  final out = Float64List(n);
  final step = down / up;
  double at(int i) => a[i.clamp(0, a.length - 1)];
  for (var j = 0; j < n; j++) {
    final x = j * step;
    final i = x.floor();
    final f = x - i;
    final p0 = at(i - 1), p1 = at(i), p2 = at(i + 1), p3 = at(i + 2);
    out[j] = p1 +
        0.5 * f * (p2 - p0 + f * (2 * p0 - 5 * p1 + 4 * p2 - p3 + f * (3 * (p1 - p2) + p3 - p0)));
  }
  return out;
}

Float64List toRate(Wav w) {
  if (w.rate == sr) return w.data;
  final g = _gcd(w.rate, sr);
  return resample(w.data, sr ~/ g, w.rate ~/ g);
}

int _gcd(int a, int b) => b == 0 ? a : _gcd(b, a % b);

// ------------------------------------------------------------------ DSP
class Rng {
  final math.Random _r;
  double? _spare;
  Rng(int seed) : _r = math.Random(seed);
  double random() => _r.nextDouble();
  double uniform(double a, double b) => a + (b - a) * _r.nextDouble();
  T choice<T>(List<T> l) => l[_r.nextInt(l.length)];
  double normal() {
    final s = _spare;
    if (s != null) {
      _spare = null;
      return s;
    }
    double u, v, q;
    do {
      u = _r.nextDouble() * 2 - 1;
      v = _r.nextDouble() * 2 - 1;
      q = u * u + v * v;
    } while (q >= 1 || q == 0);
    final m = math.sqrt(-2 * math.log(q) / q);
    _spare = v * m;
    return u * m;
  }

  Float64List noise(int n) {
    final x = Float64List(n);
    for (var i = 0; i < n; i++) {
      x[i] = normal();
    }
    return x;
  }
}

Float64List sosfilt(List<List<double>> sos, Float64List x) {
  final y = Float64List.fromList(x);
  for (final s in sos) {
    final b0 = s[0], b1 = s[1], b2 = s[2], a1 = s[4] / s[3], a2 = s[5] / s[3];
    var z1 = 0.0, z2 = 0.0;
    for (var i = 0; i < y.length; i++) {
      final xi = y[i];
      final yi = b0 * xi + z1;
      z1 = b1 * xi - a1 * yi + z2;
      z2 = b2 * xi - a2 * yi;
      y[i] = yi;
    }
  }
  return y;
}

/// 2nd-order Butterworth sections for filters not in the table (bilinear, prewarped:
/// identical to scipy's order-2 low/high pass).
List<List<double>> _rbj(String type, double f) {
  final w = _tau * f / sr;
  final cs = math.cos(w), al = math.sin(w) / (2 * math.sqrt1_2);
  if (type == 'lp') {
    return [
      [(1 - cs) / 2, 1 - cs, (1 - cs) / 2, 1 + al, -2 * cs, 1 - al]
    ];
  }
  return [
    [(1 + cs) / 2, -(1 + cs), (1 + cs) / 2, 1 + al, -2 * cs, 1 - al]
  ];
}

Float64List lp(Float64List x, num f, [int o = 2]) {
  final key = 'lp$f${o == 2 ? '' : 'o$o'}';
  final s = sos24[key];
  if (s != null) return sosfilt(s, x);
  var y = x;
  for (var i = 0; i < o ~/ 2; i++) {
    y = sosfilt(_rbj('lp', f.toDouble()), y);
  }
  return y;
}

Float64List hp(Float64List x, num f, [int o = 2]) {
  final s = sos24['hp$f'];
  if (s != null) return sosfilt(s, x);
  return sosfilt(_rbj('hp', f.toDouble()), x);
}

Float64List bp(Float64List x, num lo, num hi) {
  final s = sos24['bp${lo}_$hi'];
  if (s != null) return sosfilt(s, x);
  return sosfilt(_rbj('lp', hi.toDouble()), sosfilt(_rbj('hp', lo.toDouble()), x));
}

double _maxAbs(List<double> x) {
  var m = 0.0;
  for (final v in x) {
    final a = v.abs();
    if (a > m) m = a;
  }
  return m;
}

Float64List norm(Float64List x, [double p = 0.9]) {
  final k = p / (_maxAbs(x) + 1e-9);
  for (var i = 0; i < x.length; i++) {
    x[i] *= k;
  }
  return x;
}

int _n(double d) => math.max(0, (d * sr).floor());

/// Adds b (times g) into x at sample offset o, clipped to x.
void addAt(Float64List x, Float64List b, int o, [double g = 1]) {
  if (o >= x.length) return;
  var i0 = 0;
  if (o < 0) {
    i0 = -o;
    o = 0;
  }
  final m = math.min(b.length - i0, x.length - o);
  for (var i = 0; i < m; i++) {
    x[o + i] += b[i0 + i] * g;
  }
}

Float64List _envAD(int n, double a, double d) {
  final e = Float64List(n);
  final na = math.max(1, (a * sr).floor());
  final dd = math.max(d, 1e-3);
  for (var i = 0; i < n; i++) {
    final rise = i < na ? (na == 1 ? 0.0 : i / (na - 1)) : 1.0;
    e[i] = rise * math.exp(-i / sr / dd);
  }
  return e;
}

/// Centered moving average of |x| over [w] samples (numpy convolve 'same').
Float64List movingAvgAbs(List<double> x, int w) {
  final n = x.length;
  final pre = Float64List(n + 1);
  for (var i = 0; i < n; i++) {
    pre[i + 1] = pre[i] + x[i].abs();
  }
  final out = Float64List(n);
  final lo = (w - 1) ~/ 2, hi = w - lo;
  for (var i = 0; i < n; i++) {
    final a = math.max(0, i - lo), b = math.min(n, i + hi);
    out[i] = (pre[b] - pre[a]) / w;
  }
  return out;
}

// ---------------------------------------------------------------- FFT
void _fft(Float64List re, Float64List im, bool inv) {
  final n = re.length;
  for (var i = 1, j = 0; i < n; i++) {
    var bit = n >> 1;
    for (; j & bit != 0; bit >>= 1) {
      j ^= bit;
    }
    j ^= bit;
    if (i < j) {
      var t = re[i];
      re[i] = re[j];
      re[j] = t;
      t = im[i];
      im[i] = im[j];
      im[j] = t;
    }
  }
  for (var len = 2; len <= n; len <<= 1) {
    final ang = _tau / len * (inv ? 1 : -1);
    final wr = math.cos(ang), wi = math.sin(ang);
    for (var i = 0; i < n; i += len) {
      var cr = 1.0, ci = 0.0;
      for (var k = 0; k < len ~/ 2; k++) {
        final ar = re[i + k], ai = im[i + k];
        final br = re[i + k + len ~/ 2] * cr - im[i + k + len ~/ 2] * ci;
        final bi = re[i + k + len ~/ 2] * ci + im[i + k + len ~/ 2] * cr;
        re[i + k] = ar + br;
        im[i + k] = ai + bi;
        re[i + k + len ~/ 2] = ar - br;
        im[i + k + len ~/ 2] = ai - bi;
        final nr = cr * wr - ci * wi;
        ci = cr * wi + ci * wr;
        cr = nr;
      }
    }
  }
  if (inv) {
    for (var i = 0; i < n; i++) {
      re[i] /= n;
      im[i] /= n;
    }
  }
}

Float64List fftconvolve(Float64List a, Float64List b) {
  final outLen = a.length + b.length - 1;
  var n = 1;
  while (n < outLen) {
    n <<= 1;
  }
  final ar = Float64List(n)..setRange(0, a.length, a);
  final ai = Float64List(n);
  final br = Float64List(n)..setRange(0, b.length, b);
  final bi = Float64List(n);
  _fft(ar, ai, false);
  _fft(br, bi, false);
  for (var i = 0; i < n; i++) {
    final r = ar[i] * br[i] - ai[i] * bi[i];
    ai[i] = ar[i] * bi[i] + ai[i] * br[i];
    ar[i] = r;
  }
  _fft(ar, ai, true);
  return Float64List.sublistView(ar, 0, outLen);
}

// ---------------------------------------------------------------- effects
/// The sound-effect library (same recipes as Episode 1).
class Sfx {
  final Rng R;
  Sfx([int seed = 1]) : R = Rng(seed);

  Float64List bell(double f, [double d = 1.5]) {
    const parts = [(1.0, 1.0), (2.76, 0.5), (5.4, 0.25), (8.9, 0.12)];
    final n = _n(d);
    final x = Float64List(n);
    for (final (m, a) in parts) {
      if (f * m >= sr * 0.48) continue; // keep it clean (no aliasing)
      for (var i = 0; i < n; i++) {
        final t = i / sr;
        x[i] += a * math.sin(_tau * f * m * t) * math.exp(-t * (2.5 + m));
      }
    }
    return norm(x);
  }

  Float64List jingle([double d = 0.35]) {
    final x = Float64List(_n(d));
    for (var k = 0; k < 4; k++) {
      final b = bell(R.uniform(3500, 5200), 0.25);
      final o = _n(R.uniform(0, 0.08));
      addAt(x, b, o, R.uniform(0.4, 1));
    }
    return norm(x, 0.5);
  }

  Float64List step([double soft = 1.0]) {
    final n = _n(0.12);
    final x = lp(R.noise(n), 900);
    final e = _envAD(n, 0.002, 0.03);
    for (var i = 0; i < n; i++) {
      x[i] *= e[i];
    }
    return norm(x, 0.6 * soft);
  }

  Float64List scrape([double d = 1.2]) {
    final n = _n(d);
    final y = bp(R.noise(n), 500, 2500);
    var cum = 0.0;
    for (var i = 0; i < n; i++) {
      final f = n > 1 ? 600 + 800 * i / (n - 1) : 600;
      cum += f;
      final e = math.min(1.0, math.min(i / (0.1 * sr), (n - i) / (0.15 * sr)));
      y[i] *= (0.6 + 0.4 * math.sin(_tau * cum / sr * 0.01)) * e * (0.7 + 0.3 * R.random());
    }
    return norm(y, 0.55);
  }

  Float64List flap([double d = 0.9, int beats = 4]) {
    final n = _n(d);
    final x = Float64List(n);
    for (var k = 0; k < beats; k++) {
      final m = _n(0.12), o = _n(k * d / beats);
      final b = lp(R.noise(m), 700);
      for (var i = 0; i < m; i++) {
        final s = math.sin(m > 1 ? math.pi * i / (m - 1) : 0);
        b[i] *= s * s;
      }
      addAt(x, b, o);
    }
    return norm(x, 0.7);
  }

  Float64List hum([double d = 3, double f = 55]) {
    final n = _n(d);
    final x = Float64List(n);
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      var v = math.sin(_tau * f * t) + 0.5 * math.sin(_tau * f * 2.01 * t) + 0.25 * math.sin(_tau * f * 3 * t);
      v *= 0.7 + 0.3 * math.sin(_tau * 0.8 * t);
      x[i] = v * math.min(1.0, math.min(t / 0.6, (d - t) / 0.6));
    }
    return norm(x, 0.5);
  }

  Float64List shimmer([double d = 2.5]) {
    final n = _n(d);
    final x = Float64List(n);
    for (final f in const [2093.0, 2637.0, 3136.0, 3951.0]) {
      final ph = R.uniform(0, 6), lf = R.uniform(2, 6);
      for (var i = 0; i < n; i++) {
        final t = i / sr;
        x[i] += math.sin(_tau * f * t + ph) * (0.5 + 0.5 * math.sin(_tau * lf * t));
      }
    }
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      x[i] *= math.min(1.0, math.min(t / 0.4, (d - t) / 0.5));
    }
    return norm(x, 0.3);
  }

  Float64List drip() {
    final n = _n(0.25);
    final x = Float64List(n);
    var cum = 0.0;
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      cum += 900 + 1400 * math.exp(-t * 25);
      x[i] = math.sin(_tau * cum / sr) * math.exp(-t * 18);
    }
    return norm(x, 0.5);
  }

  Float64List rippleWash([double d = 3]) {
    final n = _n(d);
    final x = bp(R.noise(n), 200, 1200);
    for (var i = 0; i < n; i++) {
      final e = math.min(1.0, math.min(i / sr / 0.5, (n - i) / sr / 0.5));
      x[i] *= (0.5 + 0.5 * math.sin(n > 1 ? 8.0 * i / (n - 1) : 0)) * e;
    }
    return norm(x, 0.15);
  }

  Float64List crickets(double d) {
    final n = _n(d);
    final x = Float64List(n);
    for (final (f, rate, ph) in const [(4300.0, 7.3, 0.0), (4700.0, 6.1, 1.0), (3900.0, 8.2, 2.0)]) {
      final g = Float64List(n);
      for (var i = 0; i < n; i++) {
        final t = i / sr;
        g[i] = (math.sin(_tau * rate * t + ph) > 0.6 && math.sin(_tau * 0.4 * t + ph) > -0.3) ? 1 : 0;
      }
      final gl = lp(g, 60);
      for (var i = 0; i < n; i++) {
        x[i] += math.sin(_tau * f * i / sr) * gl[i];
      }
    }
    return norm(x, 0.12);
  }

  Float64List birds(double d) {
    final n = _n(d);
    final x = Float64List(n);
    for (var k = 0; k < (d * 1.2).floor(); k++) {
      final m = _n(R.uniform(0.08, 0.2));
      final f0 = R.uniform(2500, 4200), dev = R.uniform(-900, 900), rate = R.uniform(8, 20);
      final b = Float64List(m);
      var cum = 0.0;
      for (var i = 0; i < m; i++) {
        final tt = i / sr;
        cum += f0 + dev * math.sin(_tau * rate * tt);
        b[i] = math.sin(_tau * cum / sr) * math.sin(m > 1 ? math.pi * i / (m - 1) : 0);
      }
      final o = _n(R.uniform(0, math.max(0, d - 0.3)));
      addAt(x, b, o, R.uniform(0.3, 1));
    }
    return norm(x, 0.12);
  }

  Float64List wind(double d, [double amt = 0.12]) {
    final n = _n(d);
    final x = lp(R.noise(n), 500);
    for (var i = 0; i < n; i++) {
      x[i] *= 0.6 + 0.4 * math.sin(n > 1 ? d * 0.7 * i / (n - 1) : 0);
    }
    return norm(x, amt);
  }

  /// Steady rain: a bright hiss, a soft low roar and single heavy drops.
  Float64List rain(double d) {
    final n = _n(d);
    final x = hp(R.noise(n), 1400), low = lp(R.noise(n), 420);
    for (var i = 0; i < n; i++) {
      x[i] = x[i] * 0.42 + low[i] * 0.9;
    }
    for (var k = 0; k < (d * 22).floor(); k++) {
      final m = _n(0.006);
      addAt(x, hp(R.noise(m), 900), _n(R.uniform(0, math.max(0, d - 0.02))), R.uniform(0.5, 1.6));
    }
    return norm(x, 0.2);
  }

  /// Voices without words: breath shaped into syllables, now near, now far.
  Float64List whispers(double d) {
    final n = _n(d);
    final a = bp(R.noise(n), 1700, 3600), b = bp(R.noise(n), 2600, 5200);
    final env = Float64List(n), env2 = Float64List(n);
    void say(Float64List e) {
      var at = R.uniform(0, 0.15);
      while (at < d) {
        final l = R.uniform(0.06, 0.2), g = R.uniform(0.35, 1), s = _n(at), m = _n(l);
        for (var i = 0; i < m && s + i < n; i++) {
          e[s + i] += g * math.sin(math.pi * i / m);
        }
        at += l + (R.uniform(0, 1) < 0.22 ? R.uniform(0.2, 0.45) : R.uniform(0.01, 0.06));
      }
    }

    say(env);
    say(env2);
    for (var i = 0; i < n; i++) {
      a[i] = a[i] * env[i] + b[i] * env2[i] * 0.6;
    }
    return fade(norm(a, 0.28), 0.1, 0.4);
  }

  /// The fright: high strings that cut in at once, over a deep blow.
  /// Knuckles on old wood, in a quiet night.
  Float64List knock() {
    final n = _n(0.7), x = Float64List(n), nz = R.noise(n);
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      var v = nz[i] * 0.5 * math.exp(-t * 260);
      for (final (f, a, d) in const [(172.0, 1.0, 22.0), (318.0, 0.7, 30.0), (545.0, 0.45, 45.0), (890.0, 0.3, 70.0), (1480.0, 0.18, 110.0)]) {
        v += a * math.sin(_tau * f * t) * math.exp(-t * d);
      }
      x[i] = v;
    }
    final out = Float64List.fromList(x);
    for (final (o, a) in const [(0.031, 0.25), (0.057, 0.18), (0.093, 0.12), (0.14, 0.07)]) {
      addAt(out, x, _n(o), a);
    }
    return norm(out, 0.9);
  }

  Float64List sting() {
    final x = hit(), n = _n(1.7);
    for (var i = 0; i < n && i < x.length; i++) {
      final t = i / sr, e = math.min(1.0, t / 0.012) * math.exp(-t * 2.1), v = 1 + 0.004 * math.sin(_tau * 7 * t);
      var s = 0.0;
      for (final f in const [1244.5, 1318.5, 1396.9, 1864.7]) {
        s += _saw(f * v, t, 0);
      }
      x[i] = x[i] * 0.8 + s * 0.1 * e;
    }
    return norm(x, 0.85);
  }

  Float64List crackle(double d) {
    final n = _n(d);
    final x = lp(R.noise(n), 300);
    for (var i = 0; i < n; i++) {
      x[i] *= 0.3;
    }
    for (var k = 0; k < (d * 12).floor(); k++) {
      final o = _n(R.uniform(0, math.max(0, d - 0.02)));
      final m = _n(0.004);
      addAt(x, hp(R.noise(m), 2000), o, R.uniform(0.5, 2));
    }
    return norm(x, 0.22);
  }

  Float64List bubbles(double d) {
    final x = Float64List(_n(d));
    for (var k = 0; k < (d * 9).floor(); k++) {
      final m = _n(0.05);
      final f0 = R.uniform(300, 700);
      final b = Float64List(m);
      var cum = 0.0;
      for (var i = 0; i < m; i++) {
        final tt = i / sr;
        cum += f0 * (1 + tt * 20);
        b[i] = math.sin(_tau * cum / sr) * math.exp(-tt * 60);
      }
      addAt(x, b, _n(R.uniform(0, math.max(0, d - 0.06))));
    }
    return norm(x, 0.35);
  }

  Float64List click() {
    final n = _n(0.08);
    final h = hp(R.noise(n), 1500);
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      h[i] = h[i] * math.exp(-t * 90) + 0.6 * math.sin(_tau * 180 * t) * math.exp(-t * 60);
    }
    return norm(h, 0.6);
  }

  /// One crisp bite of a chip: a burst of tiny dry cracks.
  Float64List crunch() {
    final n = _n(0.2);
    final x = Float64List(n);
    for (var k = 0; k < 16; k++) {
      final m = _n(R.uniform(0.004, 0.012));
      final o = _n(0.13 * math.pow(R.random(), 1.6).toDouble());
      final g = bp(R.noise(m), 1800, 7000);
      final amp = R.uniform(0.4, 1.0) * (1 - o / n);
      for (var i = 0; i < m && o + i < n; i++) {
        x[o + i] += g[i] * amp * math.exp(-i / (0.003 * sr));
      }
    }
    final body = lp(R.noise(_n(0.05)), 900);
    for (var i = 0; i < body.length; i++) {
      x[i] += body[i] * 0.5 * math.exp(-i / (0.015 * sr));
    }
    return norm(x, 0.6);
  }

  Float64List thud() {
    final n = _n(0.25);
    final l = lp(R.noise(n), 400);
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      l[i] = math.sin(_tau * (90 - 40 * t) * t) * math.exp(-t * 20) + 0.3 * l[i] * math.exp(-t * 30);
    }
    return norm(l, 0.6);
  }

  Float64List creak([double d = 0.9]) {
    final n = _n(d);
    final car = Float64List(n), grain = Float64List(n);
    var c1 = 0.0, c2 = 0.0;
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      final f = 160 + 60 * math.sin(_tau * 1.3 * t);
      c1 += f;
      c2 += f * 0.25;
      car[i] = math.sin(_tau * c1 / sr);
      grain[i] = math.sin(_tau * c2 / sr) > 0.7 ? 1 : 0;
    }
    final gl = lp(grain, 800);
    for (var i = 0; i < n; i++) {
      car[i] *= gl[i];
    }
    final x = bp(car, 150, 3000);
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      x[i] *= math.min(1.0, math.min(t / 0.05, (d - t) / 0.1));
    }
    return norm(x, 0.45);
  }

  Float64List chimes(double d) {
    final x = Float64List(_n(d));
    const notes = [1046.0, 1175.0, 1318.0, 1568.0, 1760.0, 2093.0];
    for (var k = 0; k < (d * 3).floor(); k++) {
      final b = bell(R.choice(notes), 1.6);
      final o = _n(R.uniform(0, math.max(0.01, d - 0.3)));
      addAt(x, b, o, R.uniform(0.3, 0.8));
    }
    return norm(x, 0.3);
  }

  Float64List rustle(double d) {
    final n = _n(d);
    final x = bp(R.noise(n), 1500, 6000);
    for (var i = 0; i < n; i++) {
      x[i] *= 0.4 + 0.6 * math.sin(n > 1 ? d * 3 * i / (n - 1) : 0).abs();
    }
    return norm(x, 0.12);
  }

  Float64List whoosh([double d = 1.0]) {
    final n = _n(d);
    final x = bp(R.noise(n), 300, 3000);
    for (var i = 0; i < n; i++) {
      final s = math.sin(math.pi * (i / sr) / d);
      x[i] *= s * s;
    }
    return norm(x, 0.35);
  }

  Float64List sparkle([double d = 1.2]) {
    final x = Float64List(_n(d));
    for (var k = 0; k < 10; k++) {
      final b = bell(R.uniform(2500, 5000), 0.4);
      addAt(x, b, _n(k / 10 * d * 0.8), 0.5);
    }
    return norm(x, 0.3);
  }

  Float64List rumble([double d = 2.0]) {
    final n = _n(d);
    final x = lp(R.noise(n), 120, 4);
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      x[i] *= math.min(1.0, math.min(t / 0.3, (d - t) / 0.5));
    }
    return norm(x, 0.5);
  }

  Float64List reverb(Float64List x, [double decay = 1.8, double mix = 0.45]) {
    final n = _n(decay);
    final ir = R.noise(n);
    for (var i = 0; i < n; i++) {
      ir[i] *= math.exp(-i / sr * 4 / decay);
    }
    final irl = lp(ir, 4000);
    final full = fftconvolve(x, irl);
    final y = Float64List.fromList(full.sublist(0, math.min(full.length, x.length + n)));
    norm(y, _maxAbs(x));
    final out = Float64List(y.length);
    for (var i = 0; i < x.length && i < out.length; i++) {
      out[i] = x[i] * (1 - mix);
    }
    for (var i = 0; i < y.length; i++) {
      out[i] += y[i] * mix;
    }
    return out;
  }

  /// The Golden Tree's voice: clear but eerie (deeper, light echo, a soft
  /// whisper layer and a quiet octave below).
  Float64List treeFx(Float64List a) {
    final deep = resample(a, 13, 12);
    final n = deep.length;
    final env = movingAvgAbs(deep, (800 * sr / 48000).round());
    final whisper = bp(R.noise(n), 2000, 6000);
    final subOct = Float64List(n);
    final s2 = resample(deep, 2, 1);
    subOct.setRange(0, math.min(n, s2.length), s2);
    final subL = lp(subOct, 1500);
    final core = Float64List(n);
    for (var i = 0; i < n; i++) {
      core[i] = deep[i] + 0.1 * whisper[i] * env[i] * 2.0 + 0.1 * subL[i];
    }
    final y = reverb(core, 2.0, 0.2);
    final mx = _maxAbs(y);
    var ss = 0.0;
    var cnt = 0;
    for (final v in y) {
      if (v.abs() > mx * 0.05) {
        ss += v * v;
        cnt++;
      }
    }
    final rms = cnt == 0 ? 1.0 : math.sqrt(ss / cnt);
    final k = 0.09 / (rms + 1e-9);
    for (var i = 0; i < y.length; i++) {
      y[i] *= k;
    }
    return y;
  }

  // ---------------- score (eerie music)
  Float64List fade(Float64List x, [double a = 1.0, double b = 1.2]) {
    final n = x.length;
    final na = math.min(n, (a * sr).floor()), nb = math.min(n, (b * sr).floor());
    for (var i = 0; i < na; i++) {
      final v = na > 1 ? i / (na - 1) : 0.0;
      x[i] *= v * v;
    }
    for (var i = 0; i < nb; i++) {
      final v = nb > 1 ? 1 - i / (nb - 1) : 0.0;
      x[n - nb + i] *= v * v;
    }
    return x;
  }

  static double _saw(double f, double t, double det) {
    final ph = f * (1 + det) * t;
    return 2 * (ph - (ph + 0.5).floorToDouble());
  }

  Float64List drone(double d, [double f = 36.7]) {
    final n = _n(d);
    final x = Float64List(n);
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      x[i] = (_saw(f, t, 0) + _saw(f, t, 0.004) + _saw(f * 2, t, -0.003) + _saw(f * 1.5, t, 0.002)) * 0.25 +
          math.sin(_tau * f / 2 * t) * 0.6;
    }
    final y = lp(x, 450);
    for (var i = 0; i < n; i++) {
      y[i] *= 0.85 + 0.15 * math.sin(_tau * 0.3 * i / sr);
    }
    return fade(norm(y, 0.5), 1.5, 1.5);
  }

  Float64List cluster(double d, [double root = 146.8]) {
    final n = _n(d);
    final x = Float64List(n);
    const ratios = [(1.0, 1.0), (16 / 15, 0.8), (45 / 32, 0.6), (2.0, 0.4), (32 / 15, 0.5)];
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      var v = 0.0;
      for (final (r, a) in ratios) {
        v += (_saw(root * r, t, -0.003) + _saw(root * r, t, 0.003)) * a;
      }
      x[i] = v;
    }
    final y = lp(x, 1800);
    for (var i = 0; i < n; i++) {
      y[i] *= 0.6 + 0.4 * math.sin(_tau * 0.2 * i / sr + 1);
    }
    return fade(norm(hp(y, 90), 0.35), 2.0, 1.5);
  }

  Float64List glass(double d) {
    final n = _n(d);
    final x = Float64List(n);
    for (final f in const [1567.98, 1661.2, 2349.3, 2489.0, 3135.9]) {
      final p1 = R.uniform(0, 6), lf = R.uniform(0.15, 0.5), p2 = R.uniform(0, 6);
      for (var i = 0; i < n; i++) {
        final t = i / sr;
        x[i] += math.sin(_tau * f * t + p1) * (0.5 + 0.5 * math.sin(_tau * lf * t + p2));
      }
    }
    return fade(norm(x, 0.18), 1.5, 1.5);
  }

  Float64List pulse(double d, [double bpm = 66, double f = 48]) {
    final x = Float64List(_n(d));
    final per = 60 / bpm;
    for (var k = 0; k < (d / per).floor() + 1; k++) {
      for (final (o, a) in const [(0.0, 1.0), (0.22, 0.6)]) {
        final s = _n(k * per + o), n = _n(0.35);
        final b = Float64List(n);
        for (var i = 0; i < n; i++) {
          final tt = i / sr;
          b[i] = math.sin(_tau * (f + 30 * math.exp(-tt * 30)) * tt) * math.exp(-tt * 9) * a;
        }
        addAt(x, b, s);
      }
    }
    return norm(x, 0.6);
  }

  Float64List riser(double d) {
    final n = _n(d);
    final nz = bp(R.noise(n), 500, 6000);
    final x = Float64List(n);
    var cum = 0.0;
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      cum += 200 * math.pow(2, t / d * 3);
      final q = t / d;
      x[i] = (math.sin(_tau * cum / sr) * 0.4 + nz[i] * q) * q * q;
    }
    return norm(x, 0.45);
  }

  Float64List hit() {
    final n = _n(3.0);
    final l = lp(R.noise(n), 200);
    final x = Float64List(n);
    for (var i = 0; i < n; i++) {
      final t = i / sr;
      var v = math.sin(_tau * (55 - 25 * t / 3) * t) * math.exp(-t * 1.4) + l[i] * math.exp(-t * 3) * 0.6;
      for (final f in const [233.0, 311.0, 415.0, 523.0]) {
        v += math.sin(_tau * f * t) * math.exp(-t * 2.2) * 0.15;
      }
      x[i] = v;
    }
    return norm(x, 0.9);
  }

  Float64List musicbox(double d,
      [List<double> notes = const [659.3, 622.3, 523.3, 493.9, 440, 415.3], double stepS = 0.55]) {
    final x = Float64List(_n(d));
    for (var k = 0; k < (d / stepS).floor(); k++) {
      final f = notes[k % notes.length] * (0.997 + 0.006 * R.random());
      final n = _n(1.6);
      final b = Float64List(n);
      for (var i = 0; i < n; i++) {
        final tt = i / sr;
        b[i] = (math.sin(_tau * f * tt) + 0.3 * math.sin(_tau * f * 3.01 * tt)) * math.exp(-tt * 3);
      }
      addAt(x, b, _n(k * stepS));
    }
    return fade(norm(x, 0.22), 0.3, 1.0);
  }

  /// Soft chord pads (the idea from ReelForge's music made by code): [mood]
  /// 0 = warm (major, happy endings), 1 = sad (minor, slow), 2 = wonder (bright, magical).
  Float64List pads(double d, [int mood = 0]) {
    const prog = [
      [[130.8, 261.6, 329.6, 392.0], [98.0, 246.9, 293.7, 392.0], [110.0, 220.0, 261.6, 329.6], [87.3, 220.0, 261.6, 349.2]],
      [[110.0, 220.0, 261.6, 329.6], [87.3, 174.6, 220.0, 261.6], [130.8, 196.0, 261.6, 329.6], [98.0, 196.0, 246.9, 293.7]],
      [[146.8, 293.7, 370.0, 440.0, 554.4], [123.5, 246.9, 293.7, 370.0, 493.9], [98.0, 293.7, 392.0, 493.9, 587.3], [110.0, 277.2, 329.6, 440.0, 554.4]],
    ];
    final chords = prog[mood.clamp(0, 2)];
    final step = mood == 1 ? 5.0 : 4.0;
    final n = _n(d);
    final x = Float64List(n);
    for (var k = 0; k * step < d; k++) {
      final c = chords[k % chords.length];
      final s0 = _n(k * step), len = math.min(_n(step + 1.5), n - s0);
      for (var j = 0; j < c.length; j++) {
        final f = c[j], amp = j == 0 ? 0.7 : 0.45;
        for (var i = 0; i < len; i++) {
          final t = i / sr;
          final env = math.min(1.0, t / 0.9) * math.min(1.0, math.max(0.0, (step + 1.5 - t) / 1.5));
          x[s0 + i] += (math.sin(_tau * f * t) + 0.35 * _saw(f, t, 0.003) + 0.35 * _saw(f, t, -0.003)) * amp * env;
        }
      }
    }
    final y = lp(x, mood == 2 ? 1800 : 1100);
    if (mood == 2) {
      // sparkling arpeggio on top
      final top = chords.expand((c) => c.skip(1)).toList();
      for (var k = 0; k * 0.25 < d; k++) {
        final f = top[(k * 3) % top.length] * 2;
        final b = Float64List(_n(0.9));
        for (var i = 0; i < b.length; i++) {
          final tt = i / sr;
          b[i] = math.sin(_tau * f * tt) * math.exp(-tt * 5) * 0.25;
        }
        addAt(y, b, _n(k * 0.25));
      }
    }
    return fade(norm(y, mood == 1 ? 0.28 : 0.3), 1.5, 1.8);
  }

  /// Bouncy comedy music: plucked bass on the beat, marimba notes in between.
  Float64List pluck(double d, [double bpm = 104]) {
    final x = Float64List(_n(d));
    final beat = 60 / bpm;
    const bass = [130.8, 196.0, 174.6, 196.0];
    const mar = [523.3, 587.3, 659.3, 784.0, 880.0, 784.0, 659.3, 587.3];
    for (var k = 0; k * beat < d; k++) {
      final fb = bass[(k ~/ 2) % bass.length] / 2;
      final b = Float64List(_n(0.4));
      for (var i = 0; i < b.length; i++) {
        final tt = i / sr;
        b[i] = (math.sin(_tau * fb * tt) + 0.4 * math.sin(_tau * fb * 2 * tt)) * math.exp(-tt * 9);
      }
      addAt(x, b, _n(k * beat));
      if (k % 2 == 1 || k % 4 == 2) {
        final fm = mar[(k * 5) % mar.length];
        final m = Float64List(_n(0.5));
        for (var i = 0; i < m.length; i++) {
          final tt = i / sr;
          m[i] = (math.sin(_tau * fm * tt) + 0.25 * math.sin(_tau * fm * 4 * tt) * math.exp(-tt * 30)) * math.exp(-tt * 11) * 0.6;
        }
        addAt(x, m, _n(k * beat + beat / 2));
      }
    }
    return fade(norm(x, 0.3), 0.4, 1.2);
  }

  /// Makes effect [name] with duration [d] (seconds) and options [a].
  Float64List make(String name, double d, Map<String, num> a) {
    double g(String k, double def) => a[k]?.toDouble() ?? def;
    switch (name) {
      case 'jingle':
        return jingle();
      case 'step':
        return step(g('soft', 1.0));
      case 'scrape':
        return scrape(d);
      case 'flap':
        return flap(d, g('beats', 4).round());
      case 'hum':
        return hum(d, g('f', 55));
      case 'shimmer':
        return shimmer(d);
      case 'drip':
        return drip();
      case 'ripple_wash':
        return rippleWash(d);
      case 'crickets':
        return crickets(d);
      case 'birds':
        return birds(d);
      case 'wind':
        return wind(d, g('amt', 0.12));
      case 'rain':
        return rain(d);
      case 'whispers':
        return whispers(d);
      case 'sting':
        return sting();
      case 'knock':
        return knock();
      case 'crackle':
        return crackle(d);
      case 'bubbles':
        return bubbles(d);
      case 'click':
        return click();
      case 'thud':
        return thud();
      case 'crunch':
        return crunch();
      case 'creak':
        return creak(d);
      case 'chimes':
        return chimes(d);
      case 'rustle':
        return rustle(d);
      case 'whoosh':
        return whoosh(d);
      case 'sparkle':
        return sparkle(d);
      case 'rumble':
        return rumble(d);
      case 'drone':
        return drone(d, g('f', 36.7));
      case 'cluster':
        return cluster(d, g('root', 146.8));
      case 'glass':
        return glass(d);
      case 'pulse':
        return pulse(d, g('bpm', 66), g('f', 48));
      case 'riser':
        return riser(d);
      case 'hit':
        return hit();
      case 'musicbox':
        return musicbox(d);
      case 'pads':
        return pads(d, g('mood', 0).round());
      case 'pluck':
        return pluck(d, g('bpm', 104));
      default:
        throw ArgumentError('Unknown sound "$name"');
    }
  }
}

const soundNames = {
  'jingle', 'step', 'scrape', 'flap', 'hum', 'shimmer', 'drip', 'ripple_wash', 'crickets',
  'birds', 'wind', 'rain', 'whispers', 'sting', 'knock', 'crackle', 'bubbles', 'click', 'thud', 'crunch', 'creak', 'chimes', 'rustle',
  'whoosh', 'sparkle', 'rumble', 'drone', 'cluster', 'glass', 'pulse', 'riser', 'hit', 'musicbox',
  'pads', 'pluck',
};
