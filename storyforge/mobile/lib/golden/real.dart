// Detailed drawings: things drawn from a reference photo, with smooth shapes,
// texture, light that belongs to the scene, a real cast shadow, and movement
// that follows how the real thing moves:
// - slither: the body follows the head's own track over the ground;
// - swim: the tail pushes, the wave grows from head to tail;
// - drive: the wheels turn exactly as far as the ground passes under them;
// - wind: leaves bend from their root, more at the tip, in uneven gusts;
// - roll, hop, walk, fly, hang, float.
// The older simple drawings (props.dart) are still painted the old way.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'cx.dart';
import 'props.dart';

const realFinishes = {'matte', 'soft', 'shiny', 'wet', 'metal', 'glass'};
const realTextures = {'none', 'veins', 'scales', 'speckles', 'fur', 'wood', 'ribs', 'rust', 'stone'};
const realMotions = {'still', 'slither', 'swim', 'drive', 'wind', 'roll', 'hop', 'walk', 'fly', 'hang', 'float'};

/// How the real thing moves.
class Motion {
  final String type;
  final double speed; // own lengths per second when it travels
  final double amount; // how big the movement is (1 = usual)
  final double waves; // bends along the body (slither, swim)
  final (double, double)? root; // where it is held or grows from (wind, hang)
  const Motion(this.type, {this.speed = 0.6, this.amount = 1, this.waves = 1.6, this.root});

  bool get travels => const {'slither', 'swim', 'drive', 'roll', 'hop', 'walk', 'fly', 'float'}.contains(type);

  Map<String, Object> toJson() => {
        'type': type,
        'speed': speed,
        'amount': amount,
        'waves': waves,
        if (root != null) 'root': [root!.$1, root!.$2],
      };

  static Motion fromJson(Object? j, String name) {
    if (j is! Map || !realMotions.contains(j['type'])) return motionFor(name);
    double n(String k, double d, double lo, double hi) {
      final v = j[k] is num ? (j[k] as num).toDouble() : d;
      return v.isFinite ? v.clamp(lo, hi).toDouble() : d;
    }

    final r = j['root'];
    return Motion(j['type'] as String,
        speed: n('speed', 0.6, 0.05, 4),
        amount: n('amount', 1, 0.1, 2.5),
        waves: n('waves', 1.6, 0.5, 4),
        root: r is List && r.length == 2 && r[0] is num && r[1] is num
            ? ((r[0] as num).toDouble().clamp(-20, 120).toDouble(), (r[1] as num).toDouble().clamp(-20, 120).toDouble())
            : null);
  }
}

/// What common things do, when nobody has said (works without internet).
Motion motionFor(String name) {
  bool w(String s) => RegExp('\\b($s)s?\\b').hasMatch(name.toLowerCase());
  if (w('snake|cobra|python|worm|eel|centipede')) return const Motion('slither', speed: 0.45);
  if (w('fish|shark|dolphin|whale|tadpole')) return const Motion('swim', speed: 0.8, waves: 0.9);
  if (w('auto|rickshaw|car|bus|lorry|truck|van|jeep|bike|motorbike|scooter|bicycle|cycle|cart|tractor|train')) {
    return const Motion('drive', speed: 1.1);
  }
  if (w('leaf|leave|tree|plant|grass|flag|flower|bush|branch|creeper|cloth|curtain')) return const Motion('wind');
  if (w('ball|coconut|wheel|stone|marble')) return const Motion('roll', speed: 1.5);
  if (w('frog|rabbit|grasshopper|kangaroo')) return const Motion('hop', speed: 1.2);
  if (w('cow|goat|dog|cat|horse|elephant|buffalo|lizard|ant|beetle|spider|deer|pig|sheep|camel|hen')) {
    return const Motion('walk', speed: 0.5);
  }
  if (w('bird|butterfly|bee|dragonfly|bat|mosquito|plane|helicopter|kite|spaceship|ufo|drone')) return const Motion('fly', speed: 0.9);
  if (w('boat|ship|raft')) return const Motion('float', speed: 0.35);
  if (w('swing|bell|lantern|pendulum')) return const Motion('hang');
  return const Motion('still');
}

/// Light in a place: where it comes from, its colour, how dark the rest is.
class SceneLight {
  final double dx, dy; // towards the light (x right, y down)
  final C3 color, ambient;
  final double tint; // how strongly the ambient colour covers things (0-1)
  final double shadowLength, shadow; // of a thing's height; strength 0-1
  final bool dark; // lamps matter
  const SceneLight(this.dx, this.dy, this.color, this.ambient, this.tint, this.shadowLength, this.shadow, this.dark);
}

const _day = SceneLight(-0.55, -0.83, C3(1, 0.96, 0.85), C3(1, 0.9, 0.75), 0.0, 0.5, 0.36, false);

SceneLight lightFor(String? place) => switch (place) {
      'square_eve' => const SceneLight(0.8, -0.5, C3(1, 0.72, 0.45), C3(0.25, 0.12, 0.35), 0.26, 1.0, 0.34, true),
      'village_night' || 'lane' || 'tree_door_night' || 'malli_night' || 'forest_night' =>
        const SceneLight(-0.45, -0.89, C3(0.72, 0.82, 1), C3(0.07, 0.1, 0.3), 0.42, 0.55, 0.42, true),
      'kitchen' || 'bedroom' => const SceneLight(-0.85, -0.4, C3(1, 0.78, 0.45), C3(0.16, 0.08, 0.12), 0.28, 0.7, 0.4, true),
      'tree_world' => const SceneLight(0, -1, C3(1, 0.85, 0.5), C3(0.3, 0.16, 0.05), 0.2, 0.3, 0.3, false),
      'forest' => const SceneLight(-0.4, -0.92, C3(1, 0.97, 0.75), C3(0.12, 0.25, 0.1), 0.14, 0.35, 0.34, false),
      'kitchen_day' || 'bedroom_day' || 'shop' || 'murugan_room' =>
        const SceneLight(-0.8, -0.6, C3(1, 0.95, 0.85), C3(0.35, 0.25, 0.18), 0.1, 0.4, 0.3, false),
      _ => _day,
    };

