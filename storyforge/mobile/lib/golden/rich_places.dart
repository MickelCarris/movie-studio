// The village places, painted in detail: clay-tiled roofs, lime walls with red
// bands, raised porches, real palm fronds, fields and hills in the haze, and the
// light of the hour on everything. Windows, shelves, the well, the lamps and the
// ground line are exactly where the old flat places had them, so every shot
// still fits. Each place is painted once and kept, so detail costs no film time.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'art.dart' show leaf;
import 'cx.dart';
import 'places4.dart' show brassLamp, paintChart;
import 'pyrandom.dart';

/// Off = the old flat places.
bool richPlaces = true;

const richPlaceNames = {
  'square', 'square_eve', 'village_night', 'lane', 'forest', 'forest_night', 'kitchen', 'kitchen_day', 'bedroom', 'bedroom_day', 'malli_night', //
  'shop', 'murugan_room', 'tree_world', 'tree_door', 'tree_door_night',
};

/// The hour: sky, the colour of the light and of the shade, and where it comes from.
class _Hour {
  final List<C3> sky; // top, middle, horizon
  final C3 light, shade; // multiply: what the light and the shade do to a colour
  final double sx, sy; // the sun or moon
  final double haze; // how much far things melt into the horizon
  final bool lamps, stars;
  const _Hour(this.sky, this.light, this.shade, this.sx, this.sy, this.haze, {this.lamps = false, this.stars = false});

  C3 lit(C3 k, double f) {
    final t = f.clamp(0.0, 1.0);
    return C3(k.r * (shade.r + (light.r - shade.r) * t), k.g * (shade.g + (light.g - shade.g) * t), k.b * (shade.b + (light.b - shade.b) * t));
  }

  C3 far(C3 k, double d) => _mix(k, sky[2], (haze * d).clamp(0.0, 0.95));
}

const _morning = _Hour([C3(0.36, 0.58, 0.82), C3(0.68, 0.8, 0.88), C3(0.99, 0.88, 0.7)], C3(1.1, 1.02, 0.88), C3(0.56, 0.56, 0.68), 300, 250, 0.75);
const _dusk = _Hour([C3(0.13, 0.12, 0.33), C3(0.5, 0.27, 0.45), C3(0.97, 0.55, 0.32)], C3(0.95, 0.62, 0.5), C3(0.3, 0.24, 0.42), 760, 470, 0.6,
    lamps: true, stars: true);
const _lane = _Hour([C3(0.2, 0.17, 0.42), C3(0.55, 0.32, 0.47), C3(0.95, 0.58, 0.4)], C3(1.0, 0.72, 0.56), C3(0.4, 0.32, 0.47), 1000, 430, 0.5, lamps: true);
const _night = _Hour([C3(0.02, 0.04, 0.13), C3(0.06, 0.11, 0.27), C3(0.15, 0.22, 0.38)], C3(0.42, 0.52, 0.78), C3(0.13, 0.16, 0.32), 980, 140, 0.6,
    lamps: true, stars: true);
const _wood = _Hour([C3(0.42, 0.5, 0.45), C3(0.9, 0.75, 0.42), C3(1, 0.86, 0.5)], C3(1.15, 0.98, 0.62), C3(0.38, 0.42, 0.4), 880, 430, 0.8);

C3 _mix(C3 a, C3 b, double t) => C3(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t);
ui.Color _c(C3 k, [double a = 1]) => col(k.r, k.g, k.b, a);
ui.Paint _fill(C3 k, [double a = 1, double blur = 0]) => ui.Paint()
  ..color = _c(k, a)
  ..maskFilter = blur > 0 ? ui.MaskFilter.blur(ui.BlurStyle.normal, blur) : null;
ui.Paint _pen(C3 k, double w, [double a = 1, double blur = 0]) => ui.Paint()
  ..style = ui.PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = ui.StrokeCap.round
  ..strokeJoin = ui.StrokeJoin.round
  ..color = _c(k, a)
  ..maskFilter = blur > 0 ? ui.MaskFilter.blur(ui.BlurStyle.normal, blur) : null;
ui.Rect _r(double x, double y, double w, double h) => ui.Rect.fromLTWH(x, y, w, h);
ui.Path _poly(List<(double, double)> p) => ui.Path()..addPolygon([for (final (a, b) in p) ui.Offset(a, b)], true);
ui.Paint _down(ui.Rect r, List<C3> k, [List<double>? stops]) =>
    ui.Paint()..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [for (final x in k) _c(x)], stops);
void _shine(ui.Canvas cv, double x, double y, double r, C3 k, double a, [ui.BlendMode m = ui.BlendMode.plus]) => cv.drawCircle(
    ui.Offset(x, y),
    r,
    ui.Paint()
      ..blendMode = m
      ..shader = ui.Gradient.radial(ui.Offset(x, y), r, [_c(k, a), _c(k, a * 0.35), _c(k, 0)], [0, 0.4, 1]));

/// Places painted in layers, for depth (2.5D): the further away, the slower a
/// layer moves with the camera.
const layeredPlaces = {'square', 'square_eve', 'village_night', 'lane', 'forest', 'forest_night', 'tree_world', 'tree_door', 'tree_door_night'};

/// How much each layer follows the camera: sky, far, near.
const layerDepth = [0.3, 0.58, 1.0];

int? _only; // the layer being painted; null = the whole picture
bool _on(int layer) => _only == null || _only == layer;

void paintRichLayer(Cx c, String name, int layer) {
  _only = layer;
  try {
    paintRichPlace(c, name);
  } finally {
    _only = null;
  }
}

/// Small life in the air, over the painted layers and behind the people.
void paintAir(ui.Canvas cv, String name, double t, double z, double cx, double cy) {
  double rnd(int a, int b) {
    final v = math.sin(a * 127.1 + b * 311.7) * 43758.5453;
    return v - v.floorToDouble();
  }

  cv.save();
  cv.translate(640, 360);
  cv.scale(z);
  cv.translate(-cx, -cy);
  switch (name) {
    case 'square' || 'square_eve':
      // a few birds going home
      for (var i = 0; i < 5; i++) {
        final x = (rnd(i, 1) * 1500 + t * (26 + 9 * rnd(i, 2))) % 1500 - 100, y = 150 + 120 * rnd(i, 3) + 8 * math.sin(t * 0.8 + i), s = 6.0 + 5 * rnd(i, 4);
        final f = math.sin(t * 7 + i * 2) * 0.6;
        cv.drawPath(
            ui.Path()
              ..moveTo(x - s, y - s * f)
              ..quadraticBezierTo(x - s * 0.4, y - s * 0.5 * f - s * 0.25, x, y)
              ..quadraticBezierTo(x + s * 0.4, y - s * 0.5 * f - s * 0.25, x + s, y - s * f),
            _pen(name == 'square' ? const C3(0.22, 0.24, 0.32) : const C3(0.12, 0.08, 0.16), 1.6, 0.75));
      }
      if (name == 'square') {
        for (var i = 0; i < 26; i++) {
          // dust shining in the sun
          final x = (rnd(i, 5) * 1300 + t * 7) % 1300, y = 380 + 300 * rnd(i, 6) + 10 * math.sin(t * 0.7 + i);
          cv.drawCircle(ui.Offset(x, y), 0.8 + 1.2 * rnd(i, 7), _fill(const C3(1, 0.96, 0.8), 0.25 + 0.3 * math.sin(t * 1.3 + i * 2).abs()));
        }
      }
    case 'tree_world':
      for (var i = 0; i < 70; i++) {
        // golden dust rising
        final q = (rnd(i, 1) + t * (0.015 + 0.03 * rnd(i, 2))) % 1;
        final x = rnd(i, 3) * 1280 + 26 * math.sin(t * 0.6 + i), a = math.sin(q * pi);
        cv.drawCircle(ui.Offset(x, 700 - 700 * q), 1 + 2.2 * rnd(i, 4), _fill(const C3(1, 0.93, 0.6), 0.75 * a));
      }
    case 'tree_door':
      for (var i = 0; i < 7; i++) {
        // a golden leaf now and then
        final q = (rnd(i, 1) + t * (0.05 + 0.03 * rnd(i, 2))) % 1, sw = math.sin(t * 1.5 + i * 2.1);
        cv.save();
        cv.translate(rnd(i, 3) * 1280 + 50 * sw, 60 + 640 * q);
        cv.rotate(sw * 0.9 + i);
        cv.scale(1, 0.3 + 0.6 * math.cos(t * 1.9 + i).abs());
        cv.drawOval(ui.Rect.fromCenter(center: ui.Offset.zero, width: 22, height: 10), _fill(const C3(0.93, 0.74, 0.22), 0.95));
        cv.restore();
      }
    case 'village_night' || 'tree_door_night' || 'forest_night':
      for (var i = 0; i < 22; i++) {
        final a = math.max(0.0, math.sin(t * 1.4 + i * 1.7));
        final x = rnd(i, 1) * 1280 + 30 * math.sin(t * 0.5 + i), y = 470 + 220 * rnd(i, 2) + 18 * math.sin(t * 0.8 + i * 2);
        cv.drawCircle(ui.Offset(x, y), 7, _fill(const C3(0.75, 1, 0.35), 0.22 * a, 4));
        cv.drawCircle(ui.Offset(x, y), 1.7, _fill(const C3(0.95, 1, 0.65), a));
      }
    case 'forest':
      for (var i = 0; i < 14; i++) {
        // leaves coming down, rocking as they fall
        final q = (rnd(i, 1) + t * (0.05 + 0.04 * rnd(i, 2))) % 1, sw = math.sin(t * 1.6 + i * 2.1);
        cv.save();
        cv.translate(rnd(i, 3) * 1280 + 46 * sw + 40 * q, -20 + 740 * q);
        cv.rotate(sw * 0.9 + i);
        cv.scale(1, 0.35 + 0.6 * math.cos(t * 2 + i).abs());
        cv.drawOval(ui.Rect.fromCenter(center: ui.Offset.zero, width: 15, height: 7), _fill(const [C3(0.8, 0.5, 0.18), C3(0.7, 0.62, 0.2), C3(0.45, 0.55, 0.2)][i % 3], 0.95));
        cv.restore();
      }
      for (var i = 0; i < 40; i++) {
        final x = (rnd(i, 5) * 1300 + t * 6) % 1300, y = 150 + 480 * rnd(i, 6) - 8 * math.sin(t * 0.6 + i);
        cv.drawCircle(ui.Offset(x, y), 0.9 + 1.5 * rnd(i, 7), _fill(const C3(1, 0.95, 0.65), 0.55 * math.sin(t * 1.1 + i * 2).abs()));
      }
  }
  cv.restore();
}

/// The dark edge and wash of light, over all layers.
void paintRichFinish(ui.Canvas cv, String name) {
  final (h, e) = switch (name) {
    'square' => (_morning, 0.42),
    'square_eve' => (_dusk, 0.42),
    'lane' => (_lane, 0.5),
    'forest' => (_wood, 0.6),
    'forest_night' => (_night, 0.5),
    'tree_world' => (_hollow, 0.55),
    'tree_door' => (_morning, 0.4),
    _ => (_night, 0.6),
  };
  _finish(cv, h, edge: e);
}

void paintRichPlace(Cx c, String name) {
  final cv = c.cv;
  cv.save();
  cv.transform(c.ctm.m4());
  cv.clipRect(_r(0, 0, 1280, 720));
  switch (name) {
    case 'square':
      _square(cv, _morning);
    case 'square_eve':
      _square(cv, _dusk);
    case 'village_night':
      _wellYard(cv, _night);
    case 'lane':
      _street(cv, _lane);
    case 'forest':
      _forest(cv, _wood);
    case 'forest_night':
      _forest(cv, _night, night: true);
    case 'kitchen' || 'kitchen_day':
      _kitchen(cv, day: name == 'kitchen_day');
    case 'bedroom' || 'bedroom_day':
      _bedroom(cv, day: name == 'bedroom_day');
    case 'malli_night':
      _malliRoom(cv);
    case 'shop':
      _shop(cv);
    case 'murugan_room':
      _muruganRoom(cv);
    case 'tree_world':
      _treeWorld(cv, _hollow);
    case 'tree_door' || 'tree_door_night':
      _treeDoor(cv, name == 'tree_door' ? _morning : _night, night: name != 'tree_door');
  }
  cv.restore();
}

// ------------------------------------------------------------------ outdoors

void _sky(ui.Canvas cv, _Hour h, PyRandom r) {
  if (!_on(0)) return;
  cv.drawRect(_r(0, 0, 1280, 720), _down(_r(0, 0, 1280, 560), h.sky, [0, 0.5, 1]));
  if (h.stars) {
    for (var i = 0; i < 230; i++) {
      final y = 380 * math.pow(r.random(), 1.4).toDouble();
      cv.drawCircle(ui.Offset(r.uniform(0, 1280), y), r.uniform(0.4, 1.5), _fill(const C3(1, 1, 0.94), r.uniform(0.25, 0.9) * (1 - y / 460)));
    }
  }
  final moon = identical(h, _night);
  _shine(cv, h.sx, h.sy, moon ? 230 : 480, h.sky[2], moon ? 0.4 : 0.42);
  if (moon) {
    cv.drawCircle(ui.Offset(h.sx, h.sy), 46,
        ui.Paint()..shader = ui.Gradient.radial(ui.Offset(h.sx - 12, h.sy - 12), 66, const [ui.Color(0xFFFFFDF0), ui.Color(0xFFD9DCCB)]));
    for (final (dx, dy, q) in const [(-14.0, -8.0, 9.0), (14.0, 12.0, 7.0), (6.0, -18.0, 5.0), (-6.0, 20.0, 6.0), (24.0, -6.0, 4.0)]) {
      cv.drawCircle(ui.Offset(h.sx + dx, h.sy + dy), q, _fill(const C3(0.72, 0.74, 0.7), 0.55, 1.6));
    }
  } else if (!h.stars) {
    cv.drawCircle(ui.Offset(h.sx, h.sy), 30, _fill(const C3(1, 0.98, 0.86), 0.95, 6));
  }
  // clouds: heaps of soft puffs, bright towards the light and dark below
  for (var i = 0; i < 9; i++) {
    final x = r.uniform(-60, 1300), y = r.uniform(50, 330), w = r.uniform(70, 190) * (0.55 + y / 420);
    final a = moon ? 0.16 : 0.5;
    for (var k = 0; k < 16; k++) {
      final u = r.uniform(-1, 1), px = x + u * w, q = w * r.uniform(0.1, 0.24) * (1.15 - u.abs() * 0.7);
      final py = y - r.uniform(0, 0.16) * w * (1 - u * u);
      cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(px, py + q * 0.5), width: q * 3, height: q * 1.1),
          _fill(_mix(h.sky[1], h.shade, 0.3), a * 0.32, q * 0.4));
      cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(px, py), width: q * 2.5, height: q),
          _fill(_mix(h.sky[2], const C3(1, 0.98, 0.95), moon ? 0.1 : 0.45), a * 0.5, q * 0.34));
    }
  }
}

