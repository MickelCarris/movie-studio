// Episode 4 shot types ("The Tree World"): visible acting with props, in the
// detailed style. Every action the script describes is shown on screen.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'art.dart';
import 'bgs.dart' show drawPlace;
import 'cast.dart';
import 'cx.dart';
import 'film_maker.dart' show subtitleFont;
import 'places4.dart';
import 'pyrandom.dart';
import 'scenes.dart';
import 'scenes5.dart';

const ep4SceneKinds = {
  'pocket', 'valli_tree', 'door_close',
  'chart_cu', 'room_two', 'shop_two', 'knock', 'door_open', 'tumble_in', 'snack_hug', 'echo_game',
  'bubble_pop', 'faint', 'receipt_cu', 'flash', 'run_out', 'celebrate', 'snack_offer', 'no_shadow', 'trapped',
};

Set<(String, bool)> placesFor4(Shot s) {
  final place = s.ex['place'] as String?;
  return switch (s.kind) {
    'chart_cu' || 'room_two' => {('murugan_room', false)},
    'shop_two' => {('shop', false)},
    'knock' || 'door_open' => {(place ?? 'tree_door', false)},
    'tumble_in' || 'valli_tree' || 'door_close' => {('tree_door', false)},
    'pocket' => {('square', true)},
    'snack_hug' || 'echo_game' || 'bubble_pop' || 'faint' || 'flash' => {(place ?? 'tree_world', false)},
    'receipt_cu' || 'trapped' => {('tree_world', true)},
    'run_out' => {('tree_door', false)},
    'celebrate' => {('square_eve', false)},
    'snack_offer' || 'no_shadow' => {('malli_night', false)},
    _ => placesFor5(s),
  };
}

Aff _v(double z, double cx, double cy) => Aff.identity.translate(640, 360).scale(z, z).translate(-cx, -cy);

CharLook _lk(CastBook? cast, String name, CharLook def) => cast?.byName(name)?.look ?? def;

double _e(double x) => ease(x.clamp(0.0, 1.0));

/// A bent arm drawn by the scene (salute, hands on hips): shoulder → elbow → hand.
void bentArm(Cx c, CharLook lk, int side, (double, double) elbow, (double, double) handAt, double u) {
  // wings, paws and spirits have no bending arm: they keep their own pose
  if (lk.creature != null && lk.creature!.plan != 'biped') return;
  final (sx, sy) = shoulderPos[side] ?? (0.0, 0.0);
  taper(c, sx, sy, elbow.$1, elbow.$2, 6.0 * u, 5 * u, inAir(lk.skin));
  taper(c, elbow.$1, elbow.$2, handAt.$1, handAt.$2, 5 * u, 4 * u, inAir(lk.skin));
  taper(c, sx, sy, sx + (elbow.$1 - sx) * 0.6, sy + (elbow.$2 - sy) * 0.6, 8 * u, 6.5 * u, inAir(lk.sleeve));
  hand(c, handAt.$1, handAt.$2, 3 * u, math.atan2(handAt.$2 - elbow.$2, handAt.$1 - elbow.$1) - math.pi / 2, inAir(lk.skin), -side.toDouble());
}

/// Banana chip held between fingers.
void bananaChip(Cx c, double x, double y, double r) {
  final g = RadialGradient(x - r * 0.3, y - r * 0.3, r * 0.1, x, y, r)
    ..stopRgb(0, 1, 0.92, 0.55)
    ..stopRgb(0.7, 0.93, 0.72, 0.25)
    ..stopRgb(1, 0.7, 0.45, 0.12);
  c.setSource(g);
  ell(c, x, y, r, r * 0.92);
  c.fill();
  c.setRgba(0.6, 0.38, 0.1, 0.5);
  for (var k = 0; k < 5; k++) {
    ell(c, x + math.cos(k * 1.3) * r * 0.45, y + math.sin(k * 1.3) * r * 0.45, r * 0.07, r * 0.07);
    c.fill();
  }
}

/// A murukku: a golden spiral of fried dough with ridges.
void murukku(Cx c, double x, double y, double r, [double rot = 0]) {
  c.save();
  c.translate(x, y);
  c.rotate(rot);
  c.setLineCap(ui.StrokeCap.round);
  (double, double, double) at(double f) {
    final a = f * 3.2 * 2 * pi, rr = r * (0.13 + 0.87 * f);
    return (math.cos(a) * rr, math.sin(a) * rr, a);
  }

  void coil(double w, C3 k, double a, double dx, double dy) {
    c.newPath();
    for (var i = 0; i <= 90; i++) {
      final (px, py, _) = at(i / 90);
      i == 0 ? c.moveTo(px + dx, py + dy) : c.lineTo(px + dx, py + dy);
    }
    c.setLineWidth(r * w);
    rgb(c, k, a);
    c.stroke();
  }

  coil(0.3, const C3(0.36, 0.17, 0.05), 1, r * 0.03, r * 0.04);
  coil(0.25, const C3(0.72, 0.42, 0.13), 1, 0, 0);
  coil(0.15, const C3(0.93, 0.66, 0.27), 1, -r * 0.02, -r * 0.03);
  // the ridges the press leaves across the dough, and a few sesame seeds
  c.setLineWidth(r * 0.022);
  for (var i = 2; i < 96; i++) {
    final (px, py, a) = at(i / 96);
    final ox = math.cos(a) * r * 0.1, oy = math.sin(a) * r * 0.1, tx = -math.sin(a) * r * 0.035, ty = math.cos(a) * r * 0.035;
    c.setRgba(0.5, 0.25, 0.06, 0.55);
    c.moveTo(px - ox, py - oy);
    c.curveTo(px + tx, py + ty, px + tx, py + ty, px + ox, py + oy);
    c.stroke();
    if (i % 11 == 4) {
      c.setRgba(1, 0.92, 0.72, 0.95);
      ell(c, px, py, r * 0.035, r * 0.022);
      c.fill();
    }
  }
  coil(0.035, const C3(1, 0.9, 0.62), 0.6, -r * 0.045, -r * 0.06);
  c.restore();
}