C3 _mix(C3 a, C3 b, double t) => C3(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t);
ui.Color _c(C3 k, [double a = 1]) => col(k.r, k.g, k.b, a);

/// Always the same "random" number for the same place (0..1).
double _rnd(int a, int b) {
  final v = math.sin(a * 127.1 + b * 311.7) * 43758.5453;
  return v - v.floorToDouble();
}

/// Uneven wind: gusts that never repeat exactly (-1..1, leaning one way).
double windAt(double t, [double phase = 0]) {
  final x = t + phase;
  return 0.35 * math.sin(x * 0.9) + 0.3 * math.sin(x * 1.7 + 1.3) + 0.2 * math.sin(x * 2.9 + 0.4) + 0.12 * math.sin(x * 5.3);
}

typedef _Warp = ui.Offset Function(double x, double y);

/// Smooth or straight outline of a part in the 100 x 100 box, as many points.
List<(double, double)> _outline(PropPart p) {
  final out = <(double, double)>[];
  switch (p.shape) {
    case 'ellipse':
      final cx = p.x + p.w / 2, cy = p.y + p.h / 2;
      for (var i = 0; i < 40; i++) {
        final a = i * 2 * pi / 40;
        out.add((cx + math.cos(a) * p.w / 2, cy + math.sin(a) * p.h / 2));
      }
    case 'rect':
      final r = math.min(p.round, math.min(p.w, p.h) / 2);
      void corner(double cx, double cy, double a0) {
        final n = r > 0.05 ? 5 : 0;
        for (var i = 0; i <= n; i++) {
          final a = a0 + (n == 0 ? 0 : i / n * pi / 2);
          out.add((cx + math.cos(a) * r, cy + math.sin(a) * r));
        }
      }
      void side(double x0, double y0, double x1, double y1) {
        for (var i = 1; i < 6; i++) {
          out.add((x0 + (x1 - x0) * i / 6, y0 + (y1 - y0) * i / 6)); // so a long part can bend
        }
      }
      corner(p.x + p.w - r, p.y + p.h - r, 0);
      side(p.x + p.w - r, p.y + p.h, p.x + r, p.y + p.h);
      corner(p.x + r, p.y + p.h - r, pi / 2);
      side(p.x, p.y + p.h - r, p.x, p.y + r);
      corner(p.x + r, p.y + r, pi);
      side(p.x + r, p.y, p.x + p.w - r, p.y);
      corner(p.x + p.w - r, p.y + r, pi * 1.5);
      side(p.x + p.w, p.y + r, p.x + p.w, p.y + p.h - r);
    default:
      final q = p.points, n = q.length, closed = p.shape != 'line' && p.shape != 'curve';
      final smooth = p.shape == 'path' || p.shape == 'curve';
      if (!smooth) {
        for (var i = 0; i < (closed ? n : n - 1); i++) {
          final a = q[i], b = q[(i + 1) % n];
          for (var k = 0; k < 4; k++) {
            out.add((a.$1 + (b.$1 - a.$1) * k / 4, a.$2 + (b.$2 - a.$2) * k / 4));
          }
        }
        if (!closed) out.add(q.last);
        return out;
      }
      (double, double) at(int i) => closed ? q[(i + n) % n] : q[i.clamp(0, n - 1)];
      for (var i = 0; i < (closed ? n : n - 1); i++) {
        final a = at(i - 1), b = at(i), c = at(i + 1), d = at(i + 2);
        final steps = n > 24 ? 4 : 8;
        for (var k = 0; k < steps; k++) {
          final t = k / steps, t2 = t * t, t3 = t2 * t;
          double f(double a, double b, double c, double d) =>
              0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (3 * b - a - 3 * c + d) * t3);
          out.add((f(a.$1, b.$1, c.$1, d.$1), f(a.$2, b.$2, c.$2, d.$2)));
        }
      }
      if (!closed) out.add(q.last);
  }
  return out;
}

final _outlines = Expando<List<(double, double)>>();

