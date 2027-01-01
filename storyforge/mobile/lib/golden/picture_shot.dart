// A shot made from a picture (from Gemini, or a photo of a drawing): the camera
// moves through it, and the faces in it live: they speak the line of the shot,
// blink, look, nod and breathe. The picture is laid on a net, and the net is
// pulled like skin; only the inside of the mouth and the eyelids are drawn.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'art.dart' show focusMarks;
import 'lips.dart';
import 'picture_act.dart';
import 'picture_face.dart';

/// The picture of one shot, ready to be filmed.
class ShotPicture {
  final ui.Image image;
  final List<PicFace> faces;
  _Net? _net;
  PicFace? _netFor;
  ui.ImageShader? _paper;
  /// The picture taken apart into people and place, when the app could do that.
  final DeepPicture? deep;
  ShotPicture(this.image, this.faces, {this.deep});

  /// What the net of the faces is cut from.
  ui.Image get people => deep?.cut ?? image;
  double get w => image.width.toDouble();
  double get h => image.height.toDouble();

  /// Who speaks: the face with that name, or the only one, or the biggest.
  PicFace? faceOf(String? who) {
    if (faces.isEmpty) return null;
    for (final f in faces) {
      if (who != null && f.who.toLowerCase() == who.toLowerCase()) return f;
    }
    // named faces belong to others
    final free = [for (final f in faces) if (f.who.isEmpty || who == null) f];
    if (free.isEmpty) return null;
    return free.reduce((a, b) => a.size >= b.size ? a : b);
  }

  void dispose() {
    image.dispose();
    deep?.dispose();
  }
}

/// The layers of a picture with depth.
class DeepPicture {
  final ui.Image? cut; // the people alone; null = nobody stands out
  final ui.Image back; // the place, also where they hid it
  final Float32List depth; // see [deepNx]
  final Uint8List mask; // see [maskNx]
  ui.ImageShader? _paper;
  final _bodies = <PicFace?, PicBody>{};
  DeepPicture(this.cut, this.back, this.depth, this.mask);

  ui.ImageShader get paper => _paper ??= ui.ImageShader(back, ui.TileMode.mirror, ui.TileMode.mirror, Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]), filterQuality: ui.FilterQuality.medium);

  PicBody bodyOf(PicFace? f) => _bodies[f] ??= PicBody.measure(mask, back.width, back.height, f);

  void dispose() {
    cut?.dispose();
    back.dispose();
  }
}

/// What a face does in one moment.
class FaceNow {
  MouthNow mouth;
  double blink, brow, smile, lookX, lookY, yaw, nod, lean;

  /// Where the whole body takes a point of the picture afterwards.
  (double, double) Function(double, double)? then;
  FaceNow({this.mouth = mouthRest, this.blink = 0, this.brow = 0, this.smile = 0, this.lookX = 0, this.lookY = 0, this.yaw = 0, this.nod = 0, this.lean = 0});
}

