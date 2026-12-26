import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:gtest/golden_ui/upload_text.dart';

void main() {
  test('upload text: busy waits, broken JSON retried, all pieces read', () async {
    var n = 0;
    final good = jsonEncode({
      'titles': ['A', 'B', 'C'], 'description': 'D', 'tags': ['x', 'y'],
      'titles_ta': ['அ'], 'description_ta': 'வி', 'short_title': 'Who?'
    });
    final client = MockClient((r) async {
      n++;
      final prompt = ((jsonDecode(r.body) as Map)['contents'] as List).first['parts'].first['text'] as String;
      expect(prompt, contains('The Tree World'));
      if (n == 1) return http.Response('{}', 503);
      final text = n == 2 ? 'sorry, no json' : good;
      return http.Response.bytes(utf8.encode(jsonEncode({'candidates': [{'content': {'parts': [{'text': text}]}}]})), 200);
    });
    final t = await writeUploadText('The Tree World', 'Malli: Hello', client: client, key: 'k', model: 'm', wait: (_) async {});
    expect(n, 3);
    expect(t.titles, ['A', 'B', 'C']);
    expect(t.tags, ['x', 'y']);
    expect(t.titlesTa, ['அ']);
    expect(t.shortTitle, 'Who?');
  });
}
