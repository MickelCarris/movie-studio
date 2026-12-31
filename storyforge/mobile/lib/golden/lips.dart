// Lips that say the words. The app knows the line and hears the voice: it finds
// out when each sound of the line is spoken (English and Tamil), and gives the
// mouth the shape of that sound. No internet, no model, a few milliseconds a line.
import 'dart:math' as math;
import 'dart:typed_data';

import 'audio.dart';

/// The mouth in one moment: how far open (0..1), how wide (1 = at rest, less =
/// rounded), how much of the teeth shows, how high the tongue is.
typedef MouthNow = ({double open, double wide, double teeth, double tongue});
const MouthNow mouthRest = (open: 0, wide: 1, teeth: 0, tongue: 0);

const double _keep = 2.5, _gap = 6;

const _shape = <String, List<double>>{
  'A': [0.92, 0.98, 0.7, 0], 'E': [0.55, 1.03, 0.9, 0], 'I': [0.30, 1.08, 1, 0], 'O': [0.62, 0.82, 0.4, 0], 'U': [0.26, 0.72, 0.3, 0], 'X': [0.40, 0.95, 0.7, 0], //
  'M': [0, 0.99, 0, 0], 'F': [0.09, 1.0, 1, 0], 'T': [0.18, 1.0, 1, 0.5], 'S': [0.13, 1.05, 1, 0], 'C': [0.20, 0.84, 1, 0], 'L': [0.30, 1.0, 0.9, 0.9], 'R': [0.25, 0.84, 0.6, 0.1], //
  'K': [0.28, 1.0, 0.8, 0], 'H': [0.40, 0.98, 0.7, 0], 'W': [0.12, 0.66, 0, 0], 'Y': [0.20, 1.04, 1, 0], 'D': [0.20, 1.0, 1, 1], '_': [0, 1, 0, 0],
};
const _glide = {'ai': ('A', 'I'), 'au': ('A', 'U'), 'ei': ('E', 'I'), 'ou': ('O', 'U'), 'oi': ('O', 'I')};

const _sound = <String, List<double>>{ 
  // mean and spread of: loudness, share of four bands; usual length
  'A': [-0.19, -0.40, -0.52, -0.67, -1.00, 0.42, 0.14, 0.12, 0.14, 0.16, 10], // 428
  'C': [-0.63, -1.08, -0.85, -0.55, -0.32, 0.29, 0.35, 0.14, 0.14, 0.33, 7], // 35
  'D': [-0.35, -0.35, -0.56, -0.77, -0.98, 0.62, 0.19, 0.12, 0.12, 0.29, 4], // 81
  'E': [-0.13, -0.44, -0.49, -0.66, -0.97, 0.44, 0.12, 0.12, 0.12, 0.13, 8], // 92
  'F': [-0.82, -0.43, -0.69, -0.71, -0.63, 0.37, 0.33, 0.15, 0.15, 0.36, 5], // 109
  'H': [-0.35, -0.52, -0.63, -0.61, -0.72, 0.47, 0.24, 0.13, 0.15, 0.27, 5], // 47
  'I': [-0.31, -0.30, -0.59, -0.82, -0.97, 0.69, 0.23, 0.12, 0.14, 0.28, 10], // 545
  'K': [-1.32, -0.42, -0.63, -0.69, -0.76, 0.88, 0.28, 0.12, 0.20, 0.33, 11], // 310
  'L': [-0.30, -0.32, -0.53, -0.80, -1.13, 0.87, 0.17, 0.12, 0.12, 0.26, 7], // 156
  'M': [-0.94, -0.34, -0.58, -0.76, -0.99, 0.91, 0.21, 0.12, 0.17, 0.30, 6], // 291
  'O': [-0.23, -0.44, -0.46, -0.65, -1.04, 0.32, 0.12, 0.12, 0.12, 0.13, 10], // 72
  'R': [-0.70, -0.39, -0.57, -0.67, -1.00, 0.92, 0.16, 0.12, 0.13, 0.25, 6], // 222
  'S': [-0.56, -0.84, -0.85, -0.71, -0.31, 0.83, 0.38, 0.20, 0.12, 0.30, 9], // 280
  'T': [-0.93, -0.38, -0.60, -0.73, -0.85, 0.92, 0.30, 0.14, 0.18, 0.37, 7], // 604
  'U': [-0.19, -0.24, -0.58, -0.90, -1.19, 0.49, 0.12, 0.12, 0.12, 0.17, 9], // 189
  'W': [-0.27, -0.29, -0.50, -0.84, -1.21, 0.64, 0.12, 0.12, 0.12, 0.17, 4], // 79
  'X': [-0.37, -0.35, -0.51, -0.76, -1.09, 0.37, 0.20, 0.13, 0.12, 0.28, 5], // 187
  'Y': [-0.16, -0.24, -0.61, -0.91, -1.07, 0.38, 0.13, 0.12, 0.12, 0.20, 5], // 57
  '_': [-2.50, -0.86, -0.74, -0.62, -0.38, 0.16, 0.17, 0.12, 0.12, 0.15, 13], // 435
  'ai': [-0.27, -0.45, -0.51, -0.62, -0.94, 0.57, 0.12, 0.12, 0.12, 0.13, 15], // 177
  'au': [-0.16, -0.43, -0.51, -0.61, -0.92, 0.15, 0.12, 0.12, 0.13, 0.16, 13], // 38
  'ei': [-0.27, -0.30, -0.56, -0.82, -1.01, 0.42, 0.12, 0.12, 0.12, 0.20, 18], // 128
  'oi': [-0.40, -0.36, -0.53, -0.74, -1.08, 0.60, 0.30, 0.25, 0.24, 0.31, 13],
  'ou': [-0.22, -0.39, -0.47, -0.71, -1.10, 0.75, 0.15, 0.12, 0.12, 0.22, 17], // 215
};