double _s(double a, double b, double x) {
  final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

double _bell(double x, double w) => math.exp(-(x * x) / (w * w));
double _wave(double t, double s) => math.sin(t * 0.9 + s) * 0.5 + math.sin(t * 1.7 + s * 2.3) * 0.3 + math.sin(t * 2.9 + s * 4.1) * 0.2;
double _rnd(double n) {
  final v = math.sin(n * 91.7) * 43758.5453;
  return v - v.floorToDouble();
}

/// Natural small life of a face at [t]; [lips] when it speaks.
FaceNow liveFace(double t, double d, int seed, {Lips? lips, double lead = 0, String expr = '', double blink = 0}) {
  final n = FaceNow(blink: blink);
  var nod = 0.0;
  if (lips != null) {
    n.mouth = lips.at(t - lead, 30);
    for (final s in lips.strong) {
      nod += _bell(t - lead - s - 0.02, 0.17);
    }
  }
  final talk = lips == null ? 0.0 : _s(lead - 0.1, lead + 0.15, t) * (1 - _s(lead + lips.frames.length / 30 - 0.15, lead + lips.frames.length / 30 + 0.1, t));
  // the head finds a new place now and then and rests there; it never swings like a clock
  double places(double every, int salt) {
    final k = (t / every).floor(), q = _s(0, 0.45 / every, t / every - k);
    double p(int i) => _rnd(i * 7.3 + seed * 13.1 + salt * 3.7) * 2 - 1;
    return p(k - 1) + (p(k) - p(k - 1)) * q;
  }

  n
    ..nod = 0.0165 * nod * (0.6 + 0.4 * talk) + 0.005 * _wave(t, seed * 1.7)
    ..yaw = (0.010 + 0.022 * talk) * places(1.7, 1) + 0.008 * _wave(t * 0.8, seed + 2.0)
    ..lean = (0.4 + 1.1 * talk) * places(2.6, 2) + 0.25 * _wave(t * 0.7, seed + 5.0)
    ..brow = 0.010 * nod + 0.012 * talk * math.max(0, places(1.9, 3));
  // a quick look aside while thinking, then back to the other one
  final k = (t / 2.9).floor(), at = k * 2.9 + 0.5 + 1.2 * _rnd(k * 5.1 + seed);
  if (_rnd(k * 3.3 + seed * 1.9) < 0.55) {
    final q = _s(at, at + 0.06, t) * (1 - _s(at + 0.55, at + 0.61, t));
    n
      ..lookX = (_rnd(k * 1.7 + seed) < 0.5 ? -1 : 1) * 0.024 * q
      ..lookY = 0.008 * (_rnd(k * 2.9 + seed) * 2 - 1) * q;
  }
  switch (expr) {
    case 'smile':
      n.smile = 0.75 - 0.35 * talk;
    case 'worried':
      n
        ..brow += 0.022
        ..smile = -0.35;
    case 'surprised':
      n.brow += 0.035;
    case 'angry':
      n
        ..brow -= 0.03
        ..smile = -0.45;
  }
  return n;
}

class _Net {
  final Float32List rest; // places on the picture
  final Int8List side; // -1 above the lips of the speaking face, 1 below, 0 = elsewhere
  final Uint16List tri;
  _Net(this.rest, this.side, this.tri);
}

_Net _weave(ShotPicture p, PicFace? speaker) {
  final wide = p.deep == null ? 22 : 56; // a body that moves needs a finer net
  List<double> lines(double end, List<(double, double, double)> fine) {
    // coarse everywhere, fine across the faces
    final out = <double>[0];
    while (out.last < end) {
      final at = out.last;
      var step = end / wide;
      for (final (a, b, s) in fine) {
        if (at >= a && at < b) {
          step = math.min(step, s);
        } else if (at < a) {
          step = math.min(step, math.max(s, a - at));
        }
      }
      out.add(math.min(end, at + step));
    }
    return out;
  }

  // about 90 x 90 points at the most
  final k = p.faces.length > 1 ? 0.075 : 0.058;
  final xs = lines(p.w, [for (final f in p.faces) (f.midX - 1.25 * f.size, f.midX + 1.25 * f.size, f.size * k)]);
  final ys = lines(p.h, [for (final f in p.faces) (f.eyeY - 0.9 * f.size, f.mouthY + 0.75 * f.size, f.size * k)]);
  var split = -1;
  if (speaker != null) {
    // one row of the net lies exactly between the lips, twice
    final y = speaker.mouthY;
    split = 0;
    for (var i = 1; i < ys.length; i++) {
      if ((ys[i] - y).abs() < (ys[split] - y).abs()) split = i;
    }
    ys[split] = y;
    ys.insert(split, y);
  }
  final nx = xs.length, ny = ys.length, rest = Float32List(nx * ny * 2), side = Int8List(nx * ny), tri = <int>[];
  for (var j = 0; j < ny; j++) {
    for (var i = 0; i < nx; i++) {
      final o = j * nx + i;
      var y = ys[j];
      if (speaker != null) {
        final f = speaker, inside = 1 - _s(1.0, 1.7, (xs[i] - f.mouthX).abs() / ((f.x1 - f.x0) / 2));
        y += (f.lipAt(xs[i]) - f.mouthY) * inside * _bell(y - f.mouthY, 0.3 * f.size);
        // only the lips themselves part; beside them both rows go together
        side[o] = (xs[i] - f.mouthX).abs() >= (f.x1 - f.x0) / 2 ? 0 : (j <= split ? -1 : 1);
      }
      rest[o * 2] = xs[i];
      rest[o * 2 + 1] = y;
      if (i == 0 || j == 0 || j == split + 1 && split >= 0) continue;
      tri.addAll([o - nx - 1, o - nx, o - 1, o - 1, o - nx, o]);
    }
  }
  return _Net(rest, side, Uint16List.fromList(tri));
}

/// How the mouth of [f] stands, in picture points.
class _Mouth {
  final PicFace f;
  final FaceNow n;
  final double k, cx, hw, open, round;
  _Mouth(this.f, this.n)
      : k = f.size / 150,
        cx = f.mouthX,
        hw = (f.x1 - f.x0) / 2,
        open = n.mouth.open,
        round = ((1 - n.mouth.wide) / 0.34).clamp(0.0, 1.0);

  double pr(double u) => math.pow(math.max(0.0, 1 - u * u), 0.72 - 0.22 * round).toDouble();
  double up(double u) => (open * 4.2 + round * 0.8 * math.min(1, open * 12)) * k * pr(u);
  double down(double u) => open * 25 * k * pr(u);
  double chin(double x) => open * 13.5 * k * _bell(x - f.midX, 0.66 * f.size);
  double lift(double u, double y) => n.smile * 5 * k * math.pow(math.min(1.35, u.abs()), 2) * _bell(y - (f.mouthY - 10 * k), 36 * k) * (u.abs() > 1.6 ? 0 : math.exp(-math.pow(u.abs() / 1.5, 6).toDouble()));

  /// Pulls a point of the lower face; [side] tells above from below the lips.
  (double, double) move(double x, double y, int side) {
    final u = (x - cx) / hw, dy = y - f.mouthY;
    if (dy < -70 * k || dy > 175 * k || u.abs() > 2.6) return (x, y);
    final line = u.abs() < 1 ? f.lipAt(x) : (u < 0 ? f.lip.first : f.lip.last);
    var yy = y - lift(u, y);
    if (side < 0 || side == 0 && y < line) {
      yy -= up(u) * _bell(line - y, 20 * k);
    } else {
      final t = math.max(0.0, y - line), fl = _bell(t, 26 * k), c = chin(x) * (1 - _s(f.chin - 2 * k, f.chin + 75 * k, y));
      yy += down(u) * fl + c * (1 - fl);
    }
    final g = _bell(dy, 42 * k) * math.exp(-math.pow((x - cx) / (100 * k), 4).toDouble());
    return (cx + (x - cx) * (1 + (n.mouth.wide - 1) * g), yy);
  }
}

/// Turns, nods and leans the whole head around the neck.
(double, double) _head(PicFace f, FaceNow n, double x, double y) {
  final (a, b) = _turn(f, n, x, y);
  return n.then == null ? (a, b) : n.then!(a, b);
}

(double, double) _turn(PicFace f, FaceNow n, double x, double y) {
  final s = f.size, dx = (x - f.midX) / s, dy = (y - (f.eyeY - 0.1 * s)) / s;
  final far = math.sqrt(dx * dx / 1.9 + dy * dy / 2.45);
  if (far > 1.45) return (x, y);
  // full on the head, nothing at the shoulders and in the room behind
  final w = (1 - _s(0.92, 1.42, far)) * (1 - _s(f.chin - 0.1 * s, f.chin + 0.75 * s, y));
  final deep = _bell(dx, 0.8) * _bell((y - (f.eyeY + 0.25 * s)) / s, 1.0);
  var px = x + n.yaw * s * (0.45 * w + 0.85 * deep * w), py = y + n.nod * s * (0.5 * w + 0.9 * deep * w);
  final a = n.lean * math.pi / 180 * w, ox = f.midX, oy = f.chin + 0.2 * s, c = math.cos(a), q = math.sin(a);
  final rx = px - ox, ry = py - oy;
  px = ox + rx * c - ry * q;
  py = oy + rx * q + ry * c;
  return (px, py);
}

(double, double) _brows(PicFace f, FaceNow n, double x, double y) {
  var yy = y;
  for (final e in [f.left, f.right]) {
    yy -= n.brow * f.size * _bell(x - e.x, 0.42 * f.size) * _bell(y - (e.y - 0.44 * f.size), 0.15 * f.size);
    // the iris looks aside, the lids stay
    final q = math.pow((x - e.x) / e.hw, 2) + math.pow((y - e.y) / e.hh, 2);
    if (q < 1) {
      x += n.lookX * f.size * (1 - q);
      yy += n.lookY * f.size * (1 - q);
    }
  }
  return (x, yy);
}

/// Draws the picture (or the people cut out of it) on the net: lips, lids,
/// heads, and with [body] everything else that moves.
void paintPeople(ui.Canvas cv, ShotPicture p, List<FaceNow> faces, {PicFace? speaker, (double, double) Function(double, double)? body}) {
  if (p._net == null || !identical(p._netFor, speaker)) {
    p._net = _weave(p, speaker);
    p._netFor = speaker;
  }
  final net = p._net!;
  // ---- the net, pulled
  final n = net.rest.length ~/ 2, at = Float32List(n * 2);
  final mouths = [for (var i = 0; i < p.faces.length; i++) identical(p.faces[i], speaker) ? _Mouth(p.faces[i], faces[i]) : null];
  for (var i = 0; i < n; i++) {
    var x = net.rest[i * 2].toDouble(), y = net.rest[i * 2 + 1].toDouble();
    for (var q = 0; q < p.faces.length; q++) {
      final f = p.faces[q];
      if ((x - f.midX).abs() > 2.2 * f.size || (y - f.eyeY).abs() > 2.6 * f.size) continue;
      final mo = mouths[q];
      (x, y) = _brows(f, faces[q], x, y);
      if (mo != null) (x, y) = mo.move(x, y, net.side[i]);
      (x, y) = _turn(f, faces[q], x, y);
    }
    if (body != null) (x, y) = body(x, y);
    at[i * 2] = x;
    at[i * 2 + 1] = y;
  }
  final skin = ui.Vertices.raw(ui.VertexMode.triangles, at, textureCoordinates: net.rest, indices: net.tri);
  p._paper ??= ui.ImageShader(p.people, ui.TileMode.clamp, ui.TileMode.clamp, Float64List.fromList([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]), filterQuality: ui.FilterQuality.medium);
  if (speaker case final f?) {
    // where the net parts at the corners of the mouth, skin shows and no hole
    final r = ui.Rect.fromLTRB(f.x0 - 0.2 * f.size, f.mouthY - 0.3 * f.size, f.x1 + 0.2 * f.size, f.mouthY + 0.3 * f.size);
    final (ax, ay) = _head(f, faces[p.faces.indexOf(f)], f.mouthX, f.mouthY);
    cv.drawImageRect(p.people, r, r.shift(ui.Offset(ax - f.mouthX, ay - f.mouthY)), ui.Paint());
  }
  cv.drawVertices(skin, ui.BlendMode.srcOver, ui.Paint()
    ..shader = p._paper
    ..filterQuality = ui.FilterQuality.medium);
  skin.dispose();
  for (var q = 0; q < p.faces.length; q++) {
    final f = p.faces[q];
    if (mouths[q] case final mo?) _inside(cv, mo, (x, y) => _head(f, faces[q], x, y));
    if (faces[q].blink > 0.02) _lids(cv, p, f, faces[q]);
  }
}

/// Films [p] on a 1280x720 canvas at [t] of [d] seconds. [move] is how the
/// camera goes: in, close, out, left, right, still; '' = chosen by itself.
void paintPicture(ui.Canvas cv, ShotPicture p, double t, double d, List<FaceNow> faces, {PicFace? speaker, double shake = 0, double seed = 1, String move = '', bool flicker = false}) {
  // ---- the camera
  final u = (t / math.max(0.1, d)).clamp(0.0, 1.0), e = u * u * (3 - 2 * u) * 0.5 + u * 0.5;
  final fit = math.max(1280 / p.w, 720 / p.h);
  final target = speaker ?? (p.faces.isEmpty ? null : p.faces.reduce((a, b) => a.size > b.size ? a : b));
  if (move.isEmpty) move = speaker != null ? 'in' : const ['in', 'left', 'right', 'out'][(_rnd(seed) * 4).floor()];
  var z = 1.05, fx = p.w / 2, fy = p.h / 2;
  final hx = target?.midX ?? p.w / 2, hy = target == null ? p.h * 0.46 : target.eyeY + target.size * 0.35;
  switch (move) {
    case 'in':
      z = 1.04 + 0.13 * e;
      final q = 0.25 + 0.55 * e;
      fx += (hx - fx) * q;
      fy += (hy - fy) * q;
    case 'close':
      // close to the one who speaks: the face fills half of the picture
      final near = target == null ? 1.35 : (720 * 0.5 / (target.size * 2.3 * fit)).clamp(1.0, 3.0);
      z = near * (0.97 + 0.07 * e);
      fx = hx;
      fy = hy;
    case 'out':
      z = 1.17 - 0.12 * e;
    case 'left' || 'right':
      z = 1.13;
      fx += (move == 'left' ? 1 : -1) * p.w * 0.05 * (1 - 2 * e);
    default:
      z = 1.04;
  }
  z *= fit;
  // a camera held by a person, not by a machine
  final sx = 1.6 * _wave(t * 0.8, seed) + shake * (math.sin(t * 17.3) + 0.6 * math.sin(t * 29.1 + 1)), sy = 1.2 * _wave(t * 0.8, seed + 4) + shake * (math.sin(t * 21.7 + 2) + 0.6 * math.sin(t * 33.9));
  final halfW = 640 / z, halfH = 360 / z, m = 8 / z + shake * 2 / z;
  fx = p.w <= 2 * (halfW + m) ? p.w / 2 : fx.clamp(halfW + m, p.w - halfW - m);
  fy = p.h <= 2 * (halfH + m) ? p.h / 2 : fy.clamp(halfH + m, p.h - halfH - m);
  cv.save();
  cv.translate(640 + sx, 360 + sy);
  cv.scale(z);
  cv.translate(-fx, -fy);
  paintPeople(cv, p, faces, speaker: speaker);
  if (flicker) {
    // fire, lamps and glowing eyes: only what is bright and warm breathes
    final a = 0.16 + 0.13 * math.sin(t * 2.3 + seed) + 0.09 * _wave(t * 5, seed + 1);
    if (a > 0.01) {
      cv.drawImage(p.image, ui.Offset.zero, ui.Paint()
        ..blendMode = ui.BlendMode.plus
        ..filterQuality = ui.FilterQuality.low
        ..colorFilter = ui.ColorFilter.matrix([3 * a, 1.5 * a, -1.5 * a, 0, -640 * a, 1.6 * a, 1.2 * a, -0.9 * a, 0, -400 * a, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0]));
    }
  }
  cv.restore();
  for (final f in p.faces) {
    // where a tall Short looks
    final (hx, hy) = (640 + (f.midX - fx) * z, 360 + (f.eyeY + 0.2 * f.size - fy) * z);
    if (speaker == null || identical(f, speaker)) focusMarks.add((hx, hy, f.size * 1.2 * z));
  }
  // darker corners hold the eye in the middle
  cv.drawRect(const ui.Rect.fromLTWH(0, 0, 1280, 720), ui.Paint()..shader = ui.Gradient.radial(const ui.Offset(640, 350), 860, const [ui.Color(0x00000000), ui.Color(0x00000000), ui.Color(0x70000008)], const [0, 0.5, 1]));
}

/// The lids come down over the eyes: they are made of the clean skin under
/// the eye, so colour and light are those of the picture; the lashes are their edge.
void _lids(ui.Canvas cv, ShotPicture p, PicFace f, FaceNow n) {
  final k = n.blink.clamp(0.0, 1.0);
  for (final e in [f.left, f.right]) {
    const cols = 18, rows = 6;
    final at = Float32List(cols * rows * 2), from = Float32List(cols * rows * 2), tri = <int>[], shade = Int32List(cols * rows);
    final edge = <ui.Offset>[];
    for (var i = 0; i < cols; i++) {
      final u = i / (cols - 1) * 2 - 1, a = math.sqrt(math.max(0, 1 - u * u)), x = e.x + u * e.hw * 1.16;
      final top = e.y - e.hh * 1.16 * a, low = e.y + e.hh * (0.10 + 0.98 * math.pow(a, 0.8));
      // from the fold above the lashes down to where the lid has come
      final fold = top - (0.34 + 0.22 * (1 - a)) * e.hh, rim = top + (low - top) * k;
      for (var j = 0; j < rows; j++) {
        final v = j / (rows - 1), o = j * cols + i;
        final (px, py) = _head(f, n, x, fold + (rim - fold) * v);
        at[o * 2] = px;
        at[o * 2 + 1] = py;
        from[o * 2] = x;
        from[o * 2 + 1] = e.y + e.hh * (1.42 + 0.34 * a - 0.30 * v);
        // round like a ball: dark in the fold and at the rim, lighter between
        final l = (255 * (0.62 + 0.30 * math.sin(math.pi * math.pow(v, 0.9)) - 0.10 * u * u)).round();
        // melts into the skin above; it comes with the lid
        final solid = j == 0 ? 0 : 255;
        shade[o] = solid << 24 | l << 16 | (l * 0.985).round() << 8 | (l * 0.97).round();
        if (j == rows - 1) edge.add(ui.Offset(px, py));
        if (i > 0 && j > 0) tri.addAll([o - cols - 1, o - cols, o - 1, o - 1, o - cols, o]);
      }
    }
    final lid = ui.Vertices.raw(ui.VertexMode.triangles, at, textureCoordinates: from, colors: shade, indices: Uint16List.fromList(tri));
    cv.drawVertices(lid, ui.BlendMode.modulate, ui.Paint()
      ..shader = p._paper
      ..filterQuality = ui.FilterQuality.medium);
    lid.dispose();
    // the rim with its lashes: a soft dark band, thickest in the middle
    final thick = f.size * 0.030, rim = ui.Path()..moveTo(edge.first.dx, edge.first.dy);
    for (final o in edge.skip(1)) {
      rim.lineTo(o.dx, o.dy);
    }
    for (var i = cols - 2; i > 0; i--) {
      final u = i / (cols - 1) * 2 - 1;
      rim.lineTo(edge[i].dx, edge[i].dy - thick * math.pow(1 - u * u, 0.6));
    }
    rim.close();
    cv.drawPath(rim, ui.Paint()
      ..color = const ui.Color(0xF0120A08)
      ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, f.size * 0.004));
    final hair = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeCap = ui.StrokeCap.round
      ..strokeWidth = 0.009 * f.size
      ..color = ui.Color.fromRGBO(18, 10, 8, 0.85 * k);
    final out = identical(e, f.left) ? -1.0 : 1.0;
    for (var i = 1; i < cols - 1; i++) {
      final u = i / (cols - 1) * 2 - 1, l = f.size * (0.030 + 0.026 * math.max(0, u * out)), o = edge[i] - ui.Offset(0, thick * 0.3);
      cv.drawPath(
          ui.Path()
            ..moveTo(o.dx, o.dy)
            ..quadraticBezierTo(o.dx + (u * 0.5 + out * 0.1) * l, o.dy + l * 0.95 * k, o.dx + (u * 0.9 + out * 0.25) * l * 1.2, o.dy + l * 0.85 * k),
          hair);
    }
  }
}

