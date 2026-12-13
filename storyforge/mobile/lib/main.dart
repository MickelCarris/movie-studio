import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'backend.dart';
import 'config.dart';
import 'ffmpeg_probe.dart';
import 'local_planner.dart';
import 'local_tts_probe_screen.dart';

const _ytAudioLibrary = 'https://studio.youtube.com/channel/UC/music';

/// Voice choices: value is 'language|gender' (backend VOICE_MAP).
const _voiceOptions = <String, String>{
  'ta|female': 'தமிழ் · Female (Pallavi)',
  'ta|male': 'தமிழ் · Male (Valluvar)',
  'en|female': 'English · Female (Aria)',
  'en|male': 'English · Male (Guy)',
  'hi|female': 'हिन्दी · Female (Swara)',
  'hi|male': 'हिन्दी · Male (Madhur)',
  'ml|female': 'മലയാളം · Female (Sobhana)',
  'ml|male': 'മലയാളം · Male (Midhun)',
  'te|female': 'తెలుగు · Female (Shruti)',
  'te|male': 'తెలుగు · Male (Mohan)',
  'kn|female': 'ಕನ್ನಡ · Female (Sapna)',
  'kn|male': 'ಕನ್ನಡ · Male (Gagan)',
};

void main() => runApp(const StoryForgeApp());

