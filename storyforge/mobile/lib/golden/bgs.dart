// Backgrounds (places), copied from the approved Episode 1 code (bgs.py).
// Each place is painted once at 1.5x size, kept as a picture, and also kept as
// a soft blurred copy for close-ups.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'art.dart' show glow;
import 'cx.dart';
import 'places4.dart';
import 'pyrandom.dart';
import 'rich_places.dart';

const double ss = 1.5;
const int bw = 1920, bh = 1080;

void _lin(Cx c, double y0, double y1, List<(double, C3)> stops) {
  final g = LinearGradient(0, y0, 0, y1);
  for (final (p, k) in stops) {
    g.stopRgb(p, k.r, k.g, k.b);
  }
  c.setSource(g);
}

void _hut(Cx c, double x, double y, double w, double h, C3 wall, C3 roof,
    {bool lamp = false, bool night = false}) {
  rgb(c, wall);
  c.rectangle(x, y - h, w, h);
  c.fill();
  rgb(c, roof);
  c.moveTo(x - w * 0.12, y - h);
  c.lineTo(x + w / 2, y - h - h * 0.6);
  c.lineTo(x + w * 1.12, y - h);
  c.closePath();
  c.fill();
  rgb(c, wall * 0.6);
  c.rectangle(x + w * 0.4, y - h * 0.6, w * 0.2, h * 0.6);
  c.fill();
  if (lamp) {
    rgb(c, const C3(1, 0.75, 0.35));
    c.rectangle(x + w * 0.12, y - h * 0.7, w * 0.16, h * 0.22);
    c.fill();
    glow(c, x + w * 0.2, y - h * 0.6, w * 0.5, const C3(1, 0.7, 0.3), night ? 0.45 : 0.3);
  }
}

void _palm(Cx c, double x, double y, double h, C3 k) {
  rgb(c, k);
  c.setLineWidth(h * 0.05);
  c.moveTo(x, y);
  c.curveTo(x + h * 0.05, y - h * 0.5, x - h * 0.05, y - h * 0.8, x + h * 0.03, y - h);
  c.stroke();
  for (var i = 0; i < 7; i++) {
    final a = pi + 0.2 + i * 0.45;
    c.setLineWidth(h * 0.03);
    c.moveTo(x + h * 0.03, y - h);
    c.curveTo(
        x + math.cos(a) * h * 0.3,
        y - h + math.sin(a) * h * 0.25 - h * 0.08,
        x + math.cos(a) * h * 0.4,
        y - h + math.sin(a) * h * 0.3,
        x + math.cos(a) * h * 0.45,
        y - h + math.sin(a).abs() * h * 0.05 + h * 0.12);
    c.stroke();
  }
}

void _jars(Cx c) {
  for (var i = 0; i < 4; i++) {
    final x = [110.0, 190.0, 270.0, 360.0][i];
    final g = LinearGradient(x - 30, 0, x + 30, 0)
      ..stopRgb(0, 0.6, 0.42, 0.12)
      ..stopRgb(0.4, 0.98, 0.8, 0.35)
      ..stopRgb(1, 0.55, 0.36, 0.1);
    c.setSource(g);
    ell(c, x, 225, 26.0 + (i % 2) * 6, 26);
    c.fill();
    c.rectangle(x - 14, 195, 28, 8);
    c.fill();
  }
}

