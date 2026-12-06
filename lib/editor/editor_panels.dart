/// Editor panels for sound, music, titles and export format.
///
/// The panels never change data on their own. They call:
/// - [EditActions.commit] for a one-shot change (recorded for undo),
/// - [EditActions.begin] when a slider drag starts (records once), then
/// - [EditActions.live] for each slider tick (not recorded).
library;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'project_model.dart';

class EditActions {
  const EditActions({
    required this.commit,
    required this.begin,
    required this.live,
  });

  final void Function(VoidCallback change) commit;
  final VoidCallback begin;
  final void Function(VoidCallback change) live;
}

const _fadeChoices = <double>[0, 0.5, 1, 2, 3, 5];
const _transitionChoices = <double>[0.5, 1, 1.5, 2, 3];

String secondsLabel(double value) => value == 0
    ? 'None'
    : '${value % 1 == 0 ? value.toStringAsFixed(0) : value.toStringAsFixed(1)} s';

Widget _dropdown<T>({
  required Key key,
  required String label,
  required T value,
  required List<T> items,
  required String Function(T) itemLabel,
  required ValueChanged<T> onChanged,
}) {
  return SizedBox(
    width: 160,
    child: DropdownButtonFormField<T>(
      key: key,
      initialValue: items.contains(value) ? value : items.first,
      isDense: true,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        for (final item in items)
          DropdownMenuItem(value: item, child: Text(itemLabel(item))),
      ],
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    ),
  );
}

/// Volume, mute, speed, reverse, fades and the transition into the next clip.
/// For still-image clips [isStill] replaces speed/reverse with a camera-move
/// dropdown.
class ClipEffectsEditor extends StatelessWidget {
  const ClipEffectsEditor({
    super.key,
    required this.clipId,
    required this.effects,
    required this.isLast,
    required this.actions,
    this.isStill = false,
    this.trimmedSeconds,
  });

  final int clipId;
  final ClipEffects effects;
  final bool isLast;
  final EditActions actions;
  final bool isStill;

  /// The clip's trimmed length (before speed), to warn about long reverses.
  final double? trimmedSeconds;

