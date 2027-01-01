// The pictures of an episode: for every picture the film could use there is a
// ready text for Gemini. Copy it, make the picture there, choose it here; the
// app makes it move and speak. Whatever has no picture is drawn as before.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../golden/episode.dart' show lipsOf;
import '../golden/picture_act.dart';
import '../golden/picture_deep.dart';
import '../golden/picture_face.dart';
import '../golden/picture_shot.dart';
import '../golden/pictures.dart';
import '../golden/planner.dart';
import '../golden/scenes.dart' show blinkAt;
import 'deep_maker.dart';
import 'watch_page.dart' show silentMouth;

/// The chosen pictures of one episode, kept on the phone.
class PictureStore {
  final Directory dir;
  final Map<String, ChosenPicture> chosen;
  PictureStore(this.dir, this.chosen);

  static Future<Directory> _dir(String episode) async => Directory('${(await getApplicationDocumentsDirectory()).path}/golden/pictures/$episode');

  static Future<PictureStore> load(String episode) async => read(await _dir(episode));

  static Future<PictureStore> read(Directory d) async {
    final out = <String, ChosenPicture>{};
    try {
      final f = File('${d.path}/index.json');
      if (await f.exists()) {
        for (final e in (jsonDecode(await f.readAsString()) as Map).entries) {
          final c = ChosenPicture.fromJson(e.value as Map);
          // the folder of the app can get another name; the file stays in it
          final here = '${d.path}/${c.file.split('/').last}';
          if (await File(here).exists()) out['${e.key}'] = ChosenPicture(here, c.faces);
        }
      }
    } catch (_) {}
    return PictureStore(d, out);
  }

  Future<void> save() async {
    await dir.create(recursive: true);
    final tmp = File('${dir.path}/index.json.tmp');
    await tmp.writeAsString(jsonEncode({for (final e in chosen.entries) e.key: e.value.toJson()}), flush: true);
    await tmp.rename('${dir.path}/index.json');
  }

  /// Takes the picture in [bytes] for [slot] and looks for the faces.
  Future<ChosenPicture> put(PictureSlot slot, Uint8List bytes) async {
    final im = await openPicture(bytes);
    var faces = slot.bird ? <PicFace>[] : await facesIn(im, speaker: slot.speaker, people: slot.people);
    try {
      faces = await DeepMaker.sureFaces(im, faces);
    } catch (_) {
      faces = []; // better no mouth than one in the wrong place: the user shows it
    }
    im.dispose();
    await dir.create(recursive: true);
    final f = File('${dir.path}/${DateTime.now().microsecondsSinceEpoch}.pic');
    await f.writeAsBytes(bytes, flush: true);
    await remove(slot.key, save: false);
    final c = chosen[slot.key] = ChosenPicture(f.path, faces);
    await save();
    await deepen(slot);
    return c;
  }

  /// Gives the picture of [slot] its depth. False = it stays flat ([DeepMaker.problem] says why).
  Future<bool> deepen(PictureSlot slot) async {
    final c = chosen[slot.key];
    if (c == null) return false;
    await _forgetDeep(c.file);
    return DeepMaker.split(c.file, people: slot.speaker != null || slot.people > 0, faces: c.faces);
  }

  static Future<void> _forgetDeep(String file) async {
    for (final f in deepFiles(file)) {
      try {
        if (await File(f).exists()) await File(f).delete();
      } catch (_) {}
    }
  }

  /// The same person in the same place, chosen for an earlier episode: newest first.
  Future<List<(ChosenPicture, String)>> before(PictureSlot slot) async {
    String same(String key) => key.startsWith('say|') ? key.split('|').take(3).join('|') : key;
    final out = <(ChosenPicture, String)>[];
    try {
      final others = [await for (final e in dir.parent.list()) if (e is Directory && e.path != dir.path) e]..sort((a, b) => b.path.compareTo(a.path));
      for (final d in others) {
        for (final e in (await read(d)).chosen.entries) {
          if (same(e.key) == same(slot.key)) out.add((e.value, e.key));
        }
      }
    } catch (_) {}
    return out;
  }