class StoryForgeApp extends StatelessWidget {
  const StoryForgeApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'StoryForge AI',
        theme: ThemeData(
          colorSchemeSeed: const Color(0xFF6C3CE1),
          useMaterial3: true,
          brightness: Brightness.dark,
        ),
        home: const HomePage(),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Home: list projects + create new
// ─────────────────────────────────────────────────────────────────────────────

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  List<dynamic> _projects = [];
  bool _loading = true;
  bool _backendDown = false;
  bool _starting = false;
  String _startNote = '';
  bool _autoStartTriedThisRound = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Coming back from Termux (or anywhere) → check again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _backendDown && !_starting) _load();
  }

  Future<void> _load() async {
    try {
      final r = await http
          .get(Uri.parse('${AppConfig.apiBaseUrl}/api/projects'))
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (r.statusCode == 200) {
        setState(() {
          _projects = jsonDecode(r.body) as List;
          _loading = false;
          _backendDown = false;
        });
        _autoStartTriedThisRound = false; // reset so next drop can auto-start again
        return;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _loading = false;
      _backendDown = true;
    });
    // Don't make the user find and tap a button: try to start it ourselves,
    // once, the first time we notice it's down. The button stays as a manual
    // retry if this doesn't work (e.g. Termux not installed, or it needs a
    // swipe-away first).
    if (!_autoStartTriedThisRound && !_starting) {
      _autoStartTriedThisRound = true;
      _startBackend();
    }
  }

  Future<void> _startBackend() async {
    setState(() {
      _starting = true;
      _startNote = 'Starting the backend…';
    });

    // Try the invisible path first -- Termux's RUN_COMMAND service, with
    // RUN_COMMAND_BACKGROUND, runs the same start_backend.sh without ever
    // bringing Termux's UI to the front. Needs a one-time setting on the
    // phone (scripts/setup_autostart.sh); if that hasn't been done, or this
    // fails for any other reason, fall back to the old visible open.
    await startBackendInBackground();
    var up = await waitForBackend(seconds: 15);

    if (!up) {
      if (!mounted) return;
      setState(() => _startNote = 'Starting the backend…');
      final opened = await openTermux();
      if (!opened) {
        if (!mounted) return;
        setState(() {
          _starting = false;
          _startNote = 'Could not open Termux. Is it installed?';
        });
        return;
      }
      up = await waitForBackend(seconds: 45);
    }

    if (!mounted) return;
    setState(() {
      _starting = false;
      _startNote = up
          ? ''
          : 'Backend still not running. In recent apps, swipe Termux away, then tap Start backend again.';
    });
    if (up) await _load();
  }

  Widget _backendDownView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.power_settings_new, size: 64),
            const SizedBox(height: 12),
            Text(_starting ? 'Starting the backend…' : 'Backend is not running',
                style: const TextStyle(fontSize: 18), textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(
              _starting
                  ? 'Termux is opening for a moment to start it — no action needed.'
                  : 'Automatic start didn\'t work this time. Tap below to retry.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _starting ? null : _startBackend,
              icon: _starting
                  ? const SizedBox(
                      width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.play_arrow),
              label: Text(_starting ? 'Starting…' : 'Start backend'),
            ),
            if (_startNote.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(_startNote, textAlign: TextAlign.center),
            ],
          ]),
        ),
      );

  /// Stage 1 of removing Termux: proves FFmpeg (bundled in the APK, no
  /// Termux, no subprocess) can actually burn subtitles + a title + mix two
  /// audio tracks -- the exact filters the real render pipeline needs.
  /// Independent of every other screen, so it can't break anything that
  /// currently works through Termux.
  Future<void> _runFfmpegProbeDialog(BuildContext context) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(children: [
          CircularProgressIndicator(),
          SizedBox(width: 16),
          Expanded(child: Text('Running FFmpeg on-device (no Termux)…')),
        ]),
      ),
    );
    FfmpegProbeResult result;
    try {
      result = await runFfmpegProbe();
    } catch (e) {
      result = FfmpegProbeResult(false, 'Exception: $e', null);
    }
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pop(); // close progress dialog
    final tailLog = result.log.length > 1200
        ? '…${result.log.substring(result.log.length - 1200)}'
        : result.log;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(result.success
            ? '✅ On-device FFmpeg works'
            : '❌ On-device FFmpeg failed'),
        content: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(result.success
                ? 'Subtitles + title + music mixing all ran with no Termux. '
                  'File: ${result.outputPath}'
                : 'This is the first thing to fix before anything else in the '
                  'no-Termux plan. Log below:'),
            const SizedBox(height: 10),
            Text(tailLog, style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
          ]),
        ),
        actions: [
          if (result.success && result.outputPath != null)
            TextButton(
              onPressed: () {
                Share.shareXFiles([XFile(result.outputPath!)],
                    text: 'StoryForge on-device FFmpeg probe output');
              },
              child: const Text('Share result video'),
            ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// Stage 2 of removing Termux: proves the dialogue-script parser +
  /// character/voice assignment (ported line-for-line from
  /// backend/app/planner.py) runs entirely inside the app, no backend, no
  /// Termux, no network -- using the exact example script you gave earlier,
  /// so you can check the output against what you expect yourself.
  void _runLocalPlannerProbeDialog(BuildContext context) {
    const sample = "Steve(Father): Hey, alex where have you been?\n"
        "Alex(son): That's none of your business dad.(Angrily)";
    final result = parseDialogueScript(sample, 'en');
    final buf = StringBuffer();
    if (result == null) {
      buf.writeln('Parser found no dialogue lines (unexpected for this sample).');
    } else {
      buf.writeln('Characters:');
      for (final c in result.characters) {
        buf.writeln('  ${c.name} (${c.role ?? "no role"}) -- voice ${c.voiceId}, '
            'rate ${c.voiceRate}, pitch ${c.voicePitch}');
      }
      buf.writeln('\nScenes:');
      for (final s in result.scenes) {
        buf.writeln('  #${s.sceneNumber} [${s.character ?? "narration"} '
            '· ${s.expression} · ${s.mood} · ${s.durationSeconds}s]\n'
            '  "${s.narration}"');
      }
    }
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('On-device planner (no Termux, no backend)'),
        content: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Ran entirely in the app on the sample script you gave '
                'earlier. Check this matches what you expect:'),
            const SizedBox(height: 10),
            Text(buf.toString(), style: const TextStyle(fontSize: 12, fontFamily: 'monospace')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _newProject() async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreateProjectPage()),
    );
    if (result == true) _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('StoryForge AI 🎬'),
          actions: [
            IconButton(
              icon: const Icon(Icons.science_outlined),
              tooltip: 'Test on-device FFmpeg (no Termux)',
              onPressed: () => _runFfmpegProbeDialog(context),
            ),
            IconButton(
              icon: const Icon(Icons.record_voice_over_outlined),
              tooltip: 'Test on-device scene/character/voice planner (no Termux, no backend)',
              onPressed: () => _runLocalPlannerProbeDialog(context),
            ),
            IconButton(
              icon: const Icon(Icons.volume_up_outlined),
              tooltip: 'Test on-device voice (Android TTS, no Termux, no backend)',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const LocalTtsProbeScreen()),
              ),
            ),
            IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _backendDown
                ? _backendDownView()
            : _projects.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.movie_creation_outlined, size: 72),
                        const SizedBox(height: 16),
                        const Text('No projects yet',
                            style: TextStyle(fontSize: 18)),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: _newProject,
                          icon: const Icon(Icons.add),
                          label: const Text('Create your first film'),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: _projects.length,
                    itemBuilder: (ctx, i) {
                      final p = _projects[i];
                      final done = p['has_final'] == true;
                      return Card(
                        child: ListTile(
                          leading: Icon(
                            done ? Icons.check_circle : Icons.movie_edit,
                            color: done ? Colors.green : null,
                          ),
                          title: Text(p['title'] ?? 'Untitled'),
                          subtitle: Text(
                            '${p['scenes_total']} scenes · '
                            '${p['clips_imported']} clips · '
                            '${p['language'] == 'ta' ? 'தமிழ்' : 'English'}',
                          ),
                          trailing: done
                              ? const Icon(Icons.download)
                              : const Icon(Icons.chevron_right),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ProjectPage(pid: p['id']),
                            ),
                          ).then((_) => _load()),
                        ),
                      );
                    },
                  ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _newProject,
          icon: const Icon(Icons.add),
          label: const Text('New Film'),
        ),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Create Project
