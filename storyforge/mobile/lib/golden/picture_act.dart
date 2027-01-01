// Acting for people in pictures: the whole upper body, not only the lips. They
// turn to the one they talk to, look round, lean in, shrug, sink, and breathe;
// the eyes go first, the head follows, plaits come last. What they do comes
// from the mood of the line, its words and its pauses.
import 'dart:math' as math;
import 'dart:typed_data';

import 'lips.dart';
import 'picture_face.dart';
import 'picture_split.dart';

double _s(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// What is special about how somebody moves.
class ActStyle {
  final double size, speed;
  final bool plaits, bird;
  const ActStyle({this.size = 1, this.speed = 1, this.plaits = false, this.bird = false});

  static ActStyle of(String? name, {String body = '', String kind = ''}) {
    if (kind == 'crow') return const ActStyle(size: 0.9, speed: 1.9, bird: true); // birds turn their heads in jerks
    final n = (name ?? '').toLowerCase();
    if (n == 'young grandma') return const ActStyle(size: 0.9, speed: 0.95, plaits: true);
    return switch (body) {
      'grandma' => const ActStyle(size: 0.86, speed: 0.8),
      'murugan' => const ActStyle(size: 1.1, speed: 0.92),
      'bala' => const ActStyle(size: 1.05, speed: 1.05),
      'malli' => const ActStyle(plaits: true),
      _ => const ActStyle(size: 0.9),
    };
  }
}

/// How a body stands: turned to a side, tilted, leaning over, coming closer,
/// shoulders up, chin down (+) or up (-).
class _Pose {
  final double turn, tilt, lean, toward, shrug, chin;
  const _Pose(this.turn, this.tilt, this.lean, this.toward, this.shrug, this.chin);
  List<double> get all => [turn, tilt, lean, toward, shrug, chin];
}

// For somebody whose listener is on the right; the first is how a line begins
// before anything is said, the last how it ends.
const _poses = <String, List<_Pose>>{
  'worried': [_Pose(-.9, -3, -8, 0, .45, .1), _Pose(.9, 3, 8, .4, .1, 0), _Pose(-.85, -3.4, -9, .1, .55, -.1), _Pose(.5, 1.4, 4, .65, .1, .45), _Pose(.85, 4.6, 9, .75, .9, -.2), _Pose(.3, 1.2, 2, .3, .1, .8)],
  'sad': [_Pose(-.35, -3, -4, 0, 0, 1.1), _Pose(.5, -2, 3, .25, 0, .35), _Pose(-.3, 2.4, -3, .1, .2, .9), _Pose(.55, 3.6, 4, .4, .1, .1), _Pose(0, -2.6, 0, .1, 0, .7), _Pose(-.2, -3, -2, 0, 0, 1.3)],
  'angry': [_Pose(.2, 0, -2, 0, .3, .3), _Pose(.8, -1.4, 7, 1, .25, .5), _Pose(.5, 1.8, 9, .8, 0, -.3), _Pose(.95, -2.4, 4, 1.15, .35, .6), _Pose(.3, 1.4, -3, .5, .1, -.4), _Pose(.7, -1, 5, .9, .2, .5)],
  'surprised': [_Pose(.1, 0, 0, 0, 0, .2), _Pose(.75, -1.5, -7, -.7, .8, -.6), _Pose(.9, 3, 6, .8, .3, .1), _Pose(-.5, -2, -5, 0, .4, -.3), _Pose(.7, 3.6, 7, .9, .6, 0), _Pose(.6, 1.6, 3, .5, .2, .2)],
  'smile': [_Pose(.2, 2, 0, 0, 0, .2), _Pose(.8, 4, 6, .5, .15, -.2), _Pose(.2, -3.4, -4, .2, .35, .2), _Pose(.9, 2, 7, .7, 0, .1), _Pose(.4, 5, 3, .4, .4, -.1), _Pose(.6, 3.4, 4, .4, 0, .2)],
  'confused': [_Pose(-.3, -2, 0, 0, 0, 0), _Pose(.7, 5, 5, .4, .2, -.1), _Pose(-.6, -4.4, -6, 0, .3, 0), _Pose(.5, 2, 4, .6, .9, -.2), _Pose(-.2, 4, 0, .2, .4, .4), _Pose(.5, 5.4, 4, .4, .6, -.1)],
  '': [_Pose(.1, -1, -2, 0, 0, .2), _Pose(.75, 2.4, 6, .4, .05, 0), _Pose(.3, -2, -1, .3, .2, .35), _Pose(.85, 1, 7, .65, 0, .1), _Pose(.1, 2.8, 1, .3, .4, -.15), _Pose(.5, 1, 3, .2, 0, .35)],
};

String _mood(String e) => switch (e) {
      'worried' || 'scared' || 'afraid' || 'dazed' => 'worried',
      'sad' || 'crying' => 'sad',
      'angry' => 'angry',
      'surprised' => 'surprised',
      'smile' || 'happy' || 'smug' => 'smile',
      'confused' => 'confused',
      _ => '',
    };

final _no = RegExp(r"\b(no|not|never|don't|can't|won't|nobody|nothing|cannot)\b|இல்ல|வேண்டாம்|தெரியல|முடியாது|மாட்ட", caseSensitive: false);

/// One person's movements through one shot, worked out once.
class Act {
  final List<Float32List> _track;
  final List<(double, _Pose)> _keys;
  final double _phase;
  final bool _shiver;
  Act._(this._track, this._keys, this._phase, this._shiver);

  static const _rate = 60;

  /// [lips] null = listens. [side] is where the other one stands: 1 right, -1 left.
  factory Act.make(double d, int seed, {String expr = '', Lips? lips, double lead = 0, String line = '', double side = 1, ActStyle style = const ActStyle(), List? by}) {
    double rnd(int k) {
      final v = math.sin(seed * 12.9898 + k * 78.233) * 43758.5453;
      return v - v.floorToDouble();
    }

    final mood = _mood(expr), p = _poses[mood]!, keys = <(double, _Pose)>[];
    _Pose how(_Pose q, [double k = 1]) => _Pose(q.turn * side * k, q.tilt * side * k, q.lean * side * k, q.toward * k, q.shrug * k, q.chin * k);
    if (by != null && by.isNotEmpty) {
      // directed by hand: [second, turn, tilt, lean, toward, shoulders, chin], as seen by the viewer
      for (final k in by) {
        final v = [for (final x in k as List) (x as num).toDouble()];
        keys.add((v[0], _Pose(v[1], v[2], v[3], v[4], v[5], v[6])));
      }
    } else if (lips == null || lips.frames.isEmpty) {
      // listening: small shifts now and then, each one rests
      var t = 0.0, k = 1 + (rnd(1) * 3).floor();
      keys.add((0, how(p[k], 0.5)));
      while (true) {
        t += 1.5 + 1.7 * rnd(keys.length * 3);
        if (t > d - 0.5) break;
        k = 1 + (k + (rnd(keys.length * 5) * 2).floor()) % 4;
        keys.add((t, how(p[k], 0.38 + 0.25 * rnd(keys.length * 7))));
      }
    } else {
      final end = lead + lips.frames.length / 30;
      keys.add((0, how(p[0], 0.9)));
      // a thought begins with the voice and after every pause
      final starts = <double>[math.max(0.12, lead - 0.3)];
      var quiet = 0;
      for (var i = 0; i < lips.frames.length; i++) {
        if (lips.frames[i].open < 0.05) {
          quiet++;
        } else {
          final at = lead + i / 30 - 0.2;
          if (quiet >= 5 && at - starts.last > 0.9) starts.add(at);
          quiet = 0;
        }
      }
      // and a long one is not said standing still
      final all = <double>[];
      for (var i = 0; i < starts.length; i++) {
        final next = i + 1 < starts.length ? starts[i + 1] : end;
        all.add(starts[i]);
        var at = starts[i];
        while (next - at > 2.1) {
          final want = at + 1.35 + 0.4 * rnd(all.length * 11);
          var best = want;
          for (final s in lips.strong) {
            if ((lead + s - 0.12 - want).abs() < math.min(0.45, (best == want ? 9 : (best - want).abs()))) best = lead + s - 0.12;
          }
          at = best;
          if (next - at < 0.75) break;
          all.add(at);
        }
      }
      var k = 1;
      for (var i = 0; i < all.length; i++) {
        final last = i == all.length - 1 && all.length > 1;
        // a question ends with the head to one side and the shoulders up
        final q = last && line.trimRight().endsWith('?') ? p[4] : p[i == 0 ? 1 : k];
        keys.add((all[i], how(q, 0.85 + 0.3 * rnd(i * 13 + 2))));
        k = 2 + (k - 2 + 1 + (rnd(i * 17) * 2).floor()) % 3;
      }
      if (_no.hasMatch(line) && d > 1.2) {
        // no: the head says it too, once, on the strongest word
        final at = lead + (lips.strong.isEmpty ? 0.35 : lips.strong[lips.strong.length ~/ 2]) - 0.1;
        final base = keys.lastWhere((x) => x.$1 <= at, orElse: () => keys.first).$2;
        _Pose t(double v) => _Pose(base.turn * 0.4 + v, base.tilt, base.lean, base.toward, base.shrug, base.chin);
        keys.removeWhere((x) => x.$1 > at - 0.15 && x.$1 < at + 0.8);
        keys.addAll([(at, t(-.6)), (at + 0.24, t(.6)), (at + 0.48, t(-.35)), (at + 0.72, base)]);
        keys.sort((a, b) => a.$1.compareTo(b.$1));
      }
      if (d - end > 0.35) keys.add((end + 0.08, how(p[5])));
    }

    // springs carry the body from pose to pose
    const om = [6.4, 5.4, 4.2, 4.0, 7.0, 6.2], ze = [.82, .76, .88, 1.0, .85, .85];
    final n = (d * _rate).ceil() + 3, at = List.of(keys.first.$2.all), soft = List.of(at), v = List.filled(6, 0.0), track = <Float32List>[];
    var next = 1, want = at.toList(), sw = 0.0, sv = 0.0, lx = 0.0, lv = 0.0, caw = 0.0;
    const sub = 4, h = 1 / (_rate * sub);
    for (var i = 0; i < n; i++) {
      for (var z = 0; z < sub; z++) {
        final t = (i + z / sub) / _rate;
        while (next < keys.length && keys[next].$1 <= t + 0.15) {
          want = keys[next++].$2.all;
        }
        for (var j = 0; j < 6; j++) {
          soft[j] += (want[j] - soft[j]) * 9 * style.speed * h;
          final o = om[j] * style.speed;
          v[j] += (o * o * (soft[j] - at[j]) - 2 * ze[j] * o * v[j]) * h;
          at[j] += v[j] * h;
        }
        // plaits hang from the head and come after it
        final x = at[0] * 11 + at[1] * 1.6 + at[2] * 1.3, xv = i == 0 && z == 0 ? 0.0 : (x - lx) / h, xa = i == 0 ? 0.0 : (xv - lv) / h;
        lx = x;
        lv = xv;
        sv += (-49 * sw - 2.8 * sv - xa.clamp(-900.0, 900.0) * 0.9) * h;
        sw += sv * h;
      }
      if (style.bird && lips != null) {
        // its beak stays shut in a picture, so the whole head caws
        final now = lips.at(i / _rate - lead, 30).open;
        caw += (now - caw) * 0.35;
      }
      track.add(Float32List.fromList([at[0], at[1], at[2], at[3], at[4], at[5] - caw * 2.2, sw]));
    }
    return Act._(track, keys, rnd(40) * 6, mood == 'worried' || mood == 'sad');
  }

  Float32List _at(double t) => _track[(t * _rate).round().clamp(0, _track.length - 1)];

  /// Where the eyes are ahead of the head: -1 to 1.
  double eyes(double t) {
    var w = _keys.first.$2;
    for (final k in _keys) {
      if (k.$1 <= t + 0.28) w = k.$2;
    }
    return (w.turn - _at(t)[0]).clamp(-1.0, 1.0) * 0.55 + _at(t)[0] * 0.45;
  }

  double turn(double t) => _at(t)[0];
  double shrug(double t) => _at(t)[4];
  double chin(double t) => _at(t)[5];

  /// Chest up and down; fear breathes faster.
  double breath(double t) => 0.5 + 0.5 * math.sin(t * (_shiver ? 3.1 : 2.1) + _phase) + (_shiver ? 0.10 * math.sin(t * 9 + _phase) * _s(0.2, 0.9, math.sin(t * 0.9 + _phase)) : 0);
}

/// Where the parts of a body are in a picture, measured on the cut-out.
/// Inside it is counted as on a drawing of Malli 720 points high: the eyes at
/// 282, the chin at 421, half a head is 202 wide.
class PicBody {
  final double cx, eyeY, chinY, half; // in the picture
  final double left, right; // as far as this body reaches
  final double foot; // below this nothing moves
  PicBody(this.cx, this.eyeY, this.chinY, this.half, this.left, this.right, this.foot);

  static PicBody measure(Uint8List mask, int w, int h, PicFace? f) {
    double px(int i) => (i + 0.5) / maskNx * w;
    double py(int j) => (j + 0.5) / maskNy * h;
    bool on(int i, int j) => i >= 0 && j >= 0 && i < maskNx && j < maskNy && mask[j * maskNx + i] > 110;
    (int, int)? run(int i, int j) {
      if (!on(i, j)) return null;
      var a = i, b = i;
      while (on(a - 1, j)) {
        a--;
      }
      while (on(b + 1, j)) {
        b++;
      }
      return (a, b);
    }

    var low = 0;
    for (var i = 0; i < mask.length; i++) {
      if (mask[i] > 110) low = i ~/ maskNx;
    }
    if (f != null) {
      final r = run((f.midX / w * maskNx).floor(), (f.eyeY / h * maskNy).floor());
      var half = f.size * 1.5;
      if (r != null) half = ((px(r.$2) - px(r.$1)) / 2).clamp(f.size * 1.05, f.size * 2.1);
      return PicBody(f.midX, f.eyeY, f.chin, half, f.midX - half * 2.6, f.midX + half * 2.6, py(low));
    }
    // no face (a bird): the head is the top of the body
    var top = maskNy, n = 0, sx = 0.0;
    for (var i = 0; i < mask.length && top == maskNy; i++) {
      if (mask[i] > 110) top = i ~/ maskNx;
    }
    if (top == maskNy) return PicBody(w / 2, h * 0.3, h * 0.5, w * 0.1, 0, w.toDouble(), h.toDouble());
    final tall = math.max(6, low - top);
    for (var j = top; j < top + tall * 0.3; j++) {
      for (var i = 0; i < maskNx; i++) {
        if (on(i, j)) {
          sx += px(i);
          n++;
        }
      }
    }
    final cx = n == 0 ? w / 2 : sx / n, eye = top + (tall * 0.15).round(), r = run((cx / w * maskNx).floor(), eye);
    final half = r == null ? h * 0.1 : math.max(h * 0.03, (px(r.$2) - px(r.$1)) / 2);
    return PicBody(cx, py(eye), py(top + (tall * 0.27).round()), half * 1.1, 0, w.toDouble(), py(low));
  }

  /// Where [act] takes the point ([x], [y]) at [t].
  (double, double) move(double x, double y, Act act, double t, ActStyle style, {double calm = 1}) {
    final m = act._at(t), k = style.size * calm, kx = half / 202, ky = (chinY - eyeY) / 139;
    final u = (x - cx) / kx, v = 282 + (y - eyeY) / ky; // on the drawing
    final ax = u.abs(), head = 1 - _s(425, 530, v), br = act.breath(t) * (0.5 + 0.5 * calm);
    // the head goes as one piece; only a trace more in its middle, so that no
    // face is stretched like in a curved mirror
    final q = (u / 200).clamp(-1.0, 1.0), round = (1 - q * q) * (1 - _s(330, 455, v) * 0.6);
    var px = u + head * m[0] * k * (12 + (style.bird ? 5 : 3.5) * round), py = v + head * m[5] * k * (6 + 2 * round) * (v > 120 ? 1 : math.max(0, v / 120));
    final a = m[1] * k * math.pi / 180 * head, ry = py - 475;
    (px, py) = (px * math.cos(a) - ry * math.sin(a), 475 + px * math.sin(a) + ry * math.cos(a));
    if (style.plaits) {
      final side = _s(62, 98, ax) * (1 - _s(165, 205, ax));
      px += m[6] * k * 0.55 * side * _s(395, 690, v) * (1 - _s(760, 860, v));
      px += m[0] * k * 6 * side * _s(425, 470, v) * (1 - _s(470, 640, v));
    }
    // shoulders, and the breath in them
    final sh = math.exp(-math.pow((v - 520) / 95, 2)) * _s(70, 190, ax), chest = math.exp(-math.pow((v - 565) / 110, 2));
    py -= m[4] * k * 13 * sh;
    px -= u.sign * m[4] * k * 5 * sh;
    py -= br * (3.2 * chest + 1.6 * head);
    px += u * 0.007 * br * math.exp(-math.pow((v - 600) / 110, 2));
    // it leans from the waist, or from the feet of a small figure
    final root = math.min(800.0, 282 + (foot - eyeY) / ky), up = ((root - v) / math.max(120, root - 470)).clamp(0.0, 1.3);
    px += m[2] * k * 1.25 * up;
    py += m[2] * k * 0.016 * u * (1 - head * 0.6) * _s(740, 520, v);
    return (cx + px * kx, eyeY + (py - 282) * ky);
  }
}
