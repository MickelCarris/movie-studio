// More Golden Seed shot types (added for Episode 2, usable in every episode):
// the oil lamp, waking up, a face at the window, the empty mat with golden
// dust, golden dust on a palm, the old trunk, the music box, two characters
// together, kneeling before the small tree, a leaf landing on someone, the
// calendar, the golden fruit and the reflection in it. Plus close-up extras:
// tears, golden light in the eyes, a name written on a shirt.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'art.dart';
import 'bgs.dart';
import 'cast.dart';
import 'cx.dart';
import 'pyrandom.dart';
import 'scenes.dart';

const moreSceneKinds = {
  'lamp_cu', 'wake', 'window_peek', 'mat_empty', 'palm_cu', 'trunk_open', 'musicbox_cu', 'two_shot',
  'kneel_tree', 'leaf_on', 'calendar_cu', 'fruit_cu', 'reflection_cu',
};

Set<(String, bool)> placesForMore(Shot s) {
  final place = s.ex['place'] as String?;
  return switch (s.kind) {
    'wake' || 'window_peek' => {(place ?? 'bedroom', false)},
    'trunk_open' => {('kitchen_day', true)},
    'two_shot' || 'leaf_on' => {(place ?? 'kitchen_day', true)},
    'kneel_tree' => {(place ?? 'village_night', false)},
    'fruit_cu' || 'reflection_cu' => {('square_eve', true)},
    _ => <(String, bool)>{},
  };
}

Aff _view(double z, double cx, double cy) => Aff.identity.translate(640, 360).scale(z, z).translate(-cx, -cy);

void _fill(ui.Canvas cv, C3 k) =>
    cv.drawRect(const ui.Rect.fromLTWH(0, 0, 1280, 720), ui.Paint()..color = col(k.r, k.g, k.b));

CharLook _look(CastBook? cast, String? name, CharLook def) {
  final ch = cast?.byName(name);
  return ch != null && ch.kind == 'person' ? ch.look : def;
}

final _sparkCache = <int, List<double>>{};
List<double> _rs(int seed, int n) =>
    _sparkCache.putIfAbsent(seed * 1000 + n, () {
      final r = PyRandom(seed * 7919 + 4242);
      return List<double>.generate(n, (_) => r.random());
    });

void _sparkles(Cx c, double t, int seed, int n, double x0, double y0, double w, double h, {double size = 4}) {
  final r = _rs(seed, n * 3);
  for (var i = 0; i < n; i++) {
    final x = x0 + r[i * 3] * w, y = y0 + r[i * 3 + 1] * h;
    final tw = 0.5 + 0.5 * math.sin(t * (3 + r[i * 3 + 2] * 4) + i);
    glow(c, x, y, size * 3, const C3(1, 0.9, 0.45), 0.5 * tw);
    rgb(c, const C3(1, 0.97, 0.8), 0.6 + 0.4 * tw);
    ell(c, x, y, size * 0.5, size * 0.5);
    c.fill();
  }
}

void _text(Cx c, String text, double x, double y, double size, ui.Color colour, {double width = 600}) {
  final b = ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: ui.TextAlign.center, maxLines: 1))
    ..pushStyle(ui.TextStyle(
        fontFamily: 'GoldenSub', fontSize: size, fontWeight: ui.FontWeight.bold, color: colour))
    ..addText(text);
  final p = b.build()..layout(ui.ParagraphConstraints(width: width));
  c.cv.save();
  c.cv.transform(c.ctm.m4());
  c.cv.drawParagraph(p, ui.Offset(x - width / 2, y - p.height / 2));
  c.cv.restore();
}

