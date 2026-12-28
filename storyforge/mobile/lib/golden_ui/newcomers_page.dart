// "New in this script": everything the script brings that the app does not have
// yet. The app makes each one and shows it; Approve keeps it for every later
// episode, Change asks for something different. Nothing is saved unseen.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../golden/art.dart';
import '../golden/cast.dart';
import '../golden/cx.dart';
import '../golden/newcomers.dart';
import '../golden/planner.dart' show namesIn;
import '../golden/stage.dart' show drawStage;
import '../golden/props.dart';
import 'characters_page.dart';
import 'drawings_page.dart';
import 'life_artist.dart';
import 'newcomer_maker.dart';
import 'prop_library.dart';

/// A character alive: close up and talking, and full size next to Malli.
class CharacterPreview extends StatefulWidget {
  final GoldenCharacter ch;
  const CharacterPreview(this.ch, {super.key});
  @override
  State<CharacterPreview> createState() => _CharacterPreviewState();
}

class _CharacterPreviewState extends State<CharacterPreview> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(seconds: 60))..repeat();
  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: AnimatedBuilder(
            animation: _a,
            builder: (_, __) => CustomPaint(painter: CharacterPreviewPainter(widget.ch, _a.value * 60)),
          ),
        ),
      );
}

class CharacterPreviewPainter extends CustomPainter {
  final GoldenCharacter ch;
  final double t;
  CharacterPreviewPainter(this.ch, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 640);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 640, 360), Paint()..color = const Color(0xFFF3E9D6));
    canvas.drawRect(const Rect.fromLTWH(300, 318, 340, 42), Paint()..color = const Color(0xFFD9C3A0));
    canvas.drawRect(const Rect.fromLTWH(0, 0, 300, 360), Paint()..color = const Color(0xFF3A3154));
    final c = Cx(canvas);
    final blink = t % 3.3 < 0.12 ? 1.0 : 0.0;
    if (ch.kind == 'voice') {
      glow(c, 150, 180, 130, const C3(1, 0.8, 0.3), 0.7);
      return canvas.restore();
    }
    final talk = (t % 4) < 2.2 ? (0.5 + 0.5 * (t * 9 % 2 - 1).abs()) * 0.6 : 0.0;
    canvas.save();
    canvas.clipRect(const Rect.fromLTWH(0, 0, 300, 360));
    if (ch.kind == 'crow') {
      crow(c, 120, 300, 260, t, mouth: talk, blink: blink);
    } else {
      person(c, ch.look.body, 150, 592, 555, charLook: ch.look, t: t, mouth: talk, blink: blink, expr: ch.expr);
    }
    canvas.restore();
    person(c, 'malli', 400, 336, 205, charLook: CharLook.malli, t: t + 1);
    if (ch.kind == 'crow') {
      crow(c, 540, 320, 150, t, blink: blink);
    } else {
      final b = ch.look.body;
      person(c, b, 540, 336, b == 'bala' ? 215 : b == 'malli' ? 205 : 250, charLook: ch.look, t: t, blink: blink);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(CharacterPreviewPainter old) => old.t != t || old.ch != ch;
}

/// Plays a staged action again and again.
class StagePreview extends StatefulWidget {
  final Map<String, Object?> spec;
  final List<GoldenCharacter?> who;
  const StagePreview(this.spec, this.who, {super.key});
  @override
  State<StagePreview> createState() => _StagePreviewState();
}

class _StagePreviewState extends State<StagePreview> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(seconds: 60))..repeat();
  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 16 / 9,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: AnimatedBuilder(animation: _a, builder: (_, __) => CustomPaint(painter: _StagePainter(widget.spec, widget.who, _a.value * 60))),
        ),
      );
}

class _StagePainter extends CustomPainter {
  final Map<String, Object?> spec;
  final List<GoldenCharacter?> who;
  final double t;
  _StagePainter(this.spec, this.who, this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final d = (spec['length'] as num).toDouble() + 0.8;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 1280, size.height / 720);
    drawStage(canvas, spec, t % d, d, who, background: (z, cx, cy) {
      canvas.drawRect(const Rect.fromLTWH(0, 0, 1280, 720), Paint()..color = const Color(0xFFF3E9D6));
      canvas.drawRect(Rect.fromLTWH(0, 360 + (628 - cy) * z, 1280, 720), Paint()..color = const Color(0xFFD9C3A0));
    });
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StagePainter old) => old.t != t || old.spec != spec;
}

