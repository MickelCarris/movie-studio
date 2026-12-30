// Creatures: aliens, birds, animals, spirits and robots that a script brings in.
// Each one is a small set of choices (body, colours, eyes, ears, tail...), drawn
// in the Golden Seed style, so the same choices always give the same creature.
// A creature is used through the same calls as a person (see person() in
// art.dart): it talks, blinks, walks, gives things, jumps and faints.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'art.dart';
import 'cx.dart';
import 'nature.dart' show fbm, noise;
import 'wardrobe.dart' show limb, lit, sheet;

const creaturePlans = {'biped', 'bird', 'quad', 'blob', 'snake', 'fish'};
const creatureHeads = {'round', 'egg', 'wide'};
const creatureEyes = {'round', 'cat', 'star', 'spiral', 'glow', 'button'};
const creatureEars = {'none', 'cat', 'floppy', 'pointed', 'round'};
const creatureTops = {'none', 'antennae', 'horns', 'crest', 'tuft'};
const creatureTails = {'none', 'short', 'long', 'bushy', 'feather'};
const creaturePatterns = {'none', 'spots', 'stripes'};
const creatureMouths = {'mouth', 'beak', 'snout'};

C3 _hex(String s) {
  final v = int.parse(s.substring(1), radix: 16);
  return C3(((v >> 16) & 255) / 255, ((v >> 8) & 255) / 255, (v & 255) / 255);
}

String _toHex(C3 k) =>
    '#${[k.r, k.g, k.b].map((v) => (v.clamp(0.0, 1.0) * 255).round().toRadixString(16).padLeft(2, '0')).join()}';

class CreatureEye {
  final String kind;
  final C3 color;
  final double size; // 0.5 to 1.6
  const CreatureEye(this.kind, this.color, [this.size = 1]);
  Map<String, Object> toJson() => {'kind': kind, 'color': _toHex(color), 'size': size};
}

class CreatureLook {
  final String plan, head, ears, top, tail, pattern, mouth;
  final double size; // 1 = as tall as a grown-up
  final double headSize;
  final C3 body, belly, accent; // accent: beak, horns, antennae tips, pattern
  final List<CreatureEye> eyes; // from left to right
  final bool wings, glow;
  final C3? scarf;
  const CreatureLook({
    this.plan = 'biped',
    this.head = 'round',
    this.ears = 'none',
    this.top = 'none',
    this.tail = 'none',
    this.pattern = 'none',
    this.mouth = 'mouth',
    this.size = 0.8,
    this.headSize = 1,
    this.body = const C3(0.4, 0.7, 0.5),
    this.belly = const C3(0.8, 0.9, 0.75),
    this.accent = const C3(0.95, 0.7, 0.2),
    this.eyes = const [CreatureEye('round', C3(0.3, 0.2, 0.1)), CreatureEye('round', C3(0.3, 0.2, 0.1))],
    this.wings = false,
    this.glow = false,
    this.scarf,
  });

  bool get flies => wings || plan == 'blob' || plan == 'fish';

  Map<String, Object> toJson() => {
        'plan': plan,
        'head': head,
        'ears': ears,
        'top': top,
        'tail': tail,
        'pattern': pattern,
        'mouth': mouth,
        'size': size,
        'head_size': headSize,
        'body': _toHex(body),
        'belly': _toHex(belly),
        'accent': _toHex(accent),
        'eyes': [for (final e in eyes) e.toJson()],
        'wings': wings,
        'glow': glow,
        if (scarf != null) 'scarf': _toHex(scarf!),
      };

  /// Reads a creature; an unknown or missing choice falls back on a safe one,
  /// so a slip in Gemini's answer never stops a film.
  factory CreatureLook.fromJson(Map j) {
    const d = CreatureLook();
    String pick(String k, Set<String> ok, String def) => ok.contains(j[k]) ? j[k] as String : def;
    double num_(Object? v, double def, double lo, double hi) {
      final n = v is num ? v.toDouble() : double.tryParse('$v');
      return n == null || !n.isFinite ? def : n.clamp(lo, hi).toDouble();
    }

    C3 color(Object? v, C3 def) => v is String && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(v) ? _hex(v) : def;
    final eyes = <CreatureEye>[
      if (j['eyes'] is List)
        for (final e in (j['eyes'] as List).take(5))
          if (e is Map)
            CreatureEye(creatureEyes.contains(e['kind']) ? e['kind'] as String : 'round',
                color(e['color'], const C3(0.35, 0.22, 0.1)), num_(e['size'], 1, 0.5, 1.6))
    ];
    return CreatureLook(
      plan: pick('plan', creaturePlans, d.plan),
      head: pick('head', creatureHeads, d.head),
      ears: pick('ears', creatureEars, d.ears),
      top: pick('top', creatureTops, d.top),
      tail: pick('tail', creatureTails, d.tail),
      pattern: pick('pattern', creaturePatterns, d.pattern),
      mouth: pick('mouth', creatureMouths, j['plan'] == 'bird' ? 'beak' : d.mouth),
      size: num_(j['size'], d.size, 0.25, 1.3),
      headSize: num_(j['head_size'], d.headSize, 0.7, 1.6),
      body: color(j['body'], d.body),
      belly: color(j['belly'], d.belly),
      accent: color(j['accent'], d.accent),
      eyes: eyes.isEmpty ? d.eyes : eyes,
      wings: j['wings'] == true,
      glow: j['glow'] == true,
      scarf: j['scarf'] == null ? null : color(j['scarf'], const C3(0.75, 0.2, 0.15)),
    );
  }
}

C3 _mix(C3 a, C3 b, double t) => C3(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t);
C3 _light(C3 k, [double t = 0.35]) => _mix(k, const C3(1, 0.97, 0.9), t);
C3 _dark(C3 k, [double m = 0.6]) => k * m;

/// The outline: dark ink, but lighter than the body on near-black creatures.
C3 _line(C3 k) => k.r + k.g + k.b < 0.55 ? const C3(0.02, 0.02, 0.04) : ink;

/// What the creature being drawn is covered with: 'fur', 'feathers', or '' (smooth).
String _coat = '';

