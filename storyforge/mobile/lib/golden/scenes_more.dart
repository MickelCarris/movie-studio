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
import 'scenes7.dart';
import 'stage.dart';
import 'scenes6.dart';
import 'scenes4.dart';

const moreSceneKinds = {
  ...ep4SceneKinds,
  'lamp_cu', 'wake', 'window_peek', 'mat_empty', 'palm_cu', 'trunk_open', 'musicbox_cu', 'two_shot',
  'kneel_tree', 'leaf_on', 'calendar_cu', 'fruit_cu', 'reflection_cu', 'sandals_cu', 'hug',
};

Set<(String, bool)> placesForMore(Shot s) {
  final place = s.ex['place'] as String?;
  return switch (s.kind) {
    'wake' || 'window_peek' => {(place ?? 'bedroom', false)},
    'trunk_open' || 'sandals_cu' => {('kitchen_day', true)},
    'two_shot' || 'leaf_on' || 'hug' => {(place ?? 'kitchen_day', true)},
    'palm_cu' when s.ex['text'] != null => {(place ?? 'bedroom_day', true)},
    'kneel_tree' => {(place ?? 'village_night', false)},
    'fruit_cu' || 'reflection_cu' => {('square_eve', true)},
    _ => placesFor6(s).isNotEmpty ? placesFor6(s) : placesFor7(s).isNotEmpty ? placesFor7(s) : placesForStage(s).isNotEmpty ? placesForStage(s) : placesFor4(s),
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


/// A woven grass sleeping mat (korai) in its own frame: x across, y along.
void _mat(Cx c, double w, double h) {
  final g = LinearGradient(0, -h / 2, 0, h / 2)
    ..stopRgb(0, 0.86, 0.74, 0.47)
    ..stopRgb(1, 0.72, 0.58, 0.33);
  c.setSource(g);
  c.rectangle(-w / 2, -h / 2, w, h);
  c.fill();
  // the reeds, lighter and darker in turn
  for (var i = 0; i * 7 < w; i++) {
    rgb(c, i.isEven ? const C3(1, 0.95, 0.75) : const C3(0.5, 0.36, 0.18), i.isEven ? 0.18 : 0.22);
    c.rectangle(-w / 2 + i * 7.0, -h / 2, 3, h);
    c.fill();
  }
  // woven cross threads
  rgb(c, const C3(0.45, 0.32, 0.16), 0.35);
  for (var j = 1; j * 22 < h; j++) {
    c.rectangle(-w / 2, -h / 2 + j * 22.0, w, 1.6);
    c.fill();
  }
  // coloured bands near both ends
  for (final e in const [-1.0, 1.0]) {
    for (final (o, k, bw) in const [(0.1, C3(0.72, 0.16, 0.14), 0.035), (0.16, C3(0.15, 0.45, 0.25), 0.02), (0.2, C3(0.72, 0.16, 0.14), 0.035)]) {
      rgb(c, k, 0.85);
      c.rectangle(-w / 2, e * h * (0.5 - o) - h * bw / 2, w, h * bw);
      c.fill();
    }
  }
  // cloth tape along the long edges
  rgb(c, const C3(0.5, 0.12, 0.1));
  c.rectangle(-w / 2 - 6, -h / 2, 12, h);
  c.fill();
  c.rectangle(w / 2 - 6, -h / 2, 12, h);
  c.fill();
  // fringe at the short ends
  rgb(c, const C3(0.78, 0.65, 0.4));
  c.setLineWidth(2.2);
  for (final e in const [-1.0, 1.0]) {
    for (var i = 0; i * 9 < w - 12; i++) {
      final x = -w / 2 + 8 + i * 9.0;
      c.moveTo(x, e * h / 2);
      c.lineTo(x + math.sin(i * 1.7) * 2, e * (h / 2 + 10 + (i % 3) * 2));
      c.stroke();
    }
  }
  rgb(c, ink, 0.5);
  c.setLineWidth(1.5);
  c.rectangle(-w / 2, -h / 2, w, h);
  c.stroke();
}

/// A soft cotton pillow with a striped cover, in its own frame.
void _pillow(Cx c, double w, double h) {
  void shape() {
    c.moveTo(-w / 2 + h * 0.2, -h / 2);
    c.curveTo(-w * 0.15, -h * 0.58, w * 0.15, -h * 0.58, w / 2 - h * 0.2, -h / 2);
    c.curveTo(w / 2 + h * 0.08, -h * 0.35, w / 2 + h * 0.08, h * 0.35, w / 2 - h * 0.2, h / 2);
    c.curveTo(w * 0.15, h * 0.58, -w * 0.15, h * 0.58, -w / 2 + h * 0.2, h / 2);
    c.curveTo(-w / 2 - h * 0.08, h * 0.35, -w / 2 - h * 0.08, -h * 0.35, -w / 2 + h * 0.2, -h / 2);
    c.closePath();
  }

  final g = RadialGradient(-w * 0.15, -h * 0.2, h * 0.1, 0, 0, w * 0.6)
    ..stopRgb(0, 0.99, 0.97, 0.92)
    ..stopRgb(1, 0.82, 0.8, 0.74);
  c.setSource(g);
  shape();
  c.fill();
  c.save();
  shape();
  c.clip();
  rgb(c, const C3(0.35, 0.5, 0.75), 0.5);
  for (var i = -4; i <= 4; i++) {
    c.rectangle(i * w / 9 - w * 0.012, -h, w * 0.024, h * 2);
    c.fill();
  }
  // the dent where a head lay
  rgb(c, const C3(0.55, 0.5, 0.42), 0.25);
  ell(c, w * 0.05, h * 0.02, w * 0.24, h * 0.22);
  c.fill();
  c.restore();
  rgb(c, ink, 0.8);
  c.setLineWidth(2);
  shape();
  c.stroke();
  rgb(c, const C3(0.6, 0.56, 0.48));
  c.setLineWidth(1.4);
  c.moveTo(-w / 2 + h * 0.25, -h * 0.38);
  c.curveTo(-w * 0.1, -h * 0.45, w * 0.1, -h * 0.45, w / 2 - h * 0.25, -h * 0.38);
  c.stroke();
}

/// A banana chip: a golden disc with darker spots, partly bitten.
void _chip(Cx c, double x, double y, double r, double bitten) {
  c.save();
  c.translate(x, y);
  c.moveTo(r, 0);
  final a0 = bitten * 2.2;
  for (var i = 0; i <= 40; i++) {
    final a = a0 + (2 * math.pi - 2 * a0) * i / 40 - math.pi + a0;
    c.lineTo(math.cos(a) * r, math.sin(a) * r);
  }
  if (bitten > 0) {
    for (var i = 0; i < 3; i++) {
      final a = math.pi - a0 + i * a0 * 2 / 3;
      c.lineTo(math.cos(a) * r * 0.75, math.sin(a) * r * 0.75);
    }
  }
  c.closePath();
  fillStroke(c, const C3(0.98, 0.82, 0.32), lw: r * 0.08);
  rgb(c, const C3(0.8, 0.55, 0.15), 0.7);
  for (final (dx, dy) in const [(0.3, -0.2), (-0.1, 0.35), (0.35, 0.3)]) {
    ell(c, dx * r, dy * r, r * 0.1, r * 0.08);
    c.fill();
  }
  c.restore();
}

/// Writing in ink on skin, a little uneven like a child's.
void _scrawl(Cx c, String text, double x, double y, double size, double tilt) {
  // long notes go on two lines, smaller so they fit on the palm
  if (text.length > 9 && text.contains(' ')) {
    final words = text.split(' ');
    var best = 1, diff = 1 << 30;
    for (var k = 1; k < words.length; k++) {
      final d = (words.take(k).join(' ').length - words.skip(k).join(' ').length).abs();
      if (d < diff) {
        diff = d;
        best = k;
      }
    }
    final a = words.take(best).join(' '), b = words.skip(best).join(' ');
    final sz = math.min(size, 250 / (math.max(a.length, b.length) * 0.68));
    _scrawl(c, a, x, y - sz * 0.6, sz, tilt);
    _scrawl(c, b, x, y + sz * 0.6, sz, tilt);
    return;
  }
  c.save();
  c.translate(x, y);
  c.rotate(tilt);
  final n = text.length;
  for (var i = 0; i < n; i++) {
    final lx = (i - (n - 1) / 2) * size * 0.68;
    c.save();
    c.translate(lx, math.sin(i * 2.1) * size * 0.08);
    c.rotate(math.sin(i * 1.3) * 0.12);
    _text(c, text[i], 0, 0, size * (1 + 0.08 * math.sin(i * 3.7)), const ui.Color(0xFF1B2366), width: size * 2);
    c.restore();
  }
  c.restore();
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
  if (s.ex['veins'] is num) {
    // the tree's golden veins climbing from the collar over the neck to the cheek
    final g = (s.ex['veins'] as num).toDouble().clamp(0.0, 1.0), beat = 0.75 + 0.25 * math.sin(t * 4);
    for (var i = 0; i < 7; i++) {
      final f = i.isEven ? 1.0 : -1.0, x0 = hx + f * r * (0.3 + 0.13 * (i ~/ 2)), y0 = shy + 2 * u, up = (0.55 + 0.75 * g) * r * (1 - 0.1 * (i ~/ 2));
      for (final (w, k, a) in const [(7.0, C3(1, 0.7, 0.15), 0.3), (2.6, C3(1, 0.85, 0.4), 0.95)]) {
        rgb(c, k, a * beat);
        c.setLineWidth(w);
        c.moveTo(x0, y0);
        c.curveTo(x0 + f * r * 0.12, y0 - up * 0.3, x0 - f * r * 0.02, y0 - up * 0.6, x0 + f * r * (0.1 + 0.05 * (i % 3)), y0 - up);
        c.stroke();
        c.moveTo(x0 + f * r * 0.05, y0 - up * 0.45);
        c.curveTo(x0 + f * r * 0.1, y0 - up * 0.5, x0 + f * r * 0.14, y0 - up * 0.52, x0 + f * r * 0.17, y0 - up * 0.62);
        c.moveTo(x0 + f * r * 0.04, y0 - up * 0.66);
        c.curveTo(x0, y0 - up * 0.72, x0 - f * r * 0.05, y0 - up * 0.75, x0 - f * r * 0.07, y0 - up * 0.85);
        c.stroke();
      }
    }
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
      // the mat lies away from us, seen at a low angle
      c.save();
      c.translate(640, 648);
      c.scale(1, 0.22);
      c.rotate(math.pi / 2);
      _mat(c, 300, 560);
      c.restore();
      c.save();
      c.translate(458, 616);
      c.rotate(-0.05);
      _pillow(c, 150, 46);
      c.restore();
      final lk = _look(cast, ex['who'] as String?, CharLook.malli);
      final up = ease(t / 1.2);
      final rub = t > 1.2 && t < d - 0.4 ? (0.5 + 0.5 * math.sin(t * 9)) : 0.0;
      personSit(c, lk.body, 640, 650 + 40 * (1 - up), 330,
          t: t,
          expr: 'smile',
          blink: t < 1.2 || rub > 0 ? 1 : blinkAt(t),
          arm: {1: 2.6 + 0.25 * rub, -1: 0.2},
          charLook: lk);
      // a thin cotton sheet pushed down over the lap
      c.moveTo(520, 672);
      c.curveTo(560, 640, 610, 652, 650, 645);
      c.curveTo(700, 640, 740, 652, 790, 646);
      c.curveTo(830, 652, 860, 668, 880, 684);
      c.curveTo(760, 694, 620, 694, 520, 686);
      c.closePath();
      fillStroke(c, const C3(0.93, 0.84, 0.86), lw: 1.6);
      rgb(c, const C3(0.75, 0.35, 0.4), 0.6);
      c.setLineWidth(3);
      for (final xx in const [580.0, 660.0, 740.0, 820.0]) {
        c.moveTo(xx, 650);
        c.lineTo(xx + 6, 688);
        c.stroke();
      }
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
      final rise = 260 * (1 - pop);
      final talking = s.env != null;
      // munching: every 0.6 s the chip goes to the mouth, a bite, chewing
      final bt = (t - 0.4) % 0.6, bites = t < 0.4 ? 0 : ((t - 0.4) / 0.6).floor() + 1;
      final open = s.flag('munch') && t > 0.4 && bt > 0.4 ? 0.45 : 0.0;
      final chew = s.flag('munch') && t > 0.4 && bt <= 0.4 ? 0.12 * math.sin(bt / 0.4 * math.pi * 2).abs() : 0.0;
      person(c, lk.body, 640, 760 + rise, 560,
          t: t,
          mouth: talking ? mouthAt(s, t) : open + chew,
          blink: blinkAt(t, 2),
          expr: (ex['expr'] as String?) ?? (s.flag('munch') ? 'smile' : 'surprised'),
          charLook: lk);
      final hy0 = 329 + rise, hr = 83.0;
      if (s.flag('munch')) {
        // the hand brings a banana chip up to the mouth
        final reach = t < 0.4 ? 0.0 : (bt > 0.4 ? ease((bt - 0.4) / 0.2) : 1 - ease(bt / 0.25));
        final hxp = 700 - 25 * reach, hyp = hy0 + 150 - 85 * reach;
        taper(c, 730, 470 + rise, hxp + 10, hyp + 25, 52, 44, lk.skin, out: 4);
        _chip(c, hxp - 28, hyp - 22, 26, math.min(1.0, bites * 0.3));
        hand(c, hxp, hyp, 30, math.pi + 0.5, lk.skin, -1, 0.6);
        if (bt <= 0.12 && t > 0.4) {
          // crumbs
          for (var i = 0; i < 6; i++) {
            final q = bt / 0.12;
            rgb(c, const C3(0.98, 0.82, 0.32), 1 - q);
            ell(c, 640 + (i - 2.5) * 14 + q * (i - 2.5) * 10, hy0 + hr * 0.6 + q * 60 + i % 2 * 8, 4, 3);
            c.fill();
          }
        }
      } else if (s.flag('showhand')) {
        // he holds up his palm to the window to show the writing
        final up = ease((t - 0.2) / 0.5);
        final py = hy0 + 220 - 180 * up;
        taper(c, 760, 520 + rise, 760, py + 40, 64, 56, lk.skin, out: 4);
        hand(c, 760, py, 52, math.pi, lk.skin, -1);
        _scrawl(c, 'BANANNA', 760, py + 4, 13, -0.15);
      }
      c.restore();
      rgb(c, const C3(0.3, 0.2, 0.12));
      c.setLineWidth(18);
      c.rectangle(460, 140, 360, 300);
      c.stroke();
      rgb(c, const C3(0.35, 0.24, 0.15));
      c.rectangle(440, 440, 400, 26);
      c.fill();
      return true;
    case 'mat_empty':
      // An empty sleeping mat; a trail of golden dust leads to the door.
      _fill(cv, const C3(0.5, 0.27, 0.19));
      final c = Cx(cv, _view(1 + 0.05 * p, 640, 380));
      // a red oxide floor with faint tile joints
      rgb(c, const C3(0.3, 0.15, 0.1), 0.35);
      for (var i = -2; i < 12; i++) {
        c.rectangle(-200, i * 110.0, 1700, 2);
        c.fill();
        c.rectangle(i * 150.0 - 100, -200, 2, 1100);
        c.fill();
      }
      glow(c, 300, 200, 600, const C3(1, 0.85, 0.55), 0.3);
      c.save();
      c.translate(560, 420);
      c.rotate(-0.08);
      rgb(c, const C3(0, 0, 0), 0.25);
      c.rectangle(-372, -150, 760, 320);
      c.fill();
      c.save();
      c.rotate(math.pi / 2);
      _mat(c, 300, 740);
      c.restore();
      c.save();
      c.translate(-285, -10);
      c.rotate(math.pi / 2);
      _pillow(c, 220, 86);
      c.restore();
      // the sheet, thrown aside
      c.moveTo(150, -120);
      c.curveTo(230, -140, 300, -100, 330, -60);
      c.curveTo(350, 0, 320, 60, 340, 120);
      c.curveTo(280, 140, 200, 110, 170, 70);
      c.curveTo(200, 20, 120, -40, 150, -120);
      c.closePath();
      fillStroke(c, const C3(0.93, 0.84, 0.86), lw: 2);
      rgb(c, const C3(0.75, 0.35, 0.4), 0.55);
      c.setLineWidth(4);
      for (final yy in const [-80.0, -20.0, 40.0, 95.0]) {
        c.moveTo(200 + yy * 0.1, yy);
        c.curveTo(250, yy - 10, 290, yy + 8, 330, yy);
        c.stroke();
      }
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
      // An open palm held up to us: golden dust on it, or writing.
      final text = ex['text'] as String?;
      if (text != null) {
        drawPlace(cv, pl.get((ex['place'] as String?) ?? 'bedroom_day', true), 1.3, 640, 360);
      } else {
        _fill(cv, const C3(0.18, 0.12, 0.08));
      }
      final c = Cx(cv, _view(1 + 0.06 * p, 640, 380));
      if (text == null) glow(c, 640, 380, 520, const C3(1, 0.7, 0.3), 0.25);
      final lk = _look(cast, ex['who'] as String?, CharLook.malli);
      final up = ease(t / 0.6);
      final wob = math.sin(t * 2.4) * 0.03;
      final py = 470 + 260 * (1 - up);
      taper(c, 640, 900, 640, py + 120, 300, 260, lk.skin, out: 10);
      if (s.flag('veins') || s.flag('ribbon')) c.painted = true;
      hand(c, 640, py, 240, math.pi + wob, lk.skin, -1, s.flag('ribbon') ? 1 - ease((t - 0.3) / 0.9) : 0);
      c.painted = false;
      // palm lines
      c.save();
      c.translate(640, py);
      c.rotate(wob);
      rgb(c, lk.skinD, 0.8);
      c.setLineWidth(4);
      c.moveTo(-120, -40);
      c.curveTo(-40, -5, 60, -20, 130, -70);
      c.stroke();
      c.moveTo(-125, 20);
      c.curveTo(-40, 45, 50, 40, 100, 10);
      c.stroke();
      c.moveTo(70, 100);
      c.curveTo(20, 50, 10, 0, 30, -60);
      c.stroke();
      if (text != null) _scrawl(c, text, 0, 10, 58, -0.12);
      if (s.flag('veins')) {
        // golden leaf veins grow from the wrist to the fingertips
        final g = ease((t - 0.5) / 2.4), beat = 0.8 + 0.2 * math.sin(t * 5);
        for (var i = 0; i < 6; i++) {
          final q = (g * 1.5 - i * 0.09).clamp(0.0, 1.0);
          if (q <= 0) continue;
          final f = i - 2.5, ex_ = f * 54, ey = -150.0 - 40 * (1 - (f.abs() - 1).abs() / 2);
          for (final (w, k, a) in const [(15.0, C3(1, 0.62, 0.1), 0.25), (5.5, C3(1, 0.84, 0.36), 1.0)]) {
            rgb(c, k, a * beat);
            c.setLineWidth(w);
            final x1 = f * 12 + (ex_ - f * 12) * q, y1 = 150 + (ey - 150) * q;
            c.moveTo(f * 12, 150);
            c.curveTo(f * 8, 90, f * 40 * q, 20, x1, y1);
            c.stroke();
            for (var j = 1; j < 5; j++) {
              // short curved side veins, left and right in turn
              final u = (j + (i.isEven ? 0.3 : 0.0)) / 5.4;
              if (q < u) break;
              final v = 1 - u, sd = (i + j).isEven ? 1.0 : -1.0;
              final bx = v * v * v * f * 12 + 3 * v * v * u * f * 8 + 3 * v * u * u * f * 40 * q + u * u * u * x1, by = v * v * v * 150 + 3 * v * v * u * 90 + 3 * v * u * u * 20 + u * u * u * y1;
              c.setLineWidth(w * 0.6);
              c.moveTo(bx, by);
              c.curveTo(bx + sd * 5, by - 9, bx + sd * 13, by - 13, bx + sd * 16, by - 24);
              c.stroke();
            }
          }
        }
      }
      if (s.flag('ribbon')) {
        // a girl's yellow ribbon, a little crushed
        final a = ease((t - 0.7) / 0.6), k = C3(0.98 * (0.6 + 0.4 * a), 0.78 * (0.6 + 0.4 * a), 0.16);
        c.scale(0.5 + 0.5 * a, 0.5 + 0.5 * a);
        for (final f in const [-1.0, 1.0]) {
          c.newPath();
          c.moveTo(0, 0);
          c.curveTo(f * 30, -70, f * 120, -66, f * 104, -8);
          c.curveTo(f * 96, 34, f * 34, 26, 0, 0);
          c.closePath();
          fillStroke(c, k, lw: 4);
          c.newPath();
          c.moveTo(f * 6, 4);
          c.curveTo(f * 26, 50, f * 48, 70, f * 70 + 5 * math.sin(t * 2), 122);
          c.lineTo(f * 34, 116);
          c.curveTo(f * 22, 72, f * 8, 50, -f * 4, 6);
          c.closePath();
          fillStroke(c, k * 0.9, lw: 4);
          fold(c, f * 12, -4, f * 50, -26, f * 86, -20, 5, a: 0.35);
        }
        ell(c, 0, 0, 15, 17);
        fillStroke(c, k * 1.02, lw: 4);
      }
      c.restore();
      if (text == null && !s.flag('veins') && !s.flag('ribbon') && up > 0.3) _sparkles(c, t, 7, 40, 500, py - 120, 280, 200, size: 7);
      return true;
    case 'trunk_open':
      // Grandma's old painted tin trunk: the latch, then the lid creaks open,
      // dust in the light, and inside: a folded saree, an old photo and a
      // small wooden box.
      drawPlace(cv, pl.get('kitchen_day', true), 1.2, 640, 400);
      final c = Cx(cv, _view(1.0 + 0.05 * p, 640, 400));
      final o = ease((t - 0.6) / 1.5);
      const tinD = C3(0.12, 0.27, 0.3), brass = C3(0.85, 0.66, 0.28);
      const x0 = 380.0, x1 = 900.0, y0 = 430.0, y1 = 640.0, dx = 60.0, dy = -80.0;
      rgb(c, const C3(0, 0, 0), 0.3);
      ell(c, 660, 650, 330, 26);
      c.fill();
      // right side
      c.moveTo(x1, y0);
      c.lineTo(x1 + dx, y0 + dy);
      c.lineTo(x1 + dx, y1 + dy);
      c.lineTo(x1, y1);
      c.closePath();
      fillStroke(c, tinD, lw: 2.5);
      // front
      c.setSource(LinearGradient(x0, 0, x1, 0)
        ..stopRgb(0, 0.16, 0.36, 0.39)
        ..stopRgb(0.45, 0.3, 0.55, 0.57)
        ..stopRgb(1, 0.15, 0.33, 0.36));
      c.rectangle(x0, y0, x1 - x0, y1 - y0);
      c.fill();
      rgb(c, ink);
      c.setLineWidth(2.5);
      c.rectangle(x0, y0, x1 - x0, y1 - y0);
      c.stroke();
      // painted flowers, faded
      for (final (fx, fy) in const [(470.0, 560.0), (810.0, 560.0)]) {
        for (var k = 0; k < 5; k++) {
          final a = k * 2 * math.pi / 5;
          rgb(c, const C3(0.85, 0.45, 0.4), 0.75);
          ell(c, fx + math.cos(a) * 18, fy + math.sin(a) * 18, 13, 13);
          c.fill();
        }
        rgb(c, const C3(0.95, 0.8, 0.35), 0.85);
        ell(c, fx, fy, 9, 9);
        c.fill();
        rgb(c, const C3(0.35, 0.55, 0.3), 0.75);
        ell(c, fx - 34, fy + 18, 16, 7);
        c.fill();
        ell(c, fx + 34, fy + 18, 16, 7);
        c.fill();
      }
      // brass bands and handle
      rgb(c, brass);
      for (final bx in const [420.0, 860.0]) {
        c.rectangle(bx - 10, y0, 20, y1 - y0);
        c.fill();
      }
      rgb(c, ink, 0.6);
      c.setLineWidth(1.5);
      for (final bx in const [420.0, 860.0]) {
        c.rectangle(bx - 10, y0, 20, y1 - y0);
        c.stroke();
      }
      // rust spots
      for (var i = 0; i < 18; i++) {
        final r = _rs(500 + i, 3);
        rgb(c, const C3(0.5, 0.28, 0.15), 0.25 + r[2] * 0.3);
        ell(c, x0 + 20 + r[0] * (x1 - x0 - 40), y0 + 20 + r[1] * (y1 - y0 - 40), 4 + r[2] * 6, 3 + r[2] * 4);
        c.fill();
      }
      // the lid: hinged at the back, swinging up and back
      final a = o * math.pi / 2 * 0.95;
      final vcx = -dx * math.cos(a) + 12 * math.sin(a), vcy = -dy * math.cos(a) - 170 * math.sin(a);
      final b0x = x0 + dx, b1x = x1 + dx, by = y0 + dy;
      void lid() {
        c.moveTo(b0x, by);
        c.lineTo(b1x, by);
        c.lineTo(b1x + vcx, by + vcy);
        c.lineTo(b0x + vcx, by + vcy);
        c.closePath();
        fillStroke(c, a > 0.6 ? tinD : const C3(0.26, 0.5, 0.53), lw: 2.5);
        // brass bands on the lid
        rgb(c, brass);
        c.setLineWidth(18);
        for (final q in const [0.08, 0.92]) {
          final bx = b0x + (b1x - b0x) * q;
          c.moveTo(bx, by);
          c.lineTo(bx + vcx, by + vcy);
          c.stroke();
        }
        // the lid's front lip
        final lip = 26.0 * math.cos(a);
        if (lip > 2) {
          c.rectangle(b0x + vcx, by + vcy, b1x - b0x, lip);
          c.setSource(LinearGradient(x0, 0, x1, 0)
            ..stopRgb(0, 0.18, 0.38, 0.41)
            ..stopRgb(0.45, 0.32, 0.57, 0.59)
            ..stopRgb(1, 0.16, 0.35, 0.38));
          c.fillPreserve();
          rgb(c, ink);
          c.setLineWidth(2);
          c.stroke();
          // latch
          final lx = (b0x + b1x) / 2 + vcx;
          c.rectangle(lx - 18, by + vcy + lip - 4, 36, 40 * math.cos(a));
          fillStroke(c, brass, lw: 1.5);
        }
      }

      void inside() {
        // the dark opening and what is kept in it
        c.moveTo(x0 + 6, y0);
        c.lineTo(x0 + dx + 6, y0 + dy + 4);
        c.lineTo(x1 + dx - 6, y0 + dy + 4);
        c.lineTo(x1 - 6, y0);
        c.closePath();
        fillStroke(c, const C3(0.1, 0.07, 0.05), lw: 2);
        c.save();
        c.moveTo(x0 + 6, y0);
        c.lineTo(x0 + dx + 6, y0 + dy + 4);
        c.lineTo(x1 + dx - 6, y0 + dy + 4);
        c.lineTo(x1 - 6, y0);
        c.closePath();
        c.clip();
        // folded red saree with a gold border
        c.moveTo(x0 + 10, y0 - 6);
        c.curveTo(500, y0 - 40, 640, y0 - 40, 700, y0 - 10);
        c.lineTo(700, y0 + 4);
        c.lineTo(x0 + 10, y0 + 4);
        c.closePath();
        fillStroke(c, const C3(0.6, 0.12, 0.14), lw: 1.5);
        rgb(c, brass);
        c.setLineWidth(5);
        c.moveTo(x0 + 14, y0 - 12);
        c.curveTo(500, y0 - 44, 640, y0 - 44, 696, y0 - 16);
        c.stroke();
        // an old photo, corner up
        c.save();
        c.translate(560, y0 - 52);
        c.rotate(-0.12);
        c.rectangle(-60, -28, 120, 56);
        fillStroke(c, const C3(0.85, 0.78, 0.62), lw: 1.5);
        rgb(c, const C3(0.45, 0.36, 0.25), 0.8);
        c.rectangle(-52, -21, 104, 42);
        c.fill();
        c.restore();
        // the small wooden music box
        c.moveTo(730, y0 - 8);
        c.lineTo(740, y0 - 46);
        c.lineTo(860, y0 - 46);
        c.lineTo(850, y0 - 8);
        c.closePath();
        fillStroke(c, const C3(0.62, 0.4, 0.2), lw: 2);
        c.rectangle(730, y0 - 8, 120, 10);
        fillStroke(c, const C3(0.48, 0.28, 0.13), lw: 2);
        c.restore();
      }

      if (a < 0.7) {
        inside();
        lid();
      } else {
        lid();
        inside();
      }
      // light and dust from inside
      glow(c, 660, 380, 260 * o, const C3(1, 0.9, 0.6), 0.35 * o);
      for (var i = 0; i < 30; i++) {
        final r = _rs(60 + i, 2);
        final ph = (t * 0.2 + r[0]) % 1;
        rgb(c, const C3(1, 0.95, 0.8), 0.6 * (1 - ph) * o);
        ell(c, 420 + r[1] * 480, 400 - ph * 260, 2.5, 2.5);
        c.fill();
      }
      return true;
    case 'musicbox_cu':
      // An old wooden music box on a folded saree: dusty and shut, the key
      // being wound, open with the little dancer turning, or running down.
      _fill(cv, const C3(0.16, 0.1, 0.06));
      final c = Cx(cv, _view(1.05 + 0.05 * p, 650, 400));
      final state = (ex['state'] as String?) ?? 'play';
      glow(c, 650, 380, 560, const C3(1, 0.75, 0.4), 0.3);
      // the folded saree it sits on
      for (var k = 0; k < 3; k++) {
        final y0 = 560.0 + k * 34;
        c.moveTo(330 - k * 20, y0);
        c.curveTo(500, y0 - 14, 800, y0 - 14, 990 + k * 20, y0);
        c.lineTo(1000 + k * 20, y0 + 40);
        c.curveTo(800, y0 + 30, 500, y0 + 30, 320 - k * 20, y0 + 40);
        c.closePath();
        fillStroke(c, k.isEven ? const C3(0.16, 0.22, 0.45) : const C3(0.2, 0.27, 0.52), lw: 1.5);
        rgb(c, const C3(0.85, 0.65, 0.25), 0.8);
        c.setLineWidth(4);
        c.moveTo(335 - k * 20, y0 + 6);
        c.curveTo(500, y0 - 7, 800, y0 - 7, 985 + k * 20, y0 + 6);
        c.stroke();
      }
      const wood = C3(0.5, 0.29, 0.14), woodD = C3(0.33, 0.18, 0.08), brass = C3(0.85, 0.66, 0.28);
      // box corners: front face 470..810 x 410..570, depth goes (+50, -70)
      const fx0 = 470.0, fx1 = 810.0, fy0 = 410.0, fy1 = 570.0, dx = 50.0, dy = -70.0;
      // right side
      c.moveTo(fx1, fy0);
      c.lineTo(fx1 + dx, fy0 + dy);
      c.lineTo(fx1 + dx, fy1 + dy);
      c.lineTo(fx1, fy1);
      c.closePath();
      fillStroke(c, woodD, lw: 2.5);
      // front
      c.setSource(LinearGradient(0, fy0, 0, fy1)
        ..stopRgb(0, 0.6, 0.36, 0.18)
        ..stopRgb(1, 0.42, 0.24, 0.11));
      c.rectangle(fx0, fy0, fx1 - fx0, fy1 - fy0);
      c.fill();
      rgb(c, ink);
      c.setLineWidth(2.5);
      c.rectangle(fx0, fy0, fx1 - fx0, fy1 - fy0);
      c.stroke();
      // carved panel and a brass keyhole plate
      rgb(c, woodD, 0.8);
      c.setLineWidth(3);
      c.rectangle(fx0 + 22, fy0 + 40, fx1 - fx0 - 44, fy1 - fy0 - 58);
      c.stroke();
      for (final (vx, vy) in const [(560.0, 500.0), (720.0, 500.0)]) {
        for (var k = 0; k < 6; k++) {
          final a = k * math.pi / 3;
          ell(c, vx + math.cos(a) * 16, vy + math.sin(a) * 16, 9, 9);
          c.stroke();
        }
      }
      c.moveTo(616, fy0 + 30);
      c.lineTo(664, fy0 + 30);
      c.lineTo(664, fy0 + 70);
      c.lineTo(640, fy0 + 82);
      c.lineTo(616, fy0 + 70);
      c.closePath();
      fillStroke(c, brass, lw: 2);
      rgb(c, ink);
      ell(c, 640, fy0 + 50, 5, 6);
      c.fill();
      c.rectangle(637.5, fy0 + 52, 5, 12);
      c.fill();
      // brass corners
      for (final (bx, by, sx, sy) in const [(fx0, fy0, 1.0, 1.0), (fx1, fy0, -1.0, 1.0), (fx0, fy1, 1.0, -1.0), (fx1, fy1, -1.0, -1.0)]) {
        c.moveTo(bx, by);
        c.lineTo(bx + sx * 26, by);
        c.lineTo(bx, by + sy * 26);
        c.closePath();
        fillStroke(c, brass, lw: 1.5);
      }
      final open = state != 'closed';
      // the winding key on the side: two brass wings turning on a shaft
      final keyAng = state == 'turn' ? t * 4.5 : (state == 'play' ? t * 0.6 : (state == 'stop' ? 0.6 * t * math.max(0.0, 1 - t / d) : 0.0));
      final kx = fx1 + dx * 0.55, ky = (fy0 + fy1) / 2 + dy * 0.55;
      c.setLineWidth(8);
      rgb(c, brass);
      c.moveTo(kx, ky);
      c.lineTo(kx + 40, ky - 4);
      c.stroke();
      final wing = math.cos(keyAng).abs();
      for (final sgn in const [-1.0, 1.0]) {
        final wy = ky - 4 + sgn * 26 * (math.cos(keyAng) >= 0 ? 1 : -1) * 0;
        ell(c, kx + 52, wy + sgn * 24 * wing + (1 - wing) * 0, 13, 24 * wing + 3);
        fillStroke(c, brass, lw: 2);
      }
      ell(c, kx + 44, ky - 4, 9, 9);
      fillStroke(c, brass, lw: 2);
      if (!open) {
        // the shut lid on top, carved, under a layer of dust
        c.moveTo(fx0, fy0);
        c.lineTo(fx0 + dx, fy0 + dy);
        c.lineTo(fx1 + dx, fy0 + dy);
        c.lineTo(fx1, fy0);
        c.closePath();
        fillStroke(c, const C3(0.62, 0.4, 0.2), lw: 2.5);
        rgb(c, woodD, 0.9);
        c.setLineWidth(3);
        c.moveTo(fx0, fy0 + 18);
        c.lineTo(fx1, fy0 + 18);
        c.stroke();
        // the tree's eye, carved into the lid
        c.save();
        c.translate(640 + dx / 2, fy0 + dy / 2);
        c.scale(1, 0.42);
        c.moveTo(-90, 0);
        c.curveTo(-40, -55, 40, -55, 90, 0);
        c.curveTo(40, 55, -40, 55, -90, 0);
        c.closePath();
        rgb(c, const C3(0.38, 0.22, 0.1));
        c.fill();
        rgb(c, const C3(0.72, 0.5, 0.26));
        ell(c, 0, 0, 30, 30);
        c.fill();
        rgb(c, const C3(0.3, 0.17, 0.07));
        ell(c, 0, 0, 13, 13);
        c.fill();
        c.restore();
        rgb(c, const C3(0.82, 0.78, 0.7), 0.55);
        for (var i = 0; i < 160; i++) {
          final r = _rs(80 + i, 2);
          final u = r[0], v = r[1];
          ell(c, fx0 + u * (fx1 - fx0) + v * dx, fy0 + v * dy, 2.5, 1.6);
          c.fill();
        }
        rgb(c, const C3(0.82, 0.78, 0.7), 0.25);
        c.moveTo(fx0, fy0);
        c.lineTo(fx0 + dx, fy0 + dy);
        c.lineTo(fx1 + dx, fy0 + dy);
        c.lineTo(fx1, fy0);
        c.closePath();
        c.fill();
      } else {
        // open: the lid stands up behind with a round mirror inside
        const lh = 230.0;
        c.moveTo(fx0 + dx, fy0 + dy);
        c.lineTo(fx0 + dx + 18, fy0 + dy - lh);
        c.lineTo(fx1 + dx + 18, fy0 + dy - lh);
        c.lineTo(fx1 + dx, fy0 + dy);
        c.closePath();
        fillStroke(c, const C3(0.45, 0.13, 0.16), lw: 2.5);
        final mx = (fx0 + fx1) / 2 + dx + 9, my = fy0 + dy - lh / 2;
        c.setSource(RadialGradient(mx - 30, my - 30, 10, mx, my, 90)
          ..stopRgb(0, 0.95, 0.96, 0.98)
          ..stopRgb(1, 0.55, 0.6, 0.68));
        ell(c, mx, my, 80, 80);
        c.fill();
        rgb(c, brass);
        c.setLineWidth(7);
        ell(c, mx, my, 80, 80);
        c.stroke();
        // the inside: red velvet
        c.moveTo(fx0 + 10, fy0 - 2);
        c.lineTo(fx0 + dx + 6, fy0 + dy + 4);
        c.lineTo(fx1 + dx - 6, fy0 + dy + 4);
        c.lineTo(fx1 - 10, fy0 - 2);
        c.closePath();
        fillStroke(c, const C3(0.55, 0.12, 0.15), lw: 2);
        // rim of the box
        rgb(c, wood);
        c.setLineWidth(8);
        c.moveTo(fx0, fy0);
        c.lineTo(fx0 + dx, fy0 + dy);
        c.lineTo(fx1 + dx, fy0 + dy);
        c.lineTo(fx1, fy0);
        c.closePath();
        c.stroke();
        // the dancer on her little brass stand, turning
        final spin = state == 'stop' ? math.max(0.0, 1 - t / (d * 0.8)) : (state == 'turn' ? 0.0 : 1.0);
        final ang = state == 'stop' ? 3 * d * 0.4 * (1 - math.pow(spin, 2)) : t * 3 * spin;
        final bx = 640 + dx / 2, by = fy0 + dy / 2 + 6;
        ell(c, bx, by, 34, 9);
        fillStroke(c, brass, lw: 1.5);
        c.save();
        c.translate(bx, by - 8);
        c.scale(1.5, 1.5);
        final sx = math.cos(ang);
        c.scale(sx.abs() < 0.25 ? (sx < 0 ? -0.25 : 0.25) : sx, 1);
        // legs
        rgb(c, const C3(0.96, 0.86, 0.8));
        c.setLineWidth(4);
        c.moveTo(-4, 0);
        c.lineTo(-3, -38);
        c.stroke();
        c.moveTo(4, 0);
        c.lineTo(8, -20);
        c.lineTo(3, -38);
        c.stroke();
        // tutu
        ell(c, 0, -42, 30, 8);
        fillStroke(c, const C3(0.97, 0.68, 0.78), lw: 1.5);
        // body, arms in a circle above the head, head with a bun
        c.moveTo(-7, -44);
        c.lineTo(-6, -72);
        c.lineTo(6, -72);
        c.lineTo(7, -44);
        c.closePath();
        fillStroke(c, const C3(0.92, 0.5, 0.62), lw: 1.5);
        rgb(c, const C3(0.96, 0.86, 0.8));
        c.setLineWidth(3.5);
        c.moveTo(-6, -70);
        c.curveTo(-22, -84, -14, -104, 0, -106);
        c.stroke();
        c.moveTo(6, -70);
        c.curveTo(22, -84, 14, -104, 0, -106);
        c.stroke();
        ell(c, 0, -82, 8, 9);
        fillStroke(c, const C3(0.96, 0.86, 0.8), lw: 1.2);
        rgb(c, const C3(0.3, 0.18, 0.1));
        ell(c, 0, -91, 5, 4);
        c.fill();
        c.restore();
      }
      if (state == 'turn') {
        // the hand winding the key
        final lk = _look(cast, ex['who'] as String?, CharLook.malli);
        final hy = ky + 6 + math.sin(t * 4.5) * 8;
        taper(c, kx + 95, hy + 30, 1200, 760, 54, 70, lk.skin, out: 4);
        hand(c, kx + 70, hy, 40, -1.0, lk.skin, -1, 0.75);
      }
      if (state == 'play' || state == 'stop') {
        final slow = state == 'stop' ? math.max(0.0, 1 - t / (d * 0.8)) : 1.0;
        for (var i = 0; i < 5; i++) {
          final ph = (t * 0.25 + i * 0.2) % 1;
          final x = 560 + i * 45 + math.sin(t + i) * 30, y = 260 - ph * 220;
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
    case 'sandals_cu':
      // Grandma's feet in leather sandals under her saree, golden tree dust
      // glittering on the straps.
      drawPlace(cv, pl.get('kitchen_day', true), 1.4, 640, 600);
      final c = Cx(cv, _view(1.0 + 0.05 * p, 640, 400));
      final lk = _look(cast, ex['who'] as String?, CharLook.grandma);
      rgb(c, const C3(0, 0, 0), 0.25);
      ell(c, 640, 690, 460, 50);
      c.fill();
      for (final (fx, rot, mirror) in const [(470.0, 0.12, -1.0), (810.0, -0.1, 1.0)]) {
        c.save();
        c.translate(fx, 470);
        c.rotate(rot);
        c.scale(mirror * 1.65, 1.65);
        // sole
        c.moveTo(-70, -40);
        c.curveTo(-80, 40, -70, 110, -10, 130);
        c.curveTo(60, 135, 85, 60, 75, -20);
        c.curveTo(70, -70, -60, -80, -70, -40);
        c.closePath();
        fillStroke(c, const C3(0.42, 0.24, 0.12), lw: 3);
        // foot
        c.moveTo(-50, -60);
        c.curveTo(-62, 20, -55, 80, -20, 92);
        c.curveTo(30, 96, 58, 60, 56, 0);
        c.curveTo(54, -40, 40, -70, 20, -80);
        c.closePath();
        fillStroke(c, lk.skin, lw: 3);
        // toes
        for (var k = 0; k < 5; k++) {
          final tx = -38 + k * 20.0, ty = 92 - (k - 1.5).abs() * 6 - (k == 0 ? 4 : 0);
          ell(c, tx, ty, k == 0 ? 12 : 9, k == 0 ? 13 : 10);
          fillStroke(c, lk.skin, lw: 2.2);
          rgb(c, const C3(0.95, 0.9, 0.85), 0.6);
          ell(c, tx, ty + 3, 4, 3);
          c.fill();
        }
        // silver toe ring on the second toe
        rgb(c, const C3(0.85, 0.86, 0.9));
        c.setLineWidth(3.5);
        c.moveTo(-26, 82);
        c.curveTo(-22, 88, -14, 88, -10, 82);
        c.stroke();
        // the strap over the foot and the thong between the toes
        c.moveTo(-58, 10);
        c.curveTo(-30, -14, 30, -14, 60, 8);
        c.lineTo(58, 32);
        c.curveTo(30, 12, -30, 12, -58, 34);
        c.closePath();
        fillStroke(c, const C3(0.55, 0.3, 0.13), lw: 2.5);
        c.setLineWidth(8);
        rgb(c, const C3(0.55, 0.3, 0.13));
        c.moveTo(-28, 78);
        c.lineTo(-10, 14);
        c.stroke();
        c.restore();
      }
      // the saree falling in pleats to just above the ankles
      final hemY = 372.0;
      c.moveTo(-100, -40);
      c.lineTo(1380, -40);
      c.lineTo(1380, hemY - 20);
      for (var k = 0; k <= 16; k++) {
        final x = 1380 - k * 92.5;
        c.curveTo(x + 20, hemY + (k.isEven ? 10 : -6), x - 20, hemY + (k.isEven ? -6 : 10), x - 46.2, hemY + (k.isEven ? 4 : 0));
      }
      c.lineTo(-100, -40);
      c.closePath();
      c.setSource(shadeGrad(-100, 0, 1380, 0, lk.side?.$2 ?? lk.bottom, 0.8));
      c.fillPreserve();
      rgb(c, ink);
      c.setLineWidth(2.5);
      c.stroke();
      rgb(c, const C3(0, 0, 0), 0.18);
      for (var k = 0; k < 12; k++) {
        final x = -60.0 + k * 130;
        c.moveTo(x, -40);
        c.curveTo(x + 10, 100, x - 8, 200, x + 6, hemY - 8);
        c.lineTo(x + 26, hemY - 8);
        c.curveTo(x + 10, 200, x + 28, 100, x + 18, -40);
        c.closePath();
        c.fill();
      }
      rgb(c, lk.accent2);
      c.setLineWidth(16);
      c.moveTo(-100, hemY - 14);
      c.lineTo(1380, hemY - 14);
      c.stroke();
      rgb(c, const C3(0.6, 0.12, 0.12));
      for (var k = 0; k < 36; k++) {
        ell(c, -80 + k * 41.0, hemY - 14, 5, 4);
        c.fill();
      }
      // golden dust on the straps and the soles, glinting
      final q = ease(t / 0.8);
      for (var i = 0; i < 70; i++) {
        final r = _rs(300 + i, 3);
        final onLeft = i.isEven;
        final x = (onLeft ? 470.0 : 810.0) + (r[0] - 0.5) * 230, y = 420 + r[1] * 200;
        rgb(c, const C3(1, 0.85, 0.35), (0.55 + 0.45 * math.sin(t * 6 + r[2] * 9).abs()) * q);
        ell(c, x, y, 2.2 + r[2] * 2, 2 + r[2] * 1.6);
        c.fill();
      }
      _sparkles(c, t, 11, 18, 330, 380, 620, 280, size: 11);
      return true;
    case 'hug':
      // A real embrace: the grown-up leans down with her cheek on the child's
      // head, one arm round the child's back and a hand stroking her hair;
      // the child holds on round her waist. Eyes closed, a slow sway.
      final place = (ex['place'] as String?) ?? 'kitchen_day';
      drawPlace(cv, pl.get(place, true), 1.2, 640, 380);
      final c = Cx(cv, _view(1.22 + 0.08 * ease(t / d), 630, 345));
      final who = ((ex['who'] as List?) ?? const ['Grandma', 'Malli']).cast<String>();
      final a = _look(cast, who.isNotEmpty ? who[0] : 'Grandma', CharLook.grandma);
      final b = _look(cast, who.length > 1 ? who[1] : 'Malli', CharLook.malli);
      glow(c, 640, 300, 460, const C3(1, 0.8, 0.5), 0.22);
      final sway = 0.025 * math.sin(t * 1.4);
      // grown-up: feet below the frame, leaning towards the child
      const ah = 900.0, au = ah / 100, ax = 545.0, ay = 920.0;
      final aLean = 0.1 + sway;
      // child: in front, leaning in
      const bh = 640.0, bu = bh / 100, bx = 720.0, by = 900.0;
      final bLean = -0.1 + sway;
      (double, double) rot(double px, double py, double ox, double oy, double ang) {
        final dx = px - ox, dy = py - oy;
        return (ox + dx * math.cos(ang) - dy * math.sin(ang), oy + dx * math.sin(ang) + dy * math.cos(ang));
      }

      final aSR = rot(ax + 10.5 * au, ay - 59 * au, ax, ay, aLean); // her right shoulder (towards the child)
      final aSL = rot(ax - 10.5 * au, ay - 59 * au, ax, ay, aLean);
      final bHead = rot(bx, by - 77 * bu, bx, by, bLean);
      final bSL = rot(bx - 10 * bu, by - 59 * bu, bx, by, bLean); // child's shoulder towards her
      final bSR = rot(bx + 10 * bu, by - 59 * bu, bx, by, bLean);
      final aSleeve = inAir(a.sleeve), bSleeve = inAir(b.sleeve);
      // her right arm goes behind the child's back
      final elbow = (aSR.$1 + 40, aSR.$2 + 150);
      taper(c, aSR.$1, aSR.$2, elbow.$1, elbow.$2, 6 * au, 5 * au, inAir(a.skin), out: 3);
      taper(c, elbow.$1, elbow.$2, bSR.$1 + 20, bSR.$2 + 30, 5 * au, 4 * au, inAir(a.skin), out: 3);
      c.save();
      c.translate(ax, ay);
      c.rotate(aLean);
      c.translate(-ax, -ay);
      person(c, a.body, ax, ay, ah,
          t: t, blink: 1, expr: (ex['expr'] as String?) ?? 'smile', stick: false,
          arm: const {-1: double.nan, 1: double.nan}, charLook: a);
      final ahx = ax, ahy = ay - 77 * au, ar = 14 * au;
      if (s.flag('tear')) {
        final q = ((t - 0.4) / 2.0).clamp(0.0, 1.0);
        final tx = ahx - 0.48 * ar, ty = ahy + ar * (0.2 + 0.6 * q);
        rgb(c, const C3(0.75, 0.88, 1), 0.85 * math.min(1.0, q * 6));
        c.moveTo(tx, ty - ar * 0.12);
        c.curveTo(tx + ar * 0.07, ty - ar * 0.02, tx + ar * 0.06, ty + ar * 0.06, tx, ty + ar * 0.06);
        c.curveTo(tx - ar * 0.06, ty + ar * 0.06, tx - ar * 0.07, ty - ar * 0.02, tx, ty - ar * 0.12);
        c.fill();
      }
      c.restore();
      // the child, in front
      c.save();
      c.translate(bx, by);
      c.rotate(bLean);
      c.translate(-bx, -by);
      person(c, b.body, bx, by, bh,
          t: t + 0.7, blink: 1, expr: (ex['expr2'] as String?) ?? 'smile', stick: false,
          arm: const {-1: double.nan, 1: 0.25}, charLook: b);
      c.restore();
      // her hand on the child's far shoulder
      hand(c, bSR.$1 + 18, bSR.$2 + 26, 3.2 * au, -2.2, inAir(a.skin), 1, 0.6);
      // the child's arm round her waist, the hand holding her clothes
      final grip = rot(ax - 1 * au, ay - 33 * au, ax, ay, aLean);
      final bEl = (bSL.$1 - 30, bSL.$2 + 70);
      taper(c, bSL.$1, bSL.$2, bEl.$1, bEl.$2, 5 * bu, 4.2 * bu, inAir(b.skin), out: 2.5);
      taper(c, bSL.$1, bSL.$2, bSL.$1 + (bEl.$1 - bSL.$1) * 0.4, bSL.$2 + (bEl.$2 - bSL.$2) * 0.4, 7 * bu, 6 * bu, bSleeve, out: 2.5);
      taper(c, bEl.$1, bEl.$2, grip.$1, grip.$2, 4.2 * bu, 3.6 * bu, inAir(b.skin), out: 2.5);
      hand(c, grip.$1, grip.$2, 3 * bu, 1.9, inAir(b.skin), -1, 0.8);
      // her other arm comes across, the hand stroking the child's hair
      final stroke = math.sin(t * 1.8) * 10;
      final hand2 = (bHead.$1 - 40 + stroke, bHead.$2 - 60);
      final el2 = rot(ax + 1 * au, ay - 40 * au, ax, ay, aLean);
      taper(c, aSL.$1, aSL.$2, el2.$1, el2.$2, 6.2 * au, 5 * au, inAir(a.skin), out: 3);
      taper(c, aSL.$1, aSL.$2, aSL.$1 + (el2.$1 - aSL.$1) * 0.45, aSL.$2 + (el2.$2 - aSL.$2) * 0.45, 8 * au, 6.5 * au, aSleeve, out: 3);
      taper(c, el2.$1, el2.$2, hand2.$1, hand2.$2, 5 * au, 4 * au, inAir(a.skin), out: 3);
      hand(c, hand2.$1, hand2.$2, 3.2 * au, -2.4, inAir(a.skin), 1, 0.45);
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
      final child = b.body == 'malli' || b.body == 'bala';
      person(c, b.body, hold ? 760 : 790, child ? 1070 : 1040, child ? 640 : 760,
          t: t + 0.7, expr: (ex['expr2'] as String?) ?? 'worried', look: (-0.6, 0), blink: blinkAt(t, 4), charLook: b);
      person(c, a.body, 470, 1060, 820,
          t: t,
          expr: (ex['expr'] as String?) ?? 'worried',
          look: (0.6, 0),
          blink: blinkAt(t, 1),
          stick: false,
          arm: hold ? {1: (child ? 0.98 : 1.6) + 0.03 * math.sin(t * 2.5), -1: 0.2} : const {-1: 0.15, 1: 0.15},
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
  return paint6(cv, s, t, pl, cast) || paint7(cv, s, t, pl, cast) || paintStage(cv, s, t, pl, cast) || paint4(cv, s, t, pl, cast);
}
