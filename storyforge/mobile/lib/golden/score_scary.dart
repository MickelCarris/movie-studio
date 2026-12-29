// The scary score: a real tune, made by code. It lives between 110 and 1900 Hz,
// because a phone's speaker plays almost nothing below that.
//
// Low strings and a slow, sour tune on bells and a far voice. It grows through
// the scene, climbs before a fright, holds its breath, and strikes with it.
import 'dart:math' as math;
import 'dart:typed_data';

import 'audio.dart';

const _tau = 2 * math.pi;
const _size = 2048;

Float64List _table(double Function(int h) amp, int harmonics) {
  final t = Float64List(_size + 1);
  for (var h = 1; h <= harmonics; h++) {
    final a = amp(h);
    for (var i = 0; i <= _size; i++) {
      t[i] += a * math.sin(_tau * h * i / _size);
    }
  }
  return norm(t, 1);
}

final _strings = _table((h) => 1 / math.pow(h, 1.15), 14);
final _dark = _table((h) => h > 7 ? 0 : 1 / math.pow(h, 1.5), 7);
// "aah": the second and third partials stand out
final _voice = _table((h) => const [0, 1.0, 0.62, 0.3, 0.1, 0.05][h].toDouble(), 5);

double _hz(num semi) => 146.832 * math.pow(2, semi / 12); // 0 = D3

/// The eight bars, as notes above D3: D minor, with the half steps that hurt.
const _chords = [
  [0, 7, 15, 12], [0, 7, 15, 12], [0, 8, 15, 12], [-1, 5, 8, 14],
  [0, 8, 15, 19], [-1, 5, 14, 20], [1, 5, 8, 17], [0, 7, 13, 12],
];

/// The tune: bar, beat, note above D3, length in beats.
const _tune = [
  (0, 0.0, 24, 2.0), (0, 2.0, 25, 1.0), (0, 3.0, 24, 1.0), (1, 0.0, 19, 3.0),
  (2, 0.0, 20, 1.5), (2, 1.5, 19, 0.5), (2, 2.0, 15, 2.0), (3, 0.0, 14, 1.0), (3, 1.0, 11, 3.0),
  (4, 0.0, 27, 2.0), (4, 2.0, 25, 1.0), (4, 3.0, 24, 1.0), (5, 0.0, 23, 3.0),
  (6, 0.0, 25, 1.5), (6, 1.5, 24, 0.5), (6, 2.0, 19, 2.0), (7, 0.0, 12, 4.0),
];