/// Light on a coat: strands or small feathers, lighter and darker, lying one way.
C3 _coated(Cx c, C3 k, double f, double v, double nx, double ny, double size) {
  if (_coat == '') return lit(c, k, nx, ny, shine: 0.22, dark: 0.4);
  if (_coat == 'feathers') {
    final n = (size / 3.2).clamp(5.0, 14.0), row = v * n, i = row.floor(), q = row - i, a = f * n * 0.9 + (i.isOdd ? 0.5 : 0.0), g = (a - a.floor()) * 2 - 1, d = q + 0.4 * g * g;
    final rim = math.exp(-math.pow((d - 0.92) / 0.13, 2)), dark = math.exp(-math.pow((d - 1.12) / 0.1, 2));
    return lit(c, k, nx, ny, shine: 0.12, dark: 0.36) * (0.9 + 0.17 * rim - 0.2 * dark);
  }
  final strand = noise(f * size * 1.9 + 3 * v, v * size * 0.32), tuft = fbm(f * size * 0.34, v * size * 0.12 + 7, 3);
  return lit(c, k, nx + (strand - 0.5) * 0.34, ny + (tuft - 0.5) * 0.4, dark: 0.34) * (0.8 + 0.24 * strand + 0.16 * tuft);
}

void _ball(Cx c, double x, double y, double rx, double ry, C3 k, {double lw = 0.9}) {
  if (paintedFigures && lw > 0) {
    // a rounded, covered shape instead of a shiny ball
    sheet(c, (f, v) {
      final a = (v * 2 - 1).clamp(-1.0, 1.0), w = math.sqrt(math.max(0, 1 - a * a));
      return (x + (f * 2 - 1) * w * rx, y + a * ry);
    }, (f, v) {
      final a = v * 2 - 1, b = (f * 2 - 1) * math.sqrt(math.max(0, 1 - a * a));
      return _coated(c, k, (b + 1) / 2, v, b * 0.92, a * 0.85, math.max(rx, ry) * 2);
    }, cols: 40, rows: 40, edge: 0.6, line: _line(k));
    return;
  }
  if (paintedFigures) {
    // a lighter patch melts into the coat
    c.setSource(RadialGradient(x, y, math.max(rx, ry) * 0.2, x, y, math.max(rx, ry) * 1.02)
      ..stopRgba(0, k.r, k.g, k.b, 0.9)
      ..stopRgba(0.6, k.r, k.g, k.b, 0.7)
      ..stopRgba(1, k.r, k.g, k.b, 0));
    c.newPath();
    ell(c, x, y, rx, ry);
    c.fill();
    return;
  }
  final r = math.max(rx, ry);
  c.setSource(RadialGradient(x - rx * 0.35, y - ry * 0.45, r * 0.08, x, y, r * 1.1)
    ..stopRgb(0, _light(k).r, _light(k).g, _light(k).b)
    ..stopRgb(0.55, k.r, k.g, k.b)
    ..stopRgb(1, _dark(k, 0.68).r, _dark(k, 0.68).g, _dark(k, 0.68).b));
  c.newPath();
  ell(c, x, y, rx, ry);
  if (lw > 0) {
    c.fillPreserve();
    rgb(c, _line(k));
    c.setLineWidth(lw);
    c.stroke();
  } else {
    c.fill();
  }
}

void _limb(Cx c, double x0, double y0, double x1, double y1, double w0, double w1, C3 k) {
  if (paintedFigures) {
    final l = math.sqrt(math.pow(x1 - x0, 2) + math.pow(y1 - y0, 2));
    final ux = (x1 - x0) / math.max(0.01, l), uy = (y1 - y0) / math.max(0.01, l);
    limb(c, [(x0 - ux * w0 * 0.48, y0 - uy * w0 * 0.48, w0 * 0.12), (x0 - ux * w0 * 0.3, y0 - uy * w0 * 0.3, w0 * 0.78), (x0, y0, w0), ((x0 + x1) / 2, (y0 + y1) / 2, (w0 + w1) / 2), (x1, y1, w1), (x1 + ux * w1 * 0.4, y1 + uy * w1 * 0.4, w1 * 0.4)], k, 1, edge: 0.6, cols: 12, rows: 16, tint: (f, v, nx, ny) => _coated(c, k, f, v, nx, ny, math.max(l, w0)));
    return;
  }
  taper(c, x0, y0, x1, y1, w0 + 1.5, w1 + 1.5, _line(k), out: 0);
  taper(c, x0, y0, x1, y1, w0, w1, k, out: 0);
}

/// Where the head sits in the creature's own box (feet at 0, up is negative).
(double, double, double) _headOf(CreatureLook k) {
  final hs = k.headSize;
  return switch (k.plan) {
    'bird' => (0, -50 - 14 * hs, 17 * hs),
    'quad' => (24, -48 - 11 * hs, 15 * hs),
    'blob' => (0, -58, 25 * math.sqrt(hs)),
    'snake' => (9, -58 - 10 * hs, 13.5 * hs),
    'fish' => (6, -46, 23 * math.sqrt(hs)),
    _ => (0, -60 - 15 * hs, 17 * hs),
  };
}