// ---------------------------------------------------------------- the sounds of a line

const _words = <String, String>{
  'the': 'D X', 'you': 'Y U', 'your': 'Y O R', 'are': 'A R', 'one': 'W A T', 'who': 'H U', 'what': 'W A T', 'was': 'W A S', 'of': 'A F', 'to': 'T U', 'do': 'T U', 'come': 'K A M', 'some': 'S A M', //
  'said': 'S E T', 'have': 'H A F', 'give': 'K I F', 'they': 'D ei', 'their': 'D E R', 'there': 'D E R', 'where': 'W E R', 'were': 'W X R', 'could': 'K U T', 'would': 'W U T', 'should': 'C U T', //
  'eyes': 'ai S', 'eye': 'ai', 'people': 'M I M L', 'once': 'W A T S', 'here': 'H I R', 'why': 'W ai', 'my': 'M ai', 'by': 'M ai', 'i': 'ai', 'me': 'M I', 'he': 'H I', 'she': 'C I', 'we': 'W I', 'be': 'M I', //
  'no': 'T ou', 'so': 'S ou', 'go': 'K ou', 'a': 'X', 'an': 'A T', 'into': 'I T T U', 'full': 'F U L', 'put': 'M U T', 'love': 'L A F', 'any': 'E T I', 'many': 'M E T I', 'every': 'E F R I', 'live': 'L I F', //
  'don\'t': 'T ou T T', 'won\'t': 'W ou T T', 'i\'m': 'ai M', 'i\'ll': 'ai L', 'pretty': 'M R I T I', 'friend': 'F R E T T', 'school': 'S K U L', 'heart': 'H A R T', 'listen': 'L I S X T', 'ever': 'E F X R', 'never': 'T E F X R', //
  'something': 'S A M D I K', 'nothing': 'T A D I K', 'brother': 'M R A D X R', 'mother': 'M A D X R', 'other': 'A D X R', 'father': 'F A D X R', 'water': 'W O T X R', 'over': 'ou F X R', 'open': 'ou M X T', 'only': 'ou T L I', //
};
const _digits = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine'];

