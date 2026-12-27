// Golden Seed characters: the Episode 1 cast (locked, so they never change)
// plus your own characters. Each has a look, an English voice, a Tamil voice
// and how its name should be said. A live picture shows the look.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../golden/approved_cast.dart';
import '../golden/ep4.dart' show ep4Characters;
import '../golden/art.dart';
import '../golden/cast.dart';
import '../golden/creature.dart';
import '../golden/cx.dart';

class CastStore {
  static Future<File> _file() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/golden');
    await d.create(recursive: true);
    return File('${d.path}/cast.json');
  }

  /// Built-in cast first (always the approved versions), then the user's own.
  static Future<CastBook> load() async {
    // the approved series cast: Episode 1, plus Young Grandma, Valli, Kandasamy and Malli's Voice
    final all = builtInCast();
    for (final c in [...ep4Characters(), ...approvedCharacters()]) {
      if (!all.any((x) => x.name == c.name)) all.add(c);
    }
    try {
      final f = await _file();
      if (await f.exists()) {
        final list = jsonDecode(await f.readAsString()) as List;
        for (final j in list.cast<Map>()) {
          final c = GoldenCharacter.fromJson(j)..builtIn = false;
          if (all.any((x) => x.name.toLowerCase() == c.name.toLowerCase())) continue;
          all.add(c);
        }
      }
    } catch (_) {}
    return CastBook(all);
  }

  static Future<void> save(CastBook book) async {
    final own = book.all.where((c) => !c.builtIn).map((c) => c.toJson()).toList();
    final f = await _file();
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(own));
    await tmp.rename(f.path);
  }
}

/// Draws a character's head and shoulders (or the crow) for the screens.
class PortraitPainter extends CustomPainter {
  final GoldenCharacter ch;
  PortraitPainter(this.ch);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF2B2440));
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final k = size.width / 300;
    final c = Cx(canvas, Aff.identity.scale(k, k));
    if (ch.look.creature != null && ch.kind == 'person') {
      drawCreature(c, ch.look.creature!, 150, 500, 440, bust: true);
    } else if (ch.kind == 'crow') {
      crow(c, 130, 270, 240, 0);
    } else if (ch.kind == 'voice') {
      glow(c, 150, 150, 120, const C3(1, 0.8, 0.3), 0.7);
      rgb(c, const C3(1, 0.85, 0.35));
      for (var i = 0; i < 5; i++) {
        final h = [40.0, 80.0, 120.0, 70.0, 30.0][i];
        c.rectangle(90.0 + i * 26, 150 - h / 2, 14, h);
        c.fill();
      }
    } else {
      person(c, ch.look.body, 150, 520, 460, expr: 'smile', charLook: ch.look, arm: const {-1: 0.1, 1: 0.1});
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PortraitPainter oldDelegate) => true;
}

class CharactersPage extends StatefulWidget {
  const CharactersPage({super.key});
  @override
  State<CharactersPage> createState() => _CharactersPageState();
}

class _CharactersPageState extends State<CharactersPage> {
  CastBook? _book;

  @override
  void initState() {
    super.initState();
    CastStore.load().then((b) {
      if (mounted) setState(() => _book = b);
    });
  }