  /// Takes a picture of an earlier episode over, with its marks and its depth.
  Future<void> reuse(PictureSlot slot, ChosenPicture old) async {
    await dir.create(recursive: true);
    final to = '${dir.path}/${DateTime.now().microsecondsSinceEpoch}.pic';
    await File(old.file).copy(to);
    final a = deepFiles(old.file), b = deepFiles(to);
    for (var i = a.length - 1; i >= 0; i--) {
      if (await File(a[i]).exists()) await File(a[i]).copy(b[i]);
    }
    await remove(slot.key, save: false);
    chosen[slot.key] = ChosenPicture(to, [for (final f in old.faces) PicFace.fromJson(f.toJson())]);
    await save();
  }

  Future<void> remove(String key, {bool save = true}) async {
    final had = chosen.remove(key);
    if (had != null) {
      try {
        await File(had.file).delete();
      } catch (_) {}
      await _forgetDeep(had.file);
    }
    if (save) await this.save();
  }

  static Future<void> forget(String episode) async {
    final d = await _dir(episode);
    if (await d.exists()) await d.delete(recursive: true);
  }
}

class PicturesPage extends StatefulWidget {
  final PlanResult plan;
  final PictureStore store;
  final Map<String, String> told; // how the script describes its people
  const PicturesPage({super.key, required this.plan, required this.store, this.told = const {}});
  @override
  State<PicturesPage> createState() => _PicturesPageState();
}

class _PicturesPageState extends State<PicturesPage> {
  late final List<PictureSlot> _slots = pictureSlots(widget.plan, widget.told);
  String? _busy, _error;