/// Draws a creature with its feet at ([x], [y]). [h] is the height a grown-up
/// would have there. In close-ups (h of 500 or more, or [bust]) the head goes
/// where a person's head would be, whatever the creature's size.
void drawCreature(Cx c, CreatureLook k, double x, double y, double h,
    {double t = 0,
    double mouth = 0,
    double blink = 0,
    String expr = 'smile',
    Look look = (0, 0),
    Map<int, double>? arm,
    double flip = 1,
    double turn = 0,
    double? phase, // walking: 1 = one full step pair
    bool run = false,
    double flap = 0,
    bool bust = false}) {
  _coat = k.plan == 'quad' ? 'fur' : k.plan == 'bird' ? 'feathers' : '';
  final (hx, hy, hr) = _headOf(k);
  var s = h * k.size / 100, ox = x, oy = y;
  final close = bust || h >= 500;
  if (close) {
    // room above the head for antennae, horns and tall ears
    final tall = k.top == 'antennae' ? 0.75 : k.top == 'horns' || k.ears == 'cat' ? 0.9 : 1.0;
    s = h * 0.17 * tall / hr;
    ox = x - hx * s * flip;
    oy = y - (0.76 - (1 - tall) * 0.22) * h - hy * s;
  }
  final floatUp = k.plan == 'blob' || k.plan == 'fish' ? 5 + 2.5 * math.sin(t * 2) : 0.0;
  final step = phase == null ? 0.0 : math.sin(phase * 2 * pi);
  final bob = phase == null ? math.sin(t * 2.2) * 0.5 : step.abs() * (run ? 3.5 : 1.8);
  final up = floatUp + bob;
  final tw = (turn * flip).clamp(-1.0, 1.0).toDouble() * flip;

  // hands and shoulders for the scene (things held, handed over)
  final shoulderY = switch (k.plan) { 'bird' => -40.0, 'quad' => -34.0, 'blob' => -40.0, 'snake' => -44.0, 'fish' => -40.0, _ => -54.0 };
  final shoulderX = switch (k.plan) { 'bird' => 19.0, 'quad' => 20.0, 'blob' => 20.0, 'snake' => 8.0, 'fish' => 20.0, _ => 12.0 };
  final reach = switch (k.plan) { 'bird' => 20.0, 'quad' => 18.0, 'blob' => 15.0, 'snake' => 8.0, 'fish' => 14.0, _ => 25.0 };
  double ang(int side) {
    final a = arm?[side];
    if (a == null) return 0.28 + 0.05 * math.sin(t * 1.7 + side);
    return a.isNaN ? 0.28 : a;
  }

  for (final side in const [-1, 1]) {
    final sx = shoulderX * side, a = ang(side);
    shoulderPos[side] = (ox + sx * s * flip, oy + (shoulderY - up) * s);
    handPos[side] =
        (ox + (sx + side * math.sin(a) * reach) * s * flip, oy + (shoulderY - up + math.cos(a) * reach) * s);
  }
  markFocus(c, ox + hx * s * flip, oy + (hy - up) * s, hr * 1.6 * s);

  if (k.glow) glow(c, ox, oy - 45 * s, 85 * s, _light(k.body, 0.4), 0.42 + 0.08 * math.sin(t * 2.6));

  shadeFigure(c, ox, oy, 135 * s, () {
    c.save();
    c.translate(ox, oy);
    c.scale(s * flip, s);
    c.setLineCap(ui.StrokeCap.round);
    c.setLineJoin(ui.StrokeJoin.round);
    switch (k.plan) {
      case 'bird':
        _bird(c, k, t, up, step, phase != null, flap, ang);
      case 'quad':
        _quad(c, k, t, up, phase, run);
      case 'blob':
        _blob(c, k, t, up, ang);
      case 'snake':
        _snake(c, k, t, up, phase);
      case 'fish':
        _fish(c, k, t, up);
      default:
        _biped(c, k, t, up, phase, run, ang, flap);
    }
    _drawHead(c, k, hx + tw * 1.5, hy - up, hr, t, mouth, blink, expr, look, tw);
    c.restore();
  });
}

void _tail(Cx c, CreatureLook k, double x, double y, double t) {
  if (k.tail == 'none') return;
  final sw = math.sin(t * 2.4) * 0.16;
  c.save();
  c.translate(x, y);
  c.rotate(sw);
  switch (k.tail) {
    case 'short':
      _ball(c, -4, -2, 6, 5, k.body);
    case 'bushy':
      c.moveTo(2, 4);
      c.curveTo(-14, 8, -30, -4, -24, -26);
      c.curveTo(-12, -22, -6, -10, 4, -6);
      c.closePath();
      fillStroke(c, k.body, line: _line(k.body), lw: 0.9);
      c.moveTo(-24, -26);
      c.curveTo(-28, -18, -25, -12, -20, -10);
      c.curveTo(-18, -16, -18, -20, -24, -26);
      c.closePath();
      fillStroke(c, k.belly, line: k.belly, lw: 0);
    case 'long':
      for (final (w, col) in [(5.0, _line(k.body)), (3.6, k.body)]) {
        c.setLineWidth(w);
        rgb(c, col);
        c.moveTo(0, 0);
        c.curveTo(-14, 2, -22, -8, -20, -24);
        c.stroke();
      }
      _ball(c, -20, -25, 3.4, 3.4, k.accent, lw: 0.7);
    case 'feather':
      for (var i = 0; i < 4; i++) {
        c.save();
        c.rotate(0.55 - i * 0.26);
        c.moveTo(0, -3);
        c.curveTo(-12, -5, -22, -4, -28, 0);
        c.curveTo(-22, 4, -12, 4, 0, 3);
        c.closePath();
        fillStroke(c, i.isEven ? k.body : _light(k.body, 0.14), line: _line(k.body), lw: 0.7);
        c.restore();
      }
  }
  c.restore();
}

void _pattern(Cx c, CreatureLook k, double x, double y, double rx, double ry) {
  if (k.pattern == 'none') return;
  c.save();
  c.newPath();
  ell(c, x, y, rx * 0.97, ry * 0.97);
  c.clip();
  rgb(c, k.accent, 0.75);
  if (k.pattern == 'spots') {
    for (final (a, b, r) in const [(-0.7, -0.4, 0.17), (0.72, -0.25, 0.15), (-0.8, 0.3, 0.13), (0.75, 0.4, 0.17), (-0.3, -0.85, 0.12), (0.35, -0.8, 0.14)]) {
      ell(c, x + a * rx, y + b * ry, r * rx, r * rx);
      c.fill();
    }
  } else {
    c.setLineWidth(rx * 0.13);
    for (final b in const [-0.6, -0.15, 0.3, 0.7]) {
      for (final side in const [-1, 1]) {
        c.moveTo(x + side * rx * 1.05, y + b * ry);
        c.lineTo(x + side * rx * 0.55, y + (b + 0.12) * ry);
        c.stroke();
      }
    }
  }
  c.restore();
}

void _wing(Cx c, CreatureLook k, double x, double y, int side, double a, double len) {
  // a hanging wing; [a] lifts it out to the side like an arm
  c.save();
  c.translate(x, y);
  c.rotate(-side * a);
  final col = _mix(k.body, const C3(0.3, 0.35, 0.6), 0.12);
  c.moveTo(-side * 3.0, -5);
  c.curveTo(side * 9.0, -4, side * 11.0, len * 0.55, side * 3.0, len);
  c.curveTo(side * 0.5, len * 0.9, -side * 5.0, len * 0.55, -side * 3.0, -5);
  c.closePath();
  fillStroke(c, col, line: _line(k.body), lw: 0.9);
  rgb(c, _light(k.body, 0.4), 0.55);
  c.setLineWidth(0.8);
  for (var i = 0; i < 3; i++) {
    c.moveTo(side * (0.0 + i * 2.2), len * (0.35 + i * 0.05));
    c.curveTo(side * (1.0 + i * 2.2), len * 0.55, side * (1.5 + i * 1.5), len * 0.7, side * (1.2 + i), len * (0.88 - i * 0.07));
    c.stroke();
  }
  c.restore();
}

