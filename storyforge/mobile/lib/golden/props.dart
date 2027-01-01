// Drawings the app learns: anything new a script asks for (a bullock cart, a
// clay pot, a bicycle...) is written by Gemini as a small JSON drawing that the
// app can paint in the Golden Seed style (soft light from the top left, shading,
// outline, soft shadow, simple motion). Karthik previews it, approves it, and it
// is kept in the library for good.
//
// The format (a 100 x 100 box, y down, the object stands on y = 100):
// {"name": "bullock cart", "aspect": 1.6,
//  "parts": [
//    {"shape": "rect", "x": 10, "y": 40, "w": 80, "h": 25, "color": "#a0522d", "round": 3},
//    {"shape": "ellipse", "x": 25, "y": 80, "w": 30, "h": 30, "color": "#6b4423", "move": "spin"},
//    {"shape": "polygon", "points": [[0,60],[10,40],[20,60]], "color": "#c8a070"},
//    {"shape": "line", "points": [[5,60],[95,60]], "color": "#3a2a1a", "width": 2}
//  ]}
// "aspect" = width / height of the drawn object. "move": spin | sway | bob | glow.
// "shade": false for flat parts (eyes, stripes). Parts are drawn in order.
import 'dart:math' as math;

import 'art.dart' show fillStroke, glow, ink;
import 'cx.dart';
import 'places4.dart' show softShadow;
import 'real.dart';

class PropError implements Exception {
  final String message;
  PropError(this.message);
  @override
  String toString() => message;
}

const propShapes = {'rect', 'ellipse', 'polygon', 'line', 'path', 'curve'}; // path and curve are smooth
const propMoves = {'spin', 'sway', 'bob', 'glow', 'leg', 'flap', 'fin', 'flick'};

class PropPart {
  final String shape;
  final double x, y, w, h, round, width;
  final List<(double, double)> points;
  final C3 color;
  final bool shade;
  final String? move;
  final double opacity; // 1 = solid; light beams, glass, mist are see-through
  // detailed drawings only (real.dart):
  final C3? color2, texColor; // blends into this colour; colour of the texture
  final String blend, finish, texture; // blend: down | right | up | corner
  final double bend, phase; // how much the wind moves it; its place in the step or wing beat (0-1)
  final double? widthEnd; // a line that gets thinner
  final bool inside; // painted only on the solid part before it (a blush, a stripe)
  final double softEdge; // 0 = crisp; bigger = melts away at the edge
  final (double, double)? pivot, ribFrom, ribMid, ribTo; // what it turns around; the middle rib of a leaf
  PropPart(this.shape,
      {this.x = 0,
      this.y = 0,
      this.w = 0,
      this.h = 0,
      this.round = 0,
      this.width = 2,
      this.points = const [],
      required this.color,
      this.shade = true,
      this.move,
      this.opacity = 1,
      this.color2,
      this.texColor,
      this.blend = 'down',
      this.finish = 'matte',
      this.texture = 'none',
      this.bend = 1,
      this.phase = 0,
      this.widthEnd,
      this.inside = false,
      this.softEdge = 0,
      this.pivot,
      this.ribFrom,
      this.ribMid,
      this.ribTo});

  /// Centre of the part (spin and sway turn around it).
  (double, double) get centre {
    if (points.isEmpty) return (x + w / 2, y + h / 2);
    var sx = 0.0, sy = 0.0;
    for (final (a, b) in points) {
      sx += a;
      sy += b;
    }
    return (sx / points.length, sy / points.length);
  }

  Map<String, Object?> toJson() => {
        'shape': shape,
        if (points.isEmpty) ...{'x': x, 'y': y, 'w': w, 'h': h},
        if (points.isNotEmpty) 'points': [for (final (a, b) in points) [a, b]],
        if (round > 0) 'round': round,
        if (shape == 'line' || shape == 'curve') 'width': width,
        if (color2 != null) 'color2': hexOf(color2!),
        if (texColor != null) 'texture_color': hexOf(texColor!),
        if (blend != 'down') 'blend': blend,
        if (finish != 'matte') 'finish': finish,
        if (texture != 'none') 'texture': texture,
        if (bend != 1) 'bend': bend,
        if (phase != 0) 'phase': phase,
        if (widthEnd != null) 'width_end': widthEnd,
        if (inside) 'inside': true,
        if (softEdge > 0) 'soft_edge': softEdge,
        if (pivot != null) 'pivot': [pivot!.$1, pivot!.$2],
        if (ribFrom != null && ribMid != null && ribTo != null)
          'rib': [for (final (a, b) in [ribFrom!, ribMid!, ribTo!]) [a, b]],
        'color': hexOf(color),
        if (!shade) 'shade': false,
        if (move != null) 'move': move,
        if (opacity < 1) 'opacity': opacity,
      };
}