/// Paints a detailed drawing standing on the ground at ([x], [groundY]).
/// [travel]: pixels it has moved so far, so wheels, wave and steps fit the ground.
void drawReal(Cx c, PropDef p, double x, double groundY, double height, double t,
    {bool flip = false, bool shadow = true, double travel = 0, bool moving = false, SceneLight light = _day}) {
  final cv = c.cv;
  final w = height * p.aspect, h = height;
  final mo = p.motion ?? const Motion('still');
  final s = flip ? -1.0 : 1.0;
  final lx = light.dx * s, ly = light.dy; // the light, seen from inside the mirrored drawing

  cv.save();
  cv.transform(c.ctm.m4());
  cv.translate(x, groundY);
  cv.scale(s, 1);

  // whole-body movement
  var ox = 0.0, oy = 0.0, tilt = 0.0, sx = 1.0, sy = 1.0;
  var pivot = ui.Offset.zero;
  final am = mo.amount;
  switch (mo.type) {
    case 'drive':
      // engine shake standing still; the springs give on uneven ground
      oy = moving
          ? (math.sin(travel * 0.031) + 0.6 * math.sin(travel * 0.083 + 1)) * h * 0.005 * am
          : math.sin(t * 38) * h * 0.0012;
      tilt = moving ? math.sin(travel * 0.031 + 0.8) * 0.006 * am : 0;
    case 'roll':
      pivot = ui.Offset(0, -h / 2);
      tilt = travel / (h / 2);
    case 'hop':
      if (moving) {
        final q = travel / (w * 1.1) % 1;
        oy = -4 * q * (1 - q) * h * 0.55 * am;
        final sq = math.max(0.0, 1 - math.min(q, 1 - q) * 9); // squash as it lands and pushes off
        sy = 1 - 0.18 * sq + (sq == 0 ? 0.06 : 0);
        sx = 2 - sy;
        tilt = (q - 0.5) * 0.35;
      } else {
        sy = 1 + math.sin(t * 5) * 0.012; // breathing
      }
    case 'walk':
      oy = moving ? -math.sin(travel / (h * 0.42) * 2 * pi).abs() * h * 0.018 * am : 0;
      if (!moving) sy = 1 + math.sin(t * 2.4) * 0.008;
    case 'fly':
      oy = math.sin(t * 2.1) * h * 0.06 - (moving ? math.sin(t * 13) * h * 0.02 : 0);
      tilt = moving ? -0.06 : math.sin(t * 1.3) * 0.03;
    case 'swim':
      oy = math.sin(t * 1.3) * h * 0.06;
      tilt = math.sin(t * 1.3 + 1.2) * 0.05;
      pivot = ui.Offset(0, -h / 2);
    case 'float':
      oy = math.sin(t * 1.5) * h * 0.025;
      tilt = math.sin(t * 1.1 + 0.7) * 0.03 * am;
    case 'hang':
      final r = mo.root ?? (50, 0);
      pivot = ui.Offset((r.$1 - 50) / 100 * w, (r.$2 - 100) / 100 * h);
      tilt = math.sin(t * 2.2) * 0.12 * am + windAt(t) * 0.04;
  }
  ui.Offset body(double px, double py) {
    // squash and tilt about the pivot, then lift
    var a = px * sx - pivot.dx, b = py * sy - pivot.dy;
    if (tilt != 0) {
      final cs = math.cos(tilt), sn = math.sin(tilt);
      final a2 = a * cs - b * sn;
      b = a * sn + b * cs;
      a = a2;
    }
    return ui.Offset(a + pivot.dx + ox, b + pivot.dy + oy);
  }

  // bending of the drawing itself
  final spine = ((p.spine ?? 50) - 100) / 100 * h;
  final k = 2 * pi * mo.waves / w;
  List<double>? squeeze;
  if (mo.type == 'swim') {
    // seen from the side, a tail that swings to us and away looks shorter
    final beat = t * (moving ? 9.0 : 4.5);
    squeeze = List.filled(33, 0);
    for (var i = 31; i >= 0; i--) {
      final u = (31 - i) / 32; // 0 at the head, 1 at the tail
      final ang = (moving ? 1.0 : 0.6) * am * math.pow(u, 1.6) * math.sin(beat - u * mo.waves * 2 * pi * 0.6);
      squeeze[i] = squeeze[i + 1] + math.cos(ang);
    }
  }
  _Warp warpOf(PropPart q, int index) {
    ui.Offset place(double x0, double y0) {
      final px = (x0 - 50) / 100 * w, py = (y0 - 100) / 100 * h;
      switch (mo.type) {
        case 'slither':
          // the ground track y = f(world x): every part of the body goes where the head went
          final near = ((px / w + 0.5)).clamp(0.0, 1.0);
          final a = h * 0.36 * am * (1 - 0.4 * near * near);
          final ph = k * (px + travel);
          final yy = a * math.sin(ph), slope = a * k * math.cos(ph);
          final n = math.sqrt(1 + slope * slope), off = py - spine;
          return body(px - off * slope / n * 0.6, spine + yy + off / n);
        case 'swim':
          final u = ((px / w + 0.5) * 32).clamp(0.0, 32.0);
          final i = math.min(31, u.floor()), f = u - i;
          final len = squeeze![i] + (squeeze[i + 1] - squeeze[i]) * f; // from the head backwards
          return body(w / 2 - len / 32 * w, py);
        case 'wind':
          final r = q.pivot ?? mo.root ?? (50, 100);
          final rx = (r.$1 - 50) / 100 * w, ry = (r.$2 - 100) / 100 * h;
          final vx = px - rx, vy = py - ry;
          final d = math.sqrt(vx * vx + vy * vy) / math.max(w, h);
          final ang = windAt(t * 1.2, index * 0.7) * 0.32 * am * q.bend * math.pow(d, 1.25);
          final cs = math.cos(ang), sn = math.sin(ang);
          return ui.Offset(rx + vx * cs - vy * sn, ry + vx * sn + vy * cs);
        default:
          return body(px, py);
      }
    }

    final (cx0, cy0) = q.pivot ?? q.centre;
    double? turn;
    var squashY = 1.0, squashX = 1.0;
    switch (q.move) {
      case 'spin':
        // a wheel on the ground turns by distance; a fan turns by time
        final r = (100 - cy0) / 100 * h;
        turn = mo.type == 'drive' ? travel / math.max(r, 4) : t * 5;
      case 'sway':
        turn = windAt(t, index * 0.7) * 0.16;
      case 'leg':
        turn = moving ? math.sin(travel / (h * 0.42) * 2 * pi + q.phase * 2 * pi) * 0.42 * am : 0;
      case 'flap':
        squashY = moving || mo.type == 'fly' ? math.cos(t * (p.sizeM != null && p.sizeM! < 0.2 ? 30 : 13) + q.phase * 2 * pi) : 0.95;
      case 'fin':
        turn = math.sin(t * 5 + q.phase * 2 * pi) * 0.3;
      case 'flick':
        final f = (t * 0.55 + q.phase) % 1; // a snake's tongue: out twice, quickly, then in
        squashX = f < 0.22 ? math.sin(f / 0.22 * 2 * pi).abs() : 0;
    }
    if (turn == null && squashY == 1 && squashX == 1) return place;
    final cs = math.cos(turn ?? 0), sn = math.sin(turn ?? 0);
    final ax = w / 100, ay = h / 100;
    return (x0, y0) {
      final vx = (x0 - cx0) * ax * squashX, vy = (y0 - cy0) * ay * squashY;
      return place(cx0 + (vx * cs - vy * sn) / ax, cy0 + (vx * sn + vy * cs) / ay);
    };
  }

  // outlines of this frame
  final paths = <ui.Path>[];
  final warps = <_Warp>[];
  for (var i = 0; i < p.parts.length; i++) {
    final q = p.parts[i];
    final f = warpOf(q, i);
    final pts = _outlines[q] ??= _outline(q);
    final path = ui.Path();
    if (q.shape == 'line' || q.shape == 'curve') {
      _ribbon(path, [for (final (a, b) in pts) f(a, b)], q.width / 100 * h, (q.widthEnd ?? q.width) / 100 * h);
    } else {
      for (var j = 0; j < pts.length; j++) {
        final o = f(pts[j].$1, pts[j].$2);
        j == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      path.close();
    }
    paths.add(path);
    warps.add(f);
  }

  // the shadow: the thing's own shape laid on the ground, away from the light
  if (shadow && !p.isPlace) {
    final air = mo.type == 'fly' || mo.type == 'swim' ? 0.5 : 1.0;
    final sh = ui.Paint()
      ..color = ui.Color.fromRGBO(0, 0, 0, light.shadow * air);
    final reach = -lx * light.shadowLength;
    final b = _union(paths);
    final flat = mo.type == 'slither'; // it lies on the ground: the shadow is right beside the body
    cv.saveLayer(ui.Rect.fromLTRB(b.left - h * 1.6, math.min(-h, b.top) - h * 0.3, b.right + h * 1.6, h * 0.8), sh);
    cv.transform(flat
        ? Aff(1, 0, 0, 1, -lx * h * 0.06, h * 0.1).m4()
        : Aff(1, 0, -reach, 0.2, 0, h * 0.004).m4()); // up in the drawing = further along the ground
    final black = ui.Paint()
      ..color = const ui.Color(0xFF120A10)
      ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, math.max(1.2, h * 0.014));
    for (var i = 0; i < paths.length; i++) {
      final q = p.parts[i];
      if (q.opacity > 0.6 && q.move != 'glow' && !q.inside && paths[i].getBounds().longestSide > h * 0.08) cv.drawPath(paths[i], black);
    }
    cv.restore();
    // darkest where it touches the ground
    var g0 = 1e9, g1 = -1e9;
    if (air == 1 && !flat) {
      for (var i = 0; i < p.parts.length; i++) {
        for (final (a, c) in _outlines[p.parts[i]]!) {
          if (c < 95.5) continue;
          final o = warps[i](a, c);
          g0 = math.min(g0, o.dx);
          g1 = math.max(g1, o.dx);
        }
      }
    }
    if (g1 > g0) {
      final cw = (g1 - g0) * 0.56;
      cv.drawOval(
          ui.Rect.fromCenter(center: ui.Offset((g0 + g1) / 2, h * 0.004), width: cw * 2, height: math.max(3, h * 0.05)),
          ui.Paint()
            ..color = ui.Color.fromRGBO(18, 8, 12, light.shadow * 0.8)
            ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, math.max(1.5, h * 0.018)));
    }
  }

  final whole = _union(paths).inflate(h * 0.03);
  cv.saveLayer(whole, ui.Paint());
  ui.Path? solid; // the last solid part, for what is painted on it
  final fine = height > 130; // small in the picture: skip what nobody can see
  for (var i = 0; i < p.parts.length; i++) {
    final q = p.parts[i];
    if (q.inside && solid != null) {
      cv.save();
      cv.clipPath(solid);
      _part(cv, q, paths[i], warps[i], w, h, lx, ly, light, i, fine, p.isPlace);
      cv.restore();
    } else {
      _part(cv, q, paths[i], warps[i], w, h, lx, ly, light, i, fine, p.isPlace);
      if (q.opacity == 1) solid = paths[i];
    }
  }
  if (!p.isPlace && light.tint > 0) {
    // the colour of the air in this place, stronger away from the light
    cv.drawRect(
        whole,
        ui.Paint()
          ..blendMode = ui.BlendMode.srcATop
          ..shader = ui.Gradient.linear(
              whole.center + ui.Offset(lx, ly) * whole.longestSide * 0.5,
              whole.center - ui.Offset(lx, ly) * whole.longestSide * 0.5,
              [_c(light.color, light.tint * 0.35), _c(light.ambient, light.tint), _c(light.ambient, math.min(0.85, light.tint * 1.5))],
              [0, 0.4, 1]));
  }
  cv.restore();

  // lamps shine after everything else: they are not darkened by the night
  for (var i = 0; i < p.parts.length; i++) {
    final q = p.parts[i];
    if (q.move != 'glow') continue;
    final b = paths[i].getBounds();
    final fl = 1 + 0.02 * math.sin(t * 11 + i);
    final r = math.max(b.longestSide, h * 0.03) * (light.dark ? 5.5 : 1.8) * fl;
    void shine(ui.Offset o, double rr, double a, [double flat = 1]) {
      cv.save();
      cv.translate(o.dx, o.dy);
      cv.scale(1, flat);
      cv.drawCircle(
          ui.Offset.zero,
          rr,
          ui.Paint()
            ..blendMode = ui.BlendMode.plus
            ..shader = ui.Gradient.radial(ui.Offset.zero, rr, [_c(q.color, a), _c(q.color, a * 0.3), _c(q.color, 0)], [0, 0.4, 1]));
      cv.restore();
    }

    shine(b.center, r, light.dark ? 0.6 : 0.25);
    if (light.dark) {
      cv.drawPath(paths[i], ui.Paint()..color = _c(_mix(q.color, const C3(1, 1, 0.95), 0.6)));
      if (!p.isPlace && b.center.dy < -h * 0.3) shine(ui.Offset(b.center.dx, 0), -b.center.dy * 0.75, 0.34, 0.2); // the pool on the ground
    }
  }
  cv.restore();
}

