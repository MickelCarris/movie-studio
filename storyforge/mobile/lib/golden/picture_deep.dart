// Films a picture that was taken apart (see picture_split.dart): one camera
// for everything. What is near passes quickly, what is far hardly moves, and
// the people in between act. Dust, glowing seeds and leaves float at their own
// distances, before and behind them.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'art.dart' show focusMarks;
import 'picture_act.dart';
import 'picture_face.dart';
import 'picture_shot.dart';
import 'picture_split.dart';

double _rnd(double n) {
  final v = math.sin(n * 91.7) * 43758.5453;
  return v - v.floorToDouble();
}

double _wave(double t, double s) => math.sin(t * 0.9 + s) * 0.5 + math.sin(t * 1.7 + s * 2.3) * 0.3 + math.sin(t * 2.9 + s * 4.1) * 0.2;

/// What floats in the air of a place.
enum Air { dust, seeds, leaves }

final _tri = () {
  const nx = deepNx + 2, ny = deepNy + 2;
  final out = <int>[];
  for (var j = 1; j < ny; j++) {
    for (var i = 1; i < nx; i++) {
      final o = j * nx + i;
      out.addAll([o - nx - 1, o - nx, o - 1, o - 1, o - nx, o]);
    }
  }
  return Uint16List.fromList(out);
}();

/// One body in the picture and what it does; [face] is null for a bird.
class Actor {
  final PicFace? face;
  final Act act;
  final ActStyle style;
  const Actor(this.face, this.act, this.style);
}

