// Makes the English voice lines for a Golden Seed episode with Kokoro on
// Kaggle's CPU (no GPU hours): identical to the approved Episode 1 voices.
// Every finished line is kept on the phone, so a line is never made twice.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../core/kaggle.dart';
import '../golden/audio.dart';
import '../golden/episode.dart';

class VoiceLine {
  final String shotId, text, voice, lang;
  final double speed;
  const VoiceLine(this.shotId, this.text, this.voice, this.speed, this.lang);
  String get key => stableHash('kokoro-1.0|$voice|$speed|$lang|$text');
}

/// 32 hex characters, the same on every phone and every run (two FNV-1a 64).
String stableHash(String s) {
  final b = utf8.encode(s);
  String fnv(int seed) {
    var h = seed;
    for (final x in b) {
      h ^= x;
      h = h * 0x100000001b3; // wraps at 64 bits
    }
    // Unsigned hex of the 64 bits (Dart ints are signed: print both halves).
    final hi = (h >>> 32) & 0xffffffff, lo = h & 0xffffffff;
    return hi.toRadixString(16).padLeft(8, '0') + lo.toRadixString(16).padLeft(8, '0');
  }

  return fnv(0xcbf29ce484222325) + fnv(0x84222325cbf29ce4);
}

/// The English lines of [ep] as Kokoro should read them.
List<VoiceLine> englishLines(Episode ep) {
  final out = <VoiceLine>[];
  for (final s in ep.shots) {
    if (!s.talks) continue;
    final ch = ep.cast.byName(s.speaker);
    if (ch == null) throw StateError('"${s.speaker}" (shot ${s.id}) is not in the cast yet.');
    out.add(VoiceLine(s.id, ep.cast.sayEnglish(s.line!), ch.enVoice, ch.enSpeed, ch.enLang));
  }
  return out;
}

Future<Directory> _cacheDir() async {
  final d = Directory('${(await getApplicationDocumentsDirectory()).path}/golden/voice_cache');
  await d.create(recursive: true);
  return d;
}

class VoiceMaker {
  bool _cancel = false;
  void cancel() => _cancel = true;

  /// Returns shot id -> voice. Missing lines are made on Kaggle CPU.
  Future<Map<String, Wav>> makeOnKaggle(List<VoiceLine> lines, {void Function(String)? onProgress}) async {
    final dir = await _cacheDir();
    File fileFor(VoiceLine l) => File('${dir.path}/${l.key}.wav');
    final missing = <String, VoiceLine>{};
    for (final l in lines) {
      if (!await fileFor(l).exists()) missing[l.key] = l;
    }
    if (missing.isNotEmpty) {
      final kaggle = await Kaggle.fromSettings();
      // A job sent earlier (the app was closed or stopped while Kaggle worked)
      // that covers these lines is picked up again instead of sent twice.
      final jobFile = File('${dir.path}/kaggle_job.json');
      String? ref;
      var seenRunning = false;
      try {
        if (await jobFile.exists()) {
          final j = jsonDecode(await jobFile.readAsString()) as Map;
          final keys = ((j['keys'] as List?) ?? const []).cast<String>().toSet();
          final age = DateTime.now().millisecondsSinceEpoch - ((j['at'] as num?) ?? 0).toInt();
          if (keys.containsAll(missing.keys) && age < 6 * 3600 * 1000) {
            ref = j['ref'] as String?;
            seenRunning = true; // it is our own run: a finished status is real
            onProgress?.call('Picking up the voices Kaggle is already making…');
          }
        }
      } catch (_) {}
      if (ref == null) {
        onProgress?.call('Sending ${missing.length} lines to Kaggle (CPU, no GPU hours)…');
        ref = await kaggle.startGoldenVoices({
          'lines': [
            for (final l in missing.values)
              {'id': l.key, 'text': l.text, 'voice': l.voice, 'speed': l.speed, 'lang': l.lang}
          ]
        });
        await jobFile.writeAsString(jsonEncode(
            {'ref': ref, 'keys': missing.keys.toList(), 'at': DateTime.now().millisecondsSinceEpoch}));
      }
      final sw = Stopwatch()..start();
      // A new run of the same notebook can still show the previous run's
      // result for a moment: wait until Kaggle reports it queued/running.
      while (true) {
        if (_cancel) throw StateError('Stopped.');
        await Future<void>.delayed(const Duration(seconds: 15));
        final st = await kaggle.status(ref);
        final mins = (sw.elapsed.inSeconds / 60).toStringAsFixed(1);
        if (st.state == 'queued' || st.state == 'running') {
          seenRunning = true;
          onProgress?.call(st.state == 'queued'
              ? 'Waiting for a Kaggle computer… ($mins min)'
              : 'Kaggle is making the voices… ($mins min)');
          continue;
        }
        if (!seenRunning && sw.elapsed.inSeconds < 90) continue;
        if (st.state == 'complete') break;
        if (st.state == 'error' || st.state == 'cancelled') {
          try {
            await jobFile.delete();
          } catch (_) {}
          throw StateError('Kaggle could not make the voices.\n${st.failureMessage ?? ''}');
        }
        if (sw.elapsed.inMinutes > 40) throw StateError('Kaggle took too long. Try again later.');
      }
      final got = <String>[];
      for (var attempt = 0; attempt < 12; attempt++) {
        onProgress?.call('Downloading the voices…');
        got.addAll(await kaggle.downloadOutputs(
          ref,
          RegExp(r'voices/[0-9a-f]{32}\.wav$'),
            (name) async {
              final k = name.split('/').last.replaceAll('.wav', '');
              final f = File('${dir.path}/$k.wav');
              return missing.containsKey(k) && !await f.exists() ? f : null;
            },
            onProgress: onProgress));
        if (missing.values.every((l) => fileFor(l).existsSync())) break;
        // Kaggle can take a little while to list every output file.
        await Future<void>.delayed(const Duration(seconds: 15));
      }
      final still = missing.values.where((l) => !fileFor(l).existsSync()).length;
      // Done (or not recoverable from this run): the next tap starts fresh.
      try {
        await jobFile.delete();
      } catch (_) {}
      if (still > 0) {
        throw StateError('Only ${missing.length - still} of ${missing.length} voice lines arrived from Kaggle. '
            'Tap the button again: finished lines are kept.');
      }
    }
    final out = <String, Wav>{};
    for (final l in lines) {
      out[l.shotId] = readWav(await fileFor(l).readAsBytes());
    }
    return out;
  }
}
