// "Make without Kaggle": Golden Seed films drawn and assembled on the phone,
// in the approved Episode 1 style. No Kaggle, no GPU hours, no internet.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../golden/audio.dart';
import '../golden/bgs.dart';
import '../golden/ep1.dart';
import '../golden/ep2.dart';
import '../golden/episode.dart';
import '../golden/film_maker.dart';
import '../golden/props.dart';
import '../golden/scenes.dart';
import '../golden/thumbnail.dart';
import 'branding.dart';
import 'characters_page.dart';
import 'device_guard.dart';
import 'drawings_page.dart';
import 'episodes_page.dart';
import 'ffkit_runner.dart';
import 'gemini_voices.dart';
import 'prop_library.dart';
import 'thumbnail_page.dart';
import 'upload_text.dart';
import 'voice_maker.dart';

class GoldenSettings {
  double maxTemp = 40;
  bool onlyWhileCharging = false;
  bool subtitles = true;
  // the finishing touch (colour grade, grain, fades, even loudness)
  String grade = 'none';
  bool grain = false;
  bool fades = false;
  bool evenLoudness = false;

  FilmFinish get finish => FilmFinish(
      grade: grade, grain: grain, fadeIn: fades ? 0.8 : 0, fadeOut: fades ? 1.5 : 0, evenLoudness: evenLoudness);

  static Future<File> _file() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/golden');
    await d.create(recursive: true);
    return File('${d.path}/settings.json');
  }

  static Future<GoldenSettings> load() async {
    final s = GoldenSettings();
    try {
      final f = await _file();
      if (await f.exists()) {
        final m = jsonDecode(await f.readAsString()) as Map;
        s.maxTemp = ((m['max_temp'] as num?)?.toDouble() ?? 40).clamp(35.0, 45.0).toDouble();
        s.onlyWhileCharging = m['only_while_charging'] == true;
        s.subtitles = m['subtitles'] != false;
        s.grade = FilmFinish.grades.containsKey(m['grade']) ? m['grade'] as String : 'none';
        s.grain = m['grain'] == true;
        s.fades = m['fades'] == true;
        s.evenLoudness = m['even_loudness'] == true;
      }
    } catch (_) {}
    return s;
  }

  Future<void> save() async {
    final f = await _file();
    await f.writeAsString(jsonEncode(
        {'max_temp': maxTemp, 'only_while_charging': onlyWhileCharging, 'subtitles': subtitles,
         'grade': grade, 'grain': grain, 'fades': fades, 'even_loudness': evenLoudness}));
  }
}

Future<Directory> _filmsDir() async {
  final d = Directory('${(await getApplicationDocumentsDirectory()).path}/golden/films');
  await d.create(recursive: true);
  return d;
}

