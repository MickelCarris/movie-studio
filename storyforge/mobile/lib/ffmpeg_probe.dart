// Stage 1 of removing the Termux dependency: prove FFmpeg can run entirely
// inside the StoryForge APK, with no Termux app, no subprocess, no root.
//
// This is deliberately a standalone probe, independent of the real
// story/scenes/voice pipeline: it only proves the *filters* StoryForge
// actually needs work when FFmpeg runs as a bundled native library instead
// of a Termux binary --
//   - subtitles (libass)       -- same filter backend/app/media.py uses
//   - drawtext (titles)        -- same filter
//   - amix (music under voice) -- same filter
// If this fails, burning subtitles/titles/music into a real render would
// fail the same way, so there's no point building anything further on this
// path until it passes. It does not touch the existing Termux pipeline,
// so a failure here can't break anything that already works.
import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path_provider/path_provider.dart';

class FfmpegProbeResult {
  final bool success;
  final String log;
  final String? outputPath;
  FfmpegProbeResult(this.success, this.log, this.outputPath);
}

Future<FfmpegProbeResult> runFfmpegProbe() async {
  final dir = await getTemporaryDirectory();
  final srt = File('${dir.path}/sf_probe.srt');
  await srt.writeAsString(
      '1\n00:00:00,000 --> 00:00:03,000\nStoryForge on-device FFmpeg test\n');
  final out = '${dir.path}/sf_probe_out.mp4';
  final outFile = File(out);
  if (outFile.existsSync()) {
    try {
      outFile.deleteSync();
    } catch (_) {}
  }

  // Entirely synthetic inputs (a generated test pattern + two tones standing
  // in for voice + background music) so this needs no project data at all.
  final srtPathEscaped = srt.path.replaceAll("'", "'\\''");
  final cmd = [
    '-f', 'lavfi', '-i', 'testsrc=size=640x360:duration=3:rate=15',
    '-f', 'lavfi', '-i', 'sine=frequency=440:duration=3',
    '-f', 'lavfi', '-i', 'sine=frequency=220:duration=3',
    '-filter_complex',
    "\"[0:v]subtitles='$srtPathEscaped',"
        "drawtext=text='StoryForge':fontcolor=white:fontsize=24:x=10:y=10[v];"
        "[1:a][2:a]amix=inputs=2:duration=shortest[a]\"",
    '-map', '[v]', '-map', '[a]',
    '-c:v', 'mpeg4', '-c:a', 'aac',
    '-y', '"$out"',
  ].join(' ');

  final session = await FFmpegKit.execute(cmd);
  final rc = await session.getReturnCode();
  final logs = await session.getAllLogsAsString();
  final ok = ReturnCode.isSuccess(rc) && outFile.existsSync();
  return FfmpegProbeResult(ok, logs ?? '(no log output)', ok ? out : null);
}