/// Draws place [name] in 1280x720 world units (the context is pre-scaled).
void paintPlace(Cx c, String name) {
  if (richPlaces && richPlaceNames.contains(name)) return paintRichPlace(c, name);
  final R = PyRandom(3);
  switch (name) {
    case 'forest' || 'forest_night':
      _lin(c, 0, 720, [
        (0, const C3(0.35, 0.2, 0.45)),
        (0.45, const C3(0.95, 0.5, 0.3)),
        (0.62, const C3(1, 0.75, 0.4)),
        (1, const C3(1, 0.8, 0.5))
      ]);
      c.paint();
      glow(c, 880, 430, 260, const C3(1, 0.85, 0.5), 0.8);
      rgb(c, const C3(1, 0.93, 0.7));
      ell(c, 880, 430, 55, 55);
      c.fill();
      final hills = [(const C3(0.55, 0.3, 0.4), 470.0), (const C3(0.35, 0.2, 0.3), 510.0)];
      for (var k = 0; k < hills.length; k++) {
        final (k3, yb) = hills[k];
        rgb(c, k3);
        c.moveTo(0, 720);
        for (var x = 0; x < 1300; x += 40) {
          c.lineTo(x.toDouble(), yb - 30 * math.sin(x * 0.006 + k * 2) - 15 * math.sin(x * 0.02));
        }
        c.lineTo(1280, 720);
        c.closePath();
        c.fill();
      }
      for (var k = 0; k < 14; k++) {
        final x = R.uniform(-40, 1320), w = R.uniform(25, 60);
        rgb(c, const C3(0.12, 0.08, 0.1));
        c.rectangle(x, 0, w, 600);
        c.fill();
        for (var j = 0; j < 4; j++) {
          rgb(c, const C3(0.1, 0.18, 0.12));
          final ex = x + w / 2 + R.uniform(-90, 90), ey = R.uniform(-40, 180);
          final rx = R.uniform(70, 140), ry = R.uniform(50, 90);
          ell(c, ex, ey, rx, ry);
          c.fill();
        }
      }
      _lin(c, 540, 720, [(0, const C3(0.35, 0.4, 0.18)), (1, const C3(0.18, 0.22, 0.1))]);
      c.rectangle(0, 540, 1280, 180);
      c.fill();
      rgb(c, const C3(0.6, 0.42, 0.28));
      c.moveTo(250, 720);
      c.curveTo(450, 640, 520, 590, 640, 560);
      c.lineTo(760, 560);
      c.curveTo(820, 600, 900, 650, 1100, 720);
      c.closePath();
      c.fill();
      for (var k = 0; k < 60; k++) {
        rgb(c, const C3(0.15, 0.25, 0.1));
        final x = R.uniform(0, 1280);
        c.moveTo(x, 720);
        final dx = R.uniform(-8, 8), dy = R.uniform(20, 60);
        c.lineTo(x + dx, 720 - dy);
        c.setLineWidth(3);
        c.stroke();
      }
      rgb(c, const C3(1, 0.75, 0.4), 0.25);
      c.rectangle(0, 0, 1280, 720);
      c.fill();
    case 'village_night':
    case 'well_area':
      _lin(c, 0, 720, [
        (0, const C3(0.03, 0.05, 0.14)),
        (0.6, const C3(0.1, 0.14, 0.3)),
        (1, const C3(0.14, 0.18, 0.3))
      ]);
      c.paint();
      for (var k = 0; k < 160; k++) {
        final a = R.uniform(0.3, 0.9);
        rgb(c, const C3(1, 1, 1), a);
        final x = R.uniform(0, 1280), y = R.uniform(0, 420);
        final rx = R.uniform(0.6, 1.8), ry = R.uniform(0.6, 1.8);
        ell(c, x, y, rx, ry);
        c.fill();
      }
      glow(c, 980, 140, 160, const C3(0.8, 0.85, 1), 0.35);
      rgb(c, const C3(0.95, 0.95, 0.88));
      ell(c, 980, 140, 48, 48);
      c.fill();
      rgb(c, const C3(0.85, 0.85, 0.8));
      ell(c, 965, 130, 9, 9);
      c.fill();
      ell(c, 995, 155, 6, 6);
      c.fill();
      rgb(c, const C3(0.06, 0.08, 0.15));
      c.moveTo(0, 560);
      for (var x = 0; x < 1300; x += 40) {
        c.lineTo(x.toDouble(), 520 - 25 * math.sin(x * 0.005));
      }
      c.lineTo(1280, 720);
      c.lineTo(0, 720);
      c.fill();
      for (final x in const [60.0, 300.0, 880.0, 1150.0]) {
        _palm(c, x, 560, R.uniform(200, 260), const C3(0.04, 0.05, 0.1));
      }
      final hx = [120.0, 420.0, 700.0, 960.0];
      for (var i = 0; i < 4; i++) {
        _hut(c, hx[i], 600, 170, 110, const C3(0.16, 0.17, 0.28), const C3(0.1, 0.09, 0.16),
            lamp: i == 1 || i == 3, night: true);
      }
      rgb(c, const C3(0.08, 0.1, 0.18));
      c.rectangle(0, 595, 1280, 125);
      c.fill();
      rgb(c, const C3(0.22, 0.22, 0.32));
      ell(c, 600, 660, 70, 18);
      c.fill();
      rgb(c, const C3(0.18, 0.18, 0.28));
      c.rectangle(530, 628, 140, 32);
      c.fill();
      rgb(c, const C3(0.28, 0.28, 0.38));
      ell(c, 600, 628, 70, 16);
      c.fill();
      rgb(c, const C3(0.02, 0.02, 0.05));
      ell(c, 600, 628, 56, 11);
      c.fill();
      c.setLineWidth(5);
      rgb(c, const C3(0.12, 0.1, 0.15));
      c.moveTo(545, 628);
      c.lineTo(560, 540);
      c.lineTo(640, 540);
      c.lineTo(655, 628);
      c.stroke();
    case 'lane':
      _lin(c, 0, 720, [
        (0, const C3(0.18, 0.15, 0.4)),
        (0.5, const C3(0.55, 0.3, 0.45)),
        (1, const C3(0.85, 0.5, 0.4))
      ]);
      c.paint();
      for (final x in const [40.0, 1180.0]) {
        _palm(c, x, 470, 230, const C3(0.12, 0.1, 0.2));
      }
      final xs = [-60.0, 200.0, 470.0, 740.0, 1010.0];
      for (var i = 0; i < 5; i++) {
        final x = xs[i];
        const w = 240.0, h = 200.0, y = 520.0;
        final wall = i % 2 == 1 ? const C3(0.78, 0.6, 0.45) : const C3(0.7, 0.5, 0.4);
        rgb(c, wall);
        c.rectangle(x, y - h, w, h);
        c.fill();
        rgb(c, const C3(0.45, 0.2, 0.15));
        c.moveTo(x - 12, y - h);
        c.lineTo(x + w + 12, y - h);
        c.lineTo(x + w - 10, y - h - 50);
        c.lineTo(x + 10, y - h - 50);
        c.closePath();
        c.fill();
        rgb(c, const C3(0.28, 0.16, 0.1));
        c.rectangle(x + w * 0.38, y - h * 0.6, w * 0.24, h * 0.6);
        c.fill();
        final lx = x + w * 0.16, ly = y - h * 0.45;
        glow(c, lx, ly, 90, const C3(1, 0.7, 0.3), 0.75);
        rgb(c, const C3(1, 0.88, 0.45));
        ell(c, lx, ly, 6, 9);
        c.fill();
        rgb(c, const C3(0.6, 0.35, 0.15));
        ell(c, lx, ly + 9, 10, 4);
        c.fill();
      }
      _lin(c, 515, 720, [(0, const C3(0.36, 0.33, 0.42)), (1, const C3(0.22, 0.2, 0.28))]);
      c.rectangle(0, 515, 1280, 205);
      c.fill();
      rgb(c, const C3(1, 0.6, 0.4), 0.12);
      c.rectangle(0, 0, 1280, 720);
      c.fill();
    case 'kitchen':
      _lin(c, 0, 720, [(0, const C3(0.55, 0.36, 0.22)), (1, const C3(0.42, 0.26, 0.16))]);
      c.paint();
      rgb(c, const C3(0.3, 0.18, 0.1));
      c.rectangle(0, 560, 1280, 160);
      c.fill();
      rgb(c, const C3(0.2, 0.25, 0.4));
      c.rectangle(860, 160, 200, 160);
      c.fill();
      rgb(c, const C3(0.35, 0.22, 0.12));
      c.setLineWidth(14);
      c.rectangle(860, 160, 200, 160);
      c.stroke();
      c.moveTo(960, 160);
      c.lineTo(960, 320);
      c.stroke();
      rgb(c, const C3(0.33, 0.2, 0.1));
      c.rectangle(80, 250, 360, 16);
      c.fill();
      _jars(c);
      glow(c, 640, 330, 420, const C3(1, 0.7, 0.35), 0.25);
    case 'bedroom':
      _lin(c, 0, 720, [(0, const C3(0.12, 0.15, 0.3)), (1, const C3(0.08, 0.1, 0.2))]);
      c.paint();
      rgb(c, const C3(0.06, 0.08, 0.18));
      c.rectangle(0, 580, 1280, 140);
      c.fill();
      rgb(c, const C3(0.02, 0.04, 0.12));
      c.rectangle(460, 140, 360, 300);
      c.fill();
      for (var k = 0; k < 40; k++) {
        final a = R.uniform(0.3, 0.9);
        rgb(c, const C3(1, 1, 1), a);
        final x = R.uniform(470, 810), y = R.uniform(150, 430);
        ell(c, x, y, 1.3, 1.3);
        c.fill();
      }
      rgb(c, const C3(0.95, 0.95, 0.88));
      ell(c, 720, 220, 34, 34);
      c.fill();
      rgb(c, const C3(0.3, 0.2, 0.12));
      c.setLineWidth(18);
      c.rectangle(460, 140, 360, 300);
      c.stroke();
      rgb(c, const C3(0.35, 0.24, 0.15));
      c.rectangle(440, 440, 400, 26);
      c.fill();
      rgb(c, const C3(0.55, 0.35, 0.3));
      c.rectangle(80, 560, 380, 40);
      c.fill();
    case 'square':
      _lin(c, 0, 720, [
        (0, const C3(0.45, 0.55, 0.8)),
        (0.45, const C3(1, 0.75, 0.6)),
        (0.7, const C3(1, 0.85, 0.55)),
        (1, const C3(0.95, 0.8, 0.6))
      ]);
      c.paint();
      glow(c, 320, 470, 300, const C3(1, 0.9, 0.6), 0.7);
      for (final x in const [-40.0, 170.0, 920.0, 1110.0]) {
        _hut(c, x, 560, 200, 130, const C3(0.82, 0.62, 0.45), const C3(0.6, 0.28, 0.18));
      }
      _palm(c, 1240, 560, 260, const C3(0.2, 0.3, 0.2));
      _palm(c, 60, 560, 230, const C3(0.2, 0.3, 0.2));
      _lin(c, 520, 720, [(0, const C3(0.78, 0.62, 0.45)), (1, const C3(0.62, 0.46, 0.32))]);
      c.rectangle(0, 540, 1280, 180);
      c.fill();
      rgb(c, const C3(1, 0.95, 0.85), 0.25);
      c.rectangle(0, 380, 1280, 340);
      c.fill();
    case 'square_eve':
      _lin(c, 0, 720, [
        (0, const C3(0.08, 0.06, 0.22)),
        (0.45, const C3(0.35, 0.18, 0.42)),
        (0.68, const C3(0.85, 0.42, 0.35)),
        (1, const C3(0.4, 0.28, 0.3))
      ]);
      c.paint();
      for (var k = 0; k < 70; k++) {
        final a = R.uniform(0.3, 0.8);
        rgb(c, const C3(1, 1, 1), a);
        final x = R.uniform(0, 1280), y = R.uniform(0, 300);
        ell(c, x, y, 1.2, 1.2);
        c.fill();
      }
      final hx = [-40.0, 170.0, 920.0, 1110.0];
      for (var i = 0; i < 4; i++) {
        _hut(c, hx[i], 560, 200, 130, const C3(0.42, 0.3, 0.32), const C3(0.3, 0.15, 0.15),
            lamp: i == 1 || i == 2, night: true);
      }
      _palm(c, 1240, 560, 260, const C3(0.12, 0.1, 0.18));
      _palm(c, 60, 560, 230, const C3(0.12, 0.1, 0.18));
      _lin(c, 520, 720, [(0, const C3(0.42, 0.32, 0.36)), (1, const C3(0.25, 0.18, 0.22))]);
      c.rectangle(0, 540, 1280, 180);
      c.fill();
    case 'kitchen_day':
      _lin(c, 0, 720, [(0, const C3(0.72, 0.52, 0.34)), (1, const C3(0.58, 0.4, 0.26))]);
      c.paint();
      rgb(c, const C3(0.42, 0.28, 0.17));
      c.rectangle(0, 560, 1280, 160);
      c.fill();
      rgb(c, const C3(0.7, 0.85, 1));
      c.rectangle(860, 160, 200, 160);
      c.fill();
      rgb(c, const C3(0.4, 0.26, 0.14));
      c.setLineWidth(14);
      c.rectangle(860, 160, 200, 160);
      c.stroke();
      c.moveTo(960, 160);
      c.lineTo(960, 320);
      c.stroke();
      for (var k = 0; k < 5; k++) {
        final g = LinearGradient(860, 160, 700, 700)
          ..stopRgba(0, 1, 0.95, 0.8, 0.18)
          ..stopRgba(1, 1, 0.95, 0.8, 0);
        c.setSource(g);
        c.moveTo(870.0 + k * 35, 170);
        c.lineTo(900.0 + k * 35, 170);
        c.lineTo(600.0 + k * 60, 720);
        c.lineTo(540.0 + k * 60, 720);
        c.closePath();
        c.fill();
      }
      rgb(c, const C3(0.4, 0.26, 0.13));
      c.rectangle(80, 250, 360, 16);
      c.fill();
      _jars(c);
    case 'bedroom_day':
      // Malli's room in the morning: warm walls, sky in the window, a sunbeam.
      _lin(c, 0, 720, [(0, const C3(0.78, 0.65, 0.48)), (1, const C3(0.62, 0.5, 0.35))]);
      c.paint();
      rgb(c, const C3(0.5, 0.38, 0.26));
      c.rectangle(0, 580, 1280, 140);
      c.fill();
      _lin(c, 140, 440, [(0, const C3(0.5, 0.72, 0.98)), (1, const C3(0.82, 0.92, 1))]);
      c.rectangle(460, 140, 360, 300);
      c.fill();
      glow(c, 560, 200, 140, const C3(1, 0.97, 0.8), 0.8);
      rgb(c, const C3(1, 1, 1), 0.85);
      for (final (x, y, w) in const [(700.0, 230.0, 60.0), (745.0, 222.0, 45.0), (640.0, 300.0, 50.0)]) {
        ell(c, x, y, w, w * 0.4);
        c.fill();
      }
      rgb(c, const C3(0.42, 0.28, 0.16));
      c.setLineWidth(18);
      c.rectangle(460, 140, 360, 300);
      c.stroke();
      c.setLineWidth(10);
      c.moveTo(640, 140);
      c.lineTo(640, 440);
      c.stroke();
      rgb(c, const C3(0.45, 0.31, 0.19));
      c.rectangle(440, 440, 400, 26);
      c.fill();
      for (var k = 0; k < 4; k++) {
        final g = LinearGradient(640, 300, 800, 720)
          ..stopRgba(0, 1, 0.95, 0.8, 0.2)
          ..stopRgba(1, 1, 0.95, 0.8, 0);
        c.setSource(g);
        c.moveTo(480.0 + k * 80, 440);
        c.lineTo(540.0 + k * 80, 440);
        c.lineTo(700.0 + k * 120, 720);
        c.lineTo(600.0 + k * 120, 720);
        c.closePath();
        c.fill();
      }
      rgb(c, const C3(0.7, 0.42, 0.35));
      c.rectangle(80, 560, 380, 40);
      c.fill();
    default:
      paintPlace4(c, name); // Episode 4 places (detailed style)
  }
}

