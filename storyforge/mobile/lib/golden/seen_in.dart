// A face seen through something: the bars of a window at night, an opened golden
// leaf, or a crack in the tree.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'art.dart';
import 'cx.dart';

const _all = ui.Rect.fromLTWH(-200, -200, 1680, 1120);

ui.Path _hole(String kind) {
  if (kind == 'leaf') {
    return ui.Path()
      ..moveTo(640, 770)
      ..cubicTo(210, 620, 200, 190, 640, -60)
      ..cubicTo(1080, 190, 1070, 620, 640, 770)
      ..close();
  }
  const left = <double>[600, 470, 500, 380, 420, 350, 400, 370, 450, 520];
  const right = <double>[680, 800, 770, 900, 860, 925, 880, 900, 820, 760];
  final p = ui.Path()..moveTo(640, -80);
  for (var i = 0; i < left.length; i++) {
    p.lineTo(left[i], -20.0 + i * 82);
  }
  for (var i = right.length - 1; i >= 0; i--) {
    p.lineTo(right[i], -45.0 + i * 82);
  }
  return p..close();
}

void beginSeenIn(Cx c, String kind, double t) {
  final cv = c.cv;
  if (kind == 'window') {
    // the lamp burns behind her
    glow(c, 790, 330, 520, const C3(1, 0.66, 0.26), 0.7 + 0.04 * math.sin(t * 9));
    return;
  }
  final h = _hole(kind).transform(c.ctm.m4());
  final leaf = kind == 'leaf';
  cv.drawRect(_all, ui.Paint()..color = leaf ? const ui.Color(0x66140A02) : const ui.Color(0xB0180C06));
  cv.drawPath(h, ui.Paint()
    ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 34)
    ..color = const ui.Color(0xCCFFB840));
  cv.save();
  cv.clipPath(h);
  cv.drawRect(_all, ui.Paint()
    ..shader = ui.Gradient.radial(const ui.Offset(640, 340), 520,
        leaf ? const [ui.Color(0xFFFFE08A), ui.Color(0xFFE0A52E), ui.Color(0xFF9A5E10)] : const [ui.Color(0xFFE8A840), ui.Color(0xFF8A4C12), ui.Color(0xFF241006)], const [0, 0.55, 1]));
  if (leaf) {
    final v = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 7
      ..color = const ui.Color(0x808A520E);
    for (var i = 0; i < 8; i++) {
      cv.drawLine(ui.Offset(640, 700.0 - i * 90), ui.Offset(200, 600.0 - i * 90), v);
      cv.drawLine(ui.Offset(640, 700.0 - i * 90), ui.Offset(1080, 600.0 - i * 90), v);
    }
  }
}

void endSeenIn(Cx c, String kind, double t) {
  final cv = c.cv;
  if (kind == 'window') {
    // cold night on the side away from the lamp, then the bars in front of her
    cv.drawRect(_all, ui.Paint()..shader = ui.Gradient.linear(const ui.Offset(200, 0), const ui.Offset(900, 0), const [ui.Color(0x8C081030), ui.Color(0x00081030)]));
    for (final x in const [150.0, 420.0, 862.0, 1130.0]) {
      cv.drawRect(ui.Rect.fromLTWH(x - 16, -200, 32, 1120), ui.Paint()..shader = ui.Gradient.linear(ui.Offset(x - 16, 0), ui.Offset(x + 16, 0), const [ui.Color(0xFF0C0A10), ui.Color(0xFF3A353D), ui.Color(0xFF5A4A40), ui.Color(0xFF15111A)], const [0, 0.35, 0.7, 1]));
    }
    return;
  }
  final h = _hole(kind).transform(c.ctm.m4());
  if (kind == 'leaf') cv.drawRect(_all, ui.Paint()..color = const ui.Color(0x44FFB43C));
  cv.drawRect(_all, ui.Paint()..shader = ui.Gradient.radial(const ui.Offset(640, 360), 480, const [ui.Color(0x00000000), ui.Color(0x00000000), ui.Color(0x99200E04)], const [0, 0.6, 1]));
  cv.restore();
  for (final (w, k) in const [(20.0, ui.Color(0xFF1C0E06)), (9.0, ui.Color(0xFF7A4A16)), (3.0, ui.Color(0xFFF0B850))]) {
    cv.drawPath(h, ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeJoin = ui.StrokeJoin.round
      ..color = k);
  }
}