enum _State { waiting, making, ready, failed, approved, skipped }

class _Item {
  final Need need;
  _State state = _State.waiting;
  GoldenCharacter? ch;
  PropDef? prop;
  Map<String, Object?>? stage; // how the action is played
  List<String> players = const [];
  CastBook? cast;
  String? note;
  String change = '';
  String? step; // what the app is doing now
  RefPhoto? photo; // the user's own photo to draw from
  _Item(this.need);
  bool get decided => state == _State.approved || state == _State.skipped;
}

/// Pops with what was decided: the skipped names, and names to correct in the
/// script (a typo of someone who already exists). Null = left before the end.
class NewcomersResult {
  final Set<String> skipped;
  final Map<String, String> rename;
  const NewcomersResult(this.skipped, this.rename);
}

class NewcomersPage extends StatefulWidget {
  final List<Need> needs;
  const NewcomersPage({super.key, required this.needs});
  @override
  State<NewcomersPage> createState() => _NewcomersPageState();
}

class _NewcomersPageState extends State<NewcomersPage> {
  late final List<_Item> _items = [for (final n in widget.needs) _Item(n)];
  final _rename = <String, String>{};
  bool _working = false;

  @override
  void initState() {
    super.initState();
    for (final i in _items) {
      // maybe only a spelling mistake: ask before making a twin
      if (i.need.similar != null) i.state = _State.failed;
    }
    _work();
  }

  /// Makes everything that is waiting, one after the other.
  Future<void> _work() async {
    if (_working) return;
    _working = true;
    while (mounted) {
      final i = _items.where((x) => x.state == _State.waiting).firstOrNull;
      if (i == null) break;
      setState(() => i.state = _State.making);
      try {
        switch (i.need.kind) {
          case NeedKind.character:
            // the ones still waiting for approval count too, so no two share a voice
            final cast = await CastStore.load();
            final all = CastBook([
              ...cast.all,
              for (final o in _items)
                if (o != i && o.ch != null && cast.byName(o.ch!.name) == null) o.ch!
            ]);
            final (c, note) = await designCharacter(i.need.name, i.need.about, all, now: i.ch, change: i.change, photo: i.photo, onStep: (s) {
              if (mounted) setState(() => i.step = s);
            });
            i
              ..ch = c
              ..note = note;
          case NeedKind.place || NeedKind.thing:
            i.prop = await drawFromLife(i.need.name,
                place: i.need.kind == NeedKind.place,
                detail: i.change,
                photo: i.photo,
                onStep: (s) {
                  if (mounted) setState(() => i.step = s);
                });
            i.note = i.prop!.credits.isEmpty ? null : 'Learned from photos by ${i.prop!.credits.join('; ')}';
          case NeedKind.action:
            // who does it, in the order of the line, with the ones just made
            final cast = await CastStore.load();
            final book = CastBook([...cast.all, for (final o in _items) if (o.ch != null && cast.byName(o.ch!.name) == null) o.ch!]);
            i.players = namesIn(i.need.about, book);
            i.cast = book;
            i.stage = await stageWithGemini(i.need.about, i.players, detail: i.change);
            i.note = null;
        }
        i.state = _State.ready;
      } catch (e) {
        i
          ..note = '$e'
          ..state = _State.failed;
      }
      if (mounted) setState(() {});
    }
    _working = false;
  }

  Future<void> _approve(_Item i) async {
    try {
      if (i.ch != null) {
        final cast = await CastStore.load();
        if (cast.byName(i.ch!.name) == null) {
          cast.all.add(i.ch!);
          await CastStore.save(cast);
        }
      } else if (i.prop != null) {
        await PropLibrary.save(i.prop!);
      } else if (i.stage != null) {
        await StageLibrary.save(i.need.name, i.stage!);
        await StageLibrary.load();
      }
      if (mounted) setState(() => i.state = _State.approved);
    } catch (e) {
      if (mounted) setState(() => i.note = 'Could not save it: $e');
    }
  }

  /// Draw it from a photo on this phone.
  Future<void> _myPhoto(_Item i) async {
    final r = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = r?.files.single.path;
    if (path == null || !mounted) return;
    try {
      i.photo = await ownPhoto(await File(path).readAsBytes());
    } catch (_) {
      if (mounted) setState(() => i.note = 'That picture could not be opened.');
      return;
    }
    if (!mounted) return;
    setState(() => i.state = _State.waiting);
    _work();
  }