/// Letters that belong together, the longest first.
const _groups = <(String, String)>[
  ('tion', 'C X T'), ('ough', 'O'), ('augh', 'O'), ('eigh', 'ei'), ('tch', 'C'), ('igh', 'ai'), ('sch', 'S K'), ('dge', 'C'), ('ear', 'I R'), ('air', 'E R'), ('oor', 'O R'), ('our', 'au R'), //
  ('sh', 'C'), ('ch', 'C'), ('th', 'D'), ('ph', 'F'), ('wh', 'W'), ('ck', 'K'), ('ng', 'K'), ('gh', ''), ('qu', 'K W'), ('ee', 'I'), ('ea', 'I'), ('oo', 'U'), ('ou', 'au'), ('ow', 'ou'), ('oa', 'ou'), ('ai', 'ei'), //
  ('ay', 'ei'), ('ey', 'I'), ('oi', 'oi'), ('oy', 'oi'), ('au', 'O'), ('aw', 'O'), ('ew', 'U'), ('ie', 'I'), ('er', 'X R'), ('ir', 'X R'), ('ur', 'X R'), ('ar', 'A R'), ('or', 'O R'), //
];
const _letter = {
  'a': 'A', 'e': 'E', 'i': 'I', 'o': 'A', 'u': 'A', 'b': 'M', 'p': 'M', 'm': 'M', 'f': 'F', 'v': 'F', 't': 'T', 'd': 'T', 'n': 'T', 's': 'S', 'z': 'S', 'l': 'L', 'r': 'R', 'k': 'K', 'c': 'K', 'g': 'K', 'h': 'H', 'w': 'W', 'y': 'I', 'j': 'C', 'x': 'K S', 'q': 'K', //
};

List<String> _english(String w) {
  final known = _words[w];
  if (known != null) return known.split(' ');
  w = w.replaceAll("'", '');
  if (w.isEmpty) return const [];
  if (w.startsWith('kn') || w.startsWith('wr')) w = w.substring(1);
  final out = <String>[];
  // "make", "time", "home": the e at the end is silent and stretches the vowel
  final long = RegExp(r'^(.*)([aeiou])([bcdfgklmnprstvz])e(s?)$').firstMatch(w);
  var tail = <String>[];
  if (long != null) {
    tail = [const {'a': 'ei', 'e': 'I', 'i': 'ai', 'o': 'ou', 'u': 'U'}[long[2]]!, long[3] == 'c' ? 'S' : _letter[long[3]]!, if (long[4] == 's') 'S'];
    w = long[1]!;
  } else if (w.length > 2 && w.endsWith('e')) {
    w = w.substring(0, w.length - 1);
  }
  var i = 0;
  while (i < w.length) {
    var hit = false;
    for (final (g, s) in _groups) {
      if (w.startsWith(g, i)) {
        if (s.isNotEmpty) out.addAll(s.split(' '));
        i += g.length;
        hit = true;
        break;
      }
    }
    if (hit) continue;
    final ch = w[i], next = i + 1 < w.length ? w[i + 1] : '';
    if (next == ch && !'aeiou'.contains(ch)) {
      i++;
      continue;
    }
    if (ch == 'c' && 'eiy'.contains(next) && next != '') {
      out.add('S');
    } else if (ch == 'y') {
      out.add(i == 0 ? 'Y' : i == w.length - 1 && w.length <= 3 ? 'ai' : 'I');
    } else if (_letter[ch] case final s?) {
      out.addAll(s.split(' '));
    }
    i++;
  }
  return out..addAll(tail);
}

const _taCons = {
  'க': 'K', 'ங': 'K', 'ச': 'S', 'ஞ': 'Y', 'ட': 'T', 'ண': 'T', 'த': 'D', 'ந': 'T', 'ப': 'M', 'ம': 'M', 'ய': 'Y', 'ர': 'R', 'ல': 'L', 'வ': 'F', 'ழ': 'L', 'ள': 'L', 'ற': 'R', 'ன': 'T', 'ஜ': 'C', 'ஷ': 'C', 'ஸ': 'S', 'ஹ': 'H', //
};
const _taSign = {'ா': 'A', 'ி': 'I', 'ீ': 'I', 'ு': 'U', 'ூ': 'U', 'ெ': 'E', 'ே': 'E', 'ை': 'ai', 'ொ': 'O', 'ோ': 'O', 'ௌ': 'au'};
const _taVowel = {'அ': 'A', 'ஆ': 'A', 'இ': 'I', 'ஈ': 'I', 'உ': 'U', 'ஊ': 'U', 'எ': 'E', 'ஏ': 'E', 'ஐ': 'ai', 'ஒ': 'O', 'ஓ': 'O', 'ஔ': 'au'};

