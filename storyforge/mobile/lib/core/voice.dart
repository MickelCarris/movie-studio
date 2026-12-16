// Scene voices, made on the phone by Android's own text-to-speech (the
// engine and voice the user picked in Settings: Google, Hear2Read, ...).
// No server, no Termux. One WAV file per scene, like the old backend's one
// MP3 per scene, and the same rules:
//   - the narration is spoken in the chosen voice language, translated
//     first if it is written in another language (needs internet only then);
//   - in a dialogue script every character keeps one voice for the whole
//     film (a different installed voice when the phone has several for the
//     language, and a different pitch, lower for male roles);
//   - a file is only made again if its text or voice changed.
import 'dart:async';
import 'dart:io';

import 'package:flutter_tts/flutter_tts.dart';

import '../local_planner.dart' show guessGender;
import 'app_settings.dart';
import 'project_store.dart';
import 'translate.dart';

const defaultLocale = {
  'en': 'en-US', 'ta': 'ta-IN', 'hi': 'hi-IN',
  'ml': 'ml-IN', 'te': 'te-IN', 'kn': 'kn-IN',
};

class PhoneVoice {
  final String name, locale;
  final bool needsInternet;
  PhoneVoice(this.name, this.locale, this.needsInternet);
}

class VoiceError implements Exception {
  final String message;
  VoiceError(this.message);
  @override
  String toString() => message;
}

class SceneVoiceMaker {
  final FlutterTts _tts = FlutterTts();
  String? _engineInUse;

  Future<void> _useEngine(AppSettings s) async {
    final want = s.ttsEngine;
    if (want != null && want.isNotEmpty && want != _engineInUse) {
      await _tts.setEngine(want);
      _engineInUse = want;
    }
    await _tts.awaitSynthCompletion(true);
  }

  /// Voices the selected engine has for [language] ('ta', 'en', ...),
  /// offline ones first.
  Future<List<PhoneVoice>> voicesFor(String language) async {
    final s = await AppSettings.load();
    await _useEngine(s);
    final out = <PhoneVoice>[];
    try {
      final raw = await _tts.getVoices;
      for (final v in (raw as List? ?? const [])) {
        final m = Map<dynamic, dynamic>.from(v as Map);
        final name = (m['name'] ?? '').toString();
        final locale = (m['locale'] ?? '').toString();
        final features = (m['features'] ?? '').toString();
        if (name.isEmpty || !locale.toLowerCase().startsWith(language)) continue;
        if (features.contains('notInstalled')) continue;
        out.add(PhoneVoice(name, locale, m['network_required'] == '1'));
      }
    } catch (_) {}
    out.sort((a, b) {
      if (a.needsInternet != b.needsInternet) return a.needsInternet ? 1 : -1;
      return a.name.compareTo(b.name);
    });
    return out;
  }

  static double _rateFrom(String? pct) {
    final m = RegExp(r'([+-]?\d+)%').firstMatch(pct ?? '');
    final p = m == null ? 0 : int.parse(m.group(1)!);
    return (0.5 * (1 + p / 100)).clamp(0.25, 1.0).toDouble();
  }

  static double _pitchFrom(String? hz) {
    final m = RegExp(r'([+-]?\d+)Hz').firstMatch(hz ?? '');
    final h = m == null ? 0 : int.parse(m.group(1)!);
    return 1.0 + h / 200;
  }

  Future<void> _synth(String text, File out, PhoneVoice? voice, String locale,
      double rate, double pitch) async {
    if (voice != null) {
      await _tts.setVoice({'name': voice.name, 'locale': voice.locale});
    } else {
      final ok = await _tts.setLanguage(locale);
      if (ok != 1 && ok != true) {
        throw VoiceError('This phone has no voice for ${languageNames[locale.split('-').first] ?? locale}. '
            'Open Settings (gear icon) → Voice, pick an engine that has it '
            '(e.g. Google Speech Services or Hear2Read for Tamil) and download the voice.');
      }
    }
    await _tts.setSpeechRate(rate);
    await _tts.setPitch(pitch.clamp(0.5, 2.0).toDouble());
    if (await out.exists()) await out.delete();
    await _tts
        .synthesizeToFile(text, out.path, true)
        .timeout(const Duration(seconds: 90));
    // The engine reports "done" even for some failures: check the file.
    if (!await out.exists() || await out.length() < 1000) {
      throw VoiceError('The phone\'s voice engine did not produce audio '
          '(voice "${voice?.name ?? locale}"). Try another voice in Settings.');
    }
  }

