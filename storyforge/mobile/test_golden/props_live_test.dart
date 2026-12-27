import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:gtest/golden/cx.dart';
import 'package:gtest/golden/props.dart';
import 'package:gtest/golden_ui/prop_library.dart';

// Real Gemini (needs GK); draws THINGS and saves previews to /tmp/live_*.png
void main() {
  test('live drawings', () async {
    final key = Platform.environment['GK'];
    if (key == null) return;
    for (final thing in (Platform.environment['THINGS'] ?? 'bicycle').split(',')) {
      try {
        final p = await drawWithGemini(thing, place: Platform.environment['PLACE'] == '1', client: http.Client(), key: key, model: Platform.environment['GM'] ?? 'gemini-flash-latest');
        File('/tmp/live_${thing.replaceAll(' ', '_')}.json').writeAsStringSync(jsonEncode(p.toJson()));
        final rec = ui.PictureRecorder();
        final cv = ui.Canvas(rec);
        cv.drawRect(const ui.Rect.fromLTWH(0, 0, 640, 400), ui.Paint()..color = const ui.Color(0xFFF3E9D6));
        if (p.isPlace) {
          drawProp(Cx(cv), p, 320, 380, 360, 0.7, shadow: false);
        } else {
          final h = (330.0).clamp(10.0, 580 / p.aspect).toDouble();
          drawProp(Cx(cv), p, 320, 370, h, 0.7);
        }
        final img = await rec.endRecording().toImage(640, 400);
        File('/tmp/live_${thing.replaceAll(' ', '_')}.png')
            .writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        print('OK $thing ${p.parts.length} parts');
      } catch (e) {
        print('FAIL $thing $e');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
