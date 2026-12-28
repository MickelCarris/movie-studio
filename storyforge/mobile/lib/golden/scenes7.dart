// Story moments of the Golden Seed world, shown exactly as the script says:
// the look-alike's games, bubbles that are touched and burst, going in and out
// of the tree's door, the one without a shadow, eyes that turn gold.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'art.dart';
import 'bgs.dart' show drawPlace;
import 'cast.dart';
import 'cx.dart';
import 'places4.dart' show shopCounter;
import 'real.dart' show lightFor;
import 'scenes.dart';
import 'scenes4.dart' show bentArm, memoryBubble;

const scenes7Kinds = {'twin_act', 'bubble_burst', 'crow_perch', 'door_out', 'door_reach', 'shadowless', 'eyes_glow', 'bang_inside', 'lights_up'};

Set<(String, bool)> placesFor7(Shot s) => switch (s.kind) {
      'door_reach' => {('tree_world', false)},
      _ => scenes7Kinds.contains(s.kind) ? {((s.ex['place'] as String?) ?? 'square', false)} : const {},
    };

Aff _v(double z, double cx, double cy) => Aff.identity.translate(640, 360).scale(z, z).translate(-cx, -cy);
double _h(CharLook lk) => lk.body == 'bala' ? 215.0 : lk.body == 'malli' ? 205.0 : 250.0;
double _e(double x) => ease(x.clamp(0.0, 1.0));

void _door(Cx c) {
  c.newPath();
  c.moveTo(560, 640);
  c.lineTo(560, 400);
  c.curveTo(560, 300, 720, 300, 720, 400);
  c.lineTo(720, 640);
  c.closePath();
}

void _doorLight(Cx c, double k) {
  _door(c);
  c.setSource(RadialGradient(640, 470, 10, 640, 470, 220)
    ..stopRgba(0, 1, 1, 0.9, k)
    ..stopRgba(0.6, 1, 0.85, 0.4, k)
    ..stopRgba(1, 1, 0.75, 0.25, k * 0.85));
  c.fill();
}

void _flash(ui.Canvas cv, double a) {
  if (a > 0) cv.drawRect(const ui.Rect.fromLTWH(-200, -200, 1680, 1120), ui.Paint()..color = col(1, 0.95, 0.72, a.clamp(0.0, 1.0)));
}

