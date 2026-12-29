// The Golden Seed characters and objects, copied line by line from the
// approved Episode 1 drawing code (art.py), so faces, clothes and the tree are
// exactly the same in every new video.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'creature.dart';
import 'cx.dart';
import 'real.dart' show SceneLight;
import 'pyrandom.dart';

const skin = C3(0.66, 0.45, 0.32);
const skinD = C3(0.52, 0.33, 0.23);
const hair = C3(0.08, 0.06, 0.06);
const ink = C3(0.12, 0.07, 0.05);
const gold = C3(1.0, 0.80, 0.25);

double _sin(double x) => math.sin(x);
double _cos(double x) => math.cos(x);

void fillStroke(Cx c, C3 k, {C3 line = ink, double? lw, double a = 1}) {
  rgb(c, k, a);
  if (lw != null && lw != 0) {
    c.fillPreserve();
    rgb(c, line, a);
    c.setLineWidth(lw);
    c.stroke();
  } else {
    c.fill();
  }
}

void glow(Cx c, double x, double y, double r, C3 k, [double a = 0.8]) {
  if (r <= 0) return;
  final g = RadialGradient(x, y, 0, x, y, r)
    ..stopRgba(0, k.r, k.g, k.b, a)
    ..stopRgba(1, k.r, k.g, k.b, 0);
  c.setSource(g);
  c.arc(x, y, r, 0, 2 * pi);
  c.fill();
}

LinearGradient shadeGrad(double x0, double y0, double x1, double y1, C3 k,
    [double dark = 0.75]) =>
    LinearGradient(x0, y0, x1, y1)
      ..stopRgb(0, k.r, k.g, k.b)
      ..stopRgb(1, k.r * dark, k.g * dark, k.b * dark);

void seed(Cx c, double x, double y, double r, double t, {double sym = 1.0}) {
  glow(c, x, y, r * 4.5, const C3(1, 0.75, 0.2), 0.55 + 0.15 * _sin(t * 5));
  final g = RadialGradient(x - r * 0.3, y - r * 0.4, r * 0.1, x, y, r * 1.2)
    ..stopRgb(0, 1, 0.97, 0.7)
    ..stopRgb(0.6, 1, 0.75, 0.2)
    ..stopRgb(1, 0.7, 0.42, 0.05);
  c.setSource(g);
  ell(c, x, y, r * 0.78, r);
  c.fill();
  if (sym > 0) {
    c.setLineWidth(math.max(1, r * 0.07));
    c.setRgba(1, 1, 0.85, math.min(1, sym) * (0.6 + 0.4 * _sin(t * 7)));
    for (var i = 0; i < 5; i++) {
      final a = t * 0.6 + i * 1.25;
      final px = x + _cos(a) * r * 0.4, py = y + _sin(a * 1.3) * r * 0.55;
      c.arc(px, py, r * 0.13, 0, pi * 1.3);
      c.stroke();
      c.moveTo(px - r * 0.1, py + r * 0.2);
      c.lineTo(px + r * 0.12, py + r * 0.2);
      c.stroke();
    }
  }
}

// ---------------- people ----------------
typedef Look = (double, double);

/// Set by the figure being drawn: girls and women get eyelashes.
bool eyeLashes = false;

/// Food in the mouth (set by the eating scene): 0 = none, 1 = a full cheek.
/// [chewBeat] is the jaw's turn: the closed mouth rolls round and the food
/// moves from cheek to cheek.
double chewing = 0, chewBeat = 0;

/// Head turn of the face being drawn (-1 left .. 1 right); set by person(turn:).
double faceTurn = 0;
double _turnDx = 0;
double _lashSide = 1; // -1: left eye (lashes point left), 1: right eye

/// 0..1: how golden the eyes glow (a scripted moment only).
double eyeGold = 0;

bool _merry = false; // laughing: shut eyes curve up
void _eye(Cx c, double x, double y, double r, double blink, Look look, double wide) {
  if (_merry && blink > 0.45) {
    c.setLineWidth(r * 0.34);
    c.setLineCap(ui.StrokeCap.round);
    rgb(c, const C3(0.1, 0.06, 0.05));
    c.moveTo(x - r, y + r * 0.3);
    c.curveTo(x - r * 0.45, y - r * 0.55, x + r * 0.45, y - r * 0.55, x + r, y + r * 0.3);
    c.stroke();
    return;
  }
  if (blink > 0.6) {
    c.setLineWidth(r * 0.35);
    rgb(c, const C3(0.1, 0.06, 0.05));
    c.moveTo(x - r, y);
    c.curveTo(x - r * 0.4, y + r * 0.5, x + r * 0.4, y + r * 0.5, x + r, y);
    c.stroke();
    if (eyeLashes) {
      c.setLineWidth(r * 0.14);
      for (final k in const [-0.6, 0.0, 0.6]) {
        c.moveTo(x + k * r, y + r * 0.3);
        c.lineTo(x + k * r * 1.15, y + r * 0.62);
        c.stroke();
      }
    }
    return;
  }
  final ry = r * 1.15 * wide * (1 - blink);
  // eyeball: soft shadow under the upper lid
  final wg = LinearGradient(x, y - ry, x, y + ry)
    ..stopRgb(0, 0.82, 0.8, 0.8)
    ..stopRgb(0.35, 1, 1, 1)
    ..stopRgb(1, 0.96, 0.95, 0.95);
  c.setSource(wg);
  ell(c, x, y, r, ry);
  c.fill();
  c.save();
  ell(c, x, y, r, ry);
  c.clip();
  final ix = x + look.$1 * r * 0.3, iy = y + look.$2 * r * 0.3;
  final ir = r * 0.62, iry = math.min(ry, r * 0.7);
  // iris: darker rim, warm lighter lower half, fine radial lines
  final ig = RadialGradient(ix, iy + iry * 0.35, ir * 0.1, ix, iy, ir)
    ..stopRgb(0, 0.55, 0.34, 0.16)
    ..stopRgb(0.6, 0.3, 0.17, 0.08)
    ..stopRgb(1, 0.12, 0.06, 0.03);
  c.setSource(ig);
  ell(c, ix, iy, ir, iry);
  c.fill();
  c.setLineWidth(r * 0.03);
  c.setRgba(0.08, 0.04, 0.02, 0.35);
  for (var k = 0; k < 10; k++) {
    final a = k * pi / 5;
    c.moveTo(ix + math.cos(a) * ir * 0.38, iy + math.sin(a) * iry * 0.38);
    c.lineTo(ix + math.cos(a) * ir * 0.9, iy + math.sin(a) * iry * 0.9);
    c.stroke();
  }
  rgb(c, const C3(0.03, 0.02, 0.02));
  ell(c, ix, iy, r * 0.3, math.min(ry, r * 0.34));
  c.fill();
  if (eyeGold > 0) {
    c.setSource(RadialGradient(ix, iy, ir * 0.05, ix, iy, ir)
      ..stopRgba(0, 1, 1, 0.8, eyeGold)
      ..stopRgba(0.55, 1, 0.8, 0.22, eyeGold)
      ..stopRgba(1, 0.8, 0.45, 0.05, eyeGold));
    ell(c, ix, iy, ir, iry);
    c.fill();
    glow(c, ix, iy, r * 2.2, const C3(1, 0.8, 0.3), 0.5 * eyeGold);
  }
  // lid shadow across the top of the iris
  final lg = LinearGradient(x, y - ry, x, y - ry * 0.2)
    ..stopRgba(0, 0.1, 0.05, 0.03, 0.45)
    ..stopRgba(1, 0.1, 0.05, 0.03, 0);
  c.setSource(lg);
  c.rectangle(x - r, y - ry, r * 2, ry * 0.8);
  c.fill();
  // two catchlights
  rgb(c, const C3(1, 1, 1));
  ell(c, ix - r * 0.2, iy - r * 0.25, r * 0.15, r * 0.15);
  c.fill();
  c.setRgba(1, 1, 1, 0.7);
  ell(c, ix + r * 0.18, iy + r * 0.2, r * 0.07, r * 0.07);
  c.fill();
  c.restore();
  // outline: heavier upper lid, lighter lower lid
  c.setLineWidth(r * (softOn ? 0.07 : 0.12));
  rgb(c, softOn ? const C3(0.3, 0.13, 0.09) : const C3(0.1, 0.06, 0.05));
  ell(c, x, y, r, ry);
  c.stroke();
  c.setLineWidth(r * (softOn ? 0.17 : 0.24));
  if (softOn) {
    rgb(c, const C3(0.09, 0.05, 0.045));
    c.setLineCap(ui.StrokeCap.round);
  }
  c.moveTo(x - r * 1.02, y + ry * 0.05);
  c.curveTo(x - r * 0.6, y - ry * 1.15, x + r * 0.6, y - ry * 1.15, x + r * 1.02, y + ry * 0.05);
  c.stroke();
  // lid crease
  c.setLineWidth(r * 0.07);
  c.setRgba(0.25, 0.13, 0.08, 0.55);
  c.moveTo(x - r * 0.8, y - ry * 1.05);
  c.curveTo(x - r * 0.4, y - ry * 1.45, x + r * 0.4, y - ry * 1.45, x + r * 0.85, y - ry * 1.0);
  c.stroke();
  if (eyeLashes) {
    rgb(c, const C3(0.06, 0.04, 0.03));
    c.setLineWidth(r * 0.12);
    c.setLineCap(ui.StrokeCap.round);
    for (final k in const [0.55, 0.8, 1.0]) {
      final ax = x + _lashSide * r * k, ay = y - ry * (1 - k) * 0.9;
      c.moveTo(ax, ay);
      c.lineTo(ax + _lashSide * r * 0.28, ay - r * 0.22);
      c.stroke();
    }
  }
}

void face(Cx c, double hx, double hy, double r, double mouth, double blink, String expr,
    double t, Look look, [C3 nose = skinD, double eyeScale = 1, double eyeFlat = 1, double browW = 1]) {
  // head turned towards the person being spoken to (2D three-quarter turn):
  // features slide that way, the far eye gets narrower and closer to the nose
  final flatWas = flatForms;
  flatForms = true;
  final turn = faceTurn.clamp(-1.0, 1.0);
  hx = hx + turn * r * 0.2;
  hy = hy + headPitch * r * 0.13; // looking down or up moves the whole face
  _turnDx = turn * r * 0.2;
  if (turn != 0) look = (look.$1 + turn * 0.45, look.$2);
  if (expr == 'confused') look = (look.$1 * 0.5 - 0.3, -0.55);
  final er = r * 0.2 * eyeScale, ey = hy + r * 0.02, sep = r * 0.42;
  double sepOf(int s) => sep * (1 - 0.28 * math.max(0, turn * s));
  double erOf(int s) => er * (1 - 0.25 * math.max(0, turn * s));
  final wide = (const {'surprised': 1.25, 'dazed': 0.8, 'angry': 0.9, 'blank': 0.72, 'smug': 0.6, 'confused': 1.05}[expr] ?? 1.0) * eyeFlat;
  if (softOn) {
    // the face has depth: eye sockets, a warm bloom on the cheeks, light on the forehead
    for (final s in const [-1, 1]) {
      c.save();
      c.translate(hx + s * sepOf(s), ey);
      c.scale(1, 0.92);
      glow(c, 0, 0, er * 2.0, nose * 0.62, 0.55);
      c.restore();
      c.save();
      c.translate(hx + s * r * 0.55, hy + r * 0.33);
      c.scale(1, 0.72);
      glow(c, 0, 0, r * 0.32, const C3(0.86, 0.3, 0.22), 0.34);
      c.restore();
    }
    glow(c, hx + softLightX * r * 0.28, hy - r * 0.34, r * 0.5, const C3(1, 0.86, 0.68), 0.2);
    glow(c, hx, hy + r * 0.8, r * 0.3, const C3(1, 0.86, 0.68), 0.12);
  }
  _merry = expr == 'laugh';
  _lashSide = -1;
  _eye(c, hx - sepOf(-1), ey, erOf(-1), blink, look, wide);
  _lashSide = 1;
  _eye(c, hx + sepOf(1), ey, erOf(1), blink, look, wide);
  if (expr == 'dazed') {
    c.setLineWidth(er * 0.2);
    rgb(c, const C3(0.2, 0.1, 0.05));
    for (final s in const [-1, 1]) {
      final cx = hx + s * sep;
      c.save();
      for (var k = 0; k < 3; k++) {
        c.arc(cx, ey, er * 0.25 * (k + 1), t * 4 + k, t * 4 + k + 3.5);
        c.stroke();
      }
      c.restore();
    }
  }
  // brows
  c.setLineWidth(r * 0.07 * browW);
  rgb(c, const C3(0.08, 0.05, 0.04));
  c.setLineCap(ui.StrokeCap.round);
  for (final s in const [-1, 1]) {
    final bx = hx + s * sepOf(s), by = ey - er * 1.75;
    final tilt = (expr == 'confused' ? (s < 0 ? -0.4 : 0.3) : (const {'angry': 0.35, 'worried': -0.35, 'surprised': -0.1}[expr] ?? 0)) * s;
    // smug: one eyebrow raised, the other low; confused: one brow up high, the other pulled down
    final lift = expr == 'surprised'
        ? er * 0.4
        : expr == 'smug'
            ? (s > 0 ? er * 0.55 : -er * 0.15)
            : expr == 'confused'
                ? (s < 0 ? er * 0.75 : -er * 0.2)
                : 0.0;
    c.moveTo(bx - er * 0.9, by - lift + tilt * er * 1.2);
    c.curveTo(bx - er * 0.3, by - er * 0.4 - lift, bx + er * 0.3, by - er * 0.4 - lift,
        bx + er * 0.9, by - lift - tilt * er * 1.2);
    c.stroke();
  }
  if (softOn) {
    // fine hairs along each brow, and a rounded nose with nostrils
    if (r > 40) {
      c.setLineWidth(r * 0.02);
      for (final s in const [-1, 1]) {
        final bx = hx + s * sepOf(s), by = ey - er * 1.75;
        final tilt = (expr == 'confused' ? (s < 0 ? -0.4 : 0.3) : (const {'angry': 0.35, 'worried': -0.35, 'surprised': -0.1}[expr] ?? 0)) * s;
        final lift = expr == 'surprised' ? er * 0.4 : expr == 'smug' ? (s > 0 ? er * 0.55 : -er * 0.15) : expr == 'confused' ? (s < 0 ? er * 0.75 : -er * 0.2) : 0.0;
        for (var k = 0; k < 13; k++) {
          final v = k / 12, q = 1 - v;
          final px = bx - er * 0.9 + er * 1.8 * v, py = by - lift + tilt * er * 1.2 * (1 - 2 * v) - er * 1.2 * v * q;
          c.setRgba(0.07, 0.04, 0.03, 0.8);
          c.moveTo(px - s * r * 0.02, py + r * 0.02);
          c.lineTo(px + s * r * 0.05, py - r * 0.022);
          c.stroke();
        }
      }
    }
    c.save();
    c.translate(hx, hy + r * 0.22);
    C3 up(double f) => C3(math.min(1, nose.r * f), math.min(1, nose.g * f * 1.04), math.min(1, nose.b * f * 1.04));
    glow(c, r * 0.05 * -softLightX.sign, r * 0.07, r * 0.21, nose * 0.62, 0.7); // its shadow
    for (final s in const [-1, 1]) {
      // the wings of the nose
      c.setSource(RadialGradient(s * r * 0.085, r * 0.05, 0, s * r * 0.09, r * 0.055, r * 0.07)
        ..stopRgba(0, up(1.2).r, up(1.2).g, up(1.2).b, 0.95)
        ..stopRgba(1, up(0.86).r, up(0.86).g, up(0.86).b, 0));
      ell(c, s * r * 0.09, r * 0.055, r * 0.07, r * 0.058);
      c.fill();
    }
    final hot = up(1.42), low = up(0.95);
    c.setSource(RadialGradient(softLightX * r * 0.04, -r * 0.03, 0, 0, r * 0.01, r * 0.115)
      ..stopRgba(0, hot.r, hot.g, hot.b, 1)
      ..stopRgba(0.6, up(1.18).r, up(1.18).g, up(1.18).b, 0.95)
      ..stopRgba(1, low.r, low.g, low.b, 0));
    ell(c, 0, r * 0.01, r * 0.115, r * 0.1);
    c.fill();
    glow(c, softLightX * r * 0.05, -r * 0.035, r * 0.04, const C3(1, 0.96, 0.9), 0.55);
    for (final s in const [-1, 1]) {
      rgb(c, nose * 0.4, 0.75);
      ell(c, s * r * 0.055, r * 0.092, r * 0.026, r * 0.014);
      c.fill();
    }
    c.restore();
  } else {
  // nose: soft shadow on the side away from the light, lit tip
  glow(c, hx + r * 0.09, hy + r * 0.2, r * 0.13, nose * 0.85, 0.5);
  c.setLineWidth(r * 0.025);
  c.setRgba(nose.r * 0.9, nose.g * 0.9, nose.b * 0.9, 0.5);
  c.moveTo(hx + r * 0.05, hy + r * 0.02);
  c.curveTo(hx + r * 0.08, hy + r * 0.12, hx + r * 0.09, hy + r * 0.2, hx + r * 0.08, hy + r * 0.26);
  c.stroke();
  glow(c, hx - r * 0.02, hy + r * 0.24, r * 0.06, const C3(1, 0.9, 0.78), 0.35);
  c.setLineWidth(r * 0.05);
  rgb(c, nose);
  c.moveTo(hx - r * 0.07, hy + r * 0.28);
  c.curveTo(hx, hy + r * 0.34, hx + r * 0.05, hy + r * 0.34, hx + r * 0.09, hy + r * 0.29);
  c.stroke();
  // cheeks
  rgb(c, const C3(0.85, 0.45, 0.4), 0.25);
  ell(c, hx - r * 0.55, hy + r * 0.32, r * 0.15, r * 0.09);
  c.fill();
  ell(c, hx + r * 0.55, hy + r * 0.32, r * 0.15, r * 0.09);
  c.fill();
  }
  final my = hy + r * 0.52, mw0 = r * 0.26;
  _lastMouth = mouth;
  final chews = chewing > 0.02;
  if (chews) {
    // the full cheek, round and lit; it changes side now and then
    final side = _sin(chewBeat * 0.27) >= 0 ? 1.0 : -1.0;
    final puff = chewing * (0.72 + 0.28 * _sin(chewBeat));
    final px = hx + side * r * 0.43, py = hy + r * 0.44;
    glow(c, px + r * 0.03, py + r * 0.06, r * 0.29, nose * 0.72, 0.5 * puff);
    glow(c, px + softLightX * r * 0.05, py - r * 0.04, r * 0.23, C3(math.min(1, nose.r * 1.5), math.min(1, nose.g * 1.5), math.min(1, nose.b * 1.45)), 0.75 * puff);
    c.save();
    c.translate(hx + r * 0.055 * _cos(chewBeat) * chewing + side * r * 0.03, my + r * 0.028 * _sin(chewBeat) * chewing);
    c.rotate(0.13 * _cos(chewBeat) * chewing);
    c.scale(1 - chewing * (0.3 + 0.08 * _sin(chewBeat)), 1 + 0.12 * _sin(chewBeat) * chewing);
    c.translate(-hx, -my);
  }
  if (expr == 'laugh') {
    // a big open laugh: the corners go up, the teeth show, the jaw shakes
    final o = 0.45 + 0.55 * mouth.clamp(0.0, 1.0), mw = r * 0.43, y0 = my - r * 0.09, dp = r * 0.4 * o;
    void shape() {
      c.newPath();
      c.moveTo(hx - mw, y0 - r * 0.03);
      c.curveTo(hx - mw * 0.5, y0 + r * 0.07, hx + mw * 0.5, y0 + r * 0.07, hx + mw, y0 - r * 0.03);
      c.curveTo(hx + mw * 0.92, y0 + dp * 1.2, hx - mw * 0.92, y0 + dp * 1.2, hx - mw, y0 - r * 0.03);
      c.closePath();
    }

    rgb(c, const C3(0.28, 0.06, 0.07));
    shape();
    c.fill();
    c.save();
    shape();
    c.clip();
    rgb(c, const C3(0.97, 0.95, 0.9));
    c.moveTo(hx - mw, y0 - r * 0.06);
    c.lineTo(hx + mw, y0 - r * 0.06);
    c.curveTo(hx + mw * 0.6, y0 + r * 0.16, hx - mw * 0.6, y0 + r * 0.16, hx - mw, y0 - r * 0.06);
    c.fill();
    rgb(c, const C3(0.82, 0.38, 0.4));
    ell(c, hx, y0 + dp * 1.02, mw * 0.5, dp * 0.34);
    c.fill();
    c.restore();
    c.setLineWidth(r * 0.032);
    rgb(c, const C3(0.45, 0.16, 0.14));
    shape();
    c.stroke();
  } else if (mouth > 0.04) {
    // lip shape from the sound: round ("oo") narrows and rounds the mouth,
    // wide ("ee") stretches it and shows the teeth; open is the jaw drop.
    final rd = mouthRound.clamp(0.0, 1.0), wd = mouthWide.clamp(0.0, 1.0);
    final mw = mw0 * (1 + 0.32 * wd - 0.42 * rd) * (0.88 + 0.12 * mouth);
    final oh = r * (0.035 + mouth * (0.20 - 0.07 * wd + 0.04 * rd));
    final top = my - oh * (0.25 + 0.25 * rd), bot = my + oh * (1.15 + 0.2 * rd);
    final k = 0.55 - 0.25 * rd; // how square the corners are
    // inside of the mouth
    rgb(c, const C3(0.28, 0.06, 0.07));
    c.newPath();
    c.moveTo(hx - mw, my);
    c.curveTo(hx - mw * k, top - oh * 0.15, hx + mw * k, top - oh * 0.15, hx + mw, my);
    c.curveTo(hx + mw * k, bot, hx - mw * k, bot, hx - mw, my);
    c.closePath();
    c.fill();
    c.save();
    c.newPath();
    c.moveTo(hx - mw, my);
    c.curveTo(hx - mw * k, top - oh * 0.15, hx + mw * k, top - oh * 0.15, hx + mw, my);
    c.curveTo(hx + mw * k, bot, hx - mw * k, bot, hx - mw, my);
    c.closePath();
    c.clip();
    // upper teeth, more visible on "ee" and wide open sounds
    if (mouth > 0.18 || wd > 0.3) {
      rgb(c, const C3(0.97, 0.95, 0.9));
      c.rectangle(hx - mw * 0.75, top - oh * 0.2, mw * 1.5, oh * (0.28 + 0.25 * wd));
      c.fill();
    }
    // tongue on wide-open sounds
    if (mouth > 0.45 && rd < 0.5) {
      rgb(c, const C3(0.82, 0.38, 0.4));
      ell(c, hx, bot - oh * 0.15, mw * 0.5, oh * 0.35);
      c.fill();
    }
    c.restore();
    // lips: a soft darker rim, thicker when rounded
    c.setLineWidth(r * (0.03 + 0.03 * rd));
    rgb(c, const C3(0.45, 0.16, 0.14));
    c.newPath();
    c.moveTo(hx - mw, my);
    c.curveTo(hx - mw * k, top - oh * 0.15, hx + mw * k, top - oh * 0.15, hx + mw, my);
    c.curveTo(hx + mw * k, bot, hx - mw * k, bot, hx - mw, my);
    c.closePath();
    c.stroke();
  } else {
    final mw = mw0;
    if (softOn) {
      // two soft lips, not just a line
      final up = const {'worried', 'angry', 'dazed', 'blank', 'confused'}.contains(expr);
      c.setSource(LinearGradient(hx, my - r * 0.04, hx, my + r * 0.13)
        ..stopRgba(0, 0.5, 0.2, 0.17, 0.85)
        ..stopRgba(0.45, 0.74, 0.36, 0.31, 0.9)
        ..stopRgba(1, 0.6, 0.28, 0.23, 0.75));
      final b = up ? 0.0 : r * 0.055;
      c.moveTo(hx - mw * 0.86, my + r * 0.01);
      c.curveTo(hx - mw * 0.4, my + b - r * 0.035, hx - mw * 0.15, my + b - r * 0.05, hx, my + b - r * 0.028);
      c.curveTo(hx + mw * 0.15, my + b - r * 0.05, hx + mw * 0.4, my + b - r * 0.035, hx + mw * 0.86, my + r * 0.01);
      c.curveTo(hx + mw * 0.45, my + b + r * 0.085, hx - mw * 0.45, my + b + r * 0.085, hx - mw * 0.86, my + r * 0.01);
      c.closePath();
      c.fill();
      glow(c, hx - r * 0.03, my + b + r * 0.035, r * 0.06, const C3(1, 0.85, 0.8), 0.4);
      glow(c, hx, my + b + r * 0.13, r * 0.13, const C3(0.3, 0.1, 0.06), 0.28);
    } else if (eyeLashes) {
      c.setRgba(0.72, 0.32, 0.3, 0.55);
      ell(c, hx, my + r * 0.075, mw * 0.55, r * 0.045);
      c.fill();
    }
    c.setLineWidth(r * (softOn ? 0.028 : 0.05));
    rgb(c, const C3(0.3, 0.1, 0.08));
    if (expr == 'confused') {
      // small wobbly mouth pushed to one side
      c.moveTo(hx - mw * 0.2, my + r * 0.03);
      c.curveTo(hx + mw * 0.05, my - r * 0.03, hx + mw * 0.3, my + r * 0.06, hx + mw * 0.65, my - r * 0.01);
    } else if (expr == 'blank') {
      c.moveTo(hx - mw * 0.7, my + r * 0.02);
      c.lineTo(hx + mw * 0.7, my + r * 0.02);
    } else if (expr == 'worried' || expr == 'angry' || expr == 'dazed') {
      c.moveTo(hx - mw * 0.8, my + r * 0.03);
      c.curveTo(hx - mw * 0.3, my - r * 0.04, hx + mw * 0.3, my - r * 0.04, hx + mw * 0.8,
          my + r * 0.03);
    } else {
      c.moveTo(hx - mw, my - r * 0.02);
      c.curveTo(hx - mw * 0.4, my + r * 0.1, hx + mw * 0.4, my + r * 0.1, hx + mw, my - r * 0.02);
    }
    c.stroke();
  }
  if (chews) c.restore();
  flatForms = flatWas;
}