/// Light from a lamp on whoever stands near it: call after the people are drawn.
void lampOnScene(Cx c, PropDef p, double x, double groundY, double height, SceneLight light) {
  if (!light.dark) return;
  for (final q in p.parts.where((q) => q.move == 'glow').take(2)) {
    final (cx, cy) = q.centre;
    final gx = x + (cx - 50) / 100 * height * p.aspect, gy = groundY - (100 - cy) / 100 * height;
    c.cv.save();
    c.cv.transform(c.ctm.m4());
    final r = math.max(height * 0.95, 150.0);
    c.cv.drawCircle(
        ui.Offset(gx, gy),
        r,
        ui.Paint()
          ..blendMode = ui.BlendMode.softLight
          ..shader = ui.Gradient.radial(ui.Offset(gx, gy), r, [_c(_mix(q.color, const C3(1, 1, 0.9), 0.4), 0.85), _c(q.color, 0)]));
    c.cv.restore();
  }
}

ui.Rect _union(List<ui.Path> l) {
  var r = l.first.getBounds();
  for (final p in l.skip(1)) {
    r = r.expandToInclude(p.getBounds());
  }
  return r;
}

void _ribbon(ui.Path path, List<ui.Offset> q, double w0, double w1) {
  final a = <ui.Offset>[], b = <ui.Offset>[];
  for (var i = 0; i < q.length; i++) {
    final d = q[math.min(i + 1, q.length - 1)] - q[math.max(i - 1, 0)];
    final n = d.distance < 1e-6 ? const ui.Offset(0, 1) : ui.Offset(-d.dy, d.dx) / d.distance;
    final hw = math.max(0.25, (w0 + (w1 - w0) * i / (q.length - 1)) / 2);
    a.add(q[i] + n * hw);
    b.add(q[i] - n * hw);
  }
  path.addPolygon([...a, ...b.reversed], true);
  path.fillType = ui.PathFillType.nonZero;
}