  Future<void> _edit(GoldenCharacter? ch) async {
    final book = _book!;
    final res = await Navigator.push<_EditResult>(
        context, MaterialPageRoute(builder: (_) => CharacterEditor(original: ch, book: book)));
    if (res == null) return;
    setState(() {
      if (res.delete) {
        book.all.remove(ch);
      } else if (ch == null) {
        book.all.add(res.ch!);
      } else {
        book.all[book.all.indexOf(ch)] = res.ch!;
      }
    });
    await CastStore.save(book);
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    return Scaffold(
      appBar: AppBar(title: const Text('Characters')),
      floatingActionButton: book == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _edit(null), icon: const Icon(Icons.person_add), label: const Text('New character')),
      body: book == null
          ? const Center(child: CircularProgressIndicator())
          : GridView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 220, childAspectRatio: 0.78, crossAxisSpacing: 10, mainAxisSpacing: 10),
              itemCount: book.all.length,
              itemBuilder: (_, i) {
                final ch = book.all[i];
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _edit(ch),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(child: CustomPaint(painter: PortraitPainter(ch))),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
                        child: Row(children: [
                          Expanded(
                              child: Text(ch.name,
                                  style: Theme.of(context).textTheme.titleSmall, overflow: TextOverflow.ellipsis)),
                          if (ch.builtIn) const Icon(Icons.lock, size: 14),
                        ]),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                        child: Text('${ch.enVoice} · ${ch.taVoice}',
                            style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                      ),
                    ]),
                  ),
                );
              },
            ),
    );
  }
}

class _EditResult {
  final GoldenCharacter? ch;
  final bool delete;
  _EditResult(this.ch, {this.delete = false});
}

const _bodies = {
  'malli': 'Girl (braids)',
  'bala': 'Boy',
  'grandma': 'Grandmother',
  'murugan': 'Man (moustache)',
};

const _skins = [
  C3(0.66, 0.45, 0.32), C3(0.55, 0.36, 0.24), C3(0.45, 0.29, 0.19), C3(0.76, 0.56, 0.42),
  C3(0.86, 0.68, 0.55), C3(0.36, 0.23, 0.15),
];
const _hairs = [C3(0.08, 0.06, 0.06), C3(0.25, 0.15, 0.08), C3(0.5, 0.5, 0.5), C3(0.92, 0.92, 0.9), C3(0.45, 0.25, 0.1)];
const _clothes = [
  C3(0.93, 0.68, 0.12), C3(0.98, 0.75, 0.2), C3(0.75, 0.2, 0.15), C3(0.62, 0.1, 0.18), C3(0.85, 0.35, 0.5),
  C3(0.55, 0.25, 0.65), C3(0.2, 0.35, 0.7), C3(0.25, 0.62, 0.3), C3(0.15, 0.5, 0.5), C3(0.45, 0.3, 0.18),
  C3(0.97, 0.97, 0.95), C3(0.25, 0.25, 0.3),
];

class CharacterEditor extends StatefulWidget {
  final GoldenCharacter? original;
  final CastBook book;
  const CharacterEditor({super.key, required this.original, required this.book});
  @override
  State<CharacterEditor> createState() => _CharacterEditorState();
}

class _CharacterEditorState extends State<CharacterEditor> {
  late GoldenCharacter ch;
  late final TextEditingController _name, _sayAs, _style;
  bool get _locked => widget.original?.builtIn == true;

  @override
  void initState() {
    super.initState();
    final o = widget.original;
    ch = o == null
        ? GoldenCharacter(name: '', look: CharLook.malli, expr: 'smile')
        : GoldenCharacter.fromJson(o.toJson());
    _name = TextEditingController(text: ch.name);
    _sayAs = TextEditingController(text: ch.sayAs);
    _style = TextEditingController(text: ch.taStyle);
  }