// ─────────────────────────────────────────────────────────────────────────────

class CreateProjectPage extends StatefulWidget {
  const CreateProjectPage({super.key});
  @override
  State<CreateProjectPage> createState() => _CreateProjectPageState();
}

class _CreateProjectPageState extends State<CreateProjectPage> {
  final _title = TextEditingController(text: 'My Film');
  final _story = TextEditingController();
  String _language = 'en';
  String _gender = 'female';
  bool _busy = false;
  String _status = '';

  Future<void> _create() async {
    if (_story.text.trim().length < 5) {
      setState(() => _status = 'Please enter your story (at least a sentence).');
      return;
    }
    setState(() { _busy = true; _status = 'Creating project…'; });
    try {
      final r = await http.post(
        Uri.parse('${AppConfig.apiBaseUrl}/api/projects'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'title': _title.text.trim(),
          'story': _story.text.trim(),
          'language': _language,
          'voice_gender': _gender,
        }),
      );
      if (r.statusCode == 201) {
        if (mounted) Navigator.pop(context, true);
      } else {
        setState(() => _status = 'Error: ${r.body}');
      }
    } catch (e) {
      setState(() => _status = 'Error: $e');
    } finally {
      setState(() => _busy = false);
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
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _language,
                decoration: const InputDecoration(labelText: 'Language'),
                items: const [
                  DropdownMenuItem(value: 'en', child: Text('English')),
                  DropdownMenuItem(value: 'ta', child: Text('தமிழ்')),
                ],
                onChanged: (v) => setState(() => _language = v ?? 'en'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _gender,
                decoration: const InputDecoration(labelText: 'Voice'),
                items: const [
                  DropdownMenuItem(value: 'female', child: Text('Female')),
                  DropdownMenuItem(value: 'male', child: Text('Male')),
                ],
                onChanged: (v) => setState(() => _gender = v ?? 'female'),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          TextField(
            controller: _story,
            minLines: 6,
            maxLines: 20,
            decoration: const InputDecoration(
              labelText: 'Write your story here…',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
              hintText:
                  'Once upon a time, a young girl lived near the harbour. '
                  'Every evening she watched the boats return with the day\'s catch…',
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _busy ? null : _create,
            icon: _busy
                ? const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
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
// Project detail — step-by-step workflow
// ─────────────────────────────────────────────────────────────────────────────

class ProjectPage extends StatefulWidget {
  final String pid;
  const ProjectPage({super.key, required this.pid});
  @override
  State<ProjectPage> createState() => _ProjectPageState();
}

class _ProjectPageState extends State<ProjectPage> {
  Map<String, dynamic>? _status;
  List<dynamic> _scenes = [];
  List<dynamic> _characters = [];
  bool _busy = false;
  String _log = '';
  String _kaggleStatus = ''; // 'queued' | 'running' | 'complete' | 'error' | ''
  bool _polling = false;
  String? _voiceChoice; // 'language|gender'; null = take the project's

  String get _currentVoice {
    final chosen = _voiceChoice;
    if (chosen != null) return chosen;
    final st = _status;
    final key = '${st?['voice_language'] ?? st?['language'] ?? 'en'}|${st?['voice_gender'] ?? 'female'}';
    return _voiceOptions.containsKey(key) ? key : 'en|female';
  }

  @override
  void initState() {
    super.initState();
    _refresh();
    _resumeKaggle();
  }

  /// A render may have been started earlier (app closed since): pick it up.
  Future<void> _resumeKaggle() async {
    try {
      final r = await http.get(Uri.parse(
          '${AppConfig.apiBaseUrl}/api/projects/${widget.pid}/kaggle/status'));
      if (!mounted || r.statusCode != 200) return;
      final d = jsonDecode(r.body);
      final status = d['status'] as String? ?? '';
      if (d['fetched'] == true) return;
      if (status == 'queued' || status == 'running' || status == 'complete') {
        _pollKaggleStatus();
      } else if (status == 'error') {
        setState(() => _kaggleStatus = 'error');
      }
    } catch (_) {}
  }

  static String _fmtElapsed(dynamic secs) {
    if (secs is! num) return '';
    final m = (secs / 60).floor();
    return m < 60 ? ' · $m min' : ' · ${m ~/ 60} h ${m % 60} min';
  }

  Future<void> _refresh() async {
    try {
      final r = await http.get(
          Uri.parse('${AppConfig.apiBaseUrl}/api/projects/${widget.pid}/status'));
      if (r.statusCode == 200 && mounted) {
        final data = jsonDecode(r.body) as Map<String, dynamic>;
        setState(() {
          _status = data;
          _scenes = data['scenes'] as List? ?? _scenes;
          _characters = data['characters'] as List? ?? _characters;
        });
      }
    } catch (_) {}
  }

  Future<void> _splitScenes() async {
    _setLog('Splitting story into scenes…');
    final r = await http.post(
        Uri.parse('${AppConfig.apiBaseUrl}/api/projects/${widget.pid}/scenes'));
    if (r.statusCode == 200) {
      final data = jsonDecode(r.body) as Map<String, dynamic>;
      setState(() => _scenes = data['scenes'] as List);
      _setLog('✅ ${_scenes.length} scenes created (${data['engine']})');
    } else {
      _setLog('Error: ${r.body}');
    }
    await _refresh();
  }

  Future<void> _generateVoice() async {
    if (_busy) return;
    final parts = _currentVoice.split('|');
    _setLog('Generating ${_voiceOptions[_currentVoice]} voice for each scene…', busy: true);
    try {
      final r = await http.post(
          Uri.parse('${AppConfig.apiBaseUrl}/api/projects/${widget.pid}/voice'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'voice': 'auto', 'rate': '+0%', 'pitch': '+0Hz',
            'language': parts[0], 'gender': parts[1],
          }));
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body);
        _setLog('✅ Voice done: ${d['scenes_voiced']}/${d['total']} scenes (${d['voice']})\n'
            'Press Assemble film to put the new voice in the film.', busy: false);
      } else {
        String msg = r.body;
        try {
          msg = (jsonDecode(r.body) as Map)['detail'].toString();
        } catch (_) {}
        _setLog('❌ $msg', busy: false);
      }
    } catch (e) {
      _setLog('Voice error: $e', busy: false);
    }
    await _refresh();
  }

  Future<void> _kaggleStart() async {
    if (_busy) return;
    _setLog('Sending the notebook to Kaggle…', busy: true);
    try {
      final r = await http.post(
        Uri.parse('${AppConfig.apiBaseUrl}/api/projects/${widget.pid}/kaggle/start'),
      );
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body);
        setState(() => _kaggleStatus = 'queued');
        _setLog('✅ Notebook accepted by Kaggle: ${d['kernel_ref']}', busy: false);
        _pollKaggleStatus();
      } else {
        String msg = r.body;
        try {
          msg = (jsonDecode(r.body) as Map)['detail'].toString();
        } catch (_) {}
        setState(() => _kaggleStatus = 'error');
        _setLog('❌ Render not started: $msg', busy: false);
      }
    } catch (e) {
      _setLog('Kaggle start error: $e', busy: false);
    }
  }