class PropDef {
  final String name;
  final double aspect;
  final List<PropPart> parts;
  final String kind; // thing (an object) | place (a whole background)
  final bool detailed; // painted by real.dart
  final Motion? motion; // how the real thing moves
  final double? sizeM, spine; // real height in metres; the line a body bends along
  final List<String> credits; // whose photos it was drawn from
  PropDef(this.name, this.aspect, this.parts,
      {this.kind = 'thing', this.detailed = false, this.motion, this.sizeM, this.spine, this.credits = const []});

  /// The same drawing under another name, or with its photo credits.
  PropDef copy({String? name, List<String>? credits}) => PropDef(name ?? this.name, aspect, parts,
      kind: kind, detailed: detailed, motion: motion, sizeM: sizeM, spine: spine, credits: credits ?? this.credits);

  /// Its height beside Malli (1.3 m tall, 205 pixels), as in real life; very
  /// small things are drawn a little bigger so they can be seen.
  double heightBesideMalli() => sizeM == null
      ? math.min(190.0, 700 / aspect)
      : math.min((sizeM! * 158).clamp(34.0, 520.0), 900 / aspect).toDouble();

  bool get isPlace => kind == 'place';

  Map<String, Object?> toJson() =>
      {'name': name, 'aspect': aspect, if (isPlace) 'kind': 'place',
        if (detailed) 'detailed': true,
        if (motion != null) 'motion': motion!.toJson(),
        if (sizeM != null) 'size_m': sizeM,
        if (spine != null) 'spine': spine,
        if (credits.isNotEmpty) 'credits': credits,
        'parts': [for (final p in parts) p.toJson()]};

