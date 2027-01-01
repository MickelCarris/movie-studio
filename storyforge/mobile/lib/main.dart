// StoryForge AI -- everything runs inside this app. No Termux, no backend
// server: scene planning, voice, the Kaggle free-GPU render, music and the
// final FFmpeg assembly all happen on the phone (Kaggle's GPU does the video
// generation itself, as before).
import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/app_settings.dart';
import 'core/film.dart';
import 'core/kaggle.dart';
import 'core/kaggle_voices.dart';
import 'core/language_copy.dart';
import 'core/sarvam_voices.dart';
import 'core/lipsync.dart';
import 'core/music.dart';
import 'core/pipeline.dart';
import 'core/project_store.dart';
import 'core/screenplay.dart';
import 'core/script_writer.dart';
import 'core/voice.dart';
import 'golden_ui/deep_maker.dart';
import 'golden_ui/studio_page.dart';
import 'recover_page.dart';
import 'script_page.dart';
import 'settings_page.dart';

const _ytAudioLibrary = 'https://studio.youtube.com/channel/UC/music';

void main() {
  DeepMaker.install(); // pictures get depth, also those chosen earlier
  runApp(const StoryForgeApp());
}

class StoryForgeApp extends StatelessWidget {
  const StoryForgeApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Golden Seed',
        theme: ThemeData(
          colorSchemeSeed: const Color(0xFF6C3CE1),
          useMaterial3: true,
          brightness: Brightness.dark,
        ),
        home: const RootTabs(),
      );
}

/// Two tabs: the Kaggle films (unchanged) and Golden Seed films made on the
/// phone without Kaggle.
class RootTabs extends StatefulWidget {
  const RootTabs({super.key});
  @override
  State<RootTabs> createState() => _RootTabsState();
}

class _RootTabsState extends State<RootTabs> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _tab, children: const [HomePage(), GoldenStudioPage()]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.cloud_outlined), label: 'With Kaggle'),
            NavigationDestination(icon: Icon(Icons.phone_android), label: 'Without Kaggle'),
          ],
        ),
      );
}

/// Picks up Kaggle renders that finished while the app was closed: checks
/// every project with a render in progress and imports its clips.
Future<List<String>> resumeRenders() async {
  final notes = <String>[];
  final settings = await AppSettings.load();
  if (!settings.hasKaggle) return notes;
  final kaggle = Kaggle(settings.kaggleUsername!, settings.kaggleKey!);
  for (final p in await ProjectStore.list()) {
    try {
      final data = await ProjectStore.load(p.id);
      final ref = data['kaggle_kernel_ref'] as String?;
      final state = data['kaggle_state'];
      if (ref != null && data['kaggle_fetched'] != true &&
          (state == 'queued' || state == 'running' || state == 'complete')) {
        final st = await kaggle.status(ref);
        data['kaggle_state'] = st.state;
        if (st.state == 'error' || st.state == 'cancelled') {
          data['kaggle_error'] = st.failureMessage ?? 'The Kaggle render failed.';
        }
        await ProjectStore.save(p.id, data);
        if (st.state == 'complete') {
          final got = await kaggle.fetchClips(ref, p.id);
          final fresh = await ProjectStore.load(p.id);
          fresh['kaggle_fetched'] = true;
          fresh['kaggle_state'] = 'complete';
          await ProjectStore.save(p.id, fresh);
          notes.add('${p.title}: ${got.length} clips arrived from Kaggle');
          final next = await afterClipsArrived(p.id, got);
          if (next != null) notes.add('${p.title}: $next');
        }
      }
      notes.addAll(await continueJobs(p.id, p.title));
    } catch (_) {
      // Network hiccup: tried again next time.
    }
  }
  return notes;
}

// ─────────────────────────────────────────────────────────────────────────────
// Home
// ─────────────────────────────────────────────────────────────────────────────

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  List<ProjectSummary> _projects = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _resume();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _resume();
  }

  Future<void> _resume() async {
    final notes = await resumeRenders();
    if (!mounted) return;
    if (notes.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('🎬 ${notes.join('\n')}')));
    }
    await _load();
  }

  Future<void> _load() async {
    final list = await ProjectStore.list();
    if (!mounted) return;
    setState(() {
      _projects = list;
      _loading = false;
    });
  }

  Future<void> _newProject() async {
    final pid = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const CreateProjectPage()),
    );
    await _load();
    if (pid != null && mounted) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => ProjectPage(pid: pid)));
      await _load();
    }
  }

  Future<void> _delete(ProjectSummary p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete film?'),
        content: Text('"${p.title}" and all its clips, voices and video will be '
            'deleted from this phone. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      await ProjectStore.delete(p.id);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Golden Seed 🎬'),
          actions: [
            IconButton(
              icon: const Icon(Icons.cloud_download_outlined),
              tooltip: 'Recover films from Kaggle',
              onPressed: () async {
                final pid = await Navigator.push<String>(
                    context, MaterialPageRoute(builder: (_) => const RecoverPage()));
                if (pid == null || !mounted) return;
                await _load();
                await Navigator.push(context, MaterialPageRoute(builder: (_) => ProjectPage(pid: pid)));
                await _load();
              },
            ),
            IconButton(
              icon: const Icon(Icons.settings),
              tooltip: 'Settings (Kaggle account, voice)',
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const SettingsPage())),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _projects.isEmpty
                ? Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.movie_creation_outlined, size: 72),
                      const SizedBox(height: 16),
                      const Text('No films yet', style: TextStyle(fontSize: 18)),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: _newProject,
                        icon: const Icon(Icons.add),
                        label: const Text('Create your first film'),
                      ),
                    ]),
                  )
                : RefreshIndicator(
                    onRefresh: _resume,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: _projects.length,
                      itemBuilder: (ctx, i) {
                        final p = _projects[i];
                        final rendering = p.renderState == 'queued' || p.renderState == 'running';
                        return Card(
                          child: ListTile(
                            leading: Icon(
                              p.hasFinal
                                  ? Icons.check_circle
                                  : rendering
                                      ? Icons.hourglass_top
                                      : Icons.movie_edit,
                              color: p.hasFinal ? Colors.green : null,
                            ),
                            title: Text(p.title),
                            subtitle: Text('${p.scenesTotal} scenes · '
                                '${p.clipsImported} clips · '
                                '${languageLabels[p.language] ?? p.language}'
                                '${rendering ? ' · rendering on Kaggle' : ''}'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => ProjectPage(pid: p.id)),
                            ).then((_) => _load()),
                            onLongPress: () => _delete(p),
                          ),
                        );
                      },
                    ),
                  ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _newProject,
          icon: const Icon(Icons.add),
          label: const Text('New Film'),
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Create
// ─────────────────────────────────────────────────────────────────────────────

class CreateProjectPage extends StatefulWidget {
  const CreateProjectPage({super.key});
  @override
  State<CreateProjectPage> createState() => _CreateProjectPageState();
}

class _CreateProjectPageState extends State<CreateProjectPage> {
  final _title = TextEditingController(text: 'My Film');
  final _story = TextEditingController();
  String _language = 'ta';
  bool _busy = false;
  String _status = '';
  bool _isScript = false;
  bool _isScriptTouched = false;

