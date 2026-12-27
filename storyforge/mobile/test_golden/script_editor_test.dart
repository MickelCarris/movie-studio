import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:gtest/golden_ui/script_editor.dart';

void main() {
  const old = 'TITLE: T\nSCENE 1 - Day. The square.\nBala: Hello.\nMalli: Hi.';
  test('change with words: busy waits, markdown fences removed, only real scripts accepted', () async {
    var n = 0;
    final client = MockClient((r) async {
      n++;
      final prompt = ((jsonDecode(r.body) as Map)['contents'] as List).first['parts'].first['text'] as String;
      expect(prompt, contains('make Bala funnier'));
      expect(prompt, contains('RULES-HERE'));
      if (n == 1) return http.Response('{}', 503);
      final text = n == 2 ? 'Sure! I changed it.' : '```\nTITLE: T\nSCENE 1 - Day. The square.\nBala: Hello. Got snacks?\nMalli: Hi.\n```';
      return http.Response.bytes(utf8.encode(jsonEncode({'candidates': [{'content': {'parts': [{'text': text}]}}]})), 200);
    });
    final t = await editWithGemini(old, 'make Bala funnier', 'RULES-HERE', client: client, key: 'k', model: 'm', wait: (_) async {});
    expect(n, 3);
    expect(t, startsWith('TITLE: T'));
    expect(t, contains('Got snacks?'));
    final d = lineDiff(old, t);
    expect(d.where((x) => x.$1 == null || x.$2 == null).length, 2); // one line out, one line in
    expect(d.firstWhere((x) => x.$1 == null).$2, 'Bala: Hello. Got snacks?');
  });
}
