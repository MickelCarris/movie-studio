// An episode = shot list + voice lines + sound plan. This file places the
// shots on the timeline (each talking shot lasts as long as its voice line),
// works out mouth movement from the voice, and mixes the soundtrack.
import 'dart:math' as math;
import 'dart:typed_data';

import 'audio.dart';
import 'score_scary.dart';
import 'cast.dart';
import 'lips.dart';
import 'scenes.dart';

class Episode {
  final String title;
  final List<Shot> shots;
  final List<Map<String, Object>> sound; // sound plan (see SoundMixer)
  final CastBook cast;
  Episode(this.title, this.shots, this.sound, {CastBook? cast}) : cast = cast ?? CastBook.builtIn();
  Map<String, String> get voiceFx => cast.voiceFx; // speaker -> 'tree' | 'room'

  /// Problems that would stop a render (unknown shot types, places, sounds).
  List<String> check() {
    final out = <String>[];
    final ids = <String>{};
    for (final s in shots) {
      if (!ids.add(s.id)) out.add('Shot ${s.id} is listed twice');
      if (!sceneKinds.contains(s.kind)) out.add('Shot ${s.id}: unknown type "${s.kind}"');
      if (!s.talks && (s.dur == null || s.dur! <= 0)) out.add('Shot ${s.id} needs a length');
    }
    for (final e in sound) {
      final fx = e['fx'] as String?;
      if (fx != null && !soundNames.contains(fx)) out.add('Unknown sound "$fx"');
      for (final k in ['shot', 'to']) {
        final v = e[k] as String?;
        if (v != null && !ids.contains(v)) out.add('Sound refers to missing shot $v');
      }
      for (final l in (e['layers'] as List?) ?? const []) {
        final f = (l as Map)['fx'] as String?;
        if (f != null && !soundNames.contains(f)) out.add('Unknown sound "$f"');
      }
    }
    return out;
  }
}

/// Mouth openness per video frame, from the loudness of the voice line.
/// Shots [from]..[to] (inclusive) of [ep] as their own episode, for a Short:
/// sounds that belong to other shots are left out, and a sound that ran past
/// the end now stops at the last kept shot.
Episode cutForShort(Episode ep, int from, int to) {
  final keep = ep.shots.sublist(from, to + 1);
  final ids = {for (final s in keep) s.id};
  final order = {for (var i = 0; i < ep.shots.length; i++) ep.shots[i].id: i};
  final sound = <Map<String, Object>>[];
  for (final e in ep.sound) {
    final at = e['shot'] as String?;
    final till = e['to'] as String?;
    if (at == null) {
      sound.add(e);
      continue;
    }
    final a = order[at] ?? -1, b = till == null ? a : (order[till] ?? a);
    if (b < from || a > to) continue; // wholly outside the Short
    final m = Map<String, Object>.of(e);
    if (!ids.contains(at)) m['shot'] = keep.first.id; // started before: begins with the Short
    if (till != null && !ids.contains(till)) m['to'] = keep.last.id;
    sound.add(m);
  }
  return Episode(ep.title, keep, sound, cast: ep.cast);
}

/// The mouth opens quickly on a sound and closes a little slower, so it never
/// jumps. The lip shape of each frame (round for "oo", wide for "ee") is
/// worked out from the same voice and kept in [mouthShapes].
List<double> mouthEnvelope(Wav w) {
  final hop = w.rate ~/ fps;
  final n = w.data.length ~/ hop;
  if (n == 0) return const [];
  final rms = List<double>.filled(n, 0), zcr = List<double>.filled(n, 0), low = List<double>.filled(n, 0);
  // one-pole low-pass near 800 Hz: voice energy kept there means rounded lips
  final a = math.exp(-2 * math.pi * 800 / w.rate);
  var lp = 0.0;
  for (var i = 0; i < n; i++) {
    var s = 0.0, sl = 0.0, z = 0;
    for (var j = i * hop; j < (i + 1) * hop; j++) {
      final x = w.data[j];
      lp = a * lp + (1 - a) * x;
      s += x * x;
      sl += lp * lp;
      if (j > 0 && (x >= 0) != (w.data[j - 1] >= 0)) z++;
    }
    rms[i] = math.sqrt(s / hop);
    low[i] = s > 1e-12 ? math.sqrt(sl / s) : 0;
    zcr[i] = z / hop;
  }
  final sorted = [...rms]..sort();
  final mx = sorted[(sorted.length * 0.95).floor().clamp(0, sorted.length - 1)] + 1e-9;
  final open = List<double>.filled(n, 0), wide = List<double>.filled(n, 0), round = List<double>.filled(n, 0);
  var v = 0.0, vw = 0.0, vr = 0.0;
  for (var i = 0; i < n; i++) {
    final target = (rms[i] / mx).clamp(0.0, 1.15);
    v += (target - v) * (target > v ? 0.6 : 0.35);
    open[i] = v.clamp(0.0, 1.0);
    final talking = target > 0.12;
    final tw = talking ? ((zcr[i] - 0.05) / 0.12).clamp(0.0, 1.0) : 0.0;
    final tr = talking ? (((low[i] - 0.72) / 0.2).clamp(0.0, 1.0) * (1 - tw)) : 0.0;
    vw += (tw - vw) * 0.4;
    vr += (tr - vr) * 0.4;
    wide[i] = vw;
    round[i] = vr;
  }
  mouthShapes[open] = (wide, round);
  return open;
}