void _hills(ui.Canvas cv, _Hour h, PyRandom r) {
  if (!_on(1)) return;
  for (final (y, amp, d, s) in const [(452.0, 46.0, 1.2, 1.7), (484.0, 30.0, 0.95, 4.2), (512.0, 16.0, 0.7, 9.1)]) {
    final p = ui.Path()..moveTo(0, 720);
    for (var x = 0; x <= 1280; x += 10) {
      p.lineTo(x.toDouble(), y - amp * (0.6 * math.sin(x * 0.0052 + s) + 0.3 * math.sin(x * 0.013 + s * 2) + 0.1 * math.sin(x * 0.05 + s)));
    }
    p.lineTo(1280, 720);
    cv.drawPath(p..close(), _fill(h.far(h.lit(const C3(0.25, 0.4, 0.3), 0.5), d)));
  }
  // paddy fields, thinner the further they are
  for (var i = 0; i < 9; i++) {
    final y = 518 + i * i * 0.55 + i * 1.6;
    cv.drawRect(_r(0, y, 1280, 14), _fill(h.far(h.lit(i.isEven ? const C3(0.45, 0.62, 0.25) : const C3(0.62, 0.68, 0.3), 0.75), 0.6 - i * 0.05)));
    for (var k = 0; k < 60; k++) {
      final x = r.uniform(0, 1280);
      cv.drawLine(ui.Offset(x, y + 6), ui.Offset(x + r.uniform(-1, 1), y - r.uniform(1, 4)),
          _pen(h.far(h.lit(const C3(0.3, 0.45, 0.16), 0.7), 0.45), 0.9, 0.6));
    }
  }
  // a line of far trees, and the temple tower
  for (var i = 0; i < 74; i++) {
    final x = r.uniform(-20, 1300), q = r.uniform(8, 24);
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, 522 - q * 0.4), width: q * 2.3, height: q * 1.5),
        _fill(h.far(h.lit(const C3(0.2, 0.34, 0.17), r.uniform(0.1, 0.8)), 0.62), 0.95, 1.4));
  }
  final t = h.far(h.lit(const C3(0.72, 0.56, 0.42), 0.55), 0.72);
  for (var i = 0; i < 7; i++) {
    final w = 66.0 - i * 7.5, y = 520.0 - i * 15;
    cv.drawRect(_r(790 - w / 2, y - 15, w, 16), _fill(_mix(t, h.sky[2], i * 0.02)));
    cv.drawRect(_r(790 - w / 2 - 2, y - 15, w + 4, 3), _fill(t * 0.78));
    for (var k = 0; k < (w / 9).floor(); k++) {
      cv.drawRect(_r(790 - w / 2 + 4 + k * 9, y - 10, 3.4, 8), _fill(t * 0.68));
    }
  }
  cv.drawOval(_r(790 - 14, 402, 28, 16), _fill(t));
  for (final dx in const [-8.0, 0.0, 8.0]) {
    cv.drawLine(ui.Offset(790 + dx, 404), ui.Offset(790 + dx, 396), _pen(h.lit(const C3(0.95, 0.75, 0.3), 1), 2));
  }
}

/// Fallen dust, pebbles and light: ground that is not one flat colour.
void _ground(ui.Canvas cv, _Hour h, PyRandom r, double top, C3 k, {bool grass = true}) {
  final box = _r(0, top, 1280, 720 - top);
  cv.drawRect(box, _down(box, [h.far(h.lit(k, 0.85), 0.25), h.lit(k, 0.75), h.lit(k * 0.72, 0.5)], [0, 0.35, 1]));
  double depth(double y) => (y - top) / (720 - top);
  for (var i = 0; i < 260; i++) {
    final y = top + (720 - top) * math.pow(r.random(), 0.8), q = 4 + 34 * depth(y.toDouble());
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(r.uniform(-20, 1300), y.toDouble()), width: q * r.uniform(2, 6), height: q * 0.34),
        _fill(h.lit(i.isEven ? k * 1.16 : k * 0.78, i.isEven ? 1 : 0.4), 0.13, q * 0.12 + 0.6));
  }
  // two cart tracks curving through
  for (final off in const [0.0, 74.0]) {
    final p = ui.Path()..moveTo(520 + off * 0.35, top);
    p.cubicTo(500 + off * 0.5, top + 60, 330 + off, top + 90, 150 + off * 1.7, 724);
    cv.drawPath(p, _pen(h.lit(k * 0.7, 0.4), 9, 0.26, 3));
    cv.drawPath(p.shift(const ui.Offset(3, -2)), _pen(h.lit(k * 1.25, 1), 3, 0.25, 1.5));
  }
  for (var i = 0; i < 900; i++) {
    final y = top + (720 - top) * r.random(), q = 0.5 + 2.2 * depth(y) * r.random(), x = r.uniform(0, 1280);
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, y), width: q * 2.4, height: q * 1.3), _fill(h.lit(k * r.uniform(0.5, 1.3), r.uniform(0.3, 1)), 0.7));
    if (q > 1.9) {
      cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x + q, y + q * 0.7), width: q * 3, height: q * 0.8), _fill(h.lit(k * 0.45, 0), 0.3, 0.6));
    }
  }
  if (grass) {
    for (var i = 0; i < 46; i++) {
      final x = r.random() < 0.5 ? r.uniform(-10, 330) : r.uniform(950, 1290), y = r.uniform(top + 8, 716);
      _tuft(cv, h, r, x, y, 6 + 20 * depth(y));
    }
  }
}

void _tuft(ui.Canvas cv, _Hour h, PyRandom r, double x, double y, double s) {
  cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x + s * 0.2, y + 1), width: s * 2, height: s * 0.4), _fill(h.lit(const C3(0.2, 0.15, 0.1), 0), 0.3, 2));
  for (var i = 0; i < 13; i++) {
    final a = r.uniform(-1.1, 1.1), l = s * r.uniform(0.6, 1.2);
    final p = ui.Path()..moveTo(x + a * s * 0.25, y);
    p.quadraticBezierTo(x + a * s * 0.4, y - l * 0.7, x + a * l * 0.9, y - l * (1 - a.abs() * 0.35));
    cv.drawPath(p, _pen(h.lit(i % 3 == 0 ? const C3(0.62, 0.66, 0.26) : const C3(0.3, 0.46, 0.16), r.uniform(0.3, 1)), math.max(0.8, s * 0.075)));
  }
}

/// A coconut palm: ringed trunk, arching fronds with every leaflet.
void _coconut(ui.Canvas cv, _Hour h, PyRandom r, double x, double y, double tall, double lean, {double d = 0}) {
  final tx = x + lean, ty = y - tall;
  ui.Offset at(double t) => ui.Offset(x + lean * t * t, y - tall * t);
  cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x + 14, y + 2), width: tall * 0.3, height: tall * 0.05), _fill(h.lit(const C3(0.2, 0.14, 0.1), 0), 0.4, 4));
  const n = 60;
  for (var i = 0; i < n; i++) {
    final t = i / n, w = tall * (0.036 - 0.014 * t) + (i < 5 ? (5 - i) * tall * 0.004 : 0), o = at(t);
    final box = _r(o.dx - w, o.dy - tall / n - 1, w * 2, tall / n + 2);
    final left = h.sx < x;
    final a = h.far(h.lit(const C3(0.62, 0.53, 0.42), left ? 1 : 0.15), d), b = h.far(h.lit(const C3(0.4, 0.32, 0.25), left ? 0.05 : 0.9), d);
    cv.drawRect(box, ui.Paint()..shader = ui.Gradient.linear(box.centerLeft, box.centerRight, [_c(a), _c(_mix(a, b, 0.6)), _c(b)], [0, 0.5, 1]));
    if (i % 2 == 0) cv.drawLine(ui.Offset(o.dx - w, o.dy), ui.Offset(o.dx + w, o.dy + 1.5), _pen(b * 0.6, 1.1, 0.6));
  }
  void frond(double a, double len, double f) {
    final cs = math.cos(a), sn = math.sin(a);
    ui.Offset rib(double t) => ui.Offset(tx + cs * len * t, ty - sn * len * t * (1 - t * 0.45) + len * 0.5 * t * t * (0.25 + cs.abs()));
    final green = h.far(h.lit(const C3(0.32, 0.5, 0.17), f), d), dry = h.far(h.lit(const C3(0.6, 0.62, 0.24), f), d);
    for (var i = 3; i < 46; i++) {
      final t = i / 46, o = rib(t), q = rib(t + 0.03) - o, l = len * 0.21 * math.sin(math.pi * (0.12 + 0.86 * t));
      final dirn = math.atan2(q.dy, q.dx);
      for (final s in const [-1, 1]) {
        final b = dirn + s * (0.95 - 0.45 * t), e = o + ui.Offset(math.cos(b) * l, math.sin(b) * l + l * 0.3);
        final p = ui.Path()
          ..moveTo(o.dx, o.dy)
          ..quadraticBezierTo((o.dx + e.dx) / 2 + 1, (o.dy + e.dy) / 2 - l * 0.12, e.dx, e.dy);
        cv.drawPath(p, _pen(_mix(green, dry, r.random() * (s < 0 ? 0.55 : 0.15)) * (s < 0 ? 1.12 : 0.78), math.max(0.8, tall * 0.0056)));
      }
    }
    final p = ui.Path()..moveTo(tx, ty);
    for (var i = 1; i <= 20; i++) {
      final o = rib(i / 20);
      p.lineTo(o.dx, o.dy);
    }
    cv.drawPath(p, _pen(h.far(h.lit(const C3(0.68, 0.66, 0.32), f), d), math.max(1, tall * 0.01)));
  }

  final l = [for (var i = 0; i < 17; i++) (-0.65 + i * (math.pi + 1.3) / 16 + r.uniform(-0.1, 0.1), tall * r.uniform(0.42, 0.56))]
    ..sort((a, b) => math.sin(b.$1).compareTo(math.sin(a.$1)));
  for (final (a, q) in l) {
    frond(a, q, 0.35 + 0.6 * math.max(0, math.cos(a) * (h.sx < x ? -1 : 1) * 0.6 + math.sin(a) * 0.5));
  }
  for (var i = 0; i < 7; i++) {
    final o = ui.Offset(tx + r.uniform(-0.06, 0.06) * tall, ty + r.uniform(0.01, 0.07) * tall), q = tall * 0.028;
    cv.drawCircle(o, q, ui.Paint()..shader = ui.Gradient.radial(o - ui.Offset(q * 0.4, q * 0.4), q * 1.6, [_c(h.far(h.lit(const C3(0.7, 0.62, 0.22), 1), d)), _c(h.far(h.lit(const C3(0.35, 0.3, 0.1), 0.1), d))]));
  }
}

/// A leafy tree (neem, mango): branches, then hundreds of leaves in lit clumps.
void _leafy(ui.Canvas cv, _Hour h, PyRandom r, double x, double y, double tall, {double d = 0, C3 leaf = const C3(0.27, 0.45, 0.16)}) {
  final bark = h.far(h.lit(const C3(0.36, 0.26, 0.18), 0.4), d);
  cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x + 20, y + 3), width: tall * 0.95, height: tall * 0.09), _fill(h.lit(const C3(0.16, 0.1, 0.08), 0), 0.42, 8));
  cv.drawPath(
      _poly([(x - tall * 0.07, y), (x - tall * 0.035, y - tall * 0.16), (x - tall * 0.03, y - tall * 0.5), (x + tall * 0.03, y - tall * 0.5), (x + tall * 0.045, y - tall * 0.16), (x + tall * 0.085, y)]),
      ui.Paint()..shader = ui.Gradient.linear(ui.Offset(x - tall * 0.05, 0), ui.Offset(x + tall * 0.06, 0), [_c(h.sx < x ? bark * 1.6 : bark * 0.6), _c(h.sx < x ? bark * 0.5 : bark * 1.5)]));
  for (var i = 0; i < 9; i++) {
    final a = -0.2 - i * 0.34, l = tall * r.uniform(0.3, 0.42);
    final p = ui.Path()..moveTo(x, y - tall * 0.42);
    p.quadraticBezierTo(x + math.cos(a) * l * 0.4, y - tall * 0.5 + math.sin(a) * l * 0.5, x + math.cos(a) * l, y - tall * 0.5 + math.sin(a) * l * 0.8);
    cv.drawPath(p, _pen(bark * 0.9, tall * 0.022));
  }
  final clumps = <(double, double, double)>[
    for (var i = 0; i < 30; i++)
      () {
        final a = r.uniform(0, 2 * pi), q = math.sqrt(r.random());
        return (x + math.cos(a) * q * tall * 0.42, y - tall * 0.68 + math.sin(a) * q * tall * 0.27, tall * r.uniform(0.09, 0.15));
      }()
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  for (final (px, py, q) in clumps) {
    cv.drawCircle(ui.Offset(px, py + q * 0.25), q, _fill(h.far(h.lit(leaf * 0.5, 0.05), d), 0.95, q * 0.12));
  }
  for (final (px, py, q) in clumps) {
    for (var i = 0; i < 90; i++) {
      final a = r.uniform(0, 2 * pi), z = math.sqrt(r.random()), ox = math.cos(a) * z, oy = math.sin(a) * z;
      final toLight = 0.5 + 0.5 * (ox * (h.sx < px ? -0.6 : 0.6) - oy * 0.8);
      final s = tall * 0.0105 * r.uniform(0.7, 1.4);
      cv.save();
      cv.translate(px + ox * q * 1.12, py + oy * q);
      cv.rotate(r.uniform(-1.2, 1.2) + 0.8);
      cv.drawOval(ui.Rect.fromCenter(center: ui.Offset.zero, width: s * 2.4, height: s),
          _fill(h.far(h.lit(leaf * (0.75 + 0.75 * toLight * r.uniform(0.7, 1.2)), toLight), d), 0.95));
      cv.restore();
    }
  }
}

