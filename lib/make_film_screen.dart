/// Make Film guided flow: an 8-step checklist that walks the user from
/// story → cast → scenes → shot list → render → import → assemble → finish.
library;

import 'package:material_ui/material_ui.dart';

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

/// The 8-step Make Film guided flow screen.
class MakeFilmScreen extends StatefulWidget {
  const MakeFilmScreen({super.key, required this.nav});

  final MakeFilmNav nav;

  @override
  State<MakeFilmScreen> createState() => _MakeFilmScreenState();
}

class _MakeFilmScreenState extends State<MakeFilmScreen> {
  final Set<int> _done = {};

  static const _bg = Color(0xFF101014);
  static const _panel = Color(0xFF1B1B22);
  static const _border = Color(0xFF2A2A34);
  static const _muted = Color(0xFF96949E);
  static const _gold = Color(0xFFD6AD62);
  static const _green = Color(0xFF4CAF50);
  static const _doneBg = Color(0xFF131A13);
  static const _doneBorder = Color(0xFF2A3D2A);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildHeader(),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              itemCount: _steps.length,
              separatorBuilder: (context2, i2) => const SizedBox(height: 8),
              itemBuilder: (context, i) => _buildCard(i),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final done = _done.length;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 12),
      decoration: const BoxDecoration(
        color: _panel,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      child: Row(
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
              '$done of ${_steps.length} steps done',
              style: const TextStyle(fontSize: 12, color: _muted),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (_done.isNotEmpty) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => setState(() => _done.clear()),
              style: TextButton.styleFrom(
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              child: const Text(
                'Reset',
                style: TextStyle(fontSize: 12, color: _muted),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCard(int i) {
    final step = _steps[i];
    final done = _done.contains(i);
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
          ],
        ),
        const SizedBox(height: 5),
        Text(
          step.desc,
          style: const TextStyle(fontSize: 12, color: _muted, height: 1.4),
        ),
        if (step.hint != null) ...[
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
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: FilledButton.icon(
                icon: const Icon(Icons.arrow_forward, size: 13),
                label: Text(
                  step.buttonLabel,
                  style: const TextStyle(fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
                onPressed: step.action(widget.nav),
                style: FilledButton.styleFrom(
                  backgroundColor: _gold,
                  foregroundColor: Colors.black87,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => setState(() {
                if (done) {
                  _done.remove(i);
                } else {
                  _done.add(i);
                }
              }),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                done ? 'Mark undone' : 'Mark done',
                style: TextStyle(
                  fontSize: 12,
                  color: done ? _muted : _green,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  List<_FilmStep> get _steps => [
        _FilmStep(
          icon: Icons.description_outlined,
          title: 'Write the Story',
          desc:
              'Write a short story or outline that sets the scene, characters, '
              'and arc of your film.',
          buttonLabel: 'Open Story Writer',
          action: (nav) => nav.goToStory,
        ),
        _FilmStep(
          icon: Icons.people_alt_outlined,
          title: 'Create Your Cast',
          desc: 'Build character profiles with appearance, voice, and story role.',
          buttonLabel: 'Open Character Studio',
          action: (nav) => nav.goToCharacters,
        ),
        _FilmStep(
          icon: Icons.view_module_outlined,
          title: 'Plan the Scenes',
          desc:
              'Break your story into scenes with locations, characters present, '
              'and mood.',
          buttonLabel: 'Open Scene Director',
          action: (nav) => nav.goToScenes,
        ),
        _FilmStep(
          icon: Icons.format_list_numbered,
          title: 'Generate a Shot List',
          desc:
              'Ask Movie Brain to turn your scenes into a detailed shot list '
              'ready for rendering.',
          buttonLabel: 'Open Movie Brain',
          hint: 'Type: "generate a shot list"',
          action: (nav) => nav.goToMovieBrain,
        ),
        _FilmStep(
          icon: Icons.cloud_upload_outlined,
          title: 'Build the Render Package',
          desc:
              'Package your shot list for Kaggle Cloud Render (free T4 GPU). '
              'No GPU needed on this laptop.',
          buttonLabel: 'Open Editor',
          hint: 'Use Render → Kaggle Package in the editor',
          action: (nav) => nav.goToEditor,
        ),
        _FilmStep(
          icon: Icons.cloud_download_outlined,
          title: 'Import Rendered Clips',
          desc:
              'After running the Kaggle notebook, import the rendered video '
              'clips back into the media library.',
          buttonLabel: 'Open Media Library',
          action: (nav) => nav.goToMedia,
        ),
        _FilmStep(
          icon: Icons.video_library_outlined,
          title: 'Assemble in the Editor',
          desc:
              'Arrange your clips in the timeline, add music, titles, and '
              'transitions.',
          buttonLabel: 'Open Editor',
          action: (nav) => nav.goToEditor,
        ),
        _FilmStep(
          icon: Icons.movie_filter_rounded,
          title: 'Finish and Export',
          desc: 'Set the export format and render your finished film.',
          buttonLabel: 'Open Editor',
          hint: 'Use Export in the editor toolbar',
          action: (nav) => nav.goToEditor,
        ),
      ];
}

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
  final VoidCallback Function(MakeFilmNav) action;
  final String? hint;
}
