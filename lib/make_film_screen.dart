/// Make Film guided flow: an 8-step checklist that walks the user from
/// story → cast → scenes → shot list → render → import → assemble → finish.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api_config.dart';
import 'movie_brain/brain_hub.dart';

/// Real project status used to compute each step's done/not-done state.
///
/// Pass to [MakeFilmScreen]. Defaults to all-false (no data yet).
class MakeFilmStatus {
  const MakeFilmStatus({
    this.hasStory = false,
    this.characterCount = 0,
    this.sceneCount = 0,
    this.shotCount = 0,
    this.renderPackageId,
    this.renderPackageCreatedAt,
    this.assetCountAfterPackage = 0,
    this.timelineClipCount = 0,
    this.kaggleKernelRef,
    this.kaggleKernelStatus,
    this.shotList = const [],
    this.characterSheets = const {},
    this.projectTitle,
  });

  static const MakeFilmStatus empty = MakeFilmStatus();

  final bool hasStory;
  final int characterCount;
  final int sceneCount;
  final int shotCount;
  final String? renderPackageId;
  final DateTime? renderPackageCreatedAt;
  /// Media assets imported after the render package was created.
  final int assetCountAfterPackage;
  /// Clips currently in the editor timeline.
  final int timelineClipCount;

  /// Kaggle kernel ref persisted in the project (e.g. "user/movie-studio-render").
  final String? kaggleKernelRef;

  /// Last known Kaggle kernel status: queued / running / complete / error.
  final String? kaggleKernelStatus;

  /// Shot list from the project, used by the auto-render flow.
  final List<Map<String, dynamic>> shotList;

  /// Character sheets keyed by name, for auto-render prompts.
  final Map<String, String> characterSheets;

  /// Project title shown in the render package.
  final String? projectTitle;

  bool get storyDone => hasStory;
  bool get castDone => characterCount >= 1;
  bool get scenesDone => sceneCount >= 1;
  bool get shotsDone => shotCount >= 1;
  bool get packageDone => renderPackageId != null || kaggleKernelRef != null;
  bool get importDone => assetCountAfterPackage > 0;
  bool get assembleDone => timelineClipCount > 0;

  int get completedSteps =>
      (storyDone ? 1 : 0) +
      (castDone ? 1 : 0) +
      (scenesDone ? 1 : 0) +
      (shotsDone ? 1 : 0) +
      (packageDone ? 1 : 0) +
      (importDone ? 1 : 0) +
      (assembleDone ? 1 : 0);
}

/// Navigation callbacks provided by the shell. Each callback opens the
/// corresponding workspace.
class MakeFilmNav {
  const MakeFilmNav({
    required this.goToStory,
    required this.goToCharacters,
    required this.goToScenes,
    required this.goToMovieBrain,
    required this.goToEditor,
    required this.goToMedia,
    this.onKaggleStateChange,
  });

  final VoidCallback goToStory;
  final VoidCallback goToCharacters;
  final VoidCallback goToScenes;
  final VoidCallback goToMovieBrain;
  final VoidCallback goToEditor;
  final VoidCallback goToMedia;

  /// Called when the auto-render kernel ref or status changes so the editor
  /// can persist it in the project context (survives app restart).
  final void Function(String kernelRef, String status)? onKaggleStateChange;
}

// ── Sample 3-shot animated story used by the "Test film" button ──────────────

const _kTestShots = [
  {
    'number': 1,
    'scene': 'Cockpit at dawn',
    'description':
        'Zara Voss buckles into the cockpit, checks her instruments, and looks out at a purple dawn sky. '
        'She reaches for the throttle.',
    'camera': 'close-up',
    'duration_seconds': 3,
    'characters': ['Zara Voss'],
  },
  {
    'number': 2,
    'scene': 'Rocky harbour',
    'description':
        'Callum Maris stands alone on a misty harbour wall, pipe in hand, '
        'watching a small ship approach through fog.',
    'camera': 'wide',
    'duration_seconds': 3,
    'characters': ['Callum Maris'],
  },
  {
    'number': 3,
    'scene': 'Aboard the ship',
    'description':
        'Zara and Callum face each other on the ship deck, wind whipping around them. '
        'Callum passes her a folded map.',
    'camera': 'medium two-shot',
    'duration_seconds': 3,
    'characters': ['Zara Voss', 'Callum Maris'],
  },
];

// ── Kaggle numbered steps (shown in the render-package step card) ─────────────

const _kKaggleSteps = [
  _KaggleStep(
    number: 1,
    text: 'Sign in at kaggle.com (free). Verify your phone number in '
        'Settings so notebooks can use the GPU and the internet.',
    copyText: 'https://www.kaggle.com',
  ),
  _KaggleStep(
    number: 2,
    text: 'Create → New Notebook. In the right panel: '
        'Accelerator = GPU T4 x1, Internet = On.',
    copyText: 'Create → New Notebook → GPU T4 x1, Internet On',
  ),
  _KaggleStep(
    number: 3,
    text: 'Open render_shots_notebook.ipynb from the downloaded zip. '
        'Upload it to the notebook, or paste the script into one cell.',
    copyText: 'render_shots_notebook.ipynb',
  ),
  _KaggleStep(
    number: 4,
    text: 'Click Run All. The first run downloads ~15 GB of model weights. '
        'Each shot takes a few minutes. If the session stops, run again — '
        'finished shots are skipped.',
    copyText: 'Run All',
  ),
  _KaggleStep(
    number: 5,
    text: 'When done, open the Output panel → Files, download '
        'movie_studio_render_output.zip.',
    copyText: 'movie_studio_render_output.zip',
  ),
  _KaggleStep(
    number: 6,
    text: 'In Movie Studio: open the editor, find the shot list, '
        'click "Import rendered shots", and pick that zip.',
    copyText: 'Import rendered shots',
  ),
];

class _KaggleStep {
  const _KaggleStep({
    required this.number,
    required this.text,
    required this.copyText,
  });
  final int number;
  final String text;
  final String copyText;
}

// ── The screen ────────────────────────────────────────────────────────────────

/// The 8-step Make Film guided flow screen.
class MakeFilmScreen extends StatefulWidget {
  const MakeFilmScreen({
    super.key,
    required this.nav,
    this.status = MakeFilmStatus.empty,
    @visibleForTesting this.testKaggleQueuedSince,
    @visibleForTesting this.testKagglePushedAt,
    @visibleForTesting this.testKaggleRunningSince,
    @visibleForTesting this.testKaggleState,
    @visibleForTesting this.testKaggleRunLog,
  });