/// A floating memory bubble with a word inside; [pop] 0..1 bursts it.
void memoryBubble(Cx c, double x, double y, double r, String label, double t, {double pop = 0}) {
  if (pop >= 1) return;
  if (pop > 0) {
    // burst: ring expands and fades, sparkles fly out
    c.setLineWidth(4);
    c.setRgba(1, 0.95, 0.7, 0.8 * (1 - pop));
    c.arc(x, y, r * (1 + pop * 1.4), 0, 2 * pi);
    c.stroke();
    for (var k = 0; k < 12; k++) {
      final a = k * pi / 6;
      glow(c, x + math.cos(a) * r * (1 + pop * 2), y + math.sin(a) * r * (1 + pop * 2), 10, const C3(1, 0.9, 0.5), 1 - pop);
    }
    return;
  }
  final g = RadialGradient(x - r * 0.35, y - r * 0.35, r * 0.05, x, y, r)
    ..stopRgba(0, 1, 1, 0.95, 0.55)
    ..stopRgba(0.7, 1, 0.85, 0.45, 0.18)
    ..stopRgba(1, 1, 0.8, 0.3, 0.5);
  c.setSource(g);
  c.arc(x, y, r, 0, 2 * pi);
  c.fill();
  c.setLineWidth(2);
  c.setRgba(1, 0.95, 0.75, 0.8);
  c.arc(x, y, r, 0, 2 * pi);
  c.stroke();
  c.setRgba(1, 1, 1, 0.8);
  ell(c, x - r * 0.4, y - r * 0.45, r * 0.18, r * 0.1);
  c.fill();
  if (label.isNotEmpty) {
    final pb = ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: ui.TextAlign.center, fontSize: label.length == 1 ? r * 1.0 : r * 0.32, fontWeight: ui.FontWeight.w700, fontFamily: subtitleFont))
      ..pushStyle(ui.TextStyle(color: const ui.Color(0xCC5A3A0A), fontFamily: subtitleFont, fontFamilyFallback: const ['GoldenSubTa']))
      ..addText(label);
    final para = pb.build()..layout(ui.ParagraphConstraints(width: r * 1.8));
    final m = c.ctm;
    c.cv.save();
    c.cv.transform(m.m4());
    c.cv.drawParagraph(para, ui.Offset(x - r * 0.9, y - para.height / 2));
    c.cv.restore();
  }
}

/// Glowing gold eyes over a face drawn at (hx, hy) with head radius r.
void goldEyes(Cx c, double hx, double hy, double r, double k) {
  for (final s in const [-1.0, 1.0]) {
    glow(c, hx + s * r * 0.42, hy + r * 0.02, r * 0.4, const C3(1, 0.8, 0.2), 0.8 * k);
    c.setRgba(1, 0.85, 0.3, 0.85 * k);
    ell(c, hx + s * r * 0.42, hy + r * 0.02, r * 0.13, r * 0.15);
    c.fill();
  }
}

