// Stage 4 of removing Termux: voice synthesis via Android's own built-in
// text-to-speech system, instead of Microsoft Edge TTS. No server, no
// network, no Termux at all -- and it works with WHICHEVER TTS engine the
// user has installed and picked on their phone (Google's, or a dedicated
// one like Hear2Read for Tamil), not just one fixed choice.
//
// Edge TTS is NOT being reimplemented: it requires replicating Microsoft's
// anti-abuse token scheme, which is out of scope for this app to attempt
// (see the conversation this was decided in). This is the real, legitimate
// alternative: every Android phone already has a TTS system other apps use
// the same way (TalkBack, Google Translate, accessibility readers, etc).

import 'package:flutter_tts/flutter_tts.dart';

class TtsEngineInfo {
  final String name; // Android package name, e.g. com.google.android.tts
  TtsEngineInfo(this.name);
}

class TtsVoiceInfo {
  final String name;
  final String locale; // e.g. ta-IN, hi-IN, en-US
  TtsVoiceInfo(this.name, this.locale);
}

class LocalTts {
  final FlutterTts _tts = FlutterTts();

  /// Installed TTS engines (Android only -- e.g. Google's, Hear2Read, a
  /// device maker's own). Empty/unsupported on other platforms.
  Future<List<TtsEngineInfo>> listEngines() async {
    try {
      final raw = await _tts.getEngines;
      return (raw as List)
          .map((e) => TtsEngineInfo(e.toString()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> useEngine(String engineName) async {
    await _tts.setEngine(engineName);
  }

  /// All voices the CURRENTLY selected engine offers, optionally filtered to
  /// a language prefix like "ta" (matches "ta-IN", "ta_IN", etc.).
  Future<List<TtsVoiceInfo>> listVoices({String? languagePrefix}) async {
    try {
      final raw = await _tts.getVoices;
      final out = <TtsVoiceInfo>[];
      for (final v in (raw as List)) {
        final map = Map<dynamic, dynamic>.from(v as Map);
        final name = (map['name'] ?? '').toString();
        final locale = (map['locale'] ?? '').toString();
        if (name.isEmpty || locale.isEmpty) continue;
        if (languagePrefix == null ||
            locale.toLowerCase().startsWith(languagePrefix.toLowerCase())) {
          out.add(TtsVoiceInfo(name, locale));
        }
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  Future<void> useVoice(TtsVoiceInfo voice) async {
    await _tts.setVoice({'name': voice.name, 'locale': voice.locale});
  }

  /// Speaks [text] with the currently selected engine/voice. [rate] is
  /// 0.0-1.0 (flutter_tts convention, not words-per-minute); [pitch] is
  /// 0.5-2.0, 1.0 = normal.
  Future<void> speak(String text, {double rate = 0.5, double pitch = 1.0}) async {
    await _tts.setSpeechRate(rate);
    await _tts.setPitch(pitch);
    await _tts.speak(text);
  }

  Future<void> stop() => _tts.stop();
}

/// One short sample per language the project already supports (see
/// backend/app/models.py VOICE_MAP), so the user can hear each voice say
/// something real before picking it.
const Map<String, String> sampleTextByLanguage = {
  'ta': 'வணக்கம், இது ஒரு சோதனை குரல்.',
  'en': 'Hello, this is a test voice.',
  'hi': 'नमस्ते, यह एक परीक्षण आवाज़ है।',
  'ml': 'നമസ്കാരം, ഇതൊരു പരീക്ഷണ ശബ്ദമാണ്.',
  'te': 'నమస్కారం, ఇది ఒక పరీక్ష స్వరం.',
  'kn': 'ನಮಸ್ಕಾರ, ಇದು ಪರೀಕ್ಷಾ ಧ್ವನಿ.',
};