/// Extras on talking/silent close-ups: tears, golden eyes, writing on a shirt.
void cuExtras(Cx c, Planned s, double t, CharLook lk) {
  const u = 11.1, hx = 640.0;
  final r = 14 * u * (lk.body == 'bala' ? 1.06 : 1.0);
  final hy = 1185 - 77 * u + math.sin(t * 2.2) * 0.6 * u;
  final shy = 1185 - 62 * u + math.sin(t * 2.2) * 0.6 * u;
  final shirt = s.ex['shirt'] as String?;
  if (shirt != null && shirt.isNotEmpty) {
    _text(c, shirt, hx, shy + 7 * u, 40, const ui.Color(0xFF2A2A6A), width: 360);
  }
  if (s.flag('tear')) {
    final p = ((t - 0.6) / 2.2).clamp(0.0, 1.0);
    final x = hx + 0.48 * r, y = hy + r * (0.22 + 0.75 * p);
    rgb(c, const C3(0.75, 0.88, 1), 0.85 * math.min(1.0, p * 6));
    c.moveTo(x, y - r * 0.12);
    c.curveTo(x + r * 0.07, y - r * 0.02, x + r * 0.06, y + r * 0.06, x, y + r * 0.06);
    c.curveTo(x - r * 0.06, y + r * 0.06, x - r * 0.07, y - r * 0.02, x, y - r * 0.12);
    c.fill();
    rgb(c, const C3(0.75, 0.88, 1), 0.35 * math.min(1.0, p * 6));
    c.setLineWidth(r * 0.03);
    c.moveTo(hx + 0.46 * r, hy + r * 0.22);
    c.lineTo(x, y - r * 0.1);
    c.stroke();
  }
  if (s.flag('eyeglow')) {
    final a = ease((t - 0.3) / 1.6);
    for (final sx in const [-1, 1]) {
      glow(c, hx + sx * 0.42 * r, hy + 0.02 * r, r * 0.55, const C3(1, 0.85, 0.35), 0.75 * a);
    }
    for (var i = 0; i < 14; i++) {
      final ph = (t * 0.6 + i / 14) % 1;
      final sx = i.isEven ? -1 : 1;
      final x = hx + sx * 0.42 * r + math.sin(i * 2.1) * r * 0.9 * (1 - ph);
      final y = hy - r * 1.6 * (1 - ph);
      glow(c, x, y, 12, const C3(1, 0.9, 0.5), 0.8 * a * ph);
    }
  }
}

