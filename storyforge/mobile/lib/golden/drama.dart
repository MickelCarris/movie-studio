// Suspense, the way the great dark series tell it: hard light that leaves half
// a face in shadow, eyes alone in a narrow strip, a slow push while somebody
// thinks without moving the lips, a red room when the truth comes out.
//
// A script asks for it beside a name or in a scene heading:
//   Malli (thinks): She never asked my name.        <- lips closed, slow push
//   Bala (coldly, half shadow): I know who you are.
//   Grandma (eyes): ...
//   [Close-up of Malli's eyes]
//   SCENE 4 - Night. Village square. Dark style.    <- the whole scene
// or once for the film, under the title:  STYLE: dark
import 'dart:math' as math;
import 'dart:ui' as ui;

/// 'gloom' is the quiet one: only the darker room, for wide shots of a dark scene.
const dramaLooks = {'shadow', 'eyes', 'red', 'mind', 'gloom'};

const _asks = {
  'eyes': r"eyes only|only (?:her|his|the) eyes|close-?up of [\w' ]*eyes|eyes close-?up|(?:^|, )(?:the )?eyes$|eyes narrow|eyes widen",
  'red': r'red light|blood[- ]red|in red|truth comes out|reveals? the truth',
  'mind': r'\bthinks\b|\bthinking\b|in (?:her|his) mind|to (?:her|him)self|inner voice|\bthought\b',
  'shadow': r'half (?:in )?shadow|in (?:the )?shadows?|dramatic|\bcoldly\b|threatening|menacing|ominous|dark look|sinister',
};

/// Which look the words beside a name (or an action line) ask for.
String? dramaIn(String text) {
  for (final e in _asks.entries) {
    if (RegExp(e.value, caseSensitive: false).hasMatch(text.trim())) return e.key;
  }
  return null;
}

bool darkStyle(String text) =>
    RegExp(r'\b(dark|suspense|thriller|death note) style\b|\bstyle\s*[:\-]\s*(dark|suspense|thriller)', caseSensitive: false).hasMatch(text);

/// In a dark scene, the look for one spoken line: mostly half shadow; the
/// eyes for what is whispered or sudden; red for the last line of the scene
/// when it hits hard. Never the same strong look twice in a row.
String dramaFor(String line, String how, {required bool last, required String? before, required int n}) {
  final asked = dramaIn(how);
  if (asked != null) return asked;
  final hard = line.contains('!') || RegExp(r'\b(never|dead|die|blood|liar|lie|know|truth|fake|secret|kill|gone)\b', caseSensitive: false).hasMatch(line);
  if (last && hard && before != 'red') return 'red';
  final short = line.split(RegExp(r'\s+')).length <= 5;
  if (short && (line.contains('...') || line.contains('?') || how.contains('whisper')) && before != 'eyes') return 'eyes';
  return 'shadow';
}

double _smooth(double x) => x <= 0 ? 0 : x >= 1 ? 1 : x * x * (3 - 2 * x);

/// Contrast, a little less colour, and a tint in the dark parts.
List<double> _grade(double sat, double gain, double lift, double r, double g, double b) {
  const lr = 0.3, lg = 0.59, lb = 0.11;
  List<double> row(int i, double t) => [
        for (final (j, l) in const [(0, lr), (1, lg), (2, lb)]) ((1 - sat) * l + (i == j ? sat : 0)) * gain * t,
        0, lift,
      ];
  return [...row(0, r), ...row(1, g), ...row(2, b), 0, 0, 0, 1, 0];
}

const _all = ui.Rect.fromLTWH(0, 0, 1280, 720);