/// Hair strands from the parting and a band of shine where the light hits.
void hairSheen(Cx c, double hx, double hy, double r, C3 hairC, {double partY = -0.72}) {
  // strands run along the head, parallel to the hairline, from each temple to the parting
  final light = hairC.r + hairC.g + hairC.b > 1.8;
  if (softOn) {
    final base = partY > -0.94 ? 0.52 : 0.74; // where the hairline meets the parting
    // many fine strands from the parting down to each temple
    final n = r > 60 ? 34 : r > 24 ? 14 : 5;
    c.setLineWidth(r * (n > 20 ? 0.011 : 0.022));
    for (final s in const [-1.0, 1.0]) {
      for (var k = 0; k < n; k++) {
        final v = k / (n - 1), w = _sin(k * 12.9 + s) * 0.5 + 0.5; // v: hairline .. crown
        final tone = light ? 0.55 + 0.45 * w : 0.02 + 0.3 * w * w;
        c.setRgba(tone, tone * (light ? 1 : 0.86), tone * (light ? 0.98 : 0.8), light ? 0.5 : 0.62);
        final y0 = hy - r * (base + (1.1 - base) * v), x1 = hx + s * r * (1.01 + 0.03 * v);
        c.moveTo(hx + s * r * 0.01, y0);
        c.curveTo(hx + s * r * (0.3 + 0.25 * v), y0 - r * 0.03, hx + s * r * (0.82 + 0.22 * v), hy - r * (base - 0.19 + (1.06 - base) * v), x1, hy + r * (0.04 - 0.1 * v));
        c.stroke();
      }
    }
    // the shine: a soft band that follows the head
    void band(double a, double w, double sigma, double x0, double x1) {
      c.cv.save();
      c.cv.transform(c.ctm.m4());
      c.cv.drawPath(
          ui.Path()
            ..moveTo(hx + r * x0, hy - r * 0.52)
            ..cubicTo(hx + r * x0 * 0.72, hy - r * 0.93, hx + r * (x0 + x1) * 0.4, hy - r * 1.0, hx + r * x1, hy - r * 0.9),
          ui.Paint()
            ..style = ui.PaintingStyle.stroke
            ..strokeCap = ui.StrokeCap.round
            ..strokeWidth = r * w
            ..color = ui.Color.fromRGBO(255, 238, 220, a)
            ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, r * sigma));
      c.cv.restore();
    }

    final lit = softLightX < 0 ? 1.0 : -1.0;
    band(light ? 0.5 : 0.26, 0.16, 0.06, -0.82 * lit, -0.02 * lit);
    band(light ? 0.3 : 0.12, 0.1, 0.05, 0.8 * lit, 0.2 * lit);
    // the parting
    c.setLineWidth(r * 0.016);
    c.setRgba(0.45, 0.28, 0.2, light ? 0.5 : 0.7);
    c.moveTo(hx, hy - r * (base - 0.01));
    c.lineTo(hx, hy - r * 1.02);
    c.stroke();
    return;
  }
  c.setLineWidth(r * 0.02);
  for (var k = 1; k < 7; k++) {
    final dy = -k * r * 0.075, sx = 1 - k * 0.035;
    c.setRgba(light ? 0.6 : 0.3, light ? 0.6 : 0.25, light ? 0.6 : 0.23, 0.55 - k * 0.05);
    for (final s in const [-1.0, 1.0]) {
      c.moveTo(hx + s * r * 1.0 * sx, hy + r * 0.05 + dy);
      c.curveTo(hx + s * r * 0.8 * sx, hy - r * 0.6 + dy, hx + s * r * 0.15, hy - r * 0.75 + dy, hx + s * r * 0.02, hy - r * 0.72 + dy);
      c.stroke();
    }
  }
  c.setLineWidth(r * 0.09);
  c.setRgba(1, 1, 1, light ? 0.25 : 0.14);
  c.moveTo(hx - r * 0.78, hy - r * 0.55);
  c.curveTo(hx - r * 0.55, hy - r * 0.88, hx - r * 0.2, hy - r * 0.95, hx + r * 0.05, hy - r * 0.92);
  c.stroke();
}


/// A cloth fold: a dark crease with a lit edge beside it.
void fold(Cx c, double x0, double y0, double cx, double cy, double x1, double y1, double w, {double a = 0.28}) {
  c.setLineWidth(w);
  c.setRgba(0.08, 0.03, 0.01, a);
  c.moveTo(x0, y0);
  c.curveTo(cx, cy, cx, cy, x1, y1);
  c.stroke();
  c.setLineWidth(w * 0.7);
  c.setRgba(1, 0.97, 0.9, a * 0.6);
  c.moveTo(x0 - w * 1.2, y0);
  c.curveTo(cx - w * 1.2, cy, cx - w * 1.2, cy, x1 - w * 1.2, y1);
  c.stroke();
}

void taper(Cx c, double x0, double y0, double x1, double y1, double w0, double w1, C3 k,
    {C3 line = ink, double out = 0}) {
  if (out != 0) taper(c, x0, y0, x1, y1, w0 + out, w1 + out, line);
  final dx = x1 - x0, dy = y1 - y0;
  final L = math.sqrt(dx * dx + dy * dy) + 1e-6;
  final nx = -dy / L, ny = dx / L;
  final flatWas = flatForms;
  if (softLook) {
    if (identical(k, ink)) {
      // the line round a limb: thin and warm (only its size changes)
      final cut = math.min(w0, w1) * 0.05;
      w0 -= cut;
      w1 -= cut;
      rgb(c, const C3(0.36, 0.19, 0.13));
    } else {
      // a round limb: light falls across it, whichever way it points
      final m = c.ctm;
      final gx = m.a * nx + m.c * ny, gy = m.b * nx + m.d * ny, gl = math.sqrt(gx * gx + gy * gy) + 1e-6;
      final d = (gx * softLightX + gy * softLightY) / gl; // +1: the +n side faces the light
      final w = math.max(w0, w1) / 2, mx = (x0 + x1) / 2, my = (y0 + y1) / 2;
      final hi = 0.5 - 0.27 * d;
      C3 q(double f, double red) => C3(k.r * f + red, k.g * f, k.b * f);
      final bright = q(1.14, 0.02), low = q(0.55, 0.05), mid = q(0.95, 0);
      final e0 = 0.5 - 0.5 * d, e1 = 0.5 + 0.5 * d; // how dark each edge is
      C3 edge(double f) => C3(mid.r + (low.r - mid.r) * (0.35 + 0.65 * f), mid.g + (low.g - mid.g) * (0.35 + 0.65 * f), mid.b + (low.b - mid.b) * (0.35 + 0.65 * f));
      final a = edge(e0), b = edge(e1);
      c.setSource(LinearGradient(mx + nx * w, my + ny * w, mx - nx * w, my - ny * w)
        ..stopRgb(0, a.r, a.g, a.b)
        ..stopRgb(hi.clamp(0.12, 0.88), bright.r, bright.g, bright.b)
        ..stopRgb(1, b.r, b.g, b.b));
    }
    flatForms = true;
  } else {
    rgb(c, k);
  }
  c.newPath();
  c.moveTo(x0 + nx * w0 / 2, y0 + ny * w0 / 2);
  c.lineTo(x1 + nx * w1 / 2, y1 + ny * w1 / 2);
  c.lineTo(x1 - nx * w1 / 2, y1 - ny * w1 / 2);
  c.lineTo(x0 - nx * w0 / 2, y0 - ny * w0 / 2);
  c.closePath();
  c.fill();
  c.arc(x0, y0, w0 / 2, 0, 2 * pi);
  c.fill();
  c.arc(x1, y1, w1 / 2, 0, 2 * pi);
  c.fill();
  flatForms = flatWas;
}

/// taper() with a sleeve outline (the `lw=` form in art.py draws no outline).
/// Where the characters' heads were drawn in the last frame (picture
/// coordinates and size). Vertical Shorts use these to aim the camera.
final List<(double, double, double)> focusMarks = [];

/// Lip shape of the line being spoken right now (set by mouthAt).
double mouthWide = 0, mouthRound = 0;

/// Mouth openness last drawn by face(): the moustache lifts with the upper lip.
double _lastMouth = 0;

void markFocus(Cx c, double x, double y, double r) {
  final m = c.ctm;
  focusMarks.add((m.tx(x, y), m.ty(x, y), r * math.sqrt(m.det().abs())));
}

void hand(Cx c, double x, double y, double r, double ang, [C3 k = skin, double thumb = 1, double curl = 0]) {
  // A hand with a palm, four fingers and a thumb. (x, y) = palm centre;
  // at ang 0 the fingers point down. thumb = +1/-1 picks the side of the
  // thumb, curl 0..1 bends the fingers in (a holding hand).
  c.save();
  c.translate(x, y);
  c.rotate(ang);
  final o = r < 40 ? r * 0.16 : 6.4 + (r - 40) * 0.02;
  const fx = [-0.42, -0.14, 0.14, 0.41];
  const fl = [0.62, 0.74, 0.7, 0.52];
  void parts(C3 col, double out) {
    // palm
    rgb(c, softLook && identical(col, ink) ? const C3(0.36, 0.19, 0.13) : col);
    final flatWas = flatForms;
    if (identical(col, ink)) flatForms = true;
    c.moveTo(-r * 0.58 - out, -r * 0.55);
    c.curveTo(-r * 0.66 - out, -r * 0.05, -r * 0.62 - out, r * 0.32 + out, -r * 0.5, r * 0.42 + out);
    c.lineTo(r * 0.5, r * 0.42 + out);
    c.curveTo(r * 0.62 + out, r * 0.32 + out, r * 0.66 + out, -r * 0.05, r * 0.58 + out, -r * 0.55);
    c.curveTo(r * 0.3, -r * 0.7 - out, -r * 0.3, -r * 0.7 - out, -r * 0.58 - out, -r * 0.55);
    c.closePath();
    c.fill();
    flatForms = flatWas;
    for (var i = 0; i < 4; i++) {
      final bent = curl < 0 ? (i == (thumb > 0 ? 3 : 0) ? -0.75 : 1.5) : curl; // curl -1: the first finger points
      final x0 = fx[i] * r, y0 = r * 0.32, L = fl[i] * r * (1 - 0.45 * bent);
      final x1 = x0 * (1 + 0.12 * (1 - bent)), y1 = y0 + L;
      taper(c, x0, y0, x1, y1, r * 0.3 + out * 2, r * 0.25 + out * 2, col);
    }
    final tx0 = thumb * r * 0.5, ty0 = -r * 0.2;
    final tx1 = thumb * r * (0.98 - 0.35 * curl.abs()), ty1 = r * (0.3 + 0.2 * curl.abs());
    taper(c, tx0, ty0, tx1, ty1, r * 0.36 + out * 2, r * 0.27 + out * 2, col);
  }

  parts(ink, o);
  parts(k, 0);
  // knuckle creases between the fingers
  rgb(c, ink, 0.45);
  c.setLineWidth(math.min(r * 0.06, 2.5));
  for (var i = 0; i < 3; i++) {
    final xm = (fx[i] + fx[i + 1]) / 2 * r;
    c.moveTo(xm, r * 0.42);
    c.lineTo(xm * 1.05, r * (0.42 + 0.3 * (1 - 0.5 * curl.abs())));
    c.stroke();
  }
  c.restore();
}