void _part(ui.Canvas cv, PropPart q, ui.Path path, _Warp f, double w, double h, double lx, double ly, SceneLight light, int seed,
    bool fine, bool place) {
  final b = path.getBounds();
  if (b.isEmpty) return;
  final size = b.shortestSide, big = b.longestSide;
  final base = q.color, second = q.color2;
  final thin = q.shape == 'line' || q.shape == 'curve' || size < h * 0.02;
  final layer = q.opacity < 1;
  if (layer) cv.saveLayer(b.inflate(2 + q.softEdge / 100 * h * 3), ui.Paint()..color = ui.Color.fromRGBO(0, 0, 0, q.opacity));

  final backdrop = place && b.width * b.height > w * h * 0.25;
  if (!q.shade || backdrop) {
    cv.drawPath(
        path,
        ui.Paint()
          ..shader = second == null
              ? null
              : ui.Gradient.linear(_from(b, q.blend), _to(b, q.blend), [_c(base), _c(second)])
          ..maskFilter = q.softEdge > 0 ? ui.MaskFilter.blur(ui.BlurStyle.normal, q.softEdge / 100 * h) : null
          ..color = _c(base));
  } else {
    // own colours first (a mango goes from green to yellow to red)
    cv.drawPath(
        path,
        ui.Paint()
          ..shader = second == null ? null : ui.Gradient.linear(_from(b, q.blend), _to(b, q.blend), [_c(base), _c(second)])
          ..color = _c(base));
    cv.save();
    cv.clipPath(path);
    if (q.texture != 'none' && fine) _texture(cv, q, b, f, h, seed);
    // then the light: bright where it faces the light, darker on the far side
    final centre = b.center, reach = big * 0.62;
    final metal = q.finish == 'metal', glassy = q.finish == 'glass';
    final far = _mix(_mix(base, second ?? base, 0.5) * 0.3, const C3(0.12, 0.08, 0.2), 0.35);
    final up = q.finish == 'soft' ? 0.22 : 0.34;
    final round = !thin && b.width / b.height < 2.4 && b.height / b.width < 2.4 && q.shape != 'rect' && q.shape != 'polygon';
    if (round) {
      cv.drawRect(
          b.inflate(1),
          ui.Paint()
            ..shader = ui.Gradient.radial(centre + ui.Offset(lx * b.width, ly * b.height) * 0.28, big * 0.78,
                [_c(light.color, up), _c(light.color, up * 0.3), _c(far, 0), _c(far, 0.55), _c(far, 0.78)], [0, 0.25, 0.42, 0.85, 1]));
    } else {
      // long and flat things: light across them (a pole is a cylinder)
      final across = b.height > b.width * 2.4 ? ui.Offset(lx.sign, 0) * b.width * 0.5
          : b.width > b.height * 2.4 ? const ui.Offset(0, -1) * b.height * 0.5
          : ui.Offset(lx * b.width, ly * b.height) * 0.6;
      final stops = metal
          ? (const [0.0, 0.18, 0.3, 0.5, 0.72, 0.86, 1.0], [_c(far, 0.15), _c(light.color, 0.6), _c(light.color, 0.1), _c(far, 0.12), _c(far, 0.6), _c(far, 0.35), _c(far, 0.7)])
          : (const [0.0, 0.3, 0.55, 1.0], [_c(light.color, up), _c(light.color, up * 0.35), _c(far, 0.05), _c(far, 0.62)]);
      cv.drawRect(b.inflate(1), ui.Paint()..shader = ui.Gradient.linear(centre + across, centre - across, stops.$2, stops.$1));
    }
    if (!thin && fine && size > h * 0.05) {
      // soft dark edge on the shadow side, a thin bright one towards the light
      final e = math.min(size * 0.16, h * 0.03);
      cv.drawPath(
          path.shift(ui.Offset(lx, ly) * e * 0.55),
          ui.Paint()
            ..style = ui.PaintingStyle.stroke
            ..strokeWidth = e * 1.5
            ..color = _c(far, 0.34)
            ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, e * 0.6));
      cv.drawPath(
          path.shift(ui.Offset(-lx, -ly) * e * 0.3),
          ui.Paint()
            ..style = ui.PaintingStyle.stroke
            ..strokeWidth = e * 0.4
            ..color = _c(light.color, q.finish == 'soft' ? 0.1 : 0.2)
            ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, e * 0.25));
    }
    if (glassy) {
      final d = ui.Offset(b.width * 0.5, 0);
      for (final (o, ww, a) in const [(0.28, 0.13, 0.5), (0.5, 0.05, 0.32)]) {
        final x0 = b.left + b.width * o;
        cv.drawPath(
            ui.Path()..addPolygon([
              ui.Offset(x0, b.top), ui.Offset(x0 + b.width * ww, b.top),
              ui.Offset(x0 + b.width * ww, b.bottom) - d * 0.5, ui.Offset(x0, b.bottom) - d * 0.5,
            ], true),
            ui.Paint()..color = ui.Color.fromRGBO(255, 255, 255, a));
      }
    } else if ((q.finish == 'shiny' || q.finish == 'wet') && !thin) {
      final o = centre + ui.Offset(lx * b.width, ly * b.height) * 0.3;
      void spot(ui.Offset at, double rw, double rh, double a, double blur) => cv.drawOval(
          ui.Rect.fromCenter(center: at, width: rw, height: rh),
          ui.Paint()
            ..color = _c(_mix(light.color, const C3(1, 1, 1), 0.7), a)
            ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, blur));
      spot(o, b.width * 0.26, b.height * 0.18, 0.62, math.max(0.6, size * 0.045));
      if (q.finish == 'wet') {
        spot(o + ui.Offset(b.width * 0.2, -b.height * 0.03), b.width * 0.09, b.height * 0.06, 0.8, math.max(0.3, size * 0.012));
        spot(centre - ui.Offset(lx * reach * 0.5, ly * b.height * 0.36), b.width * 0.3, b.height * 0.05, 0.25, size * 0.03);
      }
    }
    cv.restore();
  }
  if (q.shade && !backdrop && q.softEdge == 0) {
    // the edge line is the thing's own colour, darkened, so it sits beside the inked characters
    cv.drawPath(
        path,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeJoin = ui.StrokeJoin.round
          ..strokeWidth = place ? math.max(0.6, h * 0.0016) : math.max(0.7, h * (thin ? 0.0028 : 0.0052))
          ..color = _c(_mix(base * 0.26, const C3(0.1, 0.05, 0.05), 0.35), thin ? 0.6 : 0.9));
  }
  if (layer) cv.restore();
}