const placeNames = [
  'forest', 'forest_night', 'village_night', 'lane', 'kitchen', 'bedroom', 'square', 'square_eve', 'kitchen_day', 'bedroom_day',
  ...places4,
];

/// Cache of painted places (sharp and blurred), as GPU images.
/// Seconds into the shot, for what moves in the background (set by the scene).
double airTime = 0;

/// The layers behind a painted place, kept with its picture.
final _layers = Expando<(String, List<ui.Image>, List<ui.Image>)>(); // sharp; sky and far out of focus

class Places {
  final Map<String, ui.Image> _cache = {};

  Future<ui.Image> get(String name, {bool blur = false}) async {
    final key = '$name|$blur|$richPlaces';
    final hit = _cache[key];
    if (hit != null) return hit;
    ui.Image img;
    if (!blur) {
      final rec = ui.PictureRecorder();
      final cv = ui.Canvas(rec, ui.Rect.fromLTWH(0, 0, bw.toDouble(), bh.toDouble()));
      paintPlace(Cx(cv, Aff.identity.scale(ss, ss)), name);
      final pic = rec.endRecording();
      img = await pic.toImage(bw, bh);
      pic.dispose();
    } else {
      final sharp = await get(name);
      final rec = ui.PictureRecorder();
      final cv = ui.Canvas(rec, ui.Rect.fromLTWH(0, 0, bw.toDouble(), bh.toDouble()));
      cv.drawImage(
          sharp,
          ui.Offset.zero,
          ui.Paint()
            ..imageFilter =
                ui.ImageFilter.blur(sigmaX: 20, sigmaY: 20, tileMode: ui.TileMode.mirror));
      final pic = rec.endRecording();
      img = await pic.toImage(bw, bh);
      pic.dispose();
    }
    _cache[key] = img;
    if (!blur && richPlaces && layeredPlaces.contains(name)) {
      final l = <ui.Image>[];
      for (var i = 0; i < 3; i++) {
        final rec = ui.PictureRecorder();
        paintRichLayer(Cx(ui.Canvas(rec, ui.Rect.fromLTWH(0, 0, bw.toDouble(), bh.toDouble())), Aff.identity.scale(ss, ss)), name, i);
        final pic = rec.endRecording();
        l.add(_cache['$key|$i'] = await pic.toImage(bw, bh));
        pic.dispose();
      }
      final soft = <ui.Image>[];
      for (var i = 0; i < 2; i++) {
        final rec = ui.PictureRecorder();
        final sigma = (i == 0 ? 2.4 : 2.8) * ss;
        ui.Canvas(rec).drawImage(l[i], ui.Offset.zero, ui.Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: ui.TileMode.decal));
        final pic = rec.endRecording();
        soft.add(_cache['$key|soft$i'] = await pic.toImage(bw, bh));
        pic.dispose();
      }
      _layers[img] = (name, l, soft);
    }
    return img;
  }

  void dispose() {
    for (final i in _cache.values) {
      i.dispose();
    }
    _cache.clear();
  }
}