List<String> _tamil(String w) {
  final out = <String>[];
  for (var i = 0; i < w.length; i++) {
    final v = _taVowel[w[i]], k = _taCons[w[i]];
    if (v != null) out.add(v);
    if (k == null) continue;
    final next = i + 1 < w.length ? w[i + 1] : '';
    // a doubled consonant is one sound, held longer
    if (out.isEmpty || out.last != k) out.add(k);
    if (next == '\u0BCD') continue;
    out.add(_taSign[next] ?? 'A');
  }
  return out;
}

/// The sounds of [line], with '_' where the voice may pause ('|' between words).
List<String>? soundsOf(String line) {
  final out = <String>['_'];
  final clean = line.replaceAll('’', "'").replaceAll(RegExp(r'\([^)]*\)'), ' ').toLowerCase();
  for (final m in RegExp(r"[a-z']+|[\u0B80-\u0BFF]+|[0-9]|[.,!?;:\u2026\u2014-]+").allMatches(clean)) {
    final w = m[0]!, c = w.codeUnitAt(0);
    if (c >= 0x0B80 && c <= 0x0BFF) {
      out.addAll(_tamil(w));
    } else if (c >= 48 && c <= 57) {
      out.addAll(_english(_digits[c - 48]));
    } else if (c == 39 || c >= 97 && c <= 122) {
      out.addAll(_english(w));
    } else {
      if (out.last != '_') out.add('_');
      continue;
    }
    if (out.last != '|' && out.last != '_') out.add('|');
  }
  while (out.last == '|') {
    out.removeLast();
  }
  if (out.last != '_') out.add('_');
  return out.length < 4 ? null : out;
}

// ---------------------------------------------------------------- when they are spoken

List<Float64List> _listen(Wav w) {
  final r = w.rate, hop = r ~/ 100, n = w.data.length ~/ hop, len = w.data.length;
  Float64List loud(Float64List y) {
    final sum = Float64List(len + 1);
    for (var i = 0; i < len; i++) {
      sum[i + 1] = sum[i] + y[i] * y[i];
    }
    return Float64List.fromList([
      for (var i = 0; i < n; i++)
        () {
          final a = math.max(0, i * hop - hop ~/ 2), b = math.min(len, i * hop + hop + hop ~/ 2);
          return math.sqrt(math.max(0, sum[b] - sum[a]) / (b - a));
        }()
    ]);
  }

  final e = loud(w.data), bands = <Float64List>[];
  for (final (f, q) in const [(300.0, 0.8), (700.0, 1.0), (1700.0, 1.0), (5000.0, 0.8)]) {
    final o = 2 * math.pi * math.min(f, r * 0.45) / r, al = math.sin(o) / 2 / q, a0 = 1 + al, b0 = al / a0, a1 = -2 * math.cos(o) / a0, a2 = (1 - al) / a0;
    final y = Float64List(len);
    var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
    for (var i = 0; i < len; i++) {
      final x = w.data[i], v = b0 * (x - x2) - a1 * y1 - a2 * y2;
      x2 = x1;
      x1 = x;
      y2 = y1;
      y1 = v;
      y[i] = v;
    }
    bands.add(loud(y));
  }
  double lg(double v) => math.log(v) / math.ln10;
  final sorted = [...e]..sort(), top = n == 0 ? 1.0 : math.max(1e-6, sorted[(0.95 * n).floor().clamp(0, n - 1)]);
  return [
    for (var i = 0; i < n; i++)
      () {
        final s = bands.fold(1e-6, (double a, b) => a + b[i]);
        return Float64List.fromList([lg(e[i] / top + 3e-3), for (final b in bands) lg(b[i] / s + 1e-2)]);
      }()
  ];
}