  /// Shows the render's progress. The backend watches Kaggle and imports the
  /// clips itself, so this is only a display: closing the app is fine.
  /// Time shown is real time since the render started (from the backend).
  ///
  /// IMPORTANT: this must stay read-only (status checks only). The backend's
  /// own watcher thread (main.py `_start_watcher`) is the one and only thing
  /// that calls kaggle/fetch — it polls Kaggle itself every 60s and imports
  /// clips the moment the kernel completes, even if the app is closed. If
  /// this loop also calls fetch the instant it sees "complete", two fetches
  /// race against the same Kaggle kernel output at once, which is what was
  /// causing clips to sometimes come back missing or the import to fail.
  /// We only step in as a fallback if the backend watcher seems stuck.
  Future<void> _pollKaggleStatus() async {
    if (_polling) return;
    _polling = true;
    int failures = 0;
    int completeStreak = 0;
    bool fallbackFetchTried = false;
    try {
      for (int i = 0; i < 12 * 120 && mounted; i++) {   // up to 12 h
        if (i > 0) await Future.delayed(const Duration(seconds: 30));
        if (!mounted) return;
        try {
          final r = await http.get(Uri.parse(
              '${AppConfig.apiBaseUrl}/api/projects/${widget.pid}/kaggle/status'));
          if (!mounted) return;
          if (r.statusCode != 200) {
            // Show the problem instead of a stale "queued"
            if (++failures >= 3) {
              String msg = r.body;
              try {
                msg = (jsonDecode(r.body) as Map)['detail'].toString();
              } catch (_) {}
              _setLog('⚠️ Kaggle status check failing: $msg', busy: false);
            }
            continue;
          }
          failures = 0;
          final d = jsonDecode(r.body);
          final status = d['status'] as String? ?? 'unknown';
          final elapsed = _fmtElapsed(d['elapsed_seconds']);
          if (d['fetched'] == true) {
            setState(() => _kaggleStatus = 'complete');
            _setLog('✅ Kaggle render done — ${d['clips_imported']} clips imported',
                busy: false);
            await _refresh();
            return;
          } else if (status == 'complete') {
            completeStreak++;
            setState(() => _kaggleStatus = 'complete');
            if (completeStreak <= 2) {
              // Give the backend's own watcher (polls every 60s) a couple of
              // our 30s cycles to import the clips on its own first.
              _setLog('🎬 Kaggle render finished — importing clips…',
                  busy: false);
            } else if (!fallbackFetchTried) {
              // Backend watcher hasn't picked it up after ~60-90s. Fetch
              // ourselves once, as a fallback, not a race.
              fallbackFetchTried = true;
              _setLog('Importing clips myself (backend watcher was slow)…',
                  busy: true);
              await _kaggleFetch();
              return;
            }
          } else if (status == 'error' || status == 'cancelAcknowledged') {
            setState(() => _kaggleStatus = 'error');
            final detail = d['detail'];
            _setLog(detail != null
                ? '❌ $detail'
                : '❌ Kaggle render failed$elapsed. Open kaggle.com → Logs for the reason.',
                busy: false);
            return;
          } else {
            completeStreak = 0;
            setState(() {
              _kaggleStatus = status;
              _log = status == 'running'
                  ? '🎬 Kaggle: rendering$elapsed\nYou can close the app — the phone imports the clips.'
                  : '⏳ Kaggle: waiting for a free GPU$elapsed\nYou can close the app — the phone imports the clips.';
            });
          }
        } catch (_) {
          // network glitch: keep polling
        }
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _kaggleFetch() async {
    _setLog('Fetching rendered clips from Kaggle…', busy: true);
    try {
      final r = await http.post(
        Uri.parse('${AppConfig.apiBaseUrl}/api/projects/${widget.pid}/kaggle/fetch'),
      );
      if (r.statusCode == 200) {
        final d = jsonDecode(r.body);
        final cnt = d['clips_imported'];
        final tot = d['clips_total'];
        _setLog('✅ $cnt/$tot clips imported!', busy: false);
      } else {
        _setLog('Fetch error: ${r.body}', busy: false);
      }
    } catch (e) {
      _setLog('Fetch error: $e', busy: false);
    }
    await _refresh();
  }

  Future<void> _downloadRenderRequest() async {
    _setLog('Downloading render_request.json…');
    final url =
        '${AppConfig.apiBaseUrl}/api/projects/${widget.pid}/render-request';
    final r = await http.get(Uri.parse(url));
    if (r.statusCode == 200) {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/render_request.json');
      await file.writeAsBytes(r.bodyBytes);
      await Share.shareXFiles([XFile(file.path)],
          text: 'Upload this to Kaggle and run the render notebook');
      _setLog('✅ render_request.json downloaded — share to Kaggle');
    } else {
      _setLog('Error: ${r.body}');
    }
  }

  Future<void> _importClip(int sceneNumber) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.video,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return;
    final path = result.files.first.path;
    if (path == null) return;

    _setLog('Importing scene $sceneNumber clip…');
    final req = http.MultipartRequest(
        'POST',
        Uri.parse(
            '${AppConfig.apiBaseUrl}/api/projects/${widget.pid}/clips/import'))
      ..fields['scene_number'] = sceneNumber.toString()
      ..files.add(await http.MultipartFile.fromPath('file', path,
          filename: 'scene_${sceneNumber.toString().padLeft(3, '0')}.mp4'));
    final res = await req.send();
    final body = await res.stream.bytesToString();
    if (res.statusCode == 200) {
      final d = jsonDecode(body);
      _setLog('✅ Clip imported: ${d['clips_imported']}/${d['clips_total']} ready');
    } else {
      _setLog('Import error: $body');
    }
    await _refresh();
  }

  Future<void> _uploadMusic() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return;
    final path = result.files.first.path;
    if (path == null) return;

    _setLog('Uploading background music…');
    final req = http.MultipartRequest(
        'POST',
        Uri.parse(
            '${AppConfig.apiBaseUrl}/api/projects/${widget.pid}/music'))
      ..files.add(await http.MultipartFile.fromPath('file', path));
    final res = await req.send();
    if (res.statusCode == 200) {
      _setLog('✅ Music uploaded');
    } else {
      _setLog('Music upload error');
    }
    await _refresh();
  }

  Future<void> _finalize() async {
    _setLog('Assembling final film…');
    final r = await http.post(
        Uri.parse(
            '${AppConfig.apiBaseUrl}/api/projects/${widget.pid}/finalize'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'add_subtitles': true,
          'resolution': '720p',
          'aspect': '16:9',
        }));
    if (r.statusCode == 200) {
      final d = jsonDecode(r.body);
      _setLog('✅ Film ready! ${d['file_size_mb']} MB — tap Download');
    } else {
      _setLog('Finalize error: ${r.body}');
    }
    await _refresh();
  }