  String get _summary {
    final parts = <String>[
      effects.muted ? 'Muted' : 'Volume ${effects.volumePercent.round()}%',
      if (isStill && effects.stillMove != StillMove.none)
        effects.stillMove.label
      else if (!isStill && effects.speed != 1)
        speedLabel(effects.speed),
      if (!isStill && effects.reversed) 'reversed',
      if (effects.fadeInSeconds > 0)
        'fade in ${secondsLabel(effects.fadeInSeconds)}',
      if (effects.fadeOutSeconds > 0)
        'fade out ${secondsLabel(effects.fadeOutSeconds)}',
      if (!isLast && effects.transition != ClipTransition.cut)
        '${effects.transition.label.toLowerCase()} to next',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      key: ValueKey('clip-effects-$clipId'),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      dense: true,
      title: Text(
        isStill ? 'Sound, camera move, fades & transition' : 'Sound, speed, fades & transition',
        style: const TextStyle(fontSize: 13),
      ),
      subtitle: Text(
        _summary,
        style: const TextStyle(fontSize: 11, color: Colors.white60),
      ),
      children: [
        Row(
          children: [
            const SizedBox(
              width: 64,
              child: Text('Volume', style: TextStyle(fontSize: 12)),
            ),
            Expanded(
              child: Slider(
                key: ValueKey('clip-volume-$clipId'),
                value: effects.volumePercent,
                min: 0,
                max: 200,
                divisions: 40,
                label: '${effects.volumePercent.round()}%',
                onChangeStart: (_) => actions.begin(),
                onChanged: effects.muted
                    ? null
                    : (value) =>
                          actions.live(() => effects.volumePercent = value),
              ),
            ),
            SizedBox(
              width: 44,
              child: Text('${effects.volumePercent.round()}%'),
            ),
            const SizedBox(width: 6),
            FilterChip(
              key: ValueKey('clip-mute-$clipId'),
              label: const Text('Mute'),
              selected: effects.muted,
              onSelected: (value) =>
                  actions.commit(() => effects.muted = value),
            ),
          ],
        ),
        if (isStill)
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              _dropdown<StillMove>(
                key: ValueKey('clip-still-move-$clipId'),
                label: 'Camera move',
                value: effects.stillMove,
                items: StillMove.values,
                itemLabel: (v) => v.label,
                onChanged: (value) =>
                    actions.commit(() => effects.stillMove = value),
              ),
            ],
          )
        else
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _dropdown<double>(
                key: ValueKey('clip-speed-$clipId'),
                label: 'Speed',
                value: effects.speed,
                // Movie Brain can set speeds between the presets (e.g. 2.5×).
                items: ({...clipSpeeds, effects.speed}.toList()..sort()),
                itemLabel: speedLabel,
                onChanged: (value) =>
                    actions.commit(() => effects.speed = value),
              ),
              FilterChip(
                key: ValueKey('clip-reverse-$clipId'),
                label: const Text('Reverse'),
                selected: effects.reversed,
                onSelected: (value) =>
                    actions.commit(() => effects.reversed = value),
              ),
              if (effects.reversed &&
                  (trimmedSeconds ?? 0) > maxReverseSeconds + 0.01)
                Text(
                  'Trim to ${maxReverseSeconds.toStringAsFixed(0)} s or less '
                  'to export it reversed.',
                  key: ValueKey('clip-reverse-warning-$clipId'),
                  style: const TextStyle(
                    fontSize: 11,
                    color: Colors.orangeAccent,
                  ),
                ),
            ],
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            _dropdown<double>(
              key: ValueKey('clip-fade-in-$clipId'),
              label: 'Fade in',
              value: effects.fadeInSeconds,
              items: _fadeChoices,
              itemLabel: secondsLabel,
              onChanged: (value) =>
                  actions.commit(() => effects.fadeInSeconds = value),
            ),
            _dropdown<double>(
              key: ValueKey('clip-fade-out-$clipId'),
              label: 'Fade out',
              value: effects.fadeOutSeconds,
              items: _fadeChoices,
              itemLabel: secondsLabel,
              onChanged: (value) =>
                  actions.commit(() => effects.fadeOutSeconds = value),
            ),
            if (!isLast) ...[
              _dropdown<ClipTransition>(
                key: ValueKey('clip-transition-$clipId'),
                label: 'Into next clip',
                value: effects.transition,
                items: ClipTransition.values,
                itemLabel: (value) => value.label,
                onChanged: (value) =>
                    actions.commit(() => effects.transition = value),
              ),
              if (effects.transition != ClipTransition.cut)
                _dropdown<double>(
                  key: ValueKey('clip-transition-seconds-$clipId'),
                  label: 'Transition length',
                  value: effects.transitionSeconds,
                  items: _transitionChoices,
                  itemLabel: secondsLabel,
                  onChanged: (value) =>
                      actions.commit(() => effects.transitionSeconds = value),
                ),
            ],
          ],
        ),
      ],
    );
  }
}

/// Background music: import, pick, and set volume, range, fades and loop.
class MusicPanel extends StatelessWidget {
  const MusicPanel({
    super.key,
    required this.audioAssets,
    required this.music,
    required this.movieSeconds,
    required this.isUploading,
    required this.onImport,
    required this.onUse,
    required this.onRemove,
    required this.actions,
  });

  final List<AudioAsset> audioAssets;
  final MusicTrack? music;
  final double movieSeconds;
  final bool isUploading;
  final VoidCallback onImport;
  final ValueChanged<AudioAsset> onUse;
  final VoidCallback onRemove;
  final EditActions actions;