  void _copy(String text, String what) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$what copied. Paste it in Gemini.')));
  }

  Future<void> _choose(PictureSlot s) async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = r?.files.single.path;
    if (path == null || !mounted) return;
    setState(() {
      _busy = s.key;
      _error = null;
    });
    try {
      final c = await widget.store.put(s, await File(path).readAsBytes());
      if (!mounted) return;
      setState(() => _busy = null);
      if (DeepMaker.problem != null) setState(() => _error = 'This picture stays flat in the film. ${DeepMaker.problem}');
      if (s.speaker != null || c.faces.isNotEmpty) await _look(s);
    } catch (e) {
      if (mounted) setState(() => _error = 'This picture could not be opened: $e');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Map<String, List<(ChosenPicture, String)>> _before = const {};

  @override
  void initState() {
    super.initState();
    _findBefore();
  }

  Future<void> _findBefore() async {
    final m = {for (final s in _slots) s.key: await widget.store.before(s)};
    if (mounted) setState(() => _before = m);
  }

  Future<void> _again(PictureSlot s) async {
    final had = _before[s.key]!;
    final pick = had.length == 1
        ? had.first.$1
        : await showDialog<ChosenPicture>(
            context: context,
            builder: (_) => SimpleDialog(title: const Text('Which one?'), children: [
                  for (final (c, _) in had.take(8))
                    SimpleDialogOption(
                        onPressed: () => Navigator.pop(context, c),
                        child: ClipRRect(borderRadius: BorderRadius.circular(8), child: AspectRatio(aspectRatio: 16 / 9, child: Image.file(File(c.file), fit: BoxFit.cover, cacheWidth: 480)))),
                ]));
    if (pick == null || !mounted) return;
    try {
      await widget.store.reuse(s, pick);
    } catch (e) {
      _error = 'This picture could not be taken over: $e';
    }
    if (mounted) setState(() {});
  }

  Future<void> _look(PictureSlot s) async {
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => FacePage(slot: s, store: widget.store)));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final have = _slots.where((s) => widget.store.chosen[s.key] != null).length, theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('Pictures · $have of ${_slots.length}')),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: _slots.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Copy the text, make the picture in Gemini, save it, then choose it here. The app makes it move and speak. '
                    'One picture serves all lines of that person in the scene. What has no picture is drawn by the app.\n\n'
                    'So that everyone always looks the same: attach your best picture of the person in Gemini and add "exactly this person".'),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _copy([for (var n = 0; n < _slots.length; n++) 'PICTURE ${n + 1}\n${_slots[n].prompt}'].join('\n\n'), 'All ${_slots.length} texts'),
                  icon: const Icon(Icons.copy_all),
                  label: Text('Copy all ${_slots.length} texts'),
                ),
                if (_error != null) Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                const SizedBox(height: 8),
              ]);
            }
            final s = _slots[i - 1], c = widget.store.chosen[s.key];
            return Card(
              key: ValueKey(s.key),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$i. ${s.title}', style: theme.textTheme.titleMedium),
                  if (s.lines.isNotEmpty)
                    Text(s.lines.length == 1 ? '"${s.lines.first}"' : '"${s.lines.first}" and ${s.lines.length - 1} more', maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (c != null) ...[
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: () => _look(s),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: AspectRatio(aspectRatio: 16 / 9, child: Image.file(File(c.file), fit: BoxFit.cover, cacheWidth: 640)),
                      ),
                    ),
                    if (s.bird)
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text('The bird turns, nods and breathes while it speaks. Its beak stays shut: the app can\'t open a beak in a picture yet.'),
                      )
                    else if (s.speaker != null && c.faces.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('The face was not found. Tap the picture and show the app where it is, else the mouth will not move.', style: TextStyle(color: theme.colorScheme.error)),
                      ),
                  ],
                  const SizedBox(height: 8),
                  if (_busy == s.key) ...[
                    const LinearProgressIndicator(),
                    const SizedBox(height: 4),
                    const Text('Finding the face and taking the picture apart for depth…'),
                  ]
                  else
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      FilledButton.tonalIcon(onPressed: () => _copy(s.prompt, 'The text'), icon: const Icon(Icons.copy), label: const Text('Copy text')),
                      FilledButton.icon(
                          onPressed: _busy != null ? null : () => _choose(s), icon: const Icon(Icons.add_photo_alternate_outlined), label: Text(c == null ? 'Choose picture' : 'Change')),
                      if (c == null && (_before[s.key]?.isNotEmpty ?? false))
                        FilledButton.tonalIcon(onPressed: _busy != null ? null : () => _again(s), icon: const Icon(Icons.history), label: const Text('From an earlier episode')),
                      if (c != null) OutlinedButton.icon(onPressed: () => _look(s), icon: const Icon(Icons.play_arrow), label: const Text('Try')),
                    ]),
                ]),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Shows the chosen picture alive, and lets the user put the marks right.
class FacePage extends StatefulWidget {
  final PictureSlot slot;
  final PictureStore store;
  const FacePage({super.key, required this.slot, required this.store});
  @override
  State<FacePage> createState() => _FacePageState();
}

class _FacePageState extends State<FacePage> with SingleTickerProviderStateMixin {
  ui.Image? _im;
  PicPixels? _px;
  ShotPicture? _pic;
  DeepPicture? _deep;
  bool _working = false;
  String? _error;
  bool _marking = false;

  /// Left eye, right eye, left and right corner of the mouth, chin (in the picture).
  List<Offset> _marks = [];
  int? _held;
  Rect? _view; // the part of the picture shown while marking; null = all of it
  int _face = 0;
  final _t = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker((d) => _t.value = d.inMicroseconds / 1e6 % _long);
  static const _long = 6.0;
  static const _names = ['left eye', 'right eye', 'left corner of the mouth', 'right corner of the mouth', 'chin'];
  late final _mouth = silentMouth(_long - 1);

