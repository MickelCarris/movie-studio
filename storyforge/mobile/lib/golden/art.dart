// The Golden Seed characters and objects, copied line by line from the
// approved Episode 1 drawing code (art.py), so faces, clothes and the tree are
// exactly the same in every new video.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'creature.dart';
import 'arms.dart';
import 'birds.dart';
import 'cx.dart';
import 'faces.dart';
import 'hands.dart';
import 'motion.dart';
import 'wardrobe.dart';
import 'real.dart' show SceneLight;
import 'pyrandom.dart';

const skin = C3(0.66, 0.45, 0.32);
const skinD = C3(0.52, 0.33, 0.23);
const hair = C3(0.08, 0.06, 0.06);
const ink = C3(0.12, 0.07, 0.05);
const gold = C3(1.0, 0.80, 0.25);

double _sin(double x) => math.sin(x);
double _cos(double x) => math.cos(x);
double _tanh(double x) => (math.exp(2 * x) - 1) / (math.exp(2 * x) + 1);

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

/// Head turn of the face being drawn (-1 left .. 1 right); set by person(turn:).
double faceTurn = 0;
double _turnDx = 0;
double _lashSide = 1; // -1: left eye (lashes point left), 1: right eye

/// 0..1: how golden the eyes glow (a scripted moment only).
double eyeGold = 0;

void _eye(Cx c, double x, double y, double r, double blink, Look look, double wide) {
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
  c.setLineWidth(r * 0.12);
  rgb(c, const C3(0.1, 0.06, 0.05));
  ell(c, x, y, r, ry);
  c.stroke();
  c.setLineWidth(r * 0.24);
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
  final wasPainted = c.painted;
  c.painted = false; // eyes and lips have their own shading
  // head turned towards the person being spoken to (2D three-quarter turn):
  // features slide that way, the far eye gets narrower and closer to the nose
  final turn = faceTurn.clamp(-1.0, 1.0);
  hx = hx + turn * r * 0.2;
  _turnDx = turn * r * 0.2;
  if (turn != 0) look = (look.$1 + turn * 0.45, look.$2);
  if (expr == 'confused') look = (look.$1 * 0.5 - 0.3, -0.55);
  final er = r * 0.2 * eyeScale, ey = hy + r * 0.02, sep = r * 0.42;
  double sepOf(int s) => sep * (1 - 0.28 * math.max(0, turn * s));
  double erOf(int s) => er * (1 - 0.25 * math.max(0, turn * s));
  final wide = (const {'surprised': 1.25, 'dazed': 0.8, 'angry': 0.9, 'blank': 0.72, 'smug': 0.6, 'confused': 1.05}[expr] ?? 1.0) * eyeFlat;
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
  final my = hy + r * 0.52, mw0 = r * 0.26;
  _lastMouth = mouth;
  if (mouth > 0.04) {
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
    if (eyeLashes) {
      c.setRgba(0.72, 0.32, 0.3, 0.55);
      ell(c, hx, my + r * 0.075, mw * 0.55, r * 0.045);
      c.fill();
    }
    c.setLineWidth(r * 0.05);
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
  c.painted = wasPainted;
}


/// Hair strands from the parting and a band of shine where the light hits.

/// A soft dab of paint on the figure only (never on what is behind it).
void _dab(Cx c, double x, double y, double rx, double ry, C3 k, double a, double blur, {double ang = 0}) {
  final m = c.ctm, z = math.sqrt(m.det().abs());
  c.cv.save();
  c.cv.transform(m.m4());
  c.cv.translate(x, y);
  if (ang != 0) c.cv.rotate(ang);
  c.cv.drawOval(
      ui.Rect.fromCenter(center: ui.Offset.zero, width: rx * 2, height: ry * 2),
      ui.Paint()
        ..blendMode = ui.BlendMode.srcATop
        ..maskFilter = blur * z > 0.4 ? ui.MaskFilter.blur(ui.BlurStyle.normal, blur) : null
        ..color = col(k.r, k.g, k.b, a));
  c.cv.restore();
}

/// Fine hairs along a lock from (x0,y0) over (x1,y1), (x2,y2) to (x3,y3).
void _strands(Cx c, double x0, double y0, double x1, double y1, double x2, double y2, double x3, double y3, double w, C3 hairC, {int n = 9}) {
  final light = hairC.r + hairC.g + hairC.b > 1.8;
  for (var i = 0; i < n; i++) {
    final q = (i + 0.5) / n * 2 - 1, lit = -q * (c.lightX < 0 ? 1 : -1); // the lit side has the brighter hairs
    final k = light ? 0.62 + 0.3 * ((i * 7) % 5) / 5 : 0.16 + 0.17 * math.max(0, lit + 0.35) + 0.05 * ((i * 7) % 3);
    c.setRgba(k * 1.06, k * 0.98, k * (light ? 1 : 0.92), (light ? 0.5 : 0.5) * (0.6 + 0.4 * ((i * 5) % 4) / 3));
    c.setLineWidth(w * (0.03 + 0.035 * ((i * 3) % 4) / 3));
    c.moveTo(x0 + q * w * 0.4, y0);
    c.curveTo(x1 + q * w * 0.44, y1, x2 + q * w * 0.4, y2, x3 + q * w * 0.28, y3);
    c.stroke();
  }
}

void hairSheen(Cx c, double hx, double hy, double r, C3 hairC, {double partY = -0.72}) {
  // strands run along the head, parallel to the hairline, from each temple to the parting
  final light = hairC.r + hairC.g + hairC.b > 1.8;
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

/// Arms and hands drawn outside a figure get the same paint.
bool _alone(Cx c, void Function() draw) {
  if (c.painted || !paintedFigures || figureLight == null) return false;
  c.painted = true;
  c.lightX = figureLight!.dx;
  c.lightY = figureLight!.dy;
  c.lightCol = figureLight!.color;
  draw();
  c.painted = false;
  return true;
}

void taper(Cx c, double x0, double y0, double x1, double y1, double w0, double w1, C3 k,
    {C3 line = ink, double out = 0}) {
  if (_alone(c, () => taper(c, x0, y0, x1, y1, w0, w1, k, line: line, out: out))) return;
  if (out != 0) taper(c, x0, y0, x1, y1, w0 + (c.painted ? out * 0.6 : out), w1 + (c.painted ? out * 0.6 : out), line);
  final dx = x1 - x0, dy = y1 - y0;
  final L = math.sqrt(dx * dx + dy * dy) + 1e-6;
  final nx = -dy / L, ny = dx / L;
  rgb(c, k);
  c.newPath();
  c.moveTo(x0 + nx * w0 / 2, y0 + ny * w0 / 2);
  c.lineTo(x1 + nx * w1 / 2, y1 + ny * w1 / 2);
  c.lineTo(x1 - nx * w1 / 2, y1 - ny * w1 / 2);
  c.lineTo(x0 - nx * w0 / 2, y0 - ny * w0 / 2);
  c.closePath();
  if (c.painted) {
    // one rounded limb, so the light runs along all of it
    final a = math.atan2(ny, nx);
    c.newPath();
    c.arc(x0, y0, w0 / 2, a, a + pi);
    c.arc(x1, y1, w1 / 2, a + pi, a + 2 * pi);
    c.closePath();
    c.fill();
    return;
  }
  c.fill();
  c.arc(x0, y0, w0 / 2, 0, 2 * pi);
  c.fill();
  c.arc(x1, y1, w1 / 2, 0, 2 * pi);
  c.fill();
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
  if (_alone(c, () => hand(c, x, y, r, ang, k, thumb, curl))) return;
  if (paintedFigures) {
    final open = handShape('flat'), shut = handShape('hold'), q = curl.clamp(0.0, 1.0);
    return drawHand(c, x, y, r * 1.08, ang, [for (var i = 0; i < 16; i++) open[i] + (shut[i] - open[i]) * q], k, thumb);
  }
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
    rgb(c, col);
    c.moveTo(-r * 0.58 - out, -r * 0.55);
    c.curveTo(-r * 0.66 - out, -r * 0.05, -r * 0.62 - out, r * 0.32 + out, -r * 0.5, r * 0.42 + out);
    c.lineTo(r * 0.5, r * 0.42 + out);
    c.curveTo(r * 0.62 + out, r * 0.32 + out, r * 0.66 + out, -r * 0.05, r * 0.58 + out, -r * 0.55);
    c.curveTo(r * 0.3, -r * 0.7 - out, -r * 0.3, -r * 0.7 - out, -r * 0.58 - out, -r * 0.55);
    c.closePath();
    c.fill();
    for (var i = 0; i < 4; i++) {
      final x0 = fx[i] * r, y0 = r * 0.32, L = fl[i] * r * (1 - 0.45 * curl);
      final x1 = x0 * (1 + 0.12 * (1 - curl)), y1 = y0 + L;
      taper(c, x0, y0, x1, y1, r * 0.3 + out * 2, r * 0.25 + out * 2, col);
    }
    final tx0 = thumb * r * 0.5, ty0 = -r * 0.2;
    final tx1 = thumb * r * (0.98 - 0.35 * curl), ty1 = r * (0.3 + 0.2 * curl);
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
    c.lineTo(xm * 1.05, r * (0.42 + 0.3 * (1 - 0.5 * curl)));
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
  /// A look-alike: throws no shadow, and never blinks.
  final bool noShadow, stare;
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
    this.noShadow = false,
    this.stare = false,
    this.creature,
  });

  /// A creature as a look, so every scene can use it like a person.
  /// The same look with the sleeves of [k] (clothes differ from the side).
  CharLook withSleeve(C3 k) => CharLook(body: body, skin: skin, skinD: skinD, top: top, bottom: bottom, sleeve: k, accent: accent, accent2: accent2, jewel: jewel);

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

/// The light of the place, set by the scene: people take its colour and throw
/// their shadow on the ground. Null = plain studio light (pictures, previews).
SceneLight? figureLight;

/// Off while someone jumps, sits or lies (their feet are not on the ground).
bool figureShadow = true;

/// Whose shadow has gone, in the shot being drawn.
Set<CharLook> shadowGone = const {};

void _own(CharLook? k, void Function() draw) {
  final was = figureShadow;
  if (k != null && (k.noShadow || shadowGone.contains(k))) figureShadow = false;
  try {
    draw();
  } finally {
    figureShadow = was;
  }
}

/// A colour as it looks in the air of the place (for arms drawn on top of a figure).
C3 inAir(C3 k) {
  final l = figureLight;
  if (l == null || l.tint == 0) return k;
  final t = l.tint * 0.46, a = l.ambient;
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

/// Characters painted with light and volume (false = the flat look of Episode 1).
bool paintedFigures = true;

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
  final was = c.painted;
  c.painted = paintedFigures;
  if (light != null) {
    c.lightX = light.dx;
    c.lightY = light.dy;
    c.lightCol = light.color;
  }
  try {
    draw();
  } finally {
    c.painted = was;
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
        ..color = col(light.ambient.r, light.ambient.g, light.ambient.b, light.tint * 0.46));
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
    Map<int, (double, double, String)>? hands,
    double seedr = 0,
    double flip = 1,
    bool stick = true,
    bool back = false,
    double turn = 0,
    Map<int, double>? feet,
    double crouch = 0}) {
  final cr = charLook?.creature;
  if (cr != null) {
    drawCreature(c, cr, x, y, h,
        t: t, mouth: mouth, blink: blink, expr: expr, look: look, arm: arm, flip: flip, turn: turn);
    return;
  }
  final lb = (charLook ?? CharLook.preset(who)).body;
  faceTurn = turn * flip;
  eyeLashes = lb == 'malli' || lb == 'grandma';
  if (charLook?.stare ?? false) blink = 0;
  _own(charLook, () => _shadeLayer(c, x, y, h, flip, () => _personRaw(c, who, x, y, h,
      charLook: charLook, t: t, mouth: mouth, blink: blink, expr: expr, pose: pose, walk: walk, look: look,
      arm: arm, hands: hands, seedr: seedr, flip: flip, stick: stick, back: back, feet: feet, crouch: crouch)));
  faceTurn = 0;
  _turnDx = 0;
}

/// The step of a figure that comes straight at us: (phase of the walk, how
/// lively 0..1, running). Set by [personToward] only.
(double, double, bool)? _coming;

