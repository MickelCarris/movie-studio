// Your own Golden Seed episodes: paste the script, see the planned shots,
// then make the film (voices on Kaggle CPU, drawing on the phone).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../golden/cast.dart';
import '../golden/director.dart';
import '../golden/episode.dart';
import '../golden/newcomers.dart';
import '../golden/pictures.dart';
import '../golden/planner.dart';
import '../golden/scenes.dart';
import '../golden/stage.dart' show StageError;
import '../core/app_settings.dart';
import 'characters_page.dart';
import 'director_call.dart';
import 'newcomers_page.dart';
import 'pictures_page.dart';
import 'prop_library.dart';
import 'script_editor.dart';
import 'upload_text.dart';
import 'watch_page.dart';

class SavedEpisode {
  final String id;
  String title, script;
  DateTime updated;
  Set<String> skipped = {}; // new things the user chose to do without
  Directions directed = {}; // lines the Director corrected
  Set<String> checked = {}; // lines the Director has seen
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
            DateTime.tryParse(j['updated'] as String? ?? '') ?? DateTime(2000))
          ..skipped = {for (final x in (j['skipped'] as List?) ?? const []) '$x'}
          ..directed = directionsFromJson(j['directed'])
          ..checked = {for (final x in (j['checked'] as List?) ?? const []) '$x'});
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
        jsonEncode({'id': id, 'title': title, 'script': script, 'updated': updated.toIso8601String(),
          'skipped': skipped.toList(), if (directed.isNotEmpty) 'directed': directionsToJson(directed), if (checked.isNotEmpty) 'checked': checked.toList()}));
    await tmp.rename(f.path);
  }

  Future<void> delete() async {
    final f = File('${(await dir()).path}/$id.json');
    if (await f.exists()) await f.delete();
    await PictureStore.forget(id);
  }
}

const _formatHelp = '''How to write the script:
TITLE: The Deal
CHARACTERS
- Zyn - female alien, green skin, three purple eyes, curious
SCENE 1 - Night. Grandma's kitchen, lamp light.
[Kaakai flies in and lands on the window]
Grandma: Sit down, Malli. I have to tell you about the deal.
Malli: What deal, Grandma?

• CHARACTERS: only needed for new people, animals or aliens. Say what they look like; the app makes
  them and shows you first.
• SCENE line: time + place (forest, kitchen, bedroom, lane, village square, well, Golden Tree,
  Kandasamy's shop, Murugan's house, the tree door, the world inside the tree, outside Malli's house at night…).
• [ … ] = what we see (walks, runs, the crow flies in, leaves fall, the seed glows, the sky eye,
  scratches his head, salutes, hands on her hips, hugs, cries, wakes up, faints, jump for joy,
  Bala gives the murukku to Malli / money / a letter…).
• The app also acts: trips, slips, falls into the mud, hides behind, climbs, chases, steals, throws, argues,
  whispers, tickles, pushes, slaps, dances, digs, snores, stirs the pot, opens the box, it starts to rain,
  the lamp goes out, lightning, red eyes in the dark… Other actions are made with Gemini and shown to you first.
• Mystery and fear: fog rolls in, a shadow moves behind Malli, a dark figure stands in the lane, a hand comes out
  of the tree and grabs Bala, the roots wrap around…, a face appears in the bark, the tree breathes, the door
  creaks open by itself, someone knocks on the door, the lamp flickers, footprints appear, Bala vanishes,
  Malli turns around slowly, her reflection in the mirror smiles, Kaakai's eye glows red. Write "Horror" in the
  SCENE line for the cold look, the heartbeat and the slow camera through the whole scene.
• Write naturally: "she", "his hand", "the copy" and "both girls" are understood. A look-alike needs one line under
  CHARACTERS: "Copy - female - the tree's copy of Malli" (same drawing, never blinks, no shadow). "Little Girl - a voice
  in the dark" is only heard.
• The Director: with a Gemini key, the whole script is read once and lines the app misunderstood are corrected. You see
  each correction and can undo it. Without internet the app uses its own reading.
• Music: every scene gets music that fits it, and scenes of fear get scary music by themselves. To choose it, write
  [Scary music], [Chase music], [Sad music], [Happy music], [Funny music], [Magic music] or [Music stops] on its own
  line; it plays from there to the end of the scene.
• Anything from your Drawings by its name: [A bullock cart stands by the well], [Bala holds the clay water pot].
• Actions you taught the app (Drawings → Action): [Bala waves at Malli], [Murugan shrugs].
• Suspense (like a dark anime): write STYLE: dark under the title, or "Dark style." in one SCENE line. Or for one
  line: Malli (thinks): … = lips closed, slow push; Bala (coldly, half shadow): …; Bala (red light): …;
  [Close-up of Malli's eyes].
• Name: line = who speaks. Names must match Characters (Narrator and Tree included).''';