  @override
  Widget build(BuildContext context) {
    final track = music;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.music_note_outlined),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'MUSIC',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('importMusicButton'),
                  onPressed: isUploading ? null : onImport,
                  icon: isUploading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.library_music_outlined, size: 18),
                  label: Text(isUploading ? 'Importing...' : 'Import music'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Background music plays under the video. Clip sound stays unless you lower or mute it.',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
            if (audioAssets.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'No music yet. Import an MP3, WAV, M4A, OGG or FLAC file.',
                ),
              )
            else
              for (final audio in audioAssets)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    track?.audioId == audio.id
                        ? Icons.check_circle
                        : Icons.audiotrack,
                    color: track?.audioId == audio.id
                        ? Colors.green.shade300
                        : null,
                  ),
                  title: Text(
                    audio.filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${audio.durationSeconds.toStringAsFixed(1)} sec',
                  ),
                  trailing: track?.audioId == audio.id
                      ? const Text('In movie')
                      : TextButton(
                          key: ValueKey('useMusic-${audio.id}'),
                          onPressed: () => onUse(audio),
                          child: const Text('Use as music'),
                        ),
                ),
            if (track != null) ..._trackControls(context, track),
          ],
        ),
      ),
    );
  }

  List<Widget> _trackControls(BuildContext context, MusicTrack track) {
    final end = track.endSeconds;
    return [
      const Divider(),
      Text(
        "Music: ${track.filename}",
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      Row(
        children: [
          const SizedBox(
            width: 64,
            child: Text('Volume', style: TextStyle(fontSize: 12)),
          ),
          Expanded(
            child: Slider(
              key: const Key('musicVolume'),
              value: track.volumePercent,
              min: 0,
              max: 200,
              divisions: 40,
              label: '${track.volumePercent.round()}%',
              onChangeStart: (_) => actions.begin(),
              onChanged: (value) =>
                  actions.live(() => track.volumePercent = value),
            ),
          ),
          SizedBox(width: 44, child: Text('${track.volumePercent.round()}%')),
        ],
      ),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          _SecondsField(
            key: const Key('musicStart'),
            label: 'Starts at (s)',
            value: track.startSeconds,
            onSubmitted: (value) => actions.commit(
              () =>
                  track.startSeconds = clampDouble(value ?? 0, 0, movieSeconds),
            ),
          ),
          _SecondsField(
            key: const Key('musicEnd'),
            label: 'Ends at (s, empty = end)',
            value: end,
            onSubmitted: (value) =>
                actions.commit(() => track.endSeconds = value),
          ),
          _dropdown<double>(
            key: const Key('musicFadeIn'),
            label: 'Fade in',
            value: track.fadeInSeconds,
            items: _fadeChoices,
            itemLabel: secondsLabel,
            onChanged: (value) =>
                actions.commit(() => track.fadeInSeconds = value),
          ),
          _dropdown<double>(
            key: const Key('musicFadeOut'),
            label: 'Fade out',
            value: track.fadeOutSeconds,
            items: _fadeChoices,
            itemLabel: secondsLabel,
            onChanged: (value) =>
                actions.commit(() => track.fadeOutSeconds = value),
          ),
        ],
      ),
      Row(
        children: [
          Switch(
            key: const Key('musicLoop'),
            value: track.loop,
            onChanged: (value) => actions.commit(() => track.loop = value),
          ),
          const Expanded(
            child: Text('Repeat the music if it is shorter than the movie'),
          ),
          TextButton.icon(
            key: const Key('removeMusic'),
            onPressed: onRemove,
            icon: const Icon(Icons.close, size: 16),
            label: const Text('Remove music'),
          ),
        ],
      ),
    ];
  }
}

/// A small number field that applies its value when editing finishes.
class _SecondsField extends StatefulWidget {
  const _SecondsField({
    super.key,
    required this.label,
    required this.value,
    required this.onSubmitted,
  });

  final String label;
  final double? value;
  final ValueChanged<double?> onSubmitted;

