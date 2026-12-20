// Your own Golden Seed episodes: paste the script, see the planned shots,
// then make the film (voices on Kaggle CPU, drawing on the phone).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../golden/episode.dart';
import '../golden/planner.dart';
import '../golden/scenes.dart';
import 'characters_page.dart';

class SavedEpisode {
  final String id;
  String title, script;
  DateTime updated;
  SavedEpisode(this.id, this.title, this.script, this.updated);

  static Future<Directory> dir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/golden/episodes');
    await d.create(recursive: true);
    return d;
  }

  static Future<List<SavedEpisode>> all() async {
    final out = <SavedEpisode>[];
    for (final f in (await dir()).listSync().whereType<File>().where((f) => f.path.endsWith('.json'))) {
      try {
        final j = jsonDecode(await f.readAsString()) as Map;
        out.add(SavedEpisode(j['id'] as String, j['title'] as String? ?? 'Episode', j['script'] as String? ?? '',
            DateTime.tryParse(j['updated'] as String? ?? '') ?? DateTime(2000)));
      } catch (_) {}
    }
    out.sort((a, b) => b.updated.compareTo(a.updated));
    return out;
  }

  Future<void> save() async {
    updated = DateTime.now();
    final f = File('${(await dir()).path}/$id.json');
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(
        jsonEncode({'id': id, 'title': title, 'script': script, 'updated': updated.toIso8601String()}));
    await tmp.rename(f.path);
  }

  Future<void> delete() async {
    final f = File('${(await dir()).path}/$id.json');
    if (await f.exists()) await f.delete();
  }
}

const _formatHelp = '''How to write the script:
TITLE: The Deal
SCENE 1 - Night. Grandma's kitchen, lamp light.
[Kaakai flies in and lands on the window]
Grandma: Sit down, Malli. I have to tell you about the deal.
Malli: What deal, Grandma?

• SCENE line: time + place (forest, kitchen, bedroom, lane, village square, well, Golden Tree…).
• [ … ] = what we see (walks, runs, the crow flies in, leaves fall, the seed glows, the sky eye…).
• Name: line = who speaks. Names must match Characters (Narrator and Tree included).''';

/// Opens an episode; pops with a planned Episode when the user taps Make.
class EpisodePage extends StatefulWidget {
  final SavedEpisode ep;
  const EpisodePage({super.key, required this.ep});
  @override
  State<EpisodePage> createState() => _EpisodePageState();
}

class _EpisodePageState extends State<EpisodePage> {
  late final TextEditingController _title = TextEditingController(text: widget.ep.title);
  late final TextEditingController _script = TextEditingController(text: widget.ep.script);
  PlanResult? _plan;
  Timeline? _rough;
  bool _planning = false;

  @override
  void dispose() {
    _title.dispose();
    _script.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    widget.ep
      ..title = _title.text.trim().isEmpty ? 'New episode' : _title.text.trim()
      ..script = _script.text;
    await widget.ep.save();
  }

  Future<void> _planIt() async {
    setState(() => _planning = true);
    try {
      await _save();
      final cast = await CastStore.load();
      final parsed = parseScript(_script.text, title: widget.ep.title);
      final r = planEpisode(parsed, cast);
      // Rough length: about 0.45 s per word for speech, plus pauses.
      var t = 0.0;
      final planned = <Planned>[];
      for (final s in r.episode.shots) {
        final d = s.talks ? 0.65 + s.line!.split(' ').length * 0.42 + ((s.ex['tail'] as num?) ?? 0) : s.dur!;
        planned.add(Planned(s, t, d, 0, null));
        t += d;
      }
      setState(() {
        _plan = r;
        _rough = Timeline(planned, t);
      });
    } finally {
      if (mounted) setState(() => _planning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    final problems = plan == null ? const <String>[] : [...plan.notes, ...plan.episode.check()];
    final canMake = plan != null && plan.episode.shots.isNotEmpty && plan.episode.check().isEmpty;
    return PopScope(
      onPopInvokedWithResult: (_, __) => _save(),
      child: Scaffold(
        appBar: AppBar(title: const Text('Episode')),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title')),
          const SizedBox(height: 12),
          TextField(
            controller: _script,
            minLines: 10,
            maxLines: 30,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Script (English)',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (_) {
              if (_plan != null) setState(() => _plan = null);
            },
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('How to write the script'),
            children: [SelectableText(_formatHelp)],
          ),
          FilledButton.icon(
            onPressed: _planning ? null : _planIt,
            icon: const Icon(Icons.movie_filter),
            label: Text(_planning ? 'Planning…' : 'Plan the shots'),
          ),
          if (plan != null) ...[
            const SizedBox(height: 12),
            for (final p in problems)
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(padding: const EdgeInsets.all(10), child: Text(p)),
              ),
            Text(
                '${plan.episode.shots.length} shots · about ${((_rough?.total ?? 0) / 60).toStringAsFixed(1)} min',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            for (final s in plan.episode.shots)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(s.talks ? Icons.record_voice_over : Icons.movie_outlined, size: 20),
                title: Text(describeShot(s)),
                subtitle: s.talks ? Text('${s.speaker}: ${s.line}') : null,
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: canMake
                  ? () async {
                      await _save();
                      if (context.mounted) Navigator.pop(context, plan.episode);
                    }
                  : null,
              icon: const Icon(Icons.play_circle),
              label: const Text('Make this film (voices on Kaggle CPU)'),
            ),
          ],
        ]),
      ),
    );
  }
}

class EpisodesList extends StatefulWidget {
  final void Function(Episode ep) onMake;
  final bool busy;
  const EpisodesList({super.key, required this.onMake, required this.busy});
  @override
  State<EpisodesList> createState() => _EpisodesListState();
}

class _EpisodesListState extends State<EpisodesList> {
  List<SavedEpisode> _eps = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await SavedEpisode.all();
    if (mounted) setState(() => _eps = l);
  }

  Future<void> _open(SavedEpisode e) async {
    final ep = await Navigator.push<Episode>(context, MaterialPageRoute(builder: (_) => EpisodePage(ep: e)));
    await _load();
    if (ep != null && !widget.busy) widget.onMake(ep);
  }

  Future<void> _delete(SavedEpisode e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Delete "${e.title}"?'),
        content: const Text('The script will be deleted from this phone. Films already made stay.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      await e.delete();
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Your episodes', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            const Text('Paste a script, check the planned shots, make the film.'),
            const SizedBox(height: 8),
            for (final e in _eps)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.description_outlined),
                title: Text(e.title),
                subtitle: Text('${e.script.split('\n').where((l) => l.contains(':')).length} lines'),
                onTap: widget.busy ? null : () => _open(e),
                onLongPress: () => _delete(e),
              ),
            FilledButton.tonalIcon(
              onPressed: widget.busy
                  ? null
                  : () => _open(SavedEpisode(DateTime.now().millisecondsSinceEpoch.toString(), 'New episode', '',
                      DateTime.now())),
              icon: const Icon(Icons.add),
              label: const Text('New episode'),
            ),
          ]),
        ),
      );
}