/// Lime wash or mud plaster: cloudy, stained near the ground, finely cracked.
void _wallSkin(ui.Canvas cv, _Hour h, PyRandom r, ui.Rect b, C3 k, double f) {
  cv.save();
  cv.clipRect(b);
  cv.drawRect(b, _down(b, [h.lit(k, f * 0.72), h.lit(k, f), h.lit(k * 0.86, f * 0.9)], [0, 0.35, 1]));
  final n = (b.width * b.height / 190).round().clamp(40, 700);
  for (var i = 0; i < n; i++) {
    final o = ui.Offset(r.uniform(b.left, b.right), r.uniform(b.top, b.bottom)), q = r.uniform(3, 15);
    cv.drawOval(ui.Rect.fromCenter(center: o, width: q * 2.2, height: q * 1.3), _fill(h.lit(k * (i.isEven ? 1.1 : 0.82), f), 0.09, q * 0.35));
  }
  // rain stains running down from the eaves, splashes at the foot
  for (var i = 0; i < b.width / 14; i++) {
    final x = r.uniform(b.left, b.right), l = b.height * r.uniform(0.1, 0.45);
    cv.drawLine(ui.Offset(x, b.top), ui.Offset(x + 1, b.top + l), _pen(h.lit(k * 0.6, f * 0.5), r.uniform(1, 4), 0.1, 1.4));
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(r.uniform(b.left, b.right), b.bottom), width: r.uniform(10, 40), height: r.uniform(6, 22)),
        _fill(h.lit(const C3(0.45, 0.3, 0.2), f * 0.7), 0.16, 4));
  }
  for (var i = 0; i < 4; i++) {
    var x = r.uniform(b.left, b.right), y = r.uniform(b.top, b.bottom);
    final p = ui.Path()..moveTo(x, y);
    for (var j = 0; j < 6; j++) {
      p.lineTo(x += r.uniform(-4, 5), y += r.uniform(2, 8));
    }
    cv.drawPath(p, _pen(h.lit(k * 0.55, f * 0.6), 0.6, 0.5));
  }
  cv.restore();
}

/// A slope of clay half-tiles, row over row.
void _tiles(ui.Canvas cv, _Hour h, PyRandom r, (double, double) tl, (double, double) tr, (double, double) br, (double, double) bl, double f, {double size = 7}) {
  final shape = _poly([tl, tr, br, bl]);
  cv.save();
  cv.clipPath(shape);
  const clay = C3(0.68, 0.32, 0.2);
  cv.drawPath(shape, _fill(h.lit(clay * 0.62, f)));
  final rows = ((bl.$2 - tl.$2) / (size * 0.95)).ceil();
  for (var i = 0; i <= rows; i++) {
    final t = i / rows, y = tl.$2 + (bl.$2 - tl.$2) * t, x0 = tl.$1 + (bl.$1 - tl.$1) * t, x1 = tr.$1 + (br.$1 - tr.$1) * t;
    final n = ((x1 - x0) / size).ceil();
    for (var k = 0; k < n; k++) {
      final x = x0 + (k + (i.isOdd ? 0.5 : 0)) * size, v = r.uniform(0.78, 1.2);
      final kk = r.random() < 0.07 ? const C3(0.42, 0.38, 0.28) : clay * v; // some are mossy
      final box = _r(x, y - size * 0.35, size * 0.96, size * 1.45);
      cv.drawRRect(ui.RRect.fromRectAndCorners(box, bottomLeft: ui.Radius.circular(size * 0.5), bottomRight: ui.Radius.circular(size * 0.5)),
          ui.Paint()..shader = ui.Gradient.linear(box.centerLeft, box.centerRight, [_c(h.lit(kk * 0.72, f)), _c(h.lit(kk * 1.22, math.min(1, f + 0.15))), _c(h.lit(kk * 0.6, f * 0.7))], [0, 0.4, 1]));
    }
    cv.drawLine(ui.Offset(x0, y + size * 0.62), ui.Offset(x1, y + size * 0.62), _pen(h.lit(clay * 0.3, f * 0.4), 1.1, 0.45));
  }
  cv.restore();
  cv.drawLine(ui.Offset(tl.$1, tl.$2), ui.Offset(tr.$1, tr.$2), _pen(h.lit(clay * 0.85, f), size * 0.85));
  cv.drawLine(ui.Offset(tl.$1, tl.$2 - size * 0.25), ui.Offset(tr.$1, tr.$2 - size * 0.25), _pen(h.lit(clay * 1.3, 1), size * 0.25, 0.8));
}

/// A village house: tiled roof, porch with wooden pillars, carved door, barred
/// window, red and white bands along the foot of the wall.
void _house(ui.Canvas cv, _Hour h, PyRandom r, double x, double y, double w, double hh, C3 wall, {bool lamp = false, bool porch = true}) {
  final f = ((h.sx < x + w / 2) ? 0.72 : 0.9);
  final top = y - hh, u = w / 200;
  cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x + w * 0.56, y + 4), width: w * 1.25, height: 20 * u), _fill(h.lit(const C3(0.14, 0.09, 0.08), 0), 0.5, 6));
  final box = _r(x, top, w, hh);
  _wallSkin(cv, h, r, box, wall, f);
  // bands of red ochre and lime
  for (var i = 0; i < (w / (9 * u)).ceil(); i++) {
    cv.drawRect(_r(x + i * 9 * u, y - 24 * u, math.min(9 * u, w - i * 9 * u), 15 * u), _fill(h.lit(i.isEven ? const C3(0.62, 0.18, 0.12) : const C3(0.95, 0.92, 0.85), f), 0.86));
  }
  // door
  final dx = x + w * 0.4, dw = w * 0.2, dh = hh * 0.62;
  const teak = C3(0.42, 0.25, 0.14);
  cv.drawRect(_r(dx - 5 * u, y - dh - 7 * u, dw + 10 * u, dh + 7 * u), _fill(h.lit(teak * 1.15, f)));
  cv.drawRect(_r(dx, y - dh, dw, dh), _down(_r(dx, y - dh, dw, dh), [h.lit(teak * 0.5, 0.3), h.lit(teak * 0.85, f)]));
  for (var i = 0; i < 2; i++) {
    for (var k = 0; k < 3; k++) {
      final p = _r(dx + 3 * u + i * dw / 2, y - dh + 5 * u + k * dh / 3, dw / 2 - 6 * u, dh / 3 - 8 * u);
      cv.drawRect(p, _pen(h.lit(teak * 0.3, 0.2), 1.6 * u, 0.9));
      cv.drawLine(p.topLeft, p.topRight, _pen(h.lit(teak * 1.7, 1), 0.9 * u, 0.7));
      cv.drawCircle(p.center, 1.6 * u, _fill(h.lit(const C3(0.85, 0.65, 0.28), 1)));
    }
  }
  cv.drawLine(ui.Offset(dx + dw / 2, y - dh), ui.Offset(dx + dw / 2, y), _pen(h.lit(teak * 0.25, 0), 1.6 * u));
  // mango leaves over the door
  for (var i = 0; i < 9; i++) {
    final q = dx - 4 * u + i * (dw + 8 * u) / 8;
    cv.drawOval(_r(q - 2 * u, y - dh - 6 * u, 4 * u, 12 * u), _fill(h.lit(i.isEven ? const C3(0.3, 0.52, 0.16) : const C3(0.42, 0.6, 0.2), f)));
  }
  // window: bars, wooden frame; a lamp behind it in the evening
  for (final q in [0.12, if (w > 150) 0.72]) {
    final b = _r(x + w * q, top + hh * 0.3, w * 0.16, hh * 0.24), on = lamp && q < 0.5;
    if (on) _shine(cv, b.center.dx, b.center.dy, w * 0.55, const C3(1, 0.62, 0.24), 0.42);
    cv.drawRect(b, on ? _down(b, const [C3(1, 0.86, 0.5), C3(1, 0.64, 0.26)]) : _fill(h.lit(const C3(0.16, 0.13, 0.13), 0.5)));
    for (var i = 1; i < 5; i++) {
      cv.drawLine(b.topLeft + ui.Offset(b.width * i / 5, 0), b.bottomLeft + ui.Offset(b.width * i / 5, 0), _pen(h.lit(teak * 0.6, f), 1.5 * u));
    }
    cv.drawRect(b, _pen(h.lit(teak * 1.1, f), 4 * u));
    cv.drawRect(_r(b.left - 4 * u, b.bottom, b.width + 8 * u, 4 * u), _fill(h.lit(teak * 1.4, f)));
    if (on) _shine(cv, b.center.dx, y + 4, w * 0.3, const C3(1, 0.6, 0.25), 0.16);
  }
  // roof: a tiled gable end over a long tiled eave
  final e = 0.13 * w, rise = hh * 0.62;
  _tiles(cv, h, r, (x + w * 0.2, top - rise), (x + w * 0.8, top - rise), (x + w + e, top + 6 * u), (x - e, top + 6 * u), f + 0.1, size: 7.5 * u);
  cv.drawRect(_r(x - e, top + 5 * u, w + 2 * e, 3 * u), _fill(h.lit(teak * 0.6, 0.3)));
  // the shade the eave throws on the wall
  cv.drawRect(_r(x, top + 8 * u, w, 26 * u),
      ui.Paint()..shader = ui.Gradient.linear(ui.Offset(0, top + 8 * u), ui.Offset(0, top + 34 * u), [_c(h.shade * 0.3, 0.62), _c(h.shade * 0.3, 0)]));
  if (porch) {
    for (final q in const [0.03, 0.33, 0.67, 0.97]) {
      final px = x + w * q - 4 * u, b = _r(px, top + 8 * u, 8 * u, hh - 8 * u);
      cv.drawRect(b, ui.Paint()..shader = ui.Gradient.linear(b.centerLeft, b.centerRight, [_c(h.lit(teak * 1.6, h.sx < x ? 1 : 0.4)), _c(h.lit(teak * 0.55, h.sx < x ? 0.2 : 1))]));
      cv.drawRect(_r(px - 3 * u, top + 8 * u, 14 * u, 6 * u), _fill(h.lit(teak * 1.3, f)));
      cv.drawRect(_r(px - 3 * u, y - 12 * u, 14 * u, 6 * u), _fill(h.lit(const C3(0.6, 0.56, 0.5), f)));
    }
    // the raised sitting porch on both sides of the step
    for (final (a, b) in const [(-0.04, 0.36), (0.64, 1.04)]) {
      final p = _r(x + w * a, y - 9 * u, w * (b - a), 13 * u);
      cv.drawRect(p, _down(p, [h.lit(const C3(0.72, 0.3, 0.2), 1), h.lit(const C3(0.42, 0.16, 0.12), f * 0.6)], [0.18, 0.3]));
    }
    cv.drawRect(_r(dx - 8 * u, y - 3 * u, dw + 16 * u, 8 * u), _fill(h.lit(const C3(0.62, 0.58, 0.52), f)));
  }
}

void _pot(ui.Canvas cv, _Hour h, double x, double y, double s, C3 k, {bool brass = false}) {
  cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x + s * 0.3, y), width: s * 2.4, height: s * 0.45), _fill(h.lit(const C3(0.1, 0.06, 0.05), 0), 0.5, s * 0.12));
  final p = ui.Path()
    ..moveTo(x - s * 0.42, y - s * 1.7)
    ..cubicTo(x - s * 0.4, y - s * 1.4, x - s, y - s * 1.3, x - s, y - s * 0.72)
    ..cubicTo(x - s, y - s * 0.2, x - s * 0.5, y, x, y)
    ..cubicTo(x + s * 0.5, y, x + s, y - s * 0.2, x + s, y - s * 0.72)
    ..cubicTo(x + s, y - s * 1.3, x + s * 0.4, y - s * 1.4, x + s * 0.42, y - s * 1.7)
    ..close();
  final l = h.sx < x ? -1.0 : 1.0;
  cv.drawPath(p, ui.Paint()..shader = ui.Gradient.radial(ui.Offset(x + l * s * 0.4, y - s), s * 1.7, [_c(h.lit(k * (brass ? 1.6 : 1.3), 1)), _c(h.lit(k, 0.7)), _c(h.lit(k * 0.4, 0.2))], [0, 0.45, 1]));
  cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, y - s * 1.7), width: s * 1.15, height: s * 0.3), _fill(h.lit(k * 1.25, 1)));
  cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, y - s * 1.7), width: s * 0.85, height: s * 0.18), _fill(h.lit(k * 0.2, 0)));
  if (brass) cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x + l * s * 0.45, y - s * 1.0), width: s * 0.3, height: s * 0.42), _fill(const C3(1, 0.97, 0.8), 0.75, s * 0.06));
  cv.drawLine(ui.Offset(x - s * 0.8, y - s * 1.1), ui.Offset(x + s * 0.8, y - s * 1.1), _pen(h.lit(k * 0.55, 0.4), s * 0.05, 0.7));
}

void _haystack(ui.Canvas cv, _Hour h, PyRandom r, double x, double y, double s) {
  cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x + 10, y + 2), width: s * 2.4, height: s * 0.3), _fill(h.lit(const C3(0.14, 0.1, 0.06), 0), 0.5, 5));
  const k = C3(0.85, 0.68, 0.34);
  cv.drawPath(
      ui.Path()
        ..moveTo(x - s, y)
        ..cubicTo(x - s * 0.95, y - s * 0.9, x - s * 0.35, y - s * 1.25, x, y - s * 1.4)
        ..cubicTo(x + s * 0.35, y - s * 1.25, x + s * 0.95, y - s * 0.9, x + s, y)
        ..close(),
      ui.Paint()..shader = ui.Gradient.linear(ui.Offset(x - s, 0), ui.Offset(x + s, 0), [_c(h.lit(k, h.sx < x ? 1 : 0.3)), _c(h.lit(k * 0.6, h.sx < x ? 0.2 : 0.9))]));
  for (var i = 0; i < 420; i++) {
    final v = r.random(), w = s * math.pow(1 - v, 0.45) * 0.98, px = x + r.uniform(-1, 1) * w, py = y - v * s * 1.35, l = r.uniform(5, 14);
    cv.drawLine(ui.Offset(px, py), ui.Offset(px + (px - x) / s * l * 0.6 + r.uniform(-2, 2), py + l), _pen(h.lit(k * r.uniform(0.6, 1.25), px < x == h.sx < x ? 0.95 : 0.3), 1, 0.75));
  }
}

void _kolam(ui.Canvas cv, _Hour h, double x, double y, double s) {
  cv.save();
  cv.translate(x, y);
  cv.scale(1, 0.3);
  final p = _pen(h.lit(const C3(0.98, 0.97, 0.94), 1), s * 0.035, 0.75);
  for (var i = 0; i < 8; i++) {
    cv.save();
    cv.rotate(i * pi / 4);
    cv.drawPath(
        ui.Path()
          ..moveTo(0, 0)
          ..cubicTo(s * 0.42, -s * 0.4, s * 0.6, -s * 0.12, s * 0.9, 0)
          ..cubicTo(s * 0.6, s * 0.12, s * 0.42, s * 0.4, 0, 0),
        p);
    cv.drawCircle(ui.Offset(s * 0.62, 0), s * 0.05, _fill(h.lit(const C3(0.9, 0.35, 0.3), 1), 0.8));
    cv.restore();
  }
  cv.drawCircle(ui.Offset.zero, s, p);
  cv.drawCircle(ui.Offset.zero, s * 0.16, p);
  cv.restore();
}

