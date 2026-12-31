// Every shot type of the approved Episode 1 (render.py), as reusable scenes.
// A shot is a kind + its options; the same kinds are used for new episodes.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'arms.dart' show talkingHand;
import 'art.dart';
import 'bgs.dart';
import 'cast.dart';
import 'cx.dart';
import 'episode.dart' show mouthShapes;
import 'places4.dart' show shopCounter, softShadow;
import 'real.dart';
import 'motion.dart';
import 'nature.dart' show stoneWall;
import 'pictures.dart' show PictureReel, paintPictureShot;
import 'props.dart';
import 'pyrandom.dart';
import 'seen_in.dart';
import 'scenes_more.dart';
import 'scenes4.dart' show bentArm;
import 'scenes6.dart' show scenes6Kinds, applyCamera;
import 'scenes7.dart' show scenes7Kinds;
import 'stage.dart' show paintDark, paintDread, paintFog, paintRain;
import 'scenes5.dart' show scenes5Kinds, giveThings, handedThing;

const int vw = 1280, vh = 720, fps = 30;

class Shot {
  final String id, kind;
  final double? dur; // seconds for silent shots
  final String? speaker, line;
  final Map<String, Object> ex;
  const Shot(this.id, this.kind, {this.dur, this.speaker, this.line, this.ex = const {}});
  bool get talks => line != null && line!.isNotEmpty;

  Map<String, Object?> toJson() =>
      {'id': id, 'kind': kind, 'dur': dur, 'speaker': speaker, 'line': line, 'ex': ex};
  static Shot fromJson(Map<String, dynamic> j) => Shot(j['id'] as String, j['kind'] as String,
      dur: (j['dur'] as num?)?.toDouble(),
      speaker: j['speaker'] as String?,
      line: j['line'] as String?,
      ex: Map<String, Object>.from((j['ex'] as Map?) ?? const {}));
}

/// A shot placed on the timeline (duration from its voice line, mouth envelope).
class Planned {
  final Shot shot;
  final double t0, d, lead;
  final List<double>? env; // mouth openness per frame of the voice line
  Planned(this.shot, this.t0, this.d, this.lead, this.env);
  String get id => shot.id;
  String get kind => shot.kind;
  Map<String, Object> get ex => shot.ex;
  double num_(String k, [double def = 0]) => (ex[k] as num?)?.toDouble() ?? def;
  bool flag(String k) {
    final v = ex[k];
    return v != null && v != 0 && v != false && v != '';
  }
}

const _exprDefault = {'Malli': 'surprised', 'Bala': 'surprised', 'Grandma': 'worried', 'Murugan': 'angry'};
const _who = {'Malli': 'malli', 'Bala': 'bala', 'Grandma': 'grandma', 'Murugan': 'murugan'};

double blinkAt(double t, [int seed = 0]) {
  // nobody blinks by the clock: every pause is different, some blinks come twice,
  // the lids fall fast and open more slowly
  double rnd(int k) {
    final v = math.sin(k * 91.7 + seed * 37.3) * 43758.5453;
    return v - v.floorToDouble();
  }

  const slot = 3.4;
  final k = (t / slot).floor();
  double one(double at) {
    final q = t - at;
    if (q < 0 || q > 0.26) return 0;
    return q < 0.08 ? q / 0.08 : q < 0.12 ? 1 : 1 - (q - 0.12) / 0.14;
  }

  final at = (k + 0.12 + 0.6 * rnd(k)) * slot;
  return math.max(one(at), rnd(k + 500) < 0.22 ? one(at + 0.36) : 0);
}

double mouthAt(Planned s, double t) {
  final env = s.env;
  mouthWide = 0;
  mouthRound = 0;
  if (env == null) return 0;
  final i = ((t - s.lead) * fps).truncate();
  if (i < 0 || i >= env.length) return 0;
  final sh = mouthShapes[env];
  if (sh != null) {
    mouthWide = sh.$1[i];
    mouthRound = sh.$2[i];
  }
  return env[i];
}

/// Places a scene needs: name -> needs blurred copy.
Set<(String, bool)> placesFor(Shot s) {
  final out = <(String, bool)>{};
  final bg = s.ex['bg'] as String?;
  switch (s.kind) {
    case 'cu':
      out.add((bg ?? 'forest', true));
    case 'village_night':
      out.add(('village_night', false));
    case 'forest_walk' || 'forest_kneel' || 'crow_land':
      out.add(('forest', false));
    case 'lane_run':
      out.add(('lane', false));
    case 'kitchen_stir':
      out.add((s.ex['day'] != null ? 'kitchen_day' : 'kitchen', false));
    case 'bury' || 'window_open' || 'crow_sill' || 'plant_kneel':
      out.add(('bedroom', false));
    case 'leaf_fall' || 'leaf_glasses':
      out.add(('square', true));
    case 'square_tree' || 'tree_sway' || 'tree_cu':
      out.add((s.ex['eve'] != null ? 'square_eve' : 'square', false));
    case 'square_leaves':
      out.add((s.ex['eve'] != null ? 'square_eve' : 'square', false));
    case 'crow_wall':
      out.add(('square', false));
    case 'grandma_door':
      out.add(('kitchen_day', false));
    case 'walk_tree' || 'lights_rise' || 'tree_eye':
      out.add(('square_eve', false));
    case 'establish' || 'walk':
      out.add(((s.ex['place'] as String?) ?? 'square', false));
    case 'prop_move':
      out.add(((s.ex['place'] as String?) ?? 'square', false));
    case 'prop_cu':
      out.add((bg ?? 'square', true));
    default:
      out.addAll(placesForMore(s));
  }
  return out;
}

/// Known kinds (for checking a shot list before rendering).
const sceneKinds = {
  ...moreSceneKinds,
  ...scenes5Kinds,
  ...scenes6Kinds,
  ...scenes7Kinds,
  'stage',
  'cu', 'establish', 'walk', 'prop_cu', 'prop_move', 'well_cu', 'village_night', 'forest_walk', 'forest_kneel', 'crow_land', 'stone_cu',
  'seed_cu', 'lane_run', 'pot_cu', 'kitchen_stir', 'photo_cu', 'bury', 'window_open',
  'crow_sill', 'plant_kneel', 'soil_cu', 'square_tree', 'tree_sway', 'tree_cu', 'leaf_fall',
  'square_leaves', 'leaf_glasses', 'crow_wall', 'photo_up', 'photo_full', 'anklet_cu',
  'grandma_door', 'walk_tree', 'lights_rise', 'sky_eye', 'tree_eye',
};

class GoldenCharacterRef {
  final String name, kind;
  final CharLook look;
  const GoldenCharacterRef(this.name, this.kind, this.look);
}

class PlaceImages {
  final Map<String, ui.Image> m;
  final PictureReel reel = PictureReel(); // shots that are pictures
  PlaceImages(this.m);
  ui.Image get(String name, bool blur) {
    final i = m['$name|$blur'];
    if (i == null) throw StateError('place $name (blur=$blur) not loaded');
    return i;
  }
}

CharLook? _lookOf(CastBook? cast, String? name) {
  if (name == null) return null;
  final ch = cast?.byName(name);
  if (ch != null && ch.kind == 'person') return ch.look;
  return const {'Malli': CharLook.malli, 'Bala': CharLook.bala, 'Grandma': CharLook.grandma, 'Murugan': CharLook.murugan}[name];
}

Aff _view(double z, double cx, double cy) =>
    Aff.identity.translate(640, 360).scale(z, z).translate(-cx, -cy);

void _blank(ui.Canvas cv, C3 k) =>
    cv.drawRect(const ui.Rect.fromLTWH(0, 0, 1280, 720), ui.Paint()..color = col(k.r, k.g, k.b));

void _fog(Cx c, double t, {C3 k = const C3(0.8, 0.85, 1), double a = 0.12, double y = 560}) {
  for (var i = 0; i < 6; i++) {
    final x = ((i * 260 + t * 25 * (1 + (i % 3) * 0.3)) % 1700) - 200;
    glow(c, x, y + (i % 3) * 40, 260, k, a);
  }
}

// Decorative random positions (stones, bubbles, sparks...): fixed per index.
final _rngCache = <int, List<double>>{};
List<double> _r(int seed, int n) {
  final hit = _rngCache[seed];
  if (hit != null && hit.length >= n) return hit;
  final r = PyRandom(seed * 7919 + 101);
  final v = List<double>.generate(n, (_) => r.random());
  _rngCache[seed] = v;
  return v;
}

double _u(double r, double a, double b) => a + (b - a) * r;

void _photo(Cx c) {
  rgb(c, const C3(0.35, 0.2, 0.08));
  c.rectangle(-150, -380, 300, 380);
  c.fill();
  c.save();
  c.rectangle(-125, -355, 250, 330);
  c.clip();
  rgb(c, const C3(0.82, 0.72, 0.55));
  c.paint();
  tree2(c, 40, -40, 120, 0.0, glowa: 0.3);
  person(c, 'malli', -50, -35, 230, t: 0, expr: 'smile', blink: 0);
  c.setRgba(0.55, 0.4, 0.25, 0.5);
  c.paint();
  final g = RadialGradient(0, -190, 60, 0, -190, 230)
    ..stopRgba(0, 0, 0, 0, 0)
    ..stopRgba(1, 0.25, 0.15, 0.05, 0.6);
  c.setSource(g);
  c.paint();
  c.restore();
}

/// Places with a roof over them.
const indoors = {'kitchen', 'kitchen_day', 'bedroom', 'bedroom_day', 'shop', 'murugan_room', 'malli_night', 'tree_world'};