/// The mouth of a voice line: lip shapes from the words when they can be found
/// in the voice, else from its loudness.
List<double> mouthOf(Wav w, String line) {
  final had = _heard[w];
  if (had != null && had.$1 == line) return had.$2;
  final lips = lipsFor(w, line, fps);
  final List<double> env;
  if (lips == null || lips.frames.isEmpty) {
    env = mouthEnvelope(w);
  } else {
    env = [for (final m in lips.frames) (m.open / 0.9).clamp(0.0, 1.0)];
    mouthShapes[env] = (
      [for (final m in lips.frames) ((m.wide - 1) / 0.08).clamp(0.0, 1.0)],
      [for (final m in lips.frames) ((1 - m.wide) / 0.34).clamp(0.0, 1.0)],
    );
    _lips[env] = lips;
  }
  _heard[w] = (line, env);
  return env;
}

final _heard = Expando<(String, List<double>)>();
final _lips = Expando<Lips>();

/// The full lips of a mouth made by [mouthOf]; without words, from its openness.
Lips lipsOf(List<double> env) => _lips[env] ??= () {
      final sh = mouthShapes[env];
      return Lips([
        for (var i = 0; i < env.length; i++)
          (open: env[i] * 0.72, wide: 1 + 0.08 * (sh?.$1[i] ?? 0) - 0.3 * (sh?.$2[i] ?? 0), teeth: 0.55, tongue: 0.2),
      ], const []);
    }();

/// Reads the lips of all lines, letting the phone breathe in between.
Future<void> readLips(List<Shot> shots, Map<String, Wav> voices) async {
  for (final s in shots) {
    final w = voices[s.id];
    if (!s.talks || w == null) continue;
    mouthOf(w, s.line!);
    await Future<void>.delayed(Duration.zero);
  }
}

/// Lip shape lists for each mouth envelope (same list object as the key).
final Map<List<double>, (List<double>, List<double>)> mouthShapes = Map.identity();

class Timeline {
  final List<Planned> shots;
  final double total;
  Timeline(this.shots, this.total);
  Planned byId(String id) => shots.firstWhere((s) => s.id == id,
      orElse: () => throw ArgumentError('No shot $id'));
  Planned at(double t) {
    for (final s in shots) {
      if (s.t0 <= t && t < s.t0 + s.d + 1e-9) return s;
    }
    return shots.last;
  }
}

/// Places the shots: talking shots last for the voice line plus a short pause.
Timeline planTimeline(List<Shot> shots, Map<String, Wav> voices) {
  final out = <Planned>[];
  var t = 0.0;
  for (final s in shots) {
    double d;
    double lead = 0;
    List<double>? env;
    if (s.talks) {
      final w = voices[s.id];
      if (w == null) throw StateError('Voice for shot ${s.id} is missing');
      lead = 0.25;
      d = w.seconds + lead + (s.speaker == 'Narrator' ? 0.75 : 0.4) +
          ((s.ex['hold'] as num?)?.toDouble() ?? 0) +
          ((s.ex['tail'] as num?)?.toDouble() ?? 0);
      env = mouthOf(w, s.line!);
    } else {
      d = s.dur!;
    }
    out.add(Planned(s, t, d, lead, env));
    t += d;
  }
  return Timeline(out, t);
}

/// Evaluates small timing formulas from the sound plan: 1.5, "d*0.6",
/// "d-1.0", "lead+0.1" (d = shot length, lead = pause before the voice).
double evalTime(Object? v, Planned s) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  final str = v.toString().replaceAll(' ', '');
  final terms = RegExp(r'([+-]?)([^+-]+)').allMatches(str);
  var total = 0.0;
  for (final m in terms) {
    final sign = m.group(1) == '-' ? -1.0 : 1.0;
    var prod = 1.0;
    for (final f in m.group(2)!.split('*')) {
      prod *= switch (f) {
        'd' => s.d,
        'lead' => s.lead,
        _ => double.tryParse(f) ?? (throw FormatException('Bad time "$v"')),
      };
    }
    total += sign * prod;
  }
  return total;
}

/// Mixes voices, sound effects and eerie music, like the approved Episode 1.
class SoundMixer {
  final Timeline tl;
  final Sfx fx;
  late final int n;
  late final Float64List vo, out, mus;
  SoundMixer(this.tl, {int seed = 1}) : fx = Sfx(seed) {
    n = ((tl.total + 0.5) * sr).floor();
    vo = Float64List(n);
    out = Float64List(n);
    mus = Float64List(n);
  }

  void _put(Float64List buf, double t, Float64List x, double g) => addAt(buf, x, (t * sr).floor(), g);