bool paintMoreScenes(ui.Canvas cv, Planned s, double t, PlaceImages pl, CastBook? cast) {
  final ex = s.ex, d = s.d, p = t / d;
  switch (s.kind) {
    case 'lamp_cu':
      // A clay oil lamp at night; golden leaves chime and glint around it.
      _fill(cv, const C3(0.03, 0.03, 0.08));
      final c = Cx(cv, _view(1 + 0.06 * p, 640, 380));
      final g = RadialGradient(640, 420, 20, 640, 420, 700)
        ..stopRgb(0, 0.18, 0.12, 0.05)
        ..stopRgb(1, 0.02, 0.02, 0.06);
      c.setSource(g);
      c.paint();
      for (var i = 0; i < 18; i++) {
        final r = _rs(30 + i, 3);
        final ph = (t * 0.15 + r[0]) % 1;
        leaf(c, 140 + r[1] * 1000, -40 + ph * 780, 26 + r[2] * 14, t * 1.5 + i, a: 0.55 * (1 - ph));
      }
      final fl = 1 + 0.12 * math.sin(t * 17) + 0.06 * math.sin(t * 31);
      glow(c, 640, 400, 330 * fl, const C3(1, 0.65, 0.25), 0.55);
      // lamp
      final lg = LinearGradient(520, 0, 760, 0)
        ..stopRgb(0, 0.42, 0.22, 0.1)
        ..stopRgb(0.45, 0.72, 0.42, 0.22)
        ..stopRgb(1, 0.38, 0.2, 0.08);
      c.setSource(lg);
      c.moveTo(500, 470);
      c.curveTo(520, 560, 760, 560, 780, 470);
      c.curveTo(740, 455, 700, 452, 640, 452);
      c.curveTo(580, 452, 540, 455, 500, 470);
      c.closePath();
      c.fill();
      rgb(c, const C3(0.3, 0.15, 0.06));
      ell(c, 640, 468, 138, 18);
      c.fill();
      rgb(c, const C3(0.55, 0.4, 0.15));
      ell(c, 640, 470, 118, 12);
      c.fill();
      // wick + flame
      c.setLineWidth(6);
      rgb(c, const C3(0.2, 0.1, 0.05));
      c.moveTo(700, 466);
      c.lineTo(712, 440);
      c.stroke();
      final sway = math.sin(t * 9) * 6 + math.sin(t * 23) * 3;
      for (final (sc, k) in const [(1.0, C3(1, 0.55, 0.1)), (0.7, C3(1, 0.85, 0.3)), (0.38, C3(1, 1, 0.85))]) {
        rgb(c, k, 0.95);
        final h = 120 * sc * fl, w = 32 * sc;
        c.moveTo(712 - w, 440);
        c.curveTo(712 - w, 440 - h * 0.5, 712 + sway - w * 0.3, 440 - h * 0.8, 712 + sway, 440 - h);
        c.curveTo(712 + sway + w * 0.3, 440 - h * 0.8, 712 + w, 440 - h * 0.5, 712 + w, 440);
        c.curveTo(712 + w * 0.5, 452, 712 - w * 0.5, 452, 712 - w, 440);
        c.fill();
      }
      return true;
    case 'wake':
      // Sitting up on the sleeping mat in the morning, rubbing the eyes.
      drawPlace(cv, pl.get((ex['place'] as String?) ?? 'bedroom', false), 1.55, 640, 470);
      final c = Cx(cv, _view(1.55, 640, 470));
      glow(c, 640, 290, 520, const C3(1, 0.85, 0.55), 0.35);
      final mg = LinearGradient(0, 600, 0, 700)
        ..stopRgb(0, 0.75, 0.62, 0.38)
        ..stopRgb(1, 0.55, 0.42, 0.25);
      c.setSource(mg);
      c.rectangle(380, 610, 520, 80);
      c.fill();
      rgb(c, const C3(0.5, 0.36, 0.2), 0.6);
      for (var i = 0; i < 9; i++) {
        c.rectangle(380, 616 + i * 8.0, 520, 2.5);
        c.fill();
      }
      final lk = _look(cast, ex['who'] as String?, CharLook.malli);
      final up = ease(t / 1.2);
      final rub = t > 1.2 && t < d - 0.4 ? (0.5 + 0.5 * math.sin(t * 9)) : 0.0;
      personSit(c, lk.body, 640, 650 + 40 * (1 - up), 330,
          t: t,
          expr: 'smile',
          blink: t < 1.2 || rub > 0 ? 1 : blinkAt(t),
          arm: {1: 2.6 + 0.25 * rub, -1: 0.2},
          charLook: lk);
      return true;
    case 'window_peek':
      // Someone's face pops up at the bedroom window (munching).
      drawPlace(cv, pl.get((ex['place'] as String?) ?? 'bedroom', false), 1.7, 640, 300);
      final c = Cx(cv, _view(1.7, 640, 300));
      glow(c, 640, 290, 220, const C3(1, 0.9, 0.7), 0.4);
      rgb(c, const C3(0.62, 0.78, 0.95));
      c.rectangle(470, 150, 340, 280);
      c.fill();
      final lk = _look(cast, ex['who'] as String?, CharLook.bala);
      final pop = ease(t / 0.5);
      c.save();
      c.rectangle(470, 150, 340, 280);
      c.clip();
      final munch = s.flag('munch') ? (0.5 + 0.5 * math.sin(t * 14)).abs() * 0.7 : 0.0;
      person(c, lk.body, 640, 760 + 260 * (1 - pop), 560,
          t: t, mouth: s.env != null ? mouthAt(s, t) : munch, blink: blinkAt(t, 2), expr: 'surprised', charLook: lk);
      c.restore();
      rgb(c, const C3(0.3, 0.2, 0.12));
      c.setLineWidth(18);
      c.rectangle(460, 140, 360, 300);
      c.stroke();
      c.setLineWidth(10);
      c.moveTo(640, 140);
      c.lineTo(640, 440);
      c.stroke();
      rgb(c, const C3(0.35, 0.24, 0.15));
      c.rectangle(440, 440, 400, 26);
      c.fill();
      return true;
    case 'mat_empty':
      // An empty sleeping mat; a trail of golden dust leads to the door.
      _fill(cv, const C3(0.36, 0.26, 0.17));
      final c = Cx(cv, _view(1 + 0.05 * p, 640, 380));
      glow(c, 300, 200, 600, const C3(1, 0.85, 0.55), 0.3);
      final mg = LinearGradient(0, 260, 0, 560)
        ..stopRgb(0, 0.78, 0.65, 0.4)
        ..stopRgb(1, 0.6, 0.47, 0.28);
      c.save();
      c.translate(560, 420);
      c.rotate(-0.08);
      c.setSource(mg);
      c.rectangle(-380, -160, 760, 320);
      c.fill();
      rgb(c, const C3(0.52, 0.38, 0.2), 0.55);
      for (var i = 0; i < 16; i++) {
        c.rectangle(-380, -152 + i * 20.0, 760, 6);
        c.fill();
      }
      rgb(c, const C3(0.92, 0.9, 0.85));
      ell(c, -270, -60, 80, 40);
      c.fill();
      c.restore();
      // the door on the right
      rgb(c, const C3(0.22, 0.14, 0.08));
      c.rectangle(1120, 60, 200, 500);
      c.fill();
      rgb(c, const C3(1, 0.95, 0.8), 0.6);
      c.rectangle(1130, 60, 30, 500);
      c.fill();
      for (var i = 0; i < 26; i++) {
        final q = i / 25;
        final x = 560 + 560 * q + math.sin(i * 1.7) * 30, y = 440 - 40 * q + math.cos(i * 2.3) * 40;
        final tw = 0.5 + 0.5 * math.sin(t * 5 + i);
        glow(c, x, y, 18, const C3(1, 0.85, 0.35), 0.5 * tw);
        rgb(c, const C3(1, 0.92, 0.55), 0.7 + 0.3 * tw);
        ell(c, x, y, 4, 4);
        c.fill();
      }
      return true;
    case 'palm_cu':
      // An open palm, golden dust sparkling on it.
      _fill(cv, const C3(0.18, 0.12, 0.08));
      final c = Cx(cv, _view(1 + 0.08 * p, 640, 380));
      glow(c, 640, 380, 520, const C3(1, 0.7, 0.3), 0.25);
      final lk = _look(cast, ex['who'] as String?, CharLook.malli);
      final open = ease(t / 0.8);
      rgb(c, lk.skin);
      ell(c, 640, 460, 300, 150 + 20 * open);
      c.fill();
      rgb(c, lk.skinD);
      c.setLineWidth(4);
      ell(c, 640, 460, 300, 150 + 20 * open);
      c.stroke();
      c.setLineWidth(3);
      rgb(c, lk.skinD, 0.7);
      c.moveTo(470, 430);
      c.curveTo(560, 470, 700, 470, 800, 420);
      c.stroke();
      c.moveTo(500, 500);
      c.curveTo(600, 520, 720, 510, 780, 480);
      c.stroke();
      if (open > 0.3) _sparkles(c, t, 7, 40, 480, 380, 320, 150, size: 7);
      return true;
    case 'trunk_open':
      // An old tin trunk; the lid creaks open, dust in the light.
      drawPlace(cv, pl.get('kitchen_day', true), 1.2, 640, 400);
      final c = Cx(cv, _view(1.0 + 0.05 * p, 640, 380));
      final o = ease((t - 0.5) / 1.6);
      final bg = LinearGradient(330, 0, 950, 0)
        ..stopRgb(0, 0.28, 0.32, 0.38)
        ..stopRgb(0.5, 0.45, 0.5, 0.55)
        ..stopRgb(1, 0.25, 0.28, 0.33);
      c.setSource(bg);
      c.rectangle(330, 420, 620, 270);
      c.fill();
      rgb(c, const C3(0.6, 0.45, 0.2));
      for (final x in const [360.0, 900.0]) {
        c.rectangle(x, 420, 22, 270);
        c.fill();
      }
      rgb(c, const C3(0.06, 0.05, 0.05));
      c.rectangle(345, 420, 590, 14 + 60 * o);
      c.fill();
      // lid
      c.save();
      c.translate(330, 420);
      c.scale(1, math.max(0.08, math.cos(o * 1.25)));
      c.setSource(bg);
      c.rectangle(0, -120, 620, 120);
      c.fill();
      rgb(c, const C3(0.6, 0.45, 0.2));
      c.rectangle(30, -120, 22, 120);
      c.fill();
      c.rectangle(570, -120, 22, 120);
      c.fill();
      c.restore();
      glow(c, 640, 410, 200 * o, const C3(1, 0.9, 0.6), 0.3 * o);
      for (var i = 0; i < 20; i++) {
        final r = _rs(60 + i, 2);
        final ph = (t * 0.2 + r[0]) % 1;
        rgb(c, const C3(1, 0.95, 0.8), 0.5 * (1 - ph) * o);
        ell(c, 380 + r[1] * 520, 410 - ph * 260, 2.5, 2.5);
        c.fill();
      }
      return true;
    case 'musicbox_cu':
      // A small tin music box: dusty and closed, the key turning, playing, or slowing to a stop.
      _fill(cv, const C3(0.2, 0.13, 0.08));
      final c = Cx(cv, _view(1.05 + 0.05 * p, 640, 380));
      final state = (ex['state'] as String?) ?? 'play';
      glow(c, 640, 380, 520, const C3(1, 0.75, 0.4), 0.28);
      final body = LinearGradient(440, 0, 840, 0)
        ..stopRgb(0, 0.55, 0.42, 0.25)
        ..stopRgb(0.5, 0.88, 0.75, 0.5)
        ..stopRgb(1, 0.5, 0.38, 0.22);
      c.setSource(body);
      c.rectangle(440, 380, 400, 220);
      c.fill();
      rgb(c, const C3(0.45, 0.2, 0.25));
      for (var i = 0; i < 5; i++) {
        ell(c, 490.0 + i * 75, 490, 22, 22);
        c.fill();
      }
      final open = state == 'closed' ? 0.0 : 1.0;
      c.save();
      c.translate(440, 380);
      c.scale(1, open > 0 ? 0.35 : 1);
      c.setSource(body);
      c.rectangle(0, -70, 400, 70);
      c.fill();
      c.restore();
      if (open > 0) {
        rgb(c, const C3(0.85, 0.8, 0.7));
        ell(c, 640, 372, 150, 10);
        c.fill();
        // tiny dancer spinning
        final spin = state == 'stop' ? math.max(0.0, 1 - t / (d * 0.8)) : 1.0;
        final ang = t * 3 * spin;
        rgb(c, const C3(0.95, 0.6, 0.7));
        ell(c, 640, 330, 22 * math.cos(ang).abs() + 4, 26);
        c.fill();
        rgb(c, const C3(0.66, 0.45, 0.32));
        ell(c, 640, 296, 11, 12);
        c.fill();
      }
      if (state == 'closed') {
        rgb(c, const C3(0.8, 0.75, 0.68), 0.45);
        for (var i = 0; i < 60; i++) {
          final r = _rs(80 + i, 2);
          ell(c, 445 + r[0] * 390, 312 + r[1] * 60, 3, 2);
          c.fill();
        }
      }
      // key on the side
      final keyAng = state == 'turn' ? t * 2.2 : (state == 'play' ? t * 0.8 : 0.0);
      c.save();
      c.translate(870, 480);
      c.rotate(keyAng);
      rgb(c, const C3(0.75, 0.6, 0.25));
      c.rectangle(-6, -6, 40, 12);
      c.fill();
      ell(c, 44, 0, 16, 26);
      c.fill();
      c.restore();
      if (state == 'play' || state == 'stop') {
        final slow = state == 'stop' ? math.max(0.0, 1 - t / (d * 0.8)) : 1.0;
        for (var i = 0; i < 5; i++) {
          final ph = (t * 0.25 + i * 0.2) % 1;
          final x = 560 + i * 45 + math.sin(t + i) * 30, y = 300 - ph * 260;
          rgb(c, const C3(1, 0.92, 0.7), 0.8 * (1 - ph) * slow);
          ell(c, x, y, 10, 8);
          c.fill();
          c.setLineWidth(3);
          c.moveTo(x + 9, y);
          c.lineTo(x + 9, y - 34);
          c.stroke();
        }
      }
      return true;
    case 'two_shot':
      // Two characters together (one holds the other's face, or they stand side by side).
      final place = (ex['place'] as String?) ?? 'kitchen_day';
      drawPlace(cv, pl.get(place, true), 1.2, 640, 380);
      final c = Cx(cv, _view(1.0, 640, 380));
      final who = ((ex['who'] as List?) ?? const ['Grandma', 'Malli']).cast<String>();
      final a = _look(cast, who.isNotEmpty ? who[0] : 'Grandma', CharLook.grandma);
      final b = _look(cast, who.length > 1 ? who[1] : 'Malli', CharLook.malli);
      final hold = s.flag('hold');
      person(c, b.body, 790, 1040, 760,
          t: t + 0.7, expr: (ex['expr2'] as String?) ?? 'worried', look: (-0.6, 0), blink: blinkAt(t, 4), charLook: b);
      person(c, a.body, 470, 1060, 820,
          t: t,
          expr: (ex['expr'] as String?) ?? 'worried',
          look: (0.6, 0),
          blink: blinkAt(t, 1),
          stick: false,
          arm: hold ? {1: 2.35 + 0.04 * math.sin(t * 9), -1: 0.2} : const {-1: 0.15, 1: 0.15},
          charLook: a);
      return true;
    case 'kneel_tree':
      // Kneeling before a small glowing tree at night, crying.
      final place = (ex['place'] as String?) ?? 'village_night';
      drawPlace(cv, pl.get(place, false), 1.25, 700, 470);
      final c = Cx(cv, _view(1.25, 700, 470));
      tree2(c, 860, 640, 190, t, sway: math.sin(t * 1.3) * 0.15);
      glow(c, 860, 520, 260, const C3(1, 0.8, 0.3), 0.3 + 0.1 * math.sin(t * 2));
      final lk = _look(cast, ex['who'] as String?, CharLook.malli);
      person(c, lk.body, 620, 660, 230,
          t: t,
          pose: 'kneel',
          expr: (ex['expr'] as String?) ?? 'worried',
          look: (0.7, -0.3),
          arm: {-1: 0.5 + 0.1 * math.sin(t * 2), 1: 1.0 + 0.1 * math.sin(t * 2.3)},
          blink: blinkAt(t),
          charLook: lk);
      if (s.flag('light')) {
        final q = ease((t - 0.5) / 2);
        for (var i = 0; i < 10; i++) {
          final ph = (t * 0.5 + i / 10) % 1;
          glow(c, 860 - (860 - 640) * ph, 520 + 40 * math.sin(ph * pi), 16, const C3(1, 0.9, 0.5), 0.8 * q);
        }
      }
      return true;
    case 'leaf_on':
      // A golden leaf drifts down and lands on someone's head; their face changes.
      final place = (ex['place'] as String?) ?? 'village_night';
      drawPlace(cv, pl.get(place, true), 1.25, 640, 400);
      final c = Cx(cv, _view(1.0, 640, 360));
      final lk = _look(cast, ex['who'] as String?, CharLook.malli);
      final land = (ex['land'] as num?)?.toDouble() ?? 2.0;
      final q = math.min(1.0, t / land);
      final after = (ex['after'] as String?) ?? 'blank';
      const h = 880.0, u = h / 100;
      final hy = 990 - 77 * u;
      person(c, lk.body, 640, 990, h,
          t: t,
          expr: t > land + 0.2 ? after : 'smile',
          look: t < land ? (0, -0.6) : (0, 0),
          blink: blinkAt(t),
          charLook: lk);
      final lx = 640 + 80 * math.sin(t * 3) * (1 - q), ly = -60 + (hy - 14 * u * 1.05 + 60) * ease(q);
      glow(c, lx, ly, 40, const C3(1, 0.9, 0.4), 0.6);
      leaf(c, lx - 26, ly, 52, math.sin(t * 4) * 0.5 * (1 - q) + 0.3);
      if (t > land) glow(c, 640, hy, 200, const C3(1, 0.85, 0.35), 0.4 * math.max(0, 1 - (t - land) / 1.2));
      return true;
    case 'calendar_cu':
      // A wall calendar; a big full moon drawn on tomorrow's date.
      _fill(cv, const C3(0.5, 0.36, 0.24));
      final c = Cx(cv, _view(1.0 + 0.15 * ease(p), 640, 380));
      rgb(c, const C3(0.96, 0.93, 0.85));
      c.rectangle(340, 80, 600, 600);
      c.fill();
      rgb(c, const C3(0.75, 0.2, 0.15));
      c.rectangle(340, 80, 600, 90);
      c.fill();
      _text(c, 'CALENDAR', 640, 125, 44, const ui.Color(0xFFFFFFFF));
      c.setLineWidth(2);
      rgb(c, const C3(0.6, 0.55, 0.5));
      for (var i = 0; i <= 7; i++) {
        c.moveTo(340.0 + i * 600 / 7, 190);
        c.lineTo(340.0 + i * 600 / 7, 670);
        c.stroke();
      }
      for (var j = 0; j <= 5; j++) {
        c.moveTo(340, 190.0 + j * 96);
        c.lineTo(940, 190.0 + j * 96);
        c.stroke();
      }
      for (var n = 1; n <= 30; n++) {
        final col_ = (n - 1) % 7, row = (n - 1) ~/ 7;
        _text(c, '$n', 340 + col_ * 600 / 7 + 22, 210.0 + row * 96, 22, const ui.Color(0xFF555555), width: 60);
      }
      // tomorrow = 18th: a drawn full moon, circled
      const mx = 340 + 3 * 600 / 7 + 43, my = 190.0 + 2 * 96 + 50;
      final a = ease((t - 0.4) / 0.8);
      glow(c, mx, my, 70, const C3(1, 0.95, 0.6), 0.6 * a);
      rgb(c, const C3(0.98, 0.92, 0.55), a);
      ell(c, mx, my, 32, 32);
      c.fill();
      c.setLineWidth(5);
      rgb(c, const C3(0.8, 0.1, 0.1), a);
      ell(c, mx, my, 52, 44);
      c.stroke();
      return true;
    case 'fruit_cu':
      // One golden fruit on the lowest branch swells and glows.
      drawPlace(cv, pl.get('square_eve', true), 1.3, 640, 300);
      final c = Cx(cv, _view(1.0 + 0.1 * p, 640, 360));
      c.setLineWidth(60);
      rgb(c, const C3(0.32, 0.2, 0.1));
      c.moveTo(-40, 200);
      c.curveTo(400, 170, 800, 230, 1320, 180);
      c.stroke();
      for (var i = 0; i < 8; i++) {
        leaf(c, 100.0 + i * 150, 190 + 20 * math.sin(i * 1.3), 70, 1.2 + math.sin(i) * 0.5, shade: 1.0);
      }
      final grow = 0.4 + 0.6 * ease(t / (d * 0.8));
      c.setLineWidth(8);
      rgb(c, const C3(0.3, 0.2, 0.1));
      c.moveTo(640, 215);
      c.lineTo(640, 300);
      c.stroke();
      final pulse = 0.5 + 0.5 * math.sin(t * 4);
      glow(c, 640, 400, 300 * grow, const C3(1, 0.8, 0.3), 0.4 + 0.3 * pulse);
      final fg = RadialGradient(600, 360, 10, 640, 400, 120 * grow)
        ..stopRgb(0, 1, 0.97, 0.7)
        ..stopRgb(0.6, 1, 0.78, 0.25)
        ..stopRgb(1, 0.75, 0.45, 0.05);
      c.setSource(fg);
      ell(c, 640, 400, 105 * grow, 120 * grow);
      c.fill();
      return true;
    case 'reflection_cu':
      // Malli's face reflected in the golden fruit: scared, then the reflection smiles (and winks).
      drawPlace(cv, pl.get('square_eve', true), 1.4, 640, 300);
      final c = Cx(cv, _view(1.0 + 0.12 * p, 640, 380));
      glow(c, 640, 380, 520, const C3(1, 0.8, 0.3), 0.5);
      final fg = RadialGradient(560, 280, 30, 640, 380, 330)
        ..stopRgb(0, 1, 0.97, 0.75)
        ..stopRgb(0.55, 1, 0.78, 0.25)
        ..stopRgb(1, 0.7, 0.42, 0.05);
      c.setSource(fg);
      ell(c, 640, 380, 300, 330);
      c.fill();
      final lk = _look(cast, ex['who'] as String?, CharLook.malli);
      c.save();
      ell(c, 640, 380, 285, 315);
      c.clip();
      final smile = t > d * 0.45;
      person(c, lk.body, 640, 1150, 1000,
          t: t, expr: smile ? 'smile' : 'worried', look: (0, 0), blink: blinkAt(t, 5), charLook: lk);
      // the reflection is golden
      c.setRgba(1, 0.75, 0.2, 0.35);
      c.paint();
      if (s.flag('wink') && t > d * 0.75) {
        // one eye closes
        const u = 10.0, r = 14 * u, hy = 1150 - 77 * u;
        rgb(c, lk.skin);
        ell(c, 640 - 0.42 * r, hy + 0.02 * r, r * 0.24, r * 0.28);
        c.fill();
        c.setLineWidth(r * 0.06);
        rgb(c, const C3(0.1, 0.06, 0.05));
        c.moveTo(640 - 0.42 * r - r * 0.2, hy + 0.04 * r);
        c.curveTo(640 - 0.42 * r - r * 0.08, hy + r * 0.13, 640 - 0.42 * r + r * 0.08, hy + r * 0.13,
            640 - 0.42 * r + r * 0.2, hy + 0.04 * r);
        c.stroke();
      }
      c.restore();
      c.setRgba(1, 1, 1, 0.25);
      ell(c, 520, 220, 70, 40);
      c.fill();
      if (t > d - 0.8) {
        c.setRgba(0, 0, 0, ease((t - (d - 0.8)) / 0.8));
        c.paint();
      }
      return true;
  }
  return false;
}