/// The last wash of light: warm towards the sun, deeper at the edges.
void _finish(ui.Canvas cv, _Hour h, {double edge = 0.42}) {
  if (_only != null) return; // laid over everything afterwards
  _shine(cv, h.sx, h.sy, 760, h.light, 0.08);
  cv.drawRect(
      _r(0, 0, 1280, 720),
      ui.Paint()
        ..shader = ui.Gradient.radial(const ui.Offset(640, 390), 860, [_c(h.shade * 0.2, 0), _c(h.shade * 0.2, 0), _c(h.shade * 0.2, edge)], [0, 0.58, 1]));
}

void _square(ui.Canvas cv, _Hour h) {
  final r = PyRandom(31);
  _sky(cv, h, r);
  _hills(cv, h, r);
  if (!_on(2)) return;
  _coconut(cv, h, r, 402, 552, 170, 16, d: 0.35);
  _coconut(cv, h, r, 890, 550, 190, -18, d: 0.32);
  _ground(cv, h, r, 540, const C3(0.76, 0.58, 0.42));
  _house(cv, h, r, 172, 562, 196, 126, const C3(0.93, 0.86, 0.72), lamp: h.lamps);
  _house(cv, h, r, 920, 562, 196, 126, const C3(0.84, 0.72, 0.56), lamp: h.lamps);
  _leafy(cv, h, r, 1246, 566, 300);
  _coconut(cv, h, r, 128, 572, 330, -46);
  _house(cv, h, r, -78, 574, 210, 140, const C3(0.72, 0.8, 0.78), lamp: false);
  _house(cv, h, r, 1130, 576, 214, 140, const C3(0.92, 0.78, 0.6), lamp: false);
  _kolam(cv, h, 272, 588, 46);
  _pot(cv, h, 384, 584, 12, const C3(0.68, 0.34, 0.2));
  _pot(cv, h, 408, 588, 9, const C3(0.72, 0.4, 0.24));
  _haystack(cv, h, r, 884, 588, 30);
  for (var i = 0; i < 12; i++) {
    _tuft(cv, h, r, r.uniform(0, 1280), r.uniform(702, 722), r.uniform(12, 26));
  }
  _finish(cv, h);
}

void _wellYard(ui.Canvas cv, _Hour h) {
  final r = PyRandom(47);
  _sky(cv, h, r);
  _hills(cv, h, r);
  if (!_on(2)) return;
  _coconut(cv, h, r, 330, 566, 250, 26, d: 0.2);
  _coconut(cv, h, r, 890, 566, 262, -30, d: 0.2);
  _ground(cv, h, r, 560, const C3(0.6, 0.5, 0.4));
    _house(cv, h, r, 408, 594, 180, 112, const C3(0.86, 0.78, 0.66), lamp: true);
    _house(cv, h, r, 690, 592, 176, 110, const C3(0.7, 0.74, 0.74));
    _house(cv, h, r, 952, 600, 200, 124, const C3(0.84, 0.72, 0.58), lamp: true);
    _house(cv, h, r, 92, 604, 206, 128, const C3(0.76, 0.68, 0.6));
    _leafy(cv, h, r, 1262, 610, 330);
    _coconut(cv, h, r, 44, 612, 360, 34);
    _well(cv, h, r);
  _shine(cv, h.sx, 640, 520, h.light, 0.07);
  _finish(cv, h, edge: 0.6);
}

/// The stone well, its mouth at (600, 628).
void _well(ui.Canvas cv, _Hour h, PyRandom r) {
  cv.drawOval(ui.Rect.fromCenter(center: const ui.Offset(588, 668), width: 210, height: 34), _fill(h.lit(const C3(0.05, 0.04, 0.06), 0), 0.7, 8));
  final body = ui.Path()
    ..moveTo(530, 628)
    ..lineTo(530, 660)
    ..arcToPoint(const ui.Offset(670, 660), radius: const ui.Radius.elliptical(70, 18), clockwise: false)
    ..lineTo(670, 628)
    ..close();
  cv.save();
  cv.clipPath(body);
  cv.drawRect(_r(525, 620, 150, 64), _fill(h.lit(const C3(0.3, 0.28, 0.28), 0.3)));
  for (var row = 0; row < 4; row++) {
    for (var i = -1; i < 9; i++) {
      final a = (i + (row.isOdd ? 0.5 : 0)) / 8, x = 600 - 70 * math.cos(a * pi), x2 = 600 - 70 * math.cos((a + 0.118) * pi), y = 630 + row * 12 + 17 * math.sin(a.clamp(0, 1) * pi);
      cv.drawRRect(ui.RRect.fromRectAndRadius(ui.Rect.fromLTRB(x, y, math.max(x + 1, x2), y + 10.5), const ui.Radius.circular(3)),
          _fill(h.lit(const C3(0.66, 0.63, 0.6) * r.uniform(0.75, 1.15), 0.25 + 0.75 * a.clamp(0, 1))));
    }
  }
  cv.restore();
  cv.drawOval(_r(526, 611, 148, 34), _fill(h.lit(const C3(0.72, 0.7, 0.68), 0.95)));
  cv.drawOval(_r(544, 617, 112, 22), _fill(const C3(0.01, 0.015, 0.04)));
  final post = _pen(h.lit(const C3(0.5, 0.36, 0.25), 0.7), 7);
  cv.drawLine(const ui.Offset(543, 626), const ui.Offset(556, 540), post);
  cv.drawLine(const ui.Offset(657, 626), const ui.Offset(644, 540), post);
  cv.drawLine(const ui.Offset(548, 543), const ui.Offset(652, 543), post);
  cv.drawCircle(const ui.Offset(600, 552), 9, _pen(h.lit(const C3(0.6, 0.58, 0.56), 0.8), 4));
  cv.drawLine(const ui.Offset(608, 552), const ui.Offset(609, 622), _pen(h.lit(const C3(0.8, 0.7, 0.5), 0.8), 2.2));
  _pot(cv, h, 700, 672, 13, const C3(0.85, 0.62, 0.25), brass: true);
}

void _street(ui.Canvas cv, _Hour h) {
  final r = PyRandom(64);
  _sky(cv, h, r);
  if (_on(1)) {
    _coconut(cv, h, r, 60, 420, 260, 20, d: 0.25);
    _coconut(cv, h, r, 720, 420, 240, 24, d: 0.3);
    _coconut(cv, h, r, 1190, 420, 270, -34, d: 0.25);
  }
  if (!_on(2)) return;
  _ground(cv, h, r, 515, const C3(0.6, 0.5, 0.45), grass: false);
  const walls = [C3(0.86, 0.74, 0.58), C3(0.62, 0.76, 0.78), C3(0.93, 0.82, 0.62), C3(0.86, 0.66, 0.58), C3(0.76, 0.8, 0.66)];
  final xs = [-60.0, 200.0, 470.0, 740.0, 1010.0];
  for (var i = 0; i < 5; i++) {
    _house(cv, h, r, xs[i], 522, 240, 196, walls[i], porch: true);
  }
  for (final x in xs) {
    // the oil lamp in each wall niche
    final lx = x + 240 * 0.16, ly = 520 - 200 * 0.45 + 34;
    cv.drawPath(
        ui.Path()
          ..moveTo(lx - 12, ly + 14)
          ..lineTo(lx - 12, ly - 8)
          ..arcToPoint(ui.Offset(lx + 12, ly - 8), radius: const ui.Radius.circular(12))
          ..lineTo(lx + 12, ly + 14)
          ..close(),
        _fill(const C3(0.3, 0.15, 0.08)));
    cv.drawOval(_r(lx - 9, ly + 5, 18, 8), _fill(const C3(0.62, 0.36, 0.17)));
    cv.drawOval(_r(lx - 3.2, ly - 8, 6.4, 15), _fill(const C3(1, 0.9, 0.55), 1, 1));
    _shine(cv, lx, ly, 120, const C3(1, 0.62, 0.26), 0.6);
    _shine(cv, lx, 540, 110, const C3(1, 0.55, 0.25), 0.16);
  }
  // an open drain and stepping stones along the houses
  cv.drawRect(_r(0, 527, 1280, 9), _down(_r(0, 527, 1280, 9), [h.lit(const C3(0.35, 0.32, 0.3), 0.3), h.lit(const C3(0.7, 0.66, 0.6), 0.9)]));
  _kolam(cv, h, 590, 574, 50);
  _kolam(cv, h, 1130, 574, 50);
  _pot(cv, h, 452, 548, 13, const C3(0.68, 0.34, 0.2));
  _pot(cv, h, 726, 549, 12, const C3(0.85, 0.62, 0.25), brass: true);
  _finish(cv, h, edge: 0.5);
}

void _forest(ui.Canvas cv, _Hour h, {bool night = false}) {
  final r = PyRandom(12);
  _sky(cv, h, r);
  if (_on(0) && !night) _shine(cv, h.sx, h.sy, 420, const C3(1, 0.85, 0.45), 0.55);
  for (var layer = 0; layer < 3; layer++) {
    if (!_on(layer == 2 ? 2 : 1)) continue;
    // far trunks pale in the mist, near ones dark and full of bark
    final d = const [0.92, 0.6, 0.12][layer], n = const [22, 11, 5][layer], base = const [548.0, 566.0, 640.0][layer];
    final near = layer == 2 ? const [40.0, 200.0, 1060.0, 1180.0, 1290.0] : null;
    for (var i = 0; i < n; i++) {
      final x = near?[i] ?? (i + r.random()) * 1280 / n, w = const [9.0, 22.0, 46.0][layer] * r.uniform(0.7, 1.3), bend = r.uniform(-30, 30);
      if (layer == 1 && x > 520 && x < 780) continue; // the path stays open
      const bark = C3(0.36, 0.25, 0.17);
      final sun = h.sx > x ? 1.0 : -1.0;
      final p = ui.Path()
        ..moveTo(x - w * 1.5, base)
        ..quadraticBezierTo(x - w * 0.7, base - 60, x - w * 0.6 + bend * 0.4, base * 0.4)
        ..lineTo(x - w * 0.45 + bend, -10)
        ..lineTo(x + w * 0.45 + bend, -10)
        ..lineTo(x + w * 0.6 + bend * 0.4, base * 0.4)
        ..quadraticBezierTo(x + w * 0.7, base - 60, x + w * 1.6, base)
        ..close();
      final a = h.far(h.lit(bark * 1.35, 1), d), b = h.far(h.lit(bark * 0.55, 0.1), d);
      cv.drawPath(p, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(x - w, 0), ui.Offset(x + w, 0), sun > 0 ? [_c(b), _c(_mix(a, b, 0.6)), _c(a)] : [_c(a), _c(_mix(a, b, 0.6)), _c(b)], [0, 0.6, 1]));
      if (layer > 0) {
        cv.save();
        cv.clipPath(p);
        for (var k = 0; k < w * (layer == 2 ? 6 : 2.5); k++) {
          final bx = x + r.uniform(-1.2, 1.2) * w, by = r.uniform(0, base), l = r.uniform(14, 60);
          final q = ui.Path()
            ..moveTo(bx, by)
            ..quadraticBezierTo(bx + r.uniform(-4, 4), by + l * 0.5, bx + r.uniform(-3, 3), by + l);
          cv.drawPath(q, _pen(k % 3 == 0 ? a * 1.15 : b * 0.7, r.uniform(0.8, 2.4), 0.45));
        }
        cv.restore();
      }
    }
    if (layer < 2) cv.drawRect(_r(0, 380, 1280, 200), ui.Paint()..shader = ui.Gradient.linear(const ui.Offset(0, 380), const ui.Offset(0, 580), [_c(h.sky[2], 0), _c(h.sky[2], 0.3)]));
  }
  if (!_on(2)) return;
  _ground(cv, h, r, 545, const C3(0.36, 0.42, 0.2), grass: false);
  final path = ui.Path()
    ..moveTo(250, 720)
    ..cubicTo(450, 640, 520, 590, 640, 556)
    ..lineTo(760, 556)
    ..cubicTo(820, 600, 900, 650, 1100, 720)
    ..close();
  cv.drawPath(path, ui.Paint()..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 6)
    ..shader = ui.Gradient.linear(const ui.Offset(0, 556), const ui.Offset(0, 720), [_c(h.lit(const C3(0.86, 0.66, 0.44), 1)), _c(h.lit(const C3(0.5, 0.35, 0.24), 0.6))]));
  cv.save();
  cv.clipPath(path);
  for (var i = 0; i < 240; i++) {
    final y = r.uniform(556, 720), q = 1 + 5 * (y - 556) / 164;
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(r.uniform(240, 1100), y), width: q * 3, height: q), _fill(h.lit(const C3(0.6, 0.44, 0.3) * r.uniform(0.5, 1.4), 0.8), 0.45));
  }
  cv.restore();
  // fallen leaves and ferns
  for (var i = 0; i < 260; i++) {
    final y = r.uniform(556, 720), q = 2 + 7 * (y - 556) / 164;
    cv.save();
    cv.translate(r.uniform(0, 1280), y);
    cv.scale(1, 0.5);
    cv.rotate(r.uniform(0, 6));
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset.zero, width: q * 2, height: q), _fill(h.lit(const [C3(0.72, 0.42, 0.16), C3(0.62, 0.55, 0.2), C3(0.45, 0.28, 0.14)][i % 3], r.uniform(0.4, 1)), 0.85));
    cv.restore();
  }
  for (var i = 0; i < 70; i++) {
    final x = r.random() < 0.5 ? r.uniform(-20, 420) : r.uniform(880, 1300), y = r.uniform(575, 722);
    if (x > 300 && x < 1000 && y > 640) continue;
    _tuft(cv, h, r, x, y, 12 + 34 * (y - 556) / 164);
  }
  // the canopy, dark against the light with a bright rim
  for (var i = 0; i < 1900; i++) {
    final x = r.uniform(-20, 1300), depth = math.pow(r.random(), 1.7).toDouble();
    final edge = 120 + 70 * math.sin(x * 0.011) + 45 * math.sin(x * 0.027 + 2) + (x - 700).abs() * 0.12;
    final y = depth * edge, s = r.uniform(5, 12), f = depth * r.uniform(0.3, 1.1);
    cv.save();
    cv.translate(x, y);
    cv.rotate(r.uniform(-1.5, 1.5) + 0.7);
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset.zero, width: s * 2.6, height: s), _fill(h.lit(const C3(0.26, 0.4, 0.14) * (0.5 + f), f), 0.95));
    cv.restore();
  }
  for (var i = 0; i < 6; i++) {
    // shafts of sun
    final x = 520.0 + i * 85;
    cv.drawPath(
        _poly([(x + 160, 60), (x + 190 + i * 6, 60), (x - 40 + i * 26, 700), (x - 130 + i * 20, 700)]),
        ui.Paint()
          ..blendMode = ui.BlendMode.plus
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 10)
          ..shader = ui.Gradient.linear(const ui.Offset(0, 60), const ui.Offset(0, 700), night ? const [ui.Color(0x1EA8C4FF), ui.Color(0x00A8C4FF)] : const [ui.Color(0x2EFFE9A8), ui.Color(0x00FFE9A8)]));
  }
  _finish(cv, h, edge: 0.6);
}