  final MakeFilmNav nav;
  final MakeFilmStatus status;

  /// Override the queued-since timestamp for widget tests (slow-queue banner).
  @visibleForTesting
  final DateTime? testKaggleQueuedSince;

  /// Override pushed_at for widget tests (import-from-downloads button).
  @visibleForTesting
  final String? testKagglePushedAt;

  /// Override _kaggleRunningSince for widget tests (running notice / stage row).
  @visibleForTesting
  final DateTime? testKaggleRunningSince;

  /// Override _kaggleState for widget tests.
  @visibleForTesting
  final String? testKaggleState;

  /// Override _kaggleRunLog for widget tests (run log box).
  @visibleForTesting
  final List<String>? testKaggleRunLog;

  @override
  State<MakeFilmScreen> createState() => _MakeFilmScreenState();
}

class _MakeFilmScreenState extends State<MakeFilmScreen> {
  static const _bg = Color(0xFF101014);
  static const _panel = Color(0xFF1B1B22);
  static const _border = Color(0xFF2A2A34);
  static const _muted = Color(0xFF96949E);
  static const _gold = Color(0xFFD6AD62);
  static const _green = Color(0xFF4CAF50);
  static const _doneBg = Color(0xFF131A13);
  static const _doneBorder = Color(0xFF2A3D2A);

  bool _testFilmBusy = false;
  String? _testFilmStatus;
  bool _testFilmError = false;

  // ── Sample shot override for testing auto-render without Movie Brain ──────
  List<Map<String, dynamic>>? _sampleShotList;
  final TextEditingController _pasteShotsController = TextEditingController();

  List<Map<String, dynamic>> get _effectiveShotList =>
      _sampleShotList ?? widget.status.shotList;

  void _loadSampleShots(int count) {
    setState(() => _sampleShotList = _kTestShots.take(count).toList());
  }

  void _applyPastedShots() {
    final lines = _pasteShotsController.text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return;
    setState(() {
      _sampleShotList = [
        for (var i = 0; i < lines.length; i++)
          {
            'number': i + 1,
            'scene': 'Scene ${i + 1}',
            'description': lines[i],
            'camera': 'medium',
            'duration_seconds': 3,
            'characters': <String>[],
          },
      ];
    });
  }

  // ── Kaggle auto-render state ──────────────────────────────────────────────
  /// Auth check result: null = not checked, true = found, false = not found.
  bool? _kaggleAuthFound;
  String? _kaggleAuthMethod;
  String? _kaggleAuthInstructions;
  /// True while the auth HTTP call is in flight; does NOT change _kaggleState
  /// so loaded shots and pasted text remain visible throughout the check.
  bool _checkingAuth = false;

  /// Current kernel ref (may come from widget.status or from a fresh start).
  String? _kaggleKernelRef;

  /// UTC ISO-8601 timestamp recorded just before the last push_kernel call.
  /// Sent to /render/kaggle/fetch so stale output is detected and blocked.
  String? _kagglePushedAt;

  /// Status: idle / starting / queued / running / complete / error / imported
  String _kaggleState = 'idle';
  String? _kaggleMessage;

  /// When the kernel first entered 'queued' state; used to detect slow queues.
  DateTime? _kaggleQueuedSince;

  /// Package ID returned by /render/kaggle/start; used to validate local imports.
  String? _kagglePackageId;

  Timer? _kagglePollTimer;

  /// When the kernel first entered 'running' state (confirmed by API).
  DateTime? _kaggleRunningSince;

  /// When the kernel reached 'complete' or 'error' state.
  DateTime? _kaggleFinishedAt;

  /// UTC time of the most recent successful poll.
  DateTime? _lastPolled;

  /// Last 30 lines of render_log.txt from Kaggle output.
  List<String>? _kaggleRunLog;

  /// Fires every second to refresh elapsed/countdown display.
  Timer? _secondTimer;

  /// Pre-filled with the saved kernel ref; used by the resume panel.
  late final TextEditingController _resumeRefController = TextEditingController(
    text: widget.status.kaggleKernelRef ?? 'realpersonrp/movie-studio-render',
  );

  @override
  void initState() {
    super.initState();
    // Resume polling if the project has a kernel ref that's still in progress.
    final ref = widget.status.kaggleKernelRef;
    final st = widget.status.kaggleKernelStatus;
    if (ref != null && (st == 'queued' || st == 'running')) {
      _kaggleKernelRef = ref;
      _kaggleState = st!;
      if (st == 'queued') _kaggleQueuedSince = DateTime.now().toUtc();
      _startPolling();
    } else if (ref != null && st != null) {
      _kaggleKernelRef = ref;
      _kaggleState = st;
    }
    // Test overrides: allow widget tests to inject pre-set state.
    if (widget.testKaggleQueuedSince != null) {
      _kaggleQueuedSince = widget.testKaggleQueuedSince;
      _kaggleState = 'queued';
    }
    if (widget.testKagglePushedAt != null) {
      _kagglePushedAt = widget.testKagglePushedAt;
    }
    if (widget.testKaggleRunningSince != null) {
      _kaggleRunningSince = widget.testKaggleRunningSince;
      _kaggleState = 'running';
    }
    if (widget.testKaggleState != null) {
      _kaggleState = widget.testKaggleState!;
    }
    if (widget.testKaggleRunLog != null) {
      _kaggleRunLog = widget.testKaggleRunLog;
    }
  }

  @override
  void didUpdateWidget(MakeFilmScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // If the project loaded a kernel ref we didn't have yet, pick it up.
    final newRef = widget.status.kaggleKernelRef;
    if (newRef != null && newRef != _kaggleKernelRef) {
      final st = widget.status.kaggleKernelStatus ?? 'queued';
      setState(() {
        _kaggleKernelRef = newRef;
        _kaggleState = st;
        if (st == 'queued') _kaggleQueuedSince ??= DateTime.now().toUtc();
      });
      if (st == 'queued' || st == 'running') _startPolling();
    }
  }

  @override
  void dispose() {
    _kagglePollTimer?.cancel();
    _secondTimer?.cancel();
    _pasteShotsController.dispose();
    _resumeRefController.dispose();
    super.dispose();
  }