void _scarf(Cx c, CreatureLook k, double x, double y, double w, double t) {
  final s = k.scarf;
  if (s == null) return;
  c.moveTo(x + w * 0.35, y);
  c.curveTo(x + w * 0.5, y + 6, x + w * 0.42 + math.sin(t * 2) * 1.2, y + 12, x + w * 0.62, y + 17);
  c.lineTo(x + w * 0.2, y + 18);
  c.curveTo(x + w * 0.12, y + 10, x + w * 0.1, y + 6, x + w * 0.05, y);
  c.closePath();
  fillStroke(c, _dark(s, 0.82), lw: 0.8);
  _ball(c, x, y, w, 4.4, s, lw: 0.8);
}

void _biped(Cx c, CreatureLook k, double t, double up, double? phase, bool run, double Function(int) ang, double flap) {
  final ph = (phase ?? 0) * 2 * pi;
  _tail(c, k, -9, -30 - up, t);
  if (k.wings) {
    for (final side in const [-1, 1]) {
      _wing(c, k, side * 9.0, -52 - up, side, 1.15 + 0.25 * math.sin(t * 3) + flap * 0.7, 32);
    }
  }
  for (final side in const [-1, 1]) {
    final sw = phase == null ? 0.0 : math.sin(ph + (side > 0 ? 0 : pi)) * (run ? 13 : 8);
    final lift = phase == null ? 0.0 : math.max(0.0, math.cos(ph + (side > 0 ? 0 : pi))) * (run ? 8 : 4);
    _limb(c, side * 6.0, -30 - up, side * 6.5 + sw, -4 - lift, 7, 5, _dark(k.body, 0.92));
    _ball(c, side * 7.0 + sw + 1, -2.6 - lift, 6, 3.4, _dark(k.body, 0.85), lw: 0.8);
  }
  // body: narrow shoulders, round tummy
  final y = -42.0 - up;
  _ball(c, 0, y, 14, 18, k.body);
  _ball(c, 0, y + 4, 9, 11.5, k.belly, lw: 0);
  _pattern(c, k, 0, y, 14, 18);
  for (final side in const [-1, 1]) {
    final a = ang(side), sx = side * 12.0, sy = -54.0 - up;
    final ex = sx + side * math.sin(a) * 13 + side * 1.2, ey = sy + math.cos(a) * 13;
    final px = sx + side * math.sin(a) * 25, py = sy + math.cos(a) * 25;
    _limb(c, sx, sy, ex, ey, 5.4, 4.4, k.body);
    _limb(c, ex, ey, px, py, 4.4, 3.4, k.body);
    // three soft fingers
    for (final f in const [-0.6, 0.0, 0.6]) {
      _limb(c, px, py, px + side * math.sin(a + f) * 4.6, py + math.cos(a + f) * 4.6, 2.4, 1.9, k.body);
    }
    _ball(c, px, py, 2.8, 2.8, k.body, lw: 0);
  }
  _limb(c, 0, -57 - up, 0, -63 - up, 7, 6, k.body);
  _scarf(c, k, 0, -58 - up, 11, t);
}

void _bird(Cx c, CreatureLook k, double t, double up, double step, bool walking, double flap, double Function(int) ang) {
  c.save();
  c.translate(-13, -20 - up);
  _tail(c, k.tail == 'none' ? CreatureLook(tail: 'feather', body: k.body, belly: k.belly) : k, 0, 0, t);
  c.restore();
  final leg = _mix(k.accent, const C3(0.3, 0.22, 0.12), 0.35);
  for (final side in const [-1, 1]) {
    final sw = walking ? step * side * 6 : 0.0, lift = walking ? math.max(0.0, step * side) * 4 : 0.0;
    for (final (w, col) in [(3.4, ink), (2.2, leg)]) {
      rgb(c, col);
      c.setLineWidth(w);
      c.moveTo(side * 7.0, -14 - up);
      c.lineTo(side * 7.5 + sw, -2 - lift);
      c.stroke();
      for (final d in const [-4.5, 0.0, 4.5]) {
        c.moveTo(side * 7.5 + sw, -2 - lift);
        c.lineTo(side * 7.5 + sw + d, 0.8 - lift);
        c.stroke();
      }
    }
  }
  final y = -30.0 - up;
  _ball(c, 0, y, 21, 21, k.body);
  _ball(c, 0, y + 3, 13.5, 14.5, k.belly, lw: 0);
  _pattern(c, k, 0, y, 21, 21);
  // breast feathers
  c.setLineWidth(0.8);
  rgb(c, _light(k.belly, 0.4), 0.6);
  for (var r = 0; r < 3; r++) {
    for (var i = -1; i <= 1; i++) {
      final fx = i * 6.5 + (r.isOdd ? 3.2 : 0.0), fy = y - 3 + r * 5.5;
      c.newPath();
      c.arc(fx, fy, 2.4, 0.25, pi - 0.25);
      c.stroke();
    }
  }
  for (final side in const [-1, 1]) {
    _wing(c, k, side * 18.0, -40 - up, side, math.max(ang(side) * 0.9, flap.abs() * 1.9), 25);
  }
  _scarf(c, k, 0, -48 - up, 12, t);
}

