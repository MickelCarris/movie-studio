// Acting shots that work for ANY characters in any script (Episode 5 on):
// - give: one person hands something to another (a drawing from the library,
//   snacks, money, a letter, or a small parcel); they face each other, the
//   giver reaches out, the thing moves across, the other one takes it.
// - faint_any: someone clutches their head in shock and topples over.
// - cheer: one to three people jump for joy, arms up.
// - memory_bubble: a stolen memory floats past - a bubble with someone inside, laughing.
// - gesture: someone does an action from the library (waves, claps, shrugs... made by Gemini).
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'arms.dart';
import 'art.dart';
import 'bgs.dart' show drawPlace;
import 'cast.dart';
import 'creature.dart';
import 'cx.dart';
import 'places4.dart' show shopCounter, softShadow;
import 'gestures.dart';
import 'props.dart';
import 'scenes.dart';
import 'scenes4.dart' show memoryBubble, murukku;

const scenes5Kinds = {'give', 'faint_any', 'cheer', 'memory_bubble', 'gesture'};

/// Things that can be handed over without a drawing from the library.
const giveThings = {'ladle', 'account book', 'book', 'murukku', 'snack', 'snacks', 'money', 'notes', 'rupees', 'coin', 'coins', 'letter', 'paper', 'note', 'receipt'};

Set<(String, bool)> placesFor5(Shot s) {
  final place = (s.ex['place'] as String?) ?? 'square';
  return switch (s.kind) {
    'give' || 'faint_any' || 'cheer' || 'memory_bubble' || 'gesture' => {(place, false)},
    _ => <(String, bool)>{},
  };
}

Aff _v(double z, double cx, double cy) => Aff.identity.translate(640, 360).scale(z, z).translate(-cx, -cy);
double _e(double x) => ease(x.clamp(0.0, 1.0));
double _height(CharLook lk) => lk.body == 'bala' ? 215.0 : lk.body == 'malli' ? 205.0 : 250.0;

