// FFmpeg on the phone (FFmpegKit, built into the app) for the Golden Seed
// film maker. Frames go through FFmpegKit's named pipes.
import 'dart:async';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';

import '../golden/encoder.dart';

class FfKitRunner implements FfRunner {
  @override
  Future<String> newPipe() async {
    final p = await FFmpegKitConfig.registerNewFFmpegPipe();
    if (p == null || p.isEmpty) throw EncodeError('Could not open a pipe to FFmpeg.');
    return p;
  }

  @override
  Future<void> closePipe(String path) async {
    try {
      await FFmpegKitConfig.closeFFmpegPipe(path);
    } catch (_) {}
  }

  @override
  Future<FfResult> run(List<String> args) async {
    final done = Completer<FfResult>();
    await FFmpegKit.executeWithArgumentsAsync(args, (session) async {
      try {
        final rc = await session.getReturnCode();
        final logs = await session.getAllLogsAsString() ?? '';
        if (!done.isCompleted) done.complete(FfResult(ReturnCode.isSuccess(rc), logs));
      } catch (e) {
        if (!done.isCompleted) done.complete(FfResult(false, '$e'));
      }
    });
    return done.future;
  }

  @override
  Future<void> cancelAll() async {
    try {
      await FFmpegKit.cancel();
    } catch (_) {}
  }
}