void _quad(Cx c, CreatureLook k, double t, double up, double? phase, bool run) {
  final ph = (phase ?? 0) * 2 * pi;
  _tail(c, k, -30, -38 - up, t);
  void leg(double x, double off, C3 col) {
    final sw = phase == null ? 0.0 : math.sin(ph + off) * (run ? 13 : 8);
    final lift = phase == null ? 0.0 : math.max(0.0, math.cos(ph + off)) * (run ? 7 : 4);
    if (paintedFigures) {
      // shoulder or thigh, a joint that bends, a thin shank and a paw
      final hind = x < 0, kx = x + sw * 0.45 + (hind ? 3.4 + lift * 0.6 : 0.8 + lift), ky = -15.5 - up * 0.5 - lift * 0.5, hx = x + sw * 0.9 + (hind ? -2.6 : 0), hy = -8.5 - lift * 0.9;
      C3 coat(double f, double v, double nx, double ny) => _coated(c, col, f, v, nx, ny, 26);
      limb(c, [(x + (hind ? -1 : 1), -39 - up, 2), (x + (hind ? -0.5 : 1), -35.5 - up, hind ? 10.5 : 8), (x + (hind ? 1.5 : 1), -25 - up, hind ? 14 : 9.5), (kx, ky, 7.4), (hx, hy, 4.6), (x + sw, -3.4 - lift, 4.6)], col, 1, edge: 0.5, cols: 12, rows: 22, tint: coat);
      _ball(c, x + sw + 1.6, -2.4 - lift, 4.6, 2.7, col, lw: 0.8);
      c.setLineWidth(0.45);
      rgb(c, _dark(col, 0.4), 0.8);
      for (final q in const [2.4, 4.4]) {
        c.moveTo(x + sw + q, -2.9 - lift);
        c.lineTo(x + sw + q + 0.4, -0.9 - lift);
        c.stroke();
      }
      return;
    }
    _limb(c, x, -26 - up, x + sw, -3.5 - lift, 8.5, 5.5, col);
    _ball(c, x + sw + 1.5, -2.6 - lift, 5.2, 3, col, lw: 0.8);
  }

  final far = _dark(k.body, 0.74);
  leg(-18, pi, far);
  leg(18, 0, far);
  if (paintedFigures) {
    // back and belly: a deep chest, a drawn-in waist, strong haunches, and the neck
    limb(c, [(-35.5, -35.5 - up, 3), (-33.5, -36 - up, 13), (-26, -36.5 - up, 25), (-12, -36 - up, 24), (4, -34.5 - up, 27), (15, -36.5 - up, 27), (21, -44 - up, 20), (24, -53 - up, 15)], k.body, 1,
        edge: 0.6, cols: 34, rows: 60, tint: (f, v, nx, ny) => _coated(c, _mix(k.body, k.belly, ((ny - 0.25) / 0.5).clamp(0.0, 1.0) * 0.8 * (v < 0.8 ? 1 : 0.4)), f, v, nx, ny, 60));
    _pattern(c, k, -5, -35 - up, 27, 11.5);
    leg(-23, 0, k.body);
    leg(14, pi, k.body);
  } else {
    _ball(c, -3, -34 - up, 31, 15.5, k.body);
    _ball(c, -2, -27 - up, 23, 7.5, k.belly, lw: 0);
    _pattern(c, k, -3, -34 - up, 31, 15.5);
    leg(-23, 0, k.body);
    leg(14, pi, k.body);
    _limb(c, 16, -40 - up, 23, -52 - up, 15, 12, k.body);
  }
  _scarf(c, k, 20, -46 - up, 10, t);
}

/// A talking snake: the neck stands up in a slow S, the rest lies in curves on
/// the ground; when it moves, the curves run back along the body.
void _snake(Cx c, CreatureLook k, double t, double up, double? phase) {
  final run = phase == null ? t * 0.35 : phase * 2 * pi;
  final pts = <(double, double, double)>[]; // x, y, half width
  for (var i = 0; i <= 44; i++) {
    final u = i / 44; // 0 tail tip, 1 where the neck leaves the ground
    final a = 5.0 * math.sin(u * 9.5 + run) * (0.5 + 0.5 * u);
    pts.add((-62 + 66 * u, -6 + a, 1 + 5.6 * math.pow(u, 0.6)));
  }
  for (var i = 1; i <= 20; i++) {
    final u = i / 20;
    pts.add((4 + 9 * math.sin(u * 3.6) + 2.4 * u + math.sin(t * 1.3 + u * 2) * 1.6 * u, -6 - (52 + 6 * k.headSize) * u - up * u, 6.6 - 1.2 * u));
  }
  void body(double grow, C3 col, [double dx = 0]) {
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      taper(c, a.$1 + dx, a.$2, b.$1 + dx, b.$2, a.$3 * 2 + grow, b.$3 * 2 + grow, col, out: 0);
    }
  }

  body(1.8, _line(k.body));
  body(0, k.body);
  // light along the back, the pale belly up the front of the neck
  for (var i = 1; i < pts.length; i++) {
    final a = pts[i - 1], b = pts[i], neck = i > 45;
    taper(c, a.$1 + (neck ? 1.6 : 0), a.$2 + (neck ? 0 : a.$3 * 0.45), b.$1 + (neck ? 1.6 : 0), b.$2 + (neck ? 0 : b.$3 * 0.45),
        a.$3 * (neck ? 1.1 : 0.8), b.$3 * (neck ? 1.1 : 0.8), k.belly, out: 0);
    if (i.isEven && i < 45 && i > 6) {
      rgb(c, k.pattern == 'none' ? _dark(k.body, 0.62) : k.accent, 0.75);
      ell(c, b.$1, b.$2 - b.$3 * 0.42, 1.25, b.$3 * 0.42);
      c.fill();
    }
    if (neck && i.isEven) {
      rgb(c, _dark(k.belly, 0.7), 0.6);
      c.setLineWidth(0.6);
      c.moveTo(b.$1 - 2.2, b.$2);
      c.lineTo(b.$1 + 5, b.$2);
      c.stroke();
    }
  }
  _scarf(c, k, 11, -44 - up, 9, t);
}

/// A talking fish: the head and body are one, the tail and fins keep it afloat.
void _fish(Cx c, CreatureLook k, double t, double up) {
  final y = -46.0 - up, sw = math.sin(t * 5);
  c.save();
  c.translate(-22, y);
  c.scale(0.8 + 0.2 * sw, 1); // the tail swings to us and away
  c.moveTo(3, 0);
  c.curveTo(-12, -6, -20, -22, -30, -24);
  c.curveTo(-25, -10, -25, 10, -30, 24);
  c.curveTo(-20, 22, -12, 6, 3, 0);
  c.closePath();
  fillStroke(c, k.accent, line: _line(k.body), lw: 0.9);
  c.restore();
  c.moveTo(-14, y - 17);
  c.curveTo(-10, y - 36, 8, y - 38, 16, y - 20);
  c.closePath();
  fillStroke(c, k.accent, line: _line(k.body), lw: 0.9);
  for (final (x, d) in [(-6.0, 1.0), (14.0, 0.8)]) {
    c.save();
    c.translate(x, y + 19);
    c.rotate(0.35 * math.sin(t * 4 + x));
    c.moveTo(-5 * d, 0);
    c.curveTo(-9 * d, 10 * d, -4 * d, 16 * d, 3 * d, 15 * d);
    c.curveTo(5 * d, 8 * d, 5 * d, 4 * d, 5 * d, 0);
    c.closePath();
    fillStroke(c, k.accent, line: _line(k.body), lw: 0.8);
    c.restore();
  }
  _ball(c, -6, y, 25, 18, k.body);
  rgb(c, _dark(k.body, 0.7), 0.5);
  c.setLineWidth(0.7);
  for (var r = -2; r <= 2; r++) {
    for (var i = 0; i < 4; i++) {
      c.newPath();
      c.arc(-26 + i * 5.0 + (r.isOdd ? 2.5 : 0), y + r * 5.0, 2.8, -1.2, 1.2);
      c.stroke();
    }
  }
}

