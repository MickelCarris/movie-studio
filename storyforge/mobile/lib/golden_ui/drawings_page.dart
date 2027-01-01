// "Drawings": teach the app something new to draw. Type what the script needs
// (a bullock cart, a bicycle, a clay pot...), Gemini draws it, you check the
// preview and approve it. From then on any script can show it by name.
import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../golden/art.dart' show CharLook;
import '../golden/cx.dart';
import '../golden/gestures.dart';
import '../golden/props.dart';
import 'characters_page.dart';
import 'life_artist.dart';
import 'prop_library.dart';

/// Paints a drawing, moving (wheels spin, flags sway...).
class PropPreview extends StatefulWidget {
  final PropDef prop;
  final double height;
  const PropPreview(this.prop, {super.key, this.height = 220});
  @override
  State<PropPreview> createState() => _PropPreviewState();
}

class _PropPreviewState extends State<PropPreview> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(seconds: 60))..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: widget.height,
        child: AnimatedBuilder(
          animation: _a,
          builder: (_, __) => CustomPaint(painter: _PropPainter(widget.prop, _a.value * 60), size: Size.infinite),
        ),
      );
}

class _PropPainter extends CustomPainter {
  final PropDef p;
  final double t;
  _PropPainter(this.p, this.t);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFF3E9D6));
    canvas.drawRect(Rect.fromLTWH(0, size.height * 0.86, size.width, size.height * 0.14),
        Paint()..color = const Color(0xFFD9C3A0));
    if (p.isPlace) {
      // a whole place fills the frame
      final h = size.width / p.aspect;
      drawProp(Cx(canvas), p, size.width / 2, (size.height + h) / 2, h, t, shadow: false);
      return;
    }
    final h = (size.height * 0.78).clamp(10.0, (size.width * 0.9) / p.aspect).toDouble();
    final mo = p.motion;
    if (mo != null && mo.travels) {
      // show it moving, as it will in the film
      final w = h * p.aspect, small = (size.width * 0.55 / w).clamp(0.2, 1.0).toDouble();
      final span = size.width + w * small, gone = t * mo.speed * w * small;
      drawProp(Cx(canvas), p, gone % span - w * small / 2, size.height * 0.9, h * small, t, travel: gone, moving: true);
      return;
    }
    drawProp(Cx(canvas), p, size.width / 2, size.height * 0.9, h, t);
  }

  @override
  bool shouldRepaint(_PropPainter old) => old.t != t || old.p != p;
}

/// Shows an action on Malli, moving.
class GesturePreview extends StatefulWidget {
  final GestureDef g;
  final double height;
  const GesturePreview(this.g, {super.key, this.height = 260});
  @override
  State<GesturePreview> createState() => _GesturePreviewState();
}

class _GesturePreviewState extends State<GesturePreview> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(seconds: 60))..repeat();
  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: widget.height,
        child: AnimatedBuilder(
          animation: _a,
          builder: (_, __) => CustomPaint(painter: _GesturePainter(widget.g, _a.value * 60), size: Size.infinite),
        ),
      );
}

class _GesturePainter extends CustomPainter {
  final GestureDef g;
  final double t;
  _GesturePainter(this.g, this.t);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFF3E9D6));
    canvas.drawRect(Rect.fromLTWH(0, size.height * 0.88, size.width, size.height * 0.12),
        Paint()..color = const Color(0xFFD9C3A0));
    // a short pause between plays of a one-time action
    final tt = g.loop ? t : t % (g.length + 1.0);
    paintGesture(Cx(canvas), CharLook.malli, g, size.width / 2, size.height * 0.92, size.height * 0.62, tt);
  }

  @override
  bool shouldRepaint(_GesturePainter old) => old.t != t || old.g != g;
}

class DrawingsPage extends StatefulWidget {
  const DrawingsPage({super.key});
  @override
  State<DrawingsPage> createState() => _DrawingsPageState();
}