  /// Reads and checks a drawing; anything the app can't paint safely is refused.
  factory PropDef.fromJson(Object? j) {
    if (j is! Map) throw PropError('The drawing is not a JSON object.');
    final name = (j['name'] ?? '').toString().trim().toLowerCase();
    if (name.isEmpty || name.length > 200) throw PropError('The drawing needs a short name.');
    final aspect = _num(j['aspect'] ?? 1, 'aspect');
    if (aspect < 0.1 || aspect > 14) throw PropError('aspect must be between 0.1 and 14.');
    final raw = j['parts'];
    if (raw is! List || raw.isEmpty) throw PropError('The drawing has no parts.');
    final kind = j['kind'] == 'place' ? 'place' : 'thing';
    if (raw.length > (kind == 'place' ? 220 : 180)) throw PropError('Too many parts (${raw.length}).');
    final detailed = j['detailed'] == true;
    final parts = <PropPart>[];
    for (var i = 0; i < raw.length; i++) {
      final p = raw[i];
      if (p is! Map) throw PropError('Part ${i + 1} is not an object.');
      final shape = (p['shape'] ?? '').toString();
      if (!propShapes.contains(shape)) throw PropError('Part ${i + 1}: unknown shape "$shape".');
      final color = parseHex(p['color'], i);
      final move = p['move']?.toString();
      (double, double)? pt(Object? v) =>
          v is List && v.length == 2 && v[0] is num && v[1] is num ? ((v[0] as num).toDouble(), (v[1] as num).toDouble()) : null;
      String one(String k, Set<String> ok, String d) => ok.contains(p[k]) ? p[k] as String : d;
      double soft(String k, double d, double lo, double hi) => p[k] is num ? (p[k] as num).toDouble().clamp(lo, hi).toDouble() : d;
      final color2 = p['color2'] == null ? null : parseHex(p['color2'], i);
      final texColor = p['texture_color'] == null ? null : parseHex(p['texture_color'], i);
      final blend = one('blend', const {'down', 'right', 'up', 'corner'}, 'down');
      final finish = one('finish', realFinishes, 'matte'), texture = one('texture', realTextures, 'none');
      final bend = soft('bend', 1, 0, 2), phase = soft('phase', 0, 0, 1), pivot = pt(p['pivot']);
      final widthEnd = p['width_end'] is num ? soft('width_end', 1, 0.1, 40) : null;
      final inside = p['inside'] == true;
      final softEdge = soft('soft_edge', 0, 0, 30);
      final rl = p['rib'];
      final rib = rl is List && rl.length == 3 ? [for (final q in rl) pt(q)] : const [null, null, null];
      final op = _num(p['opacity'] ?? 1, 'opacity').clamp(0.05, 1.0).toDouble();
      if (move != null && move.isNotEmpty && !propMoves.contains(move)) {
        throw PropError('Part ${i + 1}: unknown move "$move".');
      }
      double coord(String k) {
        final v = _num(p[k] ?? 0, 'part ${i + 1} $k');
        if (v < -30 || v > 130) throw PropError('Part ${i + 1}: $k=$v is outside the drawing.');
        return v;
      }

      if (shape == 'polygon' || shape == 'line' || shape == 'path' || shape == 'curve') {
        final pts = p['points'];
        final min = shape == 'polygon' || shape == 'path' ? 3 : 2;
        if (pts is! List || pts.length < min || pts.length > 80) {
          throw PropError('Part ${i + 1}: $shape needs $min to 60 points.');
        }
        final out = <(double, double)>[];
        for (final q in pts) {
          if (q is! List || q.length != 2) throw PropError('Part ${i + 1}: a point must be [x, y].');
          final a = _num(q[0], 'point'), b = _num(q[1], 'point');
          if (a < -30 || a > 130 || b < -30 || b > 130) throw PropError('Part ${i + 1}: a point is outside the drawing.');
          out.add((a, b));
        }
        final width = _num(p['width'] ?? 2, 'width').clamp(0.3, 40.0).toDouble();
        parts.add(PropPart(shape,
            points: out,
            color: color,
            width: width,
            shade: p['shade'] != false,
            move: move?.isEmpty == true ? null : move,
            opacity: op,
            color2: color2,
            texColor: texColor,
            blend: blend,
            finish: finish,
            texture: texture,
            bend: bend,
            phase: phase,
            widthEnd: widthEnd,
            inside: inside,
            softEdge: softEdge,
            pivot: pivot,
            ribFrom: rib[0],
            ribMid: rib[1],
            ribTo: rib[2]));
      } else {
        final w = coord('w'), h = coord('h');
        if (w <= 0 || h <= 0) throw PropError('Part ${i + 1}: w and h must be more than 0.');
        parts.add(PropPart(shape,
            x: coord('x'),
            y: coord('y'),
            w: w,
            h: h,
            round: _num(p['round'] ?? 0, 'round').clamp(0.0, 50.0).toDouble(),
            color: color,
            shade: p['shade'] != false,
            move: move?.isEmpty == true ? null : move,
            opacity: op,
            color2: color2,
            texColor: texColor,
            blend: blend,
            finish: finish,
            texture: texture,
            bend: bend,
            phase: phase,
            widthEnd: widthEnd,
            inside: inside,
            softEdge: softEdge,
            pivot: pivot,
            ribFrom: rib[0],
            ribMid: rib[1],
            ribTo: rib[2]));
      }
    }
    final size = j['size_m'], spine = j['spine'];
    return PropDef(name, kind == 'place' ? 16 / 9 : aspect, parts,
        kind: kind,
        detailed: detailed,
        motion: detailed && kind != 'place' ? Motion.fromJson(j['motion'], name) : null,
        sizeM: size is num && size > 0 ? size.toDouble().clamp(0.005, 60).toDouble() : null,
        spine: spine is num ? spine.toDouble().clamp(0, 100).toDouble() : null,
        credits: [for (final x in (j['credits'] is List ? j['credits'] as List : const [])) '$x'].take(4).toList());
  }
}

double _num(Object? v, String what) {
  final d = v is num ? v.toDouble() : double.tryParse('$v');
  if (d == null || !d.isFinite) throw PropError('$what is not a number.');
  return d;
}

C3 parseHex(Object? v, [int i = 0]) {
  final s = (v ?? '').toString().trim();
  final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(s);
  if (m == null) throw PropError('Part ${i + 1}: colour "$s" must look like #a0522d.');
  final n = int.parse(m.group(1)!, radix: 16);
  return C3(((n >> 16) & 255) / 255, ((n >> 8) & 255) / 255, (n & 255) / 255);
}