// ------------------------------------------------------------------- indoors

const _indoorDay = _Hour([C3(0.5, 0.72, 0.95), C3(0.75, 0.88, 0.98), C3(0.95, 0.95, 0.88)], C3(1.08, 1.0, 0.86), C3(0.5, 0.46, 0.5), 960, 240, 0.7);
const _lampLight = _Hour([C3(0.03, 0.05, 0.15), C3(0.06, 0.1, 0.24), C3(0.12, 0.17, 0.32)], C3(1.05, 0.72, 0.42), C3(0.24, 0.17, 0.2), 640, 330, 0.6, lamps: true, stars: true);
const _moonRoom = _Hour([C3(0.02, 0.04, 0.13), C3(0.06, 0.1, 0.26), C3(0.13, 0.19, 0.36)], C3(0.46, 0.56, 0.86), C3(0.13, 0.15, 0.3), 720, 220, 0.6, stars: true);

/// A plastered room: beams above, a polished red floor with the light lying on it.
void _room(ui.Canvas cv, _Hour h, PyRandom r, C3 wall, double floor, double lx) {
  _wallSkin(cv, h, r, _r(0, 0, 1280, floor), wall, 0.62);
  _shine(cv, lx, h.sy + 60, 620, h.light, 0.14, ui.BlendMode.plus);
  for (var i = 0; i < 4; i++) {
    final b = _r(0, -10.0 + i * 20 - 14, 1280, 11);
    cv.drawRect(b, _down(b, [h.lit(const C3(0.42, 0.27, 0.16), 0.7), h.lit(const C3(0.2, 0.12, 0.07), 0.2)]));
  }
  cv.drawRect(_r(0, 56, 1280, 60), ui.Paint()..shader = ui.Gradient.linear(const ui.Offset(0, 56), const ui.Offset(0, 116), [_c(h.shade * 0.25, 0.6), _c(h.shade * 0.25, 0)]));
  // painted foot of the wall
  cv.drawRect(_r(0, floor - 46, 1280, 46), _fill(h.lit(const C3(0.5, 0.17, 0.13), 0.55), 0.72));
  cv.drawRect(_r(0, floor - 50, 1280, 4), _fill(h.lit(const C3(0.95, 0.9, 0.8), 0.8), 0.7));
  final f = _r(0, floor, 1280, 720 - floor);
  cv.drawRect(f, _down(f, [h.lit(const C3(0.4, 0.15, 0.11), 0.5), h.lit(const C3(0.6, 0.25, 0.17), 0.8), h.lit(const C3(0.42, 0.16, 0.12), 0.4)], [0, 0.4, 1]));
  for (var i = -9; i < 10; i++) {
    cv.drawLine(ui.Offset(640 + i * 90, floor), ui.Offset(640 + i * 190, 720), _pen(h.lit(const C3(0.22, 0.08, 0.06), 0.3), 1.4, 0.6));
  }
  for (final y in const [0.12, 0.34, 0.66]) {
    cv.drawLine(ui.Offset(0, floor + (720 - floor) * y), ui.Offset(1280, floor + (720 - floor) * y), _pen(h.lit(const C3(0.22, 0.08, 0.06), 0.3), 1.4, 0.6));
  }
  cv.save();
  cv.clipRect(f);
  cv.translate(lx, floor + 60);
  cv.scale(1, 0.2);
  _shine(cv, 0, 0, 380, h.light, 0.3);
  cv.restore();
  cv.drawRect(_r(0, floor - 3, 1280, 16), _fill(h.shade * 0.15, 0.55, 5));
}

void _window(ui.Canvas cv, _Hour h, PyRandom r, ui.Rect b, {required bool day, bool bars = true, double frame = 16}) {
  cv.save();
  cv.clipRect(b);
  final v = day ? _morning : _night;
  cv.save();
  final s = b.width / 700;
  cv.translate(b.left - (day ? 60 : 640) * s, b.top - 40 * s);
  cv.scale(s * (day ? 1 : 1.15));
  _sky(cv, v, r);
  _hills(cv, v, r);
  _coconut(cv, v, r, day ? 560 : 1180, 600, 330, -30, d: 0.2);
  cv.restore();
  cv.restore();
  const teak = C3(0.46, 0.28, 0.15);
  if (bars) {
    for (var i = 1; i < 8; i++) {
      final x = b.left + b.width * i / 8;
      cv.drawLine(ui.Offset(x, b.top), ui.Offset(x, b.bottom), _pen(h.lit(const C3(0.2, 0.18, 0.18), 0.4), 5));
      cv.drawLine(ui.Offset(x - 1.3, b.top), ui.Offset(x - 1.3, b.bottom), _pen(h.lit(const C3(0.6, 0.58, 0.55), 1), 1.4));
    }
  }
  cv.drawRect(b, _pen(h.shade * 0.15, frame * 1.7, 0.5, 6));
  cv.drawRect(b, _pen(h.lit(teak, 0.7), frame));
  cv.drawRect(b.inflate(frame * 0.32), _pen(h.lit(teak * 1.6, 1), frame * 0.16));
  cv.drawRect(b.deflate(frame * 0.4), _pen(h.lit(teak * 0.4, 0.2), frame * 0.16));
}

void _kitchen(ui.Canvas cv, {required bool day}) {
  final h = day ? _indoorDay : _lampLight, r = PyRandom(23);
  _room(cv, h, r, const C3(0.86, 0.68, 0.46), 560, day ? 700 : 640);
  // soot above the cooking corner
  for (var i = 0; i < 26; i++) {
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(r.uniform(500, 780), r.uniform(70, 330)), width: r.uniform(60, 180), height: r.uniform(50, 130)), _fill(const C3(0.08, 0.05, 0.04), 0.035, 26));
  }
  _window(cv, h, r, _r(860, 160, 200, 160), day: day, frame: 14);
  if (day) {
    for (var k = 0; k < 6; k++) {
      cv.drawPath(
          _poly([(868.0 + k * 31, 168), (892.0 + k * 31, 168), (610.0 + k * 62, 720), (548.0 + k * 62, 720)]),
          ui.Paint()
            ..blendMode = ui.BlendMode.plus
            ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 5)
            ..shader = ui.Gradient.linear(const ui.Offset(900, 160), const ui.Offset(680, 720), const [ui.Color(0x3CFFF0C8), ui.Color(0x08FFF0C8)]));
    }
  }
  const teak = C3(0.46, 0.28, 0.15);
  // the shelf and its brass, where they always were
  cv.drawRect(_r(80, 268, 360, 16), _fill(h.shade * 0.15, 0.5, 6));
  cv.drawRect(_r(80, 250, 360, 16), _down(_r(80, 250, 360, 16), [h.lit(teak * 1.5, 1), h.lit(teak * 0.7, 0.4)], [0.2, 0.4]));
  for (final (x, s, brass) in const [(116.0, 21.0, true), (176.0, 25.0, true), (238.0, 20.0, false), (296.0, 24.0, true), (356.0, 18.0, true), (406.0, 20.0, false)]) {
    _pot(cv, h, x, 250, s, brass ? const C3(0.86, 0.62, 0.22) : const C3(0.66, 0.33, 0.2), brass: brass);
  }
  // ladles, chillies and garlic on the wall
  cv.drawLine(const ui.Offset(96, 318), const ui.Offset(424, 318), _pen(h.lit(teak * 1.1, 0.8), 6));
  for (var i = 0; i < 5; i++) {
    final x = 120.0 + i * 38, l = 66.0 + (i % 3) * 12;
    cv.drawLine(ui.Offset(x, 320), ui.Offset(x, 320 + l), _pen(h.lit(const C3(0.66, 0.64, 0.62), 0.9), 4));
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, 326 + l), width: 24, height: 20), _fill(h.lit(const C3(0.74, 0.72, 0.7), 1)));
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x + 2, 328 + l), width: 16, height: 12), _fill(h.lit(const C3(0.34, 0.33, 0.33), 0.5)));
  }
  for (var i = 0; i < 46; i++) {
    final x = 332 + r.uniform(-9, 9), y = 326 + i * 2.0;
    cv.drawPath(ui.Path()..moveTo(x, y)..quadraticBezierTo(x + r.uniform(-12, 12), y + 8, x + r.uniform(-14, 14), y + 20), _pen(h.lit(const C3(0.75, 0.12, 0.08) * r.uniform(0.7, 1.2), 0.9), 3.4));
  }
  for (var i = 0; i < 14; i++) {
    cv.drawCircle(ui.Offset(388 + (i.isEven ? -7 : 7), 330 + i * 6.5), 7.5, _fill(h.lit(const C3(0.93, 0.88, 0.8) * r.uniform(0.85, 1.05), 0.85)));
  }
  // grinding stone, a sack of rice, water pots
  _pot(cv, h, 1130, 606, 34, const C3(0.66, 0.33, 0.2));
  _pot(cv, h, 1200, 622, 27, const C3(0.86, 0.62, 0.22), brass: true);
  final sack = ui.Path()..moveTo(28, 640)..cubicTo(20, 590, 30, 540, 56, 520)..cubicTo(80, 514, 104, 516, 122, 524)..cubicTo(146, 548, 150, 600, 144, 642)..close();
  cv.drawOval(_r(20, 628, 150, 26), _fill(h.shade * 0.1, 0.5, 7));
  cv.drawPath(sack, ui.Paint()..shader = ui.Gradient.linear(const ui.Offset(28, 0), const ui.Offset(150, 0), [_c(h.lit(const C3(0.5, 0.38, 0.24), 0.4)), _c(h.lit(const C3(0.82, 0.68, 0.46), 1))]));
  cv.save();
  cv.clipPath(sack);
  for (var i = 0; i < 40; i++) {
    cv.drawLine(ui.Offset(10, 515.0 + i * 3.4), ui.Offset(160, 512.0 + i * 3.4), _pen(h.lit(const C3(0.42, 0.3, 0.18), 0.5), 0.8, 0.4));
    cv.drawLine(ui.Offset(20.0 + i * 3.4, 510), ui.Offset(18.0 + i * 3.4, 650), _pen(h.lit(const C3(0.42, 0.3, 0.18), 0.5), 0.8, 0.35));
  }
  cv.restore();
  cv.drawOval(_r(56, 512, 70, 20), _fill(h.lit(const C3(0.96, 0.94, 0.88), 0.95)));
  if (!day) _shine(cv, 640, 400, 560, const C3(1, 0.6, 0.25), 0.16);
  _finish(cv, h, edge: 0.6);
}

void _bedroom(ui.Canvas cv, {required bool day}) {
  final h = day ? _indoorDay : _moonRoom, r = PyRandom(29);
  _room(cv, h, r, const C3(0.7, 0.78, 0.74), 580, day ? 800 : 700);
  _window(cv, h, r, _r(460, 140, 360, 300), day: day, bars: false, frame: 18);
  const teak = C3(0.46, 0.28, 0.15);
  final sill = _r(440, 440, 400, 26);
  cv.drawRect(sill.shift(const ui.Offset(0, 14)), _fill(h.shade * 0.15, 0.5, 8));
  cv.drawRect(sill, _down(sill, [h.lit(teak * 1.7, 1), h.lit(teak, 0.6), h.lit(teak * 0.5, 0.3)], [0, 0.3, 1]));
  for (var k = 0; k < 4; k++) {
    cv.drawPath(
        _poly([(480.0 + k * 82, 446), (548.0 + k * 82, 446), (700.0 + k * 118, 720), (596.0 + k * 118, 720)]),
        ui.Paint()
          ..blendMode = ui.BlendMode.plus
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 7)
          ..shader = ui.Gradient.linear(const ui.Offset(640, 440), const ui.Offset(800, 720), day ? const [ui.Color(0x40FFF0C8), ui.Color(0x0AFFF0C8)] : const [ui.Color(0x2EA8C4FF), ui.Color(0x08A8C4FF)]));
  }
  // the rolled mat and pillow
  cv.drawOval(_r(70, 588, 410, 26), _fill(h.shade * 0.1, 0.6, 7));
  final mat = _r(80, 560, 380, 40);
  cv.drawRRect(ui.RRect.fromRectAndRadius(mat, const ui.Radius.circular(8)), _down(mat, [h.lit(const C3(0.86, 0.5, 0.4), 1), h.lit(const C3(0.6, 0.28, 0.24), 0.5)]));
  for (var i = 0; i < 18; i++) {
    cv.drawRect(_r(92.0 + i * 21, 561, 7, 38), _fill(h.lit(i.isEven ? const C3(0.95, 0.8, 0.45) : const C3(0.35, 0.5, 0.5), 0.8), 0.6));
  }
  final pil = ui.RRect.fromRectAndRadius(_r(92, 528, 108, 38), const ui.Radius.circular(16));
  cv.drawRRect(pil, _down(pil.outerRect, [h.lit(const C3(0.98, 0.95, 0.9), 1), h.lit(const C3(0.7, 0.68, 0.7), 0.5)]));
  // a trunk of clothes, a shelf of school books, a clay doll
  final box = _r(1010, 470, 190, 118);
  cv.drawOval(_r(1000, 576, 230, 24), _fill(h.shade * 0.1, 0.6, 7));
  cv.drawRect(box, _down(box, [h.lit(const C3(0.3, 0.42, 0.5), 0.9), h.lit(const C3(0.18, 0.26, 0.32), 0.4)]));
  cv.drawRect(_r(1004, 462, 202, 26), _down(_r(1004, 462, 202, 26), [h.lit(const C3(0.42, 0.56, 0.64), 1), h.lit(const C3(0.24, 0.34, 0.42), 0.5)]));
  for (final x in const [1022.0, 1176.0]) {
    cv.drawRect(_r(x, 462, 12, 126), _fill(h.lit(const C3(0.72, 0.58, 0.3), 0.8)));
  }
  cv.drawRect(_r(1096, 482, 20, 18), _fill(h.lit(const C3(0.85, 0.68, 0.32), 1)));
  cv.drawRect(_r(940, 300, 260, 12), _down(_r(940, 300, 260, 12), [h.lit(teak * 1.5, 1), h.lit(teak * 0.7, 0.4)]));
  cv.drawRect(_r(940, 312, 260, 12), _fill(h.shade * 0.15, 0.4, 5));
  var bx = 952.0;
  for (var i = 0; i < 9; i++) {
    final w = r.uniform(11, 20), hh = r.uniform(46, 66);
    final b = _r(bx, 300 - hh, w, hh);
    final k = const [C3(0.7, 0.2, 0.18), C3(0.2, 0.42, 0.62), C3(0.85, 0.62, 0.22), C3(0.28, 0.52, 0.34), C3(0.55, 0.3, 0.55)][i % 5];
    cv.drawRect(b, ui.Paint()..shader = ui.Gradient.linear(b.centerLeft, b.centerRight, [_c(h.lit(k * 1.2, 1)), _c(h.lit(k * 0.6, 0.4))]));
    cv.drawRect(_r(bx + 2, 300 - hh * 0.8, w - 4, 4), _fill(h.lit(const C3(0.95, 0.9, 0.7), 0.9), 0.8));
    bx += w + 1;
  }
  _pot(cv, h, 1160, 300, 13, const C3(0.68, 0.34, 0.2));
  // clothes on a line
  cv.drawPath(ui.Path()..moveTo(40, 230)..quadraticBezierTo(220, 262, 420, 226), _pen(h.lit(const C3(0.8, 0.74, 0.6), 0.8), 2));
  for (final (x, w, k) in const [(92.0, 74.0, C3(0.9, 0.66, 0.16)), (196.0, 60.0, C3(0.72, 0.24, 0.3)), (290.0, 82.0, C3(0.3, 0.52, 0.56))]) {
    final p = ui.Path()..moveTo(x, 244)..lineTo(x + w, 246)..quadraticBezierTo(x + w + 6, 320, x + w - 4, 384)..quadraticBezierTo(x + w / 2, 396, x + 4, 380)..quadraticBezierTo(x - 5, 310, x, 244)..close();
    cv.drawPath(p.shift(const ui.Offset(9, 8)), _fill(h.shade * 0.15, 0.35, 7));
    cv.drawPath(p, _fill(h.lit(k, 0.8)));
    cv.save();
    cv.clipPath(p);
    for (var i = 0; i < 6; i++) {
      cv.drawLine(ui.Offset(x + w * i / 6, 244), ui.Offset(x + w * i / 6 + 5, 392), _pen(h.lit(k * (i.isEven ? 0.5 : 1.35), 0.8), 7, 0.4, 3));
    }
    cv.restore();
  }
  _finish(cv, h, edge: 0.6);
}