/// Somebody walks or runs straight towards us, drawn [h] high standing at
/// ([x], [y]). [phase] counts full cycles (two steps), [live] fades the steps in and out.
void personToward(ui.Canvas cv, String who, double x, double y, double h,
    {required double phase, bool run = false, double live = 1, CharLook? charLook, double t = 0, double mouth = 0, double blink = 0, String expr = 'smile', Look look = (0, 0)}) {
  // drawn at one size and then brought near, so that cloth and hair feel the
  // steps and not the growing picture
  const big = 600.0, ox = 640.0, oy = 660.0;
  final k = h / big, ph = phase * 2 * pi, u = big / 100, marks = focusMarks.length;
  final rec = ui.PictureRecorder();
  final c = Cx(ui.Canvas(rec), Aff.identity);
  final sway = _sin(ph) * (run ? 1.1 : 2.0) * u * live, hop = run ? math.pow(math.max(0.0, -_cos(2 * ph)), 1.0) * 4.0 * u * live : 0.0;
  _coming = (phase, live, run);
  final hands = <int, (double, double, String)>{};
  for (final s in const [-1, 1]) {
    // each arm goes with the leg of the other side
    final f = -_cos(ph + (s == 1 ? pi : 0) - 0.15) * live, on = math.max(0.0, f), off = math.max(0.0, -f);
    hands[s] = run
        ? (4.5 - 7.0 * on + 3.0 * off + 1.5 * (1 - live), 13.0 - 7.0 * on + 3.5 * off + 8 * (1 - live), 'fist')
        : (4.0 - 4.6 * on + 1.6 * off, 21.4 - 6.0 * on - 1.8 * off, 'rest');
  }
  try {
    person(c, who, ox + sway, oy - hop, big, charLook: charLook, t: t, mouth: mouth, blink: blink, expr: expr, look: look, hands: hands, stick: !run, turn: 0.10 * _sin(ph + 0.4) * live,
        crouch: (run ? 0.42 : 0.2) * (0.5 + 0.5 * _cos(2 * ph)) * live);
  } finally {
    _coming = null;
  }
  final pic = rec.endRecording();
  cv.save();
  cv.translate(x, y);
  cv.scale(k);
  cv.translate(-ox, -oy);
  cv.drawPicture(pic);
  cv.restore();
  pic.dispose();
  for (var i = marks; i < focusMarks.length; i++) {
    final (a, b, r) = focusMarks[i];
    focusMarks[i] = (x + (a - ox) * k, y + (b - oy) * k, r * k);
  }
}

/// A curve through points moved by [q] (cloth or hair in motion).
void _to(Cx c, Pt Function(double, double) q, double x, double y) {
  final p = q(x, y);
  c.lineTo(p.$1, p.$2);
}

void _curve(Cx c, Pt Function(double, double) q, double ax, double ay, double bx, double by, double x, double y) {
  final a = q(ax, ay), b = q(bx, by), p = q(x, y);
  c.curveTo(a.$1, a.$2, b.$1, b.$2, p.$1, p.$2);
}

void _from(Cx c, Pt Function(double, double) q, double x, double y) {
  final p = q(x, y);
  c.moveTo(p.$1, p.$2);
}