String hexOf(C3 k) =>
    '#${[k.r, k.g, k.b].map((v) => (v * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0')).join()}';

C3 _mix(C3 a, C3 b, double t) => C3(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t);

/// Paints [p] standing on the ground at ([x], [groundY]), [height] pixels tall,
/// at time [t] (for its motion). [flip] mirrors it left-right.
void drawProp(Cx c, PropDef p, double x, double groundY, double height, double t,
    {bool flip = false, bool shadow = true, double travel = 0, bool moving = false, SceneLight? light}) {
  if (p.detailed) {
    return drawReal(c, p, x, groundY, height, t,
        flip: flip, shadow: shadow, travel: travel, moving: moving, light: light ?? lightFor(null));
  }
  // places are big: a thin ink line, and none around the backdrop parts
  final outline = p.isPlace ? 0.22 : 1.0;
  final u = height / 100; // one drawing unit in pixels (vertically)
  final wpx = height * p.aspect;
  final ux = wpx / 100; // horizontally
  if (shadow) softShadow(c, x, groundY, wpx * 0.55, height * 0.06, 0.35);
  final lw = math.max(p.isPlace ? 0.8 : 1.2, height * 0.012 * outline);
  c.save();
  c.translate(x - (flip ? -wpx / 2 : wpx / 2), groundY - height);
  c.scale(flip ? -ux : ux, u);
  final lwU = lw / u; // the outline width in drawing units
  for (final part in p.parts) {
    c.save();
    final (cx, cy) = part.centre;
    switch (part.move) {
      case 'spin':
        c.translate(cx, cy);
        c.rotate(t * 2.4);
        c.translate(-cx, -cy);
      case 'sway':
        c.translate(cx, cy + (part.points.isEmpty ? part.h / 2 : 0));
        c.rotate(math.sin(t * 1.6) * 0.08);
        c.translate(-cx, -cy - (part.points.isEmpty ? part.h / 2 : 0));
      case 'bob':
        c.translate(0, math.sin(t * 2.2) * 2.0);
      default:
        break;
    }
    if (part.move == 'glow') {
      glow(c, cx, cy, math.max(part.w, 12) * (1.2 + 0.15 * math.sin(t * 3)), part.color, 0.45);
    }
    if (part.opacity < 1) c.pushOpacity(part.opacity);
    _shape(c, part);
    if (part.shape == 'line') {
      rgb(c, part.color);
      c.setLineWidth(part.width);
      c.stroke();
    } else if (part.shade) {
      // light from the top left: lighter there, darker at the bottom right
      final (x0, y0, x1, y1) = _bounds(part);
      final g = LinearGradient(x0, y0, x1, y1)
        ..stopRgb(0, _mix(part.color, const C3(1, 0.97, 0.88), 0.28).r, _mix(part.color, const C3(1, 0.97, 0.88), 0.28).g,
            _mix(part.color, const C3(1, 0.97, 0.88), 0.28).b)
        ..stopRgb(0.55, part.color.r, part.color.g, part.color.b)
        ..stopRgb(1, (part.color * 0.62).r, (part.color * 0.62).g, (part.color * 0.62).b);
      c.setSource(g);
      final (bx0, by0, bx1, by1) = _bounds(part);
      final backdrop = p.isPlace && (bx1 - bx0) * (by1 - by0) > 100 * 100 * 0.3;
      if (backdrop) {
        c.fill();
      } else {
        c.fillPreserve();
        rgb(c, ink);
        c.setLineWidth(lwU);
        c.stroke();
      }
    } else {
      fillStroke(c, part.color, lw: 0);
    }
    if (part.opacity < 1) c.popOpacity();
    c.restore();
  }
  c.restore();
}

(double, double, double, double) _bounds(PropPart p) {
  if (p.points.isEmpty) return (p.x, p.y, p.x + p.w, p.y + p.h);
  var x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
  for (final (a, b) in p.points) {
    x0 = math.min(x0, a);
    y0 = math.min(y0, b);
    x1 = math.max(x1, a);
    y1 = math.max(y1, b);
  }
  return (x0, y0, x1 == x0 ? x0 + 1 : x1, y1 == y0 ? y0 + 1 : y1);
}