  Future<void> _download() async {
    _setLog('Downloading film…');
    final r = await http.get(
        Uri.parse(
            '${AppConfig.apiBaseUrl}/api/projects/${widget.pid}/download'));
    if (r.statusCode == 200) {
      final dir = await getApplicationDocumentsDirectory();
      final title = _status?['title'] ?? 'film';
      final safe =
          title.replaceAll(RegExp(r'[^\w ]'), '').trim().replaceAll(' ', '_');
      final file = File('${dir.path}/${safe}_storyforge.mp4');
      await file.writeAsBytes(r.bodyBytes);
      await Share.shareXFiles([XFile(file.path)], text: 'Your film: $title');
      _setLog('✅ Film saved — shared!');
    } else {
      _setLog('Download error: ${r.statusCode}');
    }
  }

  Future<void> _ytCheck() async {
    final r = await http.get(Uri.parse(
        '${AppConfig.apiBaseUrl}/api/projects/${widget.pid}/youtube-check'));
    if (r.statusCode == 200) {
      final d = jsonDecode(r.body);
      final warnings = (d['warnings'] as List).join('\n');
      if (mounted) {
        showDialog(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('YouTube Checklist'),
            content: SingleChildScrollView(child: Text(warnings)),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('OK'))
            ],
          ),
        );
      }
    }
  }

  void _setLog(String msg, {bool? busy}) {
    if (!mounted) return;
    setState(() {
      _busy = busy ?? !(msg.startsWith('✅') || msg.toLowerCase().contains('error'));
      _log = msg;
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = _status;
    final title = st?['title'] ?? widget.pid;
    final total = (st?['total_scenes'] as int?) ?? 0;
    final voiced = (st?['scenes_voiced'] as int?) ?? 0;
    final imported = (st?['clips_imported'] as int?) ?? 0;
    final hasFinal = st?['has_final'] == true;
    final ready = st?['ready_to_finalize'] == true;

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _refresh),
          if (hasFinal)
            IconButton(
                icon: const Icon(Icons.fact_check),
                tooltip: 'YouTube check',
                onPressed: _ytCheck),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        // ── Status card ─────────────────────────────────────────────────
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Status', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              _StatusRow('Scenes planned', total > 0, '$total scenes'),
              _StatusRow('Voice generated', voiced >= total && total > 0,
                  '$voiced/$total scenes'),
              if (_kaggleStatus.isNotEmpty)
                _StatusRow(
                  'Kaggle render',
                  _kaggleStatus == 'complete',
                  _kaggleStatus == 'complete'
                      ? '✅ Done'
                      : _kaggleStatus == 'error'
                          ? '❌ Failed'
                          : _kaggleStatus == 'running'
                              ? '🎬 Rendering…'
                              : '⏳ Queued',
                ),
              _StatusRow(
                  'Clips imported', imported >= total && total > 0,
                  '$imported/$total clips'),
              _StatusRow('Film ready', hasFinal, hasFinal ? 'MP4 ready' : 'Not yet'),
            ]),
          ),
        ),
        const SizedBox(height: 8),

        // ── Step 1: Plan scenes ─────────────────────────────────────────
        _StepCard(
          step: '1',
          title: 'Plan scenes with AI',
          subtitle: total > 0 ? '✅ $total scenes planned' : 'Split story into cinematic scenes',
          done: total > 0,
          child: FilledButton.icon(
            onPressed: _busy ? null : _splitScenes,
            icon: const Icon(Icons.auto_awesome),
            label: Text(total > 0 ? 'Re-plan scenes' : 'Plan scenes'),
          ),
        ),

        // ── Step 2: Generate voice ───────────────────────────────────────
        _StepCard(
          step: '2',
          title: 'Generate voice (Edge TTS)',
          subtitle: voiced > 0
              ? '✅ $voiced scenes voiced'
              : 'Free voice — 6 languages, female or male',
          done: voiced >= total && total > 0,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButton<String>(
              value: _currentVoice,
              isExpanded: true,
              items: _voiceOptions.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: _busy ? null : (v) => setState(() => _voiceChoice = v),
            ),
            const Text(
              'Subtitles stay as written. If the voice language is different, '
              'the spoken words are translated (needs internet).',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: (total == 0 || _busy) ? null : _generateVoice,
              icon: const Icon(Icons.record_voice_over),
              label: Text(voiced > 0 ? 'Re-generate voice' : 'Generate voice'),
            ),
          ]),
        ),

        // ── Step 3: Kaggle render ────────────────────────────────────────
        _StepCard(
          step: '3',
          title: 'Render video on Kaggle (free GPU)',
          subtitle: imported > 0
              ? '✅ $imported/$total clips imported'
              : 'CogVideoX-5B → auto-render, no manual steps needed',
          done: imported >= total && total > 0,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FilledButton.icon(
              onPressed: (total == 0 || voiced == 0 || _busy) ? null : _kaggleStart,
              icon: const Icon(Icons.rocket_launch),
              label: const Text('Start Render on Kaggle'),
            ),
            const SizedBox(height: 6),
            if (imported < total && total > 0)
              OutlinedButton.icon(
                onPressed: _busy ? null : _kaggleFetch,
                icon: const Icon(Icons.download_done),
                label: const Text('Check & Fetch completed clips'),
              ),
            const SizedBox(height: 4),
            const Text(
              'Needs ~/.kaggle/kaggle.json on phone.\n'
              'The phone watches the render and imports the clips by itself — you can close the app.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ]),
        ),

        // ── Step 4: Background music ─────────────────────────────────────
        _StepCard(
          step: '4',
          title: 'Add background music (optional)',
          subtitle: 'Free music: download a track from YouTube Audio Library, then upload it',
          done: false,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            OutlinedButton.icon(
              onPressed: () => launchUrl(Uri.parse(_ytAudioLibrary),
                  mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.library_music),
              label: const Text('Open YouTube Audio Library'),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: _busy ? null : _uploadMusic,
              icon: const Icon(Icons.music_note),
              label: const Text('Upload music'),
            ),
          ]),
        ),

        // ── Step 5: Finalize ─────────────────────────────────────────────
        _StepCard(
          step: '5',
          title: 'Assemble final film',
          subtitle: hasFinal
              ? '✅ Film ready to download'
              : ready
                  ? 'All clips ready — merge into MP4'
                  : 'Import all clips first',
          done: hasFinal,
          child: Column(children: [
            FilledButton.icon(
              onPressed: (ready && !_busy) ? _finalize : null,
              icon: const Icon(Icons.movie),
              label: Text(hasFinal ? 'Re-assemble' : 'Assemble film'),
            ),
            if (hasFinal) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _busy ? null : _download,
                icon: const Icon(Icons.download),
                label: const Text('Download & Share MP4'),
                style: FilledButton.styleFrom(
                    backgroundColor: Colors.green.shade700),
              ),
            ],
          ]),
        ),

        // ── Log ──────────────────────────────────────────────────────────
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
                        width: 16, height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                Expanded(child: Text(_log, style: const TextStyle(fontSize: 13))),
              ]),
            ),
          ),

        // ── Characters (dialogue-script stories only) ───────────────────
        if (_characters.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Characters', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _characters.map((c) {
              final role = c['role'] != null ? ' (${c['role']})' : '';
              final voice = (c['voice_id'] ?? '').toString().replaceAll('Neural', '');
              return Chip(label: Text('${c['name']}$role · $voice'));
            }).toList(),
          ),
        ],

        // ── Scene list ───────────────────────────────────────────────────
        if (_scenes.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('Scenes', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          ..._scenes.map((s) {
            final who = s['character'];
            final expr = s['expression'];
            final tag = who != null
                ? '$who${expr != null && expr != 'neutral' ? ' ($expr)' : ''} · '
                : '';
            return Card(
              child: ListTile(
                leading: CircleAvatar(child: Text('${s['scene_number']}')),
                title: Text(s['narration'] ?? '',
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '$tag${s['mood']} · ${s['duration_seconds']}s',
                  style: const TextStyle(fontSize: 11),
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
          Text(detail,
              style: TextStyle(
                  fontSize: 12,
                  color: done ? Colors.green : Colors.grey)),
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
                backgroundColor:
                    done ? Colors.green : Theme.of(context).colorScheme.primary,
                child: Text(step,
                    style: const TextStyle(fontSize: 12, color: Colors.white)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: Theme.of(context).textTheme.titleSmall),
                  Text(subtitle,
                      style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            child,
          ]),
        ),
      );
}