/// The outer ear seen from the front: rim, lobe and the inner curl.
/// s = -1 (left of the face) or +1 (right).
void ear(Cx c, double x, double y, double r, double s, C3 k, C3 kd) {
  final w = r * 0.2, h = r * 0.3;
  c.moveTo(x - s * w * 0.35, y - h * 0.85);
  c.curveTo(x + s * w * 1.3, y - h * 1.15, x + s * w * 1.35, y + h * 0.1, x + s * w * 0.75, y + h * 0.55);
  c.curveTo(x + s * w * 0.5, y + h * 0.95, x + s * w * 0.05, y + h * 1.05, x - s * w * 0.3, y + h * 0.75);
  c.closePath();
  fillStroke(c, k, lw: r * 0.045);
  c.setLineWidth(r * 0.04);
  rgb(c, kd);
  c.moveTo(x + s * w * 0.05, y - h * 0.5);
  c.curveTo(x + s * w * 0.85, y - h * 0.65, x + s * w * 0.85, y + h * 0.15, x + s * w * 0.35, y + h * 0.35);
  c.stroke();
  rgb(c, kd, 0.6);
  ell(c, x + s * w * 0.25, y + h * 0.05, w * 0.22, h * 0.2);
  c.fill();
}

/// The ear in a profile head, opening to the front (+x).
void earSide(Cx c, double x, double y, double r, C3 k, C3 kd) {
  final w = r * 0.2, h = r * 0.3;
  c.moveTo(x + w * 0.3, y - h * 0.8);
  c.curveTo(x - w * 1.2, y - h * 1.15, x - w * 1.3, y + h * 0.2, x - w * 0.6, y + h * 0.6);
  c.curveTo(x - w * 0.3, y + h * 1.0, x + w * 0.2, y + h * 0.95, x + w * 0.35, y + h * 0.6);
  c.curveTo(x + w * 0.5, y + h * 0.1, x + w * 0.5, y - h * 0.4, x + w * 0.3, y - h * 0.8);
  c.closePath();
  fillStroke(c, k, lw: r * 0.045);
  c.setLineWidth(r * 0.045);
  rgb(c, kd);
  c.moveTo(x + w * 0.05, y - h * 0.45);
  c.curveTo(x - w * 0.8, y - h * 0.6, x - w * 0.8, y + h * 0.3, x - w * 0.2, y + h * 0.4);
  c.stroke();
}


/// A soft dark shape that only falls on what is already drawn of this figure.
void castOn(Cx c, double x, double y, double rx, double ry, double a, double sigma) {
  if (!softOn) return;
  c.cv.save();
  c.cv.transform(c.ctm.m4());
  c.cv.drawOval(
      ui.Rect.fromCenter(center: ui.Offset(x, y), width: rx * 2, height: ry * 2),
      ui.Paint()
        ..blendMode = ui.BlendMode.srcATop
        ..color = ui.Color.fromRGBO(46, 12, 10, a)
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, sigma));
  c.cv.restore();
}

/// The hair's shadow on the forehead: a blurred line along the hairline.
void hairShadow(Cx c, double hx, double hy, double r, double top) {
  if (!softOn) return;
  c.save();
  ell(c, hx, hy, r, r * 1.05);
  c.clip();
  c.cv.save();
  c.cv.transform(c.ctm.m4());
  c.cv.drawPath(
      ui.Path()
        ..moveTo(hx - r * 1.02, hy + r * 0.1)
        ..cubicTo(hx - r * 0.8, hy - r * (top - 0.12), hx - r * 0.2, hy - r * top, hx, hy - r * top)
        ..cubicTo(hx + r * 0.2, hy - r * top, hx + r * 0.8, hy - r * (top - 0.12), hx + r * 1.02, hy + r * 0.1),
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = r * 0.16
        ..color = const ui.Color.fromRGBO(52, 16, 8, 0.5)
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, r * 0.06));
  c.cv.restore();
  c.restore();
}

/// Spectacles: a round metal rim, its shadow on the cheek and light on the glass.
void _glasses(Cx c, double hx, double hy, double r, C3 k, double w, double ry) {
  void rims() {
    for (final s in const [-1, 1]) {
      ell(c, hx + s * r * 0.42, hy + r * 0.02, r * 0.3, ry);
      c.stroke();
    }
    c.moveTo(hx - r * 0.12, hy);
    c.lineTo(hx + r * 0.12, hy);
    c.stroke();
  }

  if (softOn) {
    c.save();
    c.translate(r * 0.03, r * 0.05);
    c.setLineWidth(w);
    c.setRgba(0.2, 0.06, 0.03, 0.28);
    rims();
    c.restore();
    for (final s in const [-1, 1]) {
      c.save();
      ell(c, hx + s * r * 0.42, hy + r * 0.02, r * 0.3, ry);
      c.clip();
      for (final (dx, ww, a) in const [(-0.14, 0.09, 0.2), (0.0, 0.035, 0.14)]) {
        c.setRgba(1, 1, 1, a);
        c.moveTo(hx + s * r * 0.42 + r * (dx - ww + 0.14), hy - r * 0.32);
        c.lineTo(hx + s * r * 0.42 + r * (dx + ww + 0.14), hy - r * 0.32);
        c.lineTo(hx + s * r * 0.42 + r * (dx + ww - 0.16), hy + r * 0.34);
        c.lineTo(hx + s * r * 0.42 + r * (dx - ww - 0.16), hy + r * 0.34);
        c.closePath();
        c.fill();
      }
      c.restore();
    }
  }
  final flatWas = flatForms;
  flatForms = true;
  c.setLineWidth(w);
  rgb(c, k);
  rims();
  if (softOn) {
    c.setLineWidth(w * 0.3);
    c.setRgba(1, 1, 1, 0.45);
    for (final s in const [-1, 1]) {
      c.arc(hx + s * r * 0.42, hy + r * 0.02, r * 0.3, pi * 1.05, pi * 1.6);
      c.stroke();
    }
  }
  flatForms = flatWas;
}

/// The crossing strands of a plait, drawn over its thick line.
void _plait(Cx c, List<double> b, double w, C3 k) {
  if (!softOn) return;
  (double, double) at(double t) {
    final q = 1 - t;
    double f(int i) => q * q * q * b[i] + 3 * q * q * t * b[i + 2] + 3 * q * t * t * b[i + 4] + t * t * t * b[i + 6];
    return (f(0), f(1));
  }

  const n = 11;
  c.setLineCap(ui.StrokeCap.round);
  for (var i = 0; i < n; i++) {
    final (x0, y0) = at((i + 0.1) / n);
    final (x1, y1) = at((i + 0.95) / n);
    for (final s in const [-1.0, 1.0]) {
      c.setLineWidth(w * 0.07);
      c.setRgba(0.01, 0, 0, 0.75);
      c.moveTo(x0 + s * w * 0.46, y0);
      c.curveTo(x0 + s * w * 0.4, y0 + (y1 - y0) * 0.6, x1 + s * w * 0.15, y1, x1, y1);
      c.stroke();
      c.setLineWidth(w * 0.045);
      c.setRgba(0.62, 0.52, 0.46, 0.3);
      c.moveTo(x0 + s * w * 0.32, y0);
      c.curveTo(x0 + s * w * 0.28, y0 + (y1 - y0) * 0.4, x1 + s * w * 0.1, y1 - (y1 - y0) * 0.25, x1, y1 - (y1 - y0) * 0.22);
      c.stroke();
    }
  }
}

/// How a character looks. The four Episode 1 characters are presets, so they
/// are drawn exactly as before; new characters pick a body and colours.
class CharLook {
  final String body; // 'malli' girl | 'bala' boy | 'grandma' old woman | 'murugan' man
  final C3 skin, skinD, hair, top, bottom, sleeve, accent, accent2, jewel, glassCol;
  final (C3, C3)? side; // clothes in side/back views (default: top, bottom)
  final bool glasses, bindi, moustache, stick;
  // Face and hair for new characters ('' = the body's own Episode 1 style).
  final String hairStyle; // girl: braids|ponytail|bob|buns  boy: spiky|neat  man: balding|full
  final String faceShape; // round|oval|wide
  final String eyes; // normal|big|small|almond
  final String brows; // normal|thick
  final bool flower, earrings, dimples;
  /// Not a person: an alien, a bird, an animal... drawn by creature.dart.
  final CreatureLook? creature;
  const CharLook({
    required this.body,
    this.skin = const C3(0.66, 0.45, 0.32),
    this.skinD = const C3(0.52, 0.33, 0.23),
    this.hair = const C3(0.08, 0.06, 0.06),
    required this.top,
    required this.bottom,
    required this.sleeve,
    required this.accent,
    this.accent2 = const C3(1, 0.85, 0.1),
    this.jewel = const C3(0.95, 0.75, 0.25),
    this.glassCol = const C3(0.15, 0.12, 0.1),
    this.side,
    this.glasses = false,
    this.bindi = false,
    this.moustache = false,
    this.stick = false,
    this.hairStyle = '',
    this.faceShape = 'round',
    this.eyes = 'normal',
    this.brows = 'normal',
    this.flower = false,
    this.earrings = false,
    this.dimples = false,
    this.creature,
  });

  /// A creature as a look, so every scene can use it like a person.
  factory CharLook.ofCreature(CreatureLook k) => CharLook(
      body: 'murugan', skin: k.body, skinD: k.body * 0.79, hair: k.body, top: k.body, bottom: k.body,
      sleeve: k.body, accent: k.accent, creature: k);

  (C3, C3) get sideCloth => side ?? (top, bottom);

  static const malli = CharLook(
      body: 'malli', top: C3(0.98, 0.75, 0.2), bottom: C3(0.93, 0.68, 0.12), sleeve: C3(0.93, 0.68, 0.12),
      accent: C3(0.75, 0.2, 0.15), side: (C3(0.95, 0.7, 0.14), C3(0.93, 0.68, 0.12)), bindi: true);
  static const bala = CharLook(
      body: 'bala', top: C3(0.25, 0.62, 0.3), bottom: C3(0.45, 0.3, 0.18), sleeve: C3(0.25, 0.62, 0.3),
      accent: C3(0.85, 0.95, 0.8), glasses: true);
  static const grandma = CharLook(
      body: 'grandma', hair: C3(0.92, 0.92, 0.9), top: C3(0.55, 0.08, 0.14), bottom: C3(0.55, 0.08, 0.14),
      sleeve: C3(0.62, 0.1, 0.18), accent: C3(0.62, 0.1, 0.18), accent2: C3(0.85, 0.65, 0.2),
      glassCol: C3(0.75, 0.75, 0.78), side: (C3(0.62, 0.1, 0.18), C3(0.55, 0.08, 0.14)),
      glasses: true, bindi: true, stick: true);
  static const murugan = CharLook(
      body: 'murugan', hair: C3(0.15, 0.13, 0.12), top: C3(0.99, 0.99, 0.97), bottom: C3(0.95, 0.95, 0.92),
      sleeve: C3(0.97, 0.97, 0.95), accent: C3(0.95, 0.5, 0.1), side: (C3(0.97, 0.97, 0.95), C3(0.95, 0.95, 0.92)),
      moustache: true);
  static CharLook preset(String who) => switch (who) {
        'bala' => bala,
        'grandma' => grandma,
        'murugan' => murugan,
        _ => malli,
      };
}

const cloth = {
  'malli': (C3(0.95, 0.7, 0.14), C3(0.93, 0.68, 0.12)),
  'bala': (C3(0.25, 0.62, 0.3), C3(0.45, 0.3, 0.18)),
  'grandma': (C3(0.62, 0.1, 0.18), C3(0.55, 0.08, 0.14)),
  'murugan': (C3(0.97, 0.97, 0.95), C3(0.95, 0.95, 0.92)),
};

/// Light and shade on a whole figure: drawn into its own layer, then a
/// light from the upper left brightens one side, the other side and the feet
/// fall into shadow, and a soft contact shadow sits on the ground.
bool shadeFigures = true;

/// Where the last drawn standing figure's hands ended up (left -1, right 1),
/// so a scene can put a ladle, a book or a snack in them. Shoulders too.
final Map<int, (double, double)> handPos = {}, shoulderPos = {};

/// Where the last drawn standing figure's mouth and head are.
(double, double) mouthPos = (0, 0), headPos = (0, 0);

/// How the next figures hold themselves; use [posed], which puts it back.
/// [bodyBend]: the back bends at the hips (radians) while the feet stay put.
/// [bodyCrouch]: 0..1, the knees give. [headTilt]: radians, to the side.
/// [headPitch]: -1 (chin up) .. 1 (looking down). [footUp]: how high a foot is
/// lifted, in hundredths of the height (left -1, right 1).
double bodyBend = 0, bodyCrouch = 0, headTilt = 0, headPitch = 0;
Map<int, double> footUp = const {};

/// How far a lifted foot goes out to its side for each unit it is lifted (a kick: 1).
double footOut = 0.15;

void posed(void Function() draw, {double bend = 0, double crouch = 0, double tilt = 0, double pitch = 0, Map<int, double> feet = const {}}) {
  final was = (bodyBend, bodyCrouch, headTilt, headPitch, footUp);
  bodyBend = bend;
  bodyCrouch = crouch;
  headTilt = tilt;
  headPitch = pitch;
  footUp = feet;
  try {
    draw();
  } finally {
    bodyBend = was.$1;
    bodyCrouch = was.$2;
    headTilt = was.$3;
    headPitch = was.$4;
    footUp = was.$5;
  }
}

/// The back bends a little at each of a few places above the hips, like a spine:
/// how far each bends, seen from the hips (hundredths of the height, up).
const _spine = [-1.0, 1.0, 3.0, 5.0, 7.0, 9.0, 11.0];

/// Where the hips' own frame is carried when the back bends by [bend] radians.
(double, double) _spineShift(double bend) {
  var x = 0.0, y = 0.0, a = 0.0;
  for (final up in _spine) {
    // the joint, as it is carried so far
    final jx = x + up * _sin(a), jy = y - up * _cos(a);
    a += bend / _spine.length;
    x = jx - up * _sin(a);
    y = jy + up * _cos(a);
  }
  return (x, y);
}

/// A point of the body ([dx], [dy] from the feet, y down, in hundredths of the
/// height) when the back bends by [bend] at hips [hip] high.
(double, double) bentPoint(double dx, double dy, double bend, {double hip = 35}) {
  final up = -dy - hip;
  if (up <= 1 || bend == 0) return (dx, dy);
  final (ox, oy) = _spineShift(bend);
  return (ox + dx * _cos(bend) + up * _sin(bend), -hip + oy + dx * _sin(bend) - up * _cos(bend));
}

/// A real arm from the shoulder to the hand: two bones of one length, so it
/// never stretches like rubber; the elbow drops, or points outwards.
void naturalArm(Cx c, int side, double sx, double sy, double tx, double ty, double u, C3 skin, C3 sleeve, {double wide = 1, double grip = 0, double? aim}) {
  final dx = tx - sx, dy = ty - sy, d = math.max(0.01, math.sqrt(dx * dx + dy * dy));
  final l = math.max(11.2 * u, d / 1.985);
  final h = math.sqrt(math.max(0, l * l - d * d / 4));
  // which way the elbow goes; straight on through the middle (bent towards us)
  var nx = -dy / d, ny = dx / d;
  final way = 0.55 * side * nx + ny;
  if (way < 0) {
    nx = -nx;
    ny = -ny;
  }
  final b = h * math.min(1.0, way.abs() * 1.7);
  final ex = (sx + tx) / 2 + nx * b, ey = (sy + ty) / 2 + ny * b;
  if (softLook) {
    taper(c, sx, sy, ex, ey, 6.2 * u * wide + 1.1 * u, 5.1 * u + 1.1 * u, ink);
    taper(c, ex, ey, tx, ty, 5.1 * u + 1.1 * u, 4 * u + 1.1 * u, ink);
  }
  taper(c, sx, sy, ex, ey, 6.2 * u * wide, 5.1 * u, skin);
  taper(c, ex, ey, tx, ty, 5.1 * u, 4 * u, skin);
  taper(c, sx, sy, sx + (ex - sx) * 0.68, sy + (ey - sy) * 0.68, 8 * u * wide, 6.6 * u * wide, sleeve);
  hand(c, tx, ty + 0.6 * u, 3 * u, aim ?? math.atan2(ty - ey, tx - ex) - pi / 2, skin, -side.toDouble(), grip);
}

/// The light of the place, set by the scene: people take its colour and throw
/// their shadow on the ground. Null = plain studio light (pictures, previews).
SceneLight? figureLight;

/// Off while someone jumps, sits or lies (their feet are not on the ground).
bool figureShadow = true;

/// A colour as it looks in the air of the place (for arms drawn on top of a figure).
C3 inAir(C3 k) {
  final l = figureLight;
  if (l == null || l.tint == 0) return k;
  final t = l.tint * 0.62, a = l.ambient;
  return C3(k.r + (a.r - k.r) * t, k.g + (a.g - k.g) * t, k.b + (a.b - k.b) * t);
}

