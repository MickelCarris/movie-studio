// Sends finished frames to FFmpeg through a pipe, so no frame ever has to be
// saved as a picture file. The same code runs with FFmpegKit on the phone and
// with the ffmpeg program in tests.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

class FfResult {
  final bool ok;
  final String log;
  const FfResult(this.ok, this.log);
}

/// What the writer needs from FFmpeg (FFmpegKit on the phone, a process in tests).
abstract class FfRunner {
  Future<String> newPipe();
  Future<void> closePipe(String path);

  /// Starts FFmpeg with [args] and returns when it has finished.
  Future<FfResult> run(List<String> args);
  Future<void> cancelAll();
}

class EncodeError implements Exception {
  final String message;
  EncodeError(this.message);
  @override
  String toString() => message;
}

String tailOf(String s, [int n = 1500]) => s.length > n ? '…${s.substring(s.length - n)}' : s;

/// Writes raw RGBA frames into FFmpeg, which encodes them to an H.264 video.
class VideoWriter {
  final FfRunner ff;
  final String out;
  final int w, h, fps;
  final int? threads;
  late String _pipe;
  late Future<FfResult> _done;
  RandomAccessFile? _raf;
  bool _finished = false;
  FfResult? _early;

  VideoWriter(this.ff, this.out, {this.w = 1280, this.h = 720, this.fps = 30, this.threads});

  List<String> args(String input) => [
        '-y', '-v', 'error',
        '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', '${w}x$h', '-r', '$fps', '-i', input,
        '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '18', '-pix_fmt', 'yuv420p',
        if (threads != null) ...['-threads', '$threads'],
        '-movflags', '+faststart', out,
      ];

  Future<void> start() async {
    _pipe = await ff.newPipe();
    _done = ff.run(args(_pipe));
    // Opening the pipe waits until FFmpeg opens its end. If FFmpeg stops first
    // (bad settings), open our own reader so the wait ends, and report it.
    final opening = File(_pipe).open(mode: FileMode.writeOnly);
    final first = await Future.any<Object?>([opening, _done]);
    if (first is FfResult) {
      _early = first;
      try {
        final r = await File(_pipe).open(mode: FileMode.read);
        await r.close();
      } catch (_) {}
      try {
        await (await opening).close();
      } catch (_) {}
      await ff.closePipe(_pipe);
      throw EncodeError('FFmpeg stopped before the video started:\n${tailOf(first.log)}');
    }
    _raf = first as RandomAccessFile;
  }

  Future<void> add(Uint8List rgba) async {
    final raf = _raf;
    if (raf == null) throw EncodeError('Video writer is not started');
    try {
      await raf.writeFrom(rgba);
    } on FileSystemException catch (e) {
      final r = await _done.timeout(const Duration(seconds: 10),
          onTimeout: () => FfResult(false, e.toString()));
      throw EncodeError('FFmpeg stopped while making the video:\n${tailOf(r.log)}');
    }
  }

  Future<void> finish() async {
    if (_finished) return;
    _finished = true;
    await _raf?.close();
    final r = await _done;
    await ff.closePipe(_pipe);
    if (!r.ok) throw EncodeError('FFmpeg could not finish the video:\n${tailOf(r.log)}');
    if (!File(out).existsSync() || File(out).lengthSync() < 1000) {
      throw EncodeError('The video file was not written.');
    }
  }

  /// Stops without a finished file (cancel or error).
  Future<void> abort() async {
    if (_finished) return;
    _finished = true;
    await ff.cancelAll();
    try {
      await _raf?.close();
    } catch (_) {}
    if (_early == null) {
      try {
        await _done.timeout(const Duration(seconds: 10));
      } catch (_) {}
    }
    await ff.closePipe(_pipe);
  }
}

/// FFmpeg as a normal program (tests on a computer).
class ProcessRunner implements FfRunner {
  final String ffmpeg;
  final Directory tmp;
  final List<Process> _procs = [];
  int _n = 0;
  ProcessRunner(this.tmp, {this.ffmpeg = 'ffmpeg'});

  @override
  Future<String> newPipe() async {
    final p = '${tmp.path}/pipe_${pid}_${_n++}';
    if (File(p).existsSync()) File(p).deleteSync();
    final r = await Process.run('mkfifo', [p]);
    if (r.exitCode != 0) throw EncodeError('mkfifo failed: ${r.stderr}');
    return p;
  }

  @override
  Future<void> closePipe(String path) async {
    try {
      File(path).deleteSync();
    } catch (_) {}
  }

  @override
  Future<FfResult> run(List<String> args) async {
    final p = await Process.start(ffmpeg, args);
    _procs.add(p);
    final err = StringBuffer();
    final a = p.stdout.drain<void>();
    final b = p.stderr.transform(const SystemEncoding().decoder).forEach(err.write);
    final code = await p.exitCode;
    await a;
    await b;
    _procs.remove(p);
    return FfResult(code == 0, err.toString());
  }

  @override
  Future<void> cancelAll() async {
    for (final p in List.of(_procs)) {
      p.kill();
    }
  }
}
