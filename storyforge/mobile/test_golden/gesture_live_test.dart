import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:gtest/golden/art.dart' show CharLook;
import 'package:gtest/golden/cx.dart';
import 'package:gtest/golden/gestures.dart';
import 'package:gtest/golden_ui/prop_library.dart';

// Real Gemini actions (needs GK): JSON to /tmp/act_*.json, a strip of 5 poses to /tmp/act_*.png
void main() {
  test('live actions', () async {
    final key = Platform.environment['GK'];
    if (key == null) return;
    for (final name in (Platform.environment['ACTS'] ?? 'waves').split(',')) {
      try {
        final g = Platform.environment['FROM_FILE'] == '1'
            ? GestureDef.fromJson(jsonDecode(File('/tmp/act_${name.replaceAll(' ', '_')}.json').readAsStringSync()))
            : await gestureWithGemini(name, client: http.Client(), key: key);
        File('/tmp/act_${name.replaceAll(' ', '_')}.json').writeAsStringSync(jsonEncode(g.toJson()));
        final rec = ui.PictureRecorder();
        final cv = ui.Canvas(rec);
        cv.drawRect(const ui.Rect.fromLTWH(0, 0, 1000, 300), ui.Paint()..color = const ui.Color(0xFFF3E9D6));
        for (var i = 0; i < 5; i++) {
          paintGesture(Cx(cv), CharLook.malli, g, 100 + i * 200.0, 285, 190, g.length * i / 4);
        }
        final img = await rec.endRecording().toImage(1000, 300);
        File('/tmp/act_${name.replaceAll(' ', '_')}.png')
            .writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        print('OK $name ${g.keys.length} keys ${g.length}s loop=${g.loop}');
      } catch (e) {
        print('FAIL $name $e');
      }
    }
  }, timeout: const Timeout(Duration(minutes: 10)));
}