  void voices(Map<String, Wav> lines, Map<String, String> voiceFx) {
    for (final s in tl.shots) {
      if (!s.shot.talks) continue;
      final w = lines[s.id];
      if (w == null) continue;
      var a = Float64List.fromList(toRate(w));
      var ss = 0.0;
      for (final v in a) {
        ss += v * v;
      }
      final k = 0.08 / (math.sqrt(ss / math.max(1, a.length)) + 1e-9);
      for (var i = 0; i < a.length; i++) {
        a[i] *= k;
      }
      final eff = voiceFx[s.shot.speaker];
      if (eff == 'tree') {
        a = fx.treeFx(a);
      } else if (eff == 'room') {
        a = fx.reverb(a, 1.0, 0.12);
      }
      _put(vo, s.t0 + s.lead, a, 1);
    }
  }

  Map<String, num> _args(Map<String, Object> e) =>
      Map<String, num>.from((e['args'] as Map?)?.cast<String, num>() ?? const {});

  double _g(Map e) => (e['g'] as num?)?.toDouble() ?? 1.0;

  void apply(List<Map<String, Object>> plan) {
    for (final e in plan) {
      final type = e['type'] as String;
      final s = tl.byId(e['shot'] as String);
      switch (type) {
        case 'amb': // background sound across shots
          final to = tl.byId((e['to'] as String?) ?? s.id);
          final d = to.t0 + to.d - s.t0;
          _put(out, s.t0, fx.make(e['fx'] as String, d, _args(e)), _g(e));
        case 'at': // one sound at a moment in a shot
          final d = e.containsKey('d') ? evalTime(e['d'], s) : 1.0;
          _put(out, s.t0 + evalTime(e['dt'], s), fx.make(e['fx'] as String, d, _args(e)), _g(e));
        case 'every': // footsteps etc.
          final step = (e['step'] as num).toDouble();
          final frac = (e['frac'] as num?)?.toDouble() ?? 1.0;
          final skip = (e['skip'] as num?)?.toInt() ?? 1;
          final off = (e['off'] as num?)?.toDouble() ?? 0;
          final count = (s.d * frac / step).floor();
          for (var k = 0; k < count; k += skip) {
            _put(out, s.t0 + k * step + off, fx.make(e['fx'] as String, 1.0, _args(e)), _g(e));
          }
        case 'cue': // music layers across shots
          final to = tl.byId((e['to'] as String?) ?? s.id);
          final t0 = s.t0 + ((e['da'] as num?)?.toDouble() ?? 0);
          final d = to.t0 + to.d - s.t0 + ((e['db'] as num?)?.toDouble() ?? 0) -
              ((e['da'] as num?)?.toDouble() ?? 0);
          for (final l in (e['layers'] as List).cast<Map>()) {
            final lm = Map<String, Object>.from(l);
            _put(mus, t0, fx.fade(fx.make(lm['fx'] as String, d, _args(lm)), 1.2, 1.5), _g(lm));
          }
        case 'scary': // the scary score: it knows when the frights come
          final to = tl.byId((e['to'] as String?) ?? s.id), end = to.t0 + to.d;
          final frights = <double>[];
          for (final h in plan) {
            if (h['type'] != 'hit' && !(h['type'] == 'at' && h['fx'] == 'sting')) continue;
            final hs = tl.byId(h['shot'] as String), t = hs.t0 + evalTime(h['dt'], hs);
            if (t >= s.t0 && t < end) frights.add(t - s.t0);
          }
          _put(mus, s.t0, scaryScore(end - s.t0, key: (e['key'] as num?)?.toInt() ?? 0, frights: frights,
              soft: e['soft'] == 1, chase: e['chase'] == 1), _g(e));
        case 'hit':
          _put(mus, s.t0 + evalTime(e['dt'], s), fx.hit(), _g(e));
        case 'riser': // rises to the moment dt
          final d = (e['d'] as num?)?.toDouble() ?? 2.5;
          _put(mus, s.t0 + evalTime(e['dt'], s) - d, fx.riser(d), _g(e));
        default:
          throw ArgumentError('Unknown sound plan entry "$type"');
      }
    }
  }

  /// Final mix: effects and music duck under the voices; peak 0.9.
  Float64List mix() {
    final e = movingAvgAbs(vo, (0.15 * sr).floor());
    final m = Float64List(n);
    var peak = 0.0;
    for (var i = 0; i < n; i++) {
      final v = (e[i] / 0.05).clamp(0.0, 1.0);
      final x = vo[i] + out[i] * 0.55 * (1 - 0.5 * v) + mus[i] * 0.5 * (1 - 0.55 * v);
      m[i] = x;
      if (x.abs() > peak) peak = x.abs();
    }
    final k = 0.9 / (peak + 1e-9);
    for (var i = 0; i < n; i++) {
      m[i] *= k;
    }
    return m;
  }
}

Float64List mixEpisode(Episode ep, Timeline tl, Map<String, Wav> lines, {int seed = 1}) {
  final m = SoundMixer(tl, seed: seed)
    ..voices(lines, ep.voiceFx)
    ..apply(ep.sound);
  return m.mix();
}