  @override
  void dispose() {
    _name.dispose();
    _sayAs.dispose();
    _style.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Give the character a name.')));
      return;
    }
    final clash = widget.book.all.any((c) => c != widget.original && c.name.toLowerCase() == name.toLowerCase());
    if (clash) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('There is already a character called "$name".')));
      return;
    }
    ch
      ..name = name
      ..sayAs = _sayAs.text.trim()
      ..taStyle = _style.text.trim();
    Navigator.pop(context, _EditResult(ch));
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Delete ${ch.name}?'),
        content: const Text('Episodes that use this character will need a new one.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.pop(context, _EditResult(null, delete: true));
  }

  Widget _swatches(String label, List<C3> colours, C3 current, void Function(C3) pick) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in colours)
              GestureDetector(
                onTap: _locked ? null : () => setState(() => pick(c)),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Color(int.parse('ff${hexOf(c).substring(1)}', radix: 16)),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: hexOf(c) == hexOf(current) ? Colors.white : Colors.white24,
                        width: hexOf(c) == hexOf(current) ? 3 : 1),
                  ),
                ),
              ),
          ]),
        ]),
      );

  static String _defaultHair(String body) => const {'malli': 'braids', 'bala': 'spiky', 'murugan': 'balding'}[body] ?? '';

  Widget _choices(String label, Map<String, String> options, String current, void Function(String) pick) {
    if (options.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final e in options.entries)
            ChoiceChip(
              label: Text(e.value),
              selected: current == e.key,
              onSelected: (_) => setState(() => pick(e.key)),
            ),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPerson = ch.kind == 'person' && ch.look.creature == null;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.original == null ? 'New character' : ch.name),
        actions: [
          if (widget.original != null && !_locked)
            IconButton(icon: const Icon(Icons.delete_outline), onPressed: _delete, tooltip: 'Delete'),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(width: 200, height: 220, child: CustomPaint(painter: PortraitPainter(ch))),
          ),
        ),
        if (_locked)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text('Approved character: locked, so the face and voice stay exactly the same in every episode.',
                textAlign: TextAlign.center),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          enabled: !_locked,
          decoration: const InputDecoration(labelText: 'Name (as written in the script)'),
        ),
        const SizedBox(height: 12),
        if (!_locked) ...[
          const Text('Type'),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final e in _bodies.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: isPerson && ch.look.body == e.key,
                onSelected: (_) => setState(() {
                  ch.kind = 'person';
                  final b = CharLook.preset(e.key);
                  // Keep the chosen colours on the new body.
                  ch.look = recolour(b, skin: ch.look.skin);
                }),
              ),
            ChoiceChip(
                label: const Text('Crow'),
                selected: ch.kind == 'crow',
                onSelected: (_) => setState(() => ch.kind = 'crow')),
            ChoiceChip(
                label: const Text('Voice only (narrator, spirit)'),
                selected: ch.kind == 'voice',
                onSelected: (_) => setState(() => ch.kind = 'voice')),
          ]),
        ],
        if (ch.kind == 'person' && ch.look.creature != null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('An alien, bird, animal or spirit made from your script. To make it again, delete it here and open the episode.'),
          ),
        if (isPerson && !_locked) ...[
          _swatches('Skin', _skins, ch.look.skin, (c) => ch.look = recolour(ch.look, skin: c)),
          _swatches('Hair', _hairs, ch.look.hair, (c) => ch.look = recolour(ch.look, hair: c)),
          _swatches('Top', _clothes, ch.look.top, (c) => ch.look = recolour(ch.look, top: c)),
          _swatches('Bottom', _clothes, ch.look.bottom, (c) => ch.look = recolour(ch.look, bottom: c)),
          _swatches('Trim / scarf', _clothes, ch.look.accent, (c) => ch.look = recolour(ch.look, accent: c)),
          _choices('Hair', {
            if (ch.look.body == 'malli') ...{'braids': 'Two braids', 'ponytail': 'Ponytail', 'bob': 'Short bob', 'buns': 'Two buns'},
            if (ch.look.body == 'bala') ...{'spiky': 'Spiky', 'neat': 'Neat'},
            if (ch.look.body == 'murugan') ...{'balding': 'Balding', 'full': 'Full hair'},
          }, ch.look.hairStyle.isEmpty ? _defaultHair(ch.look.body) : ch.look.hairStyle,
              (v) => ch.look = recolour(ch.look, hairStyle: v)),
          _choices('Face', const {'round': 'Round', 'oval': 'Oval', 'wide': 'Wide'}, ch.look.faceShape,
              (v) => ch.look = recolour(ch.look, faceShape: v)),
          _choices('Eyes', const {'normal': 'Normal', 'big': 'Big', 'small': 'Small', 'almond': 'Almond'},
              ch.look.eyes, (v) => ch.look = recolour(ch.look, eyes: v)),
          _choices('Eyebrows', const {'normal': 'Normal', 'thick': 'Thick'}, ch.look.brows,
              (v) => ch.look = recolour(ch.look, brows: v)),
          if (ch.look.body == 'malli')
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Jasmine flowers in the hair'),
                value: ch.look.flower,
                onChanged: (v) => setState(() => ch.look = recolour(ch.look, flower: v))),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Earrings'),
              value: ch.look.earrings,
              onChanged: (v) => setState(() => ch.look = recolour(ch.look, earrings: v))),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Dimples'),
              value: ch.look.dimples,
              onChanged: (v) => setState(() => ch.look = recolour(ch.look, dimples: v))),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Glasses'),
              value: ch.look.glasses,
              onChanged: (v) => setState(() => ch.look = recolour(ch.look, glasses: v))),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bindi'),
              value: ch.look.bindi,
              onChanged: (v) => setState(() => ch.look = recolour(ch.look, bindi: v))),
          if (ch.look.body == 'murugan')
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Moustache'),
                value: ch.look.moustache,
                onChanged: (v) => setState(() => ch.look = recolour(ch.look, moustache: v))),
          if (ch.look.body == 'grandma')
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Walking stick'),
                value: ch.look.stick,
                onChanged: (v) => setState(() => ch.look = recolour(ch.look, stick: v))),
          const SizedBox(height: 4),
          DropdownButtonFormField<String>(
            value: ch.expr,
            decoration: const InputDecoration(labelText: 'Usual face when talking'),
            items: const [
              DropdownMenuItem(value: 'smile', child: Text('Smiling')),
              DropdownMenuItem(value: 'surprised', child: Text('Surprised')),
              DropdownMenuItem(value: 'worried', child: Text('Worried')),
              DropdownMenuItem(value: 'angry', child: Text('Angry')),
            ],
            onChanged: (v) => setState(() => ch.expr = v ?? 'smile'),
          ),
        ],
        const Divider(height: 32),
        Text('Voices', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: kokoroVoices.containsKey(ch.enVoice) ? ch.enVoice : 'af_sky',
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'English voice (Kokoro)'),
          items: [
            for (final e in kokoroVoices.entries)
              DropdownMenuItem(value: e.key, child: Text('${e.key} · ${e.value}', overflow: TextOverflow.ellipsis)),
          ],
          onChanged: _locked ? null : (v) => setState(() => ch.enVoice = v ?? ch.enVoice),
        ),
        Row(children: [
          const Text('Speed'),
          Expanded(
            child: Slider(
              value: ch.enSpeed.clamp(0.6, 1.4).toDouble(),
              min: 0.6,
              max: 1.4,
              divisions: 40,
              label: ch.enSpeed.toStringAsFixed(2),
              onChanged: _locked ? null : (v) => setState(() => ch.enSpeed = double.parse(v.toStringAsFixed(2))),
            ),
          ),
          Text(ch.enSpeed.toStringAsFixed(2)),
        ]),
        TextField(
          controller: _sayAs,
          enabled: !_locked,
          decoration: const InputDecoration(
              labelText: 'Name sounds like (English voice)', hintText: 'e.g. Mully for Malli; empty = as written'),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          value: geminiVoices.contains(ch.taVoice) ? ch.taVoice : geminiVoices.first,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Tamil voice (Gemini)'),
          items: [for (final v in geminiVoices) DropdownMenuItem(value: v, child: Text(v))],
          onChanged: _locked ? null : (v) => setState(() => ch.taVoice = v ?? ch.taVoice),
        ),
        TextField(
          controller: _style,
          enabled: !_locked,
          maxLines: 2,
          decoration: const InputDecoration(
              labelText: 'How they speak (for the Tamil voice)', hintText: 'e.g. slow, kind old grandmother'),
        ),
        const SizedBox(height: 20),
        if (!_locked) FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: const Text('Save')),
      ]),
    );
  }
}
