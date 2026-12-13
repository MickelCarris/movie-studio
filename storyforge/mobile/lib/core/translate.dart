// Free translation for the voice track (MyMemory, no key needed) -- the
// same service and the same checks backend/app/translate.py used. Only the
// words the voice speaks are translated; the narration text and subtitles
// stay as written. Needs internet; everything else in voice works offline.
import 'dart:convert';

import 'package:http/http.dart' as http;

const languageNames = {
  'en': 'English', 'ta': 'Tamil', 'hi': 'Hindi',
  'ml': 'Malayalam', 'te': 'Telugu', 'kn': 'Kannada',
};

const _scripts = {
  'hi': (0x0900, 0x097F),
  'ta': (0x0B80, 0x0BFF),
  'te': (0x0C00, 0x0C7F),
  'kn': (0x0C80, 0x0CFF),
  'ml': (0x0D00, 0x0D7F),
};

class TranslationError implements Exception {
  final String message;
  TranslationError(this.message);
  @override
  String toString() => message;
}

/// Language of the text from its script (Indian scripts), else English.
String detectLang(String text) {
  var best = 'en';
  var bestCount = 0;
  _scripts.forEach((code, range) {
    final count = text.runes.where((r) => r >= range.$1 && r <= range.$2).length;
    if (count > bestCount) {
      best = code;
      bestCount = count;
    }
  });
  return best;
}

List<String> _chunks(String text, {int limit = 450}) {
  if (text.length <= limit) return [text];
  final parts = <String>[];
  var cur = '';
  for (final sentence in text.split(RegExp(r'(?<=[.!?।])\s+'))) {
    if (cur.isNotEmpty && cur.length + 1 + sentence.length > limit) {
      parts.add(cur);
      cur = sentence;
    } else {
      cur = '$cur $sentence'.trim();
    }
  }
  if (cur.isNotEmpty) parts.add(cur);
  return parts;
}

String _unescapeHtml(String s) => s
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&apos;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&amp;', '&');

Future<String> translateText(String text, String src, String dst) async {
  if (src == dst || text.trim().isEmpty) return text;
  final out = <String>[];
  for (final part in _chunks(text)) {
    Map<String, dynamic> d;
    int code;
    try {
      final uri = Uri.https('api.mymemory.translated.net', '/get',
          {'q': part, 'langpair': '$src|$dst'});
      final r = await http.get(uri).timeout(const Duration(seconds: 30));
      code = r.statusCode;
      d = Map<String, dynamic>.from(jsonDecode(utf8.decode(r.bodyBytes)) as Map);
    } catch (e) {
      throw TranslationError('translation service not reachable (no internet?)');
    }
    final status = (d['responseStatus'] ?? code).toString();
    final result = _unescapeHtml(
        (((d['responseData'] as Map?) ?? const {})['translatedText'] ?? '').toString().trim());
    if (status != '200' ||
        d['quotaFinished'] == true ||
        result.toUpperCase().contains('MYMEMORY WARNING') ||
        result.isEmpty) {
      final detail = (d['responseDetails'] ?? (result.isEmpty ? 'status $status' : result)).toString();
      throw TranslationError(detail.length > 200 ? detail.substring(0, 200) : detail);
    }
    // A non-English target must come back in that script (MyMemory sometimes
    // echoes the source when it has no match).
    if (dst != 'en' && detectLang(result) != dst) {
      throw TranslationError('no ${languageNames[dst] ?? dst} translation returned');
    }
    out.add(result);
  }
  return out.join(' ');
}