  List<PicFace> get _faces => widget.store.chosen[widget.slot.key]!.faces;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final im = await openPicture(await File(widget.store.chosen[widget.slot.key]!.file).readAsBytes());
      final bd = await im.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (!mounted) return im.dispose();
      _im = im;
      _px = PicPixels(bd!.buffer.asUint8List(), im.width, im.height);
      _deep = await openDeep(widget.store.chosen[widget.slot.key]!.file);
      if (!mounted) return;
      if (_faces.isEmpty && widget.slot.speaker != null && !widget.slot.bird) {
        _mark(0);
      } else {
        _try();
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'This picture could not be opened: $e');
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    _im?.dispose();
    _deep?.dispose();
    super.dispose();
  }

  void _try() {
    if (!_ticker.isActive) _ticker.start();
    setState(() {
      _marking = false;
      _pic = ShotPicture(_im!, _faces, deep: _deep);
    });
  }

  void _mark(int face) {
    if (_ticker.isActive) _ticker.stop();
    final w = _im!.width.toDouble(), h = _im!.height.toDouble();
    setState(() {
      _marking = true;
      _face = face;
      if (face < _faces.length) {
        final f = _faces[face];
        _marks = [Offset(f.left.x, f.left.y), Offset(f.right.x, f.right.y), Offset(f.x0, f.lip.first), Offset(f.x1, f.lip.last), Offset(f.midX, f.chin)];
      } else {
        _marks = [Offset(w * .45, h * .4), Offset(w * .55, h * .4), Offset(w * .46, h * .55), Offset(w * .54, h * .55), Offset(w * .5, h * .64)];
      }
      _view = face < _faces.length ? _near(_im!) : null;
    });
  }

  /// The part of the picture around the marks.
  Rect _near(ui.Image im) {
    var r = Rect.fromPoints(_marks[0], _marks[1]);
    for (final m in _marks) {
      r = r.expandToInclude(Rect.fromCircle(center: m, radius: 1));
    }
    final full = Offset.zero & Size(im.width.toDouble(), im.height.toDouble());
    final w = math.min(full.width, math.max(r.width, r.height * 16 / 9) * 1.7), h = math.min(full.height, w * 9 / 16);
    return Rect.fromLTWH((r.center.dx - w / 2).clamp(0.0, full.width - w), (r.center.dy - h / 2).clamp(0.0, full.height - h), w, h);
  }

  Future<void> _done() async {
    final m = _marks, who = _face < _faces.length ? _faces[_face].who : (widget.slot.speaker != null && _faces.isEmpty ? widget.slot.speaker! : '');
    final f = faceFrom(_px!, m[0].dx, m[0].dy, m[1].dx, m[1].dy, mouthL: (m[2].dx, m[2].dy), mouthR: (m[3].dx, m[3].dy), chin: m[4].dy)..who = who;
    _face < _faces.length ? _faces[_face] = f : _faces.add(f);
    await widget.store.save();
    if (_deep?.cut == null) {
      // now that the face is known, the person can be found as well
      setState(() => _working = true);
      await widget.store.deepen(widget.slot);
      final d = await openDeep(widget.store.chosen[widget.slot.key]!.file);
      if (!mounted) return d?.dispose();
      _deep?.dispose();
      _deep = d;
      _working = false;
    }
    if (mounted) _try();
  }

  Future<void> _removeFace() async {
    if (_face < _faces.length) _faces.removeAt(_face);
    if (widget.slot.speaker != null && _faces.length == 1) _faces.first.who = widget.slot.speaker!;
    await widget.store.save();
    if (mounted) _try();
  }

  @override
  Widget build(BuildContext context) {
    final im = _im, theme = Theme.of(context), s = widget.slot;
    return Scaffold(
      appBar: AppBar(title: Text(s.title, overflow: TextOverflow.ellipsis), actions: [
        IconButton(
            tooltip: 'Remove this picture',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (_ticker.isActive) _ticker.stop();
              final ok = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Remove this picture?'),
                  content: const Text('The app draws this shot again. The picture in your gallery stays.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
                  ],
                ),
              );
              if (ok != true) {
                if (mounted && !_marking && _im != null) _ticker.start();
                return;
              }
              if (!context.mounted) return;
              Navigator.pop(context);
              await widget.store.remove(s.key);
            }),
      ]),
      body: SafeArea(
        child: _error != null
            ? Center(child: Text(_error!))
            : im == null
                ? const Center(child: CircularProgressIndicator())
                : ListView(padding: const EdgeInsets.all(12), children: [
                    if (_marking) ..._marker(im, theme) else ..._player(theme),
                  ]),
      ),
    );
  }

  List<Widget> _player(ThemeData theme) => [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: RepaintBoundary(child: CustomPaint(painter: _AlivePainter(_pic!, widget.slot.speaker, _t, _long, _mouth, bird: widget.slot.bird))),
          ),
        ),
        const SizedBox(height: 10),
        Text(widget.slot.bird
            ? 'The bird turns, nods and breathes. Its beak stays shut.'
            : _faces.isEmpty
            ? 'No face here: the camera moves through the picture.'
            : widget.slot.speaker != null
                ? 'This is only a trial. In the film the lips follow the real voice.'
                : 'The faces blink and breathe, the camera moves.'),
        if (_deep == null) Text('This picture is flat. ${DeepMaker.problem ?? 'Its depth is made when the film is made.'}', style: TextStyle(color: theme.colorScheme.error)),
        const SizedBox(height: 8),
        if (!widget.slot.bird) Wrap(spacing: 8, runSpacing: 4, children: [
          for (var i = 0; i < _faces.length; i++)
            OutlinedButton.icon(
                onPressed: () => _mark(i), icon: const Icon(Icons.face), label: Text(_faces.length == 1 ? 'Put the face marks right' : 'Face ${i + 1}${_faces[i].who.isEmpty ? '' : ' (${_faces[i].who})'}')),
          if (_faces.length < 4) TextButton.icon(onPressed: () => _mark(_faces.length), icon: const Icon(Icons.add), label: Text(_faces.isEmpty ? 'Show a face' : 'Another face')),
        ]),
        const SizedBox(height: 8),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Looks good')),
      ];

  List<Widget> _marker(ui.Image im, ThemeData theme) => [
        LayoutBuilder(builder: (context, box) {
          final v = _view ?? Offset.zero & Size(im.width.toDouble(), im.height.toDouble()), k = box.maxWidth / v.width;
          // the finger moves the marks here, never the page
          return RawGestureDetector(
            gestures: {EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
            child: Listener(
              onPointerDown: (d) {
                final at = d.localPosition / k + v.topLeft;
                var best = 0;
                for (var i = 1; i < _marks.length; i++) {
                  if ((_marks[i] - at).distance < (_marks[best] - at).distance) best = i;
                }
                // a finger is thick: near is enough
                setState(() => _held = (_marks[best] - at).distance * k < 60 ? best : null);
              },
              onPointerMove: (d) {
                final h = _held;
                if (h == null) return;
                final p = _marks[h] + d.localDelta / k;
                setState(() => _marks[h] = Offset(p.dx.clamp(v.left, v.right), p.dy.clamp(v.top, v.bottom)));
              },
              onPointerUp: (_) => setState(() => _held = null),
              onPointerCancel: (_) => setState(() => _held = null),
              child: CustomPaint(size: Size(box.maxWidth, v.height * k), painter: _MarkPainter(im, v, List.of(_marks), _held)),
            ),
          );
        }),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
              onPressed: () => setState(() => _view = _view == null ? _near(im) : null),
              icon: Icon(_view == null ? Icons.zoom_in : Icons.zoom_out),
              label: Text(_view == null ? 'Closer' : 'Whole picture')),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 170,
          child: Center(
            child: AspectRatio(aspectRatio: 1, child: ClipOval(child: CustomPaint(painter: _LensPainter(im, _marks[_held ?? 0], List.of(_marks))))),
          ),
        ),
        const SizedBox(height: 6),
        Text(_held == null ? 'Drag each circle to its place: the middle of both eyes, both corners of the mouth, the chin. The round window shows it large.' : 'Now: ${_names[_held!]}',
            style: theme.textTheme.titleSmall, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        if (_working) const LinearProgressIndicator() else FilledButton(onPressed: _done, child: const Text('Ready, try it')),
        if (_face < _faces.length) TextButton(onPressed: _removeFace, child: const Text('This is not a face')),
        if (_face >= _faces.length) TextButton(onPressed: _try, child: const Text('Leave it without a face')),
      ];
}