ui.Offset _from(ui.Rect b, String way) => switch (way) {
      'right' => b.centerLeft,
      'up' => b.bottomCenter,
      'corner' => b.topLeft,
      _ => b.topCenter,
    };
ui.Offset _to(ui.Rect b, String way) => switch (way) {
      'right' => b.centerRight,
      'up' => b.topCenter,
      'corner' => b.bottomRight,
      _ => b.bottomCenter,
    };

/// Surface detail, drawn in the thing's own box so it bends along with it.
void _texture(ui.Canvas cv, PropPart q, ui.Rect b, _Warp f, double h, int seed) {
  final pts = _outlines[q]!;
  var x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
  for (final (a, c) in pts) {
    x0 = math.min(x0, a);
    y0 = math.min(y0, c);
    x1 = math.max(x1, a);
    y1 = math.max(y1, c);
  }
  final tw = x1 - x0, th = y1 - y0;
  final dark = q.texColor ?? q.color * 0.55, pale = q.texColor ?? _mix(q.color, const C3(1, 1, 0.8), 0.5);
  final u = h / 100;
  ui.Paint line(C3 k, double a, double ww) => ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..strokeCap = ui.StrokeCap.round
    ..strokeWidth = math.max(0.5, ww * u)
    ..color = _c(k, a);
  ui.Path curve(List<(double, double)> l) {
    final p = ui.Path();
    for (var i = 0; i < l.length; i++) {
      final o = f(l[i].$1, l[i].$2);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p;
  }

  switch (q.texture) {
    case 'veins':
      // a middle rib from root to tip, side veins sweeping towards the tip
      final a = q.ribFrom ?? (tw > th ? (x0, (y0 + y1) / 2) : ((x0 + x1) / 2, y1));
      final z = q.ribTo ?? (tw > th ? (x1, (y0 + y1) / 2) : ((x0 + x1) / 2, y0));
      final m = q.ribMid ?? ((a.$1 + z.$1) / 2, (a.$2 + z.$2) / 2);
      (double, double) rib(double t) {
        final s = 1 - t;
        // through the middle point
        final cx = 2 * m.$1 - (a.$1 + z.$1) / 2, cy = 2 * m.$2 - (a.$2 + z.$2) / 2;
        return (s * s * a.$1 + 2 * s * t * cx + t * t * z.$1, s * s * a.$2 + 2 * s * t * cy + t * t * z.$2);
      }
      final len = math.max(tw, th);
      for (var i = 1; i < 26; i++) {
        final t = i / 26, p0 = rib(t), p1 = rib(math.min(1, t + 0.02));
        final dx = p1.$1 - p0.$1, dy = p1.$2 - p0.$2, n = math.sqrt(dx * dx + dy * dy) + 1e-6;
        for (final side in const [-1, 1]) {
          final ox = -dy / n * side, oy = dx / n * side, l = len * 0.3;
          cv.drawPath(
              curve([
                for (var j = 0; j <= 5; j++)
                  (p0.$1 + ox * l * j / 5 + dx / n * l * 0.32 * (j / 5) * (j / 5), p0.$2 + oy * l * j / 5 + dy / n * l * 0.32 * (j / 5) * (j / 5))
              ]),
              line(i.isEven ? dark : pale, i.isEven ? 0.35 : 0.3, 0.35));
        }
      }
      cv.drawPath(curve([for (var j = 0; j <= 20; j++) rib(j / 20)]), line(dark, 0.5, 1.9));
      cv.drawPath(curve([for (var j = 0; j <= 20; j++) rib(j / 20)]), line(pale, 0.95, 1.1));
    case 'scales':
      final n = (math.max(tw, th) / math.max(1.3, math.min(tw, th) / 9)).clamp(8, 70).toInt();
      final d = math.max(tw, th) / n;
      for (var r = 0; r * d * 0.8 < th + d; r++) {
        for (var i = 0; i < tw / d + 1; i++) {
          final cx = x0 + (i + (r.isOdd ? 0.5 : 0)) * d, cy = y0 + r * d * 0.8;
          cv.drawPath(curve([for (var j = 0; j <= 4; j++) (cx + math.cos(-1.35 + j * 0.675) * d * 0.52, cy + math.sin(-1.35 + j * 0.675) * d * 0.5)]),
              line(dark, 0.6, 0.4));
        }
      }
    case 'speckles':
      for (var i = 0; i < 90; i++) {
        final o = f(x0 + _rnd(i, seed) * tw, y0 + _rnd(i + 200, seed) * th);
        cv.drawCircle(o, math.max(0.5, u * (0.25 + 0.3 * _rnd(i, 7))), ui.Paint()..color = _c(pale, 0.55));
      }
    case 'stone' || 'rust':
      for (var i = 0; i < 46; i++) {
        final o = f(x0 + _rnd(i, seed) * tw, y0 + _rnd(i + 99, seed) * th), r = u * (1 + 4 * _rnd(i, 3));
        cv.drawOval(ui.Rect.fromCenter(center: o, width: r * 2, height: r * 1.3),
            ui.Paint()
              ..color = _c(q.texture == 'rust' ? (q.texColor ?? const C3(0.5, 0.24, 0.1)) : i.isEven ? dark : pale, 0.16)
              ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, r * 0.4));
      }
    case 'fur':
      for (var i = 0; i < 260; i++) {
        final a = x0 + _rnd(i, seed) * tw, c = y0 + _rnd(i + 500, seed) * th;
        cv.drawPath(curve([(a, c), (a - 1.2, c + 1.1), (a - 2.6, c + 1.7)]), line(i % 3 == 0 ? pale : dark, 0.32, 0.3));
      }
    case 'wood':
      final along = tw > th;
      for (var i = 1; i < 9; i++) {
        final v = i / 9;
        cv.drawPath(
            curve([
              for (var j = 0; j <= 12; j++)
                along
                    ? (x0 + tw * j / 12, y0 + th * (v + 0.05 * math.sin(j * 0.9 + i * 2 + seed)))
                    : (x0 + tw * (v + 0.05 * math.sin(j * 0.9 + i * 2 + seed)), y0 + th * j / 12)
            ]),
            line(dark, 0.4, 0.4));
      }
    case 'ribs':
      final along = tw > th;
      for (var i = 1; i < 12; i++) {
        final v = i / 12;
        cv.drawPath(curve(along ? [(x0 + tw * v, y0), (x0 + tw * v, y1)] : [(x0, y0 + th * v), (x1, y0 + th * v)]), line(dark, 0.4, 0.45));
      }
  }
}