  void _startPolling() {
    _kagglePollTimer?.cancel();
    _kagglePollTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _pollKaggleStatus();
    });
    _secondTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  void _stopPolling() {
    _kagglePollTimer?.cancel();
    _kagglePollTimer = null;
    _secondTimer?.cancel();
    _secondTimer = null;
  }

  Future<void> _checkKaggleAuth() async {
    // Keep _kaggleState unchanged so loaded shots and pasted text stay visible.
    setState(() => _checkingAuth = true);
    try {
      final resp = await http
          .get(ApiConfig.kaggleAuthUri)
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final found = data['found'] as bool? ?? false;
      setState(() {
        _kaggleAuthFound = found;
        _kaggleAuthMethod = data['method'] as String?;
        _kaggleAuthInstructions = data['instructions'] as String?;
        _checkingAuth = false;
        // Advance to auth-ok only on success; idle stays idle on failure.
        if (found) _kaggleState = 'auth-ok';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _kaggleAuthFound = false;
        _checkingAuth = false;
        _kaggleMessage = 'Could not reach backend: $e';
      });
    }
  }

  Future<void> _startKaggleRender() async {
    final shots = _effectiveShotList;
    if (shots.isEmpty) {
      setState(() {
        _kaggleState = 'error';
        _kaggleMessage = 'No shots in project. Generate a shot list first.';
      });
      return;
    }
    setState(() {
      _kaggleState = 'starting';
      _kaggleMessage = null;
    });
    try {
      final body = jsonEncode({
        'title': widget.status.projectTitle ?? 'My Film',
        'shots': shots,
        'character_sheets': widget.status.characterSheets,
      });
      final resp = await http
          .post(
            ApiConfig.kaggleStartUri,
            headers: const {'Content-Type': 'application/json'},
            body: body,
          )
          .timeout(const Duration(seconds: 60));
      if (!mounted) return;
      if (resp.statusCode != 201) {
        final detail = _extractDetail(resp.body);
        setState(() {
          _kaggleState = 'error';
          _kaggleMessage = detail ?? 'Start failed (${resp.statusCode})';
        });
        return;
      }
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final ref = data['kernel_ref'] as String?;
      if (ref == null) {
        setState(() {
          _kaggleState = 'error';
          _kaggleMessage = 'Backend returned no kernel_ref.';
        });
        return;
      }
      setState(() {
        _kaggleKernelRef = ref;
        _kagglePushedAt = data['pushed_at'] as String?;
        _kagglePackageId = data['package_id'] as String?;
        _kaggleState = 'queued';
        _kaggleQueuedSince = DateTime.now().toUtc();
        _kaggleMessage = null;
      });
      widget.nav.onKaggleStateChange?.call(ref, 'queued');
      MovieBrainHub.instance.kaggleStateCallback?.call(ref, 'queued');
      _startPolling();
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _kaggleState = 'error';
        _kaggleMessage = 'Push timed out. Check your internet connection.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _kaggleState = 'error';
        _kaggleMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _pollKaggleStatus() async {
    final ref = _kaggleKernelRef;
    if (ref == null) return;
    try {
      final resp = await http
          .get(ApiConfig.kaggleStatusUri(ref))
          .timeout(const Duration(seconds: 20));
      if (!mounted) return;
      if (resp.statusCode != 200) return;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final newStatus = data['status'] as String? ?? 'queued';
      final message = data['message'] as String? ?? '';
      final now = DateTime.now().toUtc();
      setState(() {
        _kaggleState = newStatus;
        _kaggleMessage = message.isNotEmpty ? message : null;
        if (newStatus != 'queued') _kaggleQueuedSince = null;
        if (newStatus == 'running') _kaggleRunningSince ??= now;
        if (newStatus == 'complete' || newStatus == 'error') {
          _kaggleFinishedAt = now;
        }
        _lastPolled = now;
      });
      widget.nav.onKaggleStateChange?.call(ref, newStatus);
      MovieBrainHub.instance.kaggleStateCallback?.call(ref, newStatus);
      if (newStatus == 'complete') {
        _stopPolling();
        await _fetchKaggleShots();
      } else if (newStatus == 'error') {
        _stopPolling();
        _fetchRunLog();
      }
    } catch (_) {
      // Network errors during polling are silently ignored; next poll will retry.
    }
  }

  Future<void> _fetchRunLog() async {
    final ref = _kaggleKernelRef;
    if (ref == null) return;
    try {
      final resp = await http
          .get(ApiConfig.kaggleLogUri(ref))
          .timeout(const Duration(seconds: 60));
      if (!mounted || resp.statusCode != 200) return;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final lines = (data['lines'] as List?)?.cast<String>();
      if (lines != null && lines.isNotEmpty) {
        setState(() {
          _kaggleRunLog = lines;
        });
      }
    } catch (_) {
      // Best-effort; ignore failures.
    }
  }

  Future<void> _fetchKaggleShots() async {
    final ref = _kaggleKernelRef;
    if (ref == null) return;
    setState(() {
      _kaggleState = 'fetching';
      _kaggleMessage = null;
    });
    try {
      final fetchBody = <String, dynamic>{'kernel_ref': ref};
      if (_kagglePushedAt != null) fetchBody['pushed_at'] = _kagglePushedAt;
      final resp = await http
          .post(
            ApiConfig.kaggleFetchUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(fetchBody),
          )
          .timeout(const Duration(minutes: 10));
      if (!mounted) return;
      if (resp.statusCode == 409) {
        // Output is from an older run — block import, show explanation.
        final detail = _extractDetail(resp.body);
        setState(() {
          _kaggleState = 'error';
          _kaggleMessage = detail ?? 'blocked: output is from an older run';
        });
        return;
      }
      if (resp.statusCode != 200) {
        final detail = _extractDetail(resp.body);
        setState(() {
          _kaggleState = 'error';
          _kaggleMessage = detail ?? 'Fetch failed (${resp.statusCode})';
        });
        return;
      }
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final count = (data['imported'] as List?)?.length ?? 0;
      final logLines = (data['run_log_lines'] as List?)?.cast<String>();
      setState(() {
        _kaggleState = 'imported';
        _kaggleMessage = '$count clip${count == 1 ? '' : 's'} imported into media library.';
        if (logLines != null && logLines.isNotEmpty) _kaggleRunLog = logLines;
      });
      widget.nav.onKaggleStateChange?.call(ref, 'imported');
      MovieBrainHub.instance.kaggleStateCallback?.call(ref, 'imported');
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _kaggleState = 'error';
        _kaggleMessage = 'Download timed out. The output zip may be large. Try again.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _kaggleState = 'error';
        _kaggleMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _importFromDownloads() async {
    final pushedAt = _kagglePushedAt;
    if (pushedAt == null) {
      setState(() {
        _kaggleMessage = 'No render start time recorded — cannot verify the file belongs to this run.';
      });
      return;
    }
    setState(() {
      _kaggleState = 'fetching';
      _kaggleMessage = 'Looking for movie_studio_render_output.zip in Downloads…';
    });
    try {
      final body = <String, dynamic>{'pushed_at': pushedAt};
      if (_kagglePackageId != null) body['package_id'] = _kagglePackageId;
      final resp = await http
          .post(
            ApiConfig.kaggleLocalImportUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(minutes: 5));
      if (!mounted) return;
      if (resp.statusCode == 404) {
        final detail = _extractDetail(resp.body);
        setState(() {
          _kaggleState = 'error';
          _kaggleMessage = detail ?? 'No render output zip found in Downloads.';
        });
        return;
      }
      if (resp.statusCode == 409) {
        final detail = _extractDetail(resp.body);
        setState(() {
          _kaggleState = 'error';
          _kaggleMessage = detail ?? 'blocked: zip does not belong to this run.';
        });
        return;
      }
      if (resp.statusCode != 200) {
        final detail = _extractDetail(resp.body);
        setState(() {
          _kaggleState = 'error';
          _kaggleMessage = detail ?? 'Import failed (${resp.statusCode})';
        });
        return;
      }
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final count = (data['imported'] as List?)?.length ?? 0;
      setState(() {
        _kaggleState = 'imported';
        _kaggleMessage = '$count clip${count == 1 ? '' : 's'} imported from Downloads.';
      });
      if (_kaggleKernelRef != null) {
        widget.nav.onKaggleStateChange?.call(_kaggleKernelRef!, 'imported');
        MovieBrainHub.instance.kaggleStateCallback?.call(_kaggleKernelRef!, 'imported');
      }
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _kaggleState = 'error';
        _kaggleMessage = 'Import timed out. Try again.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _kaggleState = 'error';
        _kaggleMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _resumeExistingRender() {
    final ref = _resumeRefController.text.trim();
    if (!ref.contains('/')) {
      setState(() {
        _kaggleState = 'error';
        _kaggleMessage =
            'Enter a valid kernel ref: username/kernel-slug';
      });
      return;
    }
    setState(() {
      _kaggleKernelRef = ref;
      _kaggleState = 'queued';
      _kaggleQueuedSince = DateTime.now().toUtc();
      _kaggleMessage = null;
    });
    widget.nav.onKaggleStateChange?.call(ref, 'queued');
    MovieBrainHub.instance.kaggleStateCallback?.call(ref, 'queued');
    _startPolling();
  }

  bool _stepDone(int i) {
    return switch (i) {
      0 => widget.status.storyDone,
      1 => widget.status.castDone,
      2 => widget.status.scenesDone,
      3 => widget.status.shotsDone,
      4 => widget.status.packageDone,
      5 => widget.status.importDone,
      6 => widget.status.assembleDone,
      _ => false,
    };
  }

  String? _stepDetail(int i) {
    return switch (i) {
      1 => widget.status.characterCount > 0
          ? '${widget.status.characterCount} character${widget.status.characterCount == 1 ? '' : 's'}'
          : null,
      2 => widget.status.sceneCount > 0
          ? '${widget.status.sceneCount} scene${widget.status.sceneCount == 1 ? '' : 's'}'
          : null,
      3 => widget.status.shotCount > 0
          ? '${widget.status.shotCount} shot${widget.status.shotCount == 1 ? '' : 's'}'
          : null,
      4 => widget.status.renderPackageId != null
          ? 'Package ${widget.status.renderPackageId!.substring(0, 8)}…'
          : null,
      5 => widget.status.assetCountAfterPackage > 0
          ? '${widget.status.assetCountAfterPackage} clip${widget.status.assetCountAfterPackage == 1 ? '' : 's'} imported'
          : null,
      6 => widget.status.timelineClipCount > 0
          ? '${widget.status.timelineClipCount} clip${widget.status.timelineClipCount == 1 ? '' : 's'} in timeline'
          : null,
      _ => null,
    };
  }

  /// Build the Kaggle package for the 3-shot animated test story and download it.
  Future<void> _makeTestFilm() async {
    if (_testFilmBusy) return;
    setState(() {
      _testFilmBusy = true;
      _testFilmStatus = 'Building test film package…';
      _testFilmError = false;
    });
    try {
      final response = await http
          .post(
            ApiConfig.renderPackagesUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'title': 'Test Film (Animated)',
              'shots': _kTestShots,
              'settings': {
                'width': 832,
                'height': 480,
                'style_preset': 'animated',
                'max_seconds_per_shot': 3,
              },
            }),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 201) {
        final detail = _extractDetail(response.body);
        throw Exception(detail ?? 'Backend returned ${response.statusCode}');
      }
      final decoded = jsonDecode(response.body);
      final url = decoded is Map<String, dynamic> ? decoded['download_url'] : null;
      if (url is! String) throw const FormatException('Unexpected response');
      final opened = await launchUrl(
        ApiConfig.resolve(url),
        mode: LaunchMode.externalApplication,
      );
      setState(() {
        _testFilmStatus = opened
            ? 'Package downloaded. Open render_shots_notebook.ipynb '
                'in Kaggle and run it.'
            : 'Package built but could not open the download link.';
        _testFilmError = !opened;
      });
    } on TimeoutException {
      setState(() {
        _testFilmStatus = 'Request timed out.';
        _testFilmError = true;
      });
    } on FormatException {
      setState(() {
        _testFilmStatus = 'Unexpected backend reply.';
        _testFilmError = true;
      });
    } catch (e) {
      setState(() {
        _testFilmStatus = e.toString().replaceFirst('Exception: ', '');
        _testFilmError = true;
      });
    } finally {
      if (mounted) setState(() => _testFilmBusy = false);
    }
  }

  static String? _extractDetail(String body) {
    try {
      final m = jsonDecode(body);
      if (m is Map<String, dynamic>) return m['detail']?.toString();
    } catch (_) {}
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps(widget.nav);
    final done = widget.status.completedSteps;
    return Scaffold(
      backgroundColor: _bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(done, steps.length),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              itemCount: steps.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) => _buildCard(i, steps[i]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(int done, int total) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 12),
      decoration: const BoxDecoration(
        color: _panel,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.movie_filter_rounded, color: _gold, size: 20),
              const SizedBox(width: 10),
              const Text(
                'Make Film',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  '$done of $total steps done',
                  style: const TextStyle(fontSize: 12, color: _muted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildTestFilmButton(),
        ],
      ),
    );
  }

  Widget _buildTestFilmButton() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FilledButton.icon(
          icon: _testFilmBusy
              ? const SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.black87,
                  ),
                )
              : const Icon(Icons.science_outlined, size: 13),
          label: const Text(
            'Test film (manual zip)',
            style: TextStyle(fontSize: 12),
          ),
          onPressed: _testFilmBusy ? null : _makeTestFilm,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF5A4FCF),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          '3-shot animated story, sample characters, 480p — builds Kaggle package',
          style: TextStyle(fontSize: 11, color: _muted),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        if (_testFilmStatus != null) ...[
          const SizedBox(height: 4),
          Text(
            _testFilmStatus!,
            style: TextStyle(
              fontSize: 11,
              color: _testFilmError ? Colors.redAccent : _green,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCard(int i, _FilmStep step) {
    final done = _stepDone(i);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: done ? _doneBg : _panel,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: done ? _doneBorder : _border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildBadge(i, done),
            const SizedBox(width: 14),
            Expanded(child: _buildContent(i, step, done)),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(int i, bool done) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? const Color(0xFF1E3A1E) : const Color(0xFF22222C),
        border: Border.all(color: done ? _green : _border),
      ),
      child: Center(
        child: done
            ? const Icon(Icons.check, size: 17, color: _green)
            : Text(
                '${i + 1}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Colors.white70,
                ),
              ),
      ),
    );
  }

  Widget _buildContent(int i, _FilmStep step, bool done) {
    final detail = _stepDetail(i);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(step.icon, size: 15, color: _gold),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                step.title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: done ? Colors.white38 : Colors.white,
                ),
              ),
            ),
            if (done)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E3A1E),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _green.withValues(alpha: .4)),
                ),
                child: const Text(
                  'Done',
                  style: TextStyle(fontSize: 10, color: _green),
                ),
              ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          step.desc,
          style: const TextStyle(fontSize: 12, color: _muted, height: 1.4),
        ),
        if (detail != null) ...[
          const SizedBox(height: 3),
          Text(
            detail,
            style: const TextStyle(fontSize: 11, color: _green),
          ),
        ] else if (step.hint != null) ...[
          const SizedBox(height: 3),
          Text(
            step.hint!,
            style: const TextStyle(
              fontSize: 11,
              color: _gold,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
        const SizedBox(height: 10),
        FilledButton.icon(
          icon: const Icon(Icons.arrow_forward, size: 13),
          label: Text(
            step.buttonLabel,
            style: const TextStyle(fontSize: 12),
          ),
          onPressed: step.action,
          style: FilledButton.styleFrom(
            backgroundColor: _gold,
            foregroundColor: Colors.black87,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        // Auto-render panel + manual fallback in the render-package step.
        if (i == 4) ...[
          const SizedBox(height: 14),
          _buildKaggleAutoPanel(),
          const SizedBox(height: 10),
          _buildKaggleManualSteps(),
        ],
      ],
    );
  }

  // ── Auto-render panel ─────────────────────────────────────────────────────

  Widget _buildKaggleAutoPanel() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF16161E),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF2A2A34)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.smart_toy_outlined, size: 13, color: Color(0xFF5A4FCF)),
              const SizedBox(width: 6),
              const Text(
                'Auto Render (Kaggle)',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white),
              ),
              const Spacer(),
              if (_checkingAuth || _kaggleState == 'queued' || _kaggleState == 'running' || _kaggleState == 'starting')
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.5, color: Color(0xFF5A4FCF)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _buildKaggleAutoBody(),
        ],
      ),
    );
  }

  Widget _buildKaggleAutoBody() {
    switch (_kaggleState) {
      case 'idle':
        return _kaggleIdleView();
      case 'auth-ok':
        return _kaggleAuthOkView();
      case 'starting':
        return const Text('Pushing render notebook to Kaggle…',
            style: TextStyle(fontSize: 11, color: _muted));
      case 'queued':
        return _kaggleProgressView('Queued on Kaggle — waiting for a free GPU…');
      case 'running':
        return _kaggleProgressView('Rendering on Kaggle GPU…');
      case 'fetching':
        return _kaggleProgressView('Downloading rendered clips…');
      case 'complete':
        return _kaggleProgressView('Render complete — downloading…');
      case 'imported':
        return _kaggleImportedView();
      case 'error':
        return _kaggleErrorView();
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _kaggleIdleView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Let Movie Studio push the render notebook to Kaggle and poll until done.',
          style: TextStyle(fontSize: 11, color: _muted, height: 1.4),
        ),
        const SizedBox(height: 6),
        OutlinedButton(
          key: const Key('loadSampleShots3'),
          onPressed: () => _loadSampleShots(3),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white60,
            side: const BorderSide(color: Color(0xFF2A2A34)),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text('Load sample shots (3)', style: TextStyle(fontSize: 11)),
        ),
        const SizedBox(height: 4),
        OutlinedButton(
          key: const Key('loadSampleShots1'),
          onPressed: () => _loadSampleShots(1),
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white60,
            side: const BorderSide(color: Color(0xFF2A2A34)),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text('Load 1 test shot', style: TextStyle(fontSize: 11)),
        ),
        if (_sampleShotList != null) ...[
          const SizedBox(height: 4),
          Text(
            '${_sampleShotList!.length} sample shot${_sampleShotList!.length == 1 ? '' : 's'} loaded.',
            style: const TextStyle(fontSize: 10, color: _green),
          ),
        ],
        const SizedBox(height: 8),
        _buildPasteShotsBox(),
        const SizedBox(height: 8),
        if (_checkingAuth)
          const Row(
            children: [
              SizedBox(
                width: 11,
                height: 11,
                child: CircularProgressIndicator(strokeWidth: 1.5, color: _muted),
              ),
              SizedBox(width: 6),
              Text('Checking Kaggle credentials…', style: TextStyle(fontSize: 11, color: _muted)),
            ],
          )
        else if (_kaggleAuthFound == false) ...[
          const Text('No Kaggle credentials found.',
              style: TextStyle(fontSize: 11, color: Colors.orangeAccent)),
          if (_kaggleAuthInstructions != null) ...[
            const SizedBox(height: 4),
            Text(_kaggleAuthInstructions!,
                style: const TextStyle(fontSize: 10, color: _muted, height: 1.4)),
          ],
          const SizedBox(height: 6),
          OutlinedButton.icon(
            icon: const Icon(Icons.refresh, size: 13),
            label: const Text('Re-check', style: TextStyle(fontSize: 11)),
            onPressed: _checkKaggleAuth,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white70,
              side: const BorderSide(color: Color(0xFF2A2A34)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ] else
          OutlinedButton.icon(
            icon: const Icon(Icons.vpn_key_outlined, size: 13),
            label: const Text('Check Kaggle credentials', style: TextStyle(fontSize: 11)),
            onPressed: _checkKaggleAuth,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white70,
              side: const BorderSide(color: Color(0xFF2A2A34)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        const SizedBox(height: 10),
        _buildResumePanel(),
      ],
    );
  }

  Widget _buildResumePanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(color: Color(0xFF2A2A34), thickness: 1, height: 1),
        const SizedBox(height: 8),
        const Text(
          'Resume an existing render:',
          style: TextStyle(fontSize: 10, color: _muted),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('resumeKernelRefField'),
                controller: _resumeRefController,
                style: const TextStyle(fontSize: 11, color: Colors.white70),
                decoration: InputDecoration(
                  hintText: 'username/kernel-slug',
                  hintStyle: const TextStyle(fontSize: 11, color: _muted),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 6),
                  enabledBorder: OutlineInputBorder(
                    borderSide: const BorderSide(color: Color(0xFF2A2A34)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: const BorderSide(color: Color(0xFF5A4FCF)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            OutlinedButton(
              key: const Key('resumeRenderButton'),
              onPressed: _resumeExistingRender,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white70,
                side: const BorderSide(color: Color(0xFF2A2A34)),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Resume', style: TextStyle(fontSize: 11)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPasteShotsBox() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Or paste shots (one per line):',
          style: TextStyle(fontSize: 10, color: _muted),
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                key: const Key('pasteShotsField'),
                controller: _pasteShotsController,
                maxLines: 3,
                style: const TextStyle(fontSize: 11, color: Colors.white70),
                decoration: InputDecoration(
                  hintText: 'One shot description per line…',
                  hintStyle: const TextStyle(fontSize: 11, color: _muted),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  enabledBorder: OutlineInputBorder(
                    borderSide: const BorderSide(color: Color(0xFF2A2A34)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: const BorderSide(color: Color(0xFF5A4FCF)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            OutlinedButton(
              key: const Key('applyShotsButton'),
              onPressed: _applyPastedShots,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white70,
                side: const BorderSide(color: Color(0xFF2A2A34)),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Apply', style: TextStyle(fontSize: 11)),
            ),
          ],
        ),
      ],
    );
  }


  Widget _kaggleAuthOkView() {
    final shots = _effectiveShotList;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.check_circle_outline, size: 13, color: _green),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                'Credentials found${_kaggleAuthMethod != null ? " via $_kaggleAuthMethod" : ""}.',
                style: const TextStyle(fontSize: 11, color: _green),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (shots.isEmpty) ...[
          const Text(
            'No shots yet — generate a shot list (step 4) or load sample shots to test.',
            style: TextStyle(fontSize: 11, color: Colors.orangeAccent),
          ),
          const SizedBox(height: 6),
          _buildPasteShotsBox(),
          const SizedBox(height: 6),
          OutlinedButton(
            key: const Key('loadSampleShots3AuthOk'),
            onPressed: () => _loadSampleShots(3),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white60,
              side: const BorderSide(color: Color(0xFF2A2A34)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Load sample shots (3)', style: TextStyle(fontSize: 11)),
          ),
          const SizedBox(height: 4),
          OutlinedButton(
            key: const Key('loadSampleShots1AuthOk'),
            onPressed: () => _loadSampleShots(1),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white60,
              side: const BorderSide(color: Color(0xFF2A2A34)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Load 1 test shot', style: TextStyle(fontSize: 11)),
          ),
        ] else ...[
          // Show first 100 chars of each shot so the user can verify what will run.
          const Text('Shots to render:', style: TextStyle(fontSize: 10, color: _muted)),
          const SizedBox(height: 4),
          ...shots.map(_buildShotPreviewRow),
          const SizedBox(height: 8),
          FilledButton.icon(
            icon: const Icon(Icons.rocket_launch_outlined, size: 13),
            label: Text(
              'Start auto render (${shots.length} shot${shots.length == 1 ? '' : 's'})',
              style: const TextStyle(fontSize: 11),
            ),
            onPressed: _startKaggleRender,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF5A4FCF),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildShotPreviewRow(Map<String, dynamic> shot) {
    final num = shot['number'] as int? ?? 0;
    final desc = (shot['description'] as String? ?? '').trim();
    final preview = desc.length > 100 ? '${desc.substring(0, 100)}…' : desc;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Text(
        '$num. $preview',
        key: Key('shotPreview_$num'),
        style: const TextStyle(fontSize: 10, color: Colors.white54),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  static const _kaggleEditUrl =
      'https://www.kaggle.com/code/realpersonrp/movie-studio-render/edit';

  bool get _kaggleQueueSlow {
    final since = _kaggleQueuedSince;
    return _kaggleState == 'queued' &&
        since != null &&
        DateTime.now().toUtc().difference(since) > const Duration(minutes: 10);
  }

  Widget _buildKaggleStageRow({
    required String label,
    String? time,
    required bool confirmed,
    bool isError = false,
  }) {
    final color = !confirmed
        ? const Color(0xFF44444A)
        : isError
            ? Colors.redAccent
            : const Color(0xFF66BB6A);
    final icon = !confirmed
        ? Icons.radio_button_unchecked
        : isError
            ? Icons.error_outline
            : Icons.check_circle_outline;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (time != null) ...[
            const SizedBox(width: 6),
            Text(time, style: TextStyle(fontSize: 10, color: color)),
          ],
        ],
      ),
    );
  }

  Widget _buildRunLogView() {
    final lines = _kaggleRunLog;
    if (lines == null || lines.isEmpty) return const SizedBox.shrink();
    final text = lines.join('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Run log (last 30 lines)',
              style: TextStyle(fontSize: 10, color: _muted),
            ),
            const SizedBox(width: 8),
            _CopyButton(text: text),
          ],
        ),
        const SizedBox(height: 4),
        Container(
          key: const Key('runLogBox'),
          width: double.infinity,
          constraints: const BoxConstraints(maxHeight: 160),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: const Color(0xFF0A0A10),
            border: Border.all(color: _border),
            borderRadius: BorderRadius.circular(4),
          ),
          child: SingleChildScrollView(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 9,
                color: Color(0xFF999AAA),
                fontFamily: 'monospace',
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _kaggleProgressView(String label) {
    final now = DateTime.now().toUtc();
    final pushedAt = _kagglePushedAt != null
        ? DateTime.tryParse(_kagglePushedAt!)
        : null;
    final runningSince = _kaggleRunningSince;
    final finishedAt = _kaggleFinishedAt;
    final isRunning = _kaggleState == 'running';
    final isError = _kaggleState == 'error';

    String fmtT(DateTime? dt) {
      if (dt == null) return '—';
      final local = dt.toLocal();
      return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    }

    final shotCount = _effectiveShotList.length;
    final totalEstMin = 4 + 13 * (shotCount > 0 ? shotCount : 1);

    String elapsedStr = '';
    if (pushedAt != null) {
      final elapsed = now.difference(pushedAt);
      elapsedStr = '${elapsed.inMinutes}m ${elapsed.inSeconds % 60}s elapsed';
    }

    String remainingStr = '';
    if (runningSince != null) {
      final runningFor = now.difference(runningSince);
      final rem = Duration(minutes: totalEstMin) - runningFor;
      remainingStr = rem.isNegative
          ? 'any moment now'
          : '~${rem.inMinutes + 1} min remaining';
    }

    String countdownStr = '';
    if (_lastPolled != null) {
      final secAgo = now.difference(_lastPolled!).inSeconds.clamp(0, 999);
      final secToNext = (30 - secAgo).clamp(0, 30);
      countdownStr = 'Last checked ${secAgo}s ago · next in ${secToNext}s';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: _muted)),
        if (_kaggleKernelRef != null) ...[
          const SizedBox(height: 2),
          Text(
            _kaggleKernelRef!,
            style: const TextStyle(fontSize: 10, color: Color(0xFF5A4FCF)),
          ),
        ],
        const SizedBox(height: 8),
        // ── Stage timeline ──────────────────────────────────────────────────
        _buildKaggleStageRow(
          label: 'Pushed',
          time: pushedAt != null ? fmtT(pushedAt.toLocal()) : null,
          confirmed: pushedAt != null,
        ),
        _buildKaggleStageRow(
          label: 'Queued',
          time: _kaggleQueuedSince != null ? fmtT(_kaggleQueuedSince) : null,
          confirmed: _kaggleQueuedSince != null,
        ),
        _buildKaggleStageRow(
          label: 'Running',
          time: runningSince != null ? fmtT(runningSince) : null,
          confirmed: runningSince != null,
        ),
        _buildKaggleStageRow(
          label: isError ? 'Error' : 'Finished',
          time: finishedAt != null ? fmtT(finishedAt) : null,
          confirmed: finishedAt != null,
          isError: isError,
        ),
        const SizedBox(height: 8),
        // ── Elapsed + estimate ───────────────────────────────────────────────
        if (elapsedStr.isNotEmpty)
          Text(elapsedStr, style: const TextStyle(fontSize: 10, color: _muted)),
        if (runningSince != null) ...[
          const SizedBox(height: 2),
          Text(
            'estimate: $totalEstMin min total · $remainingStr',
            style: const TextStyle(fontSize: 10, color: _muted),
          ),
        ] else if (pushedAt != null) ...[
          const SizedBox(height: 2),
          Text(
            'estimate: ~$totalEstMin min total ($shotCount shot${shotCount == 1 ? '' : 's'})',
            style: const TextStyle(fontSize: 10, color: _muted),
          ),
        ],
        if (countdownStr.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            countdownStr,
            key: const Key('countdownText'),
            style: const TextStyle(fontSize: 10, color: Color(0xFF44446A)),
          ),
        ],
        // ── Running notice ───────────────────────────────────────────────────
        if (isRunning) ...[
          const SizedBox(height: 8),
          Container(
            key: const Key('runningNoticeBox'),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF0A1A0A),
              border: Border.all(color: const Color(0xFF1A4A1A)),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Kaggle gives no live progress to apps.',
                  style: TextStyle(fontSize: 10, color: Color(0xFF66BB6A)),
                ),
                const SizedBox(height: 4),
                TextButton.icon(
                  key: const Key('watchLiveLogBtn'),
                  icon: const Icon(Icons.open_in_new, size: 12),
                  label: const Text(
                    'Watch live log on Kaggle',
                    style: TextStyle(fontSize: 10),
                  ),
                  onPressed: () => launchUrl(
                    Uri.parse(_kaggleEditUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF66BB6A),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ),
        ],
        // ── Slow-queue banner (Stage B — keep) ──────────────────────────────
        if (_kaggleQueueSlow) ...[
          const SizedBox(height: 10),
          Container(
            key: const Key('slowQueueBanner'),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF2A2200),
              border: Border.all(color: const Color(0xFF7A5C00)),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Kaggle is slow. Run it yourself in 3 clicks',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFFFCC44),
                  ),
                ),
                const SizedBox(height: 6),
                TextButton.icon(
                  key: const Key('openKaggleEditBtn'),
                  icon: const Icon(Icons.open_in_new, size: 12),
                  label: const Text(
                    'Open notebook on Kaggle',
                    style: TextStyle(fontSize: 10),
                  ),
                  onPressed: () => launchUrl(
                    Uri.parse(_kaggleEditUrl),
                    mode: LaunchMode.externalApplication,
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFFFCC44),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '1. Check Accelerator = GPU T4 × 1 and Internet = On\n'
                  '2. Press Run All\n'
                  '3. Wait for "done: N of N shots" in the output',
                  style: TextStyle(fontSize: 10, color: Color(0xFFCCAA33)),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.refresh, size: 12),
              label: const Text('Refresh now', style: TextStyle(fontSize: 10)),
              onPressed: _pollKaggleStatus,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white54,
                side: const BorderSide(color: Color(0xFF2A2A34)),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const Text('Auto-polls every 30 s', style: TextStyle(fontSize: 10, color: _muted)),
            if (_kagglePushedAt != null)
              OutlinedButton.icon(
                key: const Key('importFromDownloadsBtn'),
                icon: const Icon(Icons.folder_open_outlined, size: 12),
                label: const Text(
                  'Import finished render',
                  style: TextStyle(fontSize: 10),
                ),
                onPressed: _importFromDownloads,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white54,
                  side: const BorderSide(color: Color(0xFF2A2A34)),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _kaggleImportedView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.check_circle_outline, size: 13, color: _green),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                _kaggleMessage ?? 'Clips imported successfully.',
                style: const TextStyle(fontSize: 11, color: _green),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text('Open the Media Library to see them.',
            style: TextStyle(fontSize: 10, color: _muted)),
        if (_kaggleRunLog != null && _kaggleRunLog!.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildRunLogView(),
        ],
      ],
    );
  }

  Widget _kaggleErrorView() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.error_outline, size: 13, color: Colors.redAccent),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                _kaggleMessage ?? 'An unknown error occurred.',
                style: const TextStyle(fontSize: 11, color: Colors.redAccent),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.vpn_key_outlined, size: 12),
              label: const Text('Re-check credentials', style: TextStyle(fontSize: 10)),
              onPressed: _checkKaggleAuth,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white54,
                side: const BorderSide(color: Color(0xFF2A2A34)),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            if (_kaggleKernelRef != null) ...[
              const SizedBox(width: 6),
              OutlinedButton.icon(
                icon: const Icon(Icons.download_outlined, size: 12),
                label: const Text('Retry fetch', style: TextStyle(fontSize: 10)),
                onPressed: _fetchKaggleShots,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white54,
                  side: const BorderSide(color: Color(0xFF2A2A34)),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
            if (_kagglePushedAt != null) ...[
              const SizedBox(width: 6),
              OutlinedButton.icon(
                key: const Key('importFromDownloadsBtnError'),
                icon: const Icon(Icons.folder_open_outlined, size: 12),
                label: const Text(
                  'Import finished render',
                  style: TextStyle(fontSize: 10),
                ),
                onPressed: _importFromDownloads,
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white54,
                  side: const BorderSide(color: Color(0xFF2A2A34)),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ],
        ),
        if (_kaggleRunLog != null && _kaggleRunLog!.isNotEmpty) ...[
          const SizedBox(height: 8),
          _buildRunLogView(),
        ],
      ],
    );
  }

  // ── Manual fallback ───────────────────────────────────────────────────────

  Widget _buildKaggleManualSteps() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Manual fallback (Kaggle steps):',
          style: TextStyle(fontSize: 11, color: _muted, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        ..._kKaggleSteps.map((s) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _buildKaggleStep(s),
            )),
      ],
    );
  }

  Widget _buildKaggleStep(_KaggleStep step) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF22222C),
            border: Border.all(color: _border),
          ),
          child: Center(
            child: Text(
              '${step.number}',
              style: const TextStyle(fontSize: 10, color: Colors.white70),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            step.text,
            style: const TextStyle(fontSize: 11, color: _muted, height: 1.4),
          ),
        ),
        const SizedBox(width: 6),
        _CopyButton(text: step.copyText),
      ],
    );
  }

  static List<_FilmStep> _steps(MakeFilmNav nav) => [
        _FilmStep(
          icon: Icons.description_outlined,
          title: 'Write the Story',
          desc:
              'Write a short story or outline that sets the scene, characters, '
              'and arc of your film.',
          buttonLabel: 'Open Story Writer',
          action: nav.goToStory,
        ),
        _FilmStep(
          icon: Icons.people_alt_outlined,
          title: 'Create Your Cast',
          desc: 'Build character profiles with appearance, voice, and story role.',
          buttonLabel: 'Open Character Studio',
          action: nav.goToCharacters,
        ),
        _FilmStep(
          icon: Icons.view_module_outlined,
          title: 'Plan the Scenes',
          desc:
              'Break your story into scenes with locations, characters present, '
              'and mood.',
          buttonLabel: 'Open Scene Director',
          action: nav.goToScenes,
        ),
        _FilmStep(
          icon: Icons.format_list_numbered,
          title: 'Generate a Shot List',
          desc:
              'Ask Movie Brain to turn your scenes into a detailed shot list '
              'ready for rendering.',
          buttonLabel: 'Open Movie Brain',
          hint: 'Type: "generate a shot list"',
          action: nav.goToMovieBrain,
        ),
        _FilmStep(
          icon: Icons.cloud_upload_outlined,
          title: 'Build the Render Package',
          desc:
              'Package your shot list for Kaggle Cloud Render (free T4 GPU). '
              'No GPU needed on this laptop.',
          buttonLabel: 'Open Editor',
          hint: 'Use Render → Kaggle Package in the editor',
          action: nav.goToEditor,
        ),
        _FilmStep(
          icon: Icons.cloud_download_outlined,
          title: 'Import Rendered Clips',
          desc:
              'After running the Kaggle notebook, import the rendered video '
              'clips back into the media library.',
          buttonLabel: 'Open Media Library',
          action: nav.goToMedia,
        ),
        _FilmStep(
          icon: Icons.video_library_outlined,
          title: 'Assemble in the Editor',
          desc:
              'Arrange your clips in the timeline, add music, titles, and '
              'transitions.',
          buttonLabel: 'Open Editor',
          action: nav.goToEditor,
        ),
        _FilmStep(
          icon: Icons.movie_filter_rounded,
          title: 'Finish and Export',
          desc: 'Set the export format and render your finished film.',
          buttonLabel: 'Open Editor',
          hint: 'Use Export in the editor toolbar',
          action: nav.goToEditor,
        ),
      ];
}

// ── Copy button ───────────────────────────────────────────────────────────────

class _CopyButton extends StatefulWidget {
  const _CopyButton({required this.text});
  final String text;

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: _copied ? 'Copied!' : 'Copy',
      child: InkWell(
        onTap: _copy,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(
            _copied ? Icons.check : Icons.copy_outlined,
            size: 13,
            color: _copied ? const Color(0xFF4CAF50) : const Color(0xFF96949E),
          ),
        ),
      ),
    );
  }
}

// ── Data class ────────────────────────────────────────────────────────────────

class _FilmStep {
  const _FilmStep({
    required this.icon,
    required this.title,
    required this.desc,
    required this.buttonLabel,
    required this.action,
    this.hint,
  });

  final IconData icon;
  final String title;
  final String desc;
  final String buttonLabel;
  final VoidCallback action;
  final String? hint;
}