/// [d] seconds of music. [frights] are the moments (seconds from the start)
/// something happens. [soft] is only unease: no strikes, no pulse. [chase] runs.
Float64List scaryScore(double d, {int key = 0, List<double> frights = const [], bool soft = false, bool chase = false, int seed = 5}) {
  final n = math.max(1, (d * sr).floor()), x = Float64List(n), r = Rng(seed);
  // frights close together are one fright for the music
  final hits = <double>[];
  if (!soft) {
    for (final f in [...frights]..sort()) {
      if (f >= 0.3 && f < d - 0.2 && (hits.isEmpty || f - hits.last > 4)) hits.add(f);
    }
  }
  double heat(double t) => soft ? 0.4 : (0.45 + 0.55 * (t / math.max(d, 24)) + (hits.any((h) => t >= h && t < h + 9) ? 0.25 : 0)).clamp(0.0, 1.0);

  void play(Float64List table, double f, double at, double len, double amp,
      {double attack = 0.4, double release = 0.6, double vib = 0.003, double beat = 0, double detune = 0.003, double Function(double q)? shape}) {
    final i0 = (at * sr).floor(), m = ((len + release) * sr).floor(), a = math.max(1, (attack * sr).floor()), rel = math.max(1, (release * sr).floor());
    final p0 = r.random();
    for (final det in detune == 0 ? const [0.0] : [-detune, detune]) {
      var ph = (p0 + det * 97) % 1.0;
      final step = f * (1 + det) / sr, vr = _tau * (4.6 + det * 60) / sr, br = _tau * beat / sr;
      for (var i = 0; i < m; i++) {
        final j = i0 + i;
        ph += step * (1 + vib * math.sin(vr * i));
        ph -= ph.floorToDouble();
        if (j < 0) continue;
        if (j >= n) break;
        var e = i < a ? i / a : 1.0;
        if (i > m - rel) e *= (m - i) / rel;
        if (beat > 0) e *= 0.55 + 0.45 * math.sin(br * i);
        if (shape != null) e *= shape(i / m);
        final q = ph * _size, k = q.toInt(), w = q - k;
        x[j] += (table[k] * (1 - w) + table[k + 1] * w) * e * amp;
      }
    }
  }

  void bell(double f, double at, double amp) {
    final i0 = (at * sr).floor(), m = (2.6 * sr).floor();
    for (final (mul, a, dec) in const [(1.0, 1.0, 1.7), (2.0, 0.35, 2.6), (2.76, 0.28, 4.0), (5.4, 0.1, 7.0)]) {
      if (f * mul > 9000) continue;
      final w = _tau * f * mul / sr;
      for (var i = 0; i < m && i0 + i < n; i++) {
        final t = i / sr;
        x[i0 + i] += math.sin(w * i) * math.exp(-t * dec) * math.min(1.0, t / 0.004) * a * amp;
      }
    }
  }

  void drum(double at, double amp) {
    final i0 = (at * sr).floor(), m = (0.5 * sr).floor();
    var ph = 0.0, nz = 0.0;
    for (var i = 0; i < m && i0 + i < n; i++) {
      final t = i / sr;
      ph += _tau * (95 + 120 * math.exp(-t * 28)) / sr;
      nz += 0.25 * (r.random() * 2 - 1 - nz);
      if (i0 + i >= 0) x[i0 + i] += (math.sin(ph) * math.exp(-t * 8) + 0.35 * math.sin(ph * 2.3) * math.exp(-t * 14) + nz * 0.8 * math.exp(-t * 40)) * amp;
    }
  }

  final beat = chase ? 60 / 138 : 1.0, bar = beat * 4;
  for (var b = 0; b * bar < d; b++) {
    final t0 = b * bar, c = _chords[b % 8], h = heat(t0);
    // low strings carry the chord; more of them as the fear grows
    for (var j = 0; j < c.length; j++) {
      if (j == 3 && h < 0.55) continue;
      play(j == 0 ? _strings : _dark, _hz(c[j] + key), t0, bar, (j == 0 ? 0.10 : 0.065) * (0.35 + 0.75 * h),
          attack: chase ? 0.1 : 1.1, release: chase ? 0.2 : 1.3, shape: chase ? null : (q) => 0.55 + 0.45 * math.sin(math.pi * q));
    }
    if (chase) {
      const run = [0, 0, 1, 0, 7, 0, 8, 7];
      for (var k = 0; k < 8; k++) {
        play(_strings, _hz(run[k] + (c[0] == -1 ? -1 : 0) + key), t0 + k * beat / 2, beat * 0.28, k % 4 == 0 ? 0.42 : 0.28, attack: 0.008, release: 0.07, vib: 0);
      }
      for (final (o, a) in const [(0.0, 0.75), (1.5, 0.5), (2.0, 0.6), (3.5, 0.5)]) {
        drum(t0 + o * beat, a);
      }
    } else if (!soft) {
      // a heartbeat you can hear on a small speaker
      for (var k = 0; k < 4; k += h > 0.75 ? 1 : 2) {
        drum(t0 + k * beat, 0.26 * h);
        drum(t0 + k * beat + 0.24, 0.16 * h);
      }
      // fingers tapping on low strings
      if (h > 0.62) {
        for (var k = 0; k < 8; k++) {
          play(_strings, _hz(const [0, 0, 1, 0, 0, 0, -1, 0][k] + 12 + key), t0 + k * beat / 2, 0.1, 0.13 * h, attack: 0.006, release: 0.09, vib: 0, detune: 0.002);
        }
      }
    }
  }
  // the tune: bells first, then a far voice, in turn
  for (var pass = 0; pass * 8 * bar < d; pass++) {
    final at = (pass * 8 + (chase ? 0 : 0.5)) * bar;
    for (final (b, o, s, l) in _tune) {
      final t = at + (b * 4 + o) * beat;
      if (t > d - 0.8) break;
      if (chase) {
        play(_strings, _hz(s + key), t, l * beat, 0.22, attack: 0.05, release: 0.15, vib: 0.006);
      } else if (pass.isEven || soft) {
        bell(_hz(s + 12 + key) * (0.998 + 0.004 * r.random()), t, soft ? 0.26 : 0.34);
      } else {
        play(_voice, _hz(s + key), t, l * beat, 0.24, attack: 0.25, release: 0.7, vib: 0.009, detune: 0.004);
        if (o == 0) bell(_hz(s + 24 + key), t, 0.12);
      }
    }
  }
  // before a fright the violins climb and tremble...
  for (final f in hits) {
    final len = math.min(3.4, f - 0.35);
    if (len > 0.8) {
      for (final s in const [31, 32]) {
        play(_dark, _hz(s + key), f - 0.35 - len, len, 0.34, attack: len * 0.9, release: 0.04, beat: 11, shape: (q) => q * q);
      }
    }
  }
  // ...the music holds its breath...
  for (final f in hits) {
    final a = ((f - 0.35) * sr).floor(), z = (f * sr).floor(), back = (1.4 * sr).floor(), edge = (0.08 * sr).floor();
    for (var i = math.max(0, a); i < n && i < z + back; i++) {
      x[i] *= i < a + edge ? 1 - 0.94 * (i - a) / edge : i < z ? 0.06 : 0.06 + 0.94 * (i - z) / back;
    }
  }
  // ...and strikes with it
  for (final f in hits) {
    for (final (s, a) in const [(0, 0.34), (1, 0.28), (6, 0.24), (13, 0.2), (18, 0.17), (25, 0.13), (26, 0.12)]) {
      play(_strings, _hz(s + key), f, 1.5, a * 1.9, attack: 0.006, release: 0.9, shape: (q) => math.exp(-q * 3.2));
    }
    drum(f, 1.7);
    for (final s in const [31, 32]) {
      play(_dark, _hz(s + key), f + 0.1, 2.6, 0.12, attack: 0.05, release: 1.6, beat: 9);
    }
  }
  return _room(x, d);
}