/// Under the water: where a fish is really seen swimming.
void paintUnderwater(ui.Canvas cv, double t) {
  const all = ui.Rect.fromLTWH(0, 0, 1280, 720);
  cv.drawRect(
      all,
      ui.Paint()
        ..shader = ui.Gradient.linear(ui.Offset.zero, const ui.Offset(0, 720),
            const [ui.Color(0xFF9ED9C8), ui.Color(0xFF3F9A97), ui.Color(0xFF1C5566), ui.Color(0xFF123848)], const [0, 0.25, 0.7, 1]));
  for (var i = 0; i < 7; i++) {
    // sunlight coming down in moving shafts
    final x = 80.0 + i * 190 + 30 * math.sin(t * 0.5 + i * 1.9), w = 40.0 + 34 * _rnd(i, 4);
    cv.drawPath(
        ui.Path()..addPolygon([ui.Offset(x, -10), ui.Offset(x + w, -10), ui.Offset(x + w * 2.4 - 190, 640), ui.Offset(x - 210, 640)], true),
        ui.Paint()
          ..blendMode = ui.BlendMode.plus
          ..shader = ui.Gradient.linear(ui.Offset(x, 0), ui.Offset(x - 150, 640),
              [ui.Color.fromRGBO(220, 255, 225, 0.13 + 0.05 * math.sin(t * 1.1 + i * 2)), const ui.Color(0x00DCFFE1)])
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 14));
  }
  final bed = ui.Path()..moveTo(0, 720);
  for (var x = 0; x <= 1280; x += 40) {
    bed.lineTo(x.toDouble(), 650 + 16 * math.sin(x * 0.008) + 6 * math.sin(x * 0.031));
  }
  bed.lineTo(1280, 720);
  cv.drawPath(
      bed..close(),
      ui.Paint()
        ..shader = ui.Gradient.linear(const ui.Offset(0, 630), const ui.Offset(0, 720), const [ui.Color(0xFF6D7A5A), ui.Color(0xFF2F4038)]));
  for (var i = 0; i < 26; i++) {
    final x = _rnd(i, 1) * 1280, r = 6 + 18 * _rnd(i, 2);
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, 690 - 26 * _rnd(i, 3)), width: r * 2, height: r * 1.1),
        ui.Paint()..color = col(0.3 + 0.2 * _rnd(i, 5), 0.38 + 0.1 * _rnd(i, 6), 0.33, 0.8));
  }
  for (var i = 0; i < 22; i++) {
    // water weed, bending more at the top
    final x = _rnd(i, 11) * 1280, len = 70 + 170 * _rnd(i, 12);
    final p = ui.Path()..moveTo(x, 680);
    for (var k = 1; k <= 8; k++) {
      final u = k / 8;
      p.lineTo(x + math.sin(t * 1.2 + i + u * 2.4) * 26 * u * u, 680 - len * u);
    }
    cv.drawPath(
        p,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 5 + 5 * _rnd(i, 13)
          ..strokeCap = ui.StrokeCap.round
          ..strokeJoin = ui.StrokeJoin.round
          ..color = col(0.12 + 0.12 * _rnd(i, 14), 0.42 + 0.18 * _rnd(i, 15), 0.28, 0.85));
  }
}

