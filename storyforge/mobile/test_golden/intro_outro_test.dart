import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gtest/golden/encoder.dart';
import 'package:gtest/golden/film_maker.dart';

Future<void> clip(String out, String size, double secs, String audio) async {
  final r = await Process.run('ffmpeg', ['-y', '-v', 'error', '-f', 'lavfi', '-i', 'testsrc=s=$size:r=25:d=$secs',
    '-f', 'lavfi', '-i', audio, '-t', '$secs', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-shortest', out]);
  expect(r.exitCode, 0, reason: r.stderr.toString());
}

void main() {
  test('intro + film + outro: one 1080p file, stereo 48 kHz, all lengths kept', () async {
    final d = Directory.systemTemp.createTempSync('io');
    await clip('${d.path}/intro.mp4', '1920x1080', 2, 'sine=f=440:r=44100,aformat=channel_layouts=stereo');
    await clip('${d.path}/film.mp4', '1280x720', 3, 'sine=f=300:r=48000');
    await clip('${d.path}/outro.mp4', '1920x1080', 1.5, 'sine=f=500:r=44100,aformat=channel_layouts=stereo');
    final out = '${d.path}/done/Episode.mp4';
    final f = await addIntroOutro(ProcessRunner(d), Directory('${d.path}/work'), '${d.path}/film.mp4', out,
        intro: '${d.path}/intro.mp4', outro: '${d.path}/outro.mp4');
    expect(f.path, out);
    final p = await Process.run('ffprobe', ['-v', 'error', '-show_entries',
      'format=duration:stream=codec_type,width,height,r_frame_rate,sample_rate,channels', '-of', 'json', out]);
    final j = jsonDecode(p.stdout as String) as Map;
    final v = (j['streams'] as List).firstWhere((s) => s['codec_type'] == 'video') as Map;
    final a = (j['streams'] as List).firstWhere((s) => s['codec_type'] == 'audio') as Map;
    expect([v['width'], v['height'], v['r_frame_rate']], [1920, 1080, '30/1']);
    expect([a['sample_rate'], a['channels']], ['48000', 2]);
    expect(double.parse((j['format'] as Map)['duration'] as String), closeTo(6.5, 0.15));
  });

  test('only an outro is fine too', () async {
    final d = Directory.systemTemp.createTempSync('io');
    await clip('${d.path}/film.mp4', '1280x720', 2, 'sine=f=300:r=48000');
    await clip('${d.path}/outro.mp4', '1920x1080', 1, 'sine=f=500:r=44100');
    final f = await addIntroOutro(ProcessRunner(d), Directory('${d.path}/w'), '${d.path}/film.mp4', '${d.path}/o.mp4',
        outro: '${d.path}/outro.mp4');
    final p = await Process.run('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', f.path]);
    expect(double.parse((p.stdout as String).trim()), closeTo(3.0, 0.15));
  });
}