  @override
  void initState() {
    super.initState();
    // Pasting a finished script ticks "already a script" by itself.
    _story.addListener(() {
      if (_isScriptTouched) return;
      final looks = looksLikeScript(_story.text);
      if (looks != _isScript) setState(() => _isScript = looks);
    });
  }

  Future<void> _create() async {
    if (_story.text.trim().length < 5) {
      setState(() => _status = 'Please enter your story (at least a sentence).');
      return;
    }
    setState(() => _busy = true);
    try {
      final data = await ProjectStore.create(
        title: _title.text.trim().isEmpty ? 'My Film' : _title.text.trim(),
        story: _story.text.trim(),
        language: _language,
      );
      if (_isScript) {
        data['script_mode'] = 'faithful';
        await ProjectStore.save(data['id'] as String, data);
      }
      final pid = data['id'] as String;
      // A quick script straight away, so the film is never empty; then the
      // AI script writer replaces it when it's set up.
      await applyScreenplay(pid, quickScreenplay(data['story'] as String, _language), 'quick');
      final s = await AppSettings.load();
      final aiReady = (s.scriptEngine == 'kaggle' && s.hasKaggle) ||
          (s.scriptEngine == 'gemini' && (s.geminiKey ?? '').isNotEmpty);
      if (aiReady) {
        setState(() => _status = s.scriptEngine == 'gemini'
            ? 'Gemini is writing the script…'
            : 'Starting the AI script writer on Kaggle…');
        try {
          await startScriptWriting(pid);
        } catch (e) {
          // The quick script stays; the project page shows how to retry.
          final d = await ProjectStore.load(pid);
          d['script_error'] = e.toString();
          await ProjectStore.save(pid, d);
        }
      }
      if (mounted) Navigator.pop(context, pid);
    } catch (e) {
      setState(() => _status = 'Error: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('New Film')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(
            controller: _title,
            decoration: const InputDecoration(labelText: 'Film title'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _language,
            decoration: const InputDecoration(labelText: 'Story language'),
            items: languageLabels.entries
                .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
            onChanged: (v) => setState(() => _language = v ?? 'ta'),
          ),
          const SizedBox(height: 12),
          // Grows with the text (no box-inside-a-page scrolling) and keeps
          // the line being typed above the keyboard.
          TextField(
            controller: _story,
            minLines: 8,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            textCapitalization: TextCapitalization.sentences,
            scrollPadding: const EdgeInsets.only(bottom: 160),
            decoration: const InputDecoration(
              labelText: 'Your story',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Write a story, paste a finished script, or write lines like:\n'
            'Steve(Father): Where have you been?\n'
            'அப்பா(தந்தை): எங்கே போனாய்? (கோபமாக)',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _isScript,
            onChanged: (v) => setState(() {
              _isScript = v ?? false;
              _isScriptTouched = true;
            }),
            title: const Text('This is already a script — keep its dialogue'),
            subtitle: const Text('The AI keeps every line and speaker, takes the looks and '
                'scene notes from it, and only translates if needed.'),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _create,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.movie_creation),
            label: const Text('Create & Start'),
          ),
          if (_status.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(_status, style: const TextStyle(color: Colors.orange)),
          ],
        ]),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Project: step by step
// ─────────────────────────────────────────────────────────────────────────────

class ProjectPage extends StatefulWidget {
  final String pid;
  const ProjectPage({super.key, required this.pid});
  @override
  State<ProjectPage> createState() => _ProjectPageState();
}

class _ProjectPageState extends State<ProjectPage> {
  Map<String, dynamic>? _data;
  final Set<int> _clips = {};
  final Set<int> _voiced = {};
  bool _hasFinal = false;
  bool _busy = false;
  String _log = '';
  String? _voiceLang;
  List<PhoneVoice> _phoneVoices = [];
  final SceneVoiceMaker _voiceMaker = SceneVoiceMaker();
  Timer? _poll;
  Timer? _scriptPoll;
  Timer? _musicPoll;
  Timer? _lipPoll;

  String get _pid => widget.pid;
  List<Map> get _scenes => ((_data?['scenes'] as List?) ?? const []).cast<Map>();
  List<Map> get _characters => ((_data?['characters'] as List?) ?? const []).cast<Map>();
  String get _renderState => (_data?['kaggle_state'] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _refresh().then((_) {
      if (_renderState == 'queued' || _renderState == 'running' ||
          (_renderState == 'complete' && _data?['kaggle_fetched'] != true)) {
        _startPolling();
      }
      if (_scriptState == 'writing') _startScriptPolling();
      if (_musicState == 'making') _startMusicPolling();
      if (_lipState == 'making') _startLipPolling();
      final err = _data?['script_error'];
      if (err != null && _log.isEmpty) {
        _setLog('⚠️ AI script writer: $err\nThe quick script is used for now.');
      }
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _scriptPoll?.cancel();
    _musicPoll?.cancel();
    _lipPoll?.cancel();
    _voiceMaker.stop();
    super.dispose();
  }

  Future<void> _refresh() async {
    final d = await ProjectStore.load(_pid);
    final clips = <int>{}, voiced = <int>{};
    for (final s in ((d['scenes'] as List?) ?? const []).cast<Map>()) {
      final n = s['scene_number'] as int;
      if (await (await ProjectStore.clipFile(_pid, n)).exists()) clips.add(n);
      if (s['voice_path'] != null && await (await ProjectStore.voiceFile(_pid, n)).exists()) {
        voiced.add(n);
      }
    }
    final hasFinal = await (await ProjectStore.finalFile(_pid)).exists();
    final lang = _voiceLang ?? (d['voice_language'] ?? d['language'] ?? 'en').toString();
    if (!mounted) return;
    setState(() {
      _data = d;
      _clips
        ..clear()
        ..addAll(clips);
      _voiced
        ..clear()
        ..addAll(voiced);
      _hasFinal = hasFinal;
      _voiceLang = lang;
    });
    if (_phoneVoices.isEmpty) _loadPhoneVoices();
  }

  Future<void> _loadPhoneVoices() async {
    final v = await _voiceMaker.voicesFor(_voiceLang ?? 'en');
    if (mounted) setState(() => _phoneVoices = v);
  }

  void _setLog(String msg, {bool busy = false}) {
    if (!mounted) return;
    setState(() {
      _log = msg;
      _busy = busy;
    });
    // Results and errors also pop up at the bottom, wherever the user is
    // on the page.
    if (!busy && (msg.startsWith('❌') || msg.startsWith('✅') || msg.startsWith('⚠️'))) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 6)));
    }
  }