/// A big dark room, cheaply (four echoes and two diffusers), no low rumble,
/// an even level and soft edges.
Float64List _room(Float64List x, double d) {
  final n = x.length, wet = Float64List(n);
  for (final (ms, g) in const [(43.7, 0.80), (53.3, 0.77), (61.1, 0.74), (71.9, 0.71)]) {
    final m = (ms * sr / 1000).floor(), b = Float64List(m);
    var lp = 0.0;
    for (var i = 0, k = 0; i < n; i++) {
      final y = b[k];
      lp += 0.45 * (y - lp);
      b[k] = x[i] + lp * g;
      wet[i] += y * 0.25;
      if (++k == m) k = 0;
    }
  }
  for (final ms in const [7.3, 2.9]) {
    final m = (ms * sr / 1000).floor(), b = Float64List(m);
    for (var i = 0, k = 0; i < n; i++) {
      final v = b[k], y = v - 0.6 * wet[i];
      b[k] = wet[i] + 0.6 * y;
      wet[i] = y;
      if (++k == m) k = 0;
    }
  }
  var lo = 0.0, sum = 0.0;
  final cut = 1 - math.exp(-_tau * 85 / sr);
  for (var i = 0; i < n; i++) {
    final v = x[i] * 0.72 + wet[i] * 0.6;
    lo += cut * (v - lo);
    x[i] = v - lo;
    sum += x[i] * x[i];
  }
  final k = 0.15 / (math.sqrt(sum / n) + 1e-9);
  final a = math.min(n, (0.9 * sr).floor()), z = math.min(n, (1.6 * sr).floor());
  for (var i = 0; i < n; i++) {
    var v = x[i] * k;
    v = v / math.sqrt(1 + v * v); // loud moments bend, never crack
    if (i < a) v *= i / a;
    if (i > n - z) v *= (n - i) / z;
    x[i] = v;
  }
  return x;
}
