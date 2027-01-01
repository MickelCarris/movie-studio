// The drawing library on the phone: Gemini writes a new drawing, Karthik
// approves it, it is kept for good and every script can use it by name.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../core/app_settings.dart';
import '../golden/stage.dart';
import '../golden/stage_acts.dart';
import '../golden/gestures.dart';
import '../golden/props.dart';

class PropLibrary {
  static Directory? testDir; // tests

  static Future<Directory> dir() async {
    final d = testDir ?? Directory('${(await getApplicationDocumentsDirectory()).path}/golden/drawings');
    await d.create(recursive: true);
    return d;
  }

  static String _file(String name) => '${name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}.json';

  static const starters = ['bicycle', 'bullock_cart', 'clay_water_pot'];
  // detailed ones, added later: copied in once as well
  static const starters2 = ['mango', 'banana_leaves', 'snake', 'fish', 'auto', 'light_post'];

  /// The starter drawings that come with the app, copied in once (a drawing
  /// Karthik deleted is not brought back).
  static Future<void> _seed(Directory d) async {
    if (testDir != null) return;
    await _copyIn(d, starters, '.seeded');
    await _copyIn(d, starters2, '.seeded2');
  }

  static Future<void> _copyIn(Directory d, List<String> names, String markName) async {
    final mark = File('${d.path}/$markName');
    if (await mark.exists()) return;
    for (final n in names) {
      try {
        final f = File('${d.path}/$n.json');
        if (!await f.exists()) await f.writeAsString(await rootBundle.loadString('assets/golden/drawings/$n.json'));
      } catch (_) {}
    }
    await mark.writeAsString('1');
  }

  /// Files the last [all] could not open: the page tells about them instead of
  /// losing them without a word.
  static List<String> unreadable = [];

  static Future<void> deleteFile(String path) async {
    final f = File(path);
    if (await f.exists()) await f.delete();
  }

  /// Every approved drawing.
  static Future<List<PropDef>> all() async {
    await _seed(await dir());
    final out = <PropDef>[], bad = <String>[];
    for (final f in (await dir()).listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
      try {
        out.add(PropDef.fromJson(jsonDecode(await f.readAsString())));
      } catch (_) {
        bad.add(f.path);
      }
    }
    unreadable = bad;
    out.sort((a, b) => a.name.compareTo(b.name));
    return out;
  }

  static Future<void> save(PropDef p) async {
    PropDef.fromJson(p.toJson()); // what can't be opened again is never called saved
    final f = File('${(await dir()).path}/${_file(p.name)}');
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(p.toJson()));
    await tmp.rename(f.path);
  }

  static Future<void> delete(String name) async {
    final f = File('${(await dir()).path}/${_file(name)}');
    if (await f.exists()) await f.delete();
  }

  /// Puts every approved drawing where the film maker can find it; returns their names.
  static Future<Set<String>> load() async {
    final l = await all();
    propBook
      ..clear()
      ..addEntries(l.map((p) => MapEntry(p.name, p)));
    return propBook.keys.toSet();
  }
}