/// What to make from an opened episode: the whole film, or a vertical Short of some shots.
class FilmRequest {
  final Episode episode;
  final bool short;
  final bool tamil; // Tamil voices and subtitles (Gemini), same pictures
  final bool all; // both films, thumbnails and the YouTube text
  final String script; // for the YouTube text
  final bool both; // the English film, then the Tamil film, one after the other
  const FilmRequest(this.episode, {this.short = false, this.tamil = false, this.both = false, this.all = false, this.script = ''});
}

/// Opens an episode; pops with a [FilmRequest] when the user taps Make.
class EpisodePage extends StatefulWidget {
  final SavedEpisode ep;
  const EpisodePage({super.key, required this.ep});
  @override
  State<EpisodePage> createState() => _EpisodePageState();
}

class _EpisodePageState extends State<EpisodePage> {
  late final TextEditingController _title = TextEditingController(text: widget.ep.title);
  late final TextEditingController _script = TextEditingController(text: widget.ep.script);
  final _scriptFocus = FocusNode();
  PlanResult? _plan;
  Timeline? _rough;
  PictureStore? _store;
  Map<String, String> _told = const {};
  (int, int) _pictures = (0, 0); // chosen, possible
  bool _planning = false, _directing = false;
  String? _directorNote;
  List<Need> _needs = const []; // new in the script, not approved or skipped yet
  int? _shortFrom, _shortTo; // shots of the Short (inclusive)