class _DrawingsPageState extends State<DrawingsPage> {
  final _what = TextEditingController();
  List<PropDef> _all = [];
  List<GestureDef> _acts = [];
  PropDef? _draft;
  GestureDef? _draftAct;
  String? _error;
  bool _busy = false;
  String _step = 'Drawing';
  RefPhoto? _photo; // draw from this instead of photos found online
  int _mode = 0; // 0 a thing, 1 a place (background), 2 an action
  bool get _place => _mode == 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await PropLibrary.all();
    final a = await GestureLibrary.all();
    if (mounted) {
      setState(() {
        _all = l;
        _acts = a;
      });
    }
  }

  Future<void> _draw() async {
    // "draw squirrel" is kept as "squirrel", the word a script uses
    final thing = _what.text.trim().replaceFirst(RegExp(r'^(please\s+)?draw\s+(an?\s+|the\s+)?(?=\S)', caseSensitive: false), '');
    if (thing.isEmpty) return;
    if (_mode == 0 && asksForPerson(thing)) {
      final go = await showDialog<String>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Is this a person?'),
          content: const Text('A drawing here is a thing: it can\'t speak, turn or look at anybody. '
              'Make people on the Characters page; they walk and talk in every film.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, 'draw'), child: const Text('Draw it as a thing')),
            FilledButton(onPressed: () => Navigator.pop(context, 'people'), child: const Text('Open Characters')),
          ],
        ),
      );
      if (!mounted || go == null) return;
      if (go == 'people') {
        await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => const CharactersPage()));
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
      _draft = null;
      _draftAct = null;
    });
    try {
      if (_mode == 2) {
        final g = await gestureWithGemini(thing);
        if (mounted) setState(() => _draftAct = g);
      } else {
        final p = await drawFromLife(thing, place: _place, photo: _photo, onStep: (s) {
          if (mounted) setState(() => _step = s);
        });
        if (mounted) setState(() => _draft = p);
      }
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _approve() async {
    final g = _draftAct;
    if (g != null) {
      await GestureLibrary.save(g);
      setState(() {
        _draftAct = null;
        _what.clear();
      });
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('✅ "${g.name}" saved. Write it in a script: [Bala ${g.name}]')));
      }
      return;
    }
    final p = _draft;
    if (p == null) return;
    try {
      await PropLibrary.save(p);
    } catch (e) {
      if (mounted) setState(() => _error = 'It could not be saved: $e');
      return;
    }
    setState(() {
      _draft = null;
      _what.clear();
    });
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(p.isPlace
              ? '✅ "${p.name}" saved. Write it in a SCENE line to use it: SCENE 1 - Day. ${p.name}.'
              : '✅ "${p.name}" saved. Write [${p.name}] in a script to show it.')));
    }
  }

  /// The drawing in full size, moving as it does in a film.
  Future<void> _open(PropDef p) async {
    final gone = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(p.name, maxLines: 3, overflow: TextOverflow.ellipsis),
        content: SizedBox(width: 420, child: PropPreview(p, height: 260)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ],
      ),
    );
    if (gone == true && mounted) await _delete(p);
  }

  Future<void> _delete(PropDef p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Delete "${p.name}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      await PropLibrary.delete(p.name);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Drawings')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Teach the app to draw something new your script needs. The app looks at real '
              'photos, draws it with Gemini (free key from Settings), you check it, and it is kept for good.'),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Thing'), icon: Icon(Icons.category_outlined)),
              ButtonSegment(value: 1, label: Text('Place'), icon: Icon(Icons.landscape_outlined)),
              ButtonSegment(value: 2, label: Text('Action'), icon: Icon(Icons.accessibility_new)),
            ],
            selected: {_mode},
            onSelectionChanged: _busy ? null : (v) => setState(() => _mode = v.first),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _what,
            enabled: !_busy,
            decoration: const InputDecoration(
                labelText: 'What should it draw?',
                helperText: 'Thing: bullock cart. Place: school classroom. Action: waves, shrugs, claps, bows.'),
            onSubmitted: (_) => _draw(),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy ? null : _draw,
            icon: const Icon(Icons.brush),
            label: Text(_busy ? '$_step…' : 'Draw it'),
          ),
          if (_mode != 2)
            TextButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      if (_photo != null) return setState(() => _photo = null);
                      final r = await FilePicker.platform.pickFiles(type: FileType.image);
                      final path = r?.files.single.path;
                      if (path == null) return;
                      try {
                        final p = await ownPhoto(await File(path).readAsBytes());
                        if (mounted) setState(() => _photo = p);
                      } catch (_) {
                        if (mounted) setState(() => _error = 'That picture could not be opened.');
                      }
                    },
              icon: Icon(_photo == null ? Icons.photo_outlined : Icons.close),
              label: Text(_photo == null ? 'Draw from my own photo' : 'Using your photo (tap to remove)'),
            ),
          if (_busy) const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
          if (_error != null)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(padding: const EdgeInsets.all(12), child: SelectableText(_error!)),
            ),
          if (_draftAct != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Does Malli do it right?', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  GesturePreview(_draftAct!, height: 300),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    FilledButton.icon(onPressed: _approve, icon: const Icon(Icons.check), label: const Text('Approve')),
                    OutlinedButton.icon(onPressed: _draw, icon: const Icon(Icons.refresh), label: const Text('Try again')),
                  ]),
                ]),
              ),
            ),
          ],
          if (_draft != null) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Does this look right?', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  PropPreview(_draft!, height: 260),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    FilledButton.icon(onPressed: _approve, icon: const Icon(Icons.check), label: const Text('Approve')),
                    OutlinedButton.icon(onPressed: _draw, icon: const Icon(Icons.refresh), label: const Text('Draw again')),
                  ]),
                  const Text('Not right? Add more detail to the description (colour, size, parts) and draw again.'),
                ]),
              ),
            ),
          ],
          const Divider(height: 32),
          Text('Your actions (${_acts.length})', style: Theme.of(context).textTheme.titleMedium),
          for (final g in _acts)
            Card(
              child: ListTile(
                leading: SizedBox(width: 70, child: GesturePreview(g, height: 70)),
                title: Text(g.name),
                subtitle: Text('In a script: [Malli ${g.name}]'),
                onLongPress: () async {
                  await GestureLibrary.delete(g.name);
                  await _load();
                },
              ),
            ),
          const Divider(height: 32),
          Text('Your drawings (${_all.length})', style: Theme.of(context).textTheme.titleMedium),
          for (final p in _all)
            Card(
              child: ListTile(
                leading: SizedBox(width: 90, child: PropPreview(p, height: 60)),
                title: Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(maxLines: 2, overflow: TextOverflow.ellipsis, p.isPlace ? 'Place - in a script: SCENE 1 - Day. ${p.name}.' : 'In a script: [${p.name}]'),
                onTap: () => _open(p),
                onLongPress: () => _delete(p),
              ),
            ),
          for (final path in PropLibrary.unreadable)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                title: Text(path.split('/').last, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: const Text('This saved drawing is damaged and can\'t be used. Delete it and draw it again.'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Delete',
                  onPressed: () async {
                    await PropLibrary.deleteFile(path);
                    await _load();
                  },
                ),
              ),
            ),
        ]),
      );
}
