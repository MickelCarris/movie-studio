// The AI script writer: turns the story into a screenplay (screenplay.dart).
// Three writers, chosen in Settings:
//   kaggle -- an open model (Qwen3) on Kaggle's free GPU, same account as
//             the video render; takes a few minutes (default);
//   gemini -- Google's Gemini free tier with the user's own free key; fast;
//   quick  -- no AI: dialogue lines and sentences as written, instant.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'app_settings.dart';
import 'kaggle.dart';
import 'project_store.dart';
import 'screenplay.dart';

class ScriptError implements Exception {
  final String message;
  ScriptError(this.message);
  @override
  String toString() => message;
}

class ScriptWriter {
  static Future<Map<String, dynamic>> withGemini(String story, String language,
      {bool faithful = false}) async {
    final s = await AppSettings.load();
    final key = (s.geminiKey ?? '').trim();
    if (key.isEmpty) {
      throw ScriptError('Add your free Gemini API key first: gear icon → Script writer.');
    }
    final model = s.geminiModel.trim().isEmpty ? 'gemini-flash-latest' : s.geminiModel.trim();
    final body = {
      'systemInstruction': {
        'parts': [
          {'text': writerSystemPrompt()}
        ]
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': writerUserPrompt(story, language, faithful: faithful)}
          ]
        }
      ],
      'generationConfig': {
        'responseMimeType': 'application/json',
        'temperature': faithful ? 0.3 : 0.7,
        'maxOutputTokens': 32768,
      },
    };
    // Streamed answer: the text arrives piece by piece, so the connection is
    // never idle for minutes (phone networks were cutting long silent
    // requests: "Software caused connection abort"). Cut connections are
    // retried; nothing is lost but the wait.
    String? lastWhy;
    for (var attempt = 1; attempt <= 3; attempt++) {
      if (attempt > 1) await Future.delayed(Duration(seconds: 5 * attempt));
      final client = http.Client();
      try {
        final req = http.Request('POST', Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/$model:streamGenerateContent?alt=sse'))
          ..headers.addAll({'Content-Type': 'application/json', 'x-goog-api-key': key})
          ..body = jsonEncode(body);
        final resp = await client.send(req).timeout(const Duration(minutes: 5));
        if (resp.statusCode != 200) {
          final raw = await resp.stream.bytesToString();
          var msg = raw;
          try {
            final e = jsonDecode(raw);
            msg = (((e is List ? e.first : e) as Map)['error'] as Map)['message'].toString();
          } catch (_) {}
          throw ScriptError('Gemini error ${resp.statusCode}: ${msg.length > 300 ? msg.substring(0, 300) : msg}');
        }
        final out = StringBuffer();
        await for (final line in resp.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .timeout(const Duration(minutes: 6))) {
          if (!line.startsWith('data:')) continue;
          try {
            final d = jsonDecode(line.substring(5).trim()) as Map;
            final parts = (((d['candidates'] as List?)?.first as Map?)?['content'] as Map?)?['parts'] as List?;
            for (final p in parts ?? const []) {
              if ((p as Map)['thought'] == true) continue;
              out.write(p['text'] ?? '');
            }
          } catch (_) {}
        }
        final sp = parseScreenplayJson(out.toString());
        if (sp != null) return sp;
        lastWhy = 'Gemini did not return a usable screenplay';
      } on ScriptError {
        rethrow;
      } on TimeoutException {
        lastWhy = 'Gemini stopped answering for several minutes';
      } catch (e) {
        lastWhy = e.toString();
      } finally {
        client.close();
      }
    }
    throw ScriptError('Could not get the script from Gemini after 3 tries ($lastWhy). '
        'Keep the app open while it writes and try again.');
  }

  /// Starts the Kaggle writer; returns the notebook ref to poll.
  static Future<String> startOnKaggle(String pid, String story, String language,
      {bool faithful = false}) async {
    final k = await Kaggle.fromSettings();
    return k.startScriptWriter(pid,
        system: writerSystemPrompt(),
        user: writerUserPrompt(story, language, faithful: faithful),
        language: language);
  }

  /// null while still writing; the screenplay when done; throws on failure.
  static Future<Map<String, dynamic>?> checkKaggle(String ref) async {
    final k = await Kaggle.fromSettings();
    final st = await k.status(ref);
    if (st.state == 'error' || st.state == 'cancelled') {
      throw ScriptError('The script writer on Kaggle '
          '${st.state == 'error' ? 'failed' : 'was cancelled'}'
          '${st.failureMessage != null ? ': ${st.failureMessage}' : ''}.');
    }
    if (st.state != 'complete') return null;
    final text = await k.fetchText(ref, 'script.json');
    if (text == null) throw ScriptError('Kaggle finished but wrote no script.');
    final d = jsonDecode(text) as Map;
    if (d['ok'] != true) {
      throw ScriptError((d['error'] ?? 'The script writer failed.').toString());
    }
    final sp = d['screenplay'];
    if (sp is! Map) throw ScriptError('Kaggle returned an empty script.');
    return Map<String, dynamic>.from(sp);
  }
}

/// Puts a screenplay into the project: characters, scenes, video prompts.
Future<void> applyScreenplay(String pid, Map<String, dynamic> sp, String engine) async {
  final d = await ProjectStore.load(pid);
  final conv = screenplayToProject(sp, (d['language'] ?? 'en').toString());
  if (conv.scenes.isEmpty) throw ScriptError('The script has no scenes.');
  d['screenplay'] = sp;
  d['scenes'] = conv.scenes;
  d['characters'] = conv.characters;
  d['scene_engine'] = engine;
  d['script_state'] = 'done';
  d.remove('script_error');
  await ProjectStore.save(pid, d);
}

/// Starts the chosen AI writer (or the quick one). Returns a status line.
Future<String> startScriptWriting(String pid) async {
  final s = await AppSettings.load();
  final d = await ProjectStore.load(pid);
  final story = (d['story'] ?? '').toString();
  // A pasted finished script keeps its own dialogue (set on the New Film page).
  final faithful = d['script_mode'] == 'faithful';
  final lang = (d['language'] ?? 'en').toString();
  final engine = s.scriptEngine;
  if (engine == 'gemini') {
    final sp = await ScriptWriter.withGemini(story, lang, faithful: faithful);
    await applyScreenplay(pid, sp, 'gemini');
    return '✅ Gemini wrote the script. Check it with "View / edit script".';
  }
  if (engine == 'kaggle') {
    final ref = await ScriptWriter.startOnKaggle(pid, story, lang, faithful: faithful);
    final fresh = await ProjectStore.load(pid);
    fresh['script_kernel_ref'] = ref;
    fresh['script_state'] = 'writing';
    fresh['script_started_at'] = DateTime.now().millisecondsSinceEpoch;
    fresh.remove('script_error');
    await ProjectStore.save(pid, fresh);
    return '✍️ The AI script writer started on Kaggle. It usually takes 5–15 minutes '
        '(waiting for a free GPU + writing). You can close the app.';
  }
  await applyScreenplay(pid, quickScreenplay(story, lang), 'quick');
  return '✅ Quick script made (no AI).';
}

