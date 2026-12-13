// App-wide settings, kept in the app's private storage: the Kaggle account
// (username + API key, the same two values as kaggle.json) and the voice
// choices (which TTS engine, and which voice per language).
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class AppSettings {
  String? kaggleUsername;
  String? kaggleKey;
  String? ttsEngine; // Android package, e.g. com.google.android.tts
  Map<String, String> voiceByLanguage = {}; // 'ta' -> voice name
  Map<String, String> localeByLanguage = {}; // 'ta' -> 'ta-IN' (voice's locale)

  bool get hasKaggle =>
      (kaggleUsername ?? '').isNotEmpty && (kaggleKey ?? '').isNotEmpty;

  static AppSettings? _cached;

  static Future<File> _file() async {
    final docs = await getApplicationDocumentsDirectory();
    final d = Directory('${docs.path}/storyforge');
    await d.create(recursive: true);
    return File('${d.path}/settings.json');
  }

  static Future<AppSettings> load() async {
    if (_cached != null) return _cached!;
    final s = AppSettings();
    try {
      final f = await _file();
      if (await f.exists()) {
        final d = jsonDecode(await f.readAsString()) as Map;
        s.kaggleUsername = d['kaggle_username'] as String?;
        s.kaggleKey = d['kaggle_key'] as String?;
        s.ttsEngine = d['tts_engine'] as String?;
        s.voiceByLanguage = Map<String, String>.from((d['voice_by_language'] as Map?) ?? {});
        s.localeByLanguage = Map<String, String>.from((d['locale_by_language'] as Map?) ?? {});
      }
    } catch (_) {}
    _cached = s;
    return s;
  }

  Future<void> save() async {
    final f = await _file();
    await f.writeAsString(jsonEncode({
      'kaggle_username': kaggleUsername,
      'kaggle_key': kaggleKey,
      'tts_engine': ttsEngine,
      'voice_by_language': voiceByLanguage,
      'locale_by_language': localeByLanguage,
    }));
    _cached = this;
  }
}