/// Asks Gemini (the free key in Settings) to draw [thing]. If the drawing has a
/// mistake, Gemini is told what is wrong and asked once more.
Future<PropDef> drawWithGemini(String thing,
    {bool place = false,
    String detail = '', // what should be different, or more about it
    http.Client? client, String? key, String? model, Future<void> Function(Duration) wait = Future.delayed}) async {
  final s = key == null ? await AppSettings.load() : null;
  final k = key ?? s!.firstGeminiKey;
  if (k.isEmpty) throw PropError('Add your Gemini key in Settings first (it is free).');
  final m = model ?? ((s?.geminiModel.trim().isEmpty ?? true) ? 'gemini-flash-latest' : s!.geminiModel.trim());
  final h = client ?? http.Client();
  String ask(String t) =>
      '${place ? placePrompt(t) : propPrompt(t)}${detail.isEmpty ? '' : '\nImportant, it must be like this: $detail'}';
  var prompt = ask(thing);
  var why = '';
  for (var attempt = 0; attempt < 2; attempt++) {
    http.Response? r;
    final models = [m, if (m != 'gemini-flash-lite-latest') 'gemini-flash-lite-latest'];
    var msg = '';
    var slow = false;
    // busy (503) or slow: wait and try again, then the lighter model
    for (var busy = 0; busy < 4 && r == null; busy++) {
      final mm = busy < 3 && !slow ? models.first : models.last;
      try {
        final x = await h
            .post(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$mm:generateContent'),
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
                  'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0.4},
                }))
            .timeout(const Duration(minutes: 3));
        if (x.statusCode == 503 || x.statusCode == 500) {
          msg = 'HTTP ${x.statusCode} (Gemini is busy)';
          await wait(Duration(seconds: 15 * (busy + 1)));
          continue;
        }
        r = x;
      } on TimeoutException {
        msg = 'Gemini took too long';
        slow = true; // the next try uses the quick light model
      }
    }
    if (r == null) throw PropError('Gemini could not draw it right now ($msg). Try again in a few minutes.');
    final body = utf8.decode(r.bodyBytes);
    if (r.statusCode != 200) {
      var msg = 'HTTP ${r.statusCode}';
      try {
        msg = '$msg: ${((jsonDecode(body) as Map)['error'] as Map)['message']}';
      } catch (_) {}
      if (r.statusCode == 429) throw PropError("Gemini's free limit is used up for now ($msg). Try again later.");
      throw PropError('Gemini could not draw it ($msg).');
    }
    final d = jsonDecode(body) as Map;
    final parts = (((d['candidates'] as List?)?.firstOrNull as Map?)?['content'] as Map?)?['parts'] as List?;
    var text = (parts ?? const []).map((p) => (p as Map)['text'] ?? '').join();
    final i = text.indexOf('{'), j = text.lastIndexOf('}');
    if (i < 0 || j <= i) {
      why = 'no JSON in the answer';
    } else {
      text = text.substring(i, j + 1);
      try {
        final p = PropDef.fromJson(jsonDecode(text));
        // keep the name Karthik typed, so scripts find it
        return PropDef(thing.trim().toLowerCase(), place ? 16 / 9 : p.aspect, p.parts, kind: place ? 'place' : 'thing');
      } on PropError catch (e) {
        why = e.message;
      } on FormatException catch (e) {
        why = 'the JSON is broken (${e.message})';
      }
    }
    prompt = '${ask(thing)}\n\nYour last answer had a mistake: $why. Answer again with correct JSON only.';
  }
  throw PropError('Gemini\'s drawing had a mistake twice ($why). Try again or describe it differently.');
}


/// Actions the app has learned (waves, claps, shrugs...), kept for good.
class GestureLibrary {
  static Directory? testDir; // tests

  static Future<Directory> dir() async {
    final d = testDir ?? Directory('${(await getApplicationDocumentsDirectory()).path}/golden/actions');
    await d.create(recursive: true);
    return d;
  }

  static String _file(String name) => '${name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}.json';

  static const starters = ['waves', 'claps', 'shrugs', 'points up'];

  static Future<void> _seed(Directory d) async {
    final mark = File('${d.path}/.seeded');
    if (testDir != null || await mark.exists()) return;
    for (final n in starters) {
      try {
        final f = File('${d.path}/${_file(n)}');
        if (!await f.exists()) await f.writeAsString(await rootBundle.loadString('assets/golden/actions/${_file(n)}'));
      } catch (_) {}
    }
    await mark.writeAsString('1');
  }

  static Future<List<GestureDef>> all() async {
    final d = await dir();
    await _seed(d);
    final out = <GestureDef>[];
    for (final f in d.listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
      try {
        out.add(GestureDef.fromJson(jsonDecode(await f.readAsString())));
      } catch (_) {}
    }
    out.sort((a, b) => a.name.compareTo(b.name));
    return out;
  }

  static Future<void> save(GestureDef g) async {
    GestureDef.fromJson(g.toJson());
    final f = File('${(await dir()).path}/${_file(g.name)}');
    await File('${f.path}.tmp').writeAsString(jsonEncode(g.toJson()));
    await File('${f.path}.tmp').rename(f.path);
  }

  static Future<void> delete(String name) async {
    final f = File('${(await dir()).path}/${_file(name)}');
    if (await f.exists()) await f.delete();
  }

  /// Puts every approved action where the film maker can find it.
  static Future<Set<String>> load() async {
    final l = await all();
    gestureBook
      ..clear()
      ..addEntries(l.map((g) => MapEntry(g.name, g)));
    await StageLibrary.load();
    return gestureBook.keys.toSet();
  }
}