void _shape(Cx c, PropPart p) {
  c.newPath();
  switch (p.shape) {
    case 'rect':
      final r = math.min(p.round, math.min(p.w, p.h) / 2);
      if (r <= 0) {
        c.rectangle(p.x, p.y, p.w, p.h);
      } else {
        c.moveTo(p.x + r, p.y);
        c.lineTo(p.x + p.w - r, p.y);
        c.curveTo(p.x + p.w, p.y, p.x + p.w, p.y, p.x + p.w, p.y + r);
        c.lineTo(p.x + p.w, p.y + p.h - r);
        c.curveTo(p.x + p.w, p.y + p.h, p.x + p.w, p.y + p.h, p.x + p.w - r, p.y + p.h);
        c.lineTo(p.x + r, p.y + p.h);
        c.curveTo(p.x, p.y + p.h, p.x, p.y + p.h, p.x, p.y + p.h - r);
        c.lineTo(p.x, p.y + r);
        c.curveTo(p.x, p.y, p.x, p.y, p.x + r, p.y);
        c.closePath();
      }
    case 'ellipse':
      ell(c, p.x + p.w / 2, p.y + p.h / 2, p.w / 2, p.h / 2);
    case 'polygon' || 'line':
      c.moveTo(p.points.first.$1, p.points.first.$2);
      for (final (a, b) in p.points.skip(1)) {
        c.lineTo(a, b);
      }
      if (p.shape == 'polygon') c.closePath();
  }
}

/// Drawings available while a film is drawn (loaded from the library first).
final Map<String, PropDef> propBook = {};

/// The prompt that asks Gemini for a drawing of [thing].
String propPrompt(String thing) => '''You draw simple, clear objects for a 2D cartoon (an Indian village story, warm colours) as JSON.
Draw: "$thing"
Rules:
- A 100 x 100 box, x to the right, y DOWN. The object stands on the ground at y = 100 and fills the box.
- "aspect" = the object's width divided by its height (a cart is about 1.6, a lamp post about 0.3).
- Shapes: "rect" (x, y, w, h, optional "round"), "ellipse" (x, y, w, h = its bounding box),
  "polygon" (points: [[x,y], ...], 3-60 points), "line" (points, "width").
- Every part has "color" as "#rrggbb". Realistic, natural colours. Parts are drawn in order: back first.
- 8 to 60 parts: enough detail to recognise it at once (wheels, spokes, handles, legs, rim, rope...).
- Optional "move": "spin" (wheels, fans), "sway" (flags, leaves, cloth), "bob" (floating), "glow" (flames, lights).
- Optional "shade": false for small flat details (stripes, spokes).
- No text, no faces, no people.
Answer with ONLY the JSON: {"name": "...", "aspect": 1.0, "parts": [ ... ]}''';

/// The prompt that asks Gemini for a whole place (a background) called [place].
String placePrompt(String place) => '''You draw backgrounds (places) for a 2D cartoon (an Indian village mystery story, warm colours, soft light) as JSON.
Draw the place: "$place"
Rules:
- The picture is a 16:9 frame mapped to a 100 x 100 box, x to the right, y DOWN. Cover the WHOLE box, edge to edge.
- Sky or ceiling at the top, walls or far scenery in the middle, the ground or floor from about y = 80 to y = 100.
  People will stand on the ground at y = 90, in the middle (x 30 to 70): keep that area clear (no big objects there).
- "aspect" must be 1.78.
- Shapes: "rect" (x, y, w, h, optional "round"), "ellipse" (x, y, w, h), "polygon" (points: [[x,y], ...]), "line" (points, "width").
- Every part has "color" as "#rrggbb". Draw back to front: the first part is the sky/back wall covering everything.
- 40 to 150 parts: enough detail to recognise the place at once (windows, doors, shelves, trees, lamps, textures).
- Optional "move": "sway" (leaves, cloth), "glow" (lamps, fire, magic), "spin" (fans, wheels), "bob".
- Optional "shade": false for flat details. Optional "opacity" (0.1-0.5) for light beams, mist, glass.
  No text, no people, no animals.
Answer with ONLY the JSON: {"name": "...", "kind": "place", "aspect": 1.78, "parts": [ ... ]}''';