/// What shows between the lips: the dark, the tongue, the teeth.
void _inside(ui.Canvas cv, _Mouth m, (double, double) Function(double, double) head) {
  if (m.open < 0.03) return;
  final f = m.f, k = m.k, wide = 1 + (m.n.mouth.wide - 1) * 1.0;
  const n = 22;
  final up = <ui.Offset>[], low = <ui.Offset>[]; // still facing us, before the head turns
  for (var i = 0; i <= n; i++) {
    final u = i / n * 2 - 1, x0 = m.cx + u * m.hw, y = f.lipAt(x0), l = m.lift(u, y), x = m.cx + u * m.hw * wide;
    up.add(ui.Offset(x, y - l - m.up(u)));
    low.add(ui.Offset(x, y - l + m.down(u)));
  }
  final gap = low[n ~/ 2].dy - up[n ~/ 2].dy;
  if (gap < 0.8 * k) return;
  ui.Path shape(List<ui.Offset> a, List<ui.Offset> b) => ui.Path()..addPolygon([...a, ...b.reversed], true);
  // the mouth goes where the head goes
  final (ox, oy) = head(m.cx, f.mouthY);
  final (rx, ry) = head(m.cx + 20 * k, f.mouthY);
  final (dx, dy) = head(m.cx, f.mouthY + 20 * k);
  cv.save();
  cv.transform(Float64List.fromList([(rx - ox) / (20 * k), (ry - oy) / (20 * k), 0, 0, (dx - ox) / (20 * k), (dy - oy) / (20 * k), 0, 0, 0, 0, 1, 0, ox, oy, 0, 1]));
  cv.translate(-m.cx, -f.mouthY);
  final hole = shape(up, low), box = hole.getBounds();
  cv.save();
  cv.clipPath(hole);
  cv.drawRect(box.inflate(4 * k), ui.Paint()..shader = ui.Gradient.linear(box.topCenter, box.bottomCenter, const [ui.Color(0xFF1C080A), ui.Color(0xFF431216)]));
  final mid = up[n ~/ 2].dy, floor = low[n ~/ 2].dy, hw = m.hw * wide;
  // tongue: lies low, comes up for l, n, t, th
  final tg = m.n.mouth.tongue, ty = floor - gap * (0.40 + 0.34 * tg);
  final tongue = ui.Rect.fromLTRB(m.cx - hw * 0.68, ty, m.cx + hw * 0.68, floor + gap * 0.5);
  cv.drawOval(
      tongue,
      ui.Paint()
        ..shader = ui.Gradient.linear(tongue.topCenter, ui.Offset(m.cx, floor), const [ui.Color(0xFF7E2F30), ui.Color(0xFFAE4A48)])
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 0.8 * k));
  // upper teeth, a soft row that follows the lip
  final tv = m.n.mouth.teeth.clamp(0.0, 1.0), th = math.min(gap * 0.5, 7.4 * k) * tv;
  if (th > 0.4 * k) {
    double tall(double u) => th * math.pow(math.max(0, 1 - math.pow(u / 0.94, 2)), 0.42);
    final row = shape(up, [for (var i = 0; i <= n; i++) up[i] + ui.Offset(0, tall(i / n * 2 - 1))]);
    cv.drawPath(
        row,
        ui.Paint()
          ..shader = ui.Gradient.linear(ui.Offset(m.cx - hw, mid), ui.Offset(m.cx + hw, mid), const [ui.Color(0xFF6E6159), ui.Color(0xFFD2C8BC), ui.Color(0xFFE9E1D6), ui.Color(0xFFD2C8BC), ui.Color(0xFF6E6159)], const [0.03, 0.27, 0.5, 0.73, 0.97])
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 0.35 * k));
    // the lip throws a shadow on them, and one tooth ends where the next begins
    for (var i = -3; i <= 3; i++) {
      final x = m.cx + (i + 0.5) * 9.6 * k * wide, u = (x - m.cx) / hw;
      if (u.abs() > 0.8) continue;
      final y = up[((u + 1) / 2 * n).round()].dy;
      cv.drawLine(ui.Offset(x, y), ui.Offset(x, y + tall(u) * 0.95), ui.Paint()
        ..strokeWidth = 0.55 * k
        ..color = const ui.Color(0x40543A30));
    }
  }
  // lower teeth only in a wide open mouth
  if (m.open > 0.62) {
    final a = _s(0.62, 0.85, m.open) * 0.7;
    cv.drawPath(
        shape([for (var i = 0; i <= n; i++) low[i] - ui.Offset(0, 3.0 * k * math.pow(math.max(0, 1 - math.pow((i / n * 2 - 1) / 0.72, 2)), 0.5))], low),
        ui.Paint()
          ..color = ui.Color.fromRGBO(170, 156, 144, a)
          ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 0.5 * k));
  }
  // darkest right behind the lips
  cv.drawPath(hole, ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..strokeWidth = 5.5 * k
    ..color = const ui.Color(0x8C140607)
    ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 1.7 * k));
  cv.restore();
  // the edge of the lips, so that nothing looks cut out
  final parted = [for (var i = 0; i <= n; i++) if (low[i].dy - up[i].dy > 1.6 * k) i];
  if (parted.isNotEmpty) cv.drawPath(shape([for (final i in parted) up[i]], [for (final i in parted) low[i]]), ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..strokeWidth = 1.1 * k
    ..color = const ui.Color(0xA0401A18)
    ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, 0.5 * k));
  cv.restore();
}
