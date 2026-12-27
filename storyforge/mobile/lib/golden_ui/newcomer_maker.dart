// Designs a new character: Gemini reads the description and makes the choices
// (free key in Settings). With no key, no internet or no free limit left, the
// app makes the character by its own rules, so a script never gets stuck.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/app_settings.dart';
import '../golden/cast.dart';
import '../golden/newcomers.dart';
import 'life_artist.dart';

/// The character, and a note when Gemini could not help (null when it did).
Future<(GoldenCharacter, String?)> designCharacter(String name, String about, CastBook cast,
    {GoldenCharacter? now,
    String change = '',
    RefPhoto? photo, // the user's own picture of the animal
    void Function(String)? onStep,
    http.Client? client,
    String? key,
    String? model,
    Future<void> Function(Duration) wait = Future.delayed}) async {
  // by the app's own rules: what was asked for last comes first
  GoldenCharacter byRules() {
    var a = about;
    if (change.toLowerCase().contains('eye')) {
      a = a.split(RegExp(r'[,.;]')).where((p) => !p.toLowerCase().contains('eye')).join(',');
    }
    final c = characterFromWords(name, change.isEmpty ? about : '$change, $a', cast);
    if (now != null) {
      // a changed look keeps the voice it already had
      c
        ..enVoice = now.enVoice
        ..enSpeed = now.enSpeed
        ..taVoice = now.taVoice
        ..taStyle = now.taStyle;
    }
    return c;
  }

  final s = key == null ? await AppSettings.load() : null;
  final k = key ?? s!.firstGeminiKey;
  if (k.isEmpty) return (byRules(), 'Made by the app itself. A free Gemini key in Settings follows descriptions better.');
  final first = model ?? ((s?.geminiModel.trim().isEmpty ?? true) ? 'gemini-flash-latest' : s!.geminiModel.trim());
  final h = client ?? http.Client();
  var why = '';
  // a real animal is designed from a photo of one
  var look = photo;
  final animal = animalWord(name, about);
  if (look == null && now == null && animal != null) {
    onStep?.call('Looking for a photo of a real $animal');
    look = (await findPhotos(animal, max: 1, client: client)).firstOrNull;
  }
  onStep?.call('Designing $name');
  try {
    for (var attempt = 0; attempt < 3; attempt++) {
      http.Response r;
      try {
        r = await h
            .post(
                Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/'
                    '${attempt == 0 ? first : 'gemini-flash-lite-latest'}:generateContent'),
                headers: {'Content-Type': 'application/json', 'x-goog-api-key': k},
                body: jsonEncode({
                  'contents': [
                    {
                      'role': 'user',
                      'parts': [
                        if (look != null) {'inlineData': {'mimeType': look.mime, 'data': base64Encode(look.bytes)}},
                        {'text': characterPrompt(name, about, now: now, change: change, photo: look != null)}
                      ]
                    }
                  ],
                  'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0.5},
                }))
            .timeout(const Duration(seconds: 90));
      } on TimeoutException {
        why = 'Gemini took too long';
        continue;
      }
      if (r.statusCode == 500 || r.statusCode == 503) {
        why = 'Gemini is busy';
        await wait(Duration(seconds: 8 * (attempt + 1)));
        continue;
      }
      if (r.statusCode != 200) {
        why = r.statusCode == 429 ? "Gemini's free limit is used up for now" : 'Gemini answered with an error (${r.statusCode})';
        if (r.statusCode == 429 && attempt == 0) continue; // the light model has its own limit
        break;
      }
      try {
        final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
        final parts = (((d['candidates'] as List).first as Map)['content'] as Map)['parts'] as List;
        final text = parts.map((p) => (p as Map)['text'] ?? '').join();
        final j = jsonDecode(text.substring(text.indexOf('{'), text.lastIndexOf('}') + 1)) as Map;
        final c = characterFromAnswer(name, about, j, cast);
        if (now != null) {
          c
            ..enVoice = now.enVoice
            ..enSpeed = now.enSpeed
            ..taVoice = now.taVoice;
        }
        return (c, null);
      } catch (_) {
        why = "Gemini's answer could not be read";
      }
    }
  } catch (_) {
    why = 'No internet';
  }
  return (byRules(), '$why, so the app made this one itself. Tap Change to try again.');
}