class _AlivePainter extends CustomPainter {
  final ShotPicture pic;
  final String? speaker;
  final ValueNotifier<double> t;
  final double long;
  final List<double> mouth;
  final bool bird;
  _AlivePainter(this.pic, this.speaker, this.t, this.long, this.mouth, {this.bird = false}) : super(repaint: t);

  late final List<Actor> _actors = () {
    final who = speaker == null ? null : pic.faceOf(speaker), lips = lipsOf(mouth);
    ActStyle style(String? n) => bird ? ActStyle.of(n, kind: 'crow') : ActStyle.of(n, body: const {'malli': 'malli', 'bala': 'bala', 'grandma': 'grandma', 'murugan': 'murugan'}[n?.toLowerCase()] ?? '');
    return [
      if (bird) Actor(null, Act.make(long, 3, lips: lips, lead: 0.4, style: style(speaker)), style(speaker)),
      for (var i = 0; i < pic.faces.length; i++)
        Actor(pic.faces[i], Act.make(long, 3 + i * 13, lips: identical(pic.faces[i], who) ? lips : null, lead: 0.4, side: i.isEven ? 1 : -1, style: style(pic.faces[i].who)), style(pic.faces[i].who)),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 1280, size.height / 720);
    final who = speaker == null ? null : pic.faceOf(speaker), lips = lipsOf(mouth);
    final alive = [for (var i = 0; i < pic.faces.length; i++) liveFace(t.value, long, 3 + i * 7, lips: identical(pic.faces[i], who) ? lips : null, lead: 0.4, blink: blinkAt(t.value, 3 + i * 5))];
    if (pic.deep != null) {
      paintDeep(canvas, pic, t.value, long, alive, _actors, speaker: who, move: 'in');
    } else {
      paintPicture(canvas, pic, t.value, long, alive, speaker: who, move: who == null ? 'in' : 'close');
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AlivePainter old) => old.pic != pic;
}

void _dots(Canvas c, List<Offset> marks, double k, int? held, {double r = 9}) {
  for (var i = 0; i < marks.length; i++) {
    final p = marks[i] * k, col = i < 2 ? const Color(0xFF00E5FF) : i < 4 ? const Color(0xFFFF4081) : const Color(0xFFFFD60A);
    c.drawCircle(p, r + 1.5, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..color = const Color(0x99000000));
    c.drawCircle(p, i == held ? r * 1.4 : r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = col);
    c.drawCircle(p, 1.6, Paint()..color = col);
  }
}

class _MarkPainter extends CustomPainter {
  final ui.Image im;
  final Rect view;
  final List<Offset> marks;
  final int? held;
  _MarkPainter(this.im, this.view, this.marks, this.held);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(im, view, Offset.zero & size, Paint()..filterQuality = FilterQuality.medium);
    _dots(canvas, [for (final m in marks) m - view.topLeft], size.width / view.width, held);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => true;
}

/// The place under the finger, four times as large.
class _LensPainter extends CustomPainter {
  final ui.Image im;
  final Offset at;
  final List<Offset> marks;
  _LensPainter(this.im, this.at, this.marks);
  @override
  void paint(Canvas canvas, Size size) {
    final span = math.max(40.0, (marks[1] - marks[0]).distance * 1.1), k = size.width / span;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF000000));
    canvas.save();
    canvas.translate(size.width / 2 - at.dx * k, size.height / 2 - at.dy * k);
    canvas.drawImageRect(im, Rect.fromLTWH(0, 0, im.width.toDouble(), im.height.toDouble()), Rect.fromLTWH(0, 0, im.width * k, im.height * k), Paint()..filterQuality = FilterQuality.medium);
    _dots(canvas, marks, k, null, r: 6);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LensPainter old) => true;
}