  @override
  State<_SecondsField> createState() => _SecondsFieldState();
}

class _SecondsFieldState extends State<_SecondsField> {
  late final TextEditingController _controller = TextEditingController(
    text: _text(widget.value),
  );
  final FocusNode _focus = FocusNode();

  static String _text(double? value) =>
      value == null ? '' : value.toStringAsFixed(1);

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _submit();
    });
  }

  @override
  void didUpdateWidget(covariant _SecondsField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_focus.hasFocus && oldWidget.value != widget.value) {
      _controller.text = _text(widget.value);
    }
  }

  void _submit() {
    final text = _controller.text.trim();
    final value = text.isEmpty ? null : double.tryParse(text);
    if (text.isNotEmpty && (value == null || !value.isFinite || value < 0)) {
      _controller.text = _text(widget.value);
      return;
    }
    if (value != widget.value) widget.onSubmitted(value);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 170,
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: widget.label, isDense: true),
        onSubmitted: (_) => _submit(),
      ),
    );
  }
}

/// Titles and end credits drawn over the video.
class TitlesPanel extends StatelessWidget {
  const TitlesPanel({
    super.key,
    required this.titles,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.enabled,
  });

  final List<TitleOverlay> titles;
  final ValueChanged<String> onAdd;
  final ValueChanged<TitleOverlay> onEdit;
  final ValueChanged<TitleOverlay> onDelete;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final sorted = [...titles]
      ..sort((a, b) => a.startSeconds.compareTo(b.startSeconds));
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Icon(Icons.title),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: const Text(
                    'TITLES & CREDITS',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
                TextButton.icon(
                  key: const Key('addTitleButton'),
                  onPressed: enabled ? () => onAdd('title') : null,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Title'),
                ),
                TextButton.icon(
                  key: const Key('addCreditsButton'),
                  onPressed: enabled ? () => onAdd('credits') : null,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('End credits'),
                ),
              ],
            ),
            if (!enabled)
              const Text(
                'Add clips to the sequence first.',
                style: TextStyle(color: Colors.white60),
              )
            else if (sorted.isEmpty)
              const Text(
                'No titles yet.',
                style: TextStyle(color: Colors.white60),
              ),
            for (final title in sorted)
              ListTile(
                key: ValueKey('title-${title.id}'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: _parseColor(title.color),
                    border: Border.all(color: Colors.white38),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                title: Text(
                  title.text.replaceAll('\n', ' / '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${title.isCredits ? 'Scrolling credits' : '${title.position}, ${title.size}'}'
                  ' · ${title.startSeconds.toStringAsFixed(1)}s for '
                  '${title.durationSeconds.toStringAsFixed(1)}s',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Edit',
                      onPressed: () => onEdit(title),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      onPressed: () => onDelete(title),
                      icon: const Icon(Icons.delete_outline, size: 18),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Color _parseColor(String hex) {
  final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16) ?? 0xFFFFFF;
  return Color(0xFF000000 | value);
}

/// Dialog to create or edit a title. Returns the edited copy, or null.
Future<TitleOverlay?> showTitleEditor(
  BuildContext context, {
  required TitleOverlay initial,
  required double movieSeconds,
}) {
  final text = TextEditingController(text: initial.text);
  final start = TextEditingController(
    text: initial.startSeconds.toStringAsFixed(1),
  );
  final duration = TextEditingController(
    text: initial.durationSeconds.toStringAsFixed(1),
  );
  var position = initial.position;
  var size = initial.size;
  var color = initial.color;
  var fade = initial.fadeSeconds;
  String? error;

  return showDialog<TitleOverlay>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        void save() {
          final s = double.tryParse(start.text.trim());
          final d = double.tryParse(duration.text.trim());
          if (text.text.trim().isEmpty) {
            setState(() => error = 'Type the title text.');
            return;
          }
          if (s == null || s < 0 || s >= movieSeconds) {
            setState(
              () => error =
                  'Start must be between 0 and ${movieSeconds.toStringAsFixed(1)} seconds.',
            );
            return;
          }
          if (d == null || d <= 0 || d > 120) {
            setState(
              () => error = 'Duration must be between 0.1 and 120 seconds.',
            );
            return;
          }
          Navigator.of(context).pop(
            TitleOverlay(
              id: initial.id,
              text: text.text.trim(),
              startSeconds: s,
              durationSeconds: d,
              position: position,
              size: size,
              color: color,
              fadeSeconds: fade,
              kind: initial.kind,
            ),
          );
        }

        return AlertDialog(
          title: Text(initial.isCredits ? 'End credits' : 'Title'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    key: const Key('titleText'),
                    controller: text,
                    autofocus: true,
                    maxLines: initial.isCredits ? 6 : 2,
                    maxLength: 400,
                    decoration: InputDecoration(
                      labelText: initial.isCredits
                          ? 'Credits (one line per name)'
                          : 'Text',
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('titleStart'),
                          controller: start,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Starts at (s)',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          key: const Key('titleDuration'),
                          controller: duration,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Duration (s)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!initial.isCredits) ...[
                    const Text('Position'),
                    SegmentedButton<String>(
                      segments: [
                        for (final p in titlePositions)
                          ButtonSegment(value: p, label: Text(p)),
                      ],
                      selected: {position},
                      onSelectionChanged: (value) =>
                          setState(() => position = value.first),
                    ),
                    const SizedBox(height: 8),
                    const Text('Size'),
                    SegmentedButton<String>(
                      segments: [
                        for (final s in titleSizes)
                          ButtonSegment(value: s, label: Text(s)),
                      ],
                      selected: {size},
                      onSelectionChanged: (value) =>
                          setState(() => size = value.first),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Text('Fade'),
                        const SizedBox(width: 12),
                        DropdownButton<double>(
                          value: fade,
                          items: [
                            for (final f in const [0.0, 0.5, 1.0, 2.0])
                              DropdownMenuItem(
                                value: f,
                                child: Text(secondsLabel(f)),
                              ),
                          ],
                          onChanged: (value) =>
                              setState(() => fade = value ?? fade),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  const Text('Colour'),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final entry in titleColors.entries)
                        Tooltip(
                          message: entry.key,
                          child: InkWell(
                            key: ValueKey('titleColor-${entry.key}'),
                            onTap: () => setState(() => color = entry.value),
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: _parseColor(entry.value),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: color == entry.value
                                      ? Colors.white
                                      : Colors.white24,
                                  width: color == entry.value ? 3 : 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('saveTitle'),
              onPressed: save,
              child: const Text('Save'),
            ),
          ],
        );
      },
    ),
  );
}

/// Export format: YouTube 16:9 or Shorts 9:16, 720p/1080p, bars or crop.
class ExportPresetPicker extends StatelessWidget {
  const ExportPresetPicker({
    super.key,
    required this.preset,
    required this.onChanged,
    this.enabled = true,
  });

  final ExportPreset preset;
  final ValueChanged<ExportPreset> onChanged;
  final bool enabled;

  ExportPreset _with({String? resolution, String? aspect, String? fit}) =>
      ExportPreset(
        resolution: resolution ?? preset.resolution,
        aspect: aspect ?? preset.aspect,
        fit: fit ?? preset.fit,
      );

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SegmentedButton<String>(
          key: const Key('exportAspect'),
          segments: const [
            ButtonSegment(
              value: '16:9',
              label: Text('YouTube 16:9'),
              icon: Icon(Icons.crop_landscape),
            ),
            ButtonSegment(
              value: '9:16',
              label: Text('Shorts 9:16'),
              icon: Icon(Icons.crop_portrait),
            ),
          ],
          selected: {preset.aspect},
          onSelectionChanged: enabled
              ? (v) => onChanged(_with(aspect: v.first))
              : null,
        ),
        SegmentedButton<String>(
          key: const Key('exportResolution'),
          segments: const [
            ButtonSegment(value: '720p', label: Text('720p')),
            ButtonSegment(value: '1080p', label: Text('1080p')),
          ],
          selected: {preset.resolution},
          onSelectionChanged: enabled
              ? (v) => onChanged(_with(resolution: v.first))
              : null,
        ),
        SegmentedButton<String>(
          key: const Key('exportFit'),
          segments: const [
            ButtonSegment(value: 'pad', label: Text('Fit (bars)')),
            ButtonSegment(value: 'crop', label: Text('Fill (crop)')),
          ],
          selected: {preset.fit},
          onSelectionChanged: enabled
              ? (v) => onChanged(_with(fit: v.first))
              : null,
        ),
      ],
    );
  }
}

