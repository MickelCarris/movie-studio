// "Drawings": teach the app something new to draw. Type what the script needs
// (a bullock cart, a bicycle, a clay pot...), Gemini draws it, you check the
// preview and approve it. From then on any script can show it by name.
import 'dart:async';

import 'package:flutter/material.dart';

import '../golden/cx.dart';
import '../golden/props.dart';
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
    drawProp(Cx(canvas), p, size.width / 2, size.height * 0.9, h, t);
  }

  @override
  bool shouldRepaint(_PropPainter old) => old.t != t || old.p != p;
}

class DrawingsPage extends StatefulWidget {
  const DrawingsPage({super.key});
  @override
  State<DrawingsPage> createState() => _DrawingsPageState();
}

class _DrawingsPageState extends State<DrawingsPage> {
  final _what = TextEditingController();
  List<PropDef> _all = [];
  PropDef? _draft;
  String? _error;
  bool _busy = false;
  bool _place = false; // drawing a whole place (background) instead of a thing

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await PropLibrary.all();
    if (mounted) setState(() => _all = l);
  }

  Future<void> _draw() async {
    final thing = _what.text.trim();
    if (thing.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
      _draft = null;
    });
    try {
      final p = await drawWithGemini(thing, place: _place);
      if (mounted) setState(() => _draft = p);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _approve() async {
    final p = _draft;
    if (p == null) return;
    await PropLibrary.save(p);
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
          const Text('Teach the app to draw something new your script needs. Gemini draws it '
              '(free key from Settings), you check it, and it is kept for good.'),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('A thing'), icon: Icon(Icons.category_outlined)),
              ButtonSegment(value: true, label: Text('A place'), icon: Icon(Icons.landscape_outlined)),
            ],
            selected: {_place},
            onSelectionChanged: _busy ? null : (v) => setState(() => _place = v.first),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _what,
            enabled: !_busy,
            decoration: const InputDecoration(
                labelText: 'What should it draw?',
                helperText: 'Thing: bullock cart, bicycle, clay pot. Place: school classroom, temple pond, bus stop.'),
            onSubmitted: (_) => _draw(),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy ? null : _draw,
            icon: const Icon(Icons.brush),
            label: Text(_busy ? 'Drawing…' : 'Draw it'),
          ),
          if (_busy) const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
          if (_error != null)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(padding: const EdgeInsets.all(12), child: SelectableText(_error!)),
            ),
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
          Text('Your drawings (${_all.length})', style: Theme.of(context).textTheme.titleMedium),
          for (final p in _all)
            Card(
              child: ListTile(
                leading: SizedBox(width: 90, child: PropPreview(p, height: 60)),
                title: Text(p.name),
                subtitle: Text(p.isPlace ? 'Place - in a script: SCENE 1 - Day. ${p.name}.' : 'In a script: [${p.name}]'),
                onLongPress: () => _delete(p),
              ),
            ),
        ]),
      );
}