/// Lights the finished [scene] again. [heads] are (x, y, radius) of the faces
/// in it; [light] is where the light comes from (-1 left).
void paintDrama(ui.Canvas cv, ui.Picture scene, String look, double t, double d, List<(double, double, double)> heads, {double? light}) {
  final side = light ?? -1.0; // no side given: she looks straight at us
  final p = d <= 0 ? 0.0 : (t / d).clamp(0.0, 1.0);
  final h = heads.isEmpty ? (640.0, 330.0, 170.0) : heads.reduce((a, b) => (a.$1 - 640).abs() - a.$3 * 0.5 <= (b.$1 - 640).abs() - b.$3 * 0.5 ? a : b);
  final red = look == 'red', eyes = look == 'eyes';
  cv.save();
  cv.clipRect(_all);
  // the slow push goes to the face, not to the middle of the picture
  final zoom = eyes ? (455 / h.$3).clamp(1.15, 6.0) * (1 + 0.05 * p) : (look == 'mind' ? 1.07 : 1.0) + (look == 'mind' ? 0.16 : red ? 0.12 : look == 'gloom' ? 0.03 : 0.07) * _smooth(p);
  final eyeY = h.$2 + h.$3 * 0.22;
  final fx = eyes ? h.$1 : 640 + ((h.$1 - 640) * 0.8).clamp(-560 * (1 - 1 / zoom), 560 * (1 - 1 / zoom)), fy = eyes ? eyeY : 360 + ((h.$2 - 360) * 0.8).clamp(-300 * (1 - 1 / zoom), 300 * (1 - 1 / zoom));
  cv.save();
  cv.translate(640, 360);
  if (look == 'mind') cv.rotate(-0.022 * side * _smooth(p));
  cv.scale(zoom);
  cv.translate(-fx, -fy);
  cv.saveLayer(
      _all.inflate(60),
      ui.Paint()
        ..colorFilter = ui.ColorFilter.matrix(red
            ? _grade(0.12, 1.55, -10, 1.35, 0.42, 0.38)
            : look == 'mind'
                ? _grade(0.55, 1.26, -10, 0.86, 0.96, 1.16)
                : _grade(0.72, look == 'gloom' ? 1.06 : 1.24, -10, 0.95, 0.98, 1.08)));
  cv.drawPicture(scene);
  cv.restore();
  // the edge of the shadow runs down the middle of the face, round the nose
  final x = h.$1 + side * h.$3 * (light == null ? -0.04 : 0.16), y = h.$2, r = h.$3, s = -side;
  final edge = ui.Path()
    ..moveTo(x - s * r * 2.6, y - r * 9)
    ..lineTo(x + s * r * 0.10, y - r * 0.95)
    ..cubicTo(x - s * r * 0.02, y - r * 0.5, x + s * r * 0.16, y - r * 0.18, x + s * r * 0.02, y + r * 0.12)
    ..cubicTo(x - s * r * 0.10, y + r * 0.30, x + s * r * 0.14, y + r * 0.42, x + s * r * 0.05, y + r * 0.62)
    ..cubicTo(x - s * r * 0.02, y + r * 0.9, x + s * r * 0.35, y + r * 1.05, x + s * r * 0.42, y + r * 1.5)
    ..lineTo(x + s * r * 0.75, y + r * 9)
    ..lineTo(x + s * 4000, y + r * 9)
    ..lineTo(x + s * 4000, y - r * 9)
    ..close();
  final breathe = 0.02 * math.sin(t * 1.7);
  if (look != 'gloom' && heads.isNotEmpty) cv.drawPath(
      edge,
      ui.Paint()
        ..blendMode = ui.BlendMode.multiply
        ..color = red ? const ui.Color(0xFF38070B) : ui.Color.lerp(const ui.Color(0xFF2B3350), const ui.Color(0xFF232A45), 0.5 + breathe * 20)!
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, r * 0.045));
  // the eye in the shadow still catches a spark
  cv.restore();
  // the far corner of the room falls away
  final cx = 640 + (h.$1 - fx) * zoom - side * -60, cy = 360 + (h.$2 - fy) * zoom;
  cv.drawRect(
      _all,
      ui.Paint()
        ..blendMode = ui.BlendMode.multiply
        ..shader = ui.Gradient.radial(ui.Offset(cx, cy), 860, [const ui.Color(0xFFFFFFFF), red ? const ui.Color(0xFF4A0A0E) : const ui.Color(0xFF2A3250)], const [0.40, 1.0]));
  // a blade of light from the window side
  if (!eyes) {
    final ex = side < 0 ? 0.0 : 1280.0;
    cv.drawRect(
        _all,
        ui.Paint()
          ..blendMode = ui.BlendMode.screen
          ..shader = ui.Gradient.linear(ui.Offset(ex, 120), ui.Offset(ex - side * 620, 420), [red ? const ui.Color(0x66FF3A28) : const ui.Color(0x38A9C4FF), const ui.Color(0x00000000)]));
  }
  if (eyes) {
    // black closes in until only the eyes are left
    final open = 122 + 190 * (1 - _smooth(t / 0.22));
    final k = ui.Paint()..color = const ui.Color(0xFF000000);
    cv.drawRect(ui.Rect.fromLTRB(0, 0, 1280, 360 - open), k);
    cv.drawRect(ui.Rect.fromLTRB(0, 360 + open, 1280, 720), k);
    final g = -300 + 1900 * _smooth((t - 0.25) / 0.55);
    cv.save();
    cv.clipRect(ui.Rect.fromLTRB(0, 360 - open, 1280, 360 + open));
    cv.drawRect(
        _all,
        ui.Paint()
          ..blendMode = ui.BlendMode.screen
          ..shader = ui.Gradient.linear(ui.Offset(g - 130, 300), ui.Offset(g + 130, 420), const [ui.Color(0x00FFFFFF), ui.Color(0x4DDCE8FF), ui.Color(0x00FFFFFF)], const [0, 0.5, 1]));
    cv.restore();
  }
  cv.restore();
}
