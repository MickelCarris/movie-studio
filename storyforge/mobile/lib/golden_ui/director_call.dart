// Asks Gemini (the free key in Settings) to direct a script: one call for all of it.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/app_settings.dart';
import '../golden/director.dart';
import '../golden/planner.dart';
import '../golden/stage.dart' show StageError;

/// The corrected lines of [script], whose plan so far is [plan].
Future<Directions> directWithGemini(ParsedScript script, PlanResult plan,
    {http.Client? client, String? key, String? model, Future<void> Function(Duration) wait = Future.delayed}) async {
  final s = key == null ? await AppSettings.load() : null;
  final k = key ?? s!.firstGeminiKey;
  if (k.isEmpty) throw StageError('Add your Gemini key in Settings first (it is free).');
  final first = model ?? ((s?.geminiModel.trim().isEmpty ?? true) ? 'gemini-flash-latest' : s!.geminiModel.trim());
  final h = client ?? http.Client(), ask = directorPrompt(script, plan);
  var prompt = ask, why = '';
  for (var attempt = 0; attempt < 3; attempt++) {
    http.Response r;
    try {
      r = await h
          .post(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/${attempt == 0 ? first : 'gemini-flash-lite-latest'}:generateContent'),
              headers: {'Content-Type': 'application/json', 'x-goog-api-key': k},
              body: jsonEncode({
                'contents': [
                  {
                    'role': 'user',
                    'parts': [
                      {'text': prompt}
                    ]
                  }
                ],
                'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0.3},
              }))
          .timeout(const Duration(minutes: 3));
    } on TimeoutException {
      why = 'Gemini took too long.';
      continue;
    } on http.ClientException {
      throw StageError('There is no internet connection.');
    }
    if (r.statusCode == 503 || r.statusCode == 500) {
      why = 'Gemini is busy.';
      await wait(Duration(seconds: 12 * (attempt + 1)));
      continue;
    }
    if (r.statusCode != 200) {
      why = r.statusCode == 429 ? "Gemini's free limit is used up for now." : 'Gemini answered with an error (${r.statusCode}).';
      if (r.statusCode == 429 && attempt == 0) continue; // the light model has its own limit
      break;
    }
    try {
      final d = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      final parts = (((d['candidates'] as List).first as Map)['content'] as Map)['parts'] as List;
      final text = parts.map((p) => (p as Map)['text'] ?? '').join();
      return readDirector(jsonDecode(text.substring(text.indexOf('{'), text.lastIndexOf('}') + 1)), script, plan.episode.cast);
    } on StageError catch (e) {
      why = e.message;
    } catch (_) {
      why = "Gemini's answer could not be read.";
    }
    prompt = '$ask\n\nYour last answer had a mistake: $why Answer again with correct JSON only.';
  }
  throw StageError(why);
}