bool paint7(ui.Canvas cv, Planned s, double t, PlaceImages pl, CastBook? cast) {
  if (!scenes7Kinds.contains(s.kind)) return false;
  final ex = s.ex, d = s.d, p = (t / d).clamp(0.0, 1.0);
  final place = (ex['place'] as String?) ?? 'square', shop = place == 'shop';
  final who = [for (final n in (ex['who'] as List?) ?? const []) if (cast?.byName('$n') case final ch? when ch.kind != 'voice') ch];
  final mid = place == 'village_night' ? 812.0 : shop ? 540.0 : 640.0;
  const gy = 660.0;
  switch (s.kind) {
    case 'twin_act':
      if (who.isEmpty) return true;
      final lk = who[0].look, h = _h(lk), u = h / 100, act = '${ex['act']}';
      final z = act == 'fall' ? 1.7 : 2.3, cy = math.min(gy - h * 0.62, 719 - 360 / z);
      drawPlace(cv, pl.get(place, false), z, mid, cy);
      final c = Cx(cv, _v(z, mid, cy));
      if (act == 'fall') {
        // both go down in the flash, one to each side
        final f = _e((t - 0.7) / 0.6);
        for (var i = 0; i < 2; i++) {
          final dirn = i == 0 ? -1.0 : 1.0, x = mid + dirn * 72;
          c.save();
          c.translate(x, gy);
          c.rotate(dirn * 1.42 * f);
          c.translate(-x, -gy + 8 * f);
          figureShadow = f < 0.2;
          person(c, lk.body, x, gy, h, charLook: lk, t: t, stick: false, blink: f > 0.9 && i == 0 ? 1 : 0, expr: i == 1 ? 'blank' : 'surprised', mouth: i == 0 ? 0.6 * (1 - f) : 0, arm: {1: 0.3 + 1.3 * f, -1: 0.3 + 1.3 * f}, turn: dirn * 0.4);
          c.restore();
        }
        figureShadow = true;
        _flash(cv, 0.95 * (1 - _e((t - 0.3) / 1.1)));
        return true;
      }
      if (act == 'turn') {
        // the huge bubble behind; a hand on her shoulder turns her from it
        final by = 1 - 0.25 * p;
        glow(c, mid + 150, gy - 150, 210, const C3(1, 0.85, 0.45), 0.5 * by);
        memoryBubble(c, mid + 150, gy - 140 + 4 * math.sin(t * 1.6), 88, '', t);
        final q = _e((t - 0.9) / 1.4);
        person(c, lk.body, mid + 8, gy, h, charLook: lk, t: t, blink: blinkAt(t, 1), stick: false, turn: 0.85 - 1.65 * q, look: (0.6 - 1.2 * q, 0), expr: q < 0.5 ? 'surprised' : 'confused', arm: const {1: 0.2, -1: 0.2});
        final sh = shoulderPos[-1] ?? (mid - 10, gy - h * 0.6);
        final x = mid - 78 - 14 * q;
        person(c, lk.body, x, gy, h, charLook: lk, t: 0, blink: 0, stick: false, turn: 0.7, look: (0.55, 0), expr: 'blank', arm: const {1: double.nan, -1: 0.2});
        final a = shoulderPos[1] ?? (x + 11 * u, gy - 60 * u), on = _e(t / 0.8);
        final hx = a.$1 + (sh.$1 + 2 * u - a.$1) * on, hy = a.$2 + 20 * u * (1 - on) + (sh.$2 + 1 * u - a.$2) * on;
        bentArm(c, lk, 1, ((a.$1 + hx) / 2, (a.$2 + hy) / 2 + 8 * u), (hx, hy), u);
        return true;
      }
      // the clapping game: own hands, then each other's
      final lks = [lk, who.length > 1 ? who[1].look : lk], twin = who.length < 2;
      final beat = (t * 1.5) % 1, out = math.pow(math.sin(beat * pi), 0.6).toDouble();
      final arms = <int, (double, double)>{};
      for (var i = 0; i < 2; i++) {
        final dirn = i == 0 ? 1.0 : -1.0, x = mid - dirn * 62;
        person(c, lks[i].body, x, gy, h, charLook: lks[i], t: i == 1 && twin ? 0 : t, blink: i == 1 && twin ? 0 : blinkAt(t, 1), stick: false, turn: 0.8 * dirn, look: (0.6 * dirn, 0),
            expr: i == 1 && twin ? 'blank' : 'smile', mouth: i == 0 ? 0.2 + 0.3 * math.sin(t * 9).abs() : 0, arm: const {1: double.nan, -1: double.nan});
        arms[i * 2] = shoulderPos[1] ?? (x + 11 * u, gy - 60 * u);
        arms[i * 2 + 1] = shoulderPos[-1] ?? (x - 11 * u, gy - 60 * u);
      }
      for (var i = 0; i < 2; i++) {
        final dirn = i == 0 ? 1.0 : -1.0, x = mid - dirn * 62;
        for (final side in const [-1, 1]) {
          final a = arms[i * 2 + (side == 1 ? 0 : 1)]!;
          shoulderPos[side] = a;
          final high = side == 1 ? -5.0 : 3.0;
          final hand = (x + dirn * (13 * u + (62 - 14.5 * u) * out), gy - 50 * u + high * u * out);
          bentArm(c, lks[i], side, ((a.$1 + hand.$1) / 2 - dirn * 2 * u, (a.$2 + hand.$2) / 2 + 9 * u), hand, u);
        }
      }
      if (out > 0.93) glow(c, mid, gy - 51 * u, 26, const C3(1, 0.95, 0.7), 0.5);
      return true;
    case 'bubble_burst':
      // someone walks a hand into the bubble; it shivers, then bursts
      final big = s.flag('big'), lk = who.isEmpty ? CharLook.malli : who.first.look, h = _h(lk), u = h / 100;
      final z = big ? 1.55 : 2.0, r = big ? 118.0 : 58.0, x = mid - (big ? 120 : 62), cx = mid + (big ? 20 : 0);
      final cy = math.min(gy - h * (big ? 0.72 : 0.68), 719 - 360 / z);
      drawPlace(cv, pl.get(place, false), z, cx, cy);
      final c = Cx(cv, _v(z, cx, cy));
      final reach = _e((t - 0.3) / 0.8), pop = ((t - 1.7) / 0.6).clamp(0.0, 1.0);
      final shiver = reach >= 1 && pop == 0 ? 2.5 * math.sin(t * 45) : 0.0;
      final bx = x + 24 * u + r * 0.93 + shiver, by = big ? gy - 132 : gy - 58 * u + 3 * math.sin(t * 2);
      if (big) glow(c, bx, by, 260, const C3(1, 0.85, 0.45), 0.5 * (1 - pop));
      person(c, lk.body, x, gy, h, charLook: lk, t: t, blink: blinkAt(t, 1), stick: false, turn: 0.75, look: (0.6, -0.1),
          expr: pop > 0 ? 'surprised' : 'smile', mouth: pop > 0 ? 0.6 : 0.1, arm: const {1: double.nan, -1: 0.25});
      final a = shoulderPos[1] ?? (x + 11 * u, gy - 60 * u);
      final hx = a.$1 + 6 * u + (x + 24.5 * u - a.$1 - 6 * u) * reach, hy = a.$2 + 21 * u - 20 * u * reach;
      bentArm(c, lk, 1, ((a.$1 + hx) / 2, (a.$2 + hy) / 2 + 5 * u), (hx, hy), u);
      final inside = cast?.byName('${ex['inside']}');
      if (pop <= 0) {
        if (inside != null && inside.kind != 'crow') {
          c.save();
          c.newPath();
          c.arc(bx, by, r * 0.96, 0, 2 * pi);
          c.clip();
          figureShadow = false;
          person(c, inside.look.body, bx, by + r * 2.42, r * 3.1, charLook: inside.look, t: t, blink: blinkAt(t, 4), expr: 'smile', stick: false);
          figureShadow = true;
          c.restore();
        }
        memoryBubble(c, bx, by, r, '${ex['label'] ?? ''}', t);
      } else {
        memoryBubble(c, bx, by, r, '', t, pop: pop);
        // what was inside streams out: small golden lights
        for (var i = 0; i < (big ? 46 : 16); i++) {
          final q = _e((t - 1.7) / 1.6), an = i * 2.399, far = (big ? 330.0 : 120.0) * (0.35 + 0.65 * ((i * 37) % 100) / 100) * q;
          final px = bx + math.cos(an) * far, py = by + math.sin(an) * far * 0.8 - 40 * q;
          glow(c, px, py, big ? 17 : 11, const C3(1, 0.85, 0.4), 0.9 * (1 - q * 0.8));
          c.setRgba(1, 1, 0.88, 1 - q * 0.8);
          ell(c, px, py, 2.6, 2.6);
          c.fill();
        }
        if (big) _flash(cv, 0.95 * math.sin((((t - 1.75) / 1.5).clamp(0.0, 1.0)) * pi));
      }
      return true;
    case 'crow_perch':
      // the crow comes down on the counter, a wall, or somebody's head or shoulder
      final on = '${ex['on']}', host = who.where((w) => w.kind != 'crow').firstOrNull;
      final z = shop ? 1.75 : 2.0, h = host == null ? 0.0 : _h(host.look) * (shop ? 1.5 : 1.0), g = shop ? 700.0 : gy, u = h / 100;
      final tx = host != null ? mid + (on == 'shoulder' ? 15 * u : 0) : shop ? 420.0 : mid;
      final ty = host != null ? g - (on == 'shoulder' ? 65.0 : 93.0) * u : shop ? 520.0 : gy - 92;
      final cx = shop ? 470.0 : mid, cy = math.min(host != null ? g - h * 0.72 : ty - 20, 719 - 360 / z);
      drawPlace(cv, pl.get(place, false), z, cx, cy);
      final c = Cx(cv, _v(z, cx, cy));
      if (host != null) {
        final hit = math.exp(-math.max(0.0, t - 1.2) * 5) * (t > 1.2 ? 1 : 0);
        person(c, host.look.body, mid, g + 4 * hit, h, charLook: host.look, t: t, blink: hit > 0.4 ? 1 : blinkAt(t, 2), stick: false, expr: t > 1.2 ? 'surprised' : host.expr, look: t > 1.2 ? (0.2, -0.7) : (0, 0));
      }
      if (shop) shopCounter(c);
      if (host == null && !shop) {
        // a low stone wall
        final a = inAir(const C3(0.62, 0.58, 0.52)), b = inAir(const C3(0.36, 0.33, 0.3));
        for (var r = 0; r < 3; r++) {
          for (var i = -4; i < 5; i++) {
            final rr = ui.RRect.fromRectAndRadius(ui.Rect.fromLTWH(mid + i * 58.0 + (r.isOdd ? 26 : 0), gy - 92 + r * 33, 56, 31), const ui.Radius.circular(5));
            final m = c.ctm.m4();
            cv.save();
            cv.transform(m);
            final v = 0.88 + 0.2 * (((i + 7) * (r + 3) * 37) % 10) / 10;
            cv.drawRRect(rr, ui.Paint()..shader = ui.Gradient.linear(rr.outerRect.topLeft, rr.outerRect.bottomRight, [col(a.r * v, a.g * v, a.b * v), col(b.r * v, b.g * v, b.b * v)]));
            cv.restore();
          }
        }
      }
      const size = 112.0;
      final q = _e(t / 1.2), fromLeft = tx <= cx ? 1.0 : -1.0;
      final x = tx - fromLeft * 420 * (1 - q), y = ty - 19 * size / 100 - 230 * (1 - q) - 26 * math.sin(q * pi);
      crow(c, x, y, size, t, flap: q < 1 ? math.sin(t * 24) * 0.9 : 0.5 * math.exp(-(t - 1.2) * 6), look: fromLeft, blink: blinkAt(t, 1));
      return true;
    case 'door_out':
      // out of the light, one behind another, and down to us
      drawPlace(cv, pl.get(place, false), 1.12, 640, 410);
      final c = Cx(cv, _v(1.12, 640, 410));
      glow(c, 640, 480, 440, const C3(1, 0.85, 0.45), 0.5);
      _doorLight(c, 1);
      final n = who.length, gap = n > 1 ? math.min(0.9, (d - 1.8) / (n - 1)) : 0.0;
      for (var i = n - 1; i >= 0; i--) {
        final q = _e((t - i * gap) / 1.6);
        if (t < i * gap) continue;
        final slot = i.isEven ? 1.0 : -1.0, x = 640 + slot * (90 + 105.0 * (i ~/ 2)) * q, y = 640 + 48 * q, k = 0.72 + 0.28 * q;
        c.save();
        if (q < 0.25) {
          _door(c);
          c.clip();
        }
        if (who[i].kind == 'crow') {
          crow(c, x + slot * 60 * q, y - 190 * k - 40 * q, 120 * k, t, flap: math.sin(t * 22) * 0.8, look: slot);
        } else if (q < 1) {
          personSide(c, who[i].look.body, x, y, _h(who[i].look) * k, t: t, phase: t * 1.1, blink: blinkAt(t, i), dirn: slot, charLook: who[i].look);
        } else {
          person(c, who[i].look.body, x, y, _h(who[i].look) * k, charLook: who[i].look, t: t, blink: blinkAt(t, i), stick: false, expr: who[i].expr, turn: -0.35 * slot);
        }
        c.restore();
      }
      return true;
    case 'door_reach':
      // from the inside: the way out narrows as she runs for it
      final lk = who.isEmpty ? CharLook.malli : who.first.look, h = _h(lk) * 1.15, u = h / 100;
      drawPlace(cv, pl.get('tree_world', false), 1.25 + 0.08 * p, 700, 430);
      cv.drawRect(const ui.Rect.fromLTWH(0, 0, 1280, 720), ui.Paint()..color = const ui.Color(0x66200C04));
      final c = Cx(cv, _v(1.25 + 0.08 * p, 700, 430));
      final open = math.max(0.02, 1 - 0.97 * _e(t / (d * 0.92)));
      glow(c, 960, 470, 330 * open + 60, const C3(1, 0.92, 0.65), 0.75);
      c.save();
      c.translate(960, 0);
      c.scale(open, 1);
      c.translate(-640, 0);
      _doorLight(c, 1);
      c.restore();
      final run = math.min(1.0, t / (d * 0.68)), x = 380 + 400 * run;
      if (run < 1) {
        personSide(c, lk.body, x, gy, h, t: t, phase: t * 2.0, run: true, expr: 'surprised', mouth: 0.6, dirn: 1, charLook: lk);
      } else {
        person(c, lk.body, x, gy, h, charLook: lk, t: t, stick: false, turn: 0.85, look: (0.7, 0), expr: 'worried', mouth: 0.8, arm: const {1: double.nan, -1: 0.5});
        final a = shoulderPos[1] ?? (x + 11 * u, gy - 60 * u), r = _e((t - d * 0.68) / 0.3);
        bentArm(c, lk, 1, (a.$1 + 11 * u, a.$2 + 4 * u * (1 - r)), (a.$1 + 23 * u * r + 8 * u * (1 - r), a.$2 - 2 * u + 18 * u * (1 - r)), u);
      }
      return true;
    case 'shadowless':
      // the lamp throws long shadows; one of them is missing
      if (who.isEmpty) return true;
      final z = 1.75 + 0.35 * _e((t - 0.8) / 1.6), cy = math.min(gy - 95 + 45 * p, 719 - 360 / z);
      drawPlace(cv, pl.get(place, false), z, mid, cy);
      final c = Cx(cv, _v(z, mid, cy));
      final n = who.length;
      glow(c, mid - 230, gy - 90, 260, const C3(1, 0.7, 0.3), 0.35);
      final base = lightFor(place);
      for (var i = 0; i < n; i++) {
        final none = i == 0, x = n == 1 ? mid : mid + (none ? -75 : 75);
        if (!none) {
          // his own shadow, long and dark, away from the lamp
          cv.save();
          cv.transform(c.ctm.m4());
          cv.transform(Aff(1, 0, -1.25, 0.2, x + 4, gy).m4());
          final hh = _h(who[i].look);
          cv.drawPath(
              ui.Path()
                ..addOval(ui.Rect.fromCenter(center: ui.Offset(0, -hh * 0.8), width: hh * 0.32, height: hh * 0.34))
                ..addRect(ui.Rect.fromLTWH(-hh * 0.14, -hh * 0.65, hh * 0.28, hh * 0.65)),
              ui.Paint()
                ..color = const ui.Color(0x9A0A0406)
                ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 4));
          cv.restore();
        }
        figureLight = base;
        figureShadow = false;
        person(c, who[i].look.body, x, gy, _h(who[i].look), charLook: who[i].look, t: none ? 0 : t, blink: none ? 0 : blinkAt(t, 2), stick: false, turn: none ? 0.3 : -0.7, look: none ? (0.3, 0) : (-0.5, 0.9), expr: none ? 'blank' : 'surprised', mouth: none ? 0 : 0.5);
        figureShadow = true;
      }
      return true;
    case 'eyes_glow':
      // close: the eyes turn gold (or the crow's silver eye glints)
      if (who.isEmpty) return true;
      drawPlace(cv, pl.get(place, false), 3.0, mid, 540);
      cv.drawRect(const ui.Rect.fromLTWH(0, 0, 1280, 720), ui.Paint()..color = const ui.Color(0x88100608));
      final c = Cx(cv, _v(1.0 + 0.12 * p, 640, 330)), on = _e((t - 0.7) / 0.9);
      if (who.first.kind == 'crow') {
        crow(c, 470, 600, 560, t, blink: 0);
        final f = math.sin(((t - 0.9) / 1.0).clamp(0.0, 1.0) * pi), x = 470 + 31 * 5.6, y = 600 - 51 * 5.6;
        final red = ex['red'] != null, f2 = red ? on : f;
        glow(c, x, y, 120 * f2 + 1, red ? const C3(1, 0.1, 0.05) : const C3(0.9, 0.95, 1), 0.85 * f2);
        if (red) {
          c.setRgba(1, 0.25, 0.1, f2);
          ell(c, x, y, 27, 27);
          c.fill();
          c.setRgba(0.1, 0, 0, f2);
          ell(c, x + 4, y, 5, 22);
          c.fill();
        }
        c.setRgba(1, 1, 1, red ? 0 : f);
        for (final (w, l) in const [(5.0, 130.0), (130.0, 5.0)]) {
          c.newPath();
          c.moveTo(x - w * f, y);
          c.lineTo(x, y - l * f);
          c.lineTo(x + w * f, y);
          c.lineTo(x, y + l * f);
          c.closePath();
          c.fill();
        }
      } else {
        eyeGold = on;
        person(c, who.first.look.body, 640, 1010, 880, charLook: who.first.look, t: 0, blink: 0, stick: false, expr: 'blank');
        eyeGold = 0;
      }
      return true;
    case 'bang_inside':
      // behind the glowing bark, unheard
      final lk = who.isEmpty ? CharLook.malli : who.first.look, h = _h(lk) * 1.2, u = h / 100;
      drawPlace(cv, pl.get(place, false), 2.1, 640, 505);
      cv.drawRect(const ui.Rect.fromLTWH(0, 0, 1280, 720), ui.Paint()..color = const ui.Color(0x500C0408));
      final hit = math.pow(math.sin(t * 5.2).abs(), 6).toDouble();
      final c = Cx(cv, _v(2.1, 640 + 1.5 * hit, 505));
      glow(c, 640, 480, 300, const C3(1, 0.75, 0.3), 0.32);
      person(c, lk.body, 640, 655, h, charLook: lk, t: t, stick: false, blink: 0, expr: 'worried', mouth: 0.35 + 0.6 * math.sin(t * 6).abs(), look: (0, -0.1), arm: const {1: double.nan, -1: double.nan});
      final l = shoulderPos[-1] ?? (640 - 11 * u, 655 - 60 * u), r = shoulderPos[1] ?? (640 + 11 * u, 655 - 60 * u);
      final first = (t * 5.2 / pi).floor().isEven;
      for (final (side, sh) in [(-1, l), (1, r)]) {
        shoulderPos[side] = sh;
        final k = (side == 1) == first ? hit : 0.0;
        final hand = (sh.$1 + side * 12 * u, sh.$2 - (14 - 3 * k) * u);
        bentArm(c, lk, side, (sh.$1 + side * 13 * u, sh.$2 + 4 * u), hand, u * (1 + 0.12 * k));
        if (k > 0.3) glow(c, hand.$1, hand.$2 - 3 * u, 34, const C3(1, 0.85, 0.45), 0.8 * k);
      }
      // the bark between her and us
      for (var i = 0; i < 9; i++) {
        final x = 440 + i * 50.0, w = 3.0 + (i * 7 % 5);
        c.setRgba(0.16, 0.08, 0.03, 0.5);
        c.setLineWidth(w);
        c.moveTo(x, 300);
        c.curveTo(x + 14 * math.sin(i * 1.7), 420, x - 12 * math.cos(i * 2.3), 560, x + 6, 740);
        c.stroke();
        if (i.isEven) {
          c.setRgba(1, 0.82, 0.4, 0.55 + 0.35 * hit);
          c.setLineWidth(1.5);
          c.moveTo(x + 9, 300);
          c.curveTo(x + 24 * math.sin(i * 1.1), 420, x - 16 * math.cos(i * 1.3), 560, x + 14, 740);
          c.stroke();
        }
      }
      return true;
    case 'lights_up':
      // a face that lights up; or lights that rise where there is no tree
      final kneel = s.flag('kneel');
      final z = who.isEmpty ? 1.15 : kneel ? 1.9 : 3.0, h = who.isEmpty ? 0.0 : _h(who.first.look), cy = who.isEmpty ? 430.0 : gy - h * (kneel ? 0.5 : 0.72);
      drawPlace(cv, pl.get(place, false), z, mid, cy);
      final c = Cx(cv, _v(z, mid, cy));
      if (kneel) {
        // the ground itself answers with light
        glow(c, mid + 95, gy - 10, 190, const C3(1, 0.85, 0.45), 0.55 + 0.15 * math.sin(t * 2.2));
        person(c, who.first.look.body, mid - 20, gy, h, charLook: who.first.look, t: t, blink: blinkAt(t, 1), stick: false, pose: 'kneel', expr: 'worried', look: (0.6, 0.2));
      } else if (who.isNotEmpty) {
        final q = _e((t - 0.6) / 0.6);
        glow(c, mid, gy - h * 0.78, 90 + 40 * q, const C3(1, 0.85, 0.45), 0.65 * q);
        person(c, who.first.look.body, mid, gy, h, charLook: who.first.look, t: t, blink: blinkAt(t, 1), stick: false, expr: q > 0.4 ? 'smile' : 'surprised', mouth: 0.45 * q, look: (0, -0.3 * q));
        glow(c, mid, gy - h * 0.72, 60, const C3(1, 0.88, 0.55), 0.2 * q);
      }
      final names = [for (final n in (ex['bubbles'] as List?) ?? const []) '$n'];
      if (names.isNotEmpty) {
        for (var i = 0; i < 9; i++) {
          final q = ((i * 0.37) % 1 + t * (0.03 + 0.012 * (i % 3))) % 1, r = 30.0 + 13 * (i % 4);
          memoryBubble(c, 60 + 1160 * q, 190 + (i * 97) % 300 + 12 * math.sin(t * 1.3 + i * 2), r, names[i % names.length], t);
        }
        return true;
      }
      for (var i = 0; i < (who.isEmpty ? 60 : 14); i++) {
        final q = (t * 0.22 + ((i * 61) % 100) / 100) % 1;
        final x = who.isEmpty ? 90 + ((i * 97) % 420) + 26 * math.sin(t * 1.4 + i) : mid - 90 + ((i * 53) % 180), y = who.isEmpty ? 640 - 470 * q : gy - 60 - 130 * q;
        final a = math.sin(q * pi);
        glow(c, x.toDouble(), y, who.isEmpty ? 20 : 9, const C3(1, 0.88, 0.45), 0.85 * a);
        c.setRgba(1, 1, 0.86, a);
        ell(c, x.toDouble(), y, who.isEmpty ? 3.4 : 1.5, who.isEmpty ? 3.4 : 1.5);
        c.fill();
      }
      return true;
  }
  return false;
}