/// Offline subtitles: generate with Whisper, edit, burn in or download .srt.
class SubtitlesPanel extends StatelessWidget {
  const SubtitlesPanel({
    super.key,
    required this.lines,
    required this.language,
    required this.burnIn,
    required this.busy,
    required this.status,
    required this.statusIsError,
    required this.enabled,
    required this.onLanguage,
    required this.onGenerate,
    required this.onDownload,
    required this.onAddLine,
    required this.onBurnIn,
    required this.onDelete,
    required this.actions,
  });

  final List<SubtitleLine> lines;
  final String language;
  final bool burnIn;
  final bool busy;
  final String status;
  final bool statusIsError;
  final bool enabled;
  final ValueChanged<String> onLanguage;
  final VoidCallback onGenerate;
  final VoidCallback onDownload;
  final VoidCallback onAddLine;
  final ValueChanged<bool> onBurnIn;
  final ValueChanged<SubtitleLine> onDelete;
  final EditActions actions;

  @override
  Widget build(BuildContext context) {
    final sorted = [...lines]
      ..sort((a, b) => a.startSeconds.compareTo(b.startSeconds));
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.closed_caption_outlined),
                SizedBox(width: 8),
                Text(
                  'SUBTITLES',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.1,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Made offline on this computer with Whisper (free). Check and edit '
              'the lines, then burn them into the video or download an .srt file.',
              style: TextStyle(fontSize: 12, color: Colors.white60),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<String>(
                    key: const Key('subtitleLanguage'),
                    initialValue: language,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Spoken language',
                      isDense: true,
                    ),
                    items: [
                      for (final entry in subtitleLanguages.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (value) => onLanguage(value ?? 'auto'),
                  ),
                ),
                FilledButton.icon(
                  key: const Key('generateSubtitles'),
                  onPressed: enabled && !busy ? onGenerate : null,
                  icon: busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.subtitles_outlined, size: 18),
                  label: Text(
                    busy
                        ? 'Listening...'
                        : (lines.isEmpty ? 'Make subtitles' : 'Make again'),
                  ),
                ),
                OutlinedButton.icon(
                  key: const Key('downloadSrt'),
                  onPressed: lines.isEmpty || busy ? null : onDownload,
                  icon: const Icon(Icons.download, size: 18),
                  label: const Text('Download .srt'),
                ),
              ],
            ),
            if (busy)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Whisper is listening to the movie. On this laptop that takes '
                  'about as long as the movie itself.',
                  style: TextStyle(fontSize: 11, color: Colors.white60),
                ),
              ),
            if (status.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  status,
                  key: const Key('subtitleStatus'),
                  style: TextStyle(
                    fontSize: 12,
                    color: statusIsError
                        ? Theme.of(context).colorScheme.error
                        : Colors.green.shade300,
                  ),
                ),
              ),
            if (lines.isNotEmpty) ...[
              Row(
                children: [
                  Switch(
                    key: const Key('burnSubtitles'),
                    value: burnIn,
                    onChanged: onBurnIn,
                  ),
                  const Expanded(
                    child: Text('Burn subtitles into the exported video'),
                  ),
                ],
              ),
              for (final line in sorted)
                _SubtitleLineTile(
                  key: ObjectKey(line),
                  line: line,
                  actions: actions,
                  onDelete: () => onDelete(line),
                ),
            ],
            if (enabled)
              TextButton.icon(
                key: const Key('addSubtitleLine'),
                onPressed: busy ? null : onAddLine,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add a line'),
              ),
          ],
        ),
      ),
    );
  }
}