/// Bubbles rising from ([x], [y]).
void paintBubbles(ui.Canvas cv, double x, double y, double t) {
  for (var i = 0; i < 7; i++) {
    final a = (t * 0.45 + i / 7) % 1, r = 3 + 6 * _rnd(i, 21);
    final o = ui.Offset(x + 14 * math.sin(a * 9 + i), y - a * 260);
    cv.drawCircle(o, r, ui.Paint()..color = ui.Color.fromRGBO(230, 255, 250, 0.2 * (1 - a)));
    cv.drawCircle(
        o,
        r,
        ui.Paint()
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = ui.Color.fromRGBO(240, 255, 255, 0.7 * (1 - a)));
  }
}

const underwaterLight = SceneLight(-0.2, -0.98, C3(0.85, 1, 0.92), C3(0.05, 0.32, 0.38), 0.2, 0, 0, false);

/// A river across the front of the picture, for boats.
void paintRiver(ui.Canvas cv, double t) {
  final top = ui.Path()..moveTo(0, 720);
  for (var x = 0; x <= 1280; x += 32) {
    top.lineTo(x.toDouble(), 606 + 5 * math.sin(x * 0.011 + 1) + 1.5 * math.sin(x * 0.03 + t * 1.6));
  }
  top.lineTo(1280, 720);
  cv.drawPath(
      top..close(),
      ui.Paint()
        ..shader = ui.Gradient.linear(const ui.Offset(0, 600), const ui.Offset(0, 720), const [ui.Color(0xF0A9C9C4), ui.Color(0xF5437F8C), ui.Color(0xFF255566)], const [0, 0.35, 1]));
  for (var i = 0; i < 40; i++) {
    // broken lines of light, longer towards us
    final v = _rnd(i, 31), y = 614 + 100 * v, w = 20 + 60 * v;
    final x = (_rnd(i, 32) * 1400 + t * (10 + 24 * v)) % 1400 - 60;
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, y), width: w, height: 1.5 + 2 * v),
        ui.Paint()..color = ui.Color.fromRGBO(235, 250, 245, 0.18 + 0.22 * math.sin(t * 1.8 + i).abs()));
  }
}
