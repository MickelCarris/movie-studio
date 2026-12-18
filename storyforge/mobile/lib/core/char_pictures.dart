import 'dart:convert';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'project_store.dart';

/// Character model pictures: one fixed picture per character, sent with every
/// Kaggle job so each scene is made from the same look (Wan2.1 VACE), in every
/// episode. Looked up by name: this film's picture, then the picture library
/// (every picture Kaggle made before), then the cast bundled with the app.
class CharPictures {
  static String _key(String name) => name.trim().toLowerCase();

  static Future<Directory> _library() async {
    final d = Directory('${(await ProjectStore.root()).path}/cast_library');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// Keeps a picture Kaggle made for [name], for the next episodes.
  static Future<void> remember(String name, File picture) async {
    if (!await picture.exists()) return;
    final dest = File('${(await _library()).path}/${_key(name)}.png');
    await picture.copy(dest.path);
  }

  static Future<File?> _source(String pid, Map c) async {
    final name = (c['name'] ?? '').toString();
    if (name.isEmpty) return null;
    final lib = File('${(await _library()).path}/${_key(name)}.png');
    if (await lib.exists()) return lib;
    final img = c['image']?.toString();
    if (img != null && img.isNotEmpty) {
      final f = File('${(await ProjectStore.folder(pid)).path}/$img');
      if (await f.exists()) return f;
    }
    try {
      final data = await rootBundle.load('assets/cast/${_key(name)}.jpg');
      final tmp = File('${Directory.systemTemp.path}/cast_${_key(name)}.jpg');
      await tmp.writeAsBytes(data.buffer.asUint8List(), flush: true);
      return tmp;
    } catch (_) {
      return null; // a new character: Kaggle makes its picture
    }
  }

  /// The characters with a small JPEG of their picture (base64) where one exists.
  static Future<List<Map<String, dynamic>>> withPictures(String pid, List chars) async {
    final out = <Map<String, dynamic>>[];
    for (final c in chars.cast<Map>()) {
      final m = Map<String, dynamic>.from(c);
      try {
        final src = await _source(pid, c);
        if (src != null) {
          final small = File('${Directory.systemTemp.path}/send_${_key(m['name'].toString())}.jpg');
          final s = await FFmpegKit.executeWithArguments(
              ['-y', '-i', src.path, '-vf', 'scale=448:-2', '-q:v', '4', small.path]);
          if ((await s.getReturnCode())?.isValueSuccess() == true && await small.exists()) {
            m['picture_b64'] = base64Encode(await small.readAsBytes());
          }
        }
      } catch (_) {}
      out.add(m);
    }
    return out;
  }
}