/// Loads the bundled Episode 1 voice lines for [ep] from the app's assets.
Future<Map<String, Wav>> _testVoices(Episode ep, String folder) async {
  final m = <String, Wav>{};
  for (final s in ep.shots) {
    if (!s.talks) continue;
    final b = await rootBundle.load('$folder/${s.id}.wav');
    m[s.id] = readWav(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
  }
  return m;
}

class GoldenStudioPage extends StatefulWidget {
  const GoldenStudioPage({super.key});
  @override
  State<GoldenStudioPage> createState() => _GoldenStudioPageState();
}

class _GoldenStudioPageState extends State<GoldenStudioPage> {
  GoldenSettings? _set;
  List<File> _films = [];
  FilmMaker? _maker;
  VoiceMaker? _voiceMaker;
  GeminiVoiceMaker? _geminiMaker;
  FilmProgress? _progress;
  String? _paused;
  String? _error;
  List<String> _voiceNotes = const [];
  File? _justMade;
  DeviceStatus _dev = DeviceStatus.unknown;
  Timer? _devTimer;
  List<Uint8List>? _previews;
  bool _previewing = false;

  bool get _busy => _maker != null;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final s = await GoldenSettings.load();
    await _loadFilms();
    if (!mounted) return;
    setState(() => _set = s);
    _readDevice();
    _devTimer = Timer.periodic(const Duration(seconds: 15), (_) => _readDevice());
  }

  @override
  void dispose() {
    _devTimer?.cancel();
    _maker?.cancel();
    DeviceGuard.keepAwake(false);
    super.dispose();
  }

  Future<void> _readDevice() async {
    final d = await DeviceGuard.status();
    if (mounted) setState(() => _dev = d);
  }

  Future<void> _loadFilms() async {
    final d = await _filmsDir();
    final list = d.listSync().whereType<File>().where((f) => f.path.endsWith('.mp4')).toList()
      ..sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
    if (mounted) setState(() => _films = list);
  }

  Future<void> _make(Episode ep, String voiceFolder, String fileName,
      {bool kaggleVoices = false, bool tamil = false, bool short = false, bool ownCast = false, String? thumbWords, Map<String, String>? tamilScript, Map<String, String> tamilHow = const {}}) async {
    final set = _set!;
    setState(() {
      _error = null;
      _voiceNotes = const [];
      _justMade = null;
      _paused = null;
      _progress = const FilmProgress('Getting ready', 0);
    });
    final work = Directory('${(await getTemporaryDirectory()).path}/golden_work');
    if (await work.exists()) await work.delete(recursive: true);
    // Two encoder threads keep the phone cooler; the drawing is the main work.
    await PropLibrary.load(); // the approved drawings, so scripts can show them
    await GestureLibrary.load(); // and the approved actions
    final maker = FilmMaker(FfKitRunner(), work, threads: 2);
    setState(() => _maker = maker);
    var cancelled = false;
    final guard = DeviceGuard(
      maxTemp: set.maxTemp,
      onlyWhileCharging: set.onlyWhileCharging,
      onPause: (why) {
        if (mounted) setState(() => _paused = why);
      },
      cancelled: () => cancelled,
    );
    await DeviceGuard.keepAwake(true);
    await DeviceGuard.workStart('Making your film…');
    VoiceMaker? vm;
    try {
      final Map<String, Wav> voices;
      if (tamil) {
        final gm = GeminiVoiceMaker();
        _geminiMaker = gm;
        void say(String m) {
          DeviceGuard.workUpdate(m, null);
          if (mounted) setState(() => _progress = FilmProgress('Making the Tamil voices', 0.0, m));
        }
        ep = await tamilEpisode(ep, given: tamilScript, onProgress: say);
        try {
          // "(whispers)" beside a name in the script is how the line is spoken
          voices = await gm.make(ep, how: {for (final s in ep.shots) if (s.ex['how'] != null) s.id: '${s.ex['how']}', ...tamilHow}, onProgress: say);
        } finally {
          if (mounted) setState(() => _voiceNotes = List.of(gm.notes));
        }
      } else if (kaggleVoices) {
        vm = VoiceMaker();
        _voiceMaker = vm;
        if (!ownCast) {
          final cast = await CastStore.load();
          ep = Episode(ep.title, ep.shots, ep.sound, cast: cast);
        }
        voices = await vm.makeOnKaggle(englishLines(ep), onProgress: (m) {
          DeviceGuard.workUpdate('Voices: $m', null);
          if (mounted) setState(() => _progress = FilmProgress('Making the voices', 0.0, m));
        });
      } else {
        voices = await _testVoices(ep, voiceFolder);
      }
      final out = '${(await _filmsDir()).path}/$fileName';
      final (intro, outro) = await ChannelBranding.forLanguage(tamil);
      final branded = !short && (intro != null || outro != null);
      final finish = set.finish;
      final twoStep = branded || !finish.isNone;
      var f = await maker.make(ep, voices, twoStep ? '${maker.work.path}/film_body.mp4' : out,
          subtitles: set.subtitles,
          vertical: short,
          guard: guard.check,
          onProgress: (p) {
            DeviceGuard.workUpdate('${p.stage} ${(p.fraction * 100).round()}%', p.fraction);
            if (mounted) setState(() => _progress = p);
          });
      if (twoStep) {
        final m = branded ? 'Adding your channel intro and outro' : 'Adding the finishing touch';
        DeviceGuard.workUpdate(m, 0.97);
        if (mounted) setState(() => _progress = FilmProgress(m, 0.97));
        final body = f;
        f = branded
            ? await addIntroOutro(maker.ff, maker.work, body.path, out,
                intro: intro?.path, outro: outro?.path, finish: finish)
            : await finishFilm(maker.ff, maker.work, body.path, out, finish);
        try {
          await body.delete();
        } catch (_) {}
      }
      if (thumbWords != null) {
        if (mounted) setState(() => _progress = const FilmProgress('Making the thumbnail', 0.99));
        try {
          await _autoThumbnail(maker, ep, voices, f, thumbWords);
        } catch (e) {
          _voiceNotes = [..._voiceNotes, 'The film is ready, but its thumbnail could not be made: $e'];
        }
      }
      if (thumbWords != null && !short) {
        // the Short, from the voices already made: no more of the free limit is used
        final pick = shortMoment(planTimeline(ep.shots, voices));
        if (pick != null) {
          try {
            final cut = cutForShort(ep, pick.$1, pick.$2);
            final path = f.path.replaceAll(RegExp(r'\.mp4$'), ' - Short.mp4');
            final body = await maker.make(cut, {for (final s in cut.shots) if (voices[s.id] != null) s.id: voices[s.id]!},
                finish.isNone ? path : '${maker.work.path}/short_body.mp4',
                subtitles: set.subtitles,
                vertical: true,
                guard: guard.check,
                onProgress: (p) {
                  DeviceGuard.workUpdate('Short: ${p.stage} ${(p.fraction * 100).round()}%', p.fraction);
                  if (mounted) setState(() => _progress = FilmProgress('Short: ${p.stage}', p.fraction, p.detail));
                });
            if (!finish.isNone) await finishFilm(maker.ff, maker.work, body.path, path, finish);
          } on FilmCancelled {
            _voiceNotes = [..._voiceNotes, 'The film is ready; its Short was stopped.'];
          } catch (e) {
            _voiceNotes = [..._voiceNotes, 'The film is ready, but its Short could not be made: $e'];
          }
        }
      }
      if (mounted) setState(() => _justMade = f);
    } on GeminiVoiceError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on FilmCancelled {
      cancelled = true;
      if (mounted) setState(() => _error = 'Stopped. Nothing was saved.');
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message == 'Stopped.' ? 'Stopped. Nothing was saved.' : e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not make the film:\n$e');
    } finally {
      cancelled = true;
      _voiceMaker = null;
      _geminiMaker = null;
      maker.dispose();
      await DeviceGuard.keepAwake(false);
      await DeviceGuard.workStop();
      try {
        if (await work.exists()) await work.delete(recursive: true);
      } catch (_) {}
      if (mounted) {
        setState(() {
          _maker = null;
          _paused = null;
        });
      }
      await _loadFilms();
    }
  }

  /// The most surprising moment of the film with big words on it, saved beside it.
  Future<void> _autoThumbnail(FilmMaker maker, Episode ep, Map<String, Wav> voices, File film, String words) async {
    final tl = planTimeline(ep.shots, voices);
    final pl = await loadPlaces(maker.places, ep.shots);
    final rgba = await renderFrame(tl, thumbnailMoment(tl), pl, subtitles: false, cast: ep.cast);
    pl.reel.dispose();
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(rgba, 1280, 720, ui.PixelFormat.rgba8888, done.complete);
    final still = await done.future;
    await File(film.path.replaceAll(RegExp(r'\.mp4$'), ' - thumbnail.png'))
        .writeAsBytes(await composeThumbnail(still, words), flush: true);
    still.dispose();
  }

  /// Script in, everything out: both films, their thumbnails and the YouTube
  /// text. A film already made from exactly this script is kept, so after a
  /// stop (the free Tamil limit, a flat battery) the same tap carries on.
  Future<void> _makeEverything(FilmRequest r, String base) async {
    final dir = (await _filmsDir()).path;
    final set = _set!;
    UploadText? text;
    var textNote = '';
    await PropLibrary.load();
    // whose photos the drawings in this film were learned from
    final used = {
      for (final s in r.episode.shots)
        for (final v in s.ex.values)
          for (final n in v is List ? v : v is Map ? v.values : [v])
            for (final x in propBook['$n'.replaceFirst('drawn:', '')]?.credits ?? const <String>[]) x
    };
    try {
      text = await writeUploadText(r.episode.title, r.script);
      await File('$dir/$base - YouTube.txt').writeAsString(
          used.isEmpty ? text.asText : '${text.asText}\n\nDRAWING REFERENCES (add to the description)\n${used.join('\n')}', flush: true);
    } catch (e) {
      textNote = 'The YouTube text is not written yet: ${e is FormatException ? e.message : e}';
    }
    final from = jsonEncode([
      r.episode.title, set.subtitles, set.grade, set.grain, set.fades, set.evenLoudness, //
      [for (final s in r.episode.shots) s.toJson()],
      [for (final c in r.episode.cast.all) if (!c.builtIn) c.toJson()],
    ]);
    for (final ta in const [false, true]) {
      if (!mounted) return;
      final path = '$dir/$base${ta ? ' (Tamil)' : ''}.mp4';
      final mark = File('$path.from');
      if (await File(path).exists() && await mark.exists() && await mark.readAsString() == from) continue;
      final en = text?.thumbWords ?? '', tamil = text?.thumbWordsTa ?? '';
      final words = ta && tamil.isNotEmpty ? tamil : en.isNotEmpty ? en : r.episode.title.split(':').last;
      await _make(r.episode, '', path.substring(dir.length + 1), kaggleVoices: !ta, tamil: ta, thumbWords: words);
      if (_error != null || !mounted) break;
      await mark.writeAsString(from, flush: true);
    }
    if (textNote.isNotEmpty && mounted) setState(() => _voiceNotes = [..._voiceNotes, textNote]);
  }

  Future<void> _makeEp2(int part, {required bool tamil}) async {
    final cast = await CastStore.load();
    final ep = part == 1 ? ep2Part1(cast) : ep2Part2(cast);
    final name = 'The Golden Seed - Episode 2 Part $part${tamil ? ' (Tamil)' : ''}.mp4';
    await _make(ep, '', name, kaggleVoices: !tamil, tamil: tamil, ownCast: true, tamilScript: ep2Tamil, tamilHow: ep2TamilHow);
  }

  Future<void> _stop() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Stop making this film?'),
        content: const Text('The film made so far will be thrown away.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep going')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Stop')),
        ],
      ),
    );
    if (ok == true) {
      _voiceMaker?.cancel();
      _geminiMaker?.cancel();
      _maker?.cancel();
    }
  }

  /// Draws a few frames of Episode 1 right away, so the look can be checked.
  Future<void> _preview() async {
    setState(() {
      _previewing = true;
      _previews = null;
    });
    final places = Places();
    try {
      final ep = ep1Part1;
      final tl = planTimeline(ep.shots, await _testVoices(ep, ep1VoiceAssets['part1']!));
      final ids = ['s06', 's09', 's17', 's32'];
      final pl = await loadPlaces(places, ep.shots.where((s) => ids.contains(s.id)));
      final out = <Uint8List>[];
      for (final id in ids) {
        final s = tl.byId(id);
        final rec = ui.PictureRecorder();
        final cv = Canvas(rec, const Rect.fromLTWH(0, 0, 1280, 720));
        paintScene(cv, s, s.d * 0.6, pl);
        final img = await rec.endRecording().toImage(1280, 720);
        final png = await img.toByteData(format: ui.ImageByteFormat.png);
        img.dispose();
        if (png != null) out.add(png.buffer.asUint8List());
      }
      if (mounted) setState(() => _previews = out);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not draw the preview:\n$e');
    } finally {
      places.dispose();
      if (mounted) setState(() => _previewing = false);
    }
  }

  Future<void> _thumbnail(File f) async {
    final work = Directory('${(await getTemporaryDirectory()).path}/golden_thumb');
    if (!mounted) return;
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => ThumbnailPage(film: f, ff: FfKitRunner(), work: work)));
    await _loadFilms();
  }

  /// What was made with a film: its thumbnail and the YouTube text.
  List<File> _with(File f) {
    final base = f.path.replaceAll(RegExp(r'\.mp4$'), '');
    return [
      File('$base - thumbnail.png'),
      File('${base.replaceAll(RegExp(r' \(Tamil\)$'), '')} - YouTube.txt'),
    ].where((x) => x.existsSync()).toList();
  }

  Future<void> _share(File f) async {
    await Share.shareXFiles([XFile(f.path, mimeType: 'video/mp4'), for (final x in _with(f)) XFile(x.path)],
        text: f.uri.pathSegments.last.replaceAll('.mp4', ''));
  }

  Future<void> _delete(File f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete this film?'),
        content: Text('"${f.uri.pathSegments.last}" will be deleted from this phone. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      await f.delete();
      for (final x in [File('${f.path}.from'), File(f.path.replaceAll(RegExp(r'\.mp4$'), ' - thumbnail.png'))]) {
        if (await x.exists()) await x.delete();
      }
      if (_justMade?.path == f.path) _justMade = null;
      await _loadFilms();
    }
  }

  String _devText() {
    final d = _dev;
    final parts = <String>[
      if (d.temp > -50) 'Battery ${d.temp.toStringAsFixed(1)} °C',
      if (d.level >= 0) '${d.level}%${d.charging ? ' charging' : ''}',
    ];
    return parts.isEmpty ? 'Phone status not available' : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final set = _set;
    return Scaffold(
      appBar: AppBar(title: const Text('Make without Kaggle'), actions: [
        IconButton(
          icon: const Icon(Icons.people_alt_outlined),
          tooltip: 'Characters',
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CharactersPage())),
        ),
        IconButton(
          icon: const Icon(Icons.brush_outlined),
          tooltip: 'Drawings',
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DrawingsPage())),
        ),
      ]),
      body: set == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(12), children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Golden Seed films, made on this phone',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    const Text('Drawn in the Episode 1 style: same faces, same Golden Tree, '
                        'same sound effects. No Kaggle, no GPU hours, no internet.'),
                    const SizedBox(height: 6),
                    Text(_devText(), style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
              ),
              if (_busy || _progress != null && _justMade == null && _error == null) _progressCard(),
              EpisodesList(
                busy: _busy,
                onMake: (r) async {
                  final name = r.episode.title.replaceAll(RegExp(r'[^A-Za-z0-9 _.\-]'), '').trim();
                  final base = name.isEmpty ? 'Golden Seed episode' : name;
                  if (r.all) return _makeEverything(r, base);
                  for (final ta in r.both ? const [false, true] : [r.tamil]) {
                    final file = '$base${ta ? ' (Tamil)' : ''}${r.short ? ' - Short' : ''}.mp4';
                    await _make(r.episode, '', file, kaggleVoices: !ta, tamil: ta, short: r.short);
                    // stop if the English film failed or was stopped
                    if (_error != null || !mounted) break;
                  }
                },
              ),
              if (_error != null)
                Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText(_error!),
                  ),
                ),
              if (_voiceNotes.isNotEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: SelectableText('Notes:\n${_voiceNotes.map((n) => '• $n').join('\n')}'),
                  ),
                ),
              if (_justMade != null)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.check_circle, color: Colors.green),
                    title: const Text('Film ready'),
                    subtitle: Text(_progress?.detail ?? ''),
                    trailing: FilledButton.icon(
                      onPressed: () => _share(_justMade!),
                      icon: const Icon(Icons.share),
                      label: const Text('Save / share'),
                    ),
                  ),
                ),
              if (_justMade != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => _thumbnail(_justMade!),
                    icon: const Icon(Icons.image),
                    label: const Text('Make a thumbnail'),
                  ),
                ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Test film: Episode 1', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    const Text('Remakes the approved Episode 1 (English voices) here on the phone, '
                        'to check the quality before we make new episodes. You can switch to other apps: '
                        'a notification shows the progress.'),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      FilledButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _make(ep1Part1, ep1VoiceAssets['part1']!, 'The Golden Seed - Episode 1 Part 1.mp4'),
                        icon: const Icon(Icons.movie_creation),
                        label: const Text('Make Part 1'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _make(ep1Part2, ep1VoiceAssets['part2']!, 'The Golden Seed - Episode 1 Part 2.mp4'),
                        icon: const Icon(Icons.movie_creation_outlined),
                        label: const Text('Make Part 2'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _make(ep1Part1, ep1VoiceAssets['part1']!,
                                'The Golden Seed - Episode 1 Part 1 (Kaggle voices).mp4',
                                kaggleVoices: true),
                        icon: const Icon(Icons.record_voice_over),
                        label: const Text('Part 1 with fresh Kaggle voices'),
                      ),
                      TextButton.icon(
                        onPressed: _busy || _previewing ? null : _preview,
                        icon: const Icon(Icons.image_outlined),
                        label: Text(_previewing ? 'Drawing…' : 'Preview pictures'),
                      ),
                    ]),
                    if (_previews != null) ...[
                      const SizedBox(height: 12),
                      for (final p in _previews!)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(8), child: Image.memory(p, gaplessPlayback: true)),
                        ),
                    ],
                  ]),
                ),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Episode 2: The Deal', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    const Text('English voices come from Kaggle (free, CPU). Tamil: the Tamil script is ready; Gemini '
                        'makes the voices with your free Gemini key; finished lines are kept, '
                        'so if the daily limit runs out, tap again the next day.'),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final part in const [1, 2])
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _makeEp2(part, tamil: false),
                          icon: const Icon(Icons.movie_creation_outlined),
                          label: Text('Part $part (English)'),
                        ),
                      for (final part in const [1, 2])
                        FilledButton.icon(
                          onPressed: _busy ? null : () => _makeEp2(part, tamil: true),
                          icon: const Icon(Icons.translate),
                          label: Text('Part $part (Tamil)'),
                        ),
                    ]),
                  ]),
                ),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Phone safety', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text('Pause when the battery reaches ${set.maxTemp.round()} °C '
                        '(starts again after cooling by 3 °C)'),
                    Slider(
                      value: set.maxTemp,
                      min: 35,
                      max: 45,
                      divisions: 10,
                      label: '${set.maxTemp.round()} °C',
                      onChanged: _busy ? null : (v) => setState(() => set.maxTemp = v),
                      onChangeEnd: (_) => set.save(),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Only while charging'),
                      subtitle: const Text('Otherwise it pauses when the battery is below 20%'),
                      value: set.onlyWhileCharging,
                      onChanged: _busy
                          ? null
                          : (v) {
                              setState(() => set.onlyWhileCharging = v);
                              set.save();
                            },
                    ),
                    DropdownButtonFormField<String>(
                      value: set.grade,
                      decoration: const InputDecoration(labelText: 'Colour'),
                      items: [
                        for (final e in FilmFinish.grades.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                      onChanged: _busy
                          ? null
                          : (v) {
                              setState(() => set.grade = v ?? 'none');
                              set.save();
                            },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Soft film grain'),
                      value: set.grain,
                      onChanged: _busy
                          ? null
                          : (v) {
                              setState(() => set.grain = v);
                              set.save();
                            },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Fade in at the start, fade out at the end'),
                      value: set.fades,
                      onChanged: _busy
                          ? null
                          : (v) {
                              setState(() => set.fades = v);
                              set.save();
                            },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Even loudness'),
                      subtitle: const Text('Quiet and loud parts brought closer together'),
                      value: set.evenLoudness,
                      onChanged: _busy
                          ? null
                          : (v) {
                              setState(() => set.evenLoudness = v);
                              set.save();
                            },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Subtitles in the video'),
                      value: set.subtitles,
                      onChanged: _busy
                          ? null
                          : (v) {
                              setState(() => set.subtitles = v);
                              set.save();
                            },
                    ),
                  ]),
                ),
              ),
              if (_films.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                  child: Text('Films made on this phone', style: Theme.of(context).textTheme.titleSmall),
                ),
              for (final f in _films)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.movie),
                    title: Text(f.uri.pathSegments.last.replaceAll('.mp4', '')),
                    subtitle: Text('${(f.lengthSync() / 1048576).toStringAsFixed(1)} MB'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                          icon: const Icon(Icons.image), tooltip: 'Thumbnail', onPressed: _busy ? null : () => _thumbnail(f)),
                      IconButton(icon: const Icon(Icons.share), onPressed: () => _share(f)),
                    ]),
                    onLongPress: _busy ? null : () => _delete(f),
                  ),
                ),
            ]),
    );
  }

  Widget _progressCard() {
    final p = _progress;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p?.stage ?? 'Working…', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: p?.fraction),
          if (p?.detail != null) ...[const SizedBox(height: 6), Text(p!.detail!)],
          if (_paused != null) ...[
            const SizedBox(height: 8),
            Row(children: [
              const Icon(Icons.thermostat, color: Colors.orange),
              const SizedBox(width: 8),
              Expanded(child: Text(_paused!)),
            ]),
          ],
          const SizedBox(height: 8),
          if (_busy)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(onPressed: _stop, icon: const Icon(Icons.stop), label: const Text('Stop')),
            ),
        ]),
      ),
    );
  }
}