/// Each sound of [line] with the time it starts and ends in the voice [w], or
/// null when words and voice do not go together.
List<(String, double, double)>? placeSounds(Wav w, String line) {
  final all = soundsOf(line);
  if (all == null) return null;
  final f = _listen(w), n = f.length;
  final kinds = [for (final s in all) s == '|' ? '_' : s], m = kinds.length;
  final heard = f.where((x) => x[0] > -1.6).length, spoken = kinds.where((k) => k != '_');
  final usual = spoken.fold(0.0, (double a, k) => a + _sound[k]![10]);
  if (n < 10 || heard < spoken.length * 1.6 || heard > spoken.length * 45) return null;
  final pace = heard / usual;
  // the cost of every picture for every sound, added up
  final cost = <String, Float64List>{};
  for (final k in kinds.toSet()) {
    final q = _sound[k]!, c = Float64List(n + 1);
    final stop = 'TKM'.contains(k);
    for (var t = 0; t < n; t++) {
      final e = f[t][0];
      var v = 0.0;
      if (k == '_') {
        v = e < -2.0 ? 0 : 1.2 + (e + 2.0) * 7;
      } else {
        for (var j = 0; j < 5; j++) {
          final d = (f[t][j] - q[j]) / (j == 0 ? q[5].clamp(0.3, 0.6) : q[j + 5].clamp(0.2, 0.5) * 1.3);
          v += math.min(9, d * d) * (j == 0 ? 0.45 : 0.30);
        }
        // a sound is not silence; only p, t, k close the mouth for a moment
        if (e < -1.9) v += stop ? 1.0 : 4.0;
      }
      c[t + 1] = c[t] + v;
    }
    cost[k] = c;
  }
  const inf = 1e18;
  var best = Float64List(n + 1)..fillRange(0, n + 1, inf);
  best[0] = 0;
  final from = [for (var i = 0; i < m; i++) Int32List(n + 1)];
  for (var i = 0; i < m; i++) {
    final k = kinds[i], pause = k == '_', c = cost[k]!, next = Float64List(n + 1)..fillRange(0, n + 1, inf), len = math.max(2.5, _sound[k]![10] * pace);
    final longest = pause ? n : math.min(n, (len * 5).ceil() + 6);
    final ends = i == 0 || i == m - 1, short = all[i] == '|';
    for (var t = 0; t <= n; t++) {
      for (var d = pause ? 0 : 2; d <= longest && d <= t; d++) {
        final b = best[t - d];
        if (b >= inf) continue;
        double own;
        if (pause) {
          own = d == 0 ? (ends ? 0 : short ? 0 : 3) : (short ? _gap : 0);
        } else {
          final q = math.log(d / len) / 0.5;
          own = q * q * _keep;
        }
        final v = b + c[t] - c[t - d] + own;
        if (v < next[t]) {
          next[t] = v;
          from[i][t] = d;
        }
      }
    }
    best = next;
  }
  if (best[n] >= inf) return null;
  final out = <(String, double, double)>[];
  var t = n;
  for (var i = m - 1; i >= 0; i--) {
    final d = from[i][t];
    if (d > 0) out.add((kinds[i], (t - d) / 100, t / 100));
    t -= d;
  }
  return out.reversed.toList();
}

// ---------------------------------------------------------------- the moving mouth

/// The mouth of a whole line, 30 times a second.
class Lips {
  final List<MouthNow> frames;
  final List<double> strong; // moments of the strong syllables, for nods and brows
  const Lips(this.frames, this.strong);
  MouthNow at(double t, int fps) {
    final x = t * fps, i = x.floor(), q = x - i;
    if (i < 0 || i >= frames.length) return mouthRest;
    final a = frames[i], b = i + 1 < frames.length ? frames[i + 1] : mouthRest;
    double m(double u, double v) => u + (v - u) * q;
    return (open: m(a.open, b.open), wide: m(a.wide, b.wide), teeth: m(a.teeth, b.teeth), tongue: m(a.tongue, b.tongue));
  }
}