void _groundShadow(Cx c, double x, double y, double h, SceneLight l) {
  c.save();
  c.cv.save();
  c.cv.transform(c.ctm.m4());
  c.cv.translate(x, y);
  // the body as a few soft shapes, laid on the ground away from the light
  c.cv.save();
  c.cv.transform(Aff(1, 0, l.dx * l.shadowLength, 0.24, 0, 0).m4());
  final p = ui.Paint()
    ..color = ui.Color.fromRGBO(14, 6, 14, l.shadow * 0.85)
    ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, h * 0.022);
  final body = ui.Path()
    ..addOval(ui.Rect.fromCenter(center: ui.Offset(0, -h * 0.78), width: h * 0.3, height: h * 0.32))
    ..addRRect(ui.RRect.fromRectAndRadius(ui.Rect.fromLTWH(-h * 0.13, -h * 0.64, h * 0.26, h * 0.4), ui.Radius.circular(h * 0.08)))
    ..addRect(ui.Rect.fromLTWH(-h * 0.1, -h * 0.3, h * 0.08, h * 0.3))
    ..addRect(ui.Rect.fromLTWH(h * 0.02, -h * 0.3, h * 0.08, h * 0.3));
  c.cv.drawPath(body, p);
  c.cv.restore();
  c.cv.drawOval(
      ui.Rect.fromCenter(center: ui.Offset(0, h * 0.004), width: h * 0.36, height: h * 0.05),
      ui.Paint()
        ..color = ui.Color.fromRGBO(14, 6, 12, math.min(0.8, l.shadow * 1.5))
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, h * 0.012));
  c.cv.restore();
  c.restore();
}

void _shadeLayer(Cx c, double x, double y, double h, double flip, void Function() draw) {
  if (!shadeFigures) return draw();
  final light = figureLight;
  if (light != null && figureShadow && h < 480) _groundShadow(c, x, y, h, light);
  final m = c.ctm;
  // all four corners: a leaning or lying figure is wider than its feet and head
  var x0 = double.infinity, y0 = double.infinity, x1 = -double.infinity, y1 = -double.infinity;
  for (final (px, py) in [(x - h * 0.5, y - h * 1.02), (x + h * 0.5, y - h * 1.02), (x - h * 0.5, y + h * 0.02), (x + h * 0.5, y + h * 0.02)]) {
    final qx = m.tx(px, py), qy = m.ty(px, py);
    x0 = math.min(x0, qx);
    x1 = math.max(x1, qx);
    y0 = math.min(y0, qy);
    y1 = math.max(y1, qy);
  }
  final r = ui.Rect.fromLTRB(x0, y0, x1, y1);
  c.cv.saveLayer(r.inflate(4), ui.Paint());
  final lx = softLightX;
  if (light != null && light.dx > 0) softLightX = lx.abs();
  softDepth++;
  try {
    draw();
  } finally {
    softDepth--;
    softLightX = lx;
  }
  // side light (light comes from the left of the screen)
  c.cv.drawRect(
      r,
      ui.Paint()
        ..blendMode = ui.BlendMode.srcATop
        ..shader = ui.Gradient.linear(r.centerLeft, r.centerRight, const [
          ui.Color(0x2EFFF4DC),
          ui.Color(0x00FFFFFF),
          ui.Color(0x00000000),
          ui.Color(0x4A1E0C04),
        ], const [0.0, 0.38, 0.55, 1.0]));
  // top warm light, darker towards the feet (ambient occlusion)
  c.cv.drawRect(
      r,
      ui.Paint()
        ..blendMode = ui.BlendMode.srcATop
        ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, const [
          ui.Color(0x14FFE6B4),
          ui.Color(0x00000000),
          ui.Color(0x00000000),
          ui.Color(0x38140803),
        ], const [0.0, 0.3, 0.7, 1.0]));
  if (light != null) {
    // the air of the place: its shade over everyone, its light on the side it comes from
    final right = light.dx > 0;
    if (light.tint > 0) {
      c.cv.drawRect(r, ui.Paint()
        ..blendMode = ui.BlendMode.srcATop
        ..color = col(light.ambient.r, light.ambient.g, light.ambient.b, light.tint * 0.62));
    }
    final a = 0.1 + light.tint * 0.5, k = light.color;
    c.cv.drawRect(r, ui.Paint()
      ..blendMode = ui.BlendMode.srcATop
      ..shader = ui.Gradient.linear(right ? r.centerRight : r.centerLeft, right ? r.centerLeft : r.centerRight,
          [col(k.r, k.g, k.b, a), col(k.r, k.g, k.b, a * 0.3), col(k.r, k.g, k.b, 0)], const [0.12, 0.42, 0.62]));
  }
  c.cv.restore();
}

/// The soft light on a figure, for drawings outside this file.
void shadeFigure(Cx c, double x, double y, double h, void Function() draw) => _shadeLayer(c, x, y, h, 1, draw);

void person(Cx c, String who, double x, double y, double h,
    {CharLook? charLook, double t = 0,
    double mouth = 0,
    double blink = 0,
    String expr = 'smile',
    String pose = 'stand',
    double walk = 0.0,
    Look look = (0, 0),
    Map<int, double>? arm,
    double seedr = 0,
    double flip = 1,
    bool stick = true,
    bool back = false,
    double turn = 0}) {
  final cr = charLook?.creature;
  if (cr != null) {
    drawCreature(c, cr, x, y, h,
        t: t, mouth: mouth, blink: blink, expr: expr, look: look, arm: arm, flip: flip, turn: turn);
    return;
  }
  final lb = (charLook ?? CharLook.preset(who)).body;
  faceTurn = turn * flip;
  eyeLashes = lb == 'malli' || lb == 'grandma';
  _shadeLayer(c, x, y, h, flip, () => _personRaw(c, who, x, y, h,
      charLook: charLook, t: t, mouth: mouth, blink: blink, expr: expr, pose: pose, walk: walk, look: look,
      arm: arm, seedr: seedr, flip: flip, stick: stick, back: back));
  faceTurn = 0;
  _turnDx = 0;
}