void _blob(Cx c, CreatureLook k, double t, double up, double Function(int) ang) {
  _tail(c, k, -14, -26 - up, t);
  final b = -4.0 - up;
  double w(double p) => math.sin(t * 2.6 + p) * 2.5;
  void path() {
    c.moveTo(-20, -58 - up);
    c.curveTo(-25, -36 - up, -24, -20 - up, -27 + w(0), b);
    c.curveTo(-20, b - 9, -14, b - 8, -9 + w(1), b + 2);
    c.curveTo(-4, b - 8, 4, b - 8, 9 + w(2), b + 2);
    c.curveTo(14, b - 8, 20, b - 9, 27 + w(3), b);
    c.curveTo(24, -20 - up, 25, -36 - up, 20, -58 - up);
    c.closePath();
  }

  c.setSource(LinearGradient(0, -80 - up, 0, b)
    ..stopRgba(0, k.body.r, k.body.g, k.body.b, 1)
    ..stopRgba(1, k.belly.r, k.belly.g, k.belly.b, 0.75));
  c.newPath();
  path();
  c.fillPreserve();
  rgb(c, _dark(k.body, 0.45));
  c.setLineWidth(0.9);
  c.stroke();
  _pattern(c, k, 0, -34 - up, 22, 16);
  for (final side in const [-1, 1]) {
    final a = ang(side) + 0.35, sx = side * 20.0, sy = -40.0 - up;
    _limb(c, sx, sy, sx + side * math.sin(a) * 15, sy + math.cos(a) * 15, 8, 5, k.body);
  }
  _scarf(c, k, 0, -34 - up, 21, t);
}

void _drawHead(Cx c, CreatureLook k, double x, double y, double r, double t, double mouth, double blink, String expr,
    Look look, double tw) {
  final (kx, ky) = switch (k.head) { 'egg' => (0.98, 1.14), 'wide' => (1.24, 0.92), _ => (1.0, 1.0) };
  final rx = r * kx, ry = r * ky;
  // ears and the things on top sit behind the head
  for (final side in const [-1, 1]) {
    final bx = x + side * rx * 0.72, by = y - ry * 0.62;
    final tip = math.sin(t * 1.9 + side) * r * 0.03;
    switch (k.ears) {
      case 'cat' || 'pointed':
        final len = k.ears == 'cat' ? 0.72 : 0.9;
        final out = k.ears == 'cat' ? 0.22 : 0.85;
        final yy = k.ears == 'cat' ? by : y - ry * 0.12;
        void tri(double q) {
          c.moveTo(bx - side * r * 0.42 * q, yy + r * 0.05);
          c.lineTo(bx + side * r * out * q + tip, yy - r * len * q);
          c.lineTo(bx + side * r * 0.24 * q, yy + r * 0.42);
          c.closePath();
        }
        tri(1);
        fillStroke(c, k.body, line: _line(k.body), lw: 0.9);
        tri(0.6);
        fillStroke(c, _mix(k.belly, const C3(0.9, 0.5, 0.5), 0.35), lw: 0);
      case 'floppy':
        c.save();
        c.translate(bx, by);
        c.rotate(-side * 0.35 + tip * 0.05);
        _ball(c, side * r * 0.28, r * 0.5, r * 0.3, r * 0.68, _dark(k.body, 0.78));
        c.restore();
      case 'round':
        _ball(c, bx + side * r * 0.08, by - r * 0.16, r * 0.4, r * 0.4, k.body);
        _ball(c, bx + side * r * 0.08, by - r * 0.16, r * 0.22, r * 0.22, _mix(k.belly, const C3(0.9, 0.5, 0.5), 0.35), lw: 0);
    }
    if (k.top == 'antennae') {
      final ax = x + side * r * 0.34, ay = y - ry * 0.86, sw = math.sin(t * 2.3 + side) * r * 0.08;
      final ex = ax + side * r * 0.34 + sw, ey = ay - r * 0.74;
      for (final (w, col) in [(r * 0.16, _line(k.body)), (r * 0.09, k.body)]) {
        rgb(c, col);
        c.setLineWidth(w);
        c.moveTo(ax, ay);
        c.curveTo(ax, ay - r * 0.35, ex - side * r * 0.18, ey + r * 0.12, ex, ey);
        c.stroke();
      }
      glow(c, ex, ey, r * 0.42, k.accent, 0.5);
      _ball(c, ex, ey, r * 0.15, r * 0.15, k.accent, lw: 0.7);
    } else if (k.top == 'horns') {
      c.moveTo(x + side * r * 0.24, y - ry * 0.84);
      c.curveTo(x + side * r * 0.3, y - ry * 1.2, x + side * r * 0.55, y - ry * 1.35, x + side * r * 0.72, y - ry * 1.38);
      c.curveTo(x + side * r * 0.74, y - ry * 1.1, x + side * r * 0.7, y - ry * 0.85, x + side * r * 0.6, y - ry * 0.68);
      c.closePath();
      fillStroke(c, k.accent, lw: 0.9);
    }
  }
  if (k.top == 'crest' || k.top == 'tuft') {
    final n = k.top == 'crest' ? 5 : 3;
    for (var i = 0; i < n; i++) {
      final f = (i - (n - 1) / 2) / n;
      final bx = x + f * r * 0.9, len = r * (k.top == 'crest' ? 0.62 : 0.5) * (1 - f.abs() * 0.7);
      c.moveTo(bx - r * 0.16, y - ry * 0.84);
      c.curveTo(bx - r * 0.1, y - ry * 0.95 - len * 0.6, bx + f * r * 0.3, y - ry * 0.92 - len,
          bx + f * r * 0.8 + math.sin(t * 2 + i) * r * 0.03, y - ry * 0.95 - len);
      c.curveTo(bx + r * 0.08, y - ry * 0.95 - len * 0.4, bx + r * 0.16, y - ry * 0.95, bx + r * 0.16, y - ry * 0.84);
      c.closePath();
      fillStroke(c, k.top == 'crest' ? k.accent : k.body, line: _line(k.body), lw: 0.7);
    }
  }
  _ball(c, x, y, rx, ry, k.body);
  if (k.pattern != 'none') _pattern(c, k, x, y - ry * 0.25, rx, ry * 0.75);

  final fx = x + tw * r * 0.24; // the face follows the turn
  if (k.mouth == 'beak') _ball(c, fx, y + ry * 0.16, rx * 0.74, ry * 0.62, _mix(k.body, k.belly, 0.55), lw: 0);

  // eyes
  final n = k.eyes.length;
  final base = switch (n) { 1 => 0.38, 2 => 0.3, 3 => 0.25, _ => 0.2 } * r;
  final wide = expr == 'surprised' ? 1.16 : 1.0;
  final lid = switch (expr) { 'dazed' => 0.42, 'smug' => 0.2, 'angry' => 0.22, _ => 0.0 };
  final shut = math.max(blink, 0.0);
  for (var i = 0; i < n; i++) {
    final e = k.eyes[i];
    final f = n == 1 ? 0.0 : -1 + 2 * i / (n - 1);
    final ex = fx + f * rx * (n == 2 ? 0.41 : n == 3 ? 0.56 : 0.66);
    final ey = y - ry * (n == 1 ? 0.2 : n == 2 ? 0.1 : 0.06 + 0.32 * (1 - f * f));
    final er = base * e.size * wide;
    _oneEye(c, k, e, ex, ey, er, shut, lid, look, t);
    // brow
    final b = switch (expr) { 'angry' => -0.4, 'worried' || 'confused' => 0.34, 'surprised' => -0.08, _ => 0.0 };
    // birds and animals only show brows when they feel something
    final calm = (k.plan == 'bird' || k.plan == 'quad') && b == 0;
    if (n <= 3 && expr != 'dazed' && !calm) {
      final side = f == 0 ? 0.0 : f.sign, lift = expr == 'surprised' ? 1.6 : 1.34;
      rgb(c, k.body.r + k.body.g + k.body.b < 0.8 ? _light(k.body, 0.4) : _dark(k.body, 0.42));
      c.setLineWidth(r * 0.075);
      c.moveTo(ex - er * 0.85, ey - er * lift - side * b * er);
      c.curveTo(ex - er * 0.3, ey - er * (lift + 0.2) - side * b * er * 0.3, ex + er * 0.3,
          ey - er * (lift + 0.2) + side * b * er * 0.3, ex + er * 0.85, ey - er * lift + side * b * er);
      c.stroke();
    }
  }
  _mouth(c, k, fx, y, r, ry, mouth, expr);
}