/// Paints frame [t] of shot [s]. Clothes and hair follow the frames before it, so
/// a picture from the middle of a shot first runs through the moments before.
void paintScene(ui.Canvas cv, Planned s, double t, PlaceImages pl, [CastBook? cast]) {
  if (pl.reel.of(s.shot) case final p?) return paintPictureShot(cv, s, t, p, cast);
  if (enterFrame(s, t)) {
    for (final q in runUp(t)) {
      enterFrame(s, q);
      final rec = ui.PictureRecorder();
      _paintFrame(ui.Canvas(rec), s, q, pl, cast);
      rec.endRecording().dispose();
    }
    enterFrame(s, t);
  }
  try {
    _paintFrame(cv, s, t, pl, cast);
  } finally {
    leaveFrame();
  }
}

/// Paints frame [t] (seconds into the shot) of shot [s] on [cv] (1280x720).
void _paintFrame(ui.Canvas cv, Planned s, double t, PlaceImages pl, [CastBook? cast]) {
  final place = (s.ex['place'] ?? s.ex['bg']) as String?;
  figureLight = place == null ? null : lightFor(place);
  figureShadow = !const {'cheer', 'faint_any', 'memory_bubble'}.contains(s.kind);
  final gone = s.ex['noShadow'];
  shadowGone = gone is! List ? const {} : {for (final n in gone) if (cast?.byName('$n') case final ch?) ch.look};
  airTime = s.t0 + t; // the clouds go on moving from shot to shot
  final cam = s.ex['cam'] as String?;
  cv.save();
  if (cam != null) applyCamera(cv, cam, t, s.d);
  try {
    _paintScene(cv, s, t, pl, cast);
    // the weather of the scene goes on over every shot of it
    if (s.ex['weather'] == 'rain') {
      // it rains outside, not in the kitchen: there only the light turns grey
      indoors.contains(place) ? cv.drawRect(const ui.Rect.fromLTWH(-200, -200, 1680, 1120), ui.Paint()..color = const ui.Color(0x2A1A2A44)) : paintRain(cv, s.t0 + t, 1);
    }
    if (s.ex['weather'] == 'dark') paintDark(cv, 0.8);
    if (s.ex['weather'] == 'fog') paintFog(cv, s.t0 + t, 1);
    // a moment with its own gloom is dark enough
    final gloomy = s.kind == 'stage' && (((s.ex['stage'] as Map)['fx'] as List?) ?? const []).any((f) => (f as Map)['what'] == 'gloom');
    if (s.ex['dread'] != null && !gloomy) paintDread(cv, s.t0 + t, t / s.d);
  } finally {
    figureLight = null;
    figureShadow = true;
    shadowGone = const {};
    cv.restore();
  }
}

/// Somebody comes straight at us out of the depth of the place, a companion beside them.
void _comeNear(ui.Canvas cv, Planned s, double t, PlaceImages pl, CastBook? cast, String place, bool run) {
  final d = s.d, p = (t / d).clamp(0.0, 1.0), ex = s.ex;
  // walkers come to a soft stand before us, runners run on past the camera
  const soft = 0.25;
  double way(double p) => run ? p : (p < 1 - soft ? p : 1 - soft + (p - 1 + soft) - (p - 1 + soft) * (p - 1 + soft) / (2 * soft)) / (1 - soft / 2);
  final live = run ? 1.0 : ((1 - p) / soft).clamp(0.0, 1.0);
  final z = 1.0 + 0.10 * p, cv0 = 400 + 30 * p, shake = run ? 1.0 : 0.35;
  // the camera walks backwards before them
  final cx = 640 + 5 * shake * math.sin(t * 4.3), cy = cv0 + 4 * shake * math.sin(t * 8.6);
  drawPlace(cv, pl.get(place, false), z, cx, cy);
  final c = Cx(cv, _view(z, cx, cy));
  if (ex['tree'] case final num size) {
    tree2(c, 640, 560, size * 1.15, t, sway: math.sin(t * 1.1) * 0.2);
    glow(c, 640, 330, 300, const C3(1, 0.8, 0.3), 0.25 + 0.1 * math.sin(t * 2));
  }
  final who = [if (ex['with'] is String) ex['with'] as String, (ex['who'] as String?) ?? 'Malli'];
  for (final (i, name) in who.indexed) {
    final lk = _lookOf(cast, name) ?? CharLook.malli;
    if (lk.creature != null) continue;
    final last = i == who.length - 1, behind = last ? 0.0 : 0.16;
    final far0 = run ? 2.3 : 2.0, dist = far0 - (far0 - 1) * way(p) + behind;
    final near = (run ? 640.0 : 455.0) * (lk.body == 'bala' || lk.body == 'malli' ? 0.92 : 1.0), h = near / dist;
    final y = 490 + (run ? 420 : 205) / dist, x = 640 + (who.length == 1 ? 0 : last ? 0.24 : -0.24) * (run ? 640 : 455) / dist;
    // the shadow stays on the ground, smaller while a runner is in the air
    softShadow(c, x + h * 0.03, y - h * 0.004, h * 0.17, h * 0.028, 0.42);
    personToward(cv, lk.body, 640 + (x - cx) * z, 360 + (y - cy) * z, h * z,
        phase: way(p) * d * (run ? 1.4 : lk.body == 'grandma' ? 0.9 : 1.2) + (last ? 0 : 0.37),
        run: run, live: live, charLook: lk, t: t, blink: blinkAt(t, i + 1), mouth: run ? 0.25 + 0.15 * math.sin(t * 9 + i) : 0,
        expr: (ex['expr'] as String?) ?? (ex['dread'] != null || s.flag('away') && run ? 'worried' : 'smile'));
  }
}