/// A glass jar with what is in it: grains, sweets, murukku.
void _glassJar(ui.Canvas cv, _Hour h, PyRandom r, double x, double base, double w, double hh, C3 k, int what) {
  final b = ui.RRect.fromRectAndRadius(_r(x, base - hh, w, hh), ui.Radius.circular(w * 0.18));
  cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x + w * 0.6, base), width: w * 1.3, height: 7), _fill(h.shade * 0.1, 0.5, 3));
  cv.drawRRect(b, _fill(h.lit(const C3(0.72, 0.8, 0.82), 0.7), 0.55));
  cv.save();
  cv.clipRRect(b);
  final top = base - hh * 0.74;
  cv.drawRect(_r(x, top, w, hh), ui.Paint()..shader = ui.Gradient.linear(ui.Offset(x, 0), ui.Offset(x + w, 0), [_c(h.lit(k * 1.1, 1)), _c(h.lit(k * 0.62, 0.5))]));
  for (var i = 0; i < 60; i++) {
    final px = r.uniform(x + 2, x + w - 2), py = r.uniform(top, base - 2), f = 1 - (px - x) / w;
    if (what == 0) {
      cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(px, py), width: 3.4, height: 2.2), _fill(h.lit(k * r.uniform(0.65, 1.3), f), 0.9));
    } else if (what == 1 && i < 22) {
      cv.drawCircle(ui.Offset(px, py), 5.4, ui.Paint()..shader = ui.Gradient.radial(ui.Offset(px - 2, py - 2), 7, [_c(h.lit(k * 1.45, 1)), _c(h.lit(k * 0.6, 0.4))]));
    } else if (what == 2 && i < 14) {
      cv.drawCircle(ui.Offset(px, py), 6, _pen(h.lit(k * 1.2, f), 2.4));
      cv.drawCircle(ui.Offset(px, py), 2.4, _pen(h.lit(k * 0.7, f), 1.6));
    }
  }
  cv.restore();
  cv.drawRRect(b, _pen(h.lit(const C3(0.3, 0.36, 0.38), 0.5), 1.3, 0.8));
  cv.drawRRect(ui.RRect.fromRectAndRadius(_r(x + w * 0.12, base - hh * 0.9, w * 0.13, hh * 0.74), ui.Radius.circular(3)), _fill(const C3(1, 1, 1), 0.55));
  cv.drawRRect(ui.RRect.fromRectAndRadius(_r(x + w * 0.8, base - hh * 0.8, w * 0.06, hh * 0.5), const ui.Radius.circular(2)), _fill(const C3(1, 1, 1), 0.3));
  final lid = _r(x - 1.5, base - hh - 5, w + 3, 11);
  cv.drawRRect(ui.RRect.fromRectAndRadius(lid, const ui.Radius.circular(3)), ui.Paint()..shader = ui.Gradient.linear(lid.centerLeft, lid.centerRight, [_c(h.lit(const C3(0.86, 0.3, 0.22), 1)), _c(h.lit(const C3(0.4, 0.1, 0.08), 0.5))]));
}

void _plank(ui.Canvas cv, _Hour h, PyRandom r, double x, double y, double w, double hh) {
  const teak = C3(0.46, 0.28, 0.15);
  cv.drawRect(_r(x + 6, y + hh, w, 13), _fill(h.shade * 0.1, 0.5, 5));
  final b = _r(x, y, w, hh);
  cv.drawRect(b, _down(b, [h.lit(teak * 1.7, 1), h.lit(teak * 1.1, 0.7), h.lit(teak * 0.55, 0.3)], [0, 0.25, 1]));
  for (var i = 0; i < w / 26; i++) {
    final px = r.uniform(x, x + w - 30), py = y + r.uniform(3, hh - 2);
    cv.drawLine(ui.Offset(px, py), ui.Offset(px + r.uniform(12, 40), py + r.uniform(-1, 1)), _pen(h.lit(teak * 0.4, 0.3), 1, 0.5));
  }
}

void _shop(ui.Canvas cv) {
  const h = _indoorDay;
  final r = PyRandom(51);
  _room(cv, h, r, const C3(0.6, 0.72, 0.62), 520, 330);
  for (var row = 0; row < 3; row++) {
    final y = 180.0 + row * 110;
    cv.drawRect(_r(680, y - 92, 560, 92), _fill(h.shade * 0.3, 0.2, 8)); // the shade between the shelves
    _plank(cv, h, r, 680, y, 560, 18);
    for (var i = 0; i < 7; i++) {
      const hues = [C3(0.93, 0.7, 0.2), C3(0.85, 0.32, 0.2), C3(0.45, 0.62, 0.28), C3(0.95, 0.88, 0.72), C3(0.74, 0.46, 0.2)];
      _glassJar(cv, h, r, 716 + i * 76.0, y, 50, 72, hues[(i * 2 + row) % 5], (i + row * 2) % 3);
    }
    for (final x in const [690.0, 1220.0]) {
      cv.drawPath(_poly([(x, y + 18), (x + 12, y + 18), (x, y + 46)]), _fill(h.lit(const C3(0.35, 0.2, 0.1), 0.5)));
    }
  }
  // the calendar, where it always hung
  cv.drawRect(_r(388, 130, 150, 200), _fill(h.shade * 0.1, 0.45, 6));
  cv.drawRect(_r(380, 120, 150, 200), _down(_r(380, 120, 150, 200), [h.lit(const C3(0.99, 0.97, 0.92), 0.95), h.lit(const C3(0.9, 0.87, 0.8), 0.85)]));
  cv.drawRect(_r(380, 120, 150, 50), _fill(h.lit(const C3(0.76, 0.13, 0.1), 0.95)));
  cv.drawCircle(const ui.Offset(455, 145), 15, _fill(h.lit(const C3(0.96, 0.76, 0.26), 1)));
  for (var q = 0; q < 4; q++) {
    for (var k = 0; k < 5; k++) {
      cv.drawRect(_r(392.0 + k * 27, 185.0 + q * 32, 18, 18), _fill(h.lit(k == 4 ? const C3(0.75, 0.2, 0.16) : const C3(0.36, 0.35, 0.36), 0.8), 0.55));
    }
  }
  cv.drawLine(const ui.Offset(455, 98), const ui.Offset(420, 120), _pen(h.lit(const C3(0.4, 0.34, 0.26), 0.7), 1.6));
  cv.drawLine(const ui.Offset(455, 98), const ui.Offset(490, 120), _pen(h.lit(const C3(0.4, 0.34, 0.26), 0.7), 1.6));
  // strings of little packets
  for (var k = 0; k < 4; k++) {
    final x = 218.0 + k * 34;
    cv.drawLine(ui.Offset(x, 60), ui.Offset(x, 262), _pen(h.lit(const C3(0.7, 0.65, 0.5), 0.8), 1.4));
    for (var i = 0; i < 6; i++) {
      final kk = const [C3(0.9, 0.24, 0.18), C3(0.96, 0.75, 0.16), C3(0.2, 0.5, 0.75), C3(0.3, 0.62, 0.32)][(k + i) % 4];
      cv.save();
      cv.translate(x, 74.0 + i * 32);
      cv.rotate(r.uniform(-0.12, 0.12));
      cv.drawRect(_r(-11, 3, 24, 28), _fill(h.shade * 0.1, 0.3, 3));
      cv.drawRect(_r(-13, 0, 26, 28), _down(_r(-13, 0, 26, 28), [h.lit(kk * 1.3, 1), h.lit(kk * 0.7, 0.7)]));
      cv.drawOval(_r(-8, 8, 16, 11), _fill(h.lit(const C3(0.98, 0.95, 0.85), 1), 0.9));
      cv.drawRect(_r(-9, 2, 4, 24), _fill(const C3(1, 1, 1), 0.28));
      cv.restore();
    }
  }
  // a hand of bananas from a hook
  cv.drawLine(const ui.Offset(112, 60), const ui.Offset(112, 128), _pen(h.lit(const C3(0.5, 0.42, 0.28), 0.6), 5));
  for (var row = 0; row < 5; row++) {
    for (var i = -3; i <= 3; i++) {
      final y0 = 132.0 + row * 24, x1 = 112 + i * 15.0;
      final p = ui.Path()
        ..moveTo(112 + i * 5.0, y0)
        ..quadraticBezierTo(x1 + i * 4, y0 + 4, x1 + i * 2.4, y0 + 34 - i.abs() * 3);
      cv.drawPath(p, _pen(h.lit(const C3(0.4, 0.32, 0.08), 0.3), 13));
      cv.drawPath(p, _pen(h.lit(const C3(0.93, 0.76, 0.18), i < 1 ? 1 : 0.55), 10));
      cv.drawPath(p.shift(const ui.Offset(-2, -1)), _pen(h.lit(const C3(1, 0.93, 0.5), 1), 2.6, 0.7));
      cv.drawCircle(ui.Offset(x1 + i * 2.4, y0 + 36 - i.abs() * 3), 2.4, _fill(h.lit(const C3(0.2, 0.14, 0.06), 0.4)));
    }
  }
  // the hanging scale
  final brass = h.lit(const C3(0.82, 0.62, 0.26), 0.95);
  cv.drawLine(const ui.Offset(596, 56), const ui.Offset(596, 214), _pen(brass * 0.7, 3));
  cv.drawLine(const ui.Offset(546, 218), const ui.Offset(646, 210), _pen(brass, 5));
  for (final (x, y) in const [(546.0, 218.0), (646.0, 210.0)]) {
    cv.drawLine(ui.Offset(x, y), ui.Offset(x - 22, y + 82), _pen(brass * 0.8, 1.4));
    cv.drawLine(ui.Offset(x, y), ui.Offset(x + 22, y + 82), _pen(brass * 0.8, 1.4));
    cv.drawArc(ui.Rect.fromCenter(center: ui.Offset(x, y + 81), width: 52, height: 30), 0, pi, true, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(x - 26, 0), ui.Offset(x + 26, 0), [_c(brass * 1.3), _c(brass * 0.5)]));
  }
  _pot(cv, h, 1140, 640, 40, const C3(0.66, 0.33, 0.2));
  _finish(cv, h, edge: 0.5);
}