/// The thing being handed over, centred at (x, y), about [size] pixels.
void handedThing(Cx c, String thing, double x, double y, double size, double t) {
  final p = propBook[thing];
  if (p != null) {
    final h = math.min(size, size * 1.4 / p.aspect);
    drawProp(c, p, x, y + h * 0.45, h, t, shadow: false);
    return;
  }
  switch (thing) {
    case 'murukku' || 'snack' || 'snacks':
      murukku(c, x, y - 4, size * 0.16, t * 0.5);
    case 'ladle':
      // a long steel ladle, held upright
      c.save();
      c.translate(x, y);
      c.rotate(0.18);
      for (final (w, k) in const [(0.075, C3(0.25, 0.25, 0.28)), (0.05, C3(0.78, 0.8, 0.83)), (0.016, C3(1, 1, 1))]) {
        rgb(c, inAir(k));
        c.setLineWidth(size * w);
        c.moveTo(0, size * 0.45);
        c.lineTo(0, -size * 0.85);
        c.stroke();
      }
      ell(c, 0, -size * 1.0, size * 0.24, size * 0.2);
      fillStroke(c, inAir(const C3(0.7, 0.72, 0.76)), lw: size * 0.02);
      ell(c, size * 0.02, -size * 1.02, size * 0.17, size * 0.13);
      fillStroke(c, inAir(const C3(0.4, 0.42, 0.46)), lw: 0);
      ell(c, -size * 0.12, -size * 1.1, size * 0.05, size * 0.03);
      fillStroke(c, const C3(1, 1, 1), lw: 0);
      c.restore();
    case 'book' || 'account book':
      c.save();
      c.translate(x, y - size * 0.1);
      c.rotate(-0.12);
      c.rectangle(-size * 0.36, -size * 0.26, size * 0.72, size * 0.52);
      fillStroke(c, inAir(const C3(0.6, 0.13, 0.12)), lw: size * 0.025);
      c.rectangle(-size * 0.3, -size * 0.22, size * 0.62, size * 0.05);
      fillStroke(c, inAir(const C3(0.94, 0.9, 0.8)), lw: 0);
      rgb(c, inAir(const C3(0.9, 0.7, 0.3)));
      c.setLineWidth(size * 0.02);
      c.rectangle(-size * 0.26, -size * 0.12, size * 0.52, size * 0.3);
      c.stroke();
      c.restore();
    case 'money' || 'notes' || 'rupees':
      // a small fan of green notes
      for (var k = -1; k <= 1; k++) {
        c.save();
        c.translate(x, y);
        c.rotate(k * 0.22);
        c.rectangle(-size * 0.32, -size * 0.17, size * 0.64, size * 0.34);
        fillStroke(c, C3(0.45 + 0.05 * k, 0.68, 0.42), lw: size * 0.02);
        rgb(c, const C3(0.3, 0.5, 0.3));
        ell(c, 0, 0, size * 0.08, size * 0.08);
        c.fill();
        c.restore();
      }
    case 'coin' || 'coins':
      for (var k = 0; k < 3; k++) {
        ell(c, x - size * 0.12 + k * size * 0.12, y - k * size * 0.04, size * 0.13, size * 0.13);
        fillStroke(c, const C3(0.85, 0.7, 0.25), lw: size * 0.02);
      }
    case 'letter' || 'paper' || 'note' || 'receipt':
      c.save();
      c.translate(x, y);
      c.rotate(-0.15);
      c.rectangle(-size * 0.3, -size * 0.2, size * 0.6, size * 0.4);
      fillStroke(c, const C3(0.97, 0.95, 0.88), lw: size * 0.02);
      rgb(c, const C3(0.5, 0.45, 0.4));
      for (var l = 0; l < 3; l++) {
        c.rectangle(-size * 0.22, -size * 0.1 + l * size * 0.09, size * 0.44, size * 0.025);
        c.fill();
      }
      c.restore();
    default:
      // a small parcel tied with string
      c.rectangle(x - size * 0.25, y - size * 0.2, size * 0.5, size * 0.4);
      fillStroke(c, const C3(0.78, 0.6, 0.38), lw: size * 0.025);
      rgb(c, const C3(0.55, 0.15, 0.12));
      c.rectangle(x - size * 0.03, y - size * 0.2, size * 0.06, size * 0.4);
      c.fill();
      c.rectangle(x - size * 0.25, y - size * 0.03, size * 0.5, size * 0.06);
      c.fill();
  }
}