  /// Something needs a setting first: say so and offer to open Settings.
  Future<void> _needSettings(String title, String text) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Later')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Open Settings')),
        ],
      ),
    );
    if (go == true && mounted) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPage()));
      await _refresh();
    }
  }

  // 1. Script
  bool get _clipsWouldBeLost => _clips.isNotEmpty || _hasFinal;

  Future<bool> _confirmReplace() async {
    if (!_clipsWouldBeLost) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Write a new script?'),
        content: Text('A new script makes new scenes. The ${_clips.length} video clips '
            '${_hasFinal ? 'and the finished film ' : ''}made for the old scenes will be removed '
            'from this film.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Continue')),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _dropOldMedia() async {
    final folder = await ProjectStore.folder(_pid);
    for (final sub in ['clips', 'audio']) {
      final dir = Directory('${folder.path}/$sub');
      if (await dir.exists()) {
        await for (final f in dir.list()) {
          if (f is File) await f.delete();
        }
      }
    }
    final fin = await ProjectStore.finalFile(_pid);
    if (await fin.exists()) await fin.delete();
    final d = await ProjectStore.load(_pid);
    for (final k in ['kaggle_kernel_ref', 'kaggle_state', 'kaggle_fetched', 'kaggle_error', 'kaggle_started_at']) {
      d.remove(k);
    }
    await ProjectStore.save(_pid, d);
  }

  Future<void> _writeScript({bool quick = false}) async {
    if (!await _confirmReplace()) return;
    await _dropOldMedia();
    if (quick) {
      final d = await ProjectStore.load(_pid);
      await applyScreenplay(_pid,
          quickScreenplay((d['story'] ?? '').toString(), (d['language'] ?? 'en').toString()), 'quick');
      _setLog('✅ Quick script made (no AI).');
      await _refresh();
      return;
    }
    final s = await AppSettings.load();
    if (s.scriptEngine == 'gemini' && (s.geminiKey ?? '').trim().isEmpty) {
      await _needSettings('Gemini key needed',
          'The AI script writer uses your free Gemini key. In Settings → AI script writer, '
          'tap "Get a free key", sign in with Google, tap "Create API key" and copy it, '
          'then come back to the app — it fills itself in.');
      return;
    }
    if (s.scriptEngine == 'kaggle' && !s.hasKaggle) {
      await _needSettings('Kaggle account needed',
          'The Kaggle script writer uses your free Kaggle account. Add it once in Settings.');
      return;
    }
    _setLog(s.scriptEngine == 'gemini' ? 'Gemini is writing the script…' : 'Starting the script writer…',
        busy: true);
    try {
      _setLog(await startScriptWriting(_pid));
      await _refresh();
      if (_scriptState == 'writing') _startScriptPolling();
    } catch (e) {
      _setLog('❌ $e');
      await _refresh();
    }
  }

  String get _scriptState => (_data?['script_state'] ?? '').toString();

  void _startScriptPolling() {
    _scriptPoll?.cancel();
    _checkScript();
    _scriptPoll = Timer.periodic(const Duration(seconds: 30), (_) => _checkScript());
  }

  bool _checkingScript = false;
  Future<void> _checkScript() async {
    final ref = _data?['script_kernel_ref'] as String?;
    if (ref == null || _checkingScript) return;
    _checkingScript = true;
    try {
      final sp = await ScriptWriter.checkKaggle(ref);
      if (sp == null) {
        final t = _data?['script_started_at'];
        final m = t is int
            ? DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(t)).inMinutes
            : 0;
        _setLog('✍️ The AI script writer is working on Kaggle · $m min. You can close the app.');
        return;
      }
      _scriptPoll?.cancel();
      await applyScreenplay(_pid, sp, 'kaggle');
      _setLog('✅ The AI script writer finished. Check it with "View / edit script", then make the voice.');
    } on ScriptError catch (e) {
      _scriptPoll?.cancel();
      final d = await ProjectStore.load(_pid);
      d['script_state'] = 'error';
      d['script_error'] = e.message;
      await ProjectStore.save(_pid, d);
      _setLog('❌ $e The quick script is still there; tap "Write script with AI" to try again.');
    } catch (_) {
      // network hiccup: next check
    } finally {
      _checkingScript = false;
      await _refresh();
    }
  }

  Future<void> _openScript() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ScriptPage(pid: _pid)));
    await _refresh();
  }

  Future<void> _editStory() async {
    final ctrl = TextEditingController(text: _data?['story']?.toString() ?? '');
    final text = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Edit story'),
        content: TextField(controller: ctrl, minLines: 6, maxLines: 14),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, ctrl.text),
              child: const Text('Save & rewrite script')),
        ],
      ),
    );
    if (text == null || text.trim().length < 5) return;
    final d = await ProjectStore.load(_pid);
    d['story'] = text.trim();
    await ProjectStore.save(_pid, d);
    await _refresh();
    await _writeScript();
  }

  // 2. Voice
  Future<void> _generateVoice() async {
    final lang = _voiceLang ?? 'en';
    _setLog('Making the voice…', busy: true);
    // Phone voices from now on (AI voices come back with the next film job).
    for (final k in ['kaggle_voices', 'kaggle_voices_count', 'kaggle_voices_error']) {
      _data!.remove(k);
    }
    try {
      final n = await _voiceMaker.voiceProject(_pid, _data!, lang,
          onProgress: (done, total) => _setLog('Making the voice: scene $done/$total…', busy: true));
      _setLog('✅ Voice done for $n scenes. Assemble the film to hear it in the video.');
    } catch (e) {
      _setLog('❌ $e');
    }
    await _refresh();
  }

  /// New AI voices for a film whose video is already made: one Kaggle job
  /// makes the voices (each character as set on the script page) and lip
  /// syncs the clips to them again. The video itself is kept.
  Future<void> _revoice() async {
    final d0 = await ProjectStore.load(_pid);
    final renderRef = d0['kaggle_kernel_ref'] as String?;
    if (renderRef == null || d0['kaggle_fetched'] != true) {
      _setLog('❌ This needs the video clips from Kaggle first (step 3).');
      return;
    }
    final settings = await AppSettings.load();
    if (!settings.hasKaggle) {
      _setLog('❌ Add your Kaggle account first (gear icon).');
      return;
    }
    final english = (_voiceLang ?? d0['voice_language'] ?? d0['language']) == 'en';
    if (!english && (settings.hfToken ?? '').isEmpty) {
      await _needSettings('Hugging Face key needed',
          'AI voices for Tamil and other Indian languages need a free Hugging Face key. '
          'English voices need none. Open Settings → Who speaks the lines.');
      return;
    }
    // Phone voices first: they give the (translated) lines and stay as the backup.
    if (_voiced.length < _scenes.length) await _generateVoice();
    _setLog('Sending the new voices job to Kaggle…', busy: true);
    try {
      // Put the original (not lip-synced) clips back: lips follow the new voices.
      final folder = await ProjectStore.folder(_pid);
      await for (final f in Directory('${folder.path}/clips').list()) {
        final m = RegExp(r'orig_scene_(\d+)\.mp4$').firstMatch(f.path);
        if (f is! File || m == null) continue;
        await f.rename((await ProjectStore.clipFile(_pid, int.parse(m.group(1)!))).path);
      }
      final tts = await buildTtsJob(_pid, settings.hfToken ?? '');
      if (tts == null) throw 'There are no lines to speak.';
      var lip = <Map<String, dynamic>>[];
      // The AI voices are made on Kaggle and lip sync uses them there, so only
      // the scene numbers go up (sending the phone voices made the job too big).
      if (_lipOn) lip = [for (final n in await LipSync.candidates(_pid)) {'scene_number': n}];
      final k = await Kaggle.fromSettings();
      final ref = await k.startRevoice(_pid, renderRef, tts: tts, lipsync: lip);
      final d = await ProjectStore.load(_pid);
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final key in ['lipsynced', 'lipsync_skipped', 'lipsync_error', 'lipsync_errors',
          'kaggle_voices_error', 'lipsync_running_since']) {
        d.remove(key);
      }
      d['kaggle_voices'] = 'making';
      d['kaggle_voices_ref'] = ref;
      d['lipsync_kernel_ref'] = ref;
      d['lipsync_combined'] = true;
      d['lipsync_state'] = 'making';
      d['lipsync_requested'] = lip.isNotEmpty;
      d['lipsync_started_at'] = now;
      d['lipsync_kaggle_state'] = 'queued';
      await ProjectStore.save(_pid, d);
      _setLog('✅ Kaggle is making the new voices${lip.isNotEmpty ? ' and lip syncing to them' : ''}. '
          'The video stays as it is. You can close the app; when it is done, tap Assemble film.');
      await _refresh();
      _startLipPolling();
    } catch (e) {
      _setLog('❌ New voices not started: $e');
    }
  }

  /// A second version of this film in another language (e.g. Tamil for a
  /// second channel): same video, lines translated, then new voices.
  Future<void> _copyLanguage() async {
    final here = (_data?['language'] ?? 'en').toString();
    final dst = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Make a copy in…'),
        children: [
          for (final e in languageLabels.entries)
            if (e.key != here)
              SimpleDialogOption(onPressed: () => Navigator.pop(ctx, e.key), child: Text(e.value)),
        ],
      ),
    );
    if (dst == null) return;
    _setLog('Making the ${languageLabels[dst] ?? dst} copy…', busy: true);
    try {
      final nid = await copyInLanguage(_pid, dst, onProgress: (n) => _setLog(n, busy: true));
      _setLog('✅ Dub made. In it: check the lines (View / edit script), choose Sarvam AI or phone voice '
          'per character, tap "Make dub voices", then Assemble film. This English film stays as it is.');
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => ProjectPage(pid: nid)));
    } catch (e) {
      _setLog('❌ Copy not made: $e');
    }
  }

  /// The AI voices are still in the Kaggle job's output: download them again
  /// (no new Kaggle job, no waiting in the queue).
  /// Sarvam AI: real Tamil (Indian-language) voices, one per character,
  /// made right here on the phone. Then lip sync and assemble as usual.
  /// Dub (Tamil etc.): every line spoken on the phone -- Sarvam AI for the
  /// characters set to it (default), the phone voice for the others. The
  /// English film's video and lip sync stay; no Kaggle.
  Future<void> _makeDub() async {
    _setLog('Making the dub voices…', busy: true);
    try {
      await prepareDub(_pid);
      await _refresh();
      final lang = (_voiceLang ?? _data?['voice_language'] ?? _data?['language'] ?? 'ta').toString();
      await _voiceMaker.voiceProject(_pid, _data!, lang,
          onProgress: (done, total) => _setLog('Phone voices: $done/$total…', busy: true));
      final n = await makeSarvamVoices(_pid, onProgress: (done, total) {
        if (mounted) _setLog('Sarvam AI voices: $done/$total lines…', busy: true);
      });
      _setLog('✅ Dub voices ready${n > 0 ? ' ($n lines by Sarvam AI)' : ''}. Tap Re-assemble (step 5) to hear the film.');
    } catch (e) {
      _setLog('❌ $e');
    }
    await _refresh();
  }

  Future<void> _fetchVoicesAgain() async {
    _setLog('Downloading the AI voices from Kaggle again…', busy: true);
    try {
      final note = await applyKaggleVoices(_pid);
      _setLog(note);
    } catch (e) {
      final d = await ProjectStore.load(_pid);
      d['kaggle_voices'] = 'error';
      d['kaggle_voices_error'] = e.toString();
      await ProjectStore.save(_pid, d);
      _setLog('❌ Could not download the AI voices: $e');
    }
    await _refresh();
  }

  Future<void> _setMusicVolume(double v) async {
    final d = await ProjectStore.load(_pid);
    d['music_volume'] = v;
    await ProjectStore.save(_pid, d);
    await _refresh();
  }

  Future<void> _pickVoice(String? name) async {
    final s = await AppSettings.load();
    final lang = _voiceLang ?? 'en';
    if (name == null) {
      s.voiceByLanguage.remove(lang);
    } else {
      s.voiceByLanguage[lang] = name;
    }
    await s.save();
    setState(() {});
  }

  // 3. Kaggle
  Future<void> _startRender() async {
    if (!(await AppSettings.load()).hasKaggle) {
      await _needSettings('Kaggle account needed',
          'The video is made on your free Kaggle account. Add it once in Settings: '
          'tap "Load kaggle.json" or type your Kaggle username and API key.');
      return;
    }
    // Lip sync and AI music go into the same Kaggle job, so the film waits
    // in Kaggle's queue only once. Lip sync needs the voice: make it first.
    final notes = <String>[];
    var lip = <Map<String, dynamic>>[];
    // AI voices on Kaggle: the phone voices are made first (they give the
    // translated lines and stay as the backup), then sent with the job.
    final settings = await AppSettings.load();
    Map<String, dynamic>? tts;
    if (settings.voiceSource == 'kaggle') {
      final english = (_data?['voice_language'] ?? _voiceLang ?? _data?['language']) == 'en';
      if (!english && (settings.hfToken ?? '').isEmpty) {
        notes.add('⚠️ AI voices need a Hugging Face key (Settings) — using the phone voices.');
      } else {
        if (_voiced.length < _scenes.length) await _generateVoice();
        tts = await buildTtsJob(_pid, settings.hfToken ?? '');
      }
    }
    if (_lipOn) {
      try {
        var talking = await LipSync.voicedTalkingScenes(_pid);
        final speaking = _scenes.where((s) => s['character'] != null).length;
        if (talking.length < speaking) {
          await _generateVoice();
          talking = await LipSync.voicedTalkingScenes(_pid);
        }
        _setLog('Preparing the voices for lip sync…', busy: true);
        lip = tts != null
            ? [for (final n in talking) {'scene_number': n}]
            : await LipSync.voicePayload(_pid, talking);
      } catch (e) {
        notes.add('⚠️ Without lip sync: $e');
        lip = [];
      }
    }
    // AI music already made for this script is kept; otherwise it's made in the same job.
    final music = (_musicMode == 'ai' && _musicState != 'done')
        ? musicTracksFor(_scenes)
        : <Map<String, dynamic>>[];
    _setLog('Sending the film job to Kaggle…', busy: true);
    try {
      final kaggle = await Kaggle.fromSettings();
      final ref = await kaggle.startRender(_pid, (await ProjectStore.load(_pid)),
          lipsync: lip, musicTracks: music, tts: tts);
      final d = await ProjectStore.load(_pid);
      final now = DateTime.now().millisecondsSinceEpoch;
      d['kaggle_kernel_ref'] = ref;
      d['kaggle_started_at'] = now;
      d['kaggle_state'] = 'queued';
      d['kaggle_fetched'] = false;
      d.remove('kaggle_error');
      for (final k in ['lipsync_kernel_ref', 'lipsync_state', 'lipsynced', 'lipsync_skipped',
          'lipsync_error', 'lipsync_errors', 'lipsync_combined', 'lipsync_running_since']) {
        d.remove(k);
      }
      if (lip.isNotEmpty) {
        d['lipsync_kernel_ref'] = ref;
        d['lipsync_combined'] = true;
        d['lipsync_state'] = 'making';
        d['lipsync_started_at'] = now;
        d['lipsync_kaggle_state'] = 'queued';
      }
      if (music.isNotEmpty) {
        d['music_kernel_ref'] = ref;
        d['music_state'] = 'making';
        d['music_started_at'] = now;
        d.remove('music_error');
      }
      if (tts != null) {
        d['kaggle_voices'] = 'making';
        d['kaggle_voices_ref'] = ref;
      } else {
        d.remove('kaggle_voices');
      }
      d.remove('kaggle_voices_error');
      // Nothing left to start separately after the clips arrive.
      d['auto_music_pending'] = false;
      await ProjectStore.save(_pid, d);
      final parts = ['video', if (tts != null) 'AI voices', if (lip.isNotEmpty) 'lip sync',
        if (music.isNotEmpty) 'AI music'];
      _setLog('✅ Kaggle accepted the film job: ${parts.join(' + ')} in one go. '
          'It waits once for a free GPU, then takes about 1–2 hours. You can close '
          'the app — everything is fetched when you open it again.'
          '${notes.isEmpty ? '' : '\n${notes.join('\n')}'}');
      await _refresh();
      _startPolling();
      if (_lipState == 'making') _startLipPolling();
      if (_musicState == 'making') _startMusicPolling();
    } catch (e) {
      _setLog('❌ Render not started: $e');
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _checkRender();
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => _checkRender());
  }

  String _elapsed() {
    final t = _data?['kaggle_started_at'];
    if (t is! int) return '';
    final m = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(t)).inMinutes;
    return m < 60 ? ' · $m min' : ' · ${m ~/ 60} h ${m % 60} min';
  }

  bool _checking = false;
  Future<void> _checkRender({bool manual = false}) async {
    if (_checking) return;
    final ref = _data?['kaggle_kernel_ref'] as String?;
    if (ref == null) return;
    _checking = true;
    try {
      final kaggle = await Kaggle.fromSettings();
      final st = await kaggle.status(ref);
      final d = await ProjectStore.load(_pid);
      d['kaggle_state'] = st.state;
      await ProjectStore.save(_pid, d);
      if (st.state == 'complete') {
        _poll?.cancel();
        if (d['kaggle_fetched'] == true && !manual) {
          await _refresh();
          return;
        }
        _setLog('🎬 Kaggle finished — downloading the clips…', busy: true);
        final got = await kaggle.fetchClips(ref, _pid,
            onProgress: (note) => _setLog(note, busy: true));
        final fresh = await ProjectStore.load(_pid);
        fresh['kaggle_fetched'] = true;
        await ProjectStore.save(_pid, fresh);
        final total = _scenes.length;
        _setLog(got.length >= total
            ? '✅ All $total clips arrived from Kaggle. Now assemble the film.'
            : '⚠️ ${got.length}/$total clips arrived (Kaggle could not render the rest). '
                'Missing scenes become coloured cards, or import your own clip for them below.');
        // Then lip sync and AI music start by themselves.
        final next = await afterClipsArrived(_pid, got);
        if (next != null) _setLog('$_log\n$next');
        await _refresh();
        if (_lipState == 'making') _startLipPolling();
        if (_musicState == 'making') _startMusicPolling();
      } else if (st.state == 'error' || st.state == 'cancelled') {
        _poll?.cancel();
        d['kaggle_error'] = st.failureMessage;
        await ProjectStore.save(_pid, d);
        _setLog('❌ Kaggle render ${st.state == 'error' ? 'failed' : 'was cancelled'}'
            '${st.failureMessage != null ? ': ${st.failureMessage}' : ''}. '
            'Open kaggle.com → Code → the StoryForge notebook → Logs for details, '
            'then press Start render again.');
      } else {
        _setLog(st.state == 'running'
            ? '🎬 Kaggle is rendering${_elapsed()}. You can close the app.'
            : '⏳ Waiting for a free Kaggle GPU${_elapsed()}. You can close the app.');
      }
    } catch (e) {
      if (manual) _setLog('❌ $e');
    } finally {
      _checking = false;
      await _refresh();
    }
  }

  Future<void> _importClip(int n) async {
    final r = await FilePicker.platform.pickFiles(type: FileType.video);
    final path = r?.files.single.path;
    if (path == null) return;
    await File(path).copy((await ProjectStore.clipFile(_pid, n)).path);
    // The user's own clip is not on Kaggle, so it can't be lip synced there.
    final d = await ProjectStore.load(_pid);
    d['kaggle_clips'] = ((d['kaggle_clips'] as List?) ?? const []).where((e) => e != n).toList();
    await ProjectStore.save(_pid, d);
    _setLog('✅ Your clip is now scene $n');
    await _refresh();
  }

  // 4. Music
  Future<void> _pickMusic() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.audio);
    final path = r?.files.single.path;
    if (path == null) return;
    final ext = path.contains('.') ? path.substring(path.lastIndexOf('.')).toLowerCase() : '.mp3';
    final folder = await ProjectStore.folder(_pid);
    await File(path).copy('${folder.path}/assets/background$ext');
    final d = await ProjectStore.load(_pid);
    d['music_path'] = 'assets/background$ext';
    d['music_name'] = path.split('/').last;
    d['music_mode'] = 'file';
    await ProjectStore.save(_pid, d);
    _setLog('✅ Music added: ${d['music_name']}');
    await _refresh();
  }

  Future<void> _removeMusic() async {
    final d = await ProjectStore.load(_pid);
    d.remove('music_path');
    d.remove('music_name');
    d['music_mode'] = 'none';
    await ProjectStore.save(_pid, d);
    _setLog('Music removed');
    await _refresh();
  }

  Future<void> _setMusicMode(String mode) async {
    final d = await ProjectStore.load(_pid);
    d['music_mode'] = mode;
    await ProjectStore.save(_pid, d);
    await _refresh();
  }

  String get _musicState => (_data?['music_state'] ?? '').toString();
  String get _musicMode => (_data?['music_mode'] ??
          (_data?['music_path'] != null ? 'file' : 'ai'))
      .toString();

  Future<void> _makeMusic({bool auto = false}) async {
    if (!auto) _setLog('Sending the music job to Kaggle…', busy: true);
    try {
      await MoodMusic.start(_pid);
      _setLog('🎵 Kaggle is composing music for each mood (about 10–20 minutes). '
          'You can close the app.');
      await _refresh();
      _startMusicPolling();
    } catch (e) {
      _setLog('❌ Music not started: $e');
    }
  }

  void _startMusicPolling() {
    _musicPoll?.cancel();
    _checkMusic();
    _musicPoll = Timer.periodic(const Duration(seconds: 30), (_) => _checkMusic());
  }

  bool _checkingMusic = false;
  Future<void> _checkMusic({bool manual = false}) async {
    if (_checkingMusic) return;
    _checkingMusic = true;
    try {
      final made = await MoodMusic.check(_pid);
      if (made == null) {
        if (manual) _setLog('🎵 Kaggle is still composing the music…');
        return;
      }
      _musicPoll?.cancel();
      _setLog('✅ AI music ready for: ${made.join(', ')}. Assemble the film to hear it.');
    } on MusicError catch (e) {
      _musicPoll?.cancel();
      _setLog('❌ $e');
    } catch (e) {
      if (manual) _setLog('❌ $e');
    } finally {
      _checkingMusic = false;
      await _refresh();
    }
  }

  // Lip sync
  String get _lipState => (_data?['lipsync_state'] ?? '').toString();
  bool get _lipOn => _data?['lipsync_on'] != false;
  /// A dub of an English film (or any non-English film): voices on the phone, no lip sync, no Kaggle voices.
  bool get _isDub => _data?['dub'] == true || (_voiceLang ?? _data?['voice_language'] ?? _data?['language'] ?? 'en') != 'en';

  Future<void> _setLipOn(bool on) async {
    final d = await ProjectStore.load(_pid);
    d['lipsync_on'] = on;
    await ProjectStore.save(_pid, d);
    await _refresh();
  }

  Future<void> _startLipSync() async {
    _setLog('Preparing the voices for lip sync…', busy: true);
    try {
      await LipSync.start(_pid);
      _setLog('👄 Lip sync started on Kaggle (about 1–2 min per talking scene). You can close the app.');
      await _refresh();
      _startLipPolling();
    } catch (e) {
      _setLog('❌ $e');
    }
  }

  void _startLipPolling() {
    _lipPoll?.cancel();
    _checkLip();
    _lipPoll = Timer.periodic(const Duration(seconds: 30), (_) => _checkLip());
  }

  /// Plain words for where the lip sync job is on Kaggle, with minutes.
  String _lipWaitText() {
    final d = _data ?? const {};
    int mins(Object? t) => t is int ? DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(t)).inMinutes : 0;
    final total = mins(d['lipsync_started_at']);
    if (d['lipsync_combined'] == true && d['kaggle_fetched'] != true) {
      return '👄 Part of the film job on Kaggle (step 3) — comes back with the video.';
    }
    switch (d['lipsync_kaggle_state']) {
      case 'running':
        final run = mins(d['lipsync_running_since']);
        return '🟢 Working on Kaggle for $run min (usually 30–50 min). Started $total min ago.';
      case 'queued':
        return '⏳ Waiting for a free Kaggle GPU — $total min so far. It starts by itself.';
      default:
        return '👄 Kaggle is doing the lip sync… ($total min so far)';
    }
  }

  bool _checkingLip = false;
  Future<void> _checkLip({bool manual = false}) async {
    if (_checkingLip) return;
    _checkingLip = true;
    try {
      final r = await LipSync.check(_pid, onProgress: (n) => _setLog('👄 $n', busy: true));
      if (r == null) {
        if (manual) { await _refresh(); _setLog(_lipWaitText()); }
        return;
      }
      _lipPoll?.cancel();
      final (synced, skipped) = r;
      final skippedText = skipped.isEmpty
          ? ''
          : '\nNot lip synced: ${skipped.entries.map((e) => 'scene ${e.key} (${e.value})').join(', ')}.';
      final dv = await ProjectStore.load(_pid);
      final voiceNote = switch (dv['kaggle_voices']) {
        'done' => '🗣 New AI voices for ${dv['kaggle_voices_count']} scenes.\n',
        'error' => '⚠️ AI voices didn\'t work${dv['kaggle_voices_error'] != null ? ': ${dv['kaggle_voices_error']}' : ''} — phone voices kept.\n',
        _ => '',
      };
      if (synced.isEmpty && skipped.isEmpty) {
        _setLog('${voiceNote}Tap Assemble film to hear it.');
      } else if (synced.isEmpty) {
        // Show the end of Kaggle's error for the first failed scene.
        final d = await ProjectStore.load(_pid);
        final errs = (d['lipsync_errors'] as Map?) ?? const {};
        final first = errs.values.isEmpty ? '' : errs.values.first.toString().trim();
        final lastLine = first.split('\n').where((l) => l.trim().isNotEmpty).lastOrNull ?? '';
        _setLog('❌ Lip sync didn\'t work for any scene.$skippedText'
            '${lastLine.isEmpty ? '' : '\nKaggle said: $lastLine'}');
      } else {
        _setLog('$voiceNote✅ Lip sync done for ${synced.length} scenes.$skippedText');
      }
      final next = await afterLipSync(_pid);
      if (next != null) _setLog('$_log\n$next');
      await _refresh();
      if (_musicState == 'making') _startMusicPolling();
    } on LipSyncError catch (e) {
      _lipPoll?.cancel();
      _setLog('❌ $e');
      final next = await afterLipSync(_pid);
      if (next != null) _setLog('$_log\n$next');
      await _refresh();
      if (_musicState == 'making') _startMusicPolling();
    } catch (e) {
      if (manual) _setLog('❌ $e');
    } finally {
      _checkingLip = false;
      await _refresh();
    }
  }

  // 5. Film
  Future<void> _assemble() async {
    _setLog('Putting the film together…', busy: true);
    try {
      final out = await assembleFilm(_pid, onProgress: (n) => _setLog(n, busy: true));
      final mb = (await out.length()) / 1048576;
      _setLog('✅ Film ready (${mb.toStringAsFixed(1)} MB). Tap Share to save or upload it.');
    } catch (e) {
      _setLog('❌ Could not assemble the film:\n$e');
    }
    await _refresh();
  }

  Future<void> _share() async {
    final f = await ProjectStore.finalFile(_pid);
    final folder = await ProjectStore.folder(_pid);
    final srt = File('${folder.path}/subtitles/subtitles.srt');
    await Share.shareXFiles([
      XFile(f.path, mimeType: 'video/mp4'),
      if (await srt.exists()) XFile(srt.path, mimeType: 'text/plain'),
    ], text: _data?['title']?.toString());
  }

  void _ytCheck() {
    final total = _scenes.length;
    final missing = total - _clips.length;
    final warnings = [
      if (missing > 0) '⚠️ $missing of $total scenes have no video clip (coloured cards).',
      if (_voiced.length < total) '⚠️ ${total - _voiced.length} scenes have no voice.',
      '✅ Confirm you own or have permission for all music, images and footage.',
      '✅ Add YouTube\'s disclosure for AI-generated / synthetic content.',
      '✅ Review for violence, dangerous acts, hate, harassment, sexual content, child safety.',
      '✅ Check advertiser-suitability guidelines before monetising.',
      '⚠️ This is not an official YouTube review and cannot guarantee approval or monetisation.',
    ];
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('YouTube checklist'),
        content: SingleChildScrollView(child: Text(warnings.join('\n\n'))),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    }
    final total = _scenes.length;
    final voiced = _voiced.length;
    final clips = _clips.length;
    final rendering = _renderState == 'queued' || _renderState == 'running';
    final chosenVoice = AppSettings.load();

    return Scaffold(
      appBar: AppBar(
        title: Text(d['title']?.toString() ?? 'Film'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _refresh),
          IconButton(
              icon: const Icon(Icons.fact_check), tooltip: 'YouTube check', onPressed: _ytCheck),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Status', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              _StatusRow('Scenes planned', total > 0, '$total scenes'),
              _StatusRow('Voice', voiced >= total && total > 0, '$voiced/$total scenes'),
              if (_renderState.isNotEmpty)
                _StatusRow(
                  'Kaggle render',
                  _renderState == 'complete',
                  switch (_renderState) {
                    'complete' => '✅ Done',
                    'error' => '❌ Failed',
                    'cancelled' => '❌ Cancelled',
                    'running' => '🎬 Rendering…',
                    _ => '⏳ Queued',
                  },
                ),
              _StatusRow('Video clips', clips >= total && total > 0, '$clips/$total clips'),
              _StatusRow('Film ready', _hasFinal, _hasFinal ? 'MP4 ready' : 'Not yet'),
            ]),
          ),
        ),
        if (_log.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.black38,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(children: [
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: SizedBox(
                        width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                Expanded(child: Text(_log, style: const TextStyle(fontSize: 13))),
              ]),
            ),
          ),

        const SizedBox(height: 8),

        _StepCard(
          step: '1',
          title: 'Script',
          subtitle: _scriptState == 'writing'
              ? '✍️ AI script writer is working on Kaggle…'
              : total > 0
                  ? '✅ $total shots${_characters.isNotEmpty ? ' · ${_characters.length} characters' : ''}'
                      ' · ${switch ((d['scene_engine'] ?? '').toString()) {
                          'kaggle' => 'written by AI (Kaggle)',
                          'gemini' => 'written by AI (Gemini)',
                          _ => 'quick script (no AI): your story read as narration — tap '
                              '"Write script with AI" for real dialogue',
                        }}'
                  : 'Turn the story into a screenplay',
          done: total > 0 && _scriptState != 'writing',
          child: Wrap(spacing: 8, runSpacing: 4, children: [
            FilledButton.icon(
              onPressed: (_busy || _scriptState == 'writing') ? null : () => _writeScript(),
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Write script with AI'),
            ),
            if (total > 0)
              OutlinedButton.icon(
                onPressed: _busy ? null : _openScript,
                icon: const Icon(Icons.description),
                label: const Text('View / edit script'),
              ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _editStory,
              icon: const Icon(Icons.edit),
              label: const Text('Edit story'),
            ),
            if (_scriptState == 'writing')
              TextButton(
                onPressed: _busy ? null : _checkScript,
                child: const Text('Check now'),
              ),
            TextButton(
              onPressed: (_busy || _scriptState == 'writing') ? null : () => _writeScript(quick: true),
              child: const Text('Quick script (no AI)'),
            ),
          ]),
        ),

        _StepCard(
          step: '2',
          title: 'Voice',
          subtitle: switch (_data?['kaggle_voices']) {
            'making' => '🗣 AI voices are being made in the film job on Kaggle (phone voices as backup)',
            'done' => '✅ AI voices from Kaggle for ${_data?['kaggle_voices_count']} scenes',
            'sarvam' => '✅ Sarvam AI voices for ${_data?['sarvam_voices']} lines',
            'error' => '⚠️ AI voices didn\'t work${_data?['kaggle_voices_error'] != null ? ': ${_data?['kaggle_voices_error']}' : ''} — phone voices used',
            _ => voiced > 0 ? '✅ $voiced scenes voiced' : 'Spoken by your phone\'s voice — works offline',
          },
          done: voiced >= total && total > 0,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButtonFormField<String>(
              value: _voiceLang,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Voice language'),
              items: languageLabels.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: _busy
                  ? null
                  : (v) {
                      setState(() {
                        _voiceLang = v;
                        _phoneVoices = [];
                      });
                      _loadPhoneVoices();
                    },
            ),
            FutureBuilder<AppSettings>(
              future: chosenVoice,
              builder: (ctx, snap) {
                final chosen = snap.data?.voiceByLanguage[_voiceLang];
                if (_phoneVoices.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'No voice for this language found yet. Open Settings (gear icon on the '
                      'home screen) → Voice to pick an engine that has it.',
                      style: TextStyle(fontSize: 12, color: Colors.orange),
                    ),
                  );
                }
                return DropdownButtonFormField<String?>(
                  value: _phoneVoices.any((v) => v.name == chosen) ? chosen : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Narrator voice'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Automatic')),
                    ..._phoneVoices.map((v) => DropdownMenuItem<String?>(
                        value: v.name,
                        child: Text('${v.name}${v.needsInternet ? ' (needs internet)' : ''}'))),
                  ],
                  onChanged: _busy ? null : _pickVoice,
                );
              },
            ),
            const SizedBox(height: 4),
            const Text(
              'Subtitles stay as written. If the voice language is different, the spoken '
              'words are translated first (needs internet).',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              if (_isDub)
                FilledButton.icon(
                  onPressed: (total == 0 || _busy) ? null : _makeDub,
                  icon: const Icon(Icons.record_voice_over),
                  label: Text(voiced > 0 ? 'Make dub voices again' : 'Make dub voices'),
                )
              else
                FilledButton.icon(
                  onPressed: (total == 0 || _busy) ? null : _generateVoice,
                  icon: const Icon(Icons.record_voice_over),
                  label: Text(voiced > 0 ? 'Re-make phone voice' : 'Make voice'),
                ),
              if (!_isDub && _data?['kaggle_voices_ref'] != null && _data?['kaggle_voices'] != 'making' && _data?['kaggle_voices'] != 'done')
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : _fetchVoicesAgain,
                  icon: const Icon(Icons.download),
                  label: const Text('Get AI voices again'),
                ),
              if (!_isDub)
                OutlinedButton.icon(
                  onPressed: (total == 0 || _busy) ? null : _copyLanguage,
                  icon: const Icon(Icons.translate),
                  label: const Text('Make a Tamil dub'),
                ),
              if (!_isDub && _data?['kaggle_fetched'] == true)
                OutlinedButton.icon(
                  onPressed: (_busy || _data?['kaggle_voices'] == 'making') ? null : _revoice,
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('New AI voices (keeps the video)'),
                ),
            ]),
            if (_isDub)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Dub: uses the English film\'s video, lip sync and music. Each character speaks with '
                  'Sarvam AI or the phone voice: choose on the script page (tap a character → Tamil dub '
                  'voice). Then Re-assemble.',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ),
            if (!_isDub && _data?['kaggle_fetched'] == true)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'Change who sounds like what on the script page (tap a character → AI voice), '
                  'then tap "New AI voices". Kaggle makes the voices and lip syncs again; the video '
                  'is not made again. Then tap Assemble film.',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ),
          ]),
        ),

        _StepCard(
          step: '3',
          title: 'Video on Kaggle (free GPU)',
          subtitle: clips > 0
              ? '✅ $clips/$total clips'
              : 'Video, lip sync and AI music in one Kaggle job (free GPU)',
          done: clips >= total && total > 0,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_isDub)
              const Text('Dubbed version: the video and lip sync come from the English film. Nothing to do '
                  'here; no Kaggle needed.', style: TextStyle(fontSize: 12, color: Colors.grey))
            else ...[
            FilledButton.icon(
              onPressed: (total == 0 || _busy || rendering) ? null : _startRender,
              icon: const Icon(Icons.rocket_launch),
              label: Text(_renderState.isEmpty ? 'Make film on Kaggle' : 'Make film again on Kaggle'),
            ),
            if (_data?['kaggle_kernel_ref'] != null) ...[
              const SizedBox(height: 6),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _checkRender(manual: true),
                icon: const Icon(Icons.download_done),
                label: const Text('Check & fetch clips now'),
              ),
            ],
            const Divider(height: 20),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _lipOn,
              onChanged: _busy ? null : _setLipOn,
              title: const Text('Lip sync talking characters'),
              subtitle: Text(switch (_lipState) {
                'making' => _lipWaitText(),
                'done' => '✅ Lip synced: ${((_data?['lipsynced'] as List?) ?? const []).length} scenes',
                'error' => '❌ ${_data?['lipsync_error'] ?? 'Lip sync failed'}',
                _ => 'Starts by itself after the video. Needs the voice (step 2).',
              }),
            ),
            if (_lipOn)
              Wrap(spacing: 8, children: [
                OutlinedButton.icon(
                  onPressed: (_busy || _lipState == 'making' || _data?['kaggle_fetched'] != true)
                      ? null
                      : _startLipSync,
                  icon: const Icon(Icons.record_voice_over),
                  label: Text(_lipState == 'done' ? 'Lip sync again' : 'Lip sync now'),
                ),
                if (_lipState == 'making')
                  TextButton(onPressed: _busy ? null : () => _checkLip(manual: true), child: const Text('Check now')),
              ]),
            const SizedBox(height: 4),
            const Text(
              'Needs your Kaggle account (gear icon). Kaggle keeps rendering when the app is '
              'closed; the clips are downloaded when you open the app again. '
              'You can also use your own clip for any scene (scene list below).',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
            ],
          ]),
        ),

        _StepCard(
          step: '4',
          title: 'Background music',
          subtitle: switch (_musicMode) {
            'ai' => _musicState == 'making'
                ? (_data?['music_kernel_ref'] == _data?['kaggle_kernel_ref']
                    ? '🎵 Part of the film job on Kaggle (step 3) — comes with the video.'
                    : '🎵 Kaggle is composing music for each mood…')
                : _data?['ai_music'] is Map && (_data!['ai_music'] as Map).isNotEmpty
                    ? '✅ AI music by mood: ${(_data!['ai_music'] as Map).keys.join(', ')}'
                    : 'AI music by mood (made on Kaggle with the video)',
            'file' => d['music_name'] != null ? '✅ Your track: ${d['music_name']}' : 'Your own track',
            _ => 'No music',
          },
          done: (_musicMode == 'ai' && _data?['ai_music'] is Map) ||
              (_musicMode == 'file' && d['music_name'] != null),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'ai', label: Text('AI by mood'), icon: Icon(Icons.auto_awesome)),
                ButtonSegment(value: 'file', label: Text('My track'), icon: Icon(Icons.music_note)),
                ButtonSegment(value: 'none', label: Text('None'), icon: Icon(Icons.music_off)),
              ],
              selected: {_musicMode},
              onSelectionChanged: _busy ? null : (v) => _setMusicMode(v.first),
            ),
            const SizedBox(height: 8),
            if (_musicMode == 'ai') ...[
              Wrap(spacing: 8, runSpacing: 4, children: [
                FilledButton.icon(
                  onPressed: (_busy || total == 0 || _musicState == 'making') ? null : () => _makeMusic(),
                  icon: const Icon(Icons.graphic_eq),
                  label: Text(_data?['ai_music'] is Map ? 'Make new music' : 'Make AI music now'),
                ),
                if (_musicState == 'making')
                  TextButton(
                    onPressed: _busy ? null : () => _checkMusic(manual: true),
                    child: const Text('Check now'),
                  ),
              ]),
              const SizedBox(height: 4),
              const Text(
                'Free on Kaggle (ACE-Step, OK for YouTube monetisation). Starts by itself when the '
                'video clips arrive; or tap the button to make it now.',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
            if (_musicMode == 'file')
              Wrap(spacing: 8, runSpacing: 4, children: [
                OutlinedButton.icon(
                  onPressed: () => launchUrl(Uri.parse(_ytAudioLibrary),
                      mode: LaunchMode.externalApplication),
                  icon: const Icon(Icons.library_music),
                  label: const Text('Free music (YouTube)'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _pickMusic,
                  icon: const Icon(Icons.music_note),
                  label: Text(d['music_name'] != null ? 'Change track' : 'Pick a track'),
                ),
                if (d['music_name'] != null)
                  TextButton(onPressed: _busy ? null : _removeMusic, child: const Text('Remove')),
              ]),
            if (_musicMode != 'none') ...[
              const SizedBox(height: 8),
              Row(children: [
                const Icon(Icons.volume_down, size: 18),
                Expanded(
                  child: Slider(
                    value: ((d['music_volume'] as num?) ?? 0.5).toDouble().clamp(0.0, 1.0),
                    divisions: 10,
                    label: '${(((d['music_volume'] as num?) ?? 0.5) * 100).round()}%',
                    onChanged: _busy ? null : _setMusicVolume,
                  ),
                ),
                const Icon(Icons.volume_up, size: 18),
              ]),
              const Text(
                'Music volume. It dips under the voices by itself. Change it any time, then '
                'tap Assemble film again: no Kaggle needed.',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ]),
        ),

        _StepCard(
          step: '5',
          title: 'Assemble the film',
          subtitle: _hasFinal
              ? '✅ Film ready'
              : clips < total
                  ? '${total - clips} scenes have no clip yet — they become coloured cards'
                  : 'Clips + voice + subtitles + music → MP4',
          done: _hasFinal,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            FilledButton.icon(
              onPressed: (total == 0 || _busy) ? null : _assemble,
              icon: const Icon(Icons.movie),
              label: Text(_hasFinal ? 'Re-assemble' : 'Assemble film'),
            ),
            if (_hasFinal) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _busy ? null : _share,
                icon: const Icon(Icons.share),
                label: const Text('Share / save MP4'),
                style: FilledButton.styleFrom(backgroundColor: Colors.green.shade700),
              ),
            ],
          ]),
        ),

        if (_characters.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Characters', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _characters.map((c) {
              final role = c['role'] != null ? ' (${c['role']})' : '';
              return Chip(label: Text('${c['name']}$role'));
            }).toList(),
          ),
        ],

        if (_scenes.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Scenes', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          ..._scenes.map((s) {
            final n = s['scene_number'] as int;
            final who = s['character'];
            final expr = s['expression'];
            final tag = who != null
                ? '$who${expr != null && expr != 'neutral' ? ' ($expr)' : ''} · '
                : '';
            return Card(
              child: ListTile(
                leading: CircleAvatar(child: Text('$n')),
                title: Text(s['narration']?.toString() ?? '',
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '$tag${s['mood']} · ${s['duration_seconds']}s'
                  '${_voiced.contains(n) ? ' · 🔊' : ''}${_clips.contains(n) ? ' · 🎬' : ''}',
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.video_file_outlined),
                  tooltip: 'Use my own clip for this scene',
                  onPressed: _busy ? null : () => _importClip(n),
                ),
              ),
            );
          }),
        ],
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Widgets
// ─────────────────────────────────────────────────────────────────────────────

class _StatusRow extends StatelessWidget {
  final String label;
  final bool done;
  final String detail;
  const _StatusRow(this.label, this.done, this.detail);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Icon(done ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 16, color: done ? Colors.green : Colors.grey),
          const SizedBox(width: 8),
          Text(label),
          const Spacer(),
          Text(detail, style: TextStyle(fontSize: 12, color: done ? Colors.green : Colors.grey)),
        ]),
      );
}

class _StepCard extends StatelessWidget {
  final String step, title, subtitle;
  final bool done;
  final Widget child;
  const _StepCard({
    required this.step,
    required this.title,
    required this.subtitle,
    required this.done,
    required this.child,
  });
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.symmetric(vertical: 6),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: done ? Colors.green : Theme.of(context).colorScheme.primary,
                child: Text(step, style: const TextStyle(fontSize: 12, color: Colors.white)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            child,
          ]),
        ),
      );
}
