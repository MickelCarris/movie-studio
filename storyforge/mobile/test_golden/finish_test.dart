import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/encoder.dart';
import 'package:gtest/golden/film_maker.dart';

Future<void> grey(String out, String size, double secs) async {
  final r = await Process.run('ffmpeg', ['-y', '-v', 'error', '-f', 'lavfi', '-i', 'color=c=0x808080:s=$size:r=30:d=$secs',
    '-f', 'lavfi', '-i', 'sine=f=300:r=48000', '-t', '$secs', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-shortest', out]);
  expect(r.exitCode, 0, reason: '${r.stderr}');
}

/// Average R, G, B of the frame at [t] seconds.
Future<List<double>> rgbAt(String film, double t) async {
  final r = await Process.run('ffmpeg', ['-v', 'error', '-ss', '$t', '-i', film, '-frames:v', '1', '-vf', 'scale=16:9',
    '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'], stdoutEncoding: null);
  final b = r.stdout as List<int>;
  final s = [0.0, 0.0, 0.0];
  for (var i = 0; i < b.length; i++) {
    s[i % 3] += b[i];
  }
  return [for (final v in s) v / (b.length / 3)];
}

void main() {
  test('finishing touch: warm grade, fades, same length', () async {
    final d = Directory.systemTemp.createTempSync('fin');
    await grey('${d.path}/film.mp4', '640x360', 4);
    const f = FilmFinish(grade: 'warm', grain: true, fadeIn: 0.8, fadeOut: 1.5, evenLoudness: true);
    final out = await finishFilm(ProcessRunner(d), Directory('${d.path}/w'), '${d.path}/film.mp4', '${d.path}/out.mp4', f);
    expect(await videoSeconds(ProcessRunner(d), out.path), closeTo(4.0, 0.1));
    final start = await rgbAt(out.path, 0.0), mid = await rgbAt(out.path, 2.0), end = await rgbAt(out.path, 3.95);
    expect(start[0], lessThan(40)); // faded in from black
    expect(end[0], lessThan(60)); // faded out
    expect(mid[0] - mid[2], greaterThan(10)); // warmer: more red than blue
  });

  test('with an intro: the grade goes on the film only', () async {
    final d = Directory.systemTemp.createTempSync('fin');
    await grey('${d.path}/intro.mp4', '1920x1080', 2);
    await grey('${d.path}/film.mp4', '1280x720', 3);
    final out = await addIntroOutro(ProcessRunner(d), Directory('${d.path}/w'), '${d.path}/film.mp4', '${d.path}/o.mp4',
        intro: '${d.path}/intro.mp4', finish: const FilmFinish(grade: 'cold'));
    final intro = await rgbAt(out.path, 1.0), film = await rgbAt(out.path, 3.5);
    expect((intro[0] - intro[2]).abs(), lessThan(4)); // the intro is untouched
    expect(film[2] - film[0], greaterThan(10)); // the film is cooler
  });

  test('every grade is accepted by FFmpeg', () async {
    final d = Directory.systemTemp.createTempSync('fin');
    await grey('${d.path}/film.mp4', '320x180', 1);
    for (final g in FilmFinish.grades.keys.where((g) => g != 'none')) {
      final out = await finishFilm(ProcessRunner(d), Directory('${d.path}/w'), '${d.path}/film.mp4', '${d.path}/$g.mp4',
          FilmFinish(grade: g));
      expect(out.existsSync(), isTrue, reason: g);
    }
  });
}
