// The channel's own intro and outro, picked once in Settings and added to
// every film the phone makes (English and Tamil each have their own pair), so
// a film comes out ready to upload.
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class ChannelBranding {
  /// intro_en, outro_en, intro_ta, outro_ta
  static const kinds = ['intro_en', 'outro_en', 'intro_ta', 'outro_ta'];
  static const labels = {
    'intro_en': 'English intro',
    'outro_en': 'English outro',
    'intro_ta': 'Tamil intro',
    'outro_ta': 'Tamil outro',
  };

  static Directory? testDir; // tests

  static Future<Directory> dir() async {
    final d = testDir ?? Directory('${(await getApplicationDocumentsDirectory()).path}/golden/branding');
    await d.create(recursive: true);
    return d;
  }

  /// The saved video for [kind], or null.
  static Future<File?> file(String kind) async {
    final f = File('${(await dir()).path}/$kind.mp4');
    return await f.exists() ? f : null;
  }

  /// Keeps a copy of the picked video (the original can be moved or deleted).
  static Future<File> save(String kind, String from) async {
    final f = File('${(await dir()).path}/$kind.mp4');
    final tmp = File('${f.path}.tmp');
    await File(from).copy(tmp.path);
    return tmp.rename(f.path);
  }

  static Future<void> remove(String kind) async {
    final f = await file(kind);
    if (f != null) await f.delete();
  }

  /// The intro and outro for a film in [tamil] or English.
  static Future<(File?, File?)> forLanguage(bool tamil) async =>
      (await file(tamil ? 'intro_ta' : 'intro_en'), await file(tamil ? 'outro_ta' : 'outro_en'));
}