void paintDeep(ui.Canvas cv, ShotPicture p, double t, double d, List<FaceNow> faces, List<Actor> actors,
    {PicFace? speaker, String move = '', double shake = 0, double seed = 1, double side = 0, Air air = Air.dust, bool night = false}) {
  final deep = p.deep!, w = p.w, h = p.h, people = deep.cut != null;
  // ---- the camera
  final u = (t / math.max(0.1, d)).clamp(0.0, 1.0), e = 0.5 - 0.5 * math.cos(math.pi * (0.08 + 0.84 * u)), q = (e - 0.016) / 0.968;
  final fit = math.max(1280 / w, 720 / h), way = _rnd(seed) < 0.5 ? -1.0 : 1.0;
  final main = speaker ?? (p.faces.isEmpty ? null : p.faces.reduce((a, b) => a.size > b.size ? a : b));
  final body = people ? deep.bodyOf(main) : null;
  if (move.isEmpty) move = const ['in', 'left', 'right', 'out'][(_rnd(seed) * 4).floor()];
  double go(double a, double b) => a + (b - a) * q;
  // Near and far grow together, as through one lens: no rushing, no bending.
  var z0 = 1.08, dx = 0.0, to = 0.3;
  const dz = 0.0;
  switch (move) {
    case 'close':
      z0 = body == null ? 1.3 : (720 * 0.40 / ((body.chinY - body.eyeY) * 1.95 * fit)).clamp(1.1, 2.3);
      dx = way * go(-9, 9);
      z0 *= go(1, 1.03);
      to = 1;
    case 'out':
      dx = way * go(9, -9);
      z0 *= go(1.05, 1);
    case 'left' || 'right':
      dx = (move == 'left' ? 1 : -1) * go(26, -26);
    default:
      dx = way * go(-14, 14);
      z0 *= go(1, people ? 1.05 : 1.10);
  }
  // a camera held by a person, not by a machine
  dx += 1.2 * _wave(t * 0.8, seed);
  final dy = 2 * _wave(t * 0.55, seed + 4);
  final sx = shake * (math.sin(t * 17.3) + 0.6 * math.sin(t * 29.1 + 1)), sy = shake * (math.sin(t * 21.7 + 2) + 0.6 * math.sin(t * 33.9));
  const keep = 0.93; // what stands this near stays where it is when the camera glides
  final s0 = fit * z0, halfW = 640 / s0, halfH = 360 / s0, rim = (16 + shake * 2) / s0;
  var px = w / 2, py = h / 2;
  if (body != null) {
    // room in front of the face, on the side to which it speaks
    px += (body.cx - px) * to + side * 0.075 * 1280 / s0;
    // the face a little above the middle
    final fy = body.eyeY + (body.chinY - body.eyeY) * (to == 1 ? 0.95 : 0.6);
    py += (fy - py) * to;
  }
  px = w <= 2 * (halfW + rim) ? w / 2 : px.clamp(halfW + rim, w - halfW - rim);
  py = h <= 2 * (halfH + rim) ? h / 2 : py.clamp(halfH + rim, h - halfH - rim);
  (double, double) at(double x, double y, double near) {
    final z = s0 / (1 - dz * near);
    return (640 + sx + (x - px) * z - dx * (near - keep), 360 + sy + (y - py) * z - dy * (near - keep));
  }

  // ---- the place, pulled by its depth; a mirrored rim keeps its edges out of sight
  const nx = deepNx + 2, ny = deepNy + 2;
  final pos = Float32List(nx * ny * 2), tex = Float32List(nx * ny * 2);
  for (var j = 0; j < ny; j++) {
    for (var i = 0; i < nx; i++) {
      final x = i == 0 ? -0.14 * w : i == nx - 1 ? 1.14 * w : (i - 1) * w / (deepNx - 1), y = j == 0 ? -0.14 * h : j == ny - 1 ? 1.14 * h : (j - 1) * h / (deepNy - 1);
      final near = 0.08 + 0.86 * deep.depth[(j - 1).clamp(0, deepNy - 1) * deepNx + (i - 1).clamp(0, deepNx - 1)];
      final (a, b) = at(x, y, near);
      final o = (j * nx + i) * 2;
      pos[o] = a;
      pos[o + 1] = b;
      tex[o] = x;
      tex[o + 1] = y;
    }
  }
  final net = ui.Vertices.raw(ui.VertexMode.triangles, pos, textureCoordinates: tex, indices: _tri);
  cv.drawVertices(net, ui.BlendMode.srcOver, ui.Paint()
    ..shader = deep.paper
    ..filterQuality = ui.FilterQuality.medium);
  net.dispose();

  // ---- what floats; [near] above 1 is between the people and the lens
  void mote(int i, double near, double r, double al) {
    final x = (i * 271.3 + t * (9 + i % 5 * 4)) % 1400 - 60, y = 740 - (i * 137.7 + t * (12 + i % 4 * 7)) % 800, z = 1 / (1 - dz * near);
    final c = ui.Offset(640 + (x - 640) * z - dx * (near - keep), 360 + (y - 360) * z);
    final g = al * (0.45 + 0.55 * math.pow(math.sin(t * (0.8 + i % 7 * 0.13) + i), 2));
    final warm = air != Air.dust;
    if (warm) {
      cv.drawCircle(c, r * 4.5, ui.Paint()
        ..blendMode = ui.BlendMode.plus
        ..shader = ui.Gradient.radial(c, r * 4.5, [ui.Color.fromRGBO(255, 170, 70, g * 0.35), const ui.Color(0x00FFAA46)]));
    }
    cv.drawCircle(c, r * 1.5, ui.Paint()
      ..blendMode = ui.BlendMode.plus
      ..shader = ui.Gradient.radial(c, r * 1.5, [warm ? ui.Color.fromRGBO(255, 218, 145, g) : ui.Color.fromRGBO(255, 246, 225, g * 0.5), const ui.Color(0x00FFDA91)], const [0.35, 1]));
  }

  for (var i = 0; i < 16; i++) {
    mote(i, 0.2 + 0.04 * (i % 12), 1.3, night ? 0.8 : 0.45);
  }
  if (night && people) {
    // thin mist between them and the place
    for (var i = 0; i < 5; i++) {
      final near = 0.35 + 0.07 * i, c = ui.Offset((i * 311.0 + t * 14) % 1560 - 140 - dx * (near - keep), 480 + (i * 61) % 170.0);
      cv.save();
      cv.translate(c.dx, c.dy);
      cv.scale(1, 0.26);
      cv.drawCircle(ui.Offset.zero, 330, ui.Paint()
        ..blendMode = ui.BlendMode.plus
        ..shader = ui.Gradient.radial(ui.Offset.zero, 330, const [ui.Color(0x12788CA8), ui.Color(0x00788CA8)]));
      cv.restore();
    }
  }

  // ---- the people
  if (people) {
    final z = s0 / (1 - dz);
    final bodies = [for (final a in actors) deep.bodyOf(a.face)], calm = actors.length > 1 ? 0.62 : 1.0;
    (double, double) moved(double x, double y) {
      if (actors.length == 1) return bodies.first.move(x, y, actors.first.act, t, actors.first.style);
      var sw = 0.0, ax = 0.0, ay = 0.0;
      for (var i = 0; i < actors.length; i++) {
        final b = bodies[i], g = math.exp(-math.pow((x - b.cx) / (b.half * 1.3), 2)).toDouble();
        if (g < 0.01) continue;
        final (a, c) = b.move(x, y, actors[i].act, t, actors[i].style, calm: calm);
        sw += g;
        ax += (a - x) * g;
        ay += (c - y) * g;
      }
      if (sw == 0) return (x, y);
      final k = sw > 1 ? 1 / sw : 1.0;
      return (x + ax * k, y + ay * k);
    }

    for (var i = 0; i < p.faces.length; i++) {
      final n = faces[i], a = actors.where((a) => identical(a.face, p.faces[i])).firstOrNull;
      n.then = moved;
      if (a == null) continue;
      // the eyes are there before the head
      n
        ..lookX = n.lookX * 0.4 + 0.034 * a.act.eyes(t)
        ..lookY = n.lookY * 0.5 + 0.010 * a.act.chin(t)
        ..yaw = n.yaw * 0.6 + 0.028 * a.act.turn(t) * a.style.size
        ..brow += 0.016 * a.act.shrug(t);
    }
    cv.save();
    cv.translate(640 + sx - dx * (1 - keep), 360 + sy - dy * (1 - keep));
    cv.scale(z);
    cv.translate(-px, -py);
    paintPeople(cv, p, faces, speaker: speaker, body: actors.isEmpty ? null : moved);
    cv.restore();
    for (final f in p.faces) {
      if (speaker != null && !identical(f, speaker)) continue;
      final (x, y) = actors.isEmpty ? (f.midX, f.eyeY) : moved(f.midX, f.eyeY + 0.2 * f.size);
      focusMarks.add((640 + (x - px) * z, 360 + (y - py) * z, f.size * 1.2 * z));
    }
    if (p.faces.isEmpty && body != null) focusMarks.add((640 + (body.cx - px) * z, 360 + (body.eyeY - py) * z, body.half * z));
  }

  // ---- before the people, out of focus
  // (never across people: a speck on a face looks like a fault)
  for (var i = 30; !people && i < (night ? 37 : 34); i++) {
    mote(i, 1.35 + 0.12 * (i % 4), 3.2, 0.45);
  }
  if (air == Air.leaves && !people) {
    for (var i = 0; i < 3; i++) {
      final near = 1.5 + 0.25 * i, c = (t / (6.5 + i) + i * 0.37 + _rnd(seed + i)) % 1;
      cv.save();
      cv.translate(1420 - 1650 * c + 60 * math.sin(t + i) - dx * (near - keep), (i == 1 ? 600 : 50 + i * 30) + 90 * c + 26 * math.sin(t * 1.7 + i * 2));
      cv.rotate(t * 0.7 + i * 2);
      cv.scale(1, 0.55 + 0.4 * math.sin(t * 1.3 + i));
      cv.drawPath(
          ui.Path()
            ..moveTo(-34, 0)
            ..quadraticBezierTo(0, -26, 36, 0)
            ..quadraticBezierTo(0, 26, -34, 0),
          ui.Paint()
            ..color = const ui.Color.fromRGBO(214, 140, 44, 0.55)
            ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 7));
      cv.restore();
    }
  }
  cv.drawRect(const ui.Rect.fromLTWH(0, 0, 1280, 720), ui.Paint()..shader = ui.Gradient.radial(const ui.Offset(640, 350), 820, [const ui.Color(0x00000000), const ui.Color(0x00000000), night ? const ui.Color(0x90000006) : const ui.Color(0x60000006)], const [0, 0.5, 1]));
}

/// The place as a lens sees it that looks at the people: the further behind
/// them, the softer.
ui.Picture softPlace(ui.Image back, ui.Image far) {
  final full = ui.Rect.fromLTWH(0, 0, back.width.toDouble(), back.height.toDouble()), k = back.width / 1920;
  final rec = ui.PictureRecorder(), cv = ui.Canvas(rec, full);
  cv.drawImage(back, ui.Offset.zero, ui.Paint());
  for (final (sigma, gain, from) in [(2.6 * k, 2.2, -0.45), (6.5 * k, 2.4, -1.25)]) {
    cv.saveLayer(full, ui.Paint());
    cv.drawImage(back, ui.Offset.zero, ui.Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: ui.TileMode.mirror));
    cv.drawImageRect(far, ui.Rect.fromLTWH(0, 0, far.width.toDouble(), far.height.toDouble()), full, ui.Paint()
      ..blendMode = ui.BlendMode.dstIn
      ..filterQuality = ui.FilterQuality.medium
      ..colorFilter = ui.ColorFilter.matrix([1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, gain, 255 * from]));
    cv.restore();
  }
  cv.drawRect(full, ui.Paint()..color = const ui.Color(0x14000000)); // and the people stand out
  return rec.endRecording();
}