  @override
  void dispose() {
    _title.dispose();
    _script.dispose();
    _scriptFocus.dispose();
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
      await GestureLibrary.load();
      final drawn = planEpisode(parsed, cast, props: await PropLibrary.load(), directed: widget.ep.directed);
      final store = await PictureStore.load(widget.ep.id), slots = pictureSlots(drawn, parsed.characters);
      final r = PlanResult(withPictures(drawn.episode, slots, store.chosen), drawn.notes,
          newPlaces: drawn.newPlaces, newActions: drawn.newActions, lines: drawn.lines, lineShots: drawn.lineShots);
      _store = store;
      _told = parsed.characters;
      _pictures = (slots.where((s) => store.chosen[s.key] != null).length, slots.length);
      // Rough length: about 0.45 s per word for speech, plus pauses.
      var t = 0.0;
      final planned = <Planned>[];
      for (final s in r.episode.shots) {
        final d = s.talks ? 0.65 + s.line!.split(' ').length * 0.42 + ((s.ex['tail'] as num?) ?? 0) : s.dur!;
        planned.add(Planned(s, t, d, 0, null));
        t += d;
      }
      final needs = await _findNeeds(cast);
      if (!mounted) return;
      setState(() {
        _needs = needs;
        _plan = r;
        _rough = Timeline(planned, t);
      });
    } finally {
      if (mounted) setState(() => _planning = false);
    }
  }

  /// The Director reads the whole script once and corrects what the app got wrong
  /// (only when there are new lines, and only with a Gemini key).
  Future<void> _direct() async {
    final parsed = parseScript(_script.text, title: widget.ep.title), plan = _plan;
    final keys = {for (final (i, t) in actionLines(parsed)) lineKey(i, t)};
    if (plan == null || keys.difference(widget.ep.checked).isEmpty) return;
    if ((await AppSettings.load()).firstGeminiKey.isEmpty) return;
    if (!mounted) return;
    setState(() {
      _planning = true;
      _directing = true;
      _directorNote = null;
    });
    try {
      final d = await directWithGemini(parsed, plan);
      widget.ep
        ..directed = {for (final e in widget.ep.directed.entries) if (keys.contains(e.key)) e.key: e.value, ...d}
        ..checked = keys;
    } catch (e) {
      _directorNote = e is StageError ? e.message : 'The Director could not be reached.';
    } finally {
      if (mounted) setState(() => _directing = false);
    }
    if (mounted) await _planIt();
  }

  Future<List<Need>> _findNeeds(CastBook cast) async => [
        for (final n in findNeeds(parseScript(_script.text), cast, props: await PropLibrary.load(), directed: widget.ep.directed))
          if (n.required || !widget.ep.skipped.contains(n.key)) n
      ];

  /// Shows what is new in the script. True when everything is approved or skipped.
  Future<bool> _approveNew() async {
    final res = await Navigator.push<NewcomersResult>(
        context, MaterialPageRoute(builder: (_) => NewcomersPage(needs: _needs)));
    if (!mounted) return false;
    if (res != null) {
      widget.ep.skipped.addAll(res.skipped);
      var t = _script.text;
      for (final e in res.rename.entries) {
        t = t.replaceAll(RegExp('\\b${RegExp.escape(e.key)}\\b'), e.value);
      }
      if (t != _script.text) _script.text = t;
    }
    await _planIt(); // also when they left early: what was approved is saved
    return res != null && _needs.isEmpty;
  }

  /// Pictures from Gemini as the look of the film.
  Future<void> _choosePictures() async {
    if (_plan == null) await _planIt();
    final plan = _plan, store = _store;
    if (!mounted || plan == null || store == null || plan.episode.shots.isEmpty) return;
    await Navigator.push<void>(context, MaterialPageRoute(builder: (_) => PicturesPage(plan: plan, store: store, told: _told)));
    if (mounted) await _planIt();
  }

  /// Plays the planned film without voices; a wrong picture can be put right.
  Future<void> _watch() async {
    if (_plan == null) await _planIt();
    if (mounted) await _direct();
    var plan = _plan;
    while (mounted && plan != null && plan.episode.shots.isNotEmpty) {
      final a = await Navigator.push<WatchAnswer>(context, MaterialPageRoute(builder: (_) => WatchPage(plan: plan!)));
      if (a == null || !mounted) return;
      if (!a.redo) {
        final i = _script.text.toLowerCase().indexOf(a.line.toLowerCase());
        // a long line is acted in pieces: then its first words are enough to find it
        final j = i >= 0 ? i : _script.text.toLowerCase().indexOf(a.line.toLowerCase().split(' ').take(2).join(' '));
        if (j >= 0) {
          final end = _script.text.indexOf('\n', j);
          _script.selection = TextSelection(baseOffset: j, extentOffset: end < 0 ? _script.text.length : end);
          _scriptFocus.requestFocus();
        }
        return;
      }
      await Navigator.push<NewcomersResult>(
          context, MaterialPageRoute(builder: (_) => NewcomersPage(needs: [Need(NeedKind.action, a.line.toLowerCase(), a.line)])));
      if (!mounted) return;
      await _planIt();
      plan = _plan;
    }
  }

  /// The one button: check, approve what is new, then make everything.
  Future<void> _makeAll() async {
    await _planIt();
    if (!mounted) return;
    await _direct();
    if (!mounted) return;
    if (_needs.isNotEmpty && !await _approveNew()) return;
    final plan = _plan;
    if (!mounted || plan == null) return;
    if (plan.episode.shots.isEmpty || plan.episode.check().isNotEmpty) return; // the red cards say why
    await _save();
    if (mounted) Navigator.pop(context, FilmRequest(plan.episode, all: true, script: _script.text));
  }

  Widget _shortPicker(String label, int? value, void Function(int?) set, Episode ep) => DropdownButtonFormField<int>(
        value: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (var i = 0; i < ep.shots.length; i++)
            DropdownMenuItem(
                value: i,
                child: Text('${i + 1}. ${ep.shots[i].talks ? '${ep.shots[i].speaker}: ${ep.shots[i].line}' : describeShot(ep.shots[i])}',
                    overflow: TextOverflow.ellipsis)),
        ],
        onChanged: set,
      );

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    final canMake = plan != null && plan.episode.shots.isNotEmpty && plan.episode.check().isEmpty && !_needs.any((n) => n.required);
    return PopScope(
      onPopInvokedWithResult: (_, __) => _save(),
      child: Scaffold(
        appBar: AppBar(title: const Text('Episode')),
        body: ListView(padding: const EdgeInsets.all(12), children: [
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title')),
          const SizedBox(height: 12),
          TextField(
            controller: _script,
            focusNode: _scriptFocus,
            minLines: 10,
            maxLines: 30,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              labelText: 'Script (English)',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
            onChanged: (_) {
              // the button wakes up with the first letter; an old plan no longer fits
              setState(() => _plan = null);
            },
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('How to write the script'),
            children: [SelectableText(_formatHelp)],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _planning
                  ? null
                  : () async {
                      final cast = await CastStore.load();
                      final last = (await SavedEpisode.all()).where((e) => e.id != widget.ep.id && e.script.contains('SCENE')).firstOrNull;
                      if (!context.mounted) return;
                      final t = await Navigator.push<String>(
                          context,
                          MaterialPageRoute(
                              builder: (_) => ScriptChangePage(
                                  script: _script.text,
                                  rules: _formatHelp,
                                  cast: [for (final c in cast.all) c.taStyle.isEmpty ? c.name : '${c.name} (${c.taStyle})'].join('; '),
                                  before: last == null ? '' : last.script.substring(0, last.script.length.clamp(0, 6000)))));
                      if (t != null && mounted) {
                        setState(() {
                          _script.text = t;
                          final title = parseScript(t, title: '').title;
                          if (_title.text == 'New episode' && title.isNotEmpty) _title.text = title;
                          _plan = null;
                        });
                        await _save();
                      }
                    },
              icon: const Icon(Icons.auto_fix_high),
              label: Text(_script.text.trim().isEmpty ? 'Write from an idea' : 'Change with words'),
            ),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            onPressed: _planning || _script.text.trim().isEmpty ? null : _makeAll,
            icon: const Icon(Icons.auto_awesome),
            label: Text(_directing ? 'The Director checks every line…' : _planning ? 'Reading the script…' : 'Make everything'),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text('English and Tamil films, a Short of each, thumbnails and the YouTube text. Anything new in the script is shown to you first.',
                textAlign: TextAlign.center),
          ),
          FilledButton.tonalIcon(
            onPressed: _planning || _script.text.trim().isEmpty ? null : _watch,
            icon: const Icon(Icons.play_circle_outline),
            label: const Text('Watch first (no voices)'),
          ),
          const SizedBox(height: 6),
          FilledButton.tonalIcon(
            onPressed: _planning || _script.text.trim().isEmpty ? null : _choosePictures,
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(_plan == null || _pictures.$1 == 0 ? 'Use Gemini pictures (they move and speak)' : 'Gemini pictures: ${_pictures.$1} of ${_pictures.$2}'),
          ),
          const SizedBox(height: 6),
          OutlinedButton.icon(
            onPressed: _planning ? null : _planIt,
            icon: const Icon(Icons.movie_filter),
            label: const Text('Only plan the shots'),
          ),
          if (plan != null) ...[
            const SizedBox(height: 12),
            // things that stop the film (red) and things worth fixing first (amber)
            for (final p in plan.episode.check())
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(padding: const EdgeInsets.all(10), child: Text(p)),
              ),
            if (_directorNote != null)
              Card(child: Padding(padding: const EdgeInsets.all(10), child: Text('The Director did not check this script: $_directorNote The film can still be made with the app\'s own reading.'))),
            if (widget.ep.directed.isNotEmpty)
              Card(
                child: ExpansionTile(
                  leading: const Icon(Icons.theaters),
                  title: Text('The Director corrected ${widget.ep.directed.length} ${widget.ep.directed.length == 1 ? 'line' : 'lines'}'),
                  children: [
                    for (final e in widget.ep.directed.entries.toList())
                      ListTile(
                        dense: true,
                        title: Text(e.key.substring(e.key.indexOf('|') + 1)),
                        subtitle: Text([for (final b in e.value) b.stage != null ? 'acted by ${b.who.join(' and ')}' : b.line].join(' → ')),
                        trailing: IconButton(
                            tooltip: 'Use the app\'s own reading',
                            icon: const Icon(Icons.undo),
                            onPressed: () {
                              widget.ep.directed.remove(e.key);
                              _planIt();
                            }),
                      ),
                  ],
                ),
              ),
            if (_needs.isNotEmpty)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.fiber_new),
                  title: Text('${_needs.length} new in this script'),
                  subtitle: Text(_needs.map((n) => n.name).join(', ')),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _approveNew,
                ),
              ),
            if (plan.notes.isNotEmpty)
              Text('Script check (${plan.notes.length})', style: Theme.of(context).textTheme.titleSmall),
            for (final p in plan.notes)
              Card(
                color: Colors.amber.shade100,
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
                      if (context.mounted) Navigator.pop(context, FilmRequest(plan.episode));
                    }
                  : null,
              icon: const Icon(Icons.play_circle),
              label: const Text('Make this film (voices on Kaggle CPU)'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: canMake
                  ? () async {
                      await _save();
                      if (context.mounted) Navigator.pop(context, FilmRequest(plan.episode, tamil: true));
                    }
                  : null,
              icon: const Icon(Icons.translate),
              label: const Text('Make the Tamil film (Gemini voices)'),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: canMake
                  ? () async {
                      await _save();
                      if (context.mounted) Navigator.pop(context, FilmRequest(plan.episode, both: true));
                    }
                  : null,
              icon: const Icon(Icons.done_all),
              label: const Text('Make both: English, then Tamil'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => UploadTextPage(title: _title.text, script: _script.text))),
              icon: const Icon(Icons.description_outlined),
              label: const Text('YouTube titles, description and tags'),
            ),
            const Divider(height: 32),
            Text('Make a Short (vertical, 15-60 s)', style: Theme.of(context).textTheme.titleMedium),
            const Text('Choose the most shocking or funny moment. End on a question so viewers '
                'want the full episode.'),
            _shortPicker('Starts at', _shortFrom, (v) => setState(() => _shortFrom = v), plan.episode),
            _shortPicker('Ends at', _shortTo, (v) => setState(() => _shortTo = v), plan.episode),
            Builder(builder: (context) {
              final a = _shortFrom, b = _shortTo, tl = _rough;
              if (a == null || b == null || tl == null) return const SizedBox.shrink();
              if (b < a) return const Text('The end must come after the start.');
              final secs = tl.shots[b].t0 + tl.shots[b].d - tl.shots[a].t0;
              final ok = secs >= 15 && secs <= 60;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('About ${secs.round()} s${ok ? '' : ' (a Short must be 15-60 s)'}',
                    style: TextStyle(color: ok ? null : Theme.of(context).colorScheme.error)),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  onPressed: canMake && ok
                      ? () async {
                          await _save();
                          if (context.mounted) {
                            Navigator.pop(context, FilmRequest(cutForShort(plan.episode, a, b), short: true));
                          }
                        }
                      : null,
                  icon: const Icon(Icons.smartphone),
                  label: const Text('Make this Short'),
                ),
              ]);
            }),
          ],
        ]),
      ),
    );
  }
}

class EpisodesList extends StatefulWidget {
  final void Function(FilmRequest r) onMake;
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
    final r = await Navigator.push<FilmRequest>(context, MaterialPageRoute(builder: (_) => EpisodePage(ep: e)));
    await _load();
    if (r != null && !widget.busy) widget.onMake(r);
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