void _fold(Cx c, Pt Function(double, double) q, double x0, double y0, double cx, double cy, double x1, double y1, double w, {double a = 0.28}) {
  final p = q(x0, y0), m = q(cx, cy), e = q(x1, y1);
  fold(c, p.$1, p.$2, m.$1, m.$2, e.$1, e.$2, w, a: a);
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
    Map<int, (double, double, String)>? hands,
    double seedr = 0,
    double flip = 1,
    bool stick = true,
    bool back = false,
    Map<int, double>? feet,
    double crouch = 0}) {
  final lk = charLook ?? CharLook.preset(who);
  final body = lk.body;
  final u = h / 100.0, lw = u * 0.7;
  c.save();
  c.translate(x, y);
  c.scale(flip, 1);
  c.translate(-x, -y);
  final chub = body == 'bala' ? 1.3 : 1.0;
  // the body has weight: it shifts from foot to foot, trails a start, tips over
  // a stop, and the knees give when it lands
  final mo = watch(c, lk, x, y, u), up = flip * mo.mirror;
  final shift = back || pose == 'kneel' ? 0.0 : _tanh(1.9 * _sin(t * 0.62 + lk.top.r * 9 + lk.hair.r * 5)) * 0.75 * u * mo.awake;
  final chestX = x + shift + mo.lag * 0.55 * u * up, headX = x + shift * 0.55 + mo.lag * u * up;
  final dip = pose == 'kneel' ? 0.0 : (mo.dip + crouch * 6) * u;
  var hx = headX, hy = y - (c.painted ? headUp : 77) * u + dip * 1.15;
  final r = c.painted ? headSize(body) * u : 14 * u * (body == 'bala' ? 1.06 : 1.0);
  markFocus(c, hx, hy, r);
  final breathe = _sin(t * 2.2) * 0.6 * u;
  final kneel = pose == 'kneel';
  // in shorts one sees the thighs: upright on the knees, not sunk into the ground
  final down = body == 'bala' ? 20.0 : 30.0;
  if (kneel) hy += down * u;
  hy += breathe;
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
    final q = mo.cloth('tail', hx + r * 0.55 * fw, hx + r * 0.55 * fw, hy - r * 0.75, hx + r * 1.05 * fw, hx + r * 1.05 * fw, hy + r * 2.0, cols: 1, stiff: 34, drag: 1.4, calm: 5.5, g: 0.8, most: 9);
    if (c.painted) {
      plait(c, [q(hx + r * 0.6 * fw, hy - r * 0.75), q(hx + r * 1.35 * fw, hy - r * 0.4), q(hx + r * 1.25 * fw, hy + r * 1.1), q(hx + r * 1.05 * fw, hy + r * 2.0)], r * 0.46, lk.hair, lk.accent2, turns: 0, bow: false);
    }
    _from(c, q, hx + r * 0.55 * fw, hy - r * 0.75);
    _curve(c, q, hx + r * 1.35 * fw, hy - r * 0.4, hx + r * 1.25 * fw, hy + r * 1.1, hx + r * 1.05 * fw, hy + r * 2.0);
    c.painted ? c.newPath() : c.stroke();
    rgb(c, lk.accent2);
    ell(c, hx + r * 0.98 * fw, hy - r * 0.6, r * 0.2, r * 0.14);
    c.fill();
  } else if (body == 'malli' && hs == 'buns') {
    rgb(c, lk.hair);
    for (final s in const [-1, 1]) {
      ell(c, hx + s * r * 0.62 * fw, hy - r * 0.92 * fh, r * 0.34, r * 0.32);
      c.fill();
    }
  } else if (body == 'malli' && hs == 'braids' && !(back && c.painted)) {
    for (final s in const [-1, 1]) {
      final bx = hx + s * r * 0.85;
      c.setLineWidth(r * 0.36);
      rgb(c, lk.hair);
      c.setLineCap(ui.StrokeCap.round);
      final q = mo.cloth('braid$s', bx, bx, hy, bx + s * r * 0.2, bx + s * r * 0.2, hy + r * 2.9, cols: 1, stiff: s > 0 ? 33 : 30, drag: 1.4, calm: 5.5, g: 0.85, most: 9);
      final (p1x, p1y) = q(bx + s * r * 0.35, hy + r * 1.2);
      final (p2x, p2y) = q(bx + s * r * 0.15, hy + r * 2.2);
      final (p3x, p3y) = q(bx + s * r * 0.2, hy + r * 2.9);
      if (c.painted) {
        plait(c, [(bx, hy), (p1x, p1y), (p2x, p2y), (p3x, p3y)], r * 0.44, lk.hair, lk.accent2, turns: 9);
        continue;
      }
      c.moveTo(bx, hy);
      c.curveTo(p1x, p1y, p2x, p2y, p3x, p3y);
      c.stroke();
      if (c.painted) {
        _strands(c, bx, hy, p1x, p1y, p2x, p2y, p3x, p3y, r * 0.36, lk.hair);
        // a band of shine where the hair bends
        _dab(c, p1x - s * r * 0.19, p1y + r * 0.05, r * 0.13, r * 0.3, const C3(0.75, 0.72, 0.7), 0.16, r * 0.07);
      }
      rgb(c, lk.accent2);
      ell(c, p3x, p3y + r * 0.05, r * 0.2, r * 0.13);
      c.fill();
    }
  }
  if (body == 'grandma' && c.painted && back) {
  } else if (body == 'grandma' && c.painted) {
    bun(c, hx, hy - r * 1.02, r * 0.42, lk.hair);
  } else if (body == 'grandma') {
    rgb(c, lk.hair);
    ell(c, hx, hy - r * 0.95, r * 0.42, r * 0.33);
    c.fill();
    // outline: grey around white hair, near-black around dark hair (Valli)
    rgb(c, lk.hair.r + lk.hair.g + lk.hair.b > 1.8 ? const C3(0.6, 0.6, 0.6) : const C3(0.02, 0.01, 0.01));
    c.setLineWidth(lw);
    ell(c, hx, hy - r * 0.95, r * 0.42, r * 0.33);
    c.stroke();
  }
  final knees = <int, double>{};
  // ---- legs
  final hipy = y - 35 * u, ph = walk * 2 * pi;
  final legw = 6.5 * u * chub;
  if (kneel && c.painted && body == 'bala') {
    for (final s in const [-1, 1]) {
      final kx = x + s * 6.8 * u, hipX = x + s * 5.4 * u;
      // the foot shows a little behind, then the shin on the ground, the thigh in the shorts
      limb(c, [(kx + s * 5.2 * u, y - 2.4 * u, 4.2 * u), (kx + s * 1.5 * u, y - 3.0 * u, 6.0 * u)], lk.skinD, u);
      limb(c, [(hipX, y - 17 * u, 10.5 * u), ((hipX + kx) / 2, y - 10 * u, 10.0 * u), (kx, y - 4.2 * u, 8.6 * u)], lk.skin, u);
      limb(c, [(hipX, y - 19 * u, 12.2 * u), ((hipX + kx) / 2 + s * 0.2 * u, y - 12 * u, 12.0 * u), (kx - s * 0.4 * u, y - 8.4 * u, 11.4 * u)], lk.bottom, u);
    }
  } else if (kneel) {
    rgb(c, lk.skinD);
    ell(c, x - 9 * u, y - 2 * u, 6 * u, 3 * u);
    c.fill();
    ell(c, x + 9 * u, y - 2 * u, 6 * u, 3 * u);
    c.fill();
  } else {
    if (c.painted && body == 'malli') skirtInside(c, lk, x + shift * 0.5, y, u);
    final coming = _coming;
    if (coming != null) {
      final (cp, live, run) = coming;
      double fwd(int s) => _cos(cp * 2 * pi + (s == 1 ? pi : 0));
      // the leg behind first, the one that comes forward over it
      for (final s in fwd(-1) < fwd(1) ? const [-1, 1] : const [1, -1]) {
        final a = cp * 2 * pi + (s == 1 ? pi : 0), f = _cos(a) * live;
        // on the ground it goes back under the body; then the heel comes up, the knee forward
        final up_ = math.max(0.0, -_sin(a + (run ? 0.35 : 0.1))) * live, w = chub;
        final footX = x + s * (run ? 2.6 : 3.4) * u, gy = y + (run ? 2.2 : 1.6) * f * u - up_ * (run ? 15 : 6.5) * u;
        final knee = math.max(0.0, -_sin(a + 0.75)) * live;
        final hipX = x + s * 4.5 * u * chub, kneeX = x + s * (3.9 + 0.9 * knee) * u, kneeY = hipy + dip + (17 - (run ? 6.5 : 3.0) * knee) * u;
        final near = 1 + 0.07 * f + 0.06 * knee;
        knees[s] = 0;
        limb(c, [(hipX, hipy + dip - 1 * u, 7.6 * w * u), ((hipX + kneeX) / 2, (hipy + dip + kneeY) / 2, 7.0 * w * u), (kneeX, kneeY - 1 * u, 5.9 * w * near * u), (kneeX + (footX - kneeX) * 0.4 + s * 0.35 * u, kneeY + (gy - kneeY) * 0.4, 5.8 * w * u), (footX, gy - 3.4 * u, 3.9 * w * near * u)], lk.skin, u);
        footFront(c, footX + s * 0.3 * u, gy - 1.4 * u, s.toDouble(), u * (0.92 + 0.08 * w) * near, lk.skin, turn: 0);
        if (body == 'malli' || body == 'grandma') bangles(c, footX, gy - 4.6 * u, pi / 2, 3.9 * u, u, [lk.jewel, lk.jewel]);
      }
    }
    for (final (s, phase) in coming != null ? const <(int, double)>[] : const [(-1, 0.0), (1, pi)]) {
      final sw = _sin(ph + phase) * (walk != 0 ? 12 * u : 0);
      final lift = feet?[s] ?? 0.0, footX = x + s * (4.5 - 1.5 * lift) * u + sw, gy = y - 10 * u * lift;
      // the knee bends out when the body sinks, the hip goes with the weight
      final hipX = x + shift * 0.8 + s * 4.5 * u * chub, kneeX = x + shift * 0.35 + s * 4.6 * u + sw * 0.5 + s * (math.max(0, dip) * 0.9 + lift * 5.5 * u) * (body == 'murugan' || body == 'grandma' ? 0.35 : 1), kneeY = hipy + 17 * u + dip * 0.55 - lift * 6 * u;
      if (c.painted) {
        knees[s] = s * (kneeX - x) - 4.6 * u;
        final w = chub;
        limb(c, [(hipX, hipy + dip - 1 * u, 7.6 * w * u), ((hipX + kneeX) / 2, (hipy + dip + kneeY) / 2, 6.9 * w * u), (kneeX, kneeY - 1 * u, 5.7 * w * u), (kneeX + (footX - kneeX) * 0.35 + s * 0.35 * u, kneeY + (gy - kneeY) * 0.36, 5.9 * w * u), (footX, gy - 3.4 * u, 3.9 * w * u)], lk.skin, u);
        footFront(c, footX + s * 0.3 * u, gy - 1.4 * u, s.toDouble(), u * (0.92 + 0.08 * w), lk.skin, turn: s * 0.5 * lift);
        if (body == 'malli' || body == 'grandma') {
          bangles(c, footX, gy - 4.6 * u, pi / 2, 3.9 * u, u, [lk.jewel, lk.jewel]);
        }
        continue;
      }
      taper(c, hipX, hipy + dip, kneeX, kneeY, legw * 1.1, legw * 0.85, lk.skin, out: 1.3 * u);
      taper(c, kneeX, kneeY, footX, gy - 3 * u,
          legw * 0.85, legw * 0.65, lk.skin, out: 1.3 * u);
      rgb(c, lk.skin);
      c.save();
      c.translate(footX + s * 1.5 * u, gy - 1.5 * u);
      if (lift != 0) c.rotate(s * 0.5 * lift);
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
        ell(c, footX, gy - 5 * u, 3.6 * u, 1.2 * u);
        c.stroke();
      }
    }
  }
  // ---- body
  final shy = y - 62 * u + (kneel ? down * u : 0) + breathe + dip;
  hx = chestX;
  // a lifted arm pulls the shirt up on its side
  final liftL = mo.lift[(-flip).round()]! * u, liftR = mo.lift[flip.round()]! * u;
  double tw = 10 * u;
  if (c.painted) {
    tw = (body == 'bala' ? 12 : body == 'murugan' ? 11 : 10) * u;
    neck(c, lk, (hx + headX) / 2, hy, shy, r, u);
    frontDress(c, lk, mo, u, hx: hx, shy: shy, x: x, y: y, hips: x + shift * 0.8, liftL: liftL, liftR: liftR, back: back, kneel: kneel, knees: knees);
  } else if (body == 'malli') {
    final hem = shy + 31 * u + (!kneel ? 0 : -6 * u);
    final top_ = shy + 12 * u;
    final q = mo.cloth('skirt', hx - 10 * u, hx + 10 * u, top_, x - 18 * u, x + 18 * u, hem, stiff: 88, drag: 4.6, g: 0.55, most: 13);
    _from(c, q, hx - 10 * u, top_);
    _to(c, q, hx + 10 * u, top_);
    _curve(c, q, hx + 13 * u, shy + 20 * u, x + 17 * u, hem - 4 * u, x + 18 * u, hem);
    _curve(c, q, x + 8 * u, hem + 3 * u, x - 8 * u, hem + 3 * u, x - 18 * u, hem);
    _curve(c, q, x - 17 * u, hem - 4 * u, hx - 13 * u, shy + 20 * u, hx - 10 * u, top_);
    c.closePath();
    fillStroke(c, lk.bottom, lw: lw);
    for (final k in const [-12.0, -6.0, 0.0, 6.0, 12.0]) {
      _fold(c, q, hx + k * 0.55 * u, shy + 15 * u, hx + k * 0.8 * u, shy + 22 * u, x + k * 1.1 * u, hem - 1 * u, (0.7 + 0.5 * q.swing) * u, a: 0.28 + 0.16 * q.swing);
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
    _from(c, q, x - 17.5 * u, hem - 1.5 * u);
    _curve(c, q, x - 8 * u, hem + 1.5 * u, x + 8 * u, hem + 1.5 * u, x + 17.5 * u, hem - 1.5 * u);
    c.stroke();
    tw = 10 * u;
  } else if (body == 'bala') {
    final loose = mo.cloth('shirt', hx - 12 * u, hx + 12 * u, shy, x - 14 * u, x + 14 * u, shy + 27 * u, stiff: 190, drag: 4, g: 0.3, most: 4);
    Pt q(double px, double py) {
      final (ax, ay) = loose(px, py);
      final v = ((py - shy) / (27 * u)).clamp(0.0, 1.0), f = ((px - hx) / (28 * u) + 0.5).clamp(0.0, 1.0);
      return (ax, ay - (liftL * (1 - f) + liftR * f) * 2.4 * v);
    }

    void bodyPath() {
      c.moveTo(hx - 12 * u, shy);
      _curve(c, q, hx - 18 * u, shy + 10 * u, x - 18 * u, shy + 22 * u, x - 14 * u, shy + 27 * u);
      _curve(c, q, x - 5 * u, shy + 27 * u, x + 5 * u, shy + 27 * u, x + 14 * u, shy + 27 * u);
      _curve(c, q, x + 18 * u, shy + 22 * u, hx + 18 * u, shy + 10 * u, hx + 12 * u, shy);
      c.closePath();
    }

    // the shirt hangs over the shorts
    rgb(c, lk.bottom);
    c.rectangle(x + shift * 0.8 - 14 * u, shy + 22 * u, 28 * u, 13 * u);
    fillStroke(c, lk.bottom, lw: lw);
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
      // the stripes bend with the cloth
      final y0 = shy + 4 * u + k * 5 * u;
      _from(c, q, hx - 20 * u, y0);
      _curve(c, q, hx - 7 * u, y0, hx + 7 * u, y0, hx + 20 * u, y0);
      _to(c, q, hx + 20 * u, y0 + 1.8 * u);
      _curve(c, q, hx + 7 * u, y0 + 1.8 * u, hx - 7 * u, y0 + 1.8 * u, hx - 20 * u, y0 + 1.8 * u);
      c.closePath();
      c.fill();
    }
    c.restore();
    tw = 12 * u;
  } else if (body == 'grandma') {
    final hang = mo.cloth('saree', hx - 12.5 * u, hx + 12.5 * u, shy + 20 * u, x - 15 * u, x + 15 * u, y - 2 * u, stiff: 105, drag: 4.2, g: 0.4, most: 8, legs: (_) => (x - 10.5 * u, x + 10.5 * u));
    Pt q(double px, double py) => py <= shy + 20 * u ? (px, py) : hang(px, py);
    c.setSource(shadeGrad(hx - 14 * u, shy, hx + 14 * u, shy, lk.top, 0.75));
    c.moveTo(hx - 10 * u, shy);
    c.curveTo(hx - 3 * u, shy - 1.5 * u, hx + 3 * u, shy - 1.5 * u, hx + 10 * u, shy);
    _curve(c, q, hx + 14 * u, shy + 12 * u, x + 13 * u, y - 20 * u, x + 15 * u, y - 2 * u);
    _curve(c, q, x + 5 * u, y, x - 5 * u, y, x - 15 * u, y - 2 * u);
    _curve(c, q, x - 13 * u, y - 20 * u, hx - 14 * u, shy + 12 * u, hx - 10 * u, shy);
    c.closePath();
    c.fillPreserve();
    rgb(c, ink);
    c.setLineWidth(lw);
    c.stroke();
    // saree pleats fanning from the waist to the hem, and a waist tuck
    for (final k in const [-4.0, -1.5, 1.0, 3.5, 6.0]) {
      _fold(c, q, hx + k * u, y - 30 * u + dip, x + k * 1.3 * u, y - 16 * u, x + k * 1.7 * u, y - 3 * u, (0.8 + 0.4 * hang.swing) * u, a: 0.3 + 0.12 * hang.swing);
    }
    fold(c, hx - 12 * u, shy + 20 * u, hx, shy + 23 * u, hx + 12 * u, shy + 20 * u, 0.8 * u, a: 0.22);
    rgb(c, lk.accent2);
    c.setLineWidth(2.5 * u);
    c.setLineCap(ui.StrokeCap.butt);
    _from(c, q, x - 14.9 * u, y - 4.75 * u);
    _curve(c, q, x - 5 * u, y - 4.4 * u, x + 5 * u, y - 4.4 * u, x + 14.9 * u, y - 4.75 * u);
    c.stroke();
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
    final q = mo.cloth('veshti', hx - 13 * u, hx + 13 * u, shy + 27 * u, x - 12 * u, x + 12 * u, y - 2 * u, stiff: 100, drag: 4.4, g: 0.4, most: 8, legs: (_) => (x - 10.5 * u, x + 10.5 * u));
    rgb(c, lk.bottom);
    // tucked in under the shirt, so nothing opens when the arms go up
    c.moveTo(hx - 13 * u, shy + 27 * u);
    c.lineTo(hx - 12 * u, shy + 20 * u);
    c.lineTo(hx + 12 * u, shy + 20 * u);
    c.lineTo(hx + 13 * u, shy + 27 * u);
    _curve(c, q, hx + 12.7 * u, y - 24 * u, x + 12.3 * u, y - 13 * u, x + 12 * u, y - 2 * u);
    _curve(c, q, x + 4 * u, y - 2 * u, x - 4 * u, y - 2 * u, x - 12 * u, y - 2 * u);
    _curve(c, q, x - 12.3 * u, y - 13 * u, hx - 12.7 * u, y - 24 * u, hx - 13 * u, shy + 27 * u);
    c.closePath();
    fillStroke(c, lk.bottom, lw: lw);
    // veshti: front overlap fold and soft vertical folds
    _fold(c, q, hx + 2 * u, shy + 28 * u, x + 3 * u, y - 18 * u, x + 5 * u, y - 3 * u, 0.9 * u, a: 0.3);
    for (final k in const [-8.0, -4.0, 8.0]) {
      _fold(c, q, hx + k * u, shy + 30 * u, x + k * 1.05 * u, y - 16 * u, x + k * 1.1 * u, y - 4 * u, (0.6 + 0.5 * q.swing) * u, a: 0.18 + 0.14 * q.swing);
    }
    final loose = mo.cloth('shirt', hx - 12 * u, hx + 12 * u, shy, x - 14 * u, x + 14 * u, shy + 28 * u, stiff: 170, drag: 4, g: 0.3, most: 4.5);
    Pt w(double px, double py) {
      final (ax, ay) = loose(px, py);
      final v = ((py - shy) / (28 * u)).clamp(0.0, 1.0), f = ((px - hx) / (28 * u) + 0.5).clamp(0.0, 1.0);
      return (ax, ay - (liftL * (1 - f) + liftR * f) * 2.6 * v);
    }

    c.setSource(shadeGrad(hx - 14 * u, shy, hx + 14 * u, shy, lk.top, 0.85));
    c.moveTo(hx - 12 * u, shy);
    c.curveTo(hx - 4 * u, shy - 1.5 * u, hx + 4 * u, shy - 1.5 * u, hx + 12 * u, shy);
    _curve(c, w, hx + 15 * u, shy + 8 * u, x + 15 * u, shy + 20 * u, x + 14 * u, shy + 28 * u);
    _curve(c, w, x + 5 * u, shy + 29.5 * u, x - 5 * u, shy + 29.5 * u, x - 14 * u, shy + 28 * u);
    _curve(c, w, x - 15 * u, shy + 20 * u, hx - 15 * u, shy + 8 * u, hx - 12 * u, shy);
    c.closePath();
    c.fillPreserve();
    rgb(c, ink);
    c.setLineWidth(lw);
    c.stroke();
    rgb(c, const C3(0.6, 0.6, 0.6));
    for (var k = 0; k < 4; k++) {
      final (bx, by) = w(hx, shy + 5 * u + k * 6 * u);
      ell(c, bx, by, 0.9 * u, 0.9 * u);
      c.fill();
    }
    c.setLineWidth(5 * u);
    rgb(c, lk.accent);
    final towel = mo.cloth('towel', hx + 8 * u, hx + 8 * u, shy - 1 * u, hx + 14 * u, hx + 14 * u, shy + 24 * u, cols: 1, stiff: 60, drag: 5, g: 0.8, most: 12);
    _from(c, towel, hx + 8 * u, shy - 1 * u);
    _curve(c, towel, hx + 14 * u, shy + 6 * u, hx + 15 * u, shy + 16 * u, hx + 14 * u, shy + 24 * u);
    c.stroke();
    tw = 11 * u;
  }
  if (c.painted) {
    // the head keeps the light off the chest
    if (!back) _dab(c, hx + 1.5 * u, shy + 1.5 * u, 10.5 * u * chub, 4 * u, const C3(0.12, 0.04, 0.02), 0.32, 1.9 * u);
  }
  if (!back && !c.painted) {
    // creases from the armpit to the waist, where a lifted arm pulls the cloth
    for (final (sd, lift) in [(-1, liftL / u), (1, liftR / u)]) {
      if (lift < 0.08) continue;
      final near_ = body == 'malli' ? 8.5 : 10.5;
      fold(c, hx + sd * near_ * u, shy + 5 * u, hx + sd * near_ * 0.75 * u, shy + 9 * u, hx + sd * near_ * 0.42 * u, shy + 12.5 * u, 0.7 * u, a: 0.3 * lift);
      fold(c, hx + sd * near_ * u, shy + 7.5 * u, hx + sd * near_ * 0.85 * u, shy + 13 * u, hx + sd * near_ * 0.62 * u, shy + (body == 'malli' ? 13.5 : 19) * u, 0.6 * u, a: 0.24 * lift);
    }
  }
  // ---- arms
  final a = arm ?? const <int, double>{};
  for (final s in const [-1, 1]) {
    final sx = hx + s * tw * 0.95, sy = shy + 3 * u;
    final ang = a[s] ?? (walk == 0 ? 0.15 : 0.15 + _sin(ph + (s == 1 ? pi : 0)) * 0.5);
    shoulderPos[s] = (x + flip * (sx - x), sy);
    if (ang.isNaN && hands?[s] == null) continue; // the caller draws this arm itself (hugs)
    // that hand has the stick, unless an action needs it (then there is no angle to hang at)
    final cane = lk.stick && s == 1 && stick && !ang.isNaN;
    final told = cane ? null : hands?[s];
    // hanging: a little in front of the body, the elbow never quite straight
    final raised = ang.abs() > 0.62;
    final to = told != null
        ? (sx + s * told.$1 * u, sy + told.$2 * u)
        : (sx + s * (_sin(ang) * (raised ? 21.2 : 20.4) + (raised ? 0 : 0.9)) * u, sy + _cos(ang) * (raised ? 21.2 : 21.8) * u);
    final (ex, ey) = drawArm(c, lk, s, (sx, sy), to, u,
        chub: chub, pose: told?.$3 ?? (cane ? 'hold' : raised ? 'open' : 'rest'), wrist: told != null ? 0 : raised ? s * 0.12 * _sin(t * 2 + s) : s * 0.16, hint: raised || told != null ? null : (sx + s * 6 * u, sy + 13 * u));
    handPos[s] = (x + flip * (ex - x), ey);
    if (cane) {
      if (c.painted) {
        // a worn wooden stick with a rounded handle, in her fist
        limb(c, [(ex - 0.6 * u, ey - 8 * u, 3.1 * u), (ex - 0.2 * u, ey - 6.5 * u, 2.4 * u), (ex + 0.8 * u, (ey + y) / 2, 2.0 * u), (ex + 2 * u, y, 1.7 * u)], const C3(0.42, 0.27, 0.15), u, edge: 0.4);
        poseHand(c, ex, ey, 3.15 * u, s * 0.16, 'hold', lk.skin, lk.skinD, -1);
        continue;
      }
      c.setLineWidth(2.4 * u);
      rgb(c, const C3(0.45, 0.28, 0.12));
      c.moveTo(ex, ey - 6 * u);
      c.lineTo(ex + 2 * u, y);
      c.stroke();
    }
  }
  if (seedr != 0) seed(c, hx + 3 * u, shy + 11 * u, seedr * u, t);
  // ---- head
  hx = headX;
  if (c.painted && !back) {
    // a living head: it is never quite still, nods with the words, and the eyes
    // rest on one thing after another
    final live = lk.stare ? 0.0 : mo.awake, me = lk.top.g * 11 + lk.hair.r * 7 + lk.skin.b * 5;
    final beat = (t + me) / 1.7, k0 = beat.floor(), jump = math.min(1.0, (beat - k0) * 1.7 / 0.07);
    double at(int k) => (_sin(k * 78.233 + me) * 43758.5453) % 1.0 - 0.5;
    look = (look.$1 + live * 0.34 * (at(k0 - 1) + (at(k0) - at(k0 - 1)) * jump), look.$2 + live * 0.16 * (at(k0 + 90) + (at(k0 + 91) - at(k0 + 90)) * jump));
    c.save();
    c.translate(hx, hy + r * 1.05);
    c.rotate(live * (0.02 * _sin(t * 0.63 + me) + 0.013 * _sin(t * 1.47 + me * 2) + 0.045 * mouth * _sin(t * 2.6 + me)) + mo.lag * 0.012 * up);
    c.translate(-hx, -(hy + r * 1.05) + live * mouth * 0.5 * u);
    headFront(c, lk, hx, hy, r, turn: faceTurn, mouth: mouth, blink: blink, expr: expr, t: t, look: look, swing: (mo.lag * -0.12 * up).clamp(-0.5, 0.5));
    hairFront(c, lk, hx, hy, r, hs, faceTurn);
    if (lk.glasses) glassesFront(c, lk, hx, hy, r, faceTurn);
    c.restore();
    c.restore();
    return;
  }
  c.setSource(shadeGrad(hx - r, hy - r, hx + r, hy + r, lk.skin, 0.82));
  ell(c, hx, hy, r * fw, r * 1.05 * fh);
  c.fillPreserve();
  rgb(c, ink);
  c.setLineWidth(lw);
  c.stroke();
  if (c.painted && !back) {
    final lx = c.lightX < 0 ? -1.0 : 1.0;
    // forehead and cheekbone in the light, warm skin where the shadow begins
    _dab(c, hx + lx * r * 0.3, hy - r * 0.42, r * 0.5, r * 0.34, C3(math.min(1, lk.skin.r * 1.45), math.min(1, lk.skin.g * 1.45), math.min(1, lk.skin.b * 1.4)), 0.34, r * 0.17);
    _dab(c, hx + lx * r * 0.5, hy + r * 0.24, r * 0.26, r * 0.17, C3(math.min(1, lk.skin.r * 1.5), math.min(1, lk.skin.g * 1.42), math.min(1, lk.skin.b * 1.35)), 0.3, r * 0.1);
    _dab(c, hx - lx * r * 0.5, hy + r * 0.42, r * 0.3, r * 0.34, const C3(0.75, 0.26, 0.14), 0.16, r * 0.17);
    // sockets, the shade under the nose, the lower lip and the chin
    for (final s in const [-1.0, 1.0]) {
      _dab(c, hx + faceTurn * r * 0.2 + s * r * 0.41, hy - r * 0.05, r * 0.3, r * 0.27, lk.skinD * 0.62, 0.34, r * 0.09);
    }
    _dab(c, hx + faceTurn * r * 0.2 + r * 0.02, hy + r * 0.37, r * 0.15, r * 0.045, lk.skinD * 0.6, 0.42, r * 0.035);
    _dab(c, hx + faceTurn * r * 0.2, hy + r * 0.7, r * 0.2, r * 0.05, lk.skinD * 0.62, 0.36, r * 0.05);
    _dab(c, hx + faceTurn * r * 0.2 + lx * r * 0.05, hy + r * 0.81, r * 0.17, r * 0.08, C3(math.min(1, lk.skin.r * 1.35), math.min(1, lk.skin.g * 1.3), lk.skin.b * 1.25), 0.3, r * 0.06);
    // the hair throws its shadow on the forehead
    if (body != 'murugan' || hs == 'full') {
      _dab(c, hx, hy - r * 0.62, r * 0.92, r * 0.2, lk.skinD * 0.4, 0.5, r * 0.09);
    }
  }
  for (final s in const [-1.0, 1.0]) {
    ear(c, hx + s * r * 0.93 * fw, hy + r * 0.1, r, s, lk.skin, lk.skinD);
  }
  if (c.painted && !back && (lk.earrings || body == 'malli' || body == 'grandma')) {
    for (final s in const [-1.0, 1.0]) {
      earring(c, hx + s * r * 0.98 * fw, hy + r * 0.38, r, lk.jewel, swing: (mo.lag * -0.12 * up).clamp(-0.5, 0.5));
    }
  } else if (lk.earrings && !back) {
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
  if (back && c.painted) {
    if (body == 'murugan' && hs != 'full') {
      // the bald crown and the ring of hair round it
      c.setSource(shadeGrad(hx - r, hy - r, hx + r, hy + r, lk.skin, 0.8));
      ell(c, hx, hy, r * 1.0, r * 1.05);
      c.fill();
      hairSheet(c, curveOf(hx, hy, r, const [(-1.0, -0.22), (-0.5, 0.12), (0.5, 0.12), (1.0, -0.22)]), curveOf(hx, hy, r, const [(-0.97, 0.36), (-0.7, 1.14), (0.7, 1.14), (0.97, 0.36)]), lk.hair, r, parted: false, strands: 0.4);
    } else {
      body == 'bala' && hs == 'spiky' ? tousledBack(c, hx, hy, r, lk.hair) : hairBack(c, hx, hy, r, lk.hair, body == 'grandma' ? 1 : body == 'malli' && hs != 'bob' ? 2 : 0);
      if (body == 'grandma') bun(c, hx, hy + r * 0.3, r * 0.46, lk.hair);
      if (body == 'malli') {
        if (hs == 'buns') {
          for (final s in const [-1, 1]) {
            bun(c, hx + s * r * 0.62, hy - r * 0.92, r * 0.34, lk.hair);
          }
        }
        for (final s in hs == 'braids' ? const [-1, 1] : hs == 'ponytail' ? const [0] : const <int>[]) {
          final bx = hx + s * r * 0.42, q = mo.cloth('braid$s', bx, bx, hy + r * 0.6, bx + s * r * 0.03, bx + s * r * 0.03, hy + r * 2.9, cols: 1, stiff: 32, drag: 1.4, calm: 5.5, g: 0.85, most: 9);
          plait(c, [(bx, hy + r * 0.6), q(bx + s * r * 0.1, hy + r * 1.4), q(bx, hy + r * 2.2), q(bx + s * r * 0.03, hy + r * 2.9)], r * 0.44, lk.hair, lk.accent2, turns: 8);
        }
      }
    }
  } else if (back && body == 'malli') {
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
      final q = mo.cloth('braid$s_', hx + s_ * r * 0.3, hx + s_ * r * 0.3, hy + r * 0.6, hx + s_ * r * 0.32, hx + s_ * r * 0.32, hy + r * 2.8, cols: 1, stiff: 58, drag: 3.2, g: 0.85, most: 15);
      _from(c, q, hx + s_ * r * 0.3, hy + r * 0.6);
      _curve(c, q, hx + s_ * r * 0.35, hy + r * 1.4, hx + s_ * r * 0.3, hy + r * 2.2, hx + s_ * r * 0.32, hy + r * 2.8);
      final end = q(hx + s_ * r * 0.32, hy + r * 2.8);
      c.stroke();
      rgb(c, lk.accent2);
      ell(c, end.$1, end.$2 + r * 0.05, r * 0.2, r * 0.13);
      c.fill();
    }
  } else if (body == 'malli' && hs == 'bob') {
    if (c.painted) {
      hairSheet(c, curveOf(hx, hy, r, [(-1.12 * fw, 0.72), (-1.5 * fw, -1.0 * fh), (-0.7 * fw, -1.2 * fh), (0, -1.16 * fh)], [(0, -1.16 * fh), (0.7 * fw, -1.2 * fh), (1.5 * fw, -1.0 * fh), (1.12 * fw, 0.72)]),
          curveOf(hx, hy, r, [(-0.82 * fw, 0.72), (-0.95 * fw, 0.1), (-0.92 * fw, -0.38), (0, -0.4)], [(0, -0.4), (0.92 * fw, -0.38), (0.95 * fw, 0.1), (0.82 * fw, 0.72)]), lk.hair, r, strands: 0.8);
    } else {
    rgb(c, lk.hair);
    c.moveTo(hx - r * 1.12 * fw, hy + r * 0.62);
    c.curveTo(hx - r * 1.25 * fw, hy - r * 1.3 * fh, hx + r * 1.25 * fw, hy - r * 1.3 * fh, hx + r * 1.12 * fw, hy + r * 0.62);
    c.lineTo(hx + r * 0.86 * fw, hy + r * 0.62);
    c.curveTo(hx + r * 0.9 * fw, hy - r * 0.1, hx + r * 0.75 * fw, hy - r * 0.32, hx + r * 0.6 * fw, hy - r * 0.36);
    c.lineTo(hx - r * 0.6 * fw, hy - r * 0.36);
    c.curveTo(hx - r * 0.75 * fw, hy - r * 0.32, hx - r * 0.9 * fw, hy - r * 0.1, hx - r * 0.86 * fw, hy + r * 0.62);
    c.closePath();
    c.fill();
    }
    if (lk.bindi) {
      rgb(c, const C3(0.8, 0.1, 0.15));
      ell(c, hx, hy - r * 0.24, r * 0.06, r * 0.06);
      c.fill();
    }
    if (lk.flower) _jasmine(c, hx + r * 0.95 * fw, hy - r * 0.55, r);
  } else if (body == 'malli') {
    if (lk.flower && !c.painted) _jasmine(c, hx + r * 0.9 * fw, hy - r * 0.6, r);
    if (c.painted) {
      hairSheet(c, curveOf(hx, hy, r, [(-1.05 * fw, 0.2), (-1.2 * fw, -0.78 * fh), (-0.62 * fw, -1.2 * fh), (0, -1.15 * fh)], [(0, -1.15 * fh), (0.62 * fw, -1.2 * fh), (1.2 * fw, -0.78 * fh), (1.05 * fw, 0.2)]),
          curveOf(hx, hy, r, [(-0.95 * fw, 0.18), (-0.93 * fw, -0.38), (-0.5, -0.62), (0, -0.84)], [(0, -0.84), (0.5, -0.62), (0.93 * fw, -0.38), (0.95 * fw, 0.18)]), lk.hair, r, strands: 0.8);
      if (lk.flower) _jasmine(c, hx + r * 0.86 * fw, hy - r * 0.72, r);
      // the parting
      c.setLineWidth(r * 0.03);
      rgb(c, lk.skinD, 0.9);
      c.moveTo(hx, hy - r * 1.12 * fh);
      c.lineTo(hx, hy - r * 0.84);
      c.stroke();
    } else {
    rgb(c, lk.hair);
    c.moveTo(hx - r * 1.02, hy + r * 0.05);
    c.curveTo(hx - r * 1.1, hy - r * 1.25, hx + r * 1.1, hy - r * 1.25, hx + r * 1.02, hy + r * 0.05);
    c.curveTo(hx + r * 0.8, hy - r * 0.6, hx + r * 0.15, hy - r * 0.75, hx, hy - r * 0.72);
    c.curveTo(hx - r * 0.15, hy - r * 0.75, hx - r * 0.8, hy - r * 0.6, hx - r * 1.02, hy + r * 0.05);
    c.fill();
    c.save();
    c.moveTo(hx - r * 1.02, hy + r * 0.05);
    c.curveTo(hx - r * 1.1, hy - r * 1.25, hx + r * 1.1, hy - r * 1.25, hx + r * 1.02, hy + r * 0.05);
    c.curveTo(hx + r * 0.8, hy - r * 0.6, hx + r * 0.15, hy - r * 0.75, hx, hy - r * 0.72);
    c.curveTo(hx - r * 0.15, hy - r * 0.75, hx - r * 0.8, hy - r * 0.6, hx - r * 1.02, hy + r * 0.05);
    c.clip();
    hairSheen(c, hx, hy, r, lk.hair, partY: -0.95);
    c.restore();
    }
    if (lk.bindi) {
      rgb(c, const C3(0.8, 0.1, 0.15));
      ell(c, hx + _turnDx, hy - r * 0.38, r * 0.06, r * 0.06);
      c.fill();
    }
  } else if (body == 'bala' && hs == 'neat') {
    if (c.painted) {
      hairSheet(c, curveOf(hx, hy, r, [(-1.05 * fw, 0.02), (-1.2 * fw, -0.8 * fh), (-0.62, -1.24 * fh), (0, -1.2 * fh)], [(0, -1.2 * fh), (0.62, -1.24 * fh), (1.2 * fw, -0.8 * fh), (1.05 * fw, 0.02)]),
          curveOf(hx, hy, r, [(-0.94 * fw, 0.02), (-0.92 * fw, -0.4), (-0.75, -0.62), (-0.35, -0.72)], [(-0.35, -0.72), (0.4, -0.5), (0.92 * fw, -0.46), (0.94 * fw, 0.02)]), lk.hair, r, parted: false, strands: 0.8);
    } else {
    rgb(c, lk.hair);
    c.moveTo(hx - r * 1.02 * fw, hy - r * 0.05);
    c.curveTo(hx - r * 1.1 * fw, hy - r * 1.3 * fh, hx + r * 1.1 * fw, hy - r * 1.3 * fh, hx + r * 1.02 * fw, hy - r * 0.05);
    c.curveTo(hx + r * 0.9 * fw, hy - r * 0.55, hx + r * 0.3, hy - r * 0.62, hx - r * 0.2, hy - r * 0.55);
    c.curveTo(hx - r * 0.5, hy - r * 0.7, hx - r * 0.9 * fw, hy - r * 0.5, hx - r * 1.02 * fw, hy - r * 0.05);
    c.fill();
    }
    if (lk.glasses) {
      c.setLineWidth(r * 0.07);
      rgb(c, lk.glassCol);
      for (final s in const [-1, 1]) {
        ell(c, hx + s * r * 0.42, hy + r * 0.02, r * 0.3, r * 0.3);
        c.stroke();
      }
      c.moveTo(hx - r * 0.12, hy);
      c.lineTo(hx + r * 0.12, hy);
      c.stroke();
    }
  } else if (body == 'bala') {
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
    if (c.painted) {
      // hairs fanning out into every spike
      for (var i = 0; i < 64; i++) {
        final q = pi + (i + 0.5) / 64 * pi, tip = 0.88 + 0.16 * (0.5 + 0.5 * _cos((q - pi) * 16)), lit = _cos(q) * c.lightX - _sin(q) * -c.lightY;
        final k = 0.15 + 0.15 * math.max(0, lit) + 0.03 * (i % 3);
        c.setRgba(k * 1.08, k, k * 0.95, 0.6);
        c.setLineWidth(r * 0.018);
        c.moveTo(hx + _cos(q) * r * 0.42, hy - r * 0.34 + _sin(q) * r * 0.2);
        c.curveTo(hx + _cos(q + 0.06) * r * 0.6, hy - r * 0.25 + _sin(q + 0.06) * r * 0.55, hx + _cos(q) * r * 0.8, hy - r * 0.2 + _sin(q) * r * 0.75, hx + _cos(q) * r * tip, hy - r * 0.17 + _sin(q) * r * tip * 0.95);
        c.stroke();
      }
    }
    if (lk.glasses) {
      c.setLineWidth(r * 0.07);
      rgb(c, lk.glassCol);
      for (final s in const [-1, 1]) {
        ell(c, hx + s * r * 0.42, hy + r * 0.02, r * 0.3, r * 0.3);
        c.stroke();
      }
      c.moveTo(hx - r * 0.12, hy);
      c.lineTo(hx + r * 0.12, hy);
      c.stroke();
    }
  } else if (body == 'grandma') {
    if (c.painted) {
      hairSheet(c, curveOf(hx, hy, r, const [(-1.04, 0.12), (-1.2, -0.8), (-0.62, -1.18), (0, -1.14)], const [(0, -1.14), (0.62, -1.18), (1.2, -0.8), (1.04, 0.12)]),
          curveOf(hx, hy, r, const [(-0.95, 0.1), (-0.9, -0.4), (-0.48, -0.62), (0, -0.76)], const [(0, -0.76), (0.48, -0.62), (0.9, -0.4), (0.95, 0.1)]), lk.hair, r, strands: 0.8);
    } else {
    rgb(c, lk.hair);
    c.moveTo(hx - r * 1.02, hy);
    c.curveTo(hx - r * 1.05, hy - r * 1.2, hx + r * 1.05, hy - r * 1.2, hx + r * 1.02, hy);
    c.curveTo(hx + r * 0.7, hy - r * 0.65, hx - r * 0.7, hy - r * 0.65, hx - r * 1.02, hy);
    c.fill();
    c.save();
    c.moveTo(hx - r * 1.02, hy);
    c.curveTo(hx - r * 1.05, hy - r * 1.2, hx + r * 1.05, hy - r * 1.2, hx + r * 1.02, hy);
    c.curveTo(hx + r * 0.7, hy - r * 0.65, hx - r * 0.7, hy - r * 0.65, hx - r * 1.02, hy);
    c.clip();
    hairSheen(c, hx, hy, r, lk.hair, partY: -0.92);
    c.restore();
    }
    if (lk.glasses) {
      c.setLineWidth(r * 0.06);
      rgb(c, lk.glassCol);
      for (final s in const [-1, 1]) {
        ell(c, hx + s * r * 0.42, hy + r * 0.02, r * 0.3, r * 0.28);
        c.stroke();
      }
      c.moveTo(hx - r * 0.12, hy);
      c.lineTo(hx + r * 0.12, hy);
      c.stroke();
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
      ell(c, hx + _turnDx, hy - r * 0.38, r * 0.06, r * 0.06);
      c.fill();
    }
  } else if (body == 'murugan') {
    rgb(c, lk.hair);
    if (back && c.painted) {
    } else if (c.painted && hs == 'full') {
      hairSheet(c, curveOf(hx, hy, r, [(-1.05 * fw, 0.1), (-1.2 * fw, -0.8 * fh), (-0.62, -1.22 * fh), (0, -1.18 * fh)], [(0, -1.18 * fh), (0.62, -1.22 * fh), (1.2 * fw, -0.8 * fh), (1.05 * fw, 0.1)]),
          curveOf(hx, hy, r, [(-0.94 * fw, 0.1), (-0.92 * fw, -0.4), (-0.7, -0.6), (0, -0.62)], [(0, -0.62), (0.7, -0.66), (0.92 * fw, -0.4), (0.94 * fw, 0.1)]), lk.hair, r, parted: false, strands: 0.8);
    } else if (hs == 'full') {
      c.moveTo(hx - r * 1.03 * fw, hy + r * 0.1);
      c.curveTo(hx - r * 1.12 * fw, hy - r * 1.3 * fh, hx + r * 1.12 * fw, hy - r * 1.3 * fh, hx + r * 1.03 * fw, hy + r * 0.1);
      c.curveTo(hx + r * 0.95 * fw, hy - r * 0.45, hx + r * 0.6, hy - r * 0.62, hx, hy - r * 0.6);
      c.curveTo(hx - r * 0.6, hy - r * 0.62, hx - r * 0.95 * fw, hy - r * 0.45, hx - r * 1.03 * fw, hy + r * 0.1);
      c.fill();
    } else {
      for (final s in const [-1, 1]) {
        if (c.painted) {
          hairSheet(c, curveOf(hx, hy, r, [(s * 0.72, -0.76), (s * 1.02, -0.7), (s * 1.2, -0.2), (s * 1.02, 0.2)]), curveOf(hx, hy, r, [(s * 0.72, -0.76), (s * 0.78, -0.5), (s * 0.9, -0.3), (s * 0.9, 0.1)]), lk.hair, r, parted: false, strands: 0.45);
          continue;
        }
        ell(c, hx + s * r * 0.9, hy - r * 0.25, r * 0.25, r * 0.42);
        c.fill();
        if (c.painted) _strands(c, hx + s * r * 0.88, hy - r * 0.62, hx + s * r * 0.98, hy - r * 0.4, hx + s * r * 0.98, hy - r * 0.1, hx + s * r * 0.92, hy + r * 0.13, r * 0.44, lk.hair, n: 10);
        rgb(c, lk.hair);
      }
      if (c.painted) {
        _dab(c, hx - r * 0.28, hy - r * 0.66, r * 0.26, r * 0.11, const C3(1, 0.95, 0.88), 0.55, r * 0.07, ang: -0.25);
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
      final my = hy + r * 0.42 - _lastMouth * r * 0.05;
      for (final s in const [-1, 1]) {
        c.moveTo(hx, my);
        c.curveTo(hx + s * r * 0.3, my - r * 0.12, hx + s * r * 0.6, my - r * 0.05, hx + s * r * 0.62,
            my + r * 0.02);
        c.curveTo(hx + s * r * 0.72, my - r * 0.18, hx + s * r * 0.8, my - r * 0.1, hx + s * r * 0.72,
            my + r * 0.06);
        c.curveTo(hx + s * r * 0.5, my + r * 0.12, hx + s * r * 0.2, my + r * 0.08, hx, my + r * 0.05);
        c.closePath();
        c.fill();
        if (c.painted) {
          for (var i = 0; i < 11; i++) {
            final q = (i + 0.5) / 11, x0 = hx + s * r * 0.62 * q, k = 0.17 + 0.06 * (i % 3);
            c.setRgba(k, k * 0.94, k * 0.9, 0.7);
            c.setLineWidth(r * 0.014);
            c.moveTo(x0, my - r * 0.06);
            c.curveTo(x0 + s * r * 0.04, my - r * 0.03, x0 + s * r * 0.07, my + r * 0.02, x0 + s * r * 0.09, my + r * 0.06);
            c.stroke();
          }
          rgb(c, const C3(0.06, 0.05, 0.05));
        }
      }
    }    c.restore();

  }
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
  if (paintedFigures) {
    // in the light of the place, with its shadow when it stands
    final was = figureShadow;
    figureShadow = false;
    if (flap == 0 && was && figureLight != null) {
      _dab(c, x + 6 * u, y + 11 * u, 27 * u, 3 * u, const C3(0.05, 0.02, 0.05), 0.42, 2.4 * u);
    }
    _shadeLayer(c, x, y + 26 * u, s * 1.6, 1, () => naturalCrow(c, x, y, s, t, mouth: mouth, flap: flap, blink: blink, look: look, silver: silver));
    figureShadow = was;
    return;
  }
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
    CharLook? charLook}) {
  if (charLook?.creature != null || figureLight == null) {
    return _personSideRaw(c, who, x, y, h, t: t, phase: phase, run: run, mouth: mouth, blink: blink, expr: expr,
        seedr: seedr, dirn: dirn, carry: carry, charLook: charLook);
  }
  if (charLook?.stare ?? false) blink = 0;
  _own(charLook, () => _shadeLayer(c, x, y, h, 1, () => _personSideRaw(c, who, x, y, h, t: t, phase: phase, run: run, mouth: mouth,
      blink: blink, expr: expr, seedr: seedr, dirn: dirn, carry: carry, charLook: charLook)));
}