/// cam_bg: shows the place zoomed by [z] around world point (cx,cy); edges mirror.
void drawPlace(ui.Canvas cv, ui.Image img, double z, double cx, double cy) {
  final deep = _layers[img];
  if (deep != null) {
    final (name, l, soft) = deep;
    // as through a real lens: the nearer the camera comes to the people, the
    // further the sky and the hills fall out of focus
    final blurred = ((z - 1.15) / 0.35).clamp(0.0, 1.0);
    for (var i = 0; i < 3; i++) {
      final f = layerDepth[i], zz = 1 + (z - 1) * f;
      // the clouds drift; every layer moves less the further away it is
      final x = 640 + (cx - 640) * f - (i == 0 ? airTime * 2.2 : 0), y = 540 - (540 - cy) * z / zz; // all meet at the horizon
      if (i == 2 || blurred < 1) _drawFlat(cv, l[i], zz, x, y);
      if (i < 2 && blurred > 0) _drawFlat(cv, soft[i], zz, x, y, blurred);
    }
    paintAir(cv, name, airTime, z, cx, cy);
    return paintRichFinish(cv, name);
  }
  _drawFlat(cv, img, z, cx, cy);
}

void _drawFlat(ui.Canvas cv, ui.Image img, double z, double cx, double cy, [double opacity = 1]) {
  final m = Aff.identity.translate(640, 360).scale(z, z).translate(-cx, -cy).scale(1 / ss, 1 / ss);
  final p = ui.Paint()
    ..filterQuality = ui.FilterQuality.medium
    ..color = ui.Color.fromRGBO(0, 0, 0, opacity)
    ..shader = ui.ImageShader(img, ui.TileMode.mirror, ui.TileMode.mirror, m.m4(),
        filterQuality: ui.FilterQuality.medium);
  cv.drawRect(const ui.Rect.fromLTWH(0, 0, 1280, 720), p);
}