  Future<void> _change(_Item i) async {
    final text = TextEditingController(text: i.change);
    final v = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Change ${i.need.name}'),
        content: TextField(
          controller: text,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(hintText: 'e.g. bigger eyes, green skin, a red scarf'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, text.text.trim()), child: const Text('Make it again')),
        ],
      ),
    );
    if (v == null || !mounted) return;
    setState(() {
      i
        ..change = v
        ..state = _State.waiting;
    });
    _work();
  }

  void _finish() => Navigator.pop(
      context,
      NewcomersResult({
        for (final i in _items)
          if (i.state == _State.skipped) i.need.key
      }, _rename));

  String _title(Need n) => switch (n.kind) {
        NeedKind.character => '${n.name} · new character',
        NeedKind.place => '${n.name} · new place',
        NeedKind.thing => '${n.name} · new drawing',
        NeedKind.action => '"${n.name}" · new action',
      };

  Widget _card(_Item i) {
    final n = i.need;
    final theme = Theme.of(context);
    final typo = n.similar != null && i.ch == null && i.state == _State.failed;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(_title(n), style: theme.textTheme.titleMedium)),
            if (i.state == _State.approved) const Icon(Icons.check_circle, color: Colors.green),
            if (i.state == _State.skipped) const Text('Skipped'),
          ]),
          if (n.about.isNotEmpty && !i.decided)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text('From your script: ${n.about}', style: theme.textTheme.bodySmall)),
          if (i.state == _State.waiting) const Padding(padding: EdgeInsets.all(12), child: Text('Waiting…')),
          if (i.state == _State.making)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const LinearProgressIndicator(),
                if (i.step != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${i.step}…')),
              ]),
            ),
          if (!i.decided && i.state != _State.making) ...[
            const SizedBox(height: 8),
            if (i.ch != null) CharacterPreview(i.ch!),
            if (i.prop != null) PropPreview(i.prop!, height: 200),
            if (i.stage != null) StagePreview(i.stage!, [for (final n in i.players) i.cast?.byName(n)]),
          ],
          if (i.note != null && !i.decided && i.state != _State.making)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(i.note!, style: theme.textTheme.bodySmall)),
          if (typo) ...[
            const SizedBox(height: 8),
            Text('Is this ${n.similar}, spelled differently?'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              FilledButton(
                  onPressed: () => setState(() {
                        _rename[n.name] = n.similar!;
                        i.state = _State.approved;
                      }),
                  child: Text('Yes, it is ${n.similar}')),
              OutlinedButton(
                  onPressed: () {
                    setState(() => i.state = _State.waiting);
                    _work();
                  },
                  child: const Text('No, someone new')),
            ]),
          ] else if (i.state == _State.ready || i.state == _State.failed) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              if (i.state == _State.ready)
                FilledButton.icon(onPressed: () => _approve(i), icon: const Icon(Icons.check), label: const Text('Approve')),
              if (i.state == _State.ready)
                OutlinedButton.icon(onPressed: () => _change(i), icon: const Icon(Icons.edit), label: const Text('Change')),
              if (i.state == _State.failed)
                FilledButton.icon(
                    onPressed: () {
                      setState(() => i.state = _State.waiting);
                      _work();
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Try again')),
              if (n.kind == NeedKind.thing || n.kind == NeedKind.place || i.ch != null && animalWord(n.name, n.about) != null)
                OutlinedButton.icon(
                    onPressed: () => _myPhoto(i), icon: const Icon(Icons.photo_outlined), label: const Text('Use my photo')),
              if (!n.required)
                TextButton(onPressed: () => setState(() => i.state = _State.skipped), child: const Text('Skip')),
            ]),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final left = _items.where((i) => !i.decided).length;
    return Scaffold(
      appBar: AppBar(title: const Text('New in this script')),
      body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24), children: [
        const Text('The app made these from your script. What you approve stays the same in every later episode.'),
        const SizedBox(height: 8),
        for (final i in _items) _card(i),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton(
            onPressed: left == 0 ? _finish : null,
            child: Text(left == 0 ? 'Continue' : '$left left to approve'),
          ),
        ),
      ),
    );
  }
}