void _personRaw(Cx c, String who, double x, double y, double h,
    {CharLook? charLook, double t = 0,
    double mouth = 0,
    double blink = 0,
    String expr = 'smile',
    String pose = 'stand',
    double walk = 0.0,
    Look look = (0, 0),
    Map<int, double>? arm,
    double seedr = 0,
    double flip = 1,
    bool stick = true,
    bool back = false}) {
  final lk = charLook ?? CharLook.preset(who);
  final body = lk.body;
  final u = h / 100.0, lw = u * 0.7;
  c.save();
  c.translate(x, y);
  c.scale(flip, 1);
  c.translate(-x, -y);
  final chub = body == 'bala' ? 1.3 : 1.0;
  var hx = x, hy = y - 77 * u;
  final r = 14 * u * (body == 'bala' ? 1.06 : 1.0);
  markFocus(c, hx, hy, r);
  final breathe = _sin(t * 2.2) * 0.6 * u;
  final kneel = pose == 'kneel';
  if (kneel) hy += 30 * u;
  hy += breathe;
  // the pose: back, knees and head move by themselves, the feet stay
  final low = kneel ? 0.0 : bodyCrouch.clamp(0.0, 1.5) * 11 * u;
  final bend = bodyBend * flip, bendY = y - (kneel ? 6 : 35) * u + low;
  hy += low + headPitch * 1.7 * u;
  final neckY = hy + r * 1.05;
  // nobody holds his head like a statue: it sways a little, and moves with the voice
  final tilt = back ? 0.0 : headTilt * flip - bend * 0.45 + 0.022 * _sin(t * 0.83 + x * 0.013) + 0.012 * _sin(t * 1.9 + x * 0.007) + math.min(mouth, 0.7) * 0.035 * _sin(t * 5.1);
  final (bendOx, bendOy) = _spineShift(bend);
  void turnBody() {
    c.translate(x + bendOx * u, bendY + bendOy * u);
    c.rotate(bend);
    c.translate(-x, -bendY);
  }

  void turnHead() {
    c.translate(hx, neckY);
    c.rotate(tilt);
    c.translate(-hx, -neckY);
  }

  (double, double) out(double px, double py, [bool head = false]) {
    if (head) {
      final dx = px - hx, dy = py - neckY;
      px = hx + dx * _cos(tilt) - dy * _sin(tilt);
      py = neckY + dx * _sin(tilt) + dy * _cos(tilt);
    }
    final dx = px - x, dy = py - bendY;
    return (x + flip * (bendOx * u + dx * _cos(bend) - dy * _sin(bend)), bendY + bendOy * u + dx * _sin(bend) + dy * _cos(bend));
  }

  headPos = out(hx, hy, true);
  mouthPos = out(hx + faceTurn.clamp(-1.0, 1.0) * r * 0.2, hy + r * (0.52 + 0.13 * headPitch), true);
  c.save();
  turnBody();
  turnHead();
  final hs = lk.hairStyle.isEmpty ? (const {'malli': 'braids', 'bala': 'spiky', 'murugan': 'balding'}[body] ?? '') : lk.hairStyle;
  final fw = const {'oval': 0.92, 'wide': 1.08}[lk.faceShape] ?? 1.0;
  final fh = const {'oval': 1.1, 'wide': 0.95}[lk.faceShape] ?? 1.0;
  // ---- back lk.hair
  if (body == 'malli' && !back && hs == 'bob') {
    rgb(c, lk.hair);
    ell(c, hx, hy + r * 0.12, r * 1.16 * fw, r * 1.12 * fh);
    c.fill();
  } else if (body == 'malli' && !back && hs == 'ponytail') {
    c.setLineWidth(r * 0.42);
    rgb(c, lk.hair);
    c.setLineCap(ui.StrokeCap.round);
    final sw = _sin(t * 3) * u * 1.5;
    c.moveTo(hx + r * 0.55 * fw, hy - r * 0.75);
    c.curveTo(hx + r * 1.35 * fw, hy - r * 0.4, hx + r * 1.25 * fw + sw, hy + r * 1.1,
        hx + r * 1.05 * fw + sw, hy + r * 2.0);
    c.stroke();
    rgb(c, lk.accent2);
    ell(c, hx + r * 0.98 * fw, hy - r * 0.6, r * 0.2, r * 0.14);
    c.fill();
  } else if (body == 'malli' && hs == 'buns') {
    rgb(c, lk.hair);
    for (final s in const [-1, 1]) {
      ell(c, hx + s * r * 0.62 * fw, hy - r * 0.92 * fh, r * 0.34, r * 0.32);
      c.fill();
    }
  } else if (body == 'malli' && hs == 'braids' && !back) {
    for (final s in const [-1, 1]) {
      final bx = hx + s * r * 0.85;
      c.setLineWidth(r * 0.36);
      rgb(c, lk.hair);
      c.setLineCap(ui.StrokeCap.round);
      final sw = _sin(t * 3 + s) * u * 1.5;
      c.moveTo(bx, hy);
      c.curveTo(bx + s * r * 0.35, hy + r * 1.2, bx + s * r * 0.15 + sw, hy + r * 2.2,
          bx + s * r * 0.2 + sw, hy + r * 2.9);
      c.stroke();
      _plait(c, [bx, hy, bx + s * r * 0.35, hy + r * 1.2, bx + s * r * 0.15 + sw, hy + r * 2.2, bx + s * r * 0.2 + sw, hy + r * 2.9], r * 0.36, lk.hair);
      rgb(c, lk.accent2);
      ell(c, bx + s * r * 0.2 + sw, hy + r * 2.95, r * 0.2, r * 0.13);
      c.fill();
    }
  }
  if (body == 'grandma') {
    rgb(c, lk.hair);
    ell(c, hx, hy - r * 0.95, r * 0.42, r * 0.33);
    c.fill();
    // outline: grey around white hair, near-black around dark hair (Valli)
    rgb(c, lk.hair.r + lk.hair.g + lk.hair.b > 1.8 ? const C3(0.6, 0.6, 0.6) : const C3(0.02, 0.01, 0.01));
    c.setLineWidth(lw);
    ell(c, hx, hy - r * 0.95, r * 0.42, r * 0.33);
    c.stroke();
  }
  c.restore();
  // ---- legs
  final hipy = y - 35 * u + low, ph = walk * 2 * pi;
  final legw = 6.5 * u * chub;
  if (kneel) {
    rgb(c, lk.skinD);
    ell(c, x - 9 * u, y - 2 * u, 6 * u, 3 * u);
    c.fill();
    ell(c, x + 9 * u, y - 2 * u, 6 * u, 3 * u);
    c.fill();
  } else {
    for (final (s, phase) in const [(-1, 0.0), (1, pi)]) {
      final sw = _sin(ph + phase) * (walk != 0 ? 12 * u : 0);
      final up = (footUp[s] ?? 0) * u;
      final hipx = x + s * 4.5 * u * chub, ax = x + s * 4.5 * u + sw + s * up * footOut, ay = y - 3 * u - up;
      // the knee: where two bones of one length must meet
      final ld = math.sqrt((ax - hipx) * (ax - hipx) + (ay - hipy) * (ay - hipy)), bone = 16.05 * u;
      final kx = (hipx + ax) / 2 + math.sqrt(math.max(0, bone * bone - ld * ld / 4)) * (body == 'grandma' || body == 'murugan' ? 0.15 * s : s * 0.34 * (1 - faceTurn.abs().clamp(0.0, 0.9)) + (0.62 + 0.08 * s) * flip * faceTurn.clamp(-1.0, 1.0)), ky = (hipy + ay) / 2;
      if (softLook) {
        // the line round the whole leg first, so the knee has no seam
        taper(c, hipx, hipy, kx, ky, legw * 1.1 + 1.3 * u, legw * 0.85 + 1.3 * u, ink);
        taper(c, kx, ky, ax, ay, legw * 0.85 + 1.3 * u, legw * 0.65 + 1.3 * u, ink);
      }
      final edge = softLook ? 0.0 : 1.3 * u;
      taper(c, hipx, hipy, kx, ky, legw * 1.1, legw * 0.85, lk.skin, out: edge);
      taper(c, kx, ky, ax, ay, legw * 0.85, legw * 0.65, lk.skin, out: edge);
      rgb(c, lk.skin);
      c.save();
      c.translate(ax + s * 1.5 * u, ay + 1.5 * u);
      if (up > 0) c.rotate(s * 0.02 * up / u);
      c.moveTo(-4 * u, 0);
      c.curveTo(-4 * u, -3 * u, 4 * u, -3 * u, 4.5 * u, 0.5 * u);
      c.curveTo(2 * u, 2 * u, -2 * u, 2 * u, -4 * u, 0);
      c.closePath();
      c.fillPreserve();
      rgb(c, ink);
      c.setLineWidth(0.6 * u);
      c.stroke();
      c.restore();
      if (body == 'malli' && s == -1) {
        rgb(c, lk.jewel);
        c.setLineWidth(1.3 * u);
        ell(c, ax, ay - 2 * u, 3.6 * u, 1.2 * u);
        c.stroke();
      }
    }
  }
  // ---- body
  final shy = y - 62 * u + (kneel ? 30 * u : 0) + breathe + low;
  double tw = 10 * u;
  void bodyShape() {
  softWeave = true;
  if (body == 'malli') {
    final hem = shy + 31 * u + (!kneel ? 0 : -6 * u);
    final fl = _sin(t * 2.5) * 0.8 * u;
    c.moveTo(hx - 10 * u, shy + 12 * u);
    c.lineTo(hx + 10 * u, shy + 12 * u);
    c.curveTo(hx + 13 * u, shy + 20 * u, hx + 17 * u + fl, hem - 4 * u, hx + 18 * u + fl, hem);
    c.curveTo(hx + 8 * u, hem + 3 * u, hx - 8 * u, hem + 3 * u, hx - 18 * u + fl, hem);
    c.curveTo(hx - 17 * u + fl, hem - 4 * u, hx - 13 * u, shy + 20 * u, hx - 10 * u, shy + 12 * u);
    c.closePath();
    fillStroke(c, lk.bottom, lw: lw);
    for (final k in const [-12.0, -6.0, 0.0, 6.0, 12.0]) {
      fold(c, hx + k * 0.55 * u, shy + 15 * u, hx + k * 0.8 * u, shy + 22 * u, hx + k * 1.1 * u + fl, hem - 1 * u, 0.7 * u);
    }
    c.setSource(shadeGrad(hx, shy, hx, shy + 14 * u, lk.top));
    c.moveTo(hx - 9 * u, shy);
    c.curveTo(hx - 3 * u, shy - 1.5 * u, hx + 3 * u, shy - 1.5 * u, hx + 9 * u, shy);
    c.curveTo(hx + 11.5 * u, shy + 5 * u, hx + 11.5 * u, shy + 10 * u, hx + 11 * u, shy + 14 * u);
    c.lineTo(hx - 11 * u, shy + 14 * u);
    c.curveTo(hx - 11.5 * u, shy + 10 * u, hx - 11.5 * u, shy + 5 * u, hx - 9 * u, shy);
    c.closePath();
    c.fillPreserve();
    rgb(c, ink);
    c.setLineWidth(lw);
    c.stroke();
    c.setLineWidth(2.2 * u);
    rgb(c, lk.accent);
    c.moveTo(hx - 17.5 * u + fl, hem - 1.5 * u);
    c.curveTo(hx - 8 * u, hem + 1.5 * u, hx + 8 * u, hem + 1.5 * u, hx + 17.5 * u + fl, hem - 1.5 * u);
    c.stroke();
    tw = 10 * u;
  } else if (body == 'bala') {
    void bodyPath() {
      c.moveTo(hx - 12 * u, shy);
      c.curveTo(hx - 18 * u, shy + 10 * u, hx - 18 * u, shy + 22 * u, hx - 14 * u, shy + 27 * u);
      c.lineTo(hx + 14 * u, shy + 27 * u);
      c.curveTo(hx + 18 * u, shy + 22 * u, hx + 18 * u, shy + 10 * u, hx + 12 * u, shy);
      c.closePath();
    }

    c.setSource(shadeGrad(hx - 16 * u, shy, hx + 16 * u, shy, lk.top, 0.8));
    bodyPath();
    c.fillPreserve();
    rgb(c, ink);
    c.setLineWidth(lw);
    c.stroke();
    c.save();
    bodyPath();
    c.clip();
    rgb(c, lk.accent);
    for (var k = 0; k < 5; k++) {
      c.rectangle(hx - 20 * u, shy + 4 * u + k * 5 * u, 40 * u, 1.8 * u);
      c.fill();
    }
    c.restore();
    rgb(c, lk.bottom);
    c.rectangle(hx - 14 * u, shy + 26 * u, 28 * u, 9 * u);
    fillStroke(c, lk.bottom, lw: lw);
    tw = 12 * u;
  } else if (body == 'grandma') {
    c.setSource(shadeGrad(hx - 14 * u, shy, hx + 14 * u, shy, lk.top, 0.75));
    c.moveTo(hx - 10 * u, shy);
    c.curveTo(hx - 3 * u, shy - 1.5 * u, hx + 3 * u, shy - 1.5 * u, hx + 10 * u, shy);
    c.curveTo(hx + 14 * u, shy + 12 * u, hx + 13 * u, y - 20 * u, hx + 15 * u, y - 2 * u);
    c.curveTo(hx + 5 * u, y, hx - 5 * u, y, hx - 15 * u, y - 2 * u);
    c.curveTo(hx - 13 * u, y - 20 * u, hx - 14 * u, shy + 12 * u, hx - 10 * u, shy);
    c.closePath();
    c.fillPreserve();
    rgb(c, ink);
    c.setLineWidth(lw);
    c.stroke();
    // saree pleats fanning from the waist to the hem, and a waist tuck
    for (final k in const [-4.0, -1.5, 1.0, 3.5, 6.0]) {
      fold(c, hx + k * u, y - 30 * u, hx + k * 1.3 * u, y - 16 * u, hx + k * 1.7 * u, y - 3 * u, 0.8 * u, a: 0.3);
    }
    fold(c, hx - 12 * u, shy + 20 * u, hx, shy + 23 * u, hx + 12 * u, shy + 20 * u, 0.8 * u, a: 0.22);
    rgb(c, lk.accent2);
    c.rectangle(hx - 15 * u, y - 6 * u, 30 * u, 2.5 * u);
    c.fill();
    c.setLineWidth(7 * u);
    rgb(c, lk.accent);
    c.moveTo(hx - 11 * u, shy + 2 * u);
    c.lineTo(hx + 9 * u, shy + 22 * u);
    c.stroke();
    c.setLineWidth(1.4 * u);
    rgb(c, lk.accent2);
    c.moveTo(hx - 13 * u, shy + 5 * u);
    c.lineTo(hx + 7 * u, shy + 25 * u);
    c.stroke();
    tw = 10 * u;
  } else if (body == 'murugan') {
    rgb(c, lk.bottom);
    c.moveTo(hx - 13 * u, shy + 27 * u);
    c.lineTo(hx + 13 * u, shy + 27 * u);
    c.lineTo(hx + 12 * u, y - 2 * u);
    c.lineTo(hx - 12 * u, y - 2 * u);
    c.closePath();
    fillStroke(c, lk.bottom, lw: lw);
    // veshti: front overlap fold and soft vertical folds
    fold(c, hx + 2 * u, shy + 28 * u, hx + 3 * u, y - 18 * u, hx + 5 * u, y - 3 * u, 0.9 * u, a: 0.3);
    for (final k in const [-8.0, -4.0, 8.0]) {
      fold(c, hx + k * u, shy + 30 * u, hx + k * 1.05 * u, y - 16 * u, hx + k * 1.1 * u, y - 4 * u, 0.6 * u, a: 0.18);
    }
    c.setSource(shadeGrad(hx - 14 * u, shy, hx + 14 * u, shy, lk.top, 0.85));
    c.moveTo(hx - 12 * u, shy);
    c.curveTo(hx - 4 * u, shy - 1.5 * u, hx + 4 * u, shy - 1.5 * u, hx + 12 * u, shy);
    c.curveTo(hx + 15 * u, shy + 8 * u, hx + 15 * u, shy + 20 * u, hx + 14 * u, shy + 28 * u);
    c.curveTo(hx + 5 * u, shy + 29.5 * u, hx - 5 * u, shy + 29.5 * u, hx - 14 * u, shy + 28 * u);
    c.curveTo(hx - 15 * u, shy + 20 * u, hx - 15 * u, shy + 8 * u, hx - 12 * u, shy);
    c.closePath();
    c.fillPreserve();
    rgb(c, ink);
    c.setLineWidth(lw);
    c.stroke();
    rgb(c, const C3(0.6, 0.6, 0.6));
    for (var k = 0; k < 4; k++) {
      ell(c, hx, shy + 5 * u + k * 6 * u, 0.9 * u, 0.9 * u);
      c.fill();
    }
    c.setLineWidth(5 * u);
    rgb(c, lk.accent);
    c.moveTo(hx + 8 * u, shy - 1 * u);
    c.curveTo(hx + 14 * u, shy + 6 * u, hx + 15 * u, shy + 16 * u, hx + 14 * u, shy + 24 * u);
    c.stroke();
    tw = 11 * u;
  }
  softWeave = false;
  }

  if (bend.abs() < 0.013) {
    bodyShape();
  } else {
    // the cloth below the hips hangs down; above them slice by slice the back bends
    final joints = bend.abs() < 0.1 ? 1 : _spine.length;
    c.save();
    for (var i = 0; i <= joints; i++) {
      final from = i == 0 ? -90.0 : _spine[i - 1], to = i == joints ? 90.0 : _spine[i];
      if (i > 0) {
        final jy = bendY - (joints == 1 ? 0 : from) * u;
        c.translate(x, jy);
        c.rotate(bend / joints);
        c.translate(-x, -jy);
      }
      c.save();
      c.rectangle(x - 60 * u, bendY - to * u, 120 * u, (to - from) * u + (i == 0 ? 0 : 0.8 + 15 * _sin(bend / joints).abs()) * u);
      c.clip();
      bodyShape();
      c.restore();
    }
    c.restore();
  }
  c.save(); // all that follows bends with the back
  turnBody();
  // ---- arms
  final a = arm ?? const <int, double>{};
  for (final s in const [-1, 1]) {
    final sx = hx + s * tw * 0.95, sy = shy + 3 * u;
    final ang = a[s] ?? (walk == 0 ? 0.15 : 0.15 + _sin(ph + (s == 1 ? pi : 0)) * 0.5);
    shoulderPos[s] = out(sx, sy);
    if (ang.isNaN) continue; // the caller draws this arm itself (hugs)
    // hanging arms swing a little with the breath
    final a2 = ang + (walk == 0 ? 0.03 * _sin(t * 1.3 + s) : 0), reach = 21.2 * u * (1 - 0.07 * _sin(a2).abs());
    final ex = sx + s * _sin(a2) * reach, ey = sy + _cos(a2) * reach;
    naturalArm(c, s, sx, sy, ex, ey, u, lk.skin, lk.sleeve, wide: chub);
    handPos[s] = out(ex, ey + 1 * u);
    if (lk.stick && s == 1 && stick) {
      c.setLineWidth(2.4 * u);
      rgb(c, const C3(0.45, 0.28, 0.12));
      c.moveTo(ex, ey - 6 * u);
      c.lineTo(ex + 2 * u, y);
      c.stroke();
    }
  }
  if (seedr != 0) seed(c, hx + 3 * u, shy + 11 * u, seedr * u, t);
  // ---- head (its shadow on the shoulders first)
  turnHead();
  if (softOn) {
    for (final s in const [-1.0, 1.0]) {
      ear(c, hx + s * r * 0.95 * fw, hy + r * 0.1, r, s, lk.skin, lk.skinD);
    }
  }
  castOn(c, hx + r * 0.1, hy + r * 1.08, r * 0.86, r * 0.24, 0.62, r * 0.1);
  c.setSource(shadeGrad(hx - r, hy - r, hx + r, hy + r, lk.skin, softOn ? 0.94 : 0.82));
  ell(c, hx, hy, r * fw, r * 1.05 * fh);
  c.fillPreserve();
  rgb(c, ink);
  c.setLineWidth(lw);
  c.stroke();
  if (!softOn) {
    for (final s in const [-1.0, 1.0]) {
      ear(c, hx + s * r * 0.93 * fw, hy + r * 0.1, r, s, lk.skin, lk.skinD);
    }
  }
  if (lk.earrings && !back) {
    for (final s in const [-1, 1]) {
      rgb(c, const C3(0.95, 0.75, 0.25));
      ell(c, hx + s * r * 0.99 * fw, hy + r * 0.36, r * 0.07, r * 0.07);
      c.fill();
      ell(c, hx + s * r * 0.99 * fw, hy + r * 0.5, r * 0.09, r * 0.11);
      c.fill();
    }
  }
  if (!back) {
    face(c, hx, hy, r, mouth, blink, expr, t, look, lk.skinD,
        const {'big': 1.2, 'small': 0.82}[lk.eyes] ?? 1.0,
        lk.eyes == 'almond' ? 0.72 : 1.0,
        lk.brows == 'thick' ? 1.8 : 1.0);
    if (lk.dimples) {
      c.setLineWidth(r * 0.03);
      rgb(c, lk.skinD);
      for (final s in const [-1, 1]) {
        c.arc(hx + s * r * 0.42, hy + r * 0.56, r * 0.05, 0, pi);
        c.stroke();
      }
    }
  }
  // ---- front lk.hair / accessories
  if (back && body == 'malli') {
    rgb(c, lk.hair);
    ell(c, hx, hy - r * 0.05, r * 1.04, r * 1.08);
    c.fill();
    c.setLineWidth(r * 0.04);
    rgb(c, const C3(0.25, 0.2, 0.2));
    c.moveTo(hx, hy - r * 1.0);
    c.lineTo(hx, hy + r * 0.6);
    c.stroke();
    for (final s_ in const [-1, 1]) {
      c.setLineWidth(r * 0.34);
      rgb(c, lk.hair);
      c.setLineCap(ui.StrokeCap.round);
      final sw = _sin(t * 3 + s_) * u;
      c.moveTo(hx + s_ * r * 0.3, hy + r * 0.6);
      c.curveTo(hx + s_ * r * 0.35, hy + r * 1.4, hx + s_ * r * 0.3 + sw, hy + r * 2.2,
          hx + s_ * r * 0.32 + sw, hy + r * 2.8);
      c.stroke();
      rgb(c, lk.accent2);
      ell(c, hx + s_ * r * 0.32 + sw, hy + r * 2.85, r * 0.2, r * 0.13);
      c.fill();
    }
  } else if (body == 'malli' && hs == 'bob') {
    rgb(c, lk.hair);
    c.moveTo(hx - r * 1.12 * fw, hy + r * 0.62);
    c.curveTo(hx - r * 1.25 * fw, hy - r * 1.3 * fh, hx + r * 1.25 * fw, hy - r * 1.3 * fh, hx + r * 1.12 * fw, hy + r * 0.62);
    c.lineTo(hx + r * 0.86 * fw, hy + r * 0.62);
    c.curveTo(hx + r * 0.9 * fw, hy - r * 0.1, hx + r * 0.75 * fw, hy - r * 0.32, hx + r * 0.6 * fw, hy - r * 0.36);
    c.lineTo(hx - r * 0.6 * fw, hy - r * 0.36);
    c.curveTo(hx - r * 0.75 * fw, hy - r * 0.32, hx - r * 0.9 * fw, hy - r * 0.1, hx - r * 0.86 * fw, hy + r * 0.62);
    c.closePath();
    c.fill();
    if (lk.bindi) {
      rgb(c, const C3(0.8, 0.1, 0.15));
      ell(c, hx, hy - r * 0.24, r * 0.06, r * 0.06);
      c.fill();
    }
    if (lk.flower) _jasmine(c, hx + r * 0.95 * fw, hy - r * 0.55, r);
  } else if (body == 'malli') {
    if (lk.flower) _jasmine(c, hx + r * 0.9 * fw, hy - r * 0.6, r);
    hairShadow(c, hx, hy, r, 0.62);
    rgb(c, lk.hair);
    c.moveTo(hx - r * 1.02, hy + r * 0.05);
    c.curveTo(hx - r * 1.2, hy - r * 1.52, hx + r * 1.2, hy - r * 1.52, hx + r * 1.02, hy + r * 0.05);
    c.curveTo(hx + r * 0.8, hy - r * 0.6, hx + r * 0.15, hy - r * 0.75, hx, hy - r * 0.72);
    c.curveTo(hx - r * 0.15, hy - r * 0.75, hx - r * 0.8, hy - r * 0.6, hx - r * 1.02, hy + r * 0.05);
    c.fill();
    c.save();
    c.moveTo(hx - r * 1.02, hy + r * 0.05);
    c.curveTo(hx - r * 1.2, hy - r * 1.52, hx + r * 1.2, hy - r * 1.52, hx + r * 1.02, hy + r * 0.05);
    c.curveTo(hx + r * 0.8, hy - r * 0.6, hx + r * 0.15, hy - r * 0.75, hx, hy - r * 0.72);
    c.curveTo(hx - r * 0.15, hy - r * 0.75, hx - r * 0.8, hy - r * 0.6, hx - r * 1.02, hy + r * 0.05);
    c.clip();
    hairSheen(c, hx, hy, r, lk.hair, partY: -0.95);
    c.restore();
    if (lk.bindi) {
      rgb(c, const C3(0.8, 0.1, 0.15));
      ell(c, hx + _turnDx, hy - r * (0.38 - 0.13 * headPitch), r * 0.06, r * 0.06);
      c.fill();
    }
  } else if (body == 'bala' && hs == 'neat') {
    rgb(c, lk.hair);
    c.moveTo(hx - r * 1.02 * fw, hy - r * 0.05);
    c.curveTo(hx - r * 1.1 * fw, hy - r * 1.3 * fh, hx + r * 1.1 * fw, hy - r * 1.3 * fh, hx + r * 1.02 * fw, hy - r * 0.05);
    c.curveTo(hx + r * 0.9 * fw, hy - r * 0.55, hx + r * 0.3, hy - r * 0.62, hx - r * 0.2, hy - r * 0.55);
    c.curveTo(hx - r * 0.5, hy - r * 0.7, hx - r * 0.9 * fw, hy - r * 0.5, hx - r * 1.02 * fw, hy - r * 0.05);
    c.fill();
    if (lk.glasses) {
      _glasses(c, hx, hy + headPitch * r * 0.13, r, lk.glassCol, r * 0.07, r * 0.3);
    }
  } else if (body == 'bala') {
    hairShadow(c, hx, hy, r, 0.36);
    rgb(c, lk.hair);
    c.moveTo(hx - r * 1.0, hy - r * 0.1);
    for (var k = 0; k < 9; k++) {
      final ang = pi + k * pi / 8;
      c.lineTo(hx + _cos(ang) * r * 1.18, hy - r * 0.15 + _sin(ang) * r * 1.12);
      c.lineTo(hx + _cos(ang + pi / 16) * r * 0.9, hy - r * 0.2 + _sin(ang + pi / 16) * r * 0.85);
    }
    c.lineTo(hx + r * 1.0, hy - r * 0.1);
    c.curveTo(hx + r * 0.5, hy - r * 0.55, hx - r * 0.5, hy - r * 0.55, hx - r * 1.0, hy - r * 0.1);
    c.fill();
    if (softOn && r > 14) {
      // strands running out to each point
      final n = r > 60 ? 9 : 4;
      c.setLineCap(ui.StrokeCap.round);
      for (var k = 0; k < 9; k++) {
        final ang = pi + k * pi / 8, tx = hx + _cos(ang) * r * 1.13, ty = hy - r * 0.15 + _sin(ang) * r * 1.07;
        for (var j = 0; j < n; j++) {
          final o = (j / (n - 1) - 0.5) * 0.3, w = _sin(k * 7.3 + j * 4.1) * 0.5 + 0.5;
          final bx = hx + _cos(ang + o) * r * 0.66, by = math.min(hy - r * 0.36, hy - r * 0.2 + _sin(ang + o) * r * 0.6);
          final tone = 0.06 + 0.3 * w * w;
          c.setLineWidth(r * 0.013);
          c.setRgba(tone, tone * 0.86, tone * 0.78, 0.6);
          c.moveTo(bx, by);
          c.curveTo(bx + (tx - bx) * 0.4 + o * r * 0.2, by + (ty - by) * 0.3, tx - (tx - bx) * 0.2, ty - (ty - by) * 0.2, tx, ty);
          c.stroke();
        }
      }
    }
    if (lk.glasses) {
      _glasses(c, hx, hy + headPitch * r * 0.13, r, lk.glassCol, r * 0.07, r * 0.3);
    }
  } else if (body == 'grandma') {
    hairShadow(c, hx, hy, r, 0.56);
    rgb(c, lk.hair);
    c.moveTo(hx - r * 1.02, hy);
    c.curveTo(hx - r * 1.16, hy - r * 1.44, hx + r * 1.16, hy - r * 1.44, hx + r * 1.02, hy);
    c.curveTo(hx + r * 0.7, hy - r * 0.65, hx - r * 0.7, hy - r * 0.65, hx - r * 1.02, hy);
    c.fill();
    c.save();
    c.moveTo(hx - r * 1.02, hy);
    c.curveTo(hx - r * 1.16, hy - r * 1.44, hx + r * 1.16, hy - r * 1.44, hx + r * 1.02, hy);
    c.curveTo(hx + r * 0.7, hy - r * 0.65, hx - r * 0.7, hy - r * 0.65, hx - r * 1.02, hy);
    c.clip();
    hairSheen(c, hx, hy, r, lk.hair, partY: -0.92);
    c.restore();
    if (lk.glasses) {
      _glasses(c, hx, hy + headPitch * r * 0.13, r, lk.glassCol, r * 0.06, r * 0.28);
    }
    // wrinkles only on an old face (light hair)
    final old = lk.hair.r + lk.hair.g + lk.hair.b > 1.8;
    c.setLineWidth(r * 0.03);
    rgb(c, lk.skinD, old ? 1 : 0);
    c.moveTo(hx - r * 0.75, hy + r * 0.3);
    c.lineTo(hx - r * 0.62, hy + r * 0.42);
    c.stroke();
    c.moveTo(hx + r * 0.75, hy + r * 0.3);
    c.lineTo(hx + r * 0.62, hy + r * 0.42);
    c.stroke();
    if (lk.bindi) {
      rgb(c, const C3(0.8, 0.1, 0.15));
      ell(c, hx + _turnDx, hy - r * (0.38 - 0.13 * headPitch), r * 0.06, r * 0.06);
      c.fill();
    }
  } else if (body == 'murugan') {
    rgb(c, lk.hair);
    if (hs == 'full') {
      c.moveTo(hx - r * 1.03 * fw, hy + r * 0.1);
      c.curveTo(hx - r * 1.12 * fw, hy - r * 1.3 * fh, hx + r * 1.12 * fw, hy - r * 1.3 * fh, hx + r * 1.03 * fw, hy + r * 0.1);
      c.curveTo(hx + r * 0.95 * fw, hy - r * 0.45, hx + r * 0.6, hy - r * 0.62, hx, hy - r * 0.6);
      c.curveTo(hx - r * 0.6, hy - r * 0.62, hx - r * 0.95 * fw, hy - r * 0.45, hx - r * 1.03 * fw, hy + r * 0.1);
      c.fill();
    } else {
      for (final s in const [-1, 1]) {
        rgb(c, lk.hair);
        ell(c, hx + s * r * 0.9, hy - r * 0.25, r * 0.25, r * 0.42);
        c.fill();
        if (softOn && r > 14) {
          final n = r > 60 ? 26 : 9;
          for (var k = 0; k < n; k++) {
            final v = k / (n - 1) * 2 - 1, w = _sin(k * 9.7 + s) * 0.5 + 0.5, tone = 0.08 + 0.42 * w * w;
            c.setLineWidth(r * 0.012);
            c.setRgba(tone, tone * 0.93, tone * 0.88, 0.6);
            c.moveTo(hx + s * r * (0.9 + 0.2 * v), hy - r * (0.25 + 0.41 * math.sqrt(1 - v * v * 0.98)));
            c.curveTo(hx + s * r * (0.93 + 0.27 * v), hy - r * 0.35, hx + s * r * (0.9 + 0.25 * v), hy - r * 0.1, hx + s * r * (0.88 + 0.17 * v), hy + r * (0.4 * math.sqrt(1 - v * v * 0.98) - 0.25));
            c.stroke();
          }
        }
      }
      if (softOn) {
        c.save();
        c.translate(hx + softLightX * r * 0.45, hy - r * 0.66);
        c.scale(1, 0.55);
        glow(c, 0, 0, r * 0.42, const C3(1, 0.95, 0.88), 0.55);
        c.restore();
      } else {
        rgb(c, const C3(1, 1, 1), 0.25);
        ell(c, hx - r * 0.3, hy - r * 0.65, r * 0.3, r * 0.15);
        c.fill();
      }
    }
    c.save();
    c.translate(_turnDx, 0);
    if (lk.moustache) {
      // moustache
      rgb(c, const C3(0.06, 0.05, 0.05));
      final my = hy + headPitch * r * 0.13 + r * 0.42 - _lastMouth * r * 0.05;
      for (final s in const [-1, 1]) {
        c.moveTo(hx, my);
        c.curveTo(hx + s * r * 0.3, my - r * 0.12, hx + s * r * 0.6, my - r * 0.05, hx + s * r * 0.62,
            my + r * 0.02);
        c.curveTo(hx + s * r * 0.72, my - r * 0.18, hx + s * r * 0.8, my - r * 0.1, hx + s * r * 0.72,
            my + r * 0.06);
        c.curveTo(hx + s * r * 0.5, my + r * 0.12, hx + s * r * 0.2, my + r * 0.08, hx, my + r * 0.05);
        c.closePath();
        c.fill();
      }
    }
    c.restore();
  }
  c.restore();
  c.restore();
}