// How the hip and the knee bend through one full stride of a person, in degrees,
// every tenth of the stride from the moment the foot lands (after gait studies).
const _walkHip = <double>[28, 25, 15, 4, -8, -17, -6, 15, 27, 31];
const _walkKnee = <double>[6, 18, 15, 8, 8, 22, 48, 62, 45, 12];
const _runHip = <double>[36, 24, 9, -10, -23, -15, 12, 42, 56, 50];
const _runKnee = <double>[24, 40, 43, 30, 24, 60, 94, 102, 80, 38];

/// A curve through those tenths at [c] (0..1, round and round), in radians.
double _gait(List<double> k, double c) {
  final q = (c % 1) * 10, i = q.floor(), f = q - i;
  final p0 = k[(i + 9) % 10], p1 = k[i % 10], p2 = k[(i + 1) % 10], p3 = k[(i + 2) % 10];
  return 0.5 * (2 * p1 + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (3 * p1 - p0 - 3 * p2 + p3) * f * f * f) * pi / 180;
}

/// Where leg [phi] is in its stride: 0 when the foot lands.
double _strideAt(double phi) => ((phi - pi / 2) / (2 * pi)) % 1;

/// A running foot: lands almost flat, pushes off the toes, folds up behind.
double _runFoot(double phi) {
  const k = [-0.08, 0.0, 0.12, 0.55, 1.0, 1.25, 1.3, 0.8, 0.15, -0.2];
  return _gait([for (final v in k) v * 180.0 / pi], _strideAt(phi));
}

