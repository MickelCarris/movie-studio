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

  bool get storyDone => hasStory;
  bool get castDone => characterCount >= 1;
  bool get scenesDone => sceneCount >= 1;
  bool get shotsDone => shotCount >= 1;
  bool get packageDone => renderPackageId != null;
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
  });

  final VoidCallback goToStory;
  final VoidCallback goToCharacters;
  final VoidCallback goToScenes;
  final VoidCallback goToMovieBrain;
  final VoidCallback goToEditor;
  final VoidCallback goToMedia;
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
  });

  final MakeFilmNav nav;
  final MakeFilmStatus status;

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
        Row(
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
                'Test film',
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
            const SizedBox(width: 8),
            const Flexible(
              child: Text(
                '3-shot animated story with sample characters, 480p — '
                'creates a ready Kaggle package',
                style: TextStyle(fontSize: 11, color: _muted),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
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
        // Kaggle numbered steps are shown inline in the render-package step.
        if (i == 4) ...[
          const SizedBox(height: 14),
          _buildKaggleSteps(),
        ],
      ],
    );
  }

  Widget _buildKaggleSteps() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Kaggle steps:',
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