void _jasmine(Cx c, double x, double y, double r) {
  for (var k = 0; k < 6; k++) {
    final px = x + _sin(k * 0.9) * r * 0.08, py = y + k * r * 0.16;
    rgb(c, const C3(0.98, 0.98, 0.94));
    ell(c, px, py, r * 0.09, r * 0.08);
    c.fill();
    rgb(c, const C3(0.75, 0.85, 0.6));
    ell(c, px, py, r * 0.03, r * 0.03);
    c.fill();
  }
}

// ---------------- crow ----------------
void crow(Cx c, double x, double y, double s, double t,
    {double mouth = 0, double flap = 0, double blink = 0, double look = 1, bool silver = true}) {
  final u = s / 100;
  markFocus(c, x, y, 30 * u);
  softDepth++;
  c.save();
  c.translate(x, y);
  c.scale(look, 1);
  // tail: layered feathers with a blue sheen
  for (var k = 0; k < 5; k++) {
    final a = 0.3 - k * 0.14;
    c.save();
    c.translate(-24 * u, -20 * u);
    c.rotate(math.pi + a);
    final tg = LinearGradient(0, -4 * u, 0, 4 * u)
      ..stopRgb(0, 0.16, 0.18, 0.3)
      ..stopRgb(0.5, 0.05, 0.05, 0.09)
      ..stopRgb(1, 0.02, 0.02, 0.04);
    c.setSource(tg);
    c.moveTo(0, -4 * u);
    c.curveTo(14 * u, -6 * u, 30 * u, -5 * u, 40 * u, -1 * u);
    c.lineTo(40 * u, 3 * u);
    c.curveTo(30 * u, 5 * u, 14 * u, 6 * u, 0, 4 * u);
    c.closePath();
    c.fill();
    c.setLineWidth(0.8 * u);
    c.setRgba(0.45, 0.5, 0.7, 0.45);
    c.moveTo(2 * u, -4 * u);
    c.curveTo(14 * u, -6 * u, 30 * u, -5 * u, 40 * u, -1 * u);
    c.stroke();
    c.restore();
  }
  // legs with gripping toes
  c.setLineCap(ui.StrokeCap.round);
  for (final (lx0, lx1) in [(-4.0, -6.0), (8.0, 8.0)]) {
    c.setLineWidth(2.8 * u);
    rgb(c, const C3(0.22, 0.18, 0.14));
    c.moveTo(lx0 * u, -8 * u);
    c.lineTo(lx1 * u, 7 * u);
    c.stroke();
    c.setLineWidth(1.8 * u);
    for (final dx in const [-4.0, 0.0, 4.0]) {
      c.moveTo(lx1 * u, 7 * u);
      c.curveTo((lx1 + dx * 0.6) * u, 8 * u, (lx1 + dx) * u, 9 * u, (lx1 + dx * 1.2) * u, 11 * u);
      c.stroke();
    }
    c.moveTo(lx1 * u, 7 * u);
    c.lineTo((lx1 - 3) * u, 9.5 * u);
    c.stroke();
  }
  // body
  final g = RadialGradient(-5 * u, -38 * u, 4 * u, 0, -25 * u, 40 * u)
    ..stopRgb(0, 0.22, 0.24, 0.35)
    ..stopRgb(1, 0.03, 0.03, 0.05);
  c.setSource(g);
  ell(c, 0, -25 * u, 33 * u, 22 * u);
  c.fill();
  // breast feathers: small scallops catching the light
  c.save();
  ell(c, 0, -25 * u, 33 * u, 22 * u);
  c.clip();
  c.setLineWidth(1.0 * u);
  for (var row = 0; row < 5; row++) {
    for (var k = 0; k < 6; k++) {
      final fx = 8 * u + k * 5 * u - row * 2 * u, fy = -38 * u + row * 6 * u;
      c.setRgba(0.35, 0.4, 0.55, 0.35 - row * 0.05);
      c.arc(fx, fy, 2.6 * u, 0.2, math.pi - 0.2);
      c.stroke();
    }
  }
  c.restore();
  // wing: overlapping primaries with an iridescent edge
  c.save();
  c.translate(-3 * u, -32 * u);
  c.rotate(-flap * 1.2 + 0.1);
  final open = 1 - 0.4 * flap.abs();
  rgb(c, const C3(0.04, 0.04, 0.07));
  ell(c, -12 * u, 4 * u, 26 * u, 12 * u * open);
  c.fill();
  // small covert feathers in rows, blue and violet where the light catches them
  c.save();
  ell(c, -12 * u, 4 * u, 26 * u, 12 * u * open);
  c.clip();
  for (var row = 4; row >= 0; row--) {
    for (var k = 9; k >= 0; k--) {
      final fx = (12 - k * 5.4 - (row.isOdd ? 2.7 : 0)) * u, fy = (-5 + row * 4.4) * u * open;
      c.setSource(LinearGradient(fx + 3 * u, fy - 3 * u, fx - 5 * u, fy + 3 * u)
        ..stopRgba(0, 0.05, 0.05, 0.09, 0.9)
        ..stopRgba(0.7, 0.13 + 0.03 * row, 0.15, 0.3, 0.9)
        ..stopRgba(1, 0.4, 0.42, 0.66, 0.9));
      c.moveTo(fx + 4 * u, fy - 2.6 * u);
      c.curveTo(fx - 1 * u, fy - 3.6 * u, fx - 5.6 * u, fy - 1.4 * u, fx - 6 * u, fy + 0.6 * u);
      c.curveTo(fx - 4 * u, fy + 3.4 * u, fx + 1 * u, fy + 3.2 * u, fx + 4 * u, fy + 2.4 * u);
      c.closePath();
      c.fill();
    }
  }
  c.restore();
  // primaries fan out along the lower edge of the wing, back to front
  for (var k = 5; k >= 0; k--) {
    c.save();
    c.translate(-2 * u - k * 5.5 * u, 10 * u * open + k * 0.6 * u);
    c.rotate(math.pi - 0.05 + k * 0.07);
    final len = 18 * u + k * 2.2 * u;
    final fg = LinearGradient(0, -3 * u, 0, 3 * u)
      ..stopRgb(0, 0.12, 0.14, 0.26)
      ..stopRgb(0.5, 0.04, 0.04, 0.08)
      ..stopRgb(1, 0.02, 0.02, 0.03);
    c.setSource(fg);
    c.moveTo(0, -3 * u);
    c.curveTo(len * 0.4, -3.6 * u, len * 0.8, -2.4 * u, len, 0);
    c.curveTo(len * 0.8, 2.4 * u, len * 0.4, 3.2 * u, 0, 3 * u);
    c.closePath();
    c.fill();
    c.setLineWidth(0.8 * u);
    c.setRgba(0.42, 0.48, 0.7, 0.5);
    c.moveTo(1 * u, -3 * u);
    c.curveTo(len * 0.4, -3.6 * u, len * 0.8, -2.4 * u, len, 0);
    c.stroke();
    c.restore();
  }
  c.restore();
  // head
  final hx = 26 * u, hy = -48 * u;
  c.setSource(g);
  ell(c, hx, hy, 17 * u, 16 * u);
  c.fill();
  if (softOn && u > 0.8) {
    // fine head and neck feathers, combed back from the beak
    c.save();
    ell(c, hx, hy, 17 * u, 16 * u);
    c.clip();
    c.setLineWidth(0.35 * u);
    for (var k = 0; k < 90; k++) {
      final a = (k * 2.399) % (2 * pi), q = math.sqrt(k / 90) * 16 * u, w = _sin(k * 5.1) * 0.5 + 0.5;
      final px = hx + math.cos(a) * q, py = hy + math.sin(a) * q;
      c.setRgba(0.3 + 0.2 * w, 0.34 + 0.2 * w, 0.55 + 0.2 * w, 0.32);
      c.moveTo(px, py);
      c.curveTo(px - 1.6 * u, py - 0.4 * u, px - 3 * u, py + 0.4 * u, px - 4 * u, py + 1.6 * u);
      c.stroke();
    }
    c.restore();
  }
  rgb(c, const C3(0.05, 0.05, 0.08));
  for (var k = 0; k < 4; k++) {
    c.moveTo(hx - 8 * u + k * 4 * u, hy - 14 * u);
    c.lineTo(hx - 6 * u + k * 4 * u, hy - 23 * u + (k % 2) * 3 * u);
    c.lineTo(hx - 3 * u + k * 4 * u, hy - 14 * u);
    c.fill();
  }
  // beak
  final bo = mouth * 7 * u;
  c.setSource(LinearGradient(hx + 13 * u, hy - 2 * u, hx + 13 * u, hy + 5 * u)
    ..stopRgb(0, 0.36, 0.33, 0.3)
    ..stopRgb(1, 0.12, 0.11, 0.1));
  c.moveTo(hx + 13 * u, hy - 2 * u);
  c.lineTo(hx + 36 * u, hy + 2 * u - bo * 0.3);
  c.lineTo(hx + 13 * u, hy + 5 * u);
  c.closePath();
  c.fill();
  rgb(c, const C3(0.15, 0.13, 0.11));
  c.moveTo(hx + 13 * u, hy + 5 * u);
  c.lineTo(hx + 31 * u, hy + 6 * u + bo);
  c.lineTo(hx + 13 * u, hy + 10 * u);
  c.closePath();
  c.fill();
  c.setLineWidth(0.9 * u);
  c.setRgba(1, 1, 1, 0.35);
  c.moveTo(hx + 15 * u, hy - 1.2 * u);
  c.lineTo(hx + 32 * u, hy + 1.8 * u - bo * 0.3);
  c.stroke();
  // silver eye
  if (silver) glow(c, hx + 5 * u, hy - 3 * u, 9 * u, const C3(0.8, 0.9, 1), 0.6);
  if (blink > 0.6) {
    c.setLineWidth(1.5 * u);
    rgb(c, const C3(0.7, 0.75, 0.8));
    c.moveTo(hx, hy - 3 * u);
    c.lineTo(hx + 10 * u, hy - 3 * u);
    c.stroke();
  } else {
    rgb(c, silver ? const C3(0.85, 0.9, 0.95) : const C3(0.12, 0.1, 0.08));
    ell(c, hx + 5 * u, hy - 3 * u, 4.5 * u, 4.5 * u * (1 - blink));
    c.fill();
    rgb(c, const C3(0.1, 0.1, 0.15));
    ell(c, hx + 6 * u, hy - 3 * u, 1.8 * u, 1.8 * u);
    c.fill();
    rgb(c, const C3(1, 1, 1));
    ell(c, hx + 4.5 * u, hy - 4.5 * u, 1 * u, 1 * u);
    c.fill();
    // smirk brow
    c.setLineWidth(1.8 * u);
    rgb(c, const C3(0.2, 0.22, 0.3));
    c.moveTo(hx - 1 * u, hy - 10 * u);
    c.lineTo(hx + 10 * u, hy - 8 * u);
    c.stroke();
  }
  c.restore();
  softDepth--;
}

// ---------------- side view (walking / running) ----------------
/// Wing beat while a creature flies across (set by the scene; 0 = on foot).
double creatureFlap = 0;

/// Where the far hand of the next walking figure holds something (like carry).
(double, double)? farCarry;

void personSide(Cx c, String who, double x, double y, double h,
    {double t = 0,
    double phase = 0.0,
    bool run = false,
    double mouth = 0,
    double blink = 0,
    String expr = 'smile',
    double seedr = 0,
    double dirn = 1,
    (double, double)? carry,
    CharLook? charLook,
    double? toGo}) {
  // [toGo]: pixels still to walk. The steps then follow the ground (no sliding
  // feet) and the last one ends with both feet together. [phase] is an offset.
  var settle = 1.0;
  if (toGo != null) {
    final stride = h * (run ? 0.95 : 0.6);
    settle = math.min(1.0, toGo.abs() / (stride * 0.35));
    phase = phase - toGo / stride;
  }
  if (charLook?.creature != null || figureLight == null) {
    return _personSideRaw(c, who, x, y, h, settle: settle, t: t, phase: phase, run: run, mouth: mouth, blink: blink, expr: expr,
        seedr: seedr, dirn: dirn, carry: carry, charLook: charLook);
  }
  _shadeLayer(c, x, y, h, 1, () => _personSideRaw(c, who, x, y, h, settle: settle, t: t, phase: phase, run: run, mouth: mouth,
      blink: blink, expr: expr, seedr: seedr, dirn: dirn, carry: carry, charLook: charLook));
}