void _muruganRoom(ui.Canvas cv) {
  const h = _indoorDay;
  final r = PyRandom(41);
  _room(cv, h, r, const C3(0.9, 0.74, 0.55), 560, 760);
  _window(cv, h, r, _r(860, 130, 300, 250), day: true, frame: 16);
  _plank(cv, h, r, 844, 384, 332, 16);
  for (var k = 0; k < 6; k++) {
    cv.drawPath(
        _poly([(876.0 + k * 46, 384), (914.0 + k * 46, 384), (690.0 + k * 74, 720), (610.0 + k * 74, 720)]),
        ui.Paint()
          ..blendMode = ui.BlendMode.plus
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 5)
          ..shader = ui.Gradient.linear(const ui.Offset(960, 380), const ui.Offset(760, 720), const [ui.Color(0x34FFF0C8), ui.Color(0x0AFFF0C8)]));
  }
  cv.drawRect(_r(342, 156, 330, 300), _fill(h.shade * 0.1, 0.4, 9));
  paintChart(Cx(cv), 330, 140, 330, 300);
  _plank(cv, h, r, 40, 270, 260, 22);
  _pot(cv, h, 100, 270, 27, const C3(0.86, 0.62, 0.22), brass: true);
  _pot(cv, h, 168, 270, 21, const C3(0.6, 0.62, 0.66), brass: true);
  _glassJar(cv, h, r, 210, 270, 44, 62, const C3(0.93, 0.7, 0.2), 2);
  // his umbrella and spare towel on pegs
  for (final (x, k) in const [(80.0, C3(0.94, 0.5, 0.16)), (138.0, C3(0.96, 0.95, 0.9))]) {
    final p = ui.Path()..moveTo(x, 330)..quadraticBezierTo(x + 24, 336, x + 38, 330)..quadraticBezierTo(x + 44, 400, x + 34, 462)..quadraticBezierTo(x + 18, 468, x + 4, 460)..quadraticBezierTo(x - 6, 396, x, 330)..close();
    cv.drawPath(p.shift(const ui.Offset(8, 7)), _fill(h.shade * 0.1, 0.35, 6));
    cv.drawPath(p, _fill(h.lit(k, 0.8)));
    cv.save();
    cv.clipPath(p);
    for (var i = 0; i < 5; i++) {
      cv.drawLine(ui.Offset(x + i * 9, 328), ui.Offset(x + i * 9 + 3, 470), _pen(h.lit(k * (i.isEven ? 0.55 : 1.3), 0.8), 5, 0.4, 2.4));
    }
    cv.restore();
    cv.drawCircle(ui.Offset(x + 19, 330), 5, _fill(h.lit(const C3(0.4, 0.24, 0.12), 0.8)));
  }
  // the woven mat
  final mat = _poly([(120, 610), (760, 610), (820, 690), (60, 690)]);
  cv.drawPath(mat.shift(const ui.Offset(6, 6)), _fill(h.shade * 0.1, 0.5, 6));
  cv.drawPath(mat, _down(_r(60, 610, 760, 80), [h.lit(const C3(0.82, 0.66, 0.4), 0.9), h.lit(const C3(0.68, 0.5, 0.28), 0.8)]));
  cv.save();
  cv.clipPath(mat);
  for (var i = 0; i < 90; i++) {
    cv.drawLine(ui.Offset(120 + i * 7.1, 610), ui.Offset(60 + i * 8.45, 690), _pen(h.lit(i % 9 < 2 ? const C3(0.7, 0.2, 0.16) : const C3(0.5, 0.36, 0.18), 0.7), i % 9 < 2 ? 4 : 1, i % 9 < 2 ? 0.6 : 0.5));
  }
  for (var i = 0; i < 16; i++) {
    cv.drawLine(ui.Offset(50, 612.0 + i * 5), ui.Offset(830, 612.0 + i * 5), _pen(h.lit(const C3(0.95, 0.82, 0.55), 1), 0.9, 0.35));
  }
  cv.restore();
  _pot(cv, h, 1150, 640, 40, const C3(0.68, 0.34, 0.2));
  _pot(cv, h, 1218, 662, 26, const C3(0.86, 0.62, 0.22), brass: true);
  _finish(cv, h, edge: 0.5);
}

/// Inside Malli's home at night: the moon at the window, the lamp on the floor.
void _malliRoom(ui.Canvas cv) {
  const h = _Hour([C3(0.02, 0.04, 0.13), C3(0.06, 0.1, 0.26), C3(0.13, 0.19, 0.36)], C3(0.86, 0.6, 0.4), C3(0.19, 0.15, 0.22), 330, 420, 0.6, lamps: true, stars: true);
  final r = PyRandom(71);
  _room(cv, h, r, const C3(0.8, 0.62, 0.46), 560, 330);
  _window(cv, h, r, _r(880, 140, 260, 220), day: false, frame: 15);
  _plank(cv, h, r, 866, 366, 288, 14);
  for (var k = 0; k < 4; k++) {
    cv.drawPath(
        _poly([(892.0 + k * 62, 372), (944.0 + k * 62, 372), (820.0 + k * 92, 720), (730.0 + k * 92, 720)]),
        ui.Paint()
          ..blendMode = ui.BlendMode.plus
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 7)
          ..shader = ui.Gradient.linear(const ui.Offset(960, 370), const ui.Offset(860, 720), const [ui.Color(0x26A8C4FF), ui.Color(0x07A8C4FF)]));
  }
  // family pictures and a shelf
  _plank(cv, h, r, 470, 300, 260, 14);
  _pot(cv, h, 510, 300, 20, const C3(0.86, 0.62, 0.22), brass: true);
  _pot(cv, h, 560, 300, 15, const C3(0.68, 0.34, 0.2));
  _glassJar(cv, h, r, 600, 300, 34, 50, const C3(0.93, 0.7, 0.2), 1);
  _pot(cv, h, 684, 300, 18, const C3(0.6, 0.62, 0.66), brass: true);
  for (final (x, y, w, hh) in const [(480.0, 118.0, 74.0, 92.0), (584.0, 132.0, 92.0, 70.0)]) {
    cv.drawRect(_r(x + 5, y + 6, w, hh), _fill(h.shade * 0.1, 0.5, 5));
    cv.drawRect(_r(x, y, w, hh), _fill(h.lit(const C3(0.46, 0.28, 0.15), 0.9)));
    final p = _r(x + 7, y + 7, w - 14, hh - 14);
    cv.drawRect(p, _down(p, [h.lit(const C3(0.95, 0.72, 0.42), 1), h.lit(const C3(0.4, 0.5, 0.28), 0.8)]));
    cv.drawCircle(p.center - ui.Offset(0, hh * 0.08), w * 0.13, _fill(h.lit(const C3(0.92, 0.72, 0.2), 1)));
    cv.drawRect(ui.Rect.fromCenter(center: p.center + ui.Offset(0, hh * 0.14), width: w * 0.05, height: hh * 0.3), _fill(h.lit(const C3(0.35, 0.2, 0.1), 0.8)));
  }
  _pot(cv, h, 1190, 640, 38, const C3(0.66, 0.33, 0.2));
  _shine(cv, 300, 420, 650, const C3(1, 0.62, 0.25), 0.26);
  brassLamp(Cx(cv), 330, 655, 0.38, lit: false);
  _finish(cv, h, edge: 0.6);
}

const _hollow = _Hour([C3(0.42, 0.24, 0.08), C3(0.95, 0.72, 0.3), C3(1, 0.88, 0.52)], C3(1.15, 0.95, 0.6), C3(0.36, 0.22, 0.14), 640, 330, 0.8);

/// Bark or heartwood between two curves, grooved and lit from the middle.
void _woodWall(ui.Canvas cv, PyRandom r, ui.Path shape, double x0, double x1, _Hour h, double d, {int grooves = 60, bool veins = false}) {
  const k = C3(0.46, 0.27, 0.12);
  cv.drawPath(
      shape,
      ui.Paint()
        ..shader = ui.Gradient.linear(ui.Offset(x0, 0), ui.Offset(x1, 0), [_c(h.far(h.lit(k * 0.5, 0.05), d)), _c(h.far(h.lit(k * 0.95, 0.4), d)), _c(h.far(h.lit(k * 1.7, 1), d))], [0, 0.55, 1]));
  cv.save();
  cv.clipPath(shape);
  for (var i = 0; i < grooves; i++) {
    final u = r.random(), x = x0 + (x1 - x0) * u, w = r.uniform(2, 9);
    final p = ui.Path()..moveTo(x + (x1 - x0) * 0.25, -20);
    p.cubicTo(x + (x1 - x0) * 0.25 + r.uniform(-16, 16), 160, x + r.uniform(-22, 22), 380, x - (x1 - x0) * 0.12, 740);
    cv.drawPath(p, _pen(h.far(h.lit(k * 0.28, 0), d), w, 0.4, w * 0.25));
    cv.drawPath(p.shift(ui.Offset((x1 > x0 ? -1 : 1) * w * 0.8, 0)), _pen(h.far(h.lit(k * 2.1, 1), d), w * 0.35, 0.2 + 0.35 * u, 0.8));
  }
  if (veins) {
    for (var i = 0; i < 5; i++) {
      // sap that shines through the wood
      final u = r.uniform(0.2, 0.9), x = x0 + (x1 - x0) * u;
      final p = ui.Path()..moveTo(x + (x1 - x0) * 0.2, -20);
      p.cubicTo(x + r.uniform(-30, 60), 180, x + r.uniform(-40, 40), 420, x - (x1 - x0) * 0.1, 740);
      cv.drawPath(p, _pen(const C3(1, 0.78, 0.3), 13, 0.24, 9));
      cv.drawPath(p, _pen(const C3(1, 0.93, 0.62), 2.6, 0.85, 0.8));
    }
  }
  cv.restore();
}

void _treeWorld(ui.Canvas cv, _Hour h) {
  if (_on(0)) {
    final r = PyRandom(611);
    cv.drawRect(_r(0, 0, 1280, 720), _down(_r(0, 0, 1280, 720), const [C3(0.3, 0.16, 0.05), C3(0.74, 0.5, 0.19), C3(0.66, 0.43, 0.17)], [0, 0.55, 1]));
    _shine(cv, 640, 400, 560, const C3(1, 0.8, 0.42), 0.3);
    for (var i = 0; i < 14; i++) {
      // rays from the heart of the tree
      final a = i * pi * 2 / 14 + r.uniform(-0.1, 0.1);
      cv.drawPath(
          _poly([(640, 400), (640 + math.cos(a) * 1000, 400 + math.sin(a) * 1000), (640 + math.cos(a + 0.12) * 1000, 400 + math.sin(a + 0.12) * 1000)]),
          ui.Paint()
            ..blendMode = ui.BlendMode.plus
            ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 12)
            ..shader = ui.Gradient.radial(const ui.Offset(640, 400), 760, const [ui.Color(0x00FFE0A0), ui.Color(0x20FFE0A0), ui.Color(0x00FFE0A0)], const [0, 0.35, 1]));
    }
  }
  if (_on(1)) {
    // arches of the hollow, one behind another
    for (var a = 0; a < 3; a++) {
      final r = PyRandom(620 + a), d = const [0.86, 0.66, 0.42][a], hw = const [190.0, 290.0, 400.0][a], top = const [250.0, 168.0, 80.0][a], base = const [560.0, 580.0, 610.0][a];
      final th = 60.0 + a * 34;
      for (final s in const [-1.0, 1.0]) {
        final p = ui.Path()
          ..moveTo(640, top - th)
          ..cubicTo(640 + s * hw * 0.9, top - th, 640 + s * (hw + th), top + 90, 640 + s * (hw + th * 1.6), base + 30)
          ..lineTo(640 + s * (hw - th * 0.1), base + 30)
          ..cubicTo(640 + s * hw, top + 130, 640 + s * hw * 0.7, top, 640, top)
          ..close();
        _woodWall(cv, r, p, 640 + s * (hw + th * 1.6), 640 + s * hw * 0.5, h, d, grooves: 26, veins: a == 2);
      }
      cv.drawRect(_r(0, base - 120, 1280, 170), ui.Paint()..shader = ui.Gradient.linear(ui.Offset(0, base - 120), ui.Offset(0, base + 40), [_c(h.sky[2], 0), _c(h.sky[2], 0.4)]));
    }
  }
  if (!_on(2)) return;
  final r = PyRandom(61);
  // the mossy golden floor
  final f = _r(0, 596, 1280, 124);
  cv.drawRect(f, _down(f, const [C3(0.96, 0.76, 0.4), C3(0.72, 0.48, 0.2), C3(0.4, 0.23, 0.09)], [0, 0.4, 1]));
  cv.drawRect(_r(0, 576, 1280, 40), _fill(const C3(1, 0.86, 0.52), 0.5, 14));
  for (var i = 0; i < 26; i++) {
    // roots lying across it
    final y = r.uniform(612, 712), x = r.uniform(-60, 1200), l = r.uniform(120, 420), w = 3 + (y - 600) * 0.09;
    final p = ui.Path()..moveTo(x, y)..cubicTo(x + l * 0.3, y - r.uniform(4, 16), x + l * 0.6, y + r.uniform(2, 12), x + l, y - r.uniform(-4, 8));
    cv.drawPath(p.shift(ui.Offset(0, w * 0.7)), _pen(h.lit(const C3(0.2, 0.1, 0.03), 0), w, 0.4, 2));
    cv.drawPath(p, _pen(h.lit(const C3(0.5, 0.3, 0.13), 0.6), w));
    cv.drawPath(p.shift(ui.Offset(0, -w * 0.3)), _pen(h.lit(const C3(0.95, 0.68, 0.32), 1), w * 0.25, 0.7));
  }
  for (var i = 0; i < 400; i++) {
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(r.uniform(0, 1280), r.uniform(604, 720)), width: r.uniform(2, 7), height: r.uniform(1, 2.6)), _fill(h.lit(const C3(0.72, 0.5, 0.2) * r.uniform(0.5, 1.5), 0.9), 0.55));
  }
  for (final s in const [-1.0, 1.0]) {
    final x0 = s < 0 ? 0.0 : 1280.0;
    final p = ui.Path()..moveTo(x0, -10)..lineTo(x0 - s * 420, -10)..cubicTo(x0 - s * 330, 130, x0 - s * 300, 400, x0 - s * 210, 640)..quadraticBezierTo(x0 - s * 190, 690, x0 - s * 120, 730)..lineTo(x0, 730)..close();
    _woodWall(cv, r, p, x0, x0 - s * 420, h, 0, grooves: 70, veins: true);
  }
  // hanging roots, thick and hairy, each with a drop of light
  for (var i = 0; i < 13; i++) {
    final x = r.uniform(250, 1030), len = r.uniform(70, 250), w = r.uniform(7, 16);
    final p = ui.Path()..moveTo(x, -14)..cubicTo(x + r.uniform(-34, 34), len * 0.35, x + r.uniform(-34, 34), len * 0.75, x + r.uniform(-14, 14), len);
    final m = p.computeMetrics().first;
    for (var q = 0.0; q < m.length; q += 2) {
      final o = m.getTangentForOffset(q)!.position, ww = w * (1 - q / m.length * 0.8) / 2;
      cv.drawCircle(o, ww, ui.Paint()..shader = ui.Gradient.radial(o + ui.Offset(x < 640 ? ww * 0.5 : -ww * 0.5, 0), ww * 1.7, [_c(h.lit(const C3(0.66, 0.42, 0.19), 1)), _c(h.lit(const C3(0.2, 0.11, 0.05), 0.3))]));
    }
    for (var q = 10.0; q < m.length; q += 13) {
      final o = m.getTangentForOffset(q)!.position, s = r.random() < 0.5 ? -1 : 1;
      cv.drawPath(ui.Path()..moveTo(o.dx, o.dy)..quadraticBezierTo(o.dx + s * 8, o.dy + 4, o.dx + s * 11, o.dy + 16), _pen(h.lit(const C3(0.42, 0.25, 0.1), 0.6), 1.2, 0.8));
    }
    final e = m.getTangentForOffset(m.length)!.position;
    _shine(cv, e.dx, e.dy, 46, const C3(1, 0.85, 0.42), 0.9);
    cv.drawOval(ui.Rect.fromCenter(center: e + const ui.Offset(0, 3), width: 9, height: 13), _fill(const C3(1, 0.98, 0.84)));
  }
  // heaps of what was lost: slippers on the left, umbrellas on the right
  const cols = [C3(0.78, 0.18, 0.14), C3(0.18, 0.34, 0.62), C3(0.32, 0.2, 0.14), C3(0.88, 0.62, 0.2), C3(0.2, 0.5, 0.32)];
  void slipper(double x, double y, double s, double ang, C3 k) {
    cv.save();
    cv.translate(x, y);
    cv.rotate(ang);
    final p = ui.Path()..moveTo(-27 * s, 0)..cubicTo(-28 * s, -11 * s, -6 * s, -7 * s, 4 * s, -11 * s)..cubicTo(20 * s, -15 * s, 31 * s, -8 * s, 29 * s, 1 * s)..cubicTo(26 * s, 11 * s, 6 * s, 7 * s, -6 * s, 8 * s)..cubicTo(-18 * s, 10 * s, -27 * s, 9 * s, -27 * s, 0)..close();
    cv.drawPath(p.shift(ui.Offset(3 * s, 6 * s)), _fill(h.shade * 0.1, 0.5, 3));
    cv.drawPath(p.shift(ui.Offset(0, 3.4 * s)), _fill(h.lit(k * 0.4, 0.4)));
    cv.drawPath(p, ui.Paint()..shader = ui.Gradient.linear(ui.Offset(0, -12 * s), ui.Offset(0, 10 * s), [_c(h.lit(k * 1.3, 1)), _c(h.lit(k * 0.7, 0.5))]));
    final st = ui.Path()..moveTo(18 * s, -4 * s)..quadraticBezierTo(6 * s, -20 * s, -4 * s, -8 * s)..moveTo(18 * s, -4 * s)..quadraticBezierTo(8 * s, 4 * s, -3 * s, 7 * s);
    cv.drawPath(st, _pen(h.lit(const C3(0.16, 0.1, 0.08), 0.4), 5 * s));
    cv.drawPath(st.shift(ui.Offset(-0.6 * s, -1 * s)), _pen(h.lit(const C3(0.95, 0.88, 0.72), 1), 2 * s, 0.85));
    cv.restore();
  }
  void umbrella(double x, double y, double s, double ang, C3 k) {
    cv.save();
    cv.translate(x, y);
    cv.rotate(ang);
    cv.drawPath(_poly([(-8 * s, -46 * s), (16 * s, -46 * s), (9 * s, 42 * s), (0, 42 * s)]), _fill(h.shade * 0.1, 0.45, 4));
    cv.drawLine(ui.Offset(0, -72 * s), ui.Offset(0, -56 * s), _pen(h.lit(const C3(0.75, 0.72, 0.66), 1), 2.4 * s));
    for (var i = -2; i <= 2; i++) {
      final a = i * 4.6 * s;
      cv.drawPath(_poly([(0, -60 * s), (a - 3 * s, -8 * s), (a * 0.5 - 2 * s, 38 * s), (a * 0.5 + 2 * s, 38 * s), (a + 3 * s, -8 * s)]), _fill(h.lit(k * (i.isEven ? 1.15 : 0.62), i < 1 ? 0.95 : 0.5)));
    }
    cv.drawLine(ui.Offset(-9 * s, 10 * s), ui.Offset(9 * s, 8 * s), _pen(h.lit(k * 0.4, 0.4), 3 * s));
    final g = ui.Path()..moveTo(0, 38 * s)..lineTo(0, 56 * s)..arcToPoint(ui.Offset(-15 * s, 56 * s), radius: ui.Radius.circular(7.5 * s));
    cv.drawPath(g, _pen(h.lit(const C3(0.3, 0.16, 0.07), 0.4), 5.4 * s));
    cv.drawPath(g.shift(ui.Offset(-s, 0)), _pen(h.lit(const C3(0.8, 0.52, 0.26), 1), 1.6 * s, 0.8));
    cv.restore();
  }

  for (final (cx, base, w, hh, kind) in const [(160.0, 668.0, 250.0, 200.0, 0), (1120.0, 672.0, 240.0, 190.0, 1)]) {
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(cx, base), width: w * 2.2, height: 40), _fill(h.shade * 0.08, 0.6, 12));
    final heap = ui.Path()..moveTo(cx - w, base)..cubicTo(cx - w * 0.5, base - hh * 0.95, cx + w * 0.4, base - hh * 1.05, cx + w, base)..close();
    cv.drawPath(heap, _fill(h.lit(const C3(0.24, 0.14, 0.07), 0.4)));
    final items = [for (var i = 0; i < (kind == 0 ? 150 : 74); i++) (r.uniform(-0.93, 0.93), r.random())]..sort((a, b) => b.$2.compareTo(a.$2));
    for (final (u, v) in items) {
      final x = cx + u * w, y = base - 6 - v * hh * 0.82 * (1 - u * u), k = cols[r.randint(0, 4)] * r.uniform(0.75, 1.15);
      kind == 0 ? slipper(x, y, r.uniform(0.75, 1.15), r.uniform(-0.8, 0.8), k) : umbrella(x, y, r.uniform(0.62, 0.95), r.uniform(-1.4, 1.4), k);
    }
  }
  _finish(cv, h, edge: 0.55);
}