void _star(Cx c, double x, double y, double r, double rot) {
  for (var i = 0; i < 10; i++) {
    final a = rot - pi / 2 + i * pi / 5, q = i.isEven ? r : r * 0.45;
    i == 0 ? c.moveTo(x + math.cos(a) * q, y + math.sin(a) * q) : c.lineTo(x + math.cos(a) * q, y + math.sin(a) * q);
  }
  c.closePath();
}

void _oneEye(Cx c, CreatureLook k, CreatureEye e, double x, double y, double r, double blink, double lid, Look look, double t) {
  if (blink > 0.6) {
    rgb(c, k.body.r + k.body.g + k.body.b < 0.8 ? _light(k.body, 0.45) : _dark(k.body, 0.35));
    c.setLineWidth(r * 0.22);
    c.moveTo(x - r * 0.9, y);
    c.curveTo(x - r * 0.4, y + r * 0.4, x + r * 0.4, y + r * 0.4, x + r * 0.9, y);
    c.stroke();
    return;
  }
  if (e.kind == 'glow' || e.kind == 'star') glow(c, x, y, r * 2.1, e.color, 0.55 + 0.15 * math.sin(t * 3));
  if (e.kind == 'button') {
    _ball(c, x, y, r, r * 1.08, e.color, lw: r * 0.08);
    rgb(c, const C3(1, 1, 1));
    ell(c, x - r * 0.32, y - r * 0.38, r * 0.26, r * 0.3);
    c.fill();
    ell(c, x + r * 0.3, y + r * 0.34, r * 0.1, r * 0.1);
    c.fill();
  } else if (e.kind == 'glow') {
    c.setSource(RadialGradient(x, y, r * 0.1, x, y, r)
      ..stopRgb(0, 1, 1, 0.95)
      ..stopRgb(0.6, _light(e.color, 0.35).r, _light(e.color, 0.35).g, _light(e.color, 0.35).b)
      ..stopRgb(1, e.color.r, e.color.g, e.color.b));
    ell(c, x, y, r, r);
    c.fill();
  } else if (paintedFigures && e.kind != 'star' && e.kind != 'spiral' && const {'quad', 'bird', 'snake', 'fish'}.contains(k.plan)) {
    // an animal's eye: nearly all iris, dark rims, a deep pupil and a wet shine
    final q = r * 0.86, cv = c.cv, o = ui.Offset(x, y), pu = ui.Offset(x + look.$1 * q * 0.22, y + look.$2 * q * 0.2);
    cv.save();
    cv.transform(c.ctm.m4());
    cv.drawOval(ui.Rect.fromCenter(center: o, width: q * 2.35, height: q * 2.2), ui.Paint()..color = const ui.Color(0xFF120C0A));
    final a = _light(e.color, 0.35), b = _dark(e.color, 0.45);
    cv.drawCircle(o, q, ui.Paint()..shader = ui.Gradient.radial(o.translate(0, q * 0.35), q * 1.25, [col(a.r, a.g, a.b), col(e.color.r, e.color.g, e.color.b), col(b.r, b.g, b.b)], const [0, 0.55, 1]));
    cv.drawOval(ui.Rect.fromCenter(center: pu, width: e.kind == 'cat' ? q * 0.42 : q * 1.0, height: e.kind == 'cat' ? q * 1.6 : q * 1.0), ui.Paint()..color = const ui.Color(0xFF060404));
    cv.drawOval(ui.Rect.fromCenter(center: o.translate(-q * 0.32, -q * 0.38), width: q * 0.46, height: q * 0.4), ui.Paint()..color = const ui.Color(0xF2FFFFFF));
    cv.drawOval(ui.Rect.fromCenter(center: o.translate(q * 0.3, q * 0.42), width: q * 0.3, height: q * 0.16), ui.Paint()..color = const ui.Color(0x66FFFFFF));
    cv.restore();
  } else {
    c.setSource(RadialGradient(x - r * 0.2, y - r * 0.2, r * 0.2, x, y, r * 1.05)
      ..stopRgb(0, 1, 1, 0.98)
      ..stopRgb(1, 0.84, 0.85, 0.88));
    ell(c, x, y, r, r * 1.06);
    c.fillPreserve();
    rgb(c, const C3(0.1, 0.07, 0.07));
    c.setLineWidth(r * 0.1);
    c.stroke();
    c.save();
    ell(c, x, y, r, r * 1.06);
    c.clip();
    final ix = x + look.$1 * r * 0.34, iy = y + look.$2 * r * 0.34, ir = r * 0.68;
    c.setSource(RadialGradient(ix, iy + ir * 0.35, ir * 0.1, ix, iy, ir)
      ..stopRgb(0, _light(e.color, 0.5).r, _light(e.color, 0.5).g, _light(e.color, 0.5).b)
      ..stopRgb(0.7, e.color.r, e.color.g, e.color.b)
      ..stopRgb(1, _dark(e.color, 0.45).r, _dark(e.color, 0.45).g, _dark(e.color, 0.45).b));
    ell(c, ix, iy, ir, ir);
    c.fill();
    const pupil = C3(0.05, 0.03, 0.06);
    switch (e.kind) {
      case 'cat':
        rgb(c, pupil);
        ell(c, ix, iy, ir * 0.2, ir * 0.86);
        c.fill();
      case 'star':
        _star(c, ix, iy, ir * 0.78, math.sin(t) * 0.15);
        fillStroke(c, pupil, lw: 0);
      case 'spiral':
        rgb(c, pupil);
        c.setLineWidth(ir * 0.15);
        for (var i = 0; i <= 40; i++) {
          final a = i * 0.36 + t * 1.2, q = ir * 0.9 * i / 40;
          i == 0 ? c.moveTo(ix, iy) : c.lineTo(ix + math.cos(a) * q, iy + math.sin(a) * q);
        }
        c.stroke();
      default:
        rgb(c, pupil);
        ell(c, ix, iy, ir * 0.5, ir * 0.5);
        c.fill();
    }
    rgb(c, const C3(1, 1, 1));
    ell(c, ix - ir * 0.34, iy - ir * 0.4, ir * 0.24, ir * 0.24);
    c.fill();
    c.restore();
  }
  final cover = math.max(lid, blink);
  if (cover > 0.02) {
    // the lid comes down from above
    c.save();
    ell(c, x, y, r * 1.06, r * 1.12);
    c.clip();
    rgb(c, _dark(k.body, 0.88));
    c.rectangle(x - r * 1.2, y - r * 1.2, r * 2.4, r * 2.24 * cover + r * 0.14);
    c.fill();
    c.restore();
  }
}