/// Stage actions with several people and things, made for the user's scripts.
class StageLibrary {
  static Directory? testDir;
  static Future<Directory> dir() async {
    final d = testDir ??
        Directory(GestureLibrary.testDir != null ? '${GestureLibrary.testDir!.path}/stage' : '${(await getApplicationDocumentsDirectory()).path}/golden_stage');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static String _file(String verb) {
    // a whole line can be the name: keep file names short, and still different
    final v = verb.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return v.length <= 60 ? '$v.json' : '${v.substring(0, 60)}_${v.codeUnits.fold(7, (int a, c) => (a * 31 + c) & 0x3fffffff)}.json';
  }

  static Future<void> save(String verb, Map<String, Object?> spec) async {
    final f = File('${(await dir()).path}/${_file(verb)}');
    await File('${f.path}.tmp').writeAsString(jsonEncode({'verb': verb.toLowerCase(), 'stage': spec}));
    await File('${f.path}.tmp').rename(f.path);
  }

  static Future<void> delete(String verb) async {
    final f = File('${(await dir()).path}/${_file(verb)}');
    if (await f.exists()) await f.delete();
    stageBook.remove(verb.toLowerCase());
  }

  static Future<void> load() async {
    stageBook.clear();
    for (final f in (await dir()).listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
      try {
        final j = jsonDecode(await f.readAsString()) as Map;
        stageBook['${j['verb']}'] = checkStage(j['stage']);
      } catch (_) {}
    }
  }
}

/// Asks Gemini to stage the script line [line] with [who] (A, B, C...).
Future<Map<String, Object?>> stageWithGemini(String line, List<String> who,
    {String detail = '', http.Client? client, String? key, String? model, Future<void> Function(Duration) wait = Future.delayed}) async {
  final s = key == null ? await AppSettings.load() : null;
  final k = key ?? s!.firstGeminiKey;
  if (k.isEmpty) throw StageError('Add your Gemini key in Settings first (it is free).');
  final first = model ?? ((s?.geminiModel.trim().isEmpty ?? true) ? 'gemini-flash-latest' : s!.geminiModel.trim());
  final h = client ?? http.Client();
  final ask = stagePrompt(line, who, detail: detail);
  var prompt = ask, why = '';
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
                      {'text': prompt}
                    ]
                  }
                ],
                'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0.4},
              }))
          .timeout(const Duration(minutes: 2));
    } on TimeoutException {
      why = 'Gemini took too long';
      continue;
    }
    if (r.statusCode == 503 || r.statusCode == 500) {
      why = 'Gemini is busy';
      await wait(Duration(seconds: 12 * (attempt + 1)));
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
      return checkStage(jsonDecode(text.substring(text.indexOf('{'), text.lastIndexOf('}') + 1)));
    } on StageError catch (e) {
      why = e.message;
    } catch (_) {
      why = "Gemini's answer could not be read";
    }
    prompt = '$ask\n\nYour last answer had a mistake: $why Answer again with correct JSON only.';
  }
  throw StageError('$why. Try again, or tap Skip and reword the line.');
}

/// Asks Gemini to animate the action [name] (one more try if the answer has a mistake).
Future<GestureDef> gestureWithGemini(String name,
    {String detail = '', http.Client? client, String? key, String? model, Future<void> Function(Duration) wait = Future.delayed}) async {
  final s = key == null ? await AppSettings.load() : null;
  final k = key ?? s!.firstGeminiKey;
  if (k.isEmpty) throw GestureError('Add your Gemini key in Settings first (it is free).');
  final m = model ?? 'gemini-flash-lite-latest';
  final h = client ?? http.Client();
  final ask = '${gesturePrompt(name)}${detail.isEmpty ? '' : '\nImportant, it must be like this: $detail'}';
  var prompt = ask;
  var why = '';
  for (var attempt = 0; attempt < 3; attempt++) {
    http.Response r;
    try {
      r = await h
          .post(Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$m:generateContent'),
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
                'generationConfig': {'responseMimeType': 'application/json', 'temperature': 0.4},
              }))
          .timeout(const Duration(minutes: 3));
    } on TimeoutException {
      why = 'Gemini took too long';
      continue;
    }
    if (r.statusCode == 503 || r.statusCode == 500) {
      why = 'Gemini is busy';
      await wait(Duration(seconds: 15 * (attempt + 1)));
      continue;
    }
    final body = utf8.decode(r.bodyBytes);
    if (r.statusCode != 200) {
      var msg = 'HTTP ${r.statusCode}';
      try {
        msg = '$msg: ${((jsonDecode(body) as Map)['error'] as Map)['message']}';
      } catch (_) {}
      throw GestureError('Gemini could not make the action ($msg).');
    }
    final parts = ((((jsonDecode(body) as Map)['candidates'] as List?)?.firstOrNull as Map?)?['content'] as Map?)?['parts'] as List?;
    var text = (parts ?? const []).map((p) => (p as Map)['text'] ?? '').join();
    final i = text.indexOf('{'), j = text.lastIndexOf('}');
    if (i < 0 || j <= i) {
      why = 'no JSON in the answer';
    } else {
      text = text.substring(i, j + 1);
      try {
        final g = GestureDef.fromJson(jsonDecode(text));
        return GestureDef(name.trim().toLowerCase(), g.length, g.loop, g.keys);
      } on GestureError catch (e) {
        why = e.message;
      } on FormatException catch (e) {
        why = 'the JSON is broken (${e.message})';
      }
    }
    prompt = '$ask\n\nYour last answer had a mistake: $why. Answer again with correct JSON only.';
  }
  throw GestureError('Gemini could not make the action ($why). Try again or describe it differently.');
}