/// The foot over one step: heel first, flat, rolling off the toes, hanging back.
double footTurn(double phi) {
  const keys = [(0.5, -0.34), (0.66, 0.0), (1.12, 0.0), (1.48, 0.8), (1.85, 0.42), (2.22, -0.08), (2.5, -0.34)];
  var q = (phi / pi) % 2;
  if (q < 0.5) q += 2;
  for (var i = 1; i < keys.length; i++) {
    if (q <= keys[i].$1) {
      final a = keys[i - 1], b = keys[i], v = (q - a.$1) / (b.$1 - a.$1);
      return a.$2 + (b.$2 - a.$2) * (0.5 - 0.5 * _cos(v * pi));
    }
  }
  return 0;
}

void _personSideRaw(Cx c, String who, double x, double y, double h,
    {double t = 0,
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
  final u = h / 100, lw = u * 0.7;
  c.save();
  c.translate(x, 0);
  c.scale(dirn, 1);
  c.translate(-x, 0);
  final mo = watch(c, lk, x, y, u);
  // steps as long as the way: the foot on the ground stays where it is
  final ph = mo.walk(phase, run ? 104 : 54, run ? 1.3 : 0.55, run ? 2.9 : 1.75) * 2 * pi, stride = mo.still ? 1.0 : mo.stride;
  final feet = <double>[];
  double footY = y;
  final old = body == 'grandma', live = math.min(1.0, stride);
  // thigh and shin of a leg at this point of the stride
  (double, double) legAt(double phi) {
    final k = _strideAt(phi), much = stride * (old ? 0.72 : 1.0);
    final th = 0.02 + _gait(run ? _runHip : _walkHip, k) * much;
    final kn = 0.07 + (_gait(run ? _runKnee : _walkKnee, k) - 0.07) * live * (old ? 0.8 : 1.0);
    return (th, math.max(0.02, kn));
  }

  double reach(double phi) {
    final (th, kn) = legAt(phi);
    return (_cos(th) * 18 + _cos(th - kn) * 17) * u;
  }

  // The leg on the ground carries the body. Walking, the hips ride on whichever
  // leg is longer. Running, each foot is down for the first part of its half and
  // then the whole body flies to the next one.
  double hipHeight() {
    final walking = math.max(reach(ph), reach(ph + pi));
    if (!run) return walking;
    const down = 0.34;
    final k = _strideAt(ph), half = k % 0.5, mine = k < 0.5 ? ph : ph + pi;
    if (half < down) return reach(mine);
    final f = (half - down) / (0.5 - down);
    // from the push-off of this foot to the landing of the other
    final off = reach(mine - (half - down) * 2 * pi), land = reach(mine - half * 2 * pi);
    return off + (land - off) * f + 4 * f * (1 - f) * 3.0 * u * live;
  }

  // the trunk tips forward from the hips: a little walking, clearly running
  final busy = carry != null || farCarry != null;
  final lean = (mo.lag * mo.mirror * 0.035).clamp(-0.12, 0.12).toDouble();
  final pitch = busy ? 0.0 : (run ? 0.2 : old ? 0.12 : 0.045) * live;
  final hip0 = x, hip1 = y - 1.6 * u - hipHeight() + math.max(0.0, mo.dip) * 0.5 * u;
  void upper(void Function() draw) {
    c.save();
    c.translate(hip0, hip1);
    c.rotate(pitch);
    c.translate(-hip0, -hip1);
    draw();
    c.restore();
  }

  final chub = body == 'bala' ? 1.25 : 1.0;
  final top = lk.sideCloth.$1, bot = lk.sideCloth.$2;
  final shins = <(double, double, double, double)>[]; // knee and ankle of each leg
  void leg(double phi, bool near) {
    final (th, kn) = legAt(phi);
    final kx = hip0 + _sin(th) * 18 * u, ky = hip1 + _cos(th) * 18 * u;
    final sa = th - kn, ax = kx + _sin(sa) * 17 * u, ay = ky + _cos(sa) * 17 * u;
    feet.add(ax);
    shins.add((kx, ky, ax, ay));
    footY = math.min(footY, ay);
    final foot = (run ? _runFoot(phi) : footTurn(phi)) * live;
    final shade = near ? 1.0 : 0.82;
    if (c.painted) {
      // the knee is a round bend, not a corner, however far it folds
      final b0 = (kx - _sin(th) * 4.4 * u, ky - _cos(th) * 4.4 * u), b1 = (kx + _sin(sa) * 4.4 * u, ky + _cos(sa) * 4.4 * u);
      limb(c, [(hip0, hip1 - 1 * u, 8.4 * u * chub), ((hip0 + kx) / 2, (hip1 + ky) / 2, 7.6 * u * chub), (b0.$1, b0.$2, 6.3 * u * chub),
            ((b0.$1 + 2 * kx + b1.$1) / 4, (b0.$2 + 2 * ky + b1.$2) / 4, 5.8 * u * chub), (kx + (ax - kx) * 0.36 - 0.5 * u * _cos(sa), ky + (ay - ky) * 0.36, 6.2 * u * chub), (ax, ay - 0.6 * u, 4 * u * chub)], lk.skin * shade, u);
      footSide(c, ax, ay, foot, u, lk.skin * shade);
      if (body == 'malli' || body == 'grandma') bangles(c, ax - _sin(sa) * 2.4 * u, ay - _cos(sa) * 2.4 * u, math.atan2(_cos(sa), _sin(sa)), 4 * u, u, [lk.jewel, lk.jewel]);
      if (body == 'bala') {
        if (near) seatOfShorts(c, lk, hip0, hip1, u);
        shortsLeg(c, lk, hip0, hip1, kx, ky, u, shade: shade);
      }
      return;
    }
    final k = lk.skin;
    final o = 1.4 * u;
    taper(c, hip0, hip1, kx, ky, 7.5 * u * chub + o, 6 * u + o, ink);
    taper(c, kx, ky, ax, ay, 6 * u + o, 4.6 * u + o, ink);
    taper(c, hip0, hip1, kx, ky, 7.5 * u * chub, 6 * u, k);
    taper(c, kx, ky, ax, ay, 6 * u, 4.6 * u, k);
    c.save();
    c.translate(ax, ay);
    c.rotate(foot);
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

  // how far a leg at height [ly] is in front of / behind [front], [behind]
  (double, double) legsAt(double ly) {
    var lo = double.infinity, hi = -double.infinity;
    for (final (kx, ky, ax, ay) in shins) {
      final px = ly <= ky ? hip0 + (kx - hip0) * ((ly - hip1) / (ky - hip1)).clamp(0.0, 1.0) : kx + (ax - kx) * ((ly - ky) / math.max(1.0, ay - ky)).clamp(0.0, 1.0);
      lo = math.min(lo, px);
      hi = math.max(hi, px);
    }
    return (lo, hi);
  }

  void armF(double phi, bool near) {
    // the shoulders turn against the hips: the arm that swings forward brings its shoulder along
    final twist = -_sin(phi) * (run ? 2.6 : old ? 0.9 : 1.7) * live * u;
    final sx = hip0 + 2 * u + lean * 6 * u + twist, sy = hip1 - 24 * u + (near ? 1 : -1) * _cos(2 * ph) * 0.35 * live * u;
    final a = -(!run ? (old ? 0.3 : 0.46) : 0.95) * stride * _sin(phi) - (run ? 0.12 : 0.04) * live;
    var ex = sx + _sin(a) * 12 * u, ey = sy + _cos(a) * 12 * u;
    // the forearm follows a moment later, as it does on people
    var fa = a + (!run ? 0.3 + 0.16 * -_sin(phi - 0.7) : 1.35 + 0.2 * -_sin(phi - 0.5));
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
    final cloth = lk.withSleeve(body == 'grandma' ? lk.sleeve : top);
    // seen from the side elbows point back and the forearm swings forward
    drawArm(c, cloth, 1, (sx, sy), (hx_, hy_), u,
        chub: chub, hint: (ex, ey), pose: holding ? 'hold' : run ? 'fist' : 'rest', palm: holding ? -pi / 2 + 0.25 : null, wrist: holding ? 0 : 0.12 + 0.1 * _sin(phi - 0.9), stretch: 1.0);
  }

  upper(() => armF(ph + pi, false));
  farCarry = null;
  c.save();
  c.translate(hip0, hip1);
  c.rotate(pitch);
  c.translate(-hip0, -hip1);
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
    if (c.painted) {
      final q = mo.cloth('braid-1', hx - 9 * u, hx - 9 * u, hy - 1 * u, hx - 16 * u, hx - 16 * u, hy + 31 * u, cols: 1, stiff: 32, drag: 1.4, calm: 5.5, g: 0.85, most: 11);
      plait(c, [(hx - 9 * u, hy - 1 * u), q(hx - 14.5 * u, hy + 9 * u), q(hx - 15 * u, hy + 21 * u), q(hx - 15.5 * u, hy + 31 * u)], 5.8 * u, lk.hair, lk.accent2, turns: hs == 'ponytail' ? 0 : 8);
    } else {
    c.setLineWidth(4.5 * u);
    rgb(c, lk.hair);
    c.setLineCap(ui.StrokeCap.round);
    final q = mo.cloth('braid-1', hx - 8 * u, hx - 8 * u, hy - 4 * u, hx - 16 * u, hx - 16 * u, hy + 30 * u, cols: 1, stiff: 50, drag: 3.0, g: 0.85, most: 22);
    _from(c, q, hx - 8 * u, hy - 4 * u);
    _curve(c, q, hx - 14 * u, hy + 8 * u, hx - 15 * u, hy + 20 * u, hx - 16 * u, hy + 30 * u);
    c.stroke();
    final end = q(hx - 16 * u, hy + 30 * u);
    rgb(c, lk.accent2);
    ell(c, end.$1, end.$2 + 1 * u, 2.6 * u, 1.7 * u);
    c.fill();
    }
  }
  c.restore(); // the braid
  leg(ph + pi, false);
  leg(ph, true);
  // torso (side)
  c.save();
  c.translate(hip0, hip1);
  c.rotate(pitch);
  c.translate(-hip0, -hip1);
  final tx = hip0 + lean * 4 * u, ty = hip1;
  if (c.painted) {
    sideDress(c, lk, mo, u, tx, ty, body == 'malli' ? y - 1.5 * u : math.max(y - 3.2 * u, footY - 5 * u), legsAt, shins);
  } else if (body == 'malli') {
    c.moveTo(tx - 6 * u, ty - 26 * u);
    c.curveTo(tx + 2 * u, ty - 28 * u, tx + 8 * u, ty - 24 * u, tx + 8 * u, ty - 12 * u);
    c.lineTo(tx + 7 * u, ty - 6 * u);
    c.lineTo(tx - 6 * u, ty - 6 * u);
    c.curveTo(tx - 8 * u, ty - 14 * u, tx - 8 * u, ty - 22 * u, tx - 6 * u, ty - 26 * u);
    c.closePath();
    fillStroke(c, top, lw: lw);
    final q = mo.cloth('skirt', tx - 7 * u, tx + 7 * u, ty - 8 * u, tx - 13 * u, tx + 15 * u, ty + 9 * u, stiff: 88, drag: 4.6, g: 0.4, most: 13, push: (v) {
      final (lo, hi) = legsAt(ty - 8 * u + 17 * u * v);
      return (math.min(0.0, lo - 5 * u - (tx - (7 + 6 * v) * u)), math.max(0.0, hi + 5 * u - (tx + (7 + 8 * v) * u)));
    }, legs: (v) {
      final (lo, hi) = legsAt(ty - 8 * u + 17 * u * v);
      return (lo - 3.5 * u, hi + 3.5 * u);
    });
    c.moveTo(tx - 7 * u, ty - 8 * u);
    c.lineTo(tx + 7 * u, ty - 8 * u);
    _curve(c, q, tx + 11 * u, ty, tx + 14 * u, ty + 6 * u, tx + 15 * u, ty + 9 * u);
    _curve(c, q, tx + 5 * u, ty + 11 * u, tx - 8 * u, ty + 11 * u, tx - 13 * u, ty + 9 * u);
    _curve(c, q, tx - 12 * u, ty + 2 * u, tx - 9 * u, ty - 4 * u, tx - 7 * u, ty - 8 * u);
    c.closePath();
    fillStroke(c, bot, lw: lw);
    for (final (k, e) in const [(-3.5, -7.5), (0.5, 0.5), (4.0, 8.0)]) {
      _fold(c, q, tx + k * u, ty - 5 * u, tx + (k + e) / 2 * u, ty + 2 * u, tx + e * u, ty + 8.5 * u, (0.6 + 0.5 * q.swing) * u, a: 0.2 + 0.18 * q.swing);
    }
    rgb(c, lk.accent);
    _from(c, q, tx - 13 * u, ty + 8 * u);
    _curve(c, q, tx - 8 * u, ty + 10 * u, tx + 5 * u, ty + 10 * u, tx + 15 * u, ty + 8 * u);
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
      final hem = math.max(y - 3.5 * u, footY - 5 * u), waist = ty - 8 * u;
      final cl = body == 'grandma' ? bot : lk.bottom;
      final b0 = tx - w * 0.85, f0 = tx + w * 0.95, b1 = tx - w * 1.02, f1 = tx + w * 1.08;
      // it lies over the knee in front and is taken along by the heel behind
      final q = mo.cloth('drape', b0, f0, waist, b1, f1, hem, stiff: 120, drag: 4.0, g: 0.3, most: 9, push: (v) {
        final (lo, hi) = legsAt(waist + (hem - waist) * v);
        final ease = (3.6 - 0.8 * v) * u;
        return (math.min(0.0, math.max(-13 * u, lo - ease - (b0 + (b1 - b0) * v))), math.max(0.0, math.min(14 * u, hi + ease - (f0 + (f1 - f0) * v))));
      }, legs: (v) {
        final (lo, hi) = legsAt(waist + (hem - waist) * v);
        return (math.max(tx - 19 * u, lo - 3.2 * u), math.min(tx + 21 * u, hi + 3.2 * u));
      });
      double at(double k, double v) => (b0 + (f0 - b0) * k) * (1 - v) + (b1 + (f1 - b1) * k) * v;
      double down(double v) => waist + (hem - waist) * v;
      void edge(double k, bool falling) {
        // through the points of the cloth, so a knee shows under it
        final p = [for (final v in const [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]) q(at(k, v), down(v))];
        final l = falling ? p : p.reversed.toList();
        for (var i = 0; i < l.length - 1; i++) {
          final p0 = l[math.max(0, i - 1)], p1 = l[i], p2 = l[i + 1], p3 = l[math.min(l.length - 1, i + 2)];
          c.curveTo(p1.$1 + (p2.$1 - p0.$1) / 6, p1.$2 + (p2.$2 - p0.$2) / 6, p2.$1 - (p3.$1 - p1.$1) / 6, p2.$2 - (p3.$2 - p1.$2) / 6, p2.$1, p2.$2);
        }
      }

      c.moveTo(b0, waist);
      c.lineTo(f0, waist);
      edge(1, true);
      _curve(c, q, at(0.7, 1), hem + 2 * u, at(0.3, 1), hem + 2 * u, b1, hem);
      edge(0, false);
      c.closePath();
      final l0 = q(b1, hem).$1, r0 = q(f1, hem).$1;
      c.setSource(shadeGrad(math.min(l0, b0), ty, math.max(r0, f0), ty, cl, 0.82));
      c.fillPreserve();
      rgb(c, ink);
      c.setLineWidth(lw);
      c.stroke();
      // pleats, and creases pulled from the hip to the knee in front
      for (final k in const [0.28, 0.46, 0.64, 0.8]) {
        _fold(c, q, at(k, 0.12), down(0.12), at(k, 0.5), down(0.5), at(k, 0.97), down(0.97), (0.7 + 0.4 * q.swing) * u, a: 0.2 + 0.14 * q.swing);
      }
      final knee = shins.fold(shins.first, (a, b) => b.$1 > a.$1 ? b : a), pull = ((knee.$1 - tx) / (9 * u)).clamp(0.0, 1.0);
      if (pull > 0.15) {
        fold(c, tx - w * 0.35, ty + 1 * u, tx + (knee.$1 - tx) * 0.35, (ty + knee.$2) / 2 + 1 * u, knee.$1 - 1 * u, knee.$2 - 1.5 * u, 0.9 * u, a: 0.24 * pull);
        fold(c, tx - w * 0.1, ty - 4 * u, tx + (knee.$1 - tx) * 0.5, (ty + knee.$2) / 2 - 3 * u, knee.$1 + 1 * u, knee.$2 - 4 * u, 0.7 * u, a: 0.18 * pull);
      }
      rgb(c, body == 'grandma' ? lk.accent2 : const C3(0.85, 0.65, 0.2));
      c.setLineWidth(1.6 * u);
      _from(c, q, b1 + 1 * u, hem - 1.5 * u);
      _curve(c, q, at(0.3, 1), hem + 0.5 * u, at(0.7, 1), hem + 0.5 * u, f1 - 1 * u, hem - 1.5 * u);
      c.stroke();
      if (body == 'grandma') {
        // the pallu: over the shoulder and hanging down the back
        final p = mo.cloth('pallu', tx - w * 0.6, tx - w * 0.6, ty - 24 * u, tx - w * 1.75, tx - w * 1.75, ty + 14 * u, cols: 1, stiff: 62, drag: 3.2, g: 0.6, most: 18);
        c.moveTo(tx + w * 0.55, ty - 26 * u);
        c.curveTo(tx + w * 0.9, ty - 20 * u, tx + w * 0.2, ty - 8 * u, tx - w * 0.6, ty - 2 * u);
        _curve(c, p, tx - w * 1.2, ty + 4 * u, tx - w * 1.5, ty + 10 * u, tx - w * 1.55, ty + 14 * u);
        _to(c, p, tx - w * 1.95, ty + 12 * u);
        _curve(c, p, tx - w * 1.8, ty, tx - w * 1.3, ty - 22 * u, tx - w * 0.6, ty - 27 * u);
        c.curveTo(tx - w * 0.1, ty - 29 * u, tx + w * 0.3, ty - 28 * u, tx + w * 0.55, ty - 26 * u);
        c.closePath();
        fillStroke(c, lk.accent, lw: lw);
        rgb(c, lk.accent2);
        c.setLineWidth(1.3 * u);
        _from(c, p, tx - w * 1.55, ty + 13.5 * u);
        _to(c, p, tx - w * 1.93, ty + 11.5 * u);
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
        final p = mo.cloth('towel', tx - w * 0.45, tx - w * 0.45, ty - 26 * u, tx - w * 0.85, tx - w * 0.85, ty - 9 * u, cols: 1, stiff: 68, drag: 3.0, g: 0.7, most: 12);
        c.curveTo(tx + w * 0.4, ty - 27 * u, tx - w * 0.2, ty - 28 * u, tx - w * 0.45, ty - 26 * u);
        _curve(c, p, tx - w * 0.7, ty - 23 * u, tx - w * 0.8, ty - 16 * u, tx - w * 0.85, ty - 9 * u);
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
  // the eyes stay level: the head takes back most of the tip, and settles
  // a moment after every landing
  c.translate(tx, ty - 28 * u);
  c.rotate(-pitch * 0.75);
  c.translate(-tx, -(ty - 28 * u) + _sin(2 * ph - 1.1) * (run ? 0.7 : 0.35) * live * u);
  if (c.painted) {
    final r = headSize(body) * u * 0.99, hx = tx + 2.4 * u + mo.lag * mo.mirror * 0.35 * u, hy = ty - 42.2 * u;
    markFocus(c, hx, hy, 14 * u);
    final nw = body == 'murugan' ? 8.4 : body == 'bala' ? 7.4 : 6.6;
    limb(c, [(hx - 1.6 * u, hy + r * 0.45, (nw + 1) * u), (hx - 1.2 * u, hy + r * 1.0, nw * u), (tx + 0.5 * u, ty - 27 * u, (nw + 0.4) * u), (tx + 0.8 * u, ty - 25.2 * u, (nw + 0.6) * u)], lk.skin, u, edge: 0.3);
    _dab(c, hx + 1.4 * u, hy + r * 1.12, nw * 0.5 * u, r * 0.14, lk.skin * 0.2, 0.42, r * 0.07);
    sideNeck(c, lk, tx + 0.8 * u, ty - 26 * u, u);
    headSide(c, lk, hx, hy, r, mouth: mouth, blink: blink, expr: expr);
    hairSide(c, lk, hx, hy, r);
    if (body == 'malli' && const {'', 'braids', 'ponytail'}.contains(lk.hairStyle)) {
      rgb(c, lk.accent2);
      ell(c, hx - r * 0.94, hy + r * 0.3, r * 0.12, r * 0.1);
      c.fill();
    }
    if (lk.earrings || body == 'malli' || body == 'grandma') earring(c, hx - r * 0.12, hy + r * 0.6, r * 0.8, lk.jewel, swing: (mo.lag * mo.mirror * -0.12).clamp(-0.5, 0.5));
    if (lk.glasses) glassesSide(c, lk, hx, hy, r);
    c.restore();
    return;
  }
  // head (profile)
  final hx = tx + 3 * u + mo.lag * mo.mirror * 0.35 * u, hy = ty - 40 * u;
  markFocus(c, hx, hy, 14 * u);
  final r = 13.5 * u * (body == 'bala' ? 1.05 : 1);
  taper(c, tx + 1 * u, ty - 27 * u, hx, hy + r * 0.6, c.painted ? 7.2 * u : 6 * u, c.painted ? 7 * u : 5.5 * u, lk.skin);
  if (c.painted) sideNeck(c, lk, tx + 0.8 * u, ty - 26 * u, u);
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
  if (c.painted) {
    const temple = {
      'malli': ([(0.92, -0.42), (0.95, -1.42), (-1.18, -1.42), (-1.04, 0.42)], [(0.92, -0.42), (0.55, -0.74), (0.05, -0.62), (-0.32, -0.15)], [(-0.32, -0.15), (-0.46, 0.18), (-0.68, 0.45), (-1.04, 0.42)]),
      'grandma': ([(0.86, -0.46), (0.82, -1.38), (-1.18, -1.36), (-1.04, 0.32)], [(0.86, -0.46), (0.48, -0.7), (0.02, -0.62), (-0.34, -0.3)], [(-0.34, -0.3), (-0.45, 0.0), (-0.72, 0.28), (-1.04, 0.32)]),
      'full': ([(0.88, -0.42), (0.86, -1.42), (-1.18, -1.38), (-1.03, 0.45)], [(0.88, -0.42), (0.45, -0.66), (0.0, -0.6), (-0.28, -0.25)], [(-0.28, -0.25), (-0.34, 0.1), (-0.6, 0.42), (-1.03, 0.45)]),
      'bald': ([(-0.22, -0.66), (-0.82, -0.72), (-1.14, -0.25), (-1.02, 0.5)], [(-0.22, -0.66), (-0.06, -0.46), (-0.26, -0.26), (-0.3, 0.05)], [(-0.3, 0.05), (-0.4, 0.34), (-0.7, 0.5), (-1.02, 0.5)]),
    };
    if (body == 'grandma') bun(c, hx - r * 1.12, hy - r * 0.22, r * 0.38, lk.hair);
    if (body == 'malli' && lk.hairStyle == 'bob') {
      hairSheet(c, curveOf(hx, hy, r, const [(0.92, -0.42), (0.95, -1.45), (-1.35, -1.45), (-1.18, 0.9)]), curveOf(hx, hy, r, const [(0.92, -0.42), (0.5, -0.7), (0.05, -0.4), (-0.1, 0.9)]), lk.hair, r, parted: false, strands: 0.8);
    } else if (body != 'bala') {
      final p = temple[body == 'murugan' ? (lk.hairStyle == 'full' ? 'full' : 'bald') : body]!;
      hairSheet(c, curveOf(hx, hy, r, p.$1), curveOf(hx, hy, r, p.$2, p.$3), lk.hair, r, parted: false, strands: 0.8);
    }
    if (body == 'malli' && (lk.hairStyle.isEmpty || lk.hairStyle == 'braids' || lk.hairStyle == 'ponytail')) {
      rgb(c, lk.accent2);
      ell(c, hx - r * 0.92, hy + r * 0.3, r * 0.13, r * 0.1);
      c.fill();
    }
    if (body == 'malli' || body == 'grandma') earring(c, hx - r * 0.12, hy + r * 0.38, r, lk.jewel, swing: (mo.lag * mo.mirror * -0.12).clamp(-0.5, 0.5));
    if (body == 'murugan' && lk.hairStyle != 'full') _dab(c, hx + r * 0.1, hy - r * 0.78, r * 0.32, r * 0.12, const C3(1, 0.95, 0.88), 0.5, r * 0.08);
  }
  if (body == 'malli' && !c.painted) {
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
    if (!c.painted) {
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
    }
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
    if (c.painted) {
    } else if (lk.hairStyle == 'full') {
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
    if (c.painted) {
      c.save();
      c.moveTo(hx - r * 1.4, hy + r * 0.12);
      c.lineTo(hx - r * 1.4, hy - r * 1.4);
      c.lineTo(hx + r * 1.3, hy - r * 1.4);
      c.lineTo(hx + r * 0.8, hy - r * 0.52);
      c.curveTo(hx + r * 0.2, hy - r * 0.52, hx - r * 0.3, hy - r * 0.22, hx - r, hy + r * 0.08);
      c.closePath();
      c.clip();
      for (var i = 0; i < 46; i++) {
        final q = pi * 0.95 + (i + 0.5) / 46 * pi, tip = 0.9 + 0.17 * (0.5 + 0.5 * _cos((q - pi * 0.95) * 14)), k = 0.15 + 0.12 * math.max(0, -_sin(q)) + 0.03 * (i % 3);
        c.setRgba(k * 1.08, k, k * 0.95, 0.6);
        c.setLineWidth(r * 0.02);
        c.moveTo(hx + _cos(q) * r * 0.4 - r * 0.1, hy - r * 0.32 + _sin(q) * r * 0.2);
        c.curveTo(hx + _cos(q + 0.06) * r * 0.62, hy - r * 0.24 + _sin(q + 0.06) * r * 0.55, hx + _cos(q) * r * 0.82, hy - r * 0.14 + _sin(q) * r * 0.78, hx + _cos(q) * r * tip, hy - r * 0.12 + _sin(q) * r * tip * 0.95);
        c.stroke();
      }
      c.restore();
    }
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
    Map<int, (double, double, String)>? hands,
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
  if (!paintedFigures) {
  c.moveTo(x - 23 * u, y - 2 * u);
  c.curveTo(x - 24 * u, y - 14 * u, x - 8 * u, y - 17 * u, x, y - 15 * u);
  c.curveTo(x + 8 * u, y - 17 * u, x + 24 * u, y - 14 * u, x + 23 * u, y - 2 * u);
  c.curveTo(x + 10 * u, y + 2 * u, x - 10 * u, y + 2 * u, x - 23 * u, y - 2 * u);
  c.closePath();
  fillStroke(c, bot, lw: u * 0.7);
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
  }
  // upper body drawn with the standard person, legs hidden by the lap
  c.save();
  c.rectangle(x - 200 * u, y - 200 * u, 400 * u, 186 * u);
  c.clip();
  person(c, who, x, y + 27 * u, h,
      t: t, mouth: mouth, blink: blink, expr: expr, look: look, arm: arm, stick: false, charLook: lk, hands: paintedFigures
          ? {
              for (final s in const [-1, 1])
                if (hands?[s] ?? (arm?[s] == null ? (-4.5, 15.0, 'rest') : null) case final told?) s: told,
            }
          : hands);
  c.restore();
  if (paintedFigures) {
    // the lap lies in front of the body
    final was = figureShadow;
    figureShadow = false;
    _shadeLayer(c, x, y, h, 1, () => lap(c, lk, x, y, u));
    figureShadow = was;
  }
}

/// Seen from behind (facing into the picture). arms 0..1 raise.
void personBack(Cx c, String who, double x, double y, double h, {double t = 0, double arms = 0.0, CharLook? charLook}) {
  if (charLook?.creature case final cr?) {
    drawCreature(c, cr, x, y, h, t: t, arm: {1: 0.2 + arms, -1: 0.2 + arms});
    return;
  }
  final lk = charLook ?? CharLook.preset(who);
  final u = h / 100;
  final top = lk.sideCloth.$1, bot = lk.sideCloth.$2;
  final mo = lk.body == 'malli' ? watch(c, lk, x, y, u) : null;
  final hx = x + (mo == null ? 0 : mo.lag * 0.6 * u * mo.mirror), hy = y - 77 * u, r = 14 * u;
  if (paintedFigures) {
    person(c, lk.body, x, y, h, charLook: lk, t: t, stick: false, back: true, arm: {1: 0.15 + arms * (lk.body == 'malli' ? 2.3 : 1.05), -1: 0.15 + arms * (lk.body == 'malli' ? 2.3 : 1.05)});
    return;
  }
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
  markFocus(c, hx, hy, r);
  for (final s in const [-1, 1]) {
    final sx = hx + s * 9.5 * u, sy = y - 59 * u, a = 0.15 + arms * 2.3;
    final ex = sx + s * _sin(a) * 20 * u, ey = sy + _cos(a) * 20 * u;
    taper(c, sx, sy, ex, ey, 6 * u, 4.5 * u, lk.skin);
    hand(c, ex, ey, 3 * u, arms > 0.5 ? pi : 0, lk.skin, s.toDouble());
    taper(c, sx, sy, sx + (ex - sx) * 0.4, sy + (ey - sy) * 0.4, 8 * u, 6.5 * u, top);
  }
  final shy = y - 62 * u;
  c.moveTo(hx - 9 * u, shy);
  c.curveTo(hx - 3 * u, shy - 1.5 * u, hx + 3 * u, shy - 1.5 * u, hx + 9 * u, shy);
  c.curveTo(hx + 11.5 * u, shy + 5 * u, hx + 11.5 * u, shy + 10 * u, hx + 11 * u, shy + 14 * u);
  c.lineTo(hx - 11 * u, shy + 14 * u);
  c.curveTo(hx - 11.5 * u, shy + 10 * u, hx - 11.5 * u, shy + 5 * u, hx - 9 * u, shy);
  c.closePath();
  fillStroke(c, top, lw: 0.7 * u);
  final hem = shy + 31 * u;
  final q = mo!.cloth('skirt', hx - 10 * u, hx + 10 * u, shy + 12 * u, x - 18 * u, x + 18 * u, hem, stiff: 88, drag: 4.6, g: 0.55, most: 13);
  c.moveTo(hx - 10 * u, shy + 12 * u);
  c.lineTo(hx + 10 * u, shy + 12 * u);
  _curve(c, q, hx + 13 * u, shy + 20 * u, x + 17 * u, hem - 4 * u, x + 18 * u, hem);
  _curve(c, q, x + 8 * u, hem + 3 * u, x - 8 * u, hem + 3 * u, x - 18 * u, hem);
  _curve(c, q, x - 17 * u, hem - 4 * u, hx - 13 * u, shy + 20 * u, hx - 10 * u, shy + 12 * u);
  c.closePath();
  fillStroke(c, bot, lw: 0.7 * u);
  for (final s in const [-1.0, 1.0]) {
    ear(c, hx + s * r * 0.93, hy + r * 0.1, r, s, lk.skin, lk.skinD);
  }
  rgb(c, lk.hair);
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
    final b = mo.cloth('braid$s', bx, bx, hy + r * 0.5, bx + s * r * 0.05, bx + s * r * 0.05, hy + r * 2.9, cols: 1, stiff: 56, drag: 3.2, g: 0.85, most: 15);
    c.moveTo(bx, hy + r * 0.5);
    _curve(c, b, bx + s * r * 0.1, hy + r * 1.4, bx, hy + r * 2.2, bx + s * r * 0.05, hy + r * 2.9);
    c.stroke();
    final end = b(bx + s * r * 0.05, hy + r * 2.9);
    rgb(c, lk.accent2);
    ell(c, end.$1, end.$2 + r * 0.05, r * 0.2, r * 0.13);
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