  /// Makes every scene's voice file. Returns how many scenes have a voice.
  /// [onProgress] gets (done, total) after each scene.
  Future<int> voiceProject(
    String pid,
    Map<String, dynamic> data,
    String language, {
    void Function(int done, int total)? onProgress,
  }) async {
    final s = await AppSettings.load();
    await _useEngine(s);
    final scenes = (data['scenes'] as List).cast<Map>();
    if (scenes.isEmpty) throw VoiceError('Plan the scenes first.');

    // 1. What each scene says, translated if needed -- all before any audio,
    //    so a translation failure changes nothing.
    for (final sc in scenes) {
      final narration = (sc['narration'] ?? '').toString();
      final src = detectLang(narration);
      if (src == language) {
        sc['speech_text'] = narration;
      } else if (!(sc['speech_src'] == narration &&
          sc['speech_lang'] == language &&
          (sc['speech_text'] ?? '').toString().isNotEmpty)) {
        try {
          sc['speech_text'] = await translateText(narration, src, language);
        } on TranslationError catch (e) {
          throw VoiceError('Translation to ${languageNames[language] ?? language} failed '
              '(scene ${sc['scene_number']}): $e. Voice not changed.');
        }
      }
      sc['speech_src'] = narration;
      sc['speech_lang'] = language;
    }

    // 2. Which voice each speaker uses.
    final voices = await voicesFor(language);
    PhoneVoice? chosen;
    final chosenName = s.voiceByLanguage[language];
    if (chosenName != null) {
      for (final v in voices) {
        if (v.name == chosenName) chosen = v;
      }
    }
    chosen ??= voices.isNotEmpty ? voices.first : null;
    final locale = chosen?.locale ?? defaultLocale[language] ?? 'en-US';

    final byCharacter = <String, (PhoneVoice?, double rate, double pitch)>{};
    final characters = ((data['characters'] as List?) ?? const []).cast<Map>();
    String? tag(PhoneVoice? v) => v == null ? null : s.voiceGender[v.name];
    final used = <String, int>{};
    for (var i = 0; i < characters.length; i++) {
      final c = characters[i];
      final g = c['gender']?.toString();
      final gender = (g == 'male' || g == 'female')
          ? g!
          : guessGender(c['role'] as String?) ?? (i.isEven ? 'female' : 'male');

      // 1) the voice picked for this character on the script page;
      // 2) else a phone voice marked with the character's gender in
      //    Settings, least used first (so two men get different voices);
      // 3) else any voice not used yet, else the narrator voice.
      PhoneVoice? v;
      final picked = c['voice_name']?.toString();
      for (final x in voices) {
        if (x.name == picked) v = x;
      }
      if (v == null) {
        final sameGender = voices.where((x) => tag(x) == gender).toList();
        final pool = sameGender.isNotEmpty
            ? sameGender
            : voices.where((x) => tag(x) == null || tag(x) == gender).toList();
        if (pool.isNotEmpty) {
          pool.sort((a, b) => (used[a.name] ?? 0).compareTo(used[b.name] ?? 0));
          v = pool.first;
        } else {
          v = chosen;
        }
      }
      if (v != null) used[v.name] = (used[v.name] ?? 0) + 1;

      // Male/female through pitch only when the voice itself isn't of that
      // gender: a woman's voice pitched well down for a man, and up for a
      // woman's part read by a man's voice.
      final vt = tag(v);
      final genderPitch = vt == gender
          ? 1.0
          : gender == 'male'
              ? 0.72
              : 1.25;
      final kp = c['kind_pitch'], pf = c['pitch_factor'], rf = c['rate_factor'];
      final pitch = kp is num
          ? kp.toDouble() * genderPitch
          : pf is num
              ? pf.toDouble() * (gender == 'male' && vt != 'male' ? 0.85 : 1.0)
              : (gender == 'male' ? 0.72 : 1.1) * _pitchFrom(c['voice_pitch'] as String?);
      // The phone may have only one or two voices per gender. When a voice
      // is already speaking for another character, this character gets a
      // clearly different pitch and pace, so two men (or two women) never
      // sound the same.
      const pitchSteps = [1.0, 0.86, 1.14, 0.78, 1.24, 0.92, 1.08];
      const rateSteps = [1.0, 1.08, 0.92, 1.12, 0.88, 1.04, 0.96];
      final reuse = v == null ? 0 : (used[v.name]! - 1) % pitchSteps.length;
      // Pick names used by the user's own choice keep their exact sound.
      final vary = picked == null || picked.isEmpty;
      final rate0 = rf is num ? rf.toDouble() : _rateFrom(c['voice_rate'] as String?);
      byCharacter[c['name'].toString()] = (
        v,
        vary ? rate0 * rateSteps[reuse] : rate0,
        vary ? pitch * pitchSteps[reuse] : pitch,
      );
    }

    // 3. Audio, one file per scene.
    var done = 0;
    try {
    for (final sc in scenes) {
      final n = sc['scene_number'] as int;
      final out = await ProjectStore.voiceFile(pid, n);
      // Dubs: a line already made by Sarvam AI is kept.
      if (sc['dub'] == 'sarvam' && await out.exists()) {
        sc['voice_path'] = out.path;
        done++;
        onProgress?.call(done, scenes.length);
        continue;
      }
      final who = sc['character']?.toString();
      final cfg = who != null ? byCharacter[who] : null;
      final voice = cfg?.$1 ?? chosen;
      final rate = cfg?.$2 ?? 0.5;
      final pitch = cfg?.$3 ?? 1.0;
      final text = (sc['speech_text'] ?? sc['narration'] ?? '').toString();
      final key = '${s.ttsEngine}|${voice?.name ?? locale}|$rate|$pitch|$text';
      if (!(await out.exists() && sc['voice_key'] == key)) {
        sc.remove('voice_path');
        sc.remove('voice_key');
        await _synth(text, out, voice, locale, rate, pitch);
        sc['voice_key'] = key;
      }
      sc['voice_path'] = out.path;
      done++;
      onProgress?.call(done, scenes.length);
    }
    } finally {
      // Keep what was made, even if a later scene failed.
      data['voice_language'] = language;
      await ProjectStore.save(pid, data);
    }
    return done;
  }

  Future<void> stop() => _tts.stop();
}