void _treeDoor(ui.Canvas cv, _Hour h, {required bool night}) {
  _sky(cv, h, PyRandom(33));
  _hills(cv, h, PyRandom(34));
  if (!_on(2)) return;
  final r = PyRandom(81);
  _ground(cv, h, r, 590, const C3(0.42, 0.46, 0.22), grass: false);
  cv.drawOval(ui.Rect.fromCenter(center: const ui.Offset(660, 690), width: 1300, height: 90), _fill(h.lit(const C3(0.1, 0.07, 0.04), 0), 0.6, 16));
  final trunk = ui.Path()
    ..moveTo(310, -10)
    ..cubicTo(300, 200, 305, 380, 280, 470)
    ..cubicTo(250, 570, 140, 640, 40, 690)
    ..quadraticBezierTo(200, 684, 330, 660)
    ..quadraticBezierTo(400, 700, 520, 676)
    ..quadraticBezierTo(640, 700, 760, 676)
    ..quadraticBezierTo(890, 702, 960, 660)
    ..quadraticBezierTo(1090, 688, 1250, 690)
    ..cubicTo(1140, 640, 1030, 570, 1000, 470)
    ..cubicTo(975, 380, 980, 200, 970, -10)
    ..close();
  const bark = C3(0.6, 0.38, 0.17);
  cv.drawPath(trunk, ui.Paint()..shader = ui.Gradient.linear(const ui.Offset(200, 0), const ui.Offset(1080, 0), [_c(h.lit(bark * 0.55, 0.4)), _c(h.lit(bark * 1.15, 1)), _c(h.lit(bark * 0.95, 0.7)), _c(h.lit(bark * 0.4, 0.05))], [0.05, 0.3, 0.6, 1]));
  cv.save();
  cv.clipPath(trunk);
  double at(double x, double y) => y < 440 ? x : x + (x - 640) * 1.45 * math.pow((y - 440) / 260, 1.8);
  // long plates of bark: a dark crack, a lit lip, small cross cracks
  for (var i = 0; i < 230; i++) {
    final x = 300 + 690 * r.random(), y0 = r.uniform(-60, 640), l = r.uniform(70, 260), w = r.uniform(2, 8), wob = r.uniform(3, 11), ph = r.uniform(0, 6);
    final p = ui.Path();
    for (var q = 0; q <= 14; q++) {
      final y = y0 + l * q / 14, px = at(x + math.sin(q * 0.9 + ph) * wob, y);
      q == 0 ? p.moveTo(px, y) : p.lineTo(px, y);
    }
    final f = ((980 - x) / 680).clamp(0.05, 1.0);
    cv.drawPath(p, _pen(h.lit(bark * 0.2, 0), w, 0.5, w * 0.22));
    cv.drawPath(p.shift(ui.Offset(w * 0.75, 1)), _pen(h.lit(bark * 1.8, f), w * 0.4, 0.55, 0.7));
    if (i % 2 == 0) {
      final y = y0 + l * 0.5, px = at(x, y);
      cv.drawLine(ui.Offset(px, y), ui.Offset(px + r.uniform(8, 26), y + r.uniform(-7, 7)), _pen(h.lit(bark * 0.25, 0), r.uniform(1, 2.6), 0.5));
    }
  }
  for (var i = 0; i < 90; i++) {
    // moss in the damp places, thicker near the roots
    final y = 720 - 420 * math.pow(r.random(), 1.8), x = r.uniform(120, 1160), q = r.uniform(5, 22);
    cv.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, y.toDouble()), width: q * 2.4, height: q), _fill(h.lit(const C3(0.42, 0.52, 0.17) * r.uniform(0.7, 1.2), 0.7), 0.3, q * 0.25));
  }
  // golden sap glowing in the deepest cracks
  for (var i = 0; i < 7; i++) {
    final x = 372.0 + i * 88 + r.uniform(-18, 18), ph = r.uniform(0, 6);
    final p = ui.Path();
    for (var q = 0; q <= 30; q++) {
      final y = -20 + q * 25.0, px = at(x + math.sin(q * 0.55 + ph) * 15, y);
      q == 0 ? p.moveTo(px, y) : p.lineTo(px, y);
    }
    cv.drawPath(p, _pen(const C3(1, 0.74, 0.25), 17, night ? 0.34 : 0.14, 9));
    cv.drawPath(p, _pen(const C3(1, 0.9, 0.5), 2.2, night ? 0.95 : 0.6, 0.7));
  }
  cv.drawRect(_r(0, 600, 1280, 120), ui.Paint()..shader = ui.Gradient.linear(const ui.Offset(0, 610), const ui.Offset(0, 700), [_c(h.shade * 0.2, 0), _c(h.shade * 0.2, 0.6)]));
  cv.drawRect(_r(0, 0, 1280, 190), ui.Paint()..shader = ui.Gradient.linear(const ui.Offset(0, 0), const ui.Offset(0, 190), [_c(h.shade * 0.25, 0.7), _c(h.shade * 0.25, 0)]));
  cv.restore();
  for (var i = 0; i < 64; i++) {
    final x = r.uniform(-10, 1290), y = (x < 300 || x > 980) ? r.uniform(640, 716) : r.uniform(694, 720);
    _tuft(cv, h, r, x, y, r.uniform(12, 26));
  }
  // the golden leaves, dark behind and bright in front
  final c = Cx(cv);
  for (var layer = 0; layer < 3; layer++) {
    for (var i = 0; i < 130; i++) {
      final x = r.uniform(-60, 1340), y = r.uniform(-40, 66 + layer * 28.0) + 30 * math.pow((x - 640).abs() / 640, 2);
      leaf(c, x, y, r.uniform(32, 56), r.uniform(0, 2 * pi), shade: (night ? 0.36 : 0.62) + layer * 0.17 + r.uniform(-0.05, 0.05));
    }
  }
  _shine(cv, 640, 60, 600, const C3(1, 0.85, 0.4), night ? 0.12 : 0.16);
  if (night) _shine(cv, 640, 470, 460, const C3(1, 0.74, 0.3), 0.16);
  _finish(cv, h, edge: 0.45);
}

/// A low village wall: old bricks showing through lime plaster, a rounded cap,
/// moss at the foot and its shadow on the ground.
void villageWall(Cx c, double x, double y, double w, double h) {
  double rnd(int a, int b) {
    final v = math.sin(a * 91.7 + b * 47.3) * 43758.5453;
    return v - v.floorToDouble();
  }

  final cv = c.cv;
  cv.save();
  cv.transform(c.ctm.m4());
  cv.drawRect(_r(x - 6, y + h - 6, w + 26, 20), _fill(const C3(0.12, 0.05, 0.04), 0.5, 8));
  cv.save();
  cv.clipRect(_r(x, y, w, h));
  cv.drawRect(_r(x, y, w, h), _fill(const C3(0.4, 0.3, 0.25)));
  const bw = 34.0, bh = 13.0;
  for (var j = 0; j * bh < h; j++) {
    for (var i = -1; i * bw < w; i++) {
      final f = 0.8 + 0.35 * rnd(i, j), bx = x + i * bw + (j.isOdd ? bw / 2 : 0), by = y + j * bh;
      final q = _r(bx + 1.2, by + 1.2, bw - 2.4, bh - 2.4);
      cv.drawRRect(ui.RRect.fromRectAndRadius(q, const ui.Radius.circular(2)), _down(q, [C3(0.72 * f, 0.37 * f, 0.26 * f), C3(0.5 * f, 0.24 * f, 0.17 * f)]));
      cv.drawLine(ui.Offset(bx + 3, by + 2), ui.Offset(bx + bw - 5, by + 2), _pen(const C3(1, 0.8, 0.62), 0.9, 0.3));
    }
  }
  // plaster that is still there
  for (var i = 0; i < 11; i++) {
    final px = x + w * rnd(i, 40), py = y + h * (0.15 + 0.6 * rnd(i, 41)), pw = 50 + 80 * rnd(i, 42), ph = 16 + 26 * rnd(i, 43);
    final p = ui.Path();
    for (var k = 0; k <= 16; k++) {
      final a = k * math.pi / 8, q = 0.8 + 0.3 * rnd(i * 20 + (k % 16), 44);
      final o = ui.Offset(px + math.cos(a) * pw / 2 * q, py + math.sin(a) * ph / 2 * q);
      k == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    cv.drawPath(p.shift(const ui.Offset(1.5, 2)), _fill(const C3(0.18, 0.08, 0.06), 0.45, 1.2));
    cv.drawPath(p, _fill(C3(0.86 - 0.08 * rnd(i, 45), 0.76, 0.62)));
  }
  for (var i = 0; i < 60; i++) {
    cv.drawCircle(ui.Offset(x + w * rnd(i, 50), y + h - 9 * rnd(i, 51)), 1.5 + 4 * rnd(i, 52), _fill(const C3(0.3, 0.4, 0.16), 0.4, 1.5));
  }
  final all = _r(x, y, w, h);
  cv.drawRect(all, ui.Paint()..shader = ui.Gradient.linear(all.topCenter, all.bottomCenter, [_c(const C3(1, 0.9, 0.7), 0.16), _c(const C3(0, 0, 0), 0), _c(const C3(0.1, 0.03, 0.03), 0.45)], [0, 0.3, 1]));
  cv.restore();
  final cap = _r(x - 7, y - 5, w + 14, 14);
  cv.drawRRect(ui.RRect.fromRectAndRadius(cap.shift(const ui.Offset(0, 5)), const ui.Radius.circular(6)), _fill(const C3(0.1, 0.04, 0.03), 0.5, 3));
  cv.drawRRect(ui.RRect.fromRectAndRadius(cap, const ui.Radius.circular(6)), _down(cap, const [C3(0.98, 0.88, 0.7), C3(0.8, 0.66, 0.52), C3(0.5, 0.38, 0.3)], const [0, 0.45, 1]));
  cv.restore();
}