bool paint4(ui.Canvas cv, Planned s, double t, PlaceImages pl, CastBook? cast) {
  final ex = s.ex, d = s.d, p = t / d;
  final m = mouthAt(s, t);
  switch (s.kind) {
    case 'chart_cu':
      // Valli's memory chart on the wall, camera creeping in.
      final z = 2.1 + 0.25 * _e(p);
      drawPlace(cv, pl.get('murugan_room', false), z, 495, 290);
      return true;
    case 'room_two':
      // Murugan and Valli in their room. ex: act = salute | raise | drop | stand
      final act = (ex['act'] as String?) ?? 'stand';
      final zr = 1.85 + 0.04 * p;
      drawPlace(cv, pl.get('murugan_room', false), zr, 655, 500);
      final c = Cx(cv, _v(zr, 655, 500));
      final mur = _lk(cast, 'Murugan', CharLook.murugan), val = _lk(cast, 'Valli', CharLook.grandma);
      const h = 250.0, u = h / 100;
      softShadow(c, 520, 662, 70, 12, 0.35);
      softShadow(c, 790, 662, 70, 12, 0.35);
      final talkM = s.shot.speaker == 'Murugan' ? m : 0.0, talkV = s.shot.speaker == 'Valli' ? m : 0.0;
      // Valli: ladle in her right hand (screen left of her = she faces Murugan, flipped)
      final raise = act == 'raise' ? _e(t / 0.6) : (act == 'drop' ? 1 - _e((t - 0.6) / 0.25) : 0.25);
      person(c, val.body, 790, 660, h,
          charLook: val, t: t, mouth: talkV, blink: blinkAt(t, 3),
          expr: act == 'drop' && t > 0.8 ? 'surprised' : (ex['vexpr'] as String?) ?? 'angry',
          look: (0, 0), turn: -0.6, flip: -1, arm: {1: 0.4 + 2.2 * raise, -1: 0.12});
      final (hx, hy) = handPos[1] ?? (760.0, 560.0);
      if (act == 'drop' && t > 0.85) {
        final fall = _e((t - 0.85) / 0.35);
        ladle(c, hx - 10, hy + (660 - hy) * fall, 0.38, 1.4 + fall * 1.2);
      } else {
        ladle(c, hx, hy, 0.38, -1.6 + raise * 0.4);
      }
      if (act == 'drop' && t > 0.8) {
        // blush
        glow(c, 790 + 14 * u * -1 * 0.55, 660 - 77 * u + 4 * u, 6 * u, const C3(1, 0.35, 0.35), 0.5);
        glow(c, 790 + 14 * u * 0.55, 660 - 77 * u + 4 * u, 6 * u, const C3(1, 0.35, 0.35), 0.5);
      }
      // Murugan: salute bends his right arm to his brow
      final sal = act == 'salute' ? _e(t / 0.5) : 0.0;
      person(c, mur.body, 520, 660, h,
          charLook: mur, t: t, mouth: talkM, blink: blinkAt(t, 1),
          expr: act == 'salute' ? 'blank' : (ex['mexpr'] as String?) ?? 'smile',
          look: (0, 0), turn: 0.6, arm: {1: sal > 0 ? double.nan : 0.15, -1: 0.12});
      if (sal > 0) {
        final (sx, sy) = shoulderPos[1] ?? (550.0, 515.0);
        final headY = 660 - 77 * u;
        final elbow = (sx + 22 * u * sal, sy + 10 * u - 6 * u * sal);
        final handAt = (sx + (6 * u) * sal + 4 * u * (1 - sal), sy + 18 * u + (headY - 4 * u - sy - 18 * u) * sal);
        bentArm(c, mur, 1, elbow, handAt, u);
      }
      return true;
    case 'shop_two':
      // Young Grandma scolds old Kandasamy across his counter; his red book shakes.
      drawPlace(cv, pl.get('shop', false), 1.55, 610, 530);
      final c = Cx(cv, _v(1.55, 610, 530));
      final yg = _lk(cast, 'Young Grandma', CharLook.malli), kd = _lk(cast, 'Kandasamy', CharLook.murugan);
      final talkY = s.shot.speaker == 'Young Grandma' ? m : 0.0, talkK = s.shot.speaker == 'Kandasamy' ? m : 0.0;
      // Kandasamy behind the counter (feet hidden by it)
      person(c, kd.body, 850, 745, 330,
          charLook: kd, t: t, mouth: talkK, blink: blinkAt(t, 2), flip: -1,
          expr: (ex['kexpr'] as String?) ?? 'worried', look: (0, 0), turn: -0.6, arm: {1: 0.9, -1: 0.9});
      // the red book shakes in his hands
      final shake = math.sin(t * 38) * 3 * ((ex['shake'] ?? 1) as num).toDouble();
      final (bx1, by1) = handPos[1] ?? (790.0, 560.0);
      final (bx2, by2) = handPos[-1] ?? (850.0, 560.0);
      final bx = (bx1 + bx2) / 2 + shake, by = (by1 + by2) / 2 - 10;
      c.setSource(LinearGradient(bx - 40, by - 30, bx + 40, by + 30)
        ..stopRgb(0, 0.78, 0.14, 0.12)
        ..stopRgb(1, 0.42, 0.05, 0.05));
      c.rectangle(bx - 40, by - 32, 80, 60);
      c.fill();
      c.setRgba(0.95, 0.85, 0.5, 0.9);
      c.rectangle(bx - 40, by - 32, 8, 60);
      c.fill();
      // counter in front of him (redraw the counter top edge over his legs)
      c.setSource(LinearGradient(0, 600, 0, 720)..stopRgb(0, 0.45, 0.26, 0.11)..stopRgb(1, 0.24, 0.12, 0.05));
      c.rectangle(600, 610, 700, 110);
      c.fill();
      c.setRgba(1, 0.9, 0.7, 0.35);
      c.rectangle(600, 610, 700, 3);
      c.fill();
      // Young Grandma marches in from the shop door ONCE (first shot only, side view),
      // then stands facing Kandasamy with her hands on her hips.
      final enter = s.flag('enter');
      final walkIn = enter ? _e(t / 1.4) : 1.0;
      final x = 160 + 270 * walkIn;
      softShadow(c, x, 702, 60, 10, 0.35);
      if (walkIn < 1) {
        personSide(c, yg.body, x, 700, 215, t: t, phase: t * 1.1, blink: blinkAt(t, 4), dirn: 1, charLook: yg);
      } else {
        person(c, yg.body, x, 700, 215,
            charLook: yg, t: t, mouth: talkY, blink: blinkAt(t, 4),
            expr: (ex['yexpr'] as String?) ?? 'angry', look: (0, 0), turn: 0.6,
            arm: {1: double.nan, -1: double.nan});
        const yu = 2.15;
        for (final side in const [-1, 1]) {
          final (sx, sy) = shoulderPos[side] ?? (x, 560.0);
          bentArm(c, yg, side, (sx + side * 9 * yu, sy + 10 * yu), (sx + side * 2 * yu, sy + 19 * yu), yu);
        }
      }
      return true;
    case 'knock':
      // Bala knocks on the golden bark; leaves fall on him with each guess.
      drawPlace(cv, pl.get((ex['place'] as String?) ?? 'tree_door', false), 1.75, 640, 520);
      final c = Cx(cv, _v(1.75, 640, 520));
      // anyone can knock (Episode 4: Bala)
      final knocker = (ex['who'] as String?) ?? 'Bala';
      final bala = _lk(cast, knocker, CharLook.bala);
      final knockPhase = (t * 2.2) % 1;
      final knocking = s.flag('knock') && t < 1.6;
      final leaves = ((ex['leaves'] as num?) ?? 0).toInt();
      softShadow(c, 640, 700, 70, 12, 0.35);
      person(c, bala.body, 640, 698, 260,
          charLook: bala, t: t, mouth: s.shot.speaker == knocker ? m : 0, blink: blinkAt(t, 2), back: false,
          expr: leaves > 0 ? 'worried' : 'smile', look: (0, -0.4),
          arm: {1: knocking ? 2.2 + 0.35 * math.sin(knockPhase * 2 * pi) : 0.2, -1: 0.15});
      if (knocking && knockPhase < 0.15) {
        final (hx, hy) = handPos[1] ?? (700.0, 500.0);
        glow(c, hx + 6, hy - 6, 26, const C3(1, 0.9, 0.6), 0.5);
      }
      // leaves piling on his head, one more per guess
      const hu = 2.6;
      final headY = 698 - 77 * hu - 14 * hu;
      for (var i = 0; i < leaves; i++) {
        final land = 0.6 + i * (d - 0.8) / math.max(1, leaves);
        final q = _e((t - land + 0.6) / 0.6);
        if (q <= 0) continue;
        final lx = 640 - 30 + i * 18.0, ly = -40 + (headY + i * -4 + 40) * q;
        leaf(c, lx, ly, 40, 0.4 + i * 0.5 + (1 - q) * math.sin(t * 5));
      }
      return true;
    case 'door_open':
      // A door-shaped glow opens in the bark.
      drawPlace(cv, pl.get((ex['place'] as String?) ?? 'tree_door', false), 1.0 + 0.08 * p, 640, 380);
      final c = Cx(cv, _v(1.0 + 0.08 * p, 640, 380));
      // closing: the light narrows to a slit, and only bark is left
      final shut = s.flag('close') ? _e((t - 0.3) / (d * 0.62)) : 0.0;
      final k = s.flag('close') ? 1 - _e((shut - 0.8) / 0.2) : _e(t / (d * 0.7));
      if (shut > 0) {
        c.translate(640, 0);
        c.scale(math.max(0.012, 1 - shut), 1);
        c.translate(-640, 0);
      }
      c.newPath();
      c.moveTo(560, 640);
      c.lineTo(560, 400);
      c.curveTo(560, 300, 720, 300, 720, 400);
      c.lineTo(720, 640);
      c.closePath();
      c.setSource(RadialGradient(640, 470, 10, 640, 470, 220)
        ..stopRgba(0, 1, 1, 0.9, k)
        ..stopRgba(0.6, 1, 0.85, 0.4, k)
        ..stopRgba(1, 1, 0.75, 0.25, k * 0.8));
      c.fill();
      glow(c, 640, 480, 420 * k + 40, const C3(1, 0.85, 0.45), 0.55 * k);
      return true;
    case 'tumble_in':
      // The door stays open; one by one they are pulled INTO it, getting smaller.
      drawPlace(cv, pl.get('tree_door', false), 1.08, 640, 400);
      final c = Cx(cv, _v(1.08, 640, 400));
      void doorShape() {
        c.newPath();
        c.moveTo(560, 640);
        c.lineTo(560, 400);
        c.curveTo(560, 300, 720, 300, 720, 400);
        c.lineTo(720, 640);
        c.closePath();
      }
      glow(c, 640, 480, 460, const C3(1, 0.85, 0.45), 0.55);
      doorShape();
      c.setSource(RadialGradient(640, 470, 10, 640, 470, 220)
        ..stopRgba(0, 1, 1, 0.9, 1)
        ..stopRgba(0.6, 1, 0.85, 0.4, 1)
        ..stopRgba(1, 1, 0.75, 0.25, 0.85));
      c.fill();
      final who = ((ex['who'] as List?) ?? const ['Bala', 'Murugan', 'Young Grandma']).cast<String>();
      final gap = (d - 1.2) / who.length;
      for (var i = 0; i < who.length; i++) {
        final q = _e((t - i * gap) / 1.3);
        if (q >= 1) continue;
        final ch = cast?.byName(who[i]);
        final x0 = i.isEven ? 180.0 : 1100.0, dirn = i.isEven ? 1.0 : -1.0;
        final x = x0 + (640 - x0) * q, sc = 1 - 0.7 * q * q;
        final y = 690 - 60 * q;
        // once inside the door outline the figure is clipped to it (they go IN)
        c.save();
        if (q > 0.75) {
          doorShape();
          c.clip();
        }
        if (ch?.kind == 'crow') {
          crow(c, x, y - 120 * sc, 150 * sc, t, flap: math.sin(t * 22) * 0.8, look: dirn);
        } else {
          final lk = ch?.look ?? CharLook.malli;
          personSide(c, lk.body, x, y, 250 * sc, t: t, phase: t * 2.0, run: true, blink: blinkAt(t, i), dirn: dirn, charLook: lk);
        }
        c.restore();
      }
      return true;
    case 'door_close':
      // The door shrinks shut. Deep inside, the real Malli runs towards it,
      // reaching out and calling; nobody outside sees her. ex: shut (already closing to bark)
      drawPlace(cv, pl.get('tree_door', false), 1.5, 640, 470);
      final c = Cx(cv, _v(1.5, 640, 470));
      final shut = s.flag('shut');
      final k = shut ? 1 - _e(t / (d * 0.7)) : 1 - 0.45 * _e(t / d);
      if (k > 0.01) {
        final w = 80 * k, top = 640 - 300 * k;
        void doorShape() {
          c.newPath();
          c.moveTo(640 - w, 640);
          c.lineTo(640 - w, top + w);
          c.curveTo(640 - w, top, 640 + w, top, 640 + w, top + w);
          c.lineTo(640 + w, 640);
          c.closePath();
        }
        glow(c, 640, 520, 300 * k + 30, const C3(1, 0.85, 0.45), 0.5 * k);
        doorShape();
        c.setSource(RadialGradient(640, 500, 5, 640, 500, 200)
          ..stopRgba(0, 1, 1, 0.9, 1)
          ..stopRgba(1, 1, 0.75, 0.25, 0.9));
        c.fill();
        if (!shut) {
          // the real Malli, small and far inside, running towards the closing door
          c.save();
          doorShape();
          c.clip();
          final ml = _lk(cast, 'Malli', CharLook.malli);
          final run = 0.3 + 0.25 * _e(t / d);
          person(c, ml.body, 640, 600 + 40 * run, 150 * run,
              charLook: ml, t: t, mouth: m, blink: 0, expr: 'worried', look: (0, 0),
              arm: {1: 1.6 + 0.3 * math.sin(t * 8), -1: 0.4}, walk: t * 1.6);
          c.restore();
        }
      }
      return true;
    case 'valli_tree':
      // Valli waits outside at the tree with her ladle. ex: act = drop | raise | stand
      drawPlace(cv, pl.get('tree_door', false), 1.6, 640, 500);
      final c = Cx(cv, _v(1.6, 640, 500));
      final val = _lk(cast, 'Valli', CharLook.grandma);
      final act = (ex['act'] as String?) ?? 'stand';
      final raise = act == 'raise' ? _e(t / 0.6) : (act == 'drop' ? 1 - _e((t - 0.4) / 0.25) : 0.25);
      softShadow(c, 760, 702, 60, 10, 0.35);
      person(c, val.body, 760, 700, 260,
          charLook: val, t: t, mouth: s.shot.speaker == 'Valli' ? m : 0, blink: blinkAt(t, 3),
          expr: act == 'drop' ? 'surprised' : (act == 'raise' ? 'angry' : 'smile'),
          look: (0, 0), turn: -0.7, flip: -1, arm: {1: 0.4 + 2.2 * raise, -1: 0.12});
      final (hx, hy) = handPos[1] ?? (730.0, 560.0);
      if (act == 'drop' && t > 0.6) {
        final fall = _e((t - 0.6) / 0.35);
        ladle(c, hx - 10, hy + (700 - hy) * fall, 0.4, 1.4 + fall * 1.2);
        const u = 2.6;
        for (final side in const [-1.0, 1.0]) {
          glow(c, 760 + side * 0.55 * 14 * u, 700 - 77 * u + 5 * u, 7 * u, const C3(1, 0.35, 0.35), 0.55 * _e((t - 0.6) / 0.4));
        }
      } else {
        ladle(c, hx, hy, 0.4, -1.6 + raise * 0.4);
      }
      // his voice comes out of the bark: golden ripples where the sound leaks
      if (act == 'drop' && t < 1.0) {
        for (var k = 0; k < 3; k++) {
          final q = ((t * 1.5 + k / 3) % 1);
          c.setLineWidth(3);
          c.setRgba(1, 0.9, 0.55, 0.6 * (1 - q));
          c.arc(560, 430, 30 + 120 * q, -0.9, 0.9);
          c.stroke();
        }
      }
      return true;
    case 'pocket':
      // Bala pats his shirt pocket, finds one murukku, looks at it and (save) puts it back.
      drawPlace(cv, pl.get('square', true), 1.25, 640, 400);
      final c = Cx(cv, _v(1.0, 640, 360));
      final bala = _lk(cast, 'Bala', CharLook.bala);
      const h = 900.0, u = h / 100;
      final save = s.flag('save');
      final pat = save ? 0.0 : (t < 1.4 ? (math.sin(t * 12) + 1) / 2 : 0.0);
      final lift = save ? 1 - _e((t - 1.4) / 0.6) : _e((t - 1.4) / 0.6);
      person(c, bala.body, 640, 1020, h,
          charLook: bala, t: t, mouth: s.shot.speaker == 'Bala' ? m : 0, blink: blinkAt(t, 2),
          expr: lift > 0.5 ? 'surprised' : 'worried', look: (0.2, 0.5 - lift * 0.6),
          arm: {-1: double.nan, 1: 0.1});
      final (sx, sy) = shoulderPos[-1] ?? (560.0, 520.0);
      final pocket = (640 - 7 * u, 1020 - 62 * u + 9 * u);
      final handAt = (pocket.$1 + 2 * u * lift, pocket.$2 - pat * 1.5 * u - lift * 14 * u);
      bentArm(c, bala, -1, (sx - 6 * u, sy + 14 * u - lift * 4 * u), handAt, u);
      if (lift > 0.05) murukku(c, handAt.$1 + 3 * u, handAt.$2 - 3 * u, 3.4 * u, t * 0.3);
      return true;
    case 'snack_hug':
      // Bala hugs a mountain of forgotten snacks; Kaakai tugs his collar.
      drawPlace(cv, pl.get('tree_world', false), 1.6, 760, 500);
      final c = Cx(cv, _v(1.6, 760, 500));
      final r = PyRandom(91);
      // snack mountain
      c.setSource(LinearGradient(0, 420, 0, 660)..stopRgb(0, 0.85, 0.6, 0.25)..stopRgb(1, 0.5, 0.3, 0.1));
      c.newPath();
      c.moveTo(700, 660);
      c.curveTo(760, 440, 980, 420, 1080, 660);
      c.closePath();
      c.fill();
      for (var i = 0; i < 60; i++) {
        final u0 = r.uniform(0, 1), x = 720 + u0 * 350;
        final top = 660 - 220 * math.sin(u0 * pi);
        final y = r.uniform(top + 10, 650);
        if (i % 3 == 0) {
          bananaChip(c, x, y, 13);
        } else {
          // laddu / murukku coils
          c.setSource(RadialGradient(x - 4, y - 4, 1, x, y, 14)..stopRgb(0, 1, 0.8, 0.35)..stopRgb(1, 0.75, 0.45, 0.1));
          c.arc(x, y, i.isEven ? 14 : 11, 0, 2 * pi);
          c.fill();
        }
      }
      final bala = _lk(cast, 'Bala', CharLook.bala);
      final pulled = s.flag('pull') ? _e((t - 0.8) / 1.5) : 0.0;
      final bx = 745 - 260 * pulled;
      softShadow(c, bx, 662, 60, 10, 0.35);
      person(c, bala.body, bx, 660, 230,
          charLook: bala, t: t, mouth: s.shot.speaker == 'Bala' ? m : 0, blink: blinkAt(t, 2),
          expr: pulled > 0 ? 'worried' : 'smile', look: (0.6, 0), arm: {1: 1.6 - pulled, -1: 1.2 - pulled * 0.8});
      if (s.flag('pull')) {
        crow(c, bx - 90, 430 - 20 * math.sin(t * 8), 140, t, flap: math.sin(t * 22) * 0.8, look: -1);
      }
      return true;
    case 'echo_game':
      // Malli and her copy clap together; the copy is one beat late and never blinks.
      drawPlace(cv, pl.get('tree_world', false), 1.75, 680, 500);
      final c = Cx(cv, _v(1.75, 680, 500));
      memoryBubble(c, 930, 420, 80, (ex['label'] as String?) ?? 'Malli', t);
      final ml = _lk(cast, 'Malli', CharLook.malli);
      final clap = (math.sin(t * 6) + 1) / 2, clapLate = (math.sin(t * 6 - 1.4) + 1) / 2;
      softShadow(c, 520, 662, 55, 10, 0.35);
      person(c, ml.body, 520, 660, 220,
          charLook: ml, t: t, mouth: s.shot.speaker == 'Malli' && !s.flag('copy') ? m : 0, blink: blinkAt(t, 1),
          expr: 'smile', look: (0, 0), turn: 0.6, arm: {1: 1.2 + 0.4 * clap, -1: 0.9 + 0.3 * clap});
      // the copy: no shadow, no blink
      person(c, ml.body, 760, 660, 220,
          charLook: ml, t: t + 0.4, mouth: s.flag('copy') ? m : 0, blink: 0,
          expr: 'smile', look: (0, 0), turn: -0.6, flip: -1, arm: {1: 1.2 + 0.4 * clapLate, -1: 0.9 + 0.3 * clapLate});
      if (s.flag('turn')) {
        // the copy gently turns Malli away from the big bubble
        glow(c, 640, 520, 60, const C3(1, 0.85, 0.4), 0.2);
      }
      return true;
    case 'bubble_pop':
      // Glowing name bubbles drift; one is popped. ex: label, popAt, who
      drawPlace(cv, pl.get((ex['place'] as String?) ?? 'tree_world', false), 1.6, 640, 480);
      final c = Cx(cv, _v(1.6, 640, 480));
      final popAt = ((ex['popAt'] as num?) ?? 1.4).toDouble();
      final label = (ex['label'] as String?) ?? '';
      for (var i = 0; i < 5; i++) {
        memoryBubble(c, 380 + i * 130.0, 320 + 30 * math.sin(t * 1.3 + i), 30, '', t);
      }
      final who = (ex['who'] as String?) ?? 'Malli';
      final lk = _lk(cast, who, CharLook.malli);
      final reach = _e((t - popAt + 0.6) / 0.5);
      softShadow(c, 560, 662, 60, 10, 0.35);
      person(c, lk.body, 560, 660, lk.body == 'malli' ? 220 : 250,
          charLook: lk, t: t, blink: blinkAt(t, 2), expr: t > popAt ? 'surprised' : 'smile',
          look: (0.6, -0.4), arm: {1: 0.3 + 2.0 * reach, -1: 0.15});
      memoryBubble(c, 690, 430 + 8 * math.sin(t * 2), 55, label, t, pop: ((t - popAt) / 0.6).clamp(0.0, 1.0));
      return true;
    case 'faint':
      // Murugan topples backwards into the slipper mountain.
      drawPlace(cv, pl.get('tree_world', false), 1.25, 420, 450);
      final c = Cx(cv, _v(1.25, 420, 450));
      final mur = _lk(cast, 'Murugan', CharLook.murugan);
      final f = _e((t - 0.9) / 0.7);
      c.save();
      c.translate(420, 660);
      c.rotate(-f * 1.35);
      c.translate(-420, -660);
      // first he clutches his head in shock (hands up to his head), then topples over
      final clutch = _e(t / 0.35);
      person(c, mur.body, 420, 660, 250,
          charLook: mur, t: t, mouth: s.shot.speaker == 'Murugan' ? m : 0,
          blink: f > 0.6 ? 1 : blinkAt(t), expr: f > 0.6 ? 'dazed' : 'surprised',
          arm: {1: 0.3 + 2.5 * clutch - f * 0.6, -1: 0.3 + 2.5 * clutch - f * 0.6});
      c.restore();
      if (f >= 1) {
        // slippers bounce up where he lands
        for (var k = 0; k < 4; k++) {
          final q = ((t - 1.6 - k * 0.08) / 0.6).clamp(0.0, 1.0);
          if (q <= 0 || q >= 1) continue;
          final sx = 260 + k * 40.0, sy = 600 - 160 * math.sin(q * pi);
          c.setRgba(0.75, 0.2, 0.15);
          ell(c, sx, sy, 20, 8);
          c.fill();
        }
      }
      return true;
    case 'receipt_cu':
      // An old folded paper; golden letters glow as it opens.
      drawPlace(cv, pl.get('tree_world', true), 1.2, 640, 360);
      final c = Cx(cv, _v(1.0 + 0.05 * p, 640, 360));
      final open = _e(t / 1.2);
      softShadow(c, 650, 640, 300, 24, 0.4);
      c.setSource(LinearGradient(400, 160, 880, 600)..stopRgb(0, 0.92, 0.85, 0.66)..stopRgb(1, 0.72, 0.6, 0.4));
      c.rectangle(640 - 240 * open, 170, 480 * open, 420);
      c.fill();
      if (open > 0.9) {
        final g = _e((t - 1.2) / 1.2);
        for (var row = 0; row < 6; row++) {
          for (var k = 0; k < 9; k++) {
            final x = 440 + k * 44.0, y = 230 + row * 56.0;
            glow(c, x, y, 16, const C3(1, 0.85, 0.3), 0.5 * g);
            c.setLineWidth(3);
            c.setRgba(0.85, 0.55, 0.1, g);
            c.moveTo(x - 10, y + 6);
            c.curveTo(x - 4, y - 12, x + 4, y + 12, x + 12, y - 6);
            c.stroke();
          }
        }
      }
      return true;
    case 'flash':
      // Malli touches the giant bubble: blinding gold flash.
      drawPlace(cv, pl.get('tree_world', false), 1.2, 640, 400);
      final c = Cx(cv, _v(1.2, 640, 400));
      final ml = _lk(cast, 'Malli', CharLook.malli);
      memoryBubble(c, 760, 420, 130, (ex['label'] as String?) ?? 'Malli', t);
      person(c, ml.body, 520, 660, 220, charLook: ml, t: t, expr: 'surprised', look: (0.6, -0.3), arm: {1: 1.9, -1: 0.15});
      final f = _e((t - 0.9) / 0.4) * (1 - _e((t - d + 0.4) / 0.4));
      c.setRgba(1, 0.95, 0.75, f);
      c.paint();
      return true;
    case 'run_out':
      // Out of the open door: Bala walks out holding "Malli's" hand, then Murugan,
      // Young Grandma and Kaakai follow. Each one grows from inside the door
      // (clipped to the doorway) and walks out to the right.
      drawPlace(cv, pl.get('tree_door', false), 1.08, 640, 400);
      final c = Cx(cv, _v(1.08, 640, 400));
      void doorShape() {
        c.newPath();
        c.moveTo(560, 640);
        c.lineTo(560, 400);
        c.curveTo(560, 300, 720, 300, 720, 400);
        c.lineTo(720, 640);
        c.closePath();
      }
      glow(c, 640, 480, 420, const C3(1, 0.85, 0.45), 0.5);
      doorShape();
      c.setSource(RadialGradient(640, 470, 10, 640, 470, 220)
        ..stopRgba(0, 1, 1, 0.9, 1)
        ..stopRgba(1, 1, 0.75, 0.25, 0.85));
      c.fill();
      final ml = _lk(cast, 'Malli', CharLook.malli), bala = _lk(cast, 'Bala', CharLook.bala);
      final mur = _lk(cast, 'Murugan', CharLook.murugan), yg = _lk(cast, 'Young Grandma', CharLook.malli);
      void walker(double start, double h, double dx, void Function(double x, double y, double sc, double ph) draw) {
        final q = ((t - start) / 3.0).clamp(0.0, 1.0);
        if (q <= 0) return;
        final sc = 0.35 + 0.65 * _e(math.min(1.0, q * 2.2));
        final x = 640 + dx + 560 * math.max(0.0, q - 0.3), y = 640 + 60 * _e(math.min(1.0, q * 2.2));
        c.save();
        if (sc < 0.8) {
          doorShape();
          c.clip();
        }
        draw(x, y, sc, (t - start) * 1.1);
        c.restore();
      }
      // Bala and the girl, hand in hand (both side view, walking)
      walker(0.0, 270, -20, (x, y, sc, ph) {
        personSide(c, ml.body, x + 60 * sc, y, 245 * sc, t: t, phase: ph + 0.5, blink: 0, dirn: 1, charLook: ml);
        personSide(c, bala.body, x - 40 * sc, y, 265 * sc, t: t, phase: ph, blink: blinkAt(t, 1), dirn: 1, charLook: bala);
      });
      walker(1.3, 270, 0, (x, y, sc, ph) => personSide(c, mur.body, x, y, 270 * sc, t: t, phase: ph, blink: blinkAt(t, 2), dirn: 1, charLook: mur));
      walker(2.1, 240, 0, (x, y, sc, ph) => personSide(c, yg.body, x, y, 235 * sc, t: t, phase: ph, blink: blinkAt(t, 3), dirn: 1, charLook: yg));
      walker(2.6, 150, 0, (x, y, sc, ph) => crow(c, x, y - 200 * sc, 150 * sc, t, flap: math.sin(t * 20) * 0.8));
      return true;
    case 'celebrate':
      // Evening square: villagers cheer, lamps lit; a leaf lands on Murugan.
      drawPlace(cv, pl.get('square_eve', false), 1.1, 640, 380);
      final c = Cx(cv, _v(1.1, 640, 380));
      final who = ((ex['who'] as List?) ?? const ['Malli', 'Bala', 'Murugan', 'Valli', 'Kandasamy']).cast<String>();
      for (var i = 0; i < who.length; i++) {
        final ch = cast?.byName(who[i]);
        if (ch == null || ch.kind == 'voice') continue;
        final x = 260 + i * 190.0;
        final jump = math.max(0.0, math.sin(t * 7 + i * 1.3)) * 14;
        softShadow(c, x, 662, 50, 9, 0.3);
        if (ch.kind == 'crow') {
          crow(c, x, 640, 130, t, flap: math.sin(t * 20) * 0.5);
        } else {
          final talk = s.shot.speaker == who[i] ? m : 0.0;
          person(c, ch.look.body, x, 660 - jump, ch.look.body == 'malli' || ch.look.body == 'bala' ? 210 : 245,
              charLook: ch.look, t: t + i, mouth: talk, blink: who[i] == 'Malli' ? 0 : blinkAt(t, i),
              expr: 'smile', arm: {1: 2.3 + 0.3 * math.sin(t * 7 + i), -1: 2.1});
        }
      }
      return true;
    case 'snack_offer':
      // Bala holds out his saved murukku; the girl takes it and turns it over.
      // ex: take (she takes it), freeze (Bala frozen), gold (her eyes turn gold)
      drawPlace(cv, pl.get('malli_night', false), 1.85, 560, 520);
      final c = Cx(cv, _v(1.85, 560, 520));
      brassLamp(c, 330, 655, 0.38, flick: t);
      final ml = _lk(cast, 'Malli', CharLook.malli), bala = _lk(cast, 'Bala', CharLook.bala);
      final take = s.flag('take') ? _e((t - 0.4) / 0.8) : (s.flag('holding') ? 1.0 : 0.0);
      final reach = s.flag('holding') ? 0.0 : (s.flag('take') ? 1 - _e((t - 1.0) / 0.6) : _e(t / 0.8));
      softShadow(c, 470, 662, 55, 10, 0.4); // only Bala has a shadow
      person(c, bala.body, 470, 660, 230,
          charLook: bala, t: t, mouth: s.shot.speaker == 'Bala' ? m : 0, blink: s.flag('freeze') ? 0 : blinkAt(t, 2),
          expr: s.flag('freeze') ? 'surprised' : 'smile', look: (0, 0), turn: 0.6, arm: {1: 0.2 + 1.3 * reach, -1: 0.15});
      final (bhx, bhy) = handPos[1] ?? (540.0, 540.0);
      final hold = s.flag('holding') || take > 0.5;
      person(c, ml.body, 690, 660, 220,
          charLook: ml, t: t, mouth: s.shot.speaker == 'Malli' ? m : 0, blink: 0,
          expr: 'blank', look: (0, hold ? 0.3 : 0), turn: -0.6, flip: -1, arm: {1: hold ? 1.2 : 0.3 + 0.9 * take, -1: 0.15});
      final (mhx, mhy) = handPos[1] ?? (640.0, 540.0);
      final mx = bhx + (mhx - bhx) * take, my = bhy + (mhy - bhy) * take;
      murukku(c, mx, my - 6, 11, hold ? t * 1.5 : 0); // turned over in her fingers
      if (s.flag('gold')) goldEyes(c, 690, 660 - 77 * 2.2, 14 * 2.2, _e((t - 0.5) / 0.6));
      return true;
    case 'no_shadow':
      // Low view of the floor under the lamp: Bala casts a long shadow, Malli casts none.
      drawPlace(cv, pl.get('malli_night', false), 2.2, 590, 590);
      final c = Cx(cv, _v(2.2, 590, 590));
      brassLamp(c, 330, 655, 0.38, flick: t);
      final ml = _lk(cast, 'Malli', CharLook.malli), bala = _lk(cast, 'Bala', CharLook.bala);
      // Bala's shadow stretches away from the lamp
      c.save();
      c.translate(470, 660);
      c.scale(1.6, 0.18);
      c.setRgba(0.05, 0.02, 0.01, 0.55);
      ell(c, 60, 0, 70, 40);
      c.fill();
      c.restore();
      person(c, bala.body, 470, 660, 230, charLook: bala, t: t, blink: blinkAt(t, 2), expr: 'surprised', look: (0.3, 0.6), turn: 0.4, arm: {1: 0.2, -1: 0.15});
      person(c, ml.body, 690, 660, 220, charLook: ml, t: t, blink: 0, expr: 'blank', turn: -0.6, flip: -1, arm: {1: 1.2, -1: 0.15});
      final (mhx, mhy) = handPos[1] ?? (640.0, 540.0);
      murukku(c, mhx, mhy - 6, 11, t);
      glow(c, 690, 650, 70, const C3(1, 0.85, 0.3), 0.12 + 0.08 * math.sin(t * 3));
      return true;
    case 'trapped':
      // The real Malli behind golden bark, banging; no sound comes through.
      drawPlace(cv, pl.get('tree_world', true), 1.3, 640, 360);
      final c = Cx(cv, _v(1.0, 640, 360));
      final ml = _lk(cast, 'Malli', CharLook.malli);
      final bang = (math.sin(t * 7) + 1) / 2;
      person(c, ml.body, 640, 1150, 1000,
          charLook: ml, t: t, mouth: 0.6 + 0.3 * bang, blink: 0, expr: 'worried', look: (0, 0),
          arm: {1: 2.5 + 0.25 * bang, -1: 2.5 + 0.25 * (1 - bang)});
      // golden bark wall in front, glowing cracks
      c.setRgba(0.75, 0.52, 0.18, 0.55);
      c.paint();
      c.setLineWidth(5);
      final r = PyRandom(99);
      for (var i = 0; i < 18; i++) {
        final x = r.uniform(0, 1280);
        c.setRgba(1, 0.85, 0.4, 0.6);
        c.moveTo(x, 0);
        c.curveTo(x + r.uniform(-60, 60), 240, x + r.uniform(-60, 60), 480, x + r.uniform(-40, 40), 720);
        c.stroke();
      }
      return true;
  }
  return paint5(cv, s, t, pl, cast);
}