class _SubtitleLineTile extends StatefulWidget {
  const _SubtitleLineTile({
    super.key,
    required this.line,
    required this.actions,
    required this.onDelete,
  });

  final SubtitleLine line;
  final EditActions actions;
  final VoidCallback onDelete;

  @override
  State<_SubtitleLineTile> createState() => _SubtitleLineTileState();
}

class _SubtitleLineTileState extends State<_SubtitleLineTile> {
  late final TextEditingController _text = TextEditingController(
    text: widget.line.text,
  );
  late final TextEditingController _start = TextEditingController(
    text: widget.line.startSeconds.toStringAsFixed(1),
  );
  late final TextEditingController _end = TextEditingController(
    text: widget.line.endSeconds.toStringAsFixed(1),
  );
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  void _commit() {
    final text = _text.text.trim();
    final start = double.tryParse(_start.text.trim());
    final end = double.tryParse(_end.text.trim());
    final line = widget.line;
    if (text.isEmpty ||
        start == null ||
        end == null ||
        start < 0 ||
        end <= start) {
      _text.text = line.text;
      _start.text = line.startSeconds.toStringAsFixed(1);
      _end.text = line.endSeconds.toStringAsFixed(1);
      return;
    }
    if (text == line.text &&
        start == line.startSeconds &&
        end == line.endSeconds) {
      return;
    }
    widget.actions.commit(() {
      line.text = text;
      line.startSeconds = start;
      line.endSeconds = end;
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _start.dispose();
    _end.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            SizedBox(
              width: 58,
              child: TextField(
                controller: _start,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'From',
                  isDense: true,
                ),
                onSubmitted: (_) => _commit(),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 58,
              child: TextField(
                controller: _end,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'To',
                  isDense: true,
                ),
                onSubmitted: (_) => _commit(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: ValueKey('subtitleText-${widget.line.hashCode}'),
                controller: _text,
                maxLength: 500,
                decoration: const InputDecoration(
                  isDense: true,
                  counterText: '',
                ),
                onSubmitted: (_) => _commit(),
              ),
            ),
            IconButton(
              tooltip: 'Delete line',
              onPressed: widget.onDelete,
              icon: const Icon(Icons.delete_outline, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cinematic finish controls: letterbox, colour grade, film grain,
/// whole-movie fade in/out, and loudness normalisation.
class CinematicFinishPanel extends StatelessWidget {
  const CinematicFinishPanel({
    super.key,
    required this.config,
    required this.onChanged,
    this.enabled = true,
    this.portrait = false,
  });

  final CinematicFinishConfig config;
  final ValueChanged<CinematicFinishConfig> onChanged;
  final bool enabled;
  /// True when the export aspect is 9:16 (portrait). The letterbox option is
  /// silently skipped by the backend for portrait exports, so the chip is
  /// disabled with a tooltip.
  final bool portrait;

  static const _gradeLabels = {
    CinematicFinishConfig.kNone: 'None',
    CinematicFinishConfig.kWarm: 'Warm',
    CinematicFinishConfig.kCold: 'Cold',
    CinematicFinishConfig.kNeutralFilm: 'Neutral film',
  };

  static const _fadeSecs = <double>[0, 0.5, 1, 2, 3];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'CINEMATIC FINISH',
          style: Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Tooltip(
              message: portrait
                  ? 'Not available for 9:16 portrait exports'
                  : '',
              child: _chip(
                key: const Key('cinLetterbox'),
                label: '2.39:1 letterbox',
                active: config.letterbox && !portrait,
                onTap: (enabled && !portrait)
                    ? () => onChanged(config.copyWith(letterbox: !config.letterbox))
                    : null,
              ),
            ),
            _chip(
              key: const Key('cinGrain'),
              label: 'Film grain',
              active: config.grain,
              onTap: enabled
                  ? () => onChanged(config.copyWith(grain: !config.grain))
                  : null,
            ),
            _chip(
              key: const Key('cinLoudness'),
              label: 'Loudness norm',
              active: config.loudnessNormalize,
              onTap: enabled
                  ? () => onChanged(
                        config.copyWith(loudnessNormalize: !config.loudnessNormalize),
                      )
                  : null,
            ),
          ],
        ),
        const SizedBox(height: 8),
        // Colour grade + fade controls: each label+control pair as a Wrap item
        // so they wrap to the next line at narrow widths instead of overflowing.
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Grade'),
                const SizedBox(width: 6),
                SizedBox(
                  width: 110,
                  child: DropdownButton<String>(
                    key: const Key('cinColorGrade'),
                    isExpanded: true,
                    isDense: true,
                    value: config.colorGrade,
                    items: [
                      for (final e in _gradeLabels.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: enabled
                        ? (v) => onChanged(config.copyWith(colorGrade: v ?? config.colorGrade))
                        : null,
                  ),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Fade in'),
                const SizedBox(width: 6),
                SizedBox(
                  width: 76,
                  child: DropdownButton<double>(
                    key: const Key('cinFadeIn'),
                    isExpanded: true,
                    isDense: true,
                    value: config.fadeInSeconds,
                    items: [
                      for (final f in _fadeSecs)
                        DropdownMenuItem(value: f, child: Text(secondsLabel(f))),
                    ],
                    onChanged: enabled
                        ? (v) =>
                              onChanged(config.copyWith(fadeInSeconds: v ?? config.fadeInSeconds))
                        : null,
                  ),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Fade out'),
                const SizedBox(width: 6),
                SizedBox(
                  width: 76,
                  child: DropdownButton<double>(
                    key: const Key('cinFadeOut'),
                    isExpanded: true,
                    isDense: true,
                    value: config.fadeOutSeconds,
                    items: [
                      for (final f in _fadeSecs)
                        DropdownMenuItem(value: f, child: Text(secondsLabel(f))),
                    ],
                    onChanged: enabled
                        ? (v) =>
                              onChanged(config.copyWith(fadeOutSeconds: v ?? config.fadeOutSeconds))
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
        if (config.hasEffect) ...[
          const SizedBox(height: 8),
          _effectPreview(context),
        ],
      ],
    );
  }

  Widget _chip({
    required Key key,
    required String label,
    required bool active,
    required VoidCallback? onTap,
  }) {
    return FilterChip(
      key: key,
      label: Text(label),
      selected: active,
      onSelected: onTap == null ? null : (_) => onTap(),
    );
  }

  Widget _effectPreview(BuildContext context) {
    final parts = <String>[];
    if (config.colorGrade != CinematicFinishConfig.kNone) {
      parts.add(_gradeLabels[config.colorGrade]!);
    }
    if (config.letterbox) parts.add('2.39:1');
    if (config.grain) parts.add('grain');
    if (config.fadeInSeconds > 0) parts.add('fade in ${secondsLabel(config.fadeInSeconds)}');
    if (config.fadeOutSeconds > 0) parts.add('fade out ${secondsLabel(config.fadeOutSeconds)}');
    if (config.loudnessNormalize) parts.add('loudness norm');
    return Text(
      'Applied at export: ${parts.join(' · ')}',
      key: const Key('cinEffectPreview'),
      style: Theme.of(context).textTheme.bodySmall,
    );
  }
}