void _personSideRaw(Cx c, String who, double x, double y, double h,
    {double t = 0,
    double settle = 1,
    double phase = 0.0,
    bool run = false,
    double mouth = 0,
    double blink = 0,
    String expr = 'smile',
    double seedr = 0,
    double dirn = 1,
    (double, double)? carry,
    CharLook? charLook}) {
  // carry = where the near hand holds something, in body units from (x, y)
  // (forward, up is negative), palm up with the fingers curled round it.
  final cr = charLook?.creature;
  if (cr != null) {
    drawCreature(c, cr, x, y, h,
        t: t, mouth: mouth, blink: blink, expr: expr, flip: dirn, turn: 0.6, phase: phase, run: run,
        flap: creatureFlap);
    return;
  }
  final lk = charLook ?? CharLook.preset(who);
  final body = lk.body;
  final u = h / 100, lw = u * 0.7, ph = phase * 2 * pi;
  final feet = <double>[];
  double footY = y;
  c.save();
  c.translate(x, 0);
  c.scale(dirn, 1);
  c.translate(-x, 0);
  final A = run ? 0.75 : 0.45, K = (run ? 1.1 : 0.7) * settle;
  final lean = run ? 0.12 : 0.03;
  // the hips are as high as the standing leg allows: it always touches the ground
  double drop(double phi) {
    final th = A * _sin(phi), sa = th - (K * math.max(0, _cos(phi)) + 0.08 * settle);
    return _cos(th) * 18 * u + _cos(sa) * 17 * u;
  }

  final air = run ? 3.2 * u * math.max(0, _sin(ph).abs() - 0.45) : 0.0; // both feet off the ground
  final hip0 = x, hip1 = y - 1.6 * u - math.max(drop(ph), drop(ph + pi)) - air;
  final chub = body == 'bala' ? 1.25 : 1.0;
  final top = lk.sideCloth.$1, bot = lk.sideCloth.$2;
  void leg(double phi, bool near) {
    final th = A * _sin(phi), kn = K * math.max(0, _cos(phi)) + 0.08 * settle;
    final kx = hip0 + _sin(th) * 18 * u, ky = hip1 + _cos(th) * 18 * u;
    final sa = th - kn, ax = kx + _sin(sa) * 17 * u, ay = ky + _cos(sa) * 17 * u;
    feet.add(ax);
    footY = math.min(footY, ay);
    final k = lk.skin;
    final o = 1.4 * u;
    taper(c, hip0, hip1, kx, ky, 7.5 * u * chub + o, 6 * u + o, ink);
    taper(c, kx, ky, ax, ay, 6 * u + o, 4.6 * u + o, ink);
    taper(c, hip0, hip1, kx, ky, 7.5 * u * chub, 6 * u, k);
    taper(c, kx, ky, ax, ay, 6 * u, 4.6 * u, k);
    c.save();
    c.translate(ax, ay);
    c.rotate(-sa * 0.3);
    c.moveTo(-2.5 * u, -1.5 * u);
    c.curveTo(-2.5 * u, 2.5 * u, 6 * u, 2.8 * u, 7 * u, 1.2 * u);
    c.curveTo(7 * u, -1 * u, 2 * u, -2.2 * u, -2.5 * u, -1.5 * u);
    c.closePath();
    rgb(c, k);
    c.fillPreserve();
    rgb(c, ink);
    c.setLineWidth(0.7 * u);
    c.stroke();
    c.restore();
    if (body == 'malli' && near) {
      c.setLineWidth(1.2 * u);
      rgb(c, lk.jewel);
      ell(c, ax, ay - 2.5 * u, 3 * u, 1 * u);
      c.stroke();
    }
  }

  void armF(double phi, bool near) {
    final sx = hip0 + 2 * u + lean * 20 * u, sy = hip1 - 24 * u;
    final a = -(!run ? 0.45 : 0.9) * _sin(phi);
    var ex = sx + _sin(a) * 12 * u, ey = sy + _cos(a) * 12 * u;
    var fa = a + (!run ? 0.3 + 0.18 * _sin(phi + pi) : 1.3 * (0.35 + 0.65 * settle));
    var hx_ = ex + _sin(fa) * 11 * u, hy_ = ey + _cos(fa) * 11 * u;
    final held = near ? carry : farCarry;
    final holding = held != null;
    if (holding) {
      // two-bone reach from the shoulder to the held point, elbow down
      final tx = x + held.$1 * u, ty = y + held.$2 * u;
      final dx = tx - sx, dy = ty - sy;
      final d = math.min(math.sqrt(dx * dx + dy * dy), 22.6 * u);
      final base = math.atan2(dy, dx);
      final cosA = ((144 + d * d / (u * u) - 121) / (2 * 12 * d / u)).clamp(-1.0, 1.0);
      final el = base + math.acos(cosA);
      ex = sx + math.cos(el) * 12 * u;
      ey = sy + math.sin(el) * 12 * u;
      hx_ = sx + math.cos(base) * d;
      hy_ = sy + math.sin(base) * d;
      fa = math.atan2(hx_ - ex, hy_ - ey);
    }
    final k = lk.skin;
    final o = 1.3 * u;
    taper(c, sx, sy, ex, ey, 5.5 * u * chub + o, 4.6 * u + o, ink);
    taper(c, ex, ey, hx_, hy_, 4.6 * u + o, 3.8 * u + o, ink);
    taper(c, sx, sy, ex, ey, 5.5 * u * chub, 4.6 * u, k);
    taper(c, ex, ey, hx_, hy_, 4.6 * u, 3.8 * u, k);
    if (holding) {
      hand(c, hx_, hy_ + 1.2 * u, 3.0 * u, -pi / 2, k, 1, 0.55);
    } else {
      hand(c, hx_, hy_, 2.6 * u, -fa, k);
    }
    if (near) {
      final sl = body == 'grandma' ? lk.sleeve : top;
      taper(c, sx, sy, sx + (ex - sx) * 0.45, sy + (ey - sy) * 0.45, 7 * u * chub, 6 * u, sl);
    }
  }

  armF(ph + pi, false);
  farCarry = null;
  final hs = lk.hairStyle.isEmpty ? 'braids' : lk.hairStyle;
  if (body == 'malli' && (hs == 'bob' || hs == 'buns')) {
    final hx = hip0 + lean * 30 * u + 3 * u, hy = hip1 - 41 * u;
    rgb(c, lk.hair);
    if (hs == 'bob') {
      ell(c, hx - 3 * u, hy + 2 * u, 15 * u, 14 * u);
    } else {
      ell(c, hx - 6 * u, hy - 13 * u, 5 * u, 4.6 * u);
    }
    c.fill();
  } else if (body == 'malli') {
    // braid behind
    final hx = hip0 + lean * 30 * u + 3 * u, hy = hip1 - 41 * u;
    c.setLineWidth(4.5 * u);
    rgb(c, lk.hair);
    c.setLineCap(ui.StrokeCap.round);
    final sw = _sin(ph) * 2 * u;
    c.moveTo(hx - 8 * u, hy - 4 * u);
    c.curveTo(hx - 14 * u, hy + 8 * u, hx - 15 * u - sw, hy + 20 * u, hx - 16 * u - sw, hy + 30 * u);
    c.stroke();
    rgb(c, lk.accent2);
    ell(c, hx - 16 * u - sw, hy + 31 * u, 2.6 * u, 1.7 * u);
    c.fill();
  }
  leg(ph + pi, false);
  leg(ph, true);
  // torso (side)
  final tx = hip0 + lean * 14 * u, ty = hip1;
  if (body == 'malli') {
    c.moveTo(tx - 6 * u, ty - 26 * u);
    c.curveTo(tx + 2 * u, ty - 28 * u, tx + 8 * u, ty - 24 * u, tx + 8 * u, ty - 12 * u);
    c.lineTo(tx + 7 * u, ty - 6 * u);
    c.lineTo(tx - 6 * u, ty - 6 * u);
    c.curveTo(tx - 8 * u, ty - 14 * u, tx - 8 * u, ty - 22 * u, tx - 6 * u, ty - 26 * u);
    c.closePath();
    fillStroke(c, top, lw: lw);
    final sw = _sin(ph) * 2 * u;
    c.moveTo(tx - 7 * u, ty - 8 * u);
    c.lineTo(tx + 7 * u, ty - 8 * u);
    c.curveTo(tx + 11 * u, ty, tx + 14 * u + sw, ty + 6 * u, tx + 15 * u + sw, ty + 9 * u);
    c.curveTo(tx + 5 * u, ty + 11 * u, tx - 8 * u, ty + 11 * u, tx - 13 * u + sw, ty + 9 * u);
    c.curveTo(tx - 12 * u, ty + 2 * u, tx - 9 * u, ty - 4 * u, tx - 7 * u, ty - 8 * u);
    c.closePath();
    fillStroke(c, bot, lw: lw);
    rgb(c, lk.accent);
    c.moveTo(tx - 13 * u + sw, ty + 8 * u);
    c.curveTo(tx - 8 * u, ty + 10 * u, tx + 5 * u, ty + 10 * u, tx + 15 * u + sw, ty + 8 * u);
    c.setLineWidth(1.6 * u);
    c.stroke();
  } else {
    final w = 9 * u * chub;
    c.moveTo(tx - w * 0.8, ty - 26 * u);
    c.curveTo(tx + w * 0.4, ty - 28 * u, tx + w * 1.1, ty - 22 * u, tx + w * 1.05, ty - 8 * u);
    c.curveTo(tx + w, ty - 2 * u, tx + w * 0.8, ty + 1 * u, tx + w * 0.6, ty + 2 * u);
    c.lineTo(tx - w * 0.8, ty + 2 * u);
    c.curveTo(tx - w * 1.05, ty - 8 * u, tx - w * 1.05, ty - 20 * u, tx - w * 0.8, ty - 26 * u);
    c.closePath();
    fillStroke(c, top, lw: lw);
    if (body == 'grandma' || body == 'murugan') {
      // a long saree / veshti down to the ankles, swinging a little
      final sw = _sin(ph) * 1.5 * u;
      final fmin = feet.reduce(math.min), fmax = feet.reduce(math.max);
      final hem = footY - 2.5 * u;
      final back = math.max(math.min(fmin - 4 * u, tx - w * 0.95), tx - w * 1.5);
      final front = math.min(math.max(fmax + 5 * u, tx + w * 0.9), tx + w * 1.7);
      final cl = body == 'grandma' ? bot : lk.bottom;
      c.moveTo(tx - w * 0.85, ty - 8 * u);
      c.lineTo(tx + w * 0.95, ty - 8 * u);
      c.curveTo(tx + w * 1.1, ty + 6 * u, front + sw, hem - 10 * u, front + sw, hem);
      c.curveTo(front - 8 * u, hem + 2 * u, back + 8 * u, hem + 2 * u, back + sw * 0.5, hem);
      c.curveTo(back, hem - 12 * u, tx - w * 1.05, ty + 4 * u, tx - w * 0.85, ty - 8 * u);
      c.closePath();
      c.setSource(shadeGrad(back, ty, front, ty, cl, 0.82));
      c.fillPreserve();
      rgb(c, ink);
      c.setLineWidth(lw);
      c.stroke();
      // pleats
      rgb(c, ink, 0.25);
      c.setLineWidth(0.6 * u);
      for (final q in const [0.35, 0.55, 0.75]) {
        final px = back + (front - back) * q;
        c.moveTo(tx + (px - tx) * 0.3, ty - 2 * u);
        c.lineTo(px + sw * q, hem - 1 * u);
        c.stroke();
      }
      rgb(c, body == 'grandma' ? lk.accent2 : const C3(0.85, 0.65, 0.2));
      c.setLineWidth(1.6 * u);
      c.moveTo(back + sw * 0.5 + 1 * u, hem - 1.5 * u);
      c.curveTo(back + 8 * u, hem + 0.5 * u, front - 8 * u, hem + 0.5 * u, front + sw - 1 * u, hem - 1.5 * u);
      c.stroke();
      if (body == 'grandma') {
        // the pallu: over the shoulder and hanging down the back
        c.moveTo(tx + w * 0.55, ty - 26 * u);
        c.curveTo(tx + w * 0.9, ty - 20 * u, tx + w * 0.2, ty - 8 * u, tx - w * 0.6, ty - 2 * u);
        c.curveTo(tx - w * 1.2, ty + 4 * u, tx - w * 1.5 - sw, ty + 10 * u, tx - w * 1.55 - sw, ty + 14 * u);
        c.lineTo(tx - w * 1.95 - sw, ty + 12 * u);
        c.curveTo(tx - w * 1.8, ty, tx - w * 1.3, ty - 22 * u, tx - w * 0.6, ty - 27 * u);
        c.curveTo(tx - w * 0.1, ty - 29 * u, tx + w * 0.3, ty - 28 * u, tx + w * 0.55, ty - 26 * u);
        c.closePath();
        fillStroke(c, lk.accent, lw: lw);
        rgb(c, lk.accent2);
        c.setLineWidth(1.3 * u);
        c.moveTo(tx - w * 1.55 - sw, ty + 13.5 * u);
        c.lineTo(tx - w * 1.93 - sw, ty + 11.5 * u);
        c.stroke();
      } else {
        // shirt buttons and the towel over the shoulder
        rgb(c, const C3(0.6, 0.6, 0.6));
        for (var k = 0; k < 3; k++) {
          ell(c, tx + w * 0.75, ty - 20 * u + k * 6 * u, 0.8 * u, 0.8 * u);
          c.fill();
        }
        c.setLineWidth(4 * u);
        rgb(c, lk.accent);
        c.setLineCap(ui.StrokeCap.round);
        c.moveTo(tx + w * 0.5, ty - 16 * u);
        c.curveTo(tx + w * 0.4, ty - 27 * u, tx - w * 0.5, ty - 28 * u, tx - w * 0.8, ty - 14 * u);
        c.stroke();
      }
    }
    if (body == 'bala') {
      rgb(c, lk.accent);
      for (var k = 0; k < 4; k++) {
        c.rectangle(tx - w, ty - 22 * u + k * 5.5 * u, w * 2, 1.6 * u);
        c.fill();
      }
      c.moveTo(tx - w * 0.8, ty);
      c.lineTo(tx + w * 0.7, ty);
      c.lineTo(tx + w * 0.75, ty + 8 * u);
      c.lineTo(tx - w * 0.85, ty + 8 * u);
      c.closePath();
      fillStroke(c, bot, lw: lw);
    }
  }
  if (seedr != 0) seed(c, tx + 11 * u, ty - 18 * u, seedr * u, t);
  armF(ph, true);
  // head (profile)
  final hx = tx + 3 * u + lean * 10 * u, hy = ty - 40 * u;
  markFocus(c, hx, hy, 14 * u);
  final r = 13.5 * u * (body == 'bala' ? 1.05 : 1);
  taper(c, tx + 1 * u, ty - 27 * u, hx, hy + r * 0.6, 6 * u, 5.5 * u, lk.skin);
  c.setSource(shadeGrad(hx - r, hy, hx + r, hy, lk.skin, 0.85));
  c.moveTo(hx - r * 0.95, hy);
  c.curveTo(hx - r * 1.0, hy - r * 1.2, hx + r * 0.9, hy - r * 1.25, hx + r * 0.95, hy - r * 0.25);
  c.curveTo(hx + r * 1.18, hy + r * 0.05, hx + r * 1.12, hy + r * 0.2, hx + r * 0.98, hy + r * 0.28);
  c.curveTo(hx + r * 1.0, hy + r * 0.5, hx + r * 0.95, hy + r * 0.62, hx + r * 0.82, hy + r * 0.78);
  c.curveTo(hx + r * 0.6, hy + r * 1.05, hx - r * 0.3, hy + r * 1.1, hx - r * 0.7, hy + r * 0.7);
  c.curveTo(hx - r * 0.95, hy + r * 0.4, hx - r * 0.95, hy + r * 0.2, hx - r * 0.95, hy);
  c.closePath();
  c.fillPreserve();
  rgb(c, ink);
  c.setLineWidth(lw);
  c.stroke();
  earSide(c, hx - r * 0.12, hy + r * 0.12, r, lk.skin, lk.skinD);
  final ex = hx + r * 0.52, ey = hy - r * 0.02;
  if (blink > 0.6) {
    c.setLineWidth(r * 0.07);
    rgb(c, const C3(0.1, 0.06, 0.05));
    c.moveTo(ex - r * 0.14, ey);
    c.lineTo(ex + r * 0.12, ey + r * 0.03);
    c.stroke();
  } else {
    rgb(c, const C3(1, 1, 1));
    ell(c, ex, ey, r * 0.13, r * 0.2);
    c.fill();
    rgb(c, const C3(0.05, 0.03, 0.02));
    ell(c, ex + r * 0.05, ey, r * 0.08, r * 0.13);
    c.fill();
    rgb(c, const C3(1, 1, 1));
    ell(c, ex + r * 0.07, ey - r * 0.06, r * 0.03, r * 0.03);
    c.fill();
  }
  c.setLineWidth(r * 0.07);
  rgb(c, const C3(0.08, 0.05, 0.04));
  c.moveTo(ex - r * 0.15, ey - r * 0.3);
  c.curveTo(ex, ey - r * 0.38, ex + r * 0.12, ey - r * 0.36, ex + r * 0.2, ey - r * 0.3);
  c.stroke();
  rgb(c, const C3(0.85, 0.45, 0.4), 0.3);
  ell(c, hx + r * 0.45, hy + r * 0.35, r * 0.15, r * 0.09);
  c.fill();
  c.setLineWidth(r * 0.06);
  rgb(c, const C3(0.3, 0.1, 0.08));
  c.moveTo(hx + r * 0.72, hy + r * 0.55);
  c.curveTo(hx + r * 0.8, hy + r * 0.62, hx + r * 0.88, hy + r * 0.6, hx + r * 0.92, hy + r * 0.55);
  c.stroke();
  if (body == 'malli') {
    rgb(c, lk.hair);
    c.moveTo(hx - r * 0.98, hy + r * 0.35);
    c.curveTo(hx - r * 1.1, hy - r * 1.3, hx + r * 0.95, hy - r * 1.35, hx + r * 0.9, hy - r * 0.45);
    c.curveTo(hx + r * 0.5, hy - r * 0.72, hx, hy - r * 0.6, hx - r * 0.35, hy - r * 0.15);
    c.curveTo(hx - r * 0.5, hy + r * 0.15, hx - r * 0.7, hy + r * 0.35, hx - r * 0.98, hy + r * 0.35);
    c.fill();
    rgb(c, lk.accent2);
    ell(c, hx - r * 0.85, hy + r * 0.25, r * 0.14, r * 0.1);
    c.fill();
  } else if (body == 'grandma') {
    rgb(c, lk.hair);
    c.moveTo(hx + r * 0.82, hy - r * 0.5);
    c.curveTo(hx + r * 0.75, hy - r * 1.28, hx - r * 1.1, hy - r * 1.25, hx - r * 1.0, hy + r * 0.3);
    c.curveTo(hx - r * 0.75, hy + r * 0.2, hx - r * 0.45, hy - r * 0.05, hx - r * 0.35, hy - r * 0.35);
    c.curveTo(hx, hy - r * 0.62, hx + r * 0.45, hy - r * 0.68, hx + r * 0.82, hy - r * 0.5);
    c.fill();
    ell(c, hx - r * 1.0, hy - r * 0.22, r * 0.36, r * 0.33);
    c.fill();
    rgb(c, ink, 0.3);
    c.setLineWidth(r * 0.04);
    ell(c, hx - r * 1.0, hy - r * 0.22, r * 0.36, r * 0.33);
    c.stroke();
    c.moveTo(hx + r * 0.6, hy - r * 0.75);
    c.curveTo(hx + r * 0.1, hy - r * 1.0, hx - r * 0.5, hy - r * 0.8, hx - r * 0.8, hy - r * 0.4);
    c.stroke();
    if (lk.bindi) {
      rgb(c, const C3(0.8, 0.1, 0.15));
      ell(c, hx + r * 0.88, hy - r * 0.38, r * 0.05, r * 0.06);
      c.fill();
    }
    if (lk.hair.r + lk.hair.g + lk.hair.b > 1.8) {
      rgb(c, lk.skinD);
      c.setLineWidth(r * 0.03);
      c.moveTo(ex - r * 0.2, ey + r * 0.12);
      c.lineTo(ex - r * 0.32, ey + r * 0.2);
      c.stroke();
    }
    if (lk.glasses) {
      c.setLineWidth(r * 0.06);
      rgb(c, lk.glassCol);
      ell(c, ex + r * 0.04, ey, r * 0.22, r * 0.22);
      c.stroke();
      c.moveTo(ex - r * 0.18, ey - r * 0.02);
      c.lineTo(hx - r * 0.05, hy + r * 0.02);
      c.stroke();
    }
  } else if (body == 'murugan') {
    rgb(c, lk.hair);
    if (lk.hairStyle == 'full') {
      c.moveTo(hx + r * 0.85, hy - r * 0.45);
      c.curveTo(hx + r * 0.8, hy - r * 1.3, hx - r * 1.1, hy - r * 1.25, hx - r * 0.98, hy + r * 0.4);
      c.curveTo(hx - r * 0.6, hy + r * 0.3, hx - r * 0.4, hy, hx - r * 0.3, hy - r * 0.3);
      c.curveTo(hx, hy - r * 0.6, hx + r * 0.45, hy - r * 0.62, hx + r * 0.85, hy - r * 0.45);
      c.fill();
    } else {
      c.moveTo(hx - r * 0.25, hy - r * 0.62);
      c.curveTo(hx - r * 0.8, hy - r * 0.62, hx - r * 1.08, hy - r * 0.2, hx - r * 0.98, hy + r * 0.45);
      c.curveTo(hx - r * 0.7, hy + r * 0.42, hx - r * 0.42, hy + r * 0.3, hx - r * 0.32, hy + r * 0.05);
      c.curveTo(hx - r * 0.28, hy - r * 0.25, hx - r * 0.1, hy - r * 0.45, hx - r * 0.25, hy - r * 0.62);
      c.fill();
      rgb(c, const C3(1, 1, 1), 0.25);
      ell(c, hx + r * 0.1, hy - r * 0.85, r * 0.3, r * 0.13);
      c.fill();
    }
    if (lk.moustache) {
      rgb(c, const C3(0.06, 0.05, 0.05));
      final my = hy + r * 0.42 - _lastMouth * r * 0.05;
      c.moveTo(hx + r * 1.02, my - r * 0.02);
      c.curveTo(hx + r * 0.85, my - r * 0.12, hx + r * 0.6, my - r * 0.08, hx + r * 0.5, my + r * 0.02);
      c.curveTo(hx + r * 0.42, my - r * 0.1, hx + r * 0.36, my - r * 0.04, hx + r * 0.42, my + r * 0.1);
      c.curveTo(hx + r * 0.62, my + r * 0.14, hx + r * 0.88, my + r * 0.1, hx + r * 1.02, my - r * 0.02);
      c.closePath();
      c.fill();
    }
  } else if (body == 'bala') {
    rgb(c, lk.hair);
    c.moveTo(hx - r, hy + r * 0.1);
    for (var k = 0; k < 7; k++) {
      final ang = pi * 0.95 + k * pi / 7;
      c.lineTo(hx + _cos(ang) * r * 1.2, hy - r * 0.1 + _sin(ang) * r * 1.15);
      c.lineTo(hx + _cos(ang + pi / 14) * r * 0.92, hy - r * 0.15 + _sin(ang + pi / 14) * r * 0.88);
    }
    c.lineTo(hx + r * 0.8, hy - r * 0.5);
    c.curveTo(hx + r * 0.2, hy - r * 0.5, hx - r * 0.3, hy - r * 0.2, hx - r, hy + r * 0.1);
    c.fill();
    c.setLineWidth(r * 0.07);
    rgb(c, lk.glassCol);
    ell(c, ex + r * 0.02, ey, r * 0.24, r * 0.24);
    c.stroke();
    c.moveTo(ex - r * 0.22, ey);
    c.lineTo(hx - r * 0.05, hy);
    c.stroke();
  }
  c.restore();
}

