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
  /// Who writes the screenplay: 'gemini' (Google's free tier, the default),
  /// 'kaggle' (open AI model on Kaggle's free GPU) or 'quick' (no AI).
  String scriptEngine = 'gemini';
  bool scriptEngineChosen = false; // the user picked one themselves
  String? geminiKey; // one key, or several separated by commas

  /// Every Gemini key given (the Tamil voices move to the next one when a key's
  /// daily limit is used up).
  List<String> get geminiKeys =>
      (geminiKey ?? '').split(RegExp(r'[\s,;]+')).map((k) => k.trim()).where((k) => k.isNotEmpty).toList();

  /// The key for scripts and translation (the first one).
  String get firstGeminiKey => geminiKeys.isEmpty ? '' : geminiKeys.first;
  String geminiModel = 'gemini-flash-latest';
  /// Kaggle video model: 'fast' (LTX-Video 2B distilled) or 'quality'
  /// (CogVideoX-5B, about 10 min per scene).
  String videoModel = 'fast';
  /// Which phone voices are male / female (Android doesn't say; the user
  /// marks them in Settings after listening). voice name -> 'male'|'female'.
  Map<String, String> voiceGender = {};
  /// Who speaks the lines: 'phone' (Android voices, instant) or 'kaggle'
  /// (Indic Parler-TTS on Kaggle, a described voice per character, made in
  /// the film job; the phone voices stay as the backup).
  String voiceSource = 'kaggle';
  String? hfToken; // Hugging Face key: Indic Parler-TTS is a gated model
  String? sarvamKey; // Sarvam AI key: native Tamil / Indian-language voices
  /// AI voice chosen for a character, remembered for every episode (name in lower case -> voice).
  Map<String, String> characterVoices = {};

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
        // Until the user picks one, the default applies (it moved from
        // Kaggle to Gemini; an automatically saved 'kaggle' doesn't count).
        s.scriptEngineChosen = d['script_engine_chosen'] == true;
        s.scriptEngine = s.scriptEngineChosen ? ((d['script_engine'] as String?) ?? 'gemini') : 'gemini';
        s.geminiKey = d['gemini_key'] as String?;
        s.geminiModel = (d['gemini_model'] as String?) ?? 'gemini-flash-latest';
        s.videoModel = (d['video_model'] as String?) ?? 'fast';
        s.voiceGender = Map<String, String>.from((d['voice_gender'] as Map?) ?? {});
        s.voiceSource = (d['voice_source'] as String?) ?? 'kaggle';
        s.hfToken = d['hf_token'] as String?;
        s.sarvamKey = d['sarvam_key'] as String?;
        s.characterVoices = Map<String, String>.from((d['character_voices'] as Map?) ?? {});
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
      'script_engine': scriptEngine,
      'script_engine_chosen': scriptEngineChosen,
      'gemini_key': geminiKey,
      'gemini_model': geminiModel,
      'video_model': videoModel,
      'voice_gender': voiceGender,
      'voice_source': voiceSource,
      'hf_token': hfToken,
      'sarvam_key': sarvamKey,
      'character_voices': characterVoices,
    }));
    _cached = this;
  }
}