void _mouth(Cx c, CreatureLook k, double x, double y, double r, double ry, double m, String expr) {
  final open = m.clamp(0.0, 1.0).toDouble();
  final my = y + ry * (k.eyes.length == 1 ? 0.62 : 0.5);
  if (k.mouth == 'beak') {
    final o = open * r * 0.3, by = y + ry * 0.3;
    if (open > 0.05) {
      c.moveTo(x - r * 0.22, by);
      c.lineTo(x + r * 0.22, by);
      c.lineTo(x, by + r * 0.3 + o);
      c.closePath();
      fillStroke(c, const C3(0.45, 0.12, 0.12), lw: 0.6);
    }
    c.moveTo(x - r * 0.2, by + o * 0.7);
    c.lineTo(x + r * 0.2, by + o * 0.7);
    c.lineTo(x, by + r * 0.24 + o);
    c.closePath();
    fillStroke(c, _dark(k.accent, 0.75), lw: 0.8);
    c.moveTo(x - r * 0.3, by + r * 0.02);
    c.curveTo(x - r * 0.16, by - r * 0.26, x + r * 0.16, by - r * 0.26, x + r * 0.3, by + r * 0.02);
    c.curveTo(x + r * 0.16, by + r * 0.1, x + r * 0.06, by + r * 0.2, x, by + r * 0.3);
    c.curveTo(x - r * 0.06, by + r * 0.2, x - r * 0.16, by + r * 0.1, x - r * 0.3, by + r * 0.02);
    c.closePath();
    fillStroke(c, k.accent, lw: 0.9);
    return;
  }
  var at = my;
  if (k.mouth == 'snout') {
    _ball(c, x, y + ry * 0.42, r * 0.52, r * 0.38, k.belly, lw: 0.6);
    _ball(c, x, y + ry * 0.24, r * 0.17, r * 0.12, const C3(0.16, 0.1, 0.1), lw: 0);
    at = y + ry * 0.55;
  }
  final w = r * 0.32;
  if (open > 0.06) {
    final o = r * (0.06 + 0.3 * open);
    c.setSource(RadialGradient(x, at, 1, x, at, w)
      ..stopRgb(0, 0.5, 0.12, 0.14)
      ..stopRgb(1, 0.26, 0.05, 0.08));
    ell(c, x, at, w * (0.95 - 0.25 * open), o);
    c.fillPreserve();
    rgb(c, const C3(0.12, 0.05, 0.05));
    c.setLineWidth(r * 0.05);
    c.stroke();
    c.save();
    ell(c, x, at, w * (0.95 - 0.25 * open), o);
    c.clip();
    rgb(c, const C3(0.88, 0.45, 0.45));
    ell(c, x, at + o * 0.85, w * 0.55, o * 0.6);
    c.fill();
    c.restore();
  } else {
    final bend = switch (expr) { 'smile' || 'smug' => 0.22, 'worried' || 'angry' => -0.16, _ => 0.05 } * r;
    rgb(c, k.body.r + k.body.g + k.body.b < 0.8 && k.mouth != 'snout' ? _light(k.body, 0.5) : const C3(0.2, 0.09, 0.09));
    c.setLineWidth(r * 0.07);
    c.moveTo(x - w, at - bend * 0.3);
    c.curveTo(x - w * 0.4, at + bend, x + w * 0.4, at + bend, x + w, at - bend * (expr == 'smug' ? 0.9 : 0.3));
    c.stroke();
  }
}