void _paintScene(ui.Canvas cv, Planned s, double t, PlaceImages pl, [CastBook? cast]) {
  final k = s.kind;
  final d = s.d, p = t / d, m = mouthAt(s, t);
  final ex = s.ex;
  switch (k) {
    case 'cu':
      final sp = s.shot.speaker ?? (ex['who'] as String?) ?? 'Malli';
      final bg = (ex['bg'] as String?) ?? 'forest';
      final z = 1.0 + 0.045 * p;
      drawPlace(cv, pl.get(bg, true), 1.0 + 0.02 * p, 640, 330);
      final c = Cx(cv, _view(z, 640, 360));
      if (bg == 'kitchen') glow(c, 320, 300, 500, const C3(1, 0.75, 0.3), 0.25);
      final ch = cast?.byName(sp);
      if (sp == 'Kaakai' || ch?.kind == 'crow') {
        if (s.flag('wall')) {
          stoneWall(c, -20, 630, 1320, 100, 46);
        } else if (bg == 'bedroom' || bg == 'kitchen' || bg == 'kitchen_day') {
          rgb(c, const C3(0.35, 0.24, 0.15));
          c.rectangle(0, 620, 1280, 100);
          c.fill();
        } else {
          c.setLineWidth(46);
          rgb(c, const C3(0.25, 0.15, 0.08));
          c.moveTo(0, 640);
          c.curveTo(400, 610, 800, 630, 1280, 600);
          c.stroke();
        }
        // feet grip the wall/branch top (feet reach 11% of the size below the body point)
        final perchY = s.flag('wall') ? 630.0 : (bg == 'bedroom' || bg == 'kitchen' || bg == 'kitchen_day') ? 620.0 : 622.0;
        crow(c, 520, perchY - 0.105 * 560, 560, t, mouth: m, blink: s.flag('smug') ? math.max(blinkAt(t, 2), 0.42) : blinkAt(t, 2), silver: !s.flag('young'));
      } else {
        var expr = ch?.expr ?? _exprDefault[sp] ?? 'smile';
        if (s.flag('dazed')) expr = 'dazed';
        expr = (ex['expr'] as String?) ?? expr;
        final lookEx = ex['look'];
        final Look look = lookEx is List && lookEx.length == 2
            ? ((lookEx[0] as num).toDouble(), (lookEx[1] as num).toDouble())
            : (sp == 'Malli' ? (0.35, 0) : (-0.35, 0));
        final lk = ch?.look ?? CharLook.preset(_who[sp] ?? 'malli');
        final seenIn = ex['in'] as String?; // window | leaf | crack
        if (seenIn != null) beginSeenIn(c, seenIn, t);
        person(c, lk.body, 640, 1185, 1110,
            charLook: lk,
            t: t,
            mouth: m,
            blink: s.flag('shut') ? 1 : blinkAt(t, sp.length),
            expr: expr,
            look: look,
            seedr: s.flag('seed') ? 3.4 : 0,
            turn: ((ex['turn'] as num?) ?? 0).toDouble(),
            arm: s.flag('hips')
                ? {-1: double.nan, 1: double.nan}
                : s.flag('scratch') || s.flag('salute')
                    ? {-1: 0.1, 1: double.nan}
                    : const {-1: 0.1, 1: 0.1},
            // a hand comes into the picture when the words need it
            hands: s.shot.talks && !s.flag('hips') && !s.flag('scratch') && !s.flag('salute') && ex['in'] == null && !s.flag('shut')
                ? {for (final f in const [1, -1]) if (talkingHand(f, t, d, s.shot.line!, sp.length) case final h?) f: h}
                : null);
        if (s.flag('salute')) {
          // a salute: the right hand comes up to the brow
          const u = 11.1;
          final (sx, sy) = shoulderPos[1] ?? (700.0, 600.0);
          final up = ease((t / 0.5).clamp(0.0, 1.0));
          const headY = 1185 - 77 * u;
          bentArm(c, lk, 1, (sx + 22 * u * up + 4 * u * (1 - up), sy + 14 * u - 10 * u * up),
              (sx + 6 * u * up + 4 * u * (1 - up), sy + 26 * u + (headY - 6 * u - sy - 26 * u) * up), u);
        }
        if (s.flag('hips')) {
          // hands on the hips, elbows out
          const u = 11.1;
          for (final side in const [-1, 1]) {
            final (sx, sy) = shoulderPos[side] ?? (640.0 + side * 80, 600.0);
            bentArm(c, lk, side, (sx + side * 15 * u, sy + 10 * u), (sx + side * 0.5 * u, sy + 18.5 * u), u, pose: 'fist');
          }
        }
        if (s.flag('scratch')) {
          // scratching the head, puzzled: the hand rubs the side of the head
          const u = 11.1;
          final (sx, sy) = shoulderPos[1] ?? (700.0, 600.0);
          final rub = math.sin(t * 9) * 1.2 * u;
          bentArm(c, lk, 1, (sx + 22 * u, sy - 12 * u), (sx + 2 * u, 1185 - 77 * u + 2 * u + rub), u, pose: 'rest');
        }
        if (bg == 'kitchen' && s.flag('seed')) glow(c, 700, 640, 300, const C3(1, 0.8, 0.3), 0.25);
        cuExtras(c, s, t, lk);
        if (seenIn != null) endSeenIn(c, seenIn, t);
        final to = cast?.byName('${ex['to'] ?? ''}');
        if (to != null && to.kind == 'person' && to.look.creature == null) {
          // whoever they are talking to: the back of a head and a shoulder, close and out of focus
          final dirn = ((ex['turn'] as num?) ?? 0) >= 0 ? 1.0 : -1.0;
          cv.saveLayer(null, ui.Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7, tileMode: ui.TileMode.decal));
          personBack(c, to.look.body, 640 + dirn * 590, to.look.body == 'malli' || to.look.body == 'bala' ? 1560 : 1470, 1420, t: t, charLook: to.look);
          cv.drawRect(const ui.Rect.fromLTWH(-200, -200, 1700, 1200), ui.Paint()
            ..blendMode = ui.BlendMode.srcATop
            ..color = const ui.Color(0x55100814));
          cv.restore();
        }
      }
    case 'well_cu':
      _blank(cv, const C3(0.02, 0.03, 0.07));
      final c = Cx(cv, _view(1 + 0.08 * p, 640, 360));
      final g = RadialGradient(640, 360, 40, 640, 360, 520)
        ..stopRgb(0, 0.05, 0.08, 0.12)
        ..stopRgb(0.6, 0.03, 0.04, 0.07)
        ..stopRgb(1, 0.25, 0.25, 0.3);
      c.setSource(g);
      c.arc(640, 360, 520, 0, 2 * pi);
      c.fill();
      for (var i = 0; i < 36; i++) {
        final ang = i * 2 * pi / 36;
        rgb(c, C3(0.32 + 0.05 * (i % 3), 0.32, 0.36));
        c.save();
        c.translate(640 + math.cos(ang) * 470, 360 + math.sin(ang) * 470);
        c.rotate(ang);
        c.rectangle(-45, -38, 90, 76);
        c.fill();
        c.restore();
      }
      rgb(c, const C3(0.04, 0.08, 0.12));
      c.arc(640, 360, 300, 0, 2 * pi);
      c.fill();
      for (var j = 0; j < 4; j++) {
        final r = (t * 60 + j * 75) % 300;
        c.setLineWidth(2.5);
        c.setRgba(1, 0.85, 0.4, 0.5 * (1 - r / 300));
        ell(c, 640, 360, r, r * 0.9);
        c.stroke();
      }
      seed(c, 640, 360, 26, t);
      glow(c, 640, 360, 320, const C3(1, 0.75, 0.3), 0.15 + 0.08 * math.sin(t * 3));
    case 'village_night':
      final z = 1.02 + 0.06 * p, cx = 640 + 20 * p;
      drawPlace(cv, pl.get('village_night', false), z, cx, 380);
      final c = Cx(cv, _view(z, cx, 380));
      _fog(c, t, a: 0.10, y: 590);
      if (s.flag('wellGlow')) glow(c, 600, 628, 60, const C3(1, 0.8, 0.3), 0.35 + 0.2 * math.sin(t * 3));
    case 'forest_walk' || 'forest_kneel' || 'crow_land':
      final z = {'forest_walk': 1.0 + 0.05 * p, 'forest_kneel': 1.55 + 0.05 * p, 'crow_land': 1.12}[k]!;
      final cx = {'forest_walk': 640.0, 'forest_kneel': 780.0, 'crow_land': 700.0}[k]!;
      final cy = k == 'forest_kneel' ? 560.0 : 400.0;
      drawPlace(cv, pl.get('forest', false), z, cx, cy);
      final c = Cx(cv, _view(z, cx, cy));
      if (k == 'forest_walk') {
        final double x = 380 + 330 * math.min(1.0, p * 1.12);
        final wl = _lookOf(cast, ex['who'] as String?) ?? CharLook.malli;
        personSide(c, wl.body, x, 640, 300,
            t: t,
            phase: s.flag('run') ? t * 2.0 : (p < 0.89 ? t * 0.95 : pyRound(0.89 * d * 0.95 * 2) / 2),
            blink: blinkAt(t, 1),
            run: s.flag('run'),
            charLook: wl);
        rgb(c, const C3(0.55, 0.55, 0.5));
        ell(c, 820, 655, 40, 12);
        c.fill();
        glow(c, 820, 652, 40, const C3(1, 0.8, 0.3), 0.4 + 0.3 * math.sin(t * 4));
      } else if (k == 'forest_kneel') {
        final sx = 820 + 90 * ease((t - 1.0) / 1.4);
        glow(c, 820, 650, 60, const C3(1, 0.8, 0.3), 0.4 + 0.5 * ease((t - 1.0) / 1.4));
        if (t > 1.3) seed(c, 820, 648, 9, t);
        rgb(c, const C3(0.55, 0.55, 0.5));
        ell(c, sx, 655, 46, 14);
        c.fill();
        rgb(c, const C3(0.4, 0.4, 0.36));
        ell(c, sx, 652, 30, 8);
        c.fill();
        final kl = _lookOf(cast, ex['who'] as String?) ?? CharLook.malli;
        person(c, kl.body, 730, 670, 330,
            t: t,
            pose: 'kneel',
            expr: 'surprised',
            look: (0.6, 0.6),
            arm: const {-1: 0.6, 1: 1.1},
            blink: blinkAt(t),
            charLook: kl);
      } else {
        c.setLineWidth(26);
        rgb(c, const C3(0.2, 0.12, 0.06));
        c.moveTo(520, 470);
        c.curveTo(700, 455, 860, 470, 1100, 440);
        c.stroke();
        final q = ease(p / 0.6);
        final x = 1250 - 420 * q, y = 180 + 280 * q - 40 * math.sin(q * pi);
        crow(c, x, y, 190, t,
            flap: q < 1 ? math.sin(t * 22) * 0.8 : 0, look: -1, blink: blinkAt(t, 3), silver: !s.flag('young'));
      }
    case 'stone_cu':
      _blank(cv, const C3(0.22, 0.18, 0.1));
      final c = Cx(cv, _view(1 + 0.06 * p, 640, 360));
      for (var i = 0; i < 300; i++) {
        final r = _r(i, 6);
        rgb(c, C3(0.3 + r[0] * 0.15, 0.24 + r[1] * 0.1, 0.12));
        ell(c, r[2] * 1280, r[3] * 720, _u(r[4], 3, 12), _u(r[5], 2, 8));
        c.fill();
      }
      final pul = 0.5 + 0.5 * math.sin(t * 4);
      glow(c, 640, 380, 330, const C3(1, 0.75, 0.25), 0.35 + 0.35 * pul);
      final g = RadialGradient(600, 330, 20, 640, 380, 330)
        ..stopRgb(0, 0.65, 0.65, 0.6)
        ..stopRgb(1, 0.38, 0.38, 0.35);
      void stone() {
        c.moveTo(340, 380);
        c.curveTo(460, 230, 820, 230, 940, 380);
        c.curveTo(820, 530, 460, 530, 340, 380);
      }

      c.setSource(g);
      stone();
      c.fill();
      rgb(c, const C3(0.28, 0.28, 0.26));
      ell(c, 640, 380, 90, 90);
      c.fill();
      rgb(c, const C3(0.2, 0.2, 0.18));
      ell(c, 640, 380, 38, 38);
      c.fill();
      c.setLineWidth(3);
      c.setRgba(1, 0.85, 0.35, 0.5 + 0.5 * pul);
      stone();
      c.stroke();
    case 'seed_cu':
      _blank(cv, const C3(0.15, 0.1, 0.06));
      final c = Cx(cv, _view(1 + 0.08 * p, 640, 360));
      glow(c, 640, 380, 500, const C3(1, 0.6, 0.2), 0.25);
      rgb(c, skin);
      ell(c, 640, 470, 300, 130);
      c.fill();
      rgb(c, skinD);
      c.setLineWidth(4);
      ell(c, 640, 470, 300, 130);
      c.stroke();
      seed(c, 640, 380, 95, t, sym: ease(p * 1.4));
    case 'lane_run':
      final cx = 640 + 60 * p;
      drawPlace(cv, pl.get('lane', false), 1.0, cx, 380);
      final c = Cx(cv, _view(1.0, cx, 380));
      final x = 150 + 1000 * p;
      personSide(c, 'malli', x, 650, 300, t: t, phase: t * 2.0, run: true, seedr: 3, blink: blinkAt(t));
    case 'pot_cu':
      _blank(cv, const C3(0.12, 0.06, 0.03));
      final c = Cx(cv, _view(1 + 0.05 * p, 640, 360));
      for (var i = 0; i < 9; i++) {
        final fx = 520.0 + i * 30, fh = 120 + 50 * math.sin(t * 13 + i * 1.7);
        final g = LinearGradient(0, 690, 0, 690 - fh)
          ..stopRgba(0, 1, 0.5, 0.05, 0.95)
          ..stopRgba(1, 1, 0.9, 0.3, 0);
        c.setSource(g);
        c.moveTo(fx - 30, 690);
        c.curveTo(fx - 20, 690 - fh * 0.5, fx, 690 - fh * 0.7, fx, 690 - fh);
        c.curveTo(fx + 5, 690 - fh * 0.6, fx + 25, 690 - fh * 0.4, fx + 30, 690);
        c.fill();
      }
      glow(c, 640, 600, 300, const C3(1, 0.55, 0.15), 0.5);
      final g = LinearGradient(380, 0, 900, 0)
        ..stopRgb(0, 0.5, 0.32, 0.08)
        ..stopRgb(0.35, 1, 0.82, 0.4)
        ..stopRgb(1, 0.45, 0.28, 0.06);
      c.setSource(g);
      ell(c, 640, 420, 270, 200);
      c.fill();
      rgb(c, const C3(0.6, 0.4, 0.1));
      ell(c, 640, 250, 200, 40);
      c.fill();
      rgb(c, const C3(0.95, 0.93, 0.85));
      ell(c, 640, 252, 180, 32);
      c.fill();
      for (var i = 0; i < 14; i++) {
        final r = _r(1000 + i, 3);
        final ph = (t * 1.8 + r[0]) % 1;
        final bx = 480 + r[1] * 320, by = 252 + _u(r[2], -18, 18);
        c.setLineWidth(2);
        rgb(c, const C3(0.8, 0.78, 0.7));
        ell(c, bx, by, 14 * ph, 8 * ph);
        c.stroke();
      }
      for (var i = 0; i < 5; i++) {
        final ph = (t * 0.35 + i * 0.2) % 1;
        glow(c, 560 + i * 40 + math.sin(t + i) * 30, 230 - ph * 260, 70, const C3(1, 1, 1), 0.18 * (1 - ph));
      }
    case 'kitchen_stir':
      drawPlace(cv, pl.get(s.flag('day') ? 'kitchen_day' : 'kitchen', false), 1.15, 640, 420);
      final c = Cx(cv, _view(1.15, 640, 420));
      final frz = t > 1.5 && !s.flag('calm');
      if (frz) glow(c, 300, 330, (420 * ease((t - 1.5) / 0.8)).truncateToDouble(), const C3(1, 0.8, 0.3), 0.6);
      for (var i = 0; i < 6; i++) {
        final fh = 40 + 18 * math.sin(t * 13 + i * 1.9), fx = 735.0 + i * 14;
        final g = LinearGradient(0, 615, 0, 615 - fh)
          ..stopRgba(0, 1, 0.5, 0.05, 0.95)
          ..stopRgba(1, 1, 0.9, 0.3, 0);
        c.setSource(g);
        c.moveTo(fx - 12, 615);
        c.curveTo(fx - 8, 615 - fh * 0.5, fx, 615 - fh * 0.7, fx, 615 - fh);
        c.curveTo(fx + 3, 615 - fh * 0.6, fx + 10, 615 - fh * 0.4, fx + 12, 615);
        c.fill();
      }
      glow(c, 770, 600, 140, const C3(1, 0.55, 0.15), 0.45);
      rgb(c, const C3(0.55, 0.32, 0.2));
      c.moveTo(690, 640);
      c.curveTo(690, 590, 700, 570, 712, 565);
      c.lineTo(828, 565);
      c.curveTo(840, 570, 850, 590, 850, 640);
      c.closePath();
      c.fill();
      rgb(c, const C3(0.25, 0.12, 0.06));
      c.moveTo(740, 640);
      c.curveTo(740, 610, 800, 610, 800, 640);
      c.fill();
      final g = LinearGradient(705, 0, 835, 0)
        ..stopRgb(0, 0.55, 0.36, 0.1)
        ..stopRgb(0.4, 1, 0.82, 0.4)
        ..stopRgb(1, 0.5, 0.3, 0.08);
      c.setSource(g);
      ell(c, 770, 530, 72, 48);
      c.fill();
      rgb(c, const C3(0.6, 0.4, 0.1));
      ell(c, 770, 488, 50, 11);
      c.fill();
      rgb(c, const C3(0.95, 0.93, 0.85));
      ell(c, 770, 489, 44, 8);
      c.fill();
      for (var i = 0; i < 3; i++) {
        glow(c, 760.0 + i * 12, 470 - ((t * 0.4 + i * 0.33) % 1) * 120, 40, const C3(1, 1, 1), 0.15);
      }
      final aa = !frz ? (1.25 + 0.25 * math.sin(t * 6)) : 1.25;
      const h_ = 430.0, u_ = h_ / 100, x_ = 560.0, y_ = 640.0;
      personSit(c, 'grandma', x_, y_, h_,
          t: t,
          expr: frz ? 'worried' : 'smile',
          look: frz ? (-0.8, 0) : (0.6, 0.4),
          arm: {1: aa, -1: 0.3},
          blink: blinkAt(t));
      final shy = y_ + 27 * u_ - 62 * u_ + math.sin(t * 2.2) * 0.6 * u_;
      final hxx = x_ + 9.5 * u_ + math.sin(aa) * 20 * u_, hyy = shy + 3 * u_ + math.cos(aa) * 20 * u_ + 1.5 * u_;
      // a wooden ladle held in the fist, its end going round in the pot
      final ex_ = 770 + 22 * math.sin(t * 6) * (frz ? 0 : 1), ey_ = 492.0;
      final ddx = ex_ - hxx, ddy = ey_ - hyy, dl = math.sqrt(ddx * ddx + ddy * ddy);
      final ux = ddx / dl, uy = ddy / dl;
      taper(c, hxx - ux * 4 * u_, hyy - uy * 4 * u_, ex_, ey_, 2.4 * u_, 1.9 * u_, const C3(0.55, 0.34, 0.16), out: 1.6);
      rgb(c, const C3(0.95, 0.93, 0.85));
      c.setLineWidth(2);
      ell(c, ex_, ey_ + 1, 12, 3.5);
      c.stroke();
      hand(c, hxx, hyy, 3.2 * u_, math.atan2(uy, ux), CharLook.grandma.skin, 1, 0.85);
    case 'photo_cu':
      _blank(cv, const C3(0.3, 0.18, 0.1));
      final c = Cx(cv, _view(1.0 + 0.12 * ease(t / 1.9), 640, 330));
      glow(c, 640, 300, 600, const C3(1, 0.7, 0.35), 0.25);
      rgb(c, const C3(0.4, 0.25, 0.12));
      c.rectangle(0, 520, 1280, 60);
      c.fill();
      rgb(c, const C3(0.3, 0.18, 0.08));
      c.rectangle(0, 580, 1280, 20);
      c.fill();
      final f = ease((t - 2.0) / 0.45);
      c.save();
      c.translate(640, 520);
      c.scale(1, math.max(0.02, math.cos(f * pi / 2)));
      _photo(c);
      c.restore();
      if (f > 0.98) {
        rgb(c, const C3(0.35, 0.2, 0.08));
        c.rectangle(490, 505, 300, 15);
        c.fill();
      }
    case 'bury':
      drawPlace(cv, pl.get('bedroom', false), 1.6, 640, 330);
      final c = Cx(cv, _view(1.0, 640, 360));
      glow(c, 640, 360, 520, const C3(0.6, 0.7, 1), 0.18);
      const h_ = 820.0, u_ = h_ / 100, x0 = 640.0, y0 = 800.0;
      personSit(c, 'malli', x0, y0, h_, t: t, expr: 'smile', look: (0, 0.9), arm: const {-1: 0.1, 1: 0.1}, blink: 0);
      const px = 640.0, py = 700.0;
      final q = ease((t - 0.3) / 1.7);
      final g = LinearGradient(px - 240, 0, px + 240, 0)
        ..stopRgb(0, 0.45, 0.22, 0.12)
        ..stopRgb(0.4, 0.8, 0.45, 0.28)
        ..stopRgb(1, 0.4, 0.2, 0.1);
      c.setSource(g);
      c.moveTo(px - 245, py);
      c.lineTo(px + 245, py);
      c.lineTo(px + 190, py + 120);
      c.lineTo(px - 190, py + 120);
      c.closePath();
      c.fill();
      rgb(c, const C3(0.22, 0.13, 0.08));
      ell(c, px, py, 245, 38);
      c.fill();
      const shy = y0 + 27 * u_ - 62 * u_;
      double hy_;
      if (t < 2.0) {
        hy_ = 590 + 105 * q;
        seed(c, px, hy_ - 12, 20, t);
      } else {
        glow(c, px, py, 90, const C3(1, 0.8, 0.3), 0.55 * (0.6 + 0.4 * math.sin(t * 5)));
        final pat = math.sin((t - 2.0) * 7.0).abs();
        hy_ = py - 4 - 14 * pat;
      }
      for (final s_ in const [-1, 1]) {
        final hx_ = px + s_ * (t < 2.0 ? 48 : 75);
        taper(c, x0 + s_ * 9.5 * u_, shy + 4 * u_, hx_, hy_, 6 * u_, 4.6 * u_, skin);
        taper(c, x0 + s_ * 9.5 * u_, shy + 4 * u_, x0 + s_ * 9.5 * u_ + (hx_ - x0 - s_ * 9.5 * u_) * 0.35,
            shy + 4 * u_ + (hy_ - shy - 4 * u_) * 0.35, 8 * u_, 6.5 * u_, cloth['malli']!.$1);
        hand(c, hx_, hy_, 3.2 * u_, t < 2.0 ? pi : 0);
      }
      if (t < 2.0) seed(c, px, hy_ - 10, 18, t);
    case 'window_open' || 'crow_sill':
      drawPlace(cv, pl.get('bedroom', false), 1.15, 640, 330);
      final c = Cx(cv, _view(1.15, 640, 330));
      if (k == 'window_open') {
        final o = ease((t - 0.6) / 1.0);
        glow(c, 640, 500, (150 + 300 * o).truncateToDouble(), const C3(0.7, 0.8, 1), 0.35 * o);
        for (final s_ in const [-1, 1]) {
          final w = 180 * (1 - o * 0.85);
          final xs = s_ < 0 ? 640 - w : 640.0;
          c.rectangle(xs, 140, w, 300);
          rgb(c, const C3(0.36, 0.24, 0.13));
          c.fill();
          c.setLineWidth(3);
          rgb(c, const C3(0.22, 0.14, 0.07));
          c.rectangle(xs + 6, 150, math.max(1, w - 12), 280);
          c.stroke();
        }
        personBack(c, 'malli', 640, 860, 500, t: t, arms: math.min(1, 0.4 + o));
      } else {
        rgb(c, const C3(0.6, 0.35, 0.2));
        ell(c, 560, 430, 50, 14);
        c.fill();
        rgb(c, const C3(0.55, 0.3, 0.18));
        c.rectangle(512, 395, 96, 36);
        c.fill();
        rgb(c, const C3(0.25, 0.15, 0.1));
        ell(c, 560, 395, 48, 12);
        c.fill();
        final q = ease(p / 0.6);
        final x = 1000 - 300 * q, y = 120 + 300 * q - 60 * math.sin(q * pi);
        crow(c, x, y, 170, t, flap: q < 1 ? math.sin(t * 22) * 0.8 : 0, look: -1, blink: blinkAt(t, 3));
      }
    case 'plant_kneel':
      drawPlace(cv, pl.get('bedroom', false), 1.6, 640, 560);
      final c = Cx(cv, _view(1.6, 640, 560));
      glow(c, 640, 420, 260, const C3(0.6, 0.7, 1), 0.25);
      person(c, 'malli', 640, 640, 250,
          t: t, pose: 'kneel', expr: 'surprised', look: (0, 0.9), arm: const {-1: -0.55, 1: -0.55}, blink: 0);
      final q = ease((t - 1.0) / 1.6);
      if (q < 1) seed(c, 640, 560 + 40 * q, 6 * (1 - 0.5 * q), t);
      glow(c, 640, 600, (40 + 60 * q).truncateToDouble(), const C3(1, 0.8, 0.3), 0.3 + 0.4 * q);
      final g = LinearGradient(600, 0, 680, 0)
        ..stopRgb(0, 0.5, 0.25, 0.12)
        ..stopRgb(0.4, 0.85, 0.5, 0.3)
        ..stopRgb(1, 0.45, 0.22, 0.1);
      c.setSource(g);
      c.moveTo(598, 600);
      c.lineTo(682, 600);
      c.lineTo(670, 650);
      c.lineTo(610, 650);
      c.closePath();
      c.fill();
      rgb(c, const C3(0.22, 0.13, 0.08));
      ell(c, 640, 600, 42, 8);
      c.fill();
      for (var i = 0; i < 4; i++) {
        rgb(c, const C3(0.3, 0.18, 0.1));
        ell(c, 618.0 + i * 14 + math.sin(t * 9 + i) * 2, 598, 4, 2);
        c.fill();
      }
    case 'soil_cu':
      _blank(cv, const C3(0.06, 0.08, 0.18));
      final c = Cx(cv, _view(1 + 0.06 * p, 640, 360));
      glow(c, 640, 200, 500, const C3(0.6, 0.7, 1), 0.2);
      final g = LinearGradient(380, 0, 900, 0)
        ..stopRgb(0, 0.45, 0.22, 0.12)
        ..stopRgb(0.4, 0.8, 0.45, 0.28)
        ..stopRgb(1, 0.4, 0.2, 0.1);
      c.setSource(g);
      c.moveTo(360, 330);
      c.lineTo(920, 330);
      c.lineTo(840, 720);
      c.lineTo(440, 720);
      c.closePath();
      c.fill();
      rgb(c, const C3(0.22, 0.13, 0.08));
      ell(c, 640, 330, 280, 60);
      c.fill();
      if (ex['phase'] == 'plant') {
        final q = ease(p / 0.7), sy = 150 + 180 * q;
        if (q < 1) {
          seed(c, 640, sy, 30 * (1 - 0.4 * q), t);
        } else {
          glow(c, 640, 330, 80, const C3(1, 0.8, 0.3), 0.4);
        }
      } else {
        final pul = 0.5 + 0.5 * math.sin(t * 6);
        glow(c, 640, 330, (150 + 250 * p).truncateToDouble(), const C3(1, 0.8, 0.3), 0.4 + 0.4 * p);
        c.setLineWidth(4);
        for (var i = 0; i < 7; i++) {
          final ang = i * pi / 3.5 + 0.3;
          c.setRgba(1, 0.9, 0.5, 0.4 + 0.5 * pul);
          c.moveTo(640, 330);
          c.lineTo(640 + math.cos(ang) * 200 * p, 330 + math.sin(ang) * 45 * p);
          c.stroke();
        }
        for (var i = 0; i < 25; i++) {
          final r = _r(2000 + i, 2);
          final ph = (t * 0.5 + r[0]) % 1;
          glow(c, 640 + _u(r[1], -200, 200), 330 - ph * 300, 8, const C3(1, 0.9, 0.5), 0.8 * (1 - ph));
        }
      }
    case 'leaf_fall':
      drawPlace(cv, pl.get('square', true), 1.25, 640, 400);
      final c = Cx(cv, _view(1.0, 640, 360));
      const land = 2.0;
      final ly = math.min(1.0, t / land);
      final dazed = t > land + 0.2;
      person(c, 'murugan', 640, 962, 860,
          t: t, expr: dazed ? 'dazed' : 'angry', look: t < land ? (0, -0.6) : (0, 0), blink: blinkAt(t));
      final lx = 640 + 70 * math.sin(t * 3.5) * (1 - ly), lyy = -60 + (185 + 60) * ease(ly);
      c.save();
      c.translate(lx, lyy);
      c.rotate(math.sin(t * 4) * 0.6 * (1 - ly));
      glow(c, 0, 0, 40, const C3(1, 0.9, 0.4), 0.6);
      leaf(c, -24, 0, 50, 0);
      c.restore();
    case 'square_tree' || 'tree_sway' || 'tree_cu':
      double z, cx, cy;
      if (k == 'square_tree') {
        z = 1.0 + 0.1 * p;
        cx = 640;
        cy = 380;
      } else if (k == 'tree_sway') {
        z = 1.1;
        cx = 640;
        cy = 360;
      } else {
        z = 1.35 + 0.9 * ease(p);
        cx = 640;
        cy = 360 - 60 * ease(p);
      }
      drawPlace(cv, pl.get(s.flag('eve') ? 'square_eve' : 'square', false), z, cx, cy);
      final c = Cx(cv, _view(z, cx, cy));
      final sway = math.sin(t * 1.3) * (k == 'tree_sway' ? 0.6 : 0.25);
      tree2(c, 640, 650, 430, t, sway: sway);
      for (var i = 0; i < 12; i++) {
        final r = _r(3000 + i, 2);
        final ph = (t * 0.12 + r[0]) % 1;
        final x = 640 + _u(r[1], -320, 320) + math.sin(t * 2 + i) * 30, y = 200 + ph * 420;
        leaf(c, x, y, 16, t * 2 + i, a: 1 - ph);
      }
      if (k == 'tree_cu') {
        glow(c, 640, 330, 260, const C3(1, 0.9, 0.5),
            0.25 + 0.6 * m + 0.25 * math.max(0, math.sin(t * 2.5)) * (t > 2 ? 1 : 0));
        if (t > d - 0.6) {
          c.setRgba(0, 0, 0, ease((t - (d - 0.6)) / 0.6));
          c.paint();
        }
      }
      _fog(c, t, k: const C3(1, 0.95, 0.85), a: 0.08, y: 600);
    case 'square_leaves':
      final z = 1.0 + 0.06 * p;
      drawPlace(cv, pl.get(s.flag('eve') ? 'square_eve' : 'square', false), z, 640, 380);
      final c = Cx(cv, _view(z, 640, 380));
      tree2(c, 640, 650, 430, t, sway: math.sin(t * 1.3) * 0.3);
      for (var i = 0; i < 40; i++) {
        final r = _r(4000 + i, 3);
        final ph = (t * 0.18 + r[0]) % 1;
        final x = r[1] * 1280 + math.sin(t * 1.5 + i) * 40, y = -20 + ph * 760;
        leaf(c, x, y, _u(r[2], 14, 22), t * 1.8 + i, a: math.min(1, (1 - ph) * 2));
      }
      _fog(c, t, k: const C3(1, 0.95, 0.85), a: 0.08, y: 600);
    case 'leaf_glasses':
      drawPlace(cv, pl.get('square', true), 1.25, 640, 400);
      final c = Cx(cv, _view(1.0, 640, 360));
      const land = 1.8;
      final q = math.min(1.0, t / land);
      person(c, 'bala', 640, 990, 880,
          t: t, expr: t > land ? 'worried' : 'smile', look: t < land ? (0, -0.6) : (0, 0), blink: blinkAt(t));
      const hx = 640 + 0.42 * 14 * 8.8 * 1.06, hy = 990 - 77 * 8.8 + 0.02 * 14 * 8.8;
      final lx = hx + 90 * math.sin(t * 3) * (1 - q), ly = -60 + (hy + 60) * ease(q);
      glow(c, lx, ly, 40, const C3(1, 0.9, 0.4), 0.6);
      leaf(c, lx - 26, ly, 52, math.sin(t * 4) * 0.5 * (1 - q) + 0.3);
    case 'crow_wall':
      drawPlace(cv, pl.get('square', false), 1.15, 640, 420);
      final c = Cx(cv, _view(1.15, 640, 420));
      stoneWall(c, 300, 500, 700, 74, 26);
      final q = ease(p / 0.55);
      final x = 1150 - 450 * q, y = 100 + 400 * q - 50 * math.sin(q * pi);
      crow(c, x, y - 2, 170, t, flap: q < 1 ? math.sin(t * 22) * 0.8 : 0, look: -1, blink: blinkAt(t, 3));
    case 'photo_up' || 'photo_full':
      _blank(cv, const C3(0.4, 0.27, 0.16));
      Cx c;
      double sc;
      if (k == 'photo_up') {
        c = Cx(cv, _view(1.0 + 0.1 * ease(p), 640, 360));
        rgb(c, const C3(0.48, 0.32, 0.18));
        c.rectangle(0, 520, 1280, 60);
        c.fill();
        final f = 1 - ease((t - 0.6) / 0.8);
        sc = math.max(0.02, math.cos(f * pi / 2));
      } else {
        c = Cx(cv, _view(1.9 + 0.25 * p, 640, 330));
        sc = 1;
        glow(c, 640, 330, 500, const C3(1, 0.8, 0.5), 0.2);
      }
      c.save();
      c.translate(640, 520);
      c.scale(1, sc);
      _photo(c);
      c.restore();
      if (k == 'photo_up' && t < 1.4) {
        final hx_ = 640 + 40 * math.sin(math.min(1, t / 1.4) * pi);
        hand(c, hx_, 505 - 200 * ease((t - 0.6) / 0.8) * (t > 0.6 ? 1 : 0), 26, pi);
      }
      if (k == 'photo_full') {
        c.setRgba(0, 0, 0, 0.15 + 0.1 * math.sin(t * 2));
        c.paint();
      }
    case 'anklet_cu':
      _blank(cv, const C3(0.42, 0.28, 0.17));
      final c = Cx(cv, _view(1.0 + 0.08 * p, 640, 400));
      final g = LinearGradient(0, 300, 0, 720)
        ..stopRgb(0, 0.5, 0.34, 0.2)
        ..stopRgb(1, 0.35, 0.22, 0.13);
      c.setSource(g);
      c.rectangle(0, 520, 1280, 200);
      c.fill();
      taper(c, 600, -40, 640, 520, 170, 140, skin, out: 6);
      rgb(c, skin);
      c.moveTo(560, 500);
      c.curveTo(560, 600, 900, 620, 960, 580);
      c.curveTo(990, 540, 900, 500, 700, 480);
      c.closePath();
      c.fillPreserve();
      rgb(c, ink);
      c.setLineWidth(4);
      c.stroke();
      final sh = 0.5 + 0.5 * math.sin(t * 3);
      c.setLineWidth(16);
      rgb(c, const C3(0.8, 0.6, 0.2));
      ell(c, 632, 430, 92, 24);
      c.stroke();
      for (var i = 0; i < 9; i++) {
        final ang = pi * 0.1 + i * pi * 0.1;
        final bx = 632 + math.cos(ang) * 92, by = 430 + math.sin(ang) * 24;
        rgb(c, const C3(0.95, 0.78, 0.3));
        ell(c, bx, by + 10, 9, 9);
        c.fill();
      }
      final sx_ = 540 + 250 * ((t * 0.4) % 1);
      glow(c, sx_, 436, 50, const C3(1, 1, 0.8), 0.7 * sh);
    case 'grandma_door':
      drawPlace(cv, pl.get('kitchen_day', false), 1.0, 640, 360);
      final c = Cx(cv, _view(1.0, 640, 360));
      rgb(c, const C3(1, 0.96, 0.85));
      c.rectangle(470, 170, 240, 400);
      c.fill();
      glow(c, 590, 370, 300, const C3(1, 0.95, 0.8), 0.35);
      rgb(c, const C3(0.35, 0.22, 0.12));
      c.setLineWidth(16);
      c.rectangle(470, 170, 240, 400);
      c.stroke();
      final q = ease(t / 1.2);
      person(c, 'grandma', 590, 575, 330, t: t, expr: 'worried', look: (0.3, 0.1), blink: blinkAt(t));
      c.setRgba(0, 0, 0, 0.25 * (1 - q));
      c.rectangle(470, 170, 240, 400);
      c.fill();
    case 'walk_tree':
      final z = 1.0 + 0.08 * p;
      drawPlace(cv, pl.get('square_eve', false), z, 640, 380);
      final c = Cx(cv, _view(z, 640, 380));
      tree2(c, 780, 640, 450, t, sway: math.sin(t * 1.1) * 0.2);
      glow(c, 780, 430, 300, const C3(1, 0.8, 0.3), 0.25 + 0.1 * math.sin(t * 2));
      final double x = 180 + 330 * math.min(1.0, p * 1.1);
      personSide(c, 'malli', x, 650, 230,
          t: t, phase: p < 0.9 ? t * 0.85 : (0.9 * d * 0.85 * 2 + 0.5).floorToDouble() / 2, blink: blinkAt(t));
    case 'lights_rise':
      drawPlace(cv, pl.get('square_eve', false), 1.15, 640, 300);
      final c = Cx(cv, _view(1.15, 640, 300));
      tree2(c, 640, 700, 480, t, sway: math.sin(t * 1.1) * 0.2);
      for (var i = 0; i < 45; i++) {
        final r = _r(5000 + i, 2);
        final ph = (t * 0.25 + r[0]) % 1;
        final x = 640 + _u(r[1], -220, 220) + math.sin(t * 2 + i) * 20 * ph, y = 330 - ph * 420;
        glow(c, x, y, 14, const C3(1, 0.9, 0.5), 0.9 * (1 - ph));
        rgb(c, const C3(1, 1, 0.85), 1 - ph);
        ell(c, x, y, 3, 3);
        c.fill();
      }
    case 'sky_eye':
      _blank(cv, const C3(0.08, 0.05, 0.2));
      final c = Cx(cv, _view(1.0 + 0.1 * p, 640, 330));
      final g = LinearGradient(0, 0, 0, 720)
        ..stopRgb(0, 0.05, 0.03, 0.15)
        ..stopRgb(1, 0.35, 0.18, 0.4);
      c.setSource(g);
      c.paint();
      for (var k_ = 0; k_ < 10; k_++) {
        final r = _r(6000 + k_, 7);
        final cx_ = ((_u(r[0], 0, 1280) + t * 12 * (1 + k_ % 3)) % 1500) - 100;
        final cy_ = _u(r[1], 380, 640);
        for (var j = 0; j < 5; j++) {
          rgb(c, const C3(0.25, 0.18, 0.3), 0.8);
          ell(c, cx_ + j * 45 - 90, cy_ + _u(r[2 + j], -15, 15), 70, 30);
          c.fill();
        }
      }
      final o = ease((t - 0.8) / 2.2);
      glow(c, 640, 250, (120 + 300 * o).truncateToDouble(), const C3(1, 0.85, 0.4), 0.5 * o + 0.1);
      c.save();
      c.translate(640, 250);
      void eyeShape() {
        c.moveTo(-260, 0);
        c.curveTo(-120, -150 * o, 120, -150 * o, 260, 0);
        c.curveTo(120, 150 * o, -120, 150 * o, -260, 0);
        c.closePath();
      }

      eyeShape();
      rgb(c, const C3(1, 0.92, 0.6), 0.9 * math.min(1, o * 2));
      c.fill();
      if (o > 0.05) {
        eyeShape();
        c.clip();
        rgb(c, const C3(0.85, 0.5, 0.1));
        ell(c, math.sin(t * 0.8) * 20, 0, 95, 95);
        c.fill();
        rgb(c, const C3(0.15, 0.05, 0.0));
        ell(c, math.sin(t * 0.8) * 20, 0, 22, 80 * o + 5);
        c.fill();
        rgb(c, const C3(1, 1, 1), 0.7);
        ell(c, math.sin(t * 0.8) * 20 - 30, -30, 14, 14);
        c.fill();
      }
      c.restore();
    case 'tree_eye':
      final z = 2.0 + 0.5 * ease(p);
      drawPlace(cv, pl.get('square_eve', false), z, 640, 470);
      final c = Cx(cv, _view(z, 640, 470));
      tree2(c, 640, 650, 430, t, sway: math.sin(t * 1.2) * 0.15, eye: ease((t - 0.8) / 1.8));
      final hold = math.max(0, t - 2.6);
      final g = RadialGradient(640, 520, 80, 640, 520, 600)
        ..stopRgba(0, 0, 0, 0, 0)
        ..stopRgba(1, 0, 0, 0, math.min(0.85, 0.2 + 0.2 * hold));
      c.setSource(g);
      c.paint();
      if (t > d - 1.0) {
        c.setRgba(0, 0, 0, ease(1 - (d - t)));
        c.paint();
      }
    case 'establish':
      // A place, slowly pushing in; characters from the cast standing in it.
      final place = (ex['place'] as String?) ?? 'square';
      final near = s.flag('near') && place != 'shop'; // what people do matters: come close
      final z = near ? 1.95 + 0.08 * p : 1.02 + 0.06 * p, mid = near && place == 'village_night' ? 812.0 : 640.0, cx = near ? mid : 640 + 15 * p, cy = near ? 534.0 : 380.0;
      drawPlace(cv, pl.get(place, false), z, cx, cy);
      final c = Cx(cv, _view(z, cx, cy));
      final night = place == 'village_night' || place == 'bedroom' || place == 'square_eve';
      final treeSize = (ex['tree'] as num?)?.toDouble();
      if (treeSize != null) {
        tree2(c, 640, 650, treeSize, t, sway: math.sin(t * 1.2) * 0.2);
        glow(c, 640, 430, 300, const C3(1, 0.8, 0.3), 0.25 + 0.1 * math.sin(t * 2));
      }
      if (night) _fog(c, t, a: 0.10, y: 590);
      final who = ((ex['who'] as List?) ?? const []).cast<String>();
      final people = <GoldenCharacterRef>[
        for (final n in who)
          if (cast?.byName(n) case final ch? when ch.kind != 'voice') GoldenCharacterRef(n, ch.kind, ch.look)
      ];
      final n = people.length;
      // small animals can't be seen behind the shop counter: they stand in front of it
      bool low(GoldenCharacterRef r) => place == 'shop' && (r.look.creature?.size ?? 1) < 0.75;
      for (var i = 0; i < n; i++) {
        final ch = people[i];
        if (low(ch)) continue;
        final x = n == 1 ? mid : near ? mid + (i - (n - 1) / 2) * 135 : 420 + 440 * i / (n - 1);
        if (ch.kind == 'crow') {
          crow(c, x, 645, 96, t, blink: blinkAt(t, i + 2), look: x > 640 ? -1 : 1);
        } else {
          final h = ch.look.body == 'bala' ? 215.0 : ch.look.body == 'malli' ? 205.0 : 250.0;
          // holding a drawing from the library: the arm comes forward, the thing sits in the hand
          final heldName = '${(ex['hold'] as Map?)?[ch.name] ?? ''}';
          final held = propBook[heldName];
          final heldSimple = held == null && giveThings.contains(heldName);
          person(c, ch.look.body, x, place == 'shop' ? 700 : 660, place == 'shop' ? h * 1.6 : h,
              t: t + i * 0.7,
              blink: blinkAt(t, i + 1),
              expr: (ex['expr'] as String?) ?? 'smile',
              look: (x < 640 ? 0.3 : -0.3, 0),
              arm: held != null || heldSimple ? const {1: 0.9, -1: 0.12} : null,
              charLook: ch.look);
          if (heldSimple) {
            final (hx, hy) = handPos[1] ?? (x + 40, 560.0);
            handedThing(c, heldName, hx, hy, h * 0.3, t);
          }
          if (held != null) {
            final (hx, hy) = handPos[1] ?? (x + 40, 560.0);
            final ph = math.min(h * 0.42, h * 0.8 / held.aspect);
            drawProp(c, held, hx, hy + ph * 0.45, ph, t, shadow: false, light: lightFor(place));
          }
        }
      }
      final props = [for (final n in (ex['props'] as List?) ?? const []) propBook['$n']].whereType<PropDef>().toList();
      for (var i = 0; i < props.length; i++) {
        // drawings stand beside the people, about as tall as a child
        final px = i.isEven ? 230.0 + 60 * i : 1050.0 - 60 * i;
        final ph = props[i].heightBesideMalli();
        drawProp(c, props[i], px, 662, ph, t, light: lightFor(place));
        if (props[i].detailed) lampOnScene(c, props[i], px, 662, ph, lightFor(place));
      }
      if (place == 'shop') shopCounter(c); // people stand behind the counter
      for (var i = 0; i < n; i++) {
        if (!low(people[i])) continue;
        final x = n == 1 ? 640.0 : 420 + 440 * i / (n - 1);
        person(c, people[i].look.body, x, 704, 330,
            t: t + i * 0.7, blink: blinkAt(t, i + 1), expr: (ex['expr'] as String?) ?? 'smile', charLook: people[i].look);
      }
      if (s.flag('glow')) glow(c, 640, 600, 220, const C3(1, 0.8, 0.3), 0.3 + 0.1 * math.sin(t * 3));
    case 'prop_cu':
      // a drawing from the library, big, in front of the blurred place
      final bg = (ex['bg'] as String?) ?? 'square';
      drawPlace(cv, pl.get(bg, true), 1.0 + 0.02 * p, 640, 330);
      final c = Cx(cv, _view(1.0 + 0.05 * p, 640, 380));
      final pd = propBook['${ex['prop']}'];
      if (pd != null) {
        final ph = math.min(440.0, 1000 / pd.aspect);
        drawProp(c, pd, 640, 360 + ph / 2 + 40, ph, t, light: lightFor(bg));
      }
    case 'prop_move':
      // a drawing travels through the place the way the real thing does
      final place = (ex['place'] as String?) ?? 'square';
      final pd = propBook['${ex['prop']}'];
      final light = lightFor(place);
      final who = [
        for (final n in (ex['who'] as List?) ?? const [])
          if (cast?.byName('$n') case final ch? when ch.kind == 'person') ch
      ];
      final water = pd?.motion?.type == 'swim' && who.isEmpty; // a fish is seen where it lives
      final ph = pd == null ? 100.0 : water ? math.min(230.0, 560 / pd.aspect) : pd.heightBesideMalli() * (pd.sizeM != null && pd.sizeM! < 0.5 ? 1.5 : 1.0);
      final wide = ph * (pd?.aspect ?? 1);
      final small = ph < 90;
      final z = small ? 1.5 + 0.03 * p : 1.0 + 0.03 * p, vy = small ? 520.0 : 380.0;
      final half = 640 / z;
      final dirn = s.num_('dir', 1) >= 0 ? 1.0 : -1.0;
      final mo = pd?.motion ?? const Motion('drive');
      // how far it gets at its real speed; it always gets far enough to be seen
      final stops = s.flag('stops');
      final from = -half - wide * 0.5, to = stops ? (who.isEmpty ? 0.0 : -90 - wide * 0.45) : half + wide * 0.5;
      final need = (to - from).abs();
      final own = math.max(mo.speed * wide * d, need * (stops ? 1.0 : 0.75));
      final going = math.min(own, need);
      // speeds up, travels, and brakes smoothly when it stops
      final q = stops ? 1 - math.pow(1 - (p / 0.78).clamp(0.0, 1.0), 2.2).toDouble() : p;
      final gone = going * q;
      final moving = !stops || p < 0.76;
      if (water) {
        paintUnderwater(cv, t);
        final x = 640 + dirn * (from + going * q) , y = 400 + 40 * math.sin(p * 5) + ph / 2;
        drawProp(Cx(cv), pd!, x, y, ph, t, flip: dirn < 0, travel: gone, moving: true, light: underwaterLight, shadow: false);
        paintBubbles(cv, x + dirn * wide * 0.5, y - ph * 0.55, t);
        return;
      }
      drawPlace(cv, pl.get(place, false), z, 640, vy);
      final c = Cx(cv, _view(z, 640, vy));
      if (place == 'village_night' || place == 'square_eve') _fog(c, t, a: 0.08, y: 600);
      for (var i = 0; i < who.length; i++) {
        final lk = who[i].look;
        final h = lk.body == 'bala' ? 215.0 : lk.body == 'malli' ? 205.0 : 250.0;
        final hx = 640 + dirn * (150 + 120.0 * i);
        // their eyes follow it; something scary close by makes them step back and lift their arms
        final itX = 640 + dirn * ((!stops && going < need ? -going / 2 : from) + gone);
        final near = s.flag('scary') ? ease((1 - (itX + dirn * wide * 0.3 - hx).abs() / 330).clamp(0.0, 1.0)) : 0.0;
        person(c, lk.body, hx + dirn * 34 * near, (small ? 632 : 652) - 10 * math.sin(near * pi), h,
            t: t,
            blink: near > 0.1 ? 0 : blinkAt(t, i + 1),
            expr: s.flag('scary') ? 'surprised' : 'smile',
            mouth: near * 0.5,
            charLook: lk,
            look: (((itX - hx) / 260).clamp(-0.9, 0.9), small ? 0.6 : 0.2),
            arm: near > 0.02 ? {1: 0.25 + 1.5 * near, -1: 0.25 + 1.5 * near} : null);
      }
      if (mo.type == 'float' && !place.startsWith('drawn:')) paintRiver(cv, t); // a boat needs water
      if (pd != null) {
        final start = !stops && going < need ? -going / 2 : from; // slow things are already in the picture
        final x = 640 + dirn * (start + gone);
        // coming down from the sky, or in the air, or on the ground
        final down = s.flag('lands') ? 420 * math.pow(1 - (p / 0.75).clamp(0.0, 1.0), 2).toDouble() : 0.0;
        final air = s.flag('lands') ? 0.0 : mo.type == 'fly' ? 190.0 : mo.type == 'swim' ? 60.0 : 0.0;
        final gx = s.flag('lands') ? 640.0 - (who.isEmpty ? 0 : dirn * (90 + wide * 0.45)) : x;
        final gy = small ? 694.0 : 676.0; // small things pass in front of people's feet
        final rider = cast?.byName('${ex['rider'] ?? ''}');
        final inside = RegExp(r'cart|boat|raft').hasMatch(pd.name);
        void ride() {
          if (rider == null || rider.kind != 'person') return;
          final lk = rider.look, h = lk.body == 'bala' ? 215.0 : lk.body == 'malli' ? 205.0 : 250.0;
          // the seat: a saddle, an animal's back, or the floor of a boat or cart
          final seat = RegExp(r'cycle|bike|scooter').hasMatch(pd.name) ? 0.62 : inside ? 0.42 : 0.74;
          final bounce = moving ? math.sin(gone * 0.06) * 2.5 : 0.0;
          personSit(c, lk.body, gx - dirn * wide * 0.08, gy - air - ph * seat + h * 0.17 + bounce, h,
              t: t, blink: blinkAt(t, 2), expr: 'smile', look: (0.6 * dirn, 0), arm: const {1: 0.9, -1: 0.9}, charLook: lk);
        }
        if (inside) ride();
        drawProp(c, pd, gx, gy - air - down, ph, t,
            flip: dirn < 0, travel: gone, moving: moving, light: light, shadow: down < 30 && air == 0);
        if (!inside) ride();
        if (air + down > 0) softShadow(c, gx, gy, wide * 0.4, 9, 0.28 * (1 - (air + down) / 700));
        if (pd.detailed) lampOnScene(c, pd, gx, gy - air - down, ph, light);
        if (mo.type == 'drive' && moving) {
          // a little dust behind the wheels
          for (var i = 0; i < 6; i++) {
            final a = (t * 1.6 + i / 6) % 1;
            glow(c, gx - dirn * (wide * 0.42 + a * 80), gy - 6 - a * 22, 10 + 34 * a, const C3(0.75, 0.66, 0.52), 0.16 * (1 - a));
          }
        }
      }
    case 'walk':
      // A character walks (or runs, or the crow flies) across a place.
      final place = (ex['place'] as String?) ?? 'square';
      final run = s.flag('run');
      if (s.flag('toward') && cast?.byName(ex['who'] as String?)?.kind != 'crow' && _lookOf(cast, (ex['who'] as String?) ?? 'Malli')?.creature == null) return _comeNear(cv, s, t, pl, cast, place, run);
      final dirn = ((ex['dir'] as num?) ?? 1).toDouble() >= 0 ? 1.0 : -1.0;
      final treeSize = (ex['tree'] as num?)?.toDouble();
      final name = (ex['who'] as String?) ?? 'Malli';
      final ch = cast?.byName(name);
      final bird = ch?.kind == 'crow' || s.flag('fly');
      // old people take their time; the others walk as fast as people do
      final old = ch?.look.body == 'grandma';
      final travel = run ? 1000.0 : (treeSize != null ? 380.0 : bird ? 560.0 : math.min(860.0, (old ? 150.0 : 215.0) * d));
      final x0 = dirn > 0 ? 640 - travel / 2 : 640 + travel / 2;
      // off at once, and softly to a stand at the end
      const soft = 0.22;
      final far = p < 1 - soft ? p : 1 - soft + (p - 1 + soft) - (p - 1 + soft) * (p - 1 + soft) / (2 * soft);
      final x = x0 + dirn * travel * far / (1 - soft / 2);
      // the camera goes along, near enough to see the steps and the face
      final z = bird || place == 'shop' ? 1.0 + 0.04 * p : (treeSize != null ? 1.22 : 1.62) + 0.1 * p;
      final side = 640 / z, cx = z < 1.1 ? 640 + 40 * p * dirn : (x + dirn * 70).clamp(side, 1280 - side).toDouble(), cy = z < 1.1 ? 380.0 : math.min(720 - 360 / z, 500.0);
      drawPlace(cv, pl.get(place, false), z, cx, cy);
      final c = Cx(cv, _view(z, cx, cy));
      if (place == 'village_night' || place == 'bedroom' || place == 'square_eve') _fog(c, t, a: 0.08, y: 600);
      if (treeSize != null) {
        // walking to the tree: it is ahead; walking away (out of it): it is behind
        final tx = 640 + 220 * dirn * (s.flag('away') ? -1 : 1);
        tree2(c, tx, 650, treeSize, t, sway: math.sin(t * 1.1) * 0.2);
        glow(c, tx, 430, 300, const C3(1, 0.8, 0.3), 0.25 + 0.1 * math.sin(t * 2));
      }
      if (ch?.kind == 'crow') {
        final y = 300 + 60 * math.sin(p * pi * 2);
        crow(c, x, y, 160, t, flap: math.sin(t * 22) * 0.8, look: dirn, blink: blinkAt(t, 3));
      } else {
        final lk = ch?.look ?? _lookOf(cast, name) ?? CharLook.malli;
        final stopAt = 0.95;
        if (s.flag('lamp')) {
          final hh = run ? 300.0 : 260.0, u = hh / 100;
          final fl = 1 + 0.1 * math.sin(t * 17);
          final lx = x + dirn * 18 * u, ly = 650 - 49 * u;
          glow(c, lx, ly - 2 * u, 160 * fl, const C3(1, 0.7, 0.3), 0.5);
        }
        // in the shop people are behind the counter: nearer and bigger, feet hidden
        final shop = place == 'shop';
        // a companion walks a step behind, in step
        final mate = ex['with'] as String?;
        final mk = mate == null ? null : (cast?.byName(mate)?.look ?? _lookOf(cast, mate));
        if (mk != null) {
          final mh = (run ? 300.0 : 260.0) * (mk.body == 'bala' || mk.body == 'malli' ? 0.84 : 1.0) * (shop ? 1.55 : 1.0);
          personSide(c, mk.body, x - dirn * 150, shop ? 700 : 650, mh,
              t: t,
              phase: (p < stopAt ? t * (run ? 2.0 : 0.95) : pyRound(stopAt * d * (run ? 2.0 : 0.95) * 2) / 2) + 0.5,
              run: run,
              blink: blinkAt(t, 2),
              dirn: dirn,
              charLook: mk);
        }
        if (shop && (lk.creature?.size ?? 1) < 0.75) shopCounter(c); // a small animal walks in front of it
        // a creature with wings can fly across instead
        final fly = s.flag('fly') && lk.creature != null;
        creatureFlap = fly ? 0.5 + 0.5 * math.sin(t * 20) : 0;
        personSide(c, lk.body, x, (shop ? 700 : 650) - (fly ? 200 + 30 * math.sin(p * pi * 2) : 0),
            (run && !fly ? 300 : 260) * (shop ? 1.55 : 1.0),
            t: t,
            phase: p < stopAt ? t * (run ? 2.0 : 0.95) : pyRound(stopAt * d * (run ? 2.0 : 0.95) * 2) / 2,
            run: run,
            blink: blinkAt(t, 1),
            dirn: dirn,
            carry: s.flag('lamp') ? (18, -46) : null,
            charLook: lk);
        creatureFlap = 0;
        if (place == 'shop' && (lk.creature?.size ?? 1) >= 0.75) shopCounter(c); // walking behind the counter
        if (s.flag('lamp')) {
          // a clay oil lamp sitting in the palm, the flame flickering
          final hh = run ? 300.0 : 260.0, u = hh / 100;
          final lx = x + dirn * 18 * u, ly = 650 - 49 * u;
          final fl = 1 + 0.12 * math.sin(t * 17) + 0.06 * math.sin(t * 29);
          c.moveTo(lx - 5 * u, ly);
          c.curveTo(lx - 4.5 * u, ly + 3.5 * u, lx + 4.5 * u, ly + 3.5 * u, lx + 5 * u, ly);
          c.curveTo(lx + 6.5 * u * dirn.sign, ly - 0.8 * u, lx + 7 * u, ly - 0.2 * u, lx + 5 * u, ly);
          c.closePath();
          fillStroke(c, const C3(0.62, 0.36, 0.18), lw: 0.5 * u);
          rgb(c, const C3(0.4, 0.22, 0.1));
          ell(c, lx, ly, 5 * u, 1.2 * u);
          c.fill();
          final fx = lx + dirn * 3.5 * u;
          rgb(c, const C3(1, 0.6, 0.15));
          c.moveTo(fx - 1.2 * u, ly - 0.3 * u);
          c.curveTo(fx - 1.4 * u, ly - 2.5 * u * fl, fx, ly - 4 * u * fl, fx + 0.2 * u, ly - 5 * u * fl);
          c.curveTo(fx + 0.6 * u, ly - 3.5 * u * fl, fx + 1.4 * u, ly - 2 * u * fl, fx + 1.2 * u, ly - 0.3 * u);
          c.closePath();
          c.fill();
          rgb(c, const C3(1, 0.95, 0.6));
          ell(c, fx, ly - 1.4 * u * fl, 0.6 * u, 1.2 * u * fl);
          c.fill();
        }
      }
    default:
      if (!paintMoreScenes(cv, s, t, pl, cast)) throw ArgumentError('Unknown shot type "$k"');
  }
}