/// Cross-legged on the floor; (x,y) = floor under the body.
void personSit(Cx c, String who, double x, double y, double h,
    {double t = 0,
    double mouth = 0,
    double blink = 0,
    String expr = 'smile',
    Look look = (0, 0),
    Map<int, double>? arm,
    CharLook? charLook}) {
  if (charLook?.creature case final cr?) {
    drawCreature(c, cr, x, y, h, t: t, mouth: mouth, blink: blink, expr: expr, look: look, arm: arm);
    return;
  }
  final lk = charLook ?? CharLook.preset(who);
  final u = h / 100;
  final bot = lk.sideCloth.$2;
  rgb(c, const C3(0, 0, 0), 0.25);
  ell(c, x, y, 24 * u, 4 * u);
  c.fill();
  softDepth++;
  softWeave = true;
  c.moveTo(x - 23 * u, y - 2 * u);
  c.curveTo(x - 24 * u, y - 14 * u, x - 8 * u, y - 17 * u, x, y - 15 * u);
  c.curveTo(x + 8 * u, y - 17 * u, x + 24 * u, y - 14 * u, x + 23 * u, y - 2 * u);
  c.curveTo(x + 10 * u, y + 2 * u, x - 10 * u, y + 2 * u, x - 23 * u, y - 2 * u);
  c.closePath();
  fillStroke(c, bot, lw: u * 0.7);
  softWeave = false;
  if (softOn) {
    // folds running out from the knees, and the fold between the legs
    for (final s in const [-1.0, 1.0]) {
      for (final k in const [0.0, 1.0, 2.0]) {
        fold(c, x + s * (3 + 3 * k) * u, y - (14 - k) * u, x + s * (9 + 3 * k) * u, y - (9 - k) * u, x + s * (8 + 5 * k) * u, y - 3 * u, 0.6 * u, a: 0.2);
      }
    }
  }
  rgb(c, const C3(0.85, 0.65, 0.2));
  c.setLineWidth(1.6 * u);
  c.moveTo(x - 22 * u, y - 3 * u);
  c.curveTo(x - 10 * u, y, x + 10 * u, y, x + 22 * u, y - 3 * u);
  c.stroke();
  rgb(c, lk.skinD);
  ell(c, x - 14 * u, y - 3 * u, 4 * u, 2 * u);
  c.fill();
  ell(c, x + 14 * u, y - 3 * u, 4 * u, 2 * u);
  c.fill();
  softDepth--;
  // upper body drawn with the standard person, legs hidden by the lap
  c.save();
  c.rectangle(x - 200 * u, y - 200 * u, 400 * u, 186 * u);
  c.clip();
  person(c, who, x, y + 27 * u, h,
      t: t, mouth: mouth, blink: blink, expr: expr, look: look, arm: arm, stick: false, charLook: lk);
  c.restore();
}

/// Seen from behind (facing into the picture). arms 0..1 raise.
void personBack(Cx c, String who, double x, double y, double h, {double t = 0, double arms = 0.0, CharLook? charLook}) {
  if (charLook?.creature case final cr?) {
    drawCreature(c, cr, x, y, h, t: t, arm: {1: 0.2 + arms, -1: 0.2 + arms});
    return;
  }
  final lk = charLook ?? CharLook.preset(who);
  final u = h / 100;
  final top = lk.sideCloth.$1;
  final hx = x, hy = y - 77 * u, r = 14 * u;
  if (lk.body != 'malli') {
    // everyone else: their own body and clothes, and the back of their own head
    person(c, lk.body, x, y, h, charLook: lk, t: t, stick: false, back: true, arm: {1: 0.15 + arms * 1.05, -1: 0.15 + arms * 1.05});
    final bald = lk.body == 'murugan' && lk.hairStyle != 'full', hair = inAir(lk.hair), skin = inAir(lk.skin), dark = inAir(lk.skinD);
    if (lk.body == 'murugan') {
      // no buttons on his back
      rgb(c, inAir(top));
      c.rectangle(hx - 2.2 * u, y - 58 * u, 4.4 * u, 24 * u);
      c.fill();
    }
    c.setSource(RadialGradient(hx - r * 0.35, hy - r * 0.45, r * 0.1, hx, hy, r * 1.25)
      ..stopRgba(0, math.min(1, (bald ? skin : hair).r * 1.18 + 0.03), math.min(1, (bald ? skin : hair).g * 1.18 + 0.03), math.min(1, (bald ? skin : hair).b * 1.18 + 0.03), 1)
      ..stopRgba(1, (bald ? dark : hair).r * 0.85, (bald ? dark : hair).g * 0.85, (bald ? dark : hair).b * 0.85, 1));
    ell(c, hx, hy, r * 1.01, r * 1.04);
    c.fill();
    if (bald) {
      // the fringe of hair around the back
      c.newPath();
      c.moveTo(hx - r * 1.03, hy - r * 0.18);
      c.curveTo(hx - r * 0.5, hy + r * 0.22, hx + r * 0.5, hy + r * 0.22, hx + r * 1.03, hy - r * 0.18);
      c.curveTo(hx + r * 1.02, hy + r * 0.62, hx + r * 0.5, hy + r * 0.93, hx, hy + r * 0.95);
      c.curveTo(hx - r * 0.5, hy + r * 0.93, hx - r * 1.02, hy + r * 0.62, hx - r * 1.03, hy - r * 0.18);
      c.closePath();
      rgb(c, hair);
      c.fill();
    }
    if (lk.body == 'grandma') {
      // the bun at the back
      for (final (q, m) in const [(0.5, 0.8), (0.44, 1.12)]) {
        c.setRgba(math.min(1, hair.r * m), math.min(1, hair.g * m), math.min(1, hair.b * m), 1);
        ell(c, hx, hy + r * 0.28, r * q, r * q * 0.86);
        c.fill();
      }
      for (var i = 0; i < 3; i++) {
        c.setRgba(hair.r * 0.72, hair.g * 0.72, hair.b * 0.72, 0.8);
        c.setLineWidth(r * 0.035);
        ell(c, hx, hy + r * 0.28, r * (0.12 + 0.12 * i), r * (0.1 + 0.1 * i));
        c.stroke();
      }
    }
    return;
  }
  // the same girl as from the front: legs, dress and arms, then the back of her head
  person(c, lk.body, x, y, h, charLook: lk, t: t, stick: false, back: true, arm: {1: 0.15 + arms, -1: 0.15 + arms});
  final hair = inAir(lk.hair);
  c.setSource(RadialGradient(hx - r * 0.35, hy - r * 0.45, r * 0.1, hx, hy, r * 1.25)
    ..stopRgba(0, hair.r + 0.16, hair.g + 0.14, hair.b + 0.13, 1)
    ..stopRgba(1, hair.r, hair.g, hair.b, 1));
  ell(c, hx, hy, r, r * 1.05);
  c.fill();
  c.setLineWidth(r * 0.04);
  rgb(c, const C3(0.25, 0.22, 0.22));
  c.moveTo(hx, hy - r * 1.0);
  c.lineTo(hx, hy + r * 0.6);
  c.stroke();
  final hs = lk.hairStyle.isEmpty ? 'braids' : lk.hairStyle;
  if (hs == 'bob') {
    rgb(c, lk.hair);
    ell(c, hx, hy + r * 0.15, r * 1.12, r * 1.12);
    c.fill();
    return;
  }
  if (hs == 'buns') {
    rgb(c, lk.hair);
    for (final s in const [-1, 1]) {
      ell(c, hx + s * r * 0.62, hy - r * 0.92, r * 0.34, r * 0.32);
      c.fill();
    }
    return;
  }
  for (final s in hs == 'ponytail' ? const [0] : const [-1, 1]) {
    final bx = hx + s * r * 0.45;
    c.setLineWidth(r * 0.32);
    rgb(c, lk.hair);
    c.setLineCap(ui.StrokeCap.round);
    c.moveTo(bx, hy + r * 0.5);
    c.curveTo(bx + s * r * 0.1, hy + r * 1.4, bx, hy + r * 2.2, bx + s * r * 0.05, hy + r * 2.9);
    c.stroke();
    _plait(c, [bx, hy + r * 0.7, bx + s * r * 0.1, hy + r * 1.4, bx, hy + r * 2.2, bx + s * r * 0.05, hy + r * 2.9], r * 0.32, hair);
    rgb(c, lk.accent2);
    ell(c, bx + s * r * 0.05, hy + r * 2.95, r * 0.2, r * 0.13);
    c.fill();
  }
}

// ---------- golden leaves + the Golden Tree ----------
void leaf(Cx c, double x, double y, double L, double ang,
    {C3 k = const C3(1, 0.8, 0.25), double a = 1.0, bool vein = true, double? shade}) {
  if (shade != null) {
    k = C3(math.min(1, shade), 0.8 * shade, 0.25 * shade);
    vein = L > 14;
  }
  c.save();
  c.translate(x, y);
  c.rotate(ang);
  c.moveTo(0, 0);
  c.curveTo(L * 0.25, -L * 0.32, L * 0.75, -L * 0.28, L, 0);
  c.curveTo(L * 0.75, L * 0.28, L * 0.25, L * 0.32, 0, 0);
  c.closePath();
  final g = LinearGradient(0, -L * 0.3, 0, L * 0.3)
    ..stopRgba(0, math.min(1, k.r * 1.05), math.min(1, k.g * 1.12), math.min(1, k.b * 1.3), a)
    ..stopRgba(1, k.r * 0.78, k.g * 0.7, k.b * 0.5, a);
  c.setSource(g);
  c.fillPreserve();
  c.setRgba(0.55, 0.35, 0.05, 0.7 * a);
  c.setLineWidth(math.max(0.6, L * 0.03));
  c.stroke();
  if (vein) {
    c.setRgba(0.7, 0.45, 0.08, 0.8 * a);
    c.setLineWidth(math.max(0.5, L * 0.035));
    c.moveTo(L * 0.05, 0);
    c.lineTo(L * 0.92, 0);
    c.stroke();
    for (var i = 0; i < 3; i++) {
      final px = L * (0.25 + i * 0.22);
      c.moveTo(px, 0);
      c.lineTo(px + L * 0.12, -L * 0.13);
      c.stroke();
      c.moveTo(px, 0);
      c.lineTo(px + L * 0.12, L * 0.13);
      c.stroke();
    }
  }
  c.restore();
}

void tree2(Cx c, double x, double y, double s, double t,
    {double sway = 0, double glowa = 1.0, double eye = 0}) {
  final u = s / 100;
  final rnd = PyRandom(11);
  glow(c, x, y - 70 * u, 110 * u, const C3(1, 0.8, 0.3), 0.32 * glowa);
  final tips = <(double, double, double)>[];
  void branch(double x0, double y0, double ang, double L, double w, int depth, int h0) {
    final sw = sway * 0.10 * (h0 + 1);
    final x1 = x0 + _sin(ang + sw) * L, y1 = y0 - _cos(ang + sw) * L;
    final g = LinearGradient(x0 - w, 0, x0 + w, 0)
      ..stopRgb(0, 0.28, 0.17, 0.08)
      ..stopRgb(0.5, 0.48, 0.31, 0.15)
      ..stopRgb(1, 0.24, 0.14, 0.07);
    final dx = x1 - x0, dy = y1 - y0;
    final ln = math.sqrt(dx * dx + dy * dy) + 1e-6;
    final nx = -dy / ln, ny = dx / ln, w1 = w * 0.62;
    c.setSource(g);
    c.moveTo(x0 + nx * w / 2, y0 + ny * w / 2);
    c.curveTo(x0 + dx * 0.5 + nx * w * 0.45, y0 + dy * 0.5 + ny * w * 0.45, x1 + nx * w1 / 2,
        y1 + ny * w1 / 2, x1 + nx * w1 / 2, y1 + ny * w1 / 2);
    c.lineTo(x1 - nx * w1 / 2, y1 - ny * w1 / 2);
    c.curveTo(x1 - nx * w1 / 2, y1 - ny * w1 / 2, x0 + dx * 0.5 - nx * w * 0.45,
        y0 + dy * 0.5 - ny * w * 0.45, x0 - nx * w / 2, y0 - ny * w / 2);
    c.closePath();
    c.fill();
    c.arc(x1, y1, w1 / 2, 0, 2 * pi);
    c.fill();
    if (depth == 0) {
      tips.add((x1, y1, ang + sw));
      return;
    }
    final n = depth > 1 ? 2 : 3;
    for (var k = 0; k < n; k++) {
      final na = ang + (-0.55 + 1.1 * k / (n - 1)) + rnd.uniform(-0.15, 0.15);
      final nl = L * rnd.uniform(0.62, 0.78);
      branch(x1, y1, na, nl, w1, depth - 1, h0 + 1);
    }
  }

  // trunk with root flare
  rgb(c, const C3(0.3, 0.19, 0.09));
  c.moveTo(x - 22 * u, y + 2 * u);
  c.curveTo(x - 11 * u, y - 6 * u, x - 9 * u, y - 18 * u, x - 8 * u, y - 40 * u);
  c.lineTo(x + 8 * u, y - 40 * u);
  c.curveTo(x + 9 * u, y - 18 * u, x + 11 * u, y - 6 * u, x + 22 * u, y + 2 * u);
  c.closePath();
  c.fill();
  c.setLineWidth(1.1 * u);
  for (var k = 0; k < 6; k++) {
    final a_ = 0.55 + 0.4 * _sin(t * 2.2 + k);
    c.setRgba(1, 0.85, 0.35, a_ * glowa);
    final sx = x - 14 * u + k * 5.6 * u;
    c.moveTo(sx, y);
    final r1 = rnd.uniform(-4, 4), r2 = rnd.uniform(-3, 3);
    c.curveTo(sx * 0.7 + x * 0.3, y - 14 * u, x + r1 * u, y - 26 * u, x + r2 * u, y - 40 * u);
    c.stroke();
  }
  for (final ang in const [-0.62, -0.18, 0.25, 0.68]) {
    branch(x + ang * 8 * u, y - 38 * u, ang * 0.9, 26 * u, 9 * u, 3, 0);
  }
  // leaves at the tips
  for (var i = 0; i < tips.length; i++) {
    final (tx, ty, ta) = tips[i];
    for (var k = 0; k < 11; k++) {
      final la = ta + rnd.uniform(-2.2, 2.2) - pi / 2;
      final dist = rnd.uniform(2, 13) * u;
      final lx = tx + _cos(la) * dist, ly = ty + _sin(la) * dist * 0.8;
      final tw = 0.95 + 0.12 * _sin(t * 4 + i * 1.3 + k);
      final ll = rnd.uniform(7, 11) * u;
      final lang = la + rnd.uniform(-0.5, 0.5) + _sin(t * 3 + k) * 0.06;
      leaf(c, lx, ly, ll, lang, shade: tw);
    }
    if (i % 2 == 0) {
      glow(c, tx, ty, 14 * u, const C3(1, 0.95, 0.6), 0.35 * glowa * (0.7 + 0.3 * _sin(t * 3 + i)));
    }
  }
  if (eye > 0) {
    final ex = x, ey = y - 24 * u, e = math.min(1.0, eye);
    glow(c, ex, ey, 26 * u * e, const C3(1, 0.9, 0.4), 0.9);
    rgb(c, const C3(0.15, 0.08, 0.03));
    ell(c, ex, ey, 10 * u, 5.5 * u * e);
    c.fill();
    rgb(c, const C3(1, 0.85, 0.3));
    ell(c, ex, ey, 7.5 * u, 4.2 * u * e);
    c.fill();
    rgb(c, const C3(0.1, 0.05, 0));
    ell(c, ex, ey, 2 * u, 3.8 * u * e);
    c.fill();
  }
}