bool paint5(ui.Canvas cv, Planned s, double t, PlaceImages pl, CastBook? cast) {
  final ex = s.ex;
  final m = mouthAt(s, t);
  final place = (ex['place'] as String?) ?? 'square';
  final shop = place == 'shop';
  switch (s.kind) {
    case 'give':
      final who = ((ex['who'] as List?) ?? const []).cast<String>();
      final a = cast?.byName(who.isNotEmpty ? who[0] : 'Malli')?.look ?? CharLook.malli;
      final b = cast?.byName(who.length > 1 ? who[1] : 'Bala')?.look ?? CharLook.bala;
      final an = who.isNotEmpty ? who[0] : '', bn = who.length > 1 ? who[1] : '';
      final thing = (ex['thing'] as String?) ?? 'parcel';
      // closer for a hand-over (the shop stays wider: the counter is in front)
      final z = shop ? 1.18 : 1.75, cy = shop ? 440.0 : 512.0;
      drawPlace(cv, pl.get(place, false), z, 640, cy);
      final c = Cx(cv, _v(z, 640, cy));
      final xa = shop ? 545.0 : 573.0, xb = shop ? 735.0 : 707.0;
      final gy = shop ? 700.0 : 660.0, k = shop ? 1.5 : 1.0;
      final ha = _height(a) * k, hb = _height(b) * k;
      // the giver reaches out, the other hand comes to meet it, both hold the thing
      // for a moment, then the giver lets go and it is drawn in
      const hang = (3.7, 21.5), own = (7.0, 12.0);
      (double, double) move((double, double) p, (double, double) q, double t0, double len) => swingHand((0, 0), p, q, ((t - t0) / len).clamp(0.0, 1.0), 1);
      (double, double) meet(double x, double h, double dir) => ((640 - x) * dir / (h / 100) - 11.6, 59 - (gy - (gy - math.min(ha, hb) * 0.5)) / (h / 100));
      final ma = meet(xa, ha, 1), mb = meet(xb, hb, -1);
      final h1 = t < 1.35 ? move(own, ma, 0.2, 0.55) : move(ma, hang, 1.4, 0.55), h2 = t < 1.35 ? move(hang, mb, 0.55, 0.5) : move(mb, own, 1.45, 0.6);
      final reach = _e(t / 0.7) * (1 - _e((t - 1.6) / 0.6)), take = _e((t - 0.5) / 0.6), cross = t < 1.3 ? 0.0 : 1.0;
      if (!shop) {
        softShadow(c, xa, gy + 2, 50, 9, 0.35);
        softShadow(c, xb, gy + 2, 50, 9, 0.35);
      }
      person(c, a.body, xa, gy, ha,
          charLook: a, t: t, mouth: s.shot.speaker == an ? m : 0, blink: blinkAt(t, 1),
          expr: (ex['expr'] as String?) ?? 'smile', turn: 0.6, arm: {1: 0.2 + 1.1 * reach, -1: 0.15},
          hands: {1: (h1.$1, h1.$2, t < 1.32 ? 'hold' : t < 1.7 ? 'open' : 'rest')});
      final (ax, ay) = handPos[1] ?? (580.0, 560.0);
      person(c, b.body, xb, gy, hb,
          charLook: b, t: t, mouth: s.shot.speaker == bn ? m : 0, blink: blinkAt(t, 2),
          expr: cross > 0.9 ? 'smile' : 'surprised', turn: -0.6, flip: -1, arm: {1: 0.25 + 0.95 * take, -1: 0.15},
          hands: {1: (h2.$1, h2.$2, t < 0.6 ? 'rest' : t < 1.12 ? 'open' : 'hold')});
      final (bx, by) = handPos[1] ?? (700.0, 560.0);
      final x = cross == 0 ? ax : bx, y = cross == 0 ? ay : by;
      if (shop) shopCounter(c);
      handedThing(c, thing, x, y, math.min(ha, hb) * 0.32, t);
      return true;
    case 'faint_any':
      final name = (ex['who'] as String?) ?? 'Murugan';
      final lk = cast?.byName(name)?.look ?? CharLook.murugan;
      final z = shop ? 1.15 : 1.55, cy = shop ? 400.0 : 486.0;
      drawPlace(cv, pl.get(place, false), z, 600, cy);
      final c = Cx(cv, _v(z, 600, cy));
      // nearer behind the shop counter, so the fall can be seen
      final gy = shop ? 700.0 : 660.0, h = _height(lk) * (shop ? 1.6 : 1.0);
      final f = _e((t - 0.9) / 0.7);
      softShadow(c, 640 - 60 * f, gy + 2, 55 + 60 * f, 10, 0.35);
      c.save();
      c.translate(640, gy);
      c.rotate(-f * 1.35);
      c.translate(-640, -gy);
      final clutch = _e(t / 0.35);
      person(c, lk.body, 640, gy, h,
          charLook: lk, t: t, mouth: s.shot.speaker == name ? m : 0,
          blink: f > 0.6 ? 1 : blinkAt(t), expr: f > 0.6 ? 'dazed' : 'surprised',
          arm: {1: 0.3 + 2.5 * clutch - f * 0.6, -1: 0.3 + 2.5 * clutch - f * 0.6});
      c.restore();
      if (shop) shopCounter(c);
      return true;
    case 'memory_bubble':
      final name = (ex['who'] as String?) ?? 'Bala';
      final lk = cast?.byName(name)?.look ?? CharLook.bala;
      drawPlace(cv, pl.get(place, false), 1.3, 640, 420);
      final c = Cx(cv, _v(1.3, 640, 420));
      for (var i = 0; i < 6; i++) {
        memoryBubble(c, 300 + i * 140.0, 250 + 40 * math.sin(t * 1.1 + i * 1.7), 22 + 6.0 * (i % 3), '', t);
      }
      final p = (t / s.d).clamp(0.0, 1.0);
      final bx = 380 + 520 * p, by = 400 - 60 * p + 14 * math.sin(t * 2.2), r = 120.0;
      c.save();
      c.newPath();
      c.arc(bx, by, r * 0.96, 0, 2 * math.pi);
      c.clip();
      // inside the bubble: the person, head and shoulders, laughing
      if (lk.creature != null) {
        drawCreature(c, lk.creature!, bx, by + 300, 380,
            t: t, mouth: 0.45 + 0.35 * math.sin(t * 9).abs(), blink: blinkAt(t, 3), bust: true);
      } else {
        person(c, lk.body, bx, by + 300, 380,
            charLook: lk, t: t, mouth: 0.45 + 0.35 * math.sin(t * 9).abs(), blink: blinkAt(t, 3),
            expr: 'smile', look: (0, 0));
      }
      c.restore();
      memoryBubble(c, bx, by, r, '', t);
      return true;
    case 'gesture':
      final name = (ex['who'] as String?) ?? 'Malli';
      final lk = cast?.byName(name)?.look ?? CharLook.malli;
      final g = gestureBook['${ex['action']}'];
      drawPlace(cv, pl.get(place, false), 1.5, 640, 479);
      final c = Cx(cv, _v(1.5, 640, 479));
      final h = _height(lk);
      softShadow(c, 640, 662, 52, 9, 0.35);
      if (g == null) {
        person(c, lk.body, 640, 660, h, charLook: lk, t: t, mouth: s.shot.speaker == name ? m : 0, blink: blinkAt(t, 1));
      } else {
        paintGesture(c, lk, g, 640, 660, h, t, talk: s.shot.speaker == name ? m : 0);
      }
      if (shop) shopCounter(c);
      return true;
    case 'cheer':
      final who = ((ex['who'] as List?) ?? const ['Malli']).cast<String>();
      drawPlace(cv, pl.get(place, false), 1.4, 640, 461);
      final c = Cx(cv, _v(1.4, 640, 461));
      final n = who.length;
      for (var i = 0; i < n; i++) {
        final lk = cast?.byName(who[i])?.look ?? CharLook.malli;
        final x = n == 1 ? 640.0 : 470 + 340 * i / (n - 1);
        final h = _height(lk);
        // each one jumps on their own beat
        final ph = t * 4.2 + i * 1.3;
        final jump = math.max(0.0, math.sin(ph)) * h * 0.16;
        softShadow(c, x, 662, 48 * (1 - jump / h), 9, 0.35);
        person(c, lk.body, x, 660 - jump, h,
            charLook: lk, t: t + i, mouth: s.shot.speaker == who[i] ? m : 0.35 + 0.25 * math.sin(ph * 2),
            blink: blinkAt(t, i + 1), expr: 'smile', look: (x < 640 ? 0.3 : -0.3, -0.2),
            // into the knees before every jump, legs drawn up in the air
            crouch: math.pow(math.max(0.0, -math.sin(ph)), 1.4) * 0.75,
            feet: {1: 0.45 * jump / (h * 0.16), -1: 0.3 * jump / (h * 0.16)},
            arm: {1: 2.6 + 0.2 * math.sin(ph) - 0.9 * math.max(0.0, -math.sin(ph)), -1: 2.6 + 0.2 * math.sin(ph + 1) - 0.9 * math.max(0.0, -math.sin(ph))});
      }
      return true;
  }
  return false;
}