/// Works out the lips for [line] spoken in [w]; null when it cannot tell.
Lips? lipsFor(Wav w, String line, int fps) {
  final put = placeSounds(w, line);
  if (put == null) return null;
  final keys = <(double, List<double>)>[(-1, _shape['_']!)], shut = <(double, double)>[];
  for (final (k, a, b) in put) {
    if (k == '_') {
      if (b - a < 0.05) continue;
      keys.add((math.min(a + 0.09, (a + b) / 2), _shape['_']!));
      if (b - a > 0.24) keys.add((b - 0.07, _shape['_']!));
    } else if (_glide[k] case final g?) {
      keys.add((a + (b - a) * 0.32, _shape[g.$1]!));
      keys.add((a + (b - a) * 0.85, _shape[g.$2]!));
    } else {
      keys.add(((a + b) / 2, _shape[k]!));
      if (k == 'M') shut.add(((a + b) / 2, math.max(0.04, (b - a) * 0.45)));
    }
  }
  final dur = w.seconds;
  keys.add((math.max(dur, keys.last.$1 + 0.05), _shape['_']!));
  const step = 0.005, reach = 12; // the muscles need a moment: +-60 ms
  final n = (dur / step).ceil() + 1;
  final raw = [for (var j = 0; j < 4; j++) Float64List(n)];
  var at = 0;
  for (var i = 0; i < n; i++) {
    final t = i * step;
    while (at + 1 < keys.length - 1 && keys[at + 1].$1 <= t) {
      at++;
    }
    final (t0, a) = keys[at];
    final (t1, b) = keys[at + 1];
    final q = t1 - t0 < 1e-6 ? 1.0 : ((t - t0) / (t1 - t0)).clamp(0.0, 1.0);
    for (var j = 0; j < 4; j++) {
      raw[j][i] = a[j] + (b[j] - a[j]) * q;
    }
  }
  final bell = [for (var i = -reach; i <= reach; i++) math.exp(-0.5 * math.pow(i * step / 0.019, 2))], whole = bell.fold(0.0, (double a, b) => a + b);
  double soft(Float64List x, int i) {
    var v = 0.0;
    for (var k = -reach; k <= reach; k++) {
      v += x[(i + k).clamp(0, n - 1)] * bell[k + reach];
    }
    return v / whole;
  }

  // louder is wider open
  final hop = (w.rate * step).round(), loud = Float64List(n);
  for (var i = 0; i < n; i++) {
    var s = 0.0;
    final a = math.max(0, (i - 4) * hop), b = math.min(w.data.length, (i + 4) * hop);
    for (var j = a; j < b; j += 2) {
      s += w.data[j] * w.data[j];
    }
    loud[i] = b > a ? math.sqrt(2 * s / (b - a)) : 0;
  }
  final sorted = [...loud]..sort(), top = math.max(1e-6, sorted[(n * 0.93).floor().clamp(0, n - 1)]);
  for (var i = 0; i < n; i++) {
    loud[i] = math.min(1.15, loud[i] / top);
  }
  final frames = <MouthNow>[];
  for (var fi = 0; fi < (dur * fps).floor(); fi++) {
    final t = (fi + 0.5) / fps + 0.02, i = (t / step).round().clamp(0, n - 1); // the lips are there a little before the sound
    var open = soft(raw[0], i) * (0.66 + 0.42 * soft(loud, i));
    for (final (c, r) in shut) {
      if ((t - c).abs() < r * 2.2) open *= 1 - math.exp(-math.pow((t - c) / r, 4));
    }
    frames.add((open: open.clamp(0.0, 1.0), wide: soft(raw[1], i), teeth: soft(raw[2], i), tongue: soft(raw[3], i)));
  }
  // strong syllables: the loudest vowels, not closer than half a second
  final vowels = [
    for (final (k, a, b) in put)
      if ('AEIOUX'.contains(k) || _glide.containsKey(k)) ((a + b) / 2, loud[(((a + b) / 2) / step).round().clamp(0, n - 1)] * (k == 'X' ? 0.6 : 1) * (0.7 + math.min(0.5, (b - a) * 2)))
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  final strong = <double>[];
  for (final (t, v) in vowels) {
    if (v > 0.45 && strong.length < dur * 1.4 && strong.every((s) => (s - t).abs() > 0.5)) strong.add(t);
  }
  return Lips(frames, strong..sort());
}
