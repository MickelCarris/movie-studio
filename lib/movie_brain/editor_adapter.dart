/// Editor capability adapter for Movie Brain central orchestration.
///
/// Wraps the existing Media Library / Movie Editor functionality (add clip,
/// trim clip, export) so the orchestrator can invoke real module actions
/// without duplicating code. The adapter is UI-independent: it receives
/// callbacks for state mutations so it can be tested with mocks and used by
/// the Media Library screen which owns the timeline state.

import 'package:http/http.dart' as http;

import '../media_library.dart';
import '../movie_brain.dart';
import '../movie_brain_core.dart';

/// Callback signatures used by the editor adapter to mutate Media Library
/// state. The screen supplies its private methods as these callbacks.
typedef AssetResolver = Future<MediaAsset?> Function(String reference);
typedef TimelineAdder = void Function(MediaAsset asset);
typedef ClipTrimmer = void Function(int clipId, double startSeconds, double endSeconds);
typedef ExportStarter = Future<void> Function();

/// Adapter that dispatches editor steps to real Media Library operations.
class EditorAdapter extends BrainCapabilityAdapter {
  EditorAdapter({
    required this.client,
    required this.resolveAsset,
    required this.addToTimeline,
    required this.setClipTrim,
    required this.startExport,
  });

  final http.Client client;
  final AssetResolver resolveAsset;
  final TimelineAdder addToTimeline;
  final ClipTrimmer setClipTrim;
  final ExportStarter startExport;

  @override
  bool supports(BrainModule module) => module == BrainModule.editor;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is! BrainEditorStep) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Editor adapter received a non-editor step.',
      );
    }

    switch (step.commandType) {
      case MovieBrainCommandType.addClip:
        return _executeAddClip(step);
      case MovieBrainCommandType.trimClip:
        return _executeTrimClip(step);
      case MovieBrainCommandType.exportSequence:
        return _executeExport(step);
      case MovieBrainCommandType.addStill:
        return BrainStepResult(
          stepId: step.id,
          status: ExecutionStatus.failed,
          message: 'add_still uses project-edit, not editor-step.',
        );
    }
  }

  Future<BrainStepResult> _executeAddClip(BrainEditorStep step) async {
    final reference = step.assetReference;
    if (reference == null || reference.isEmpty) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'No clip reference provided to add.',
      );
    }

    MediaAsset? asset;
    try {
      asset = await resolveAsset(reference).timeout(const Duration(seconds: 30));
    } on Exception {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Failed to resolve clip "$reference".',
      );
    }

    if (asset == null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Clip "$reference" not found in the media library.',
      );
    }

    addToTimeline(asset);
    return BrainStepResult(
      stepId: step.id,
      status: ExecutionStatus.completed,
      message: '${asset.filename} added to the edit sequence.',
      data: {
        'action': 'addClip',
        'assetId': asset.id,
        'filename': asset.filename,
      },
    );
  }

  Future<BrainStepResult> _executeTrimClip(BrainEditorStep step) async {
    final clipReference = step.clipReference;
    if (clipReference == null || clipReference.isEmpty) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'No clip reference provided to trim.',
      );
    }

    final start = step.startSeconds ?? 0.0;
    final end = step.endSeconds;
    if (end == null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'No end time provided for trim.',
      );
    }

    if (start < 0 || end <= start) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Invalid trim range: start must be >= 0 and less than end.',
      );
    }

    // Resolve the clip by reference. The screen's callback receives the
    // ordinal-based clip index (1-based) and applies the trim.
    int? clipIndex;
    if (clipReference.startsWith('ordinal:')) {
      final n = int.tryParse(clipReference.substring('ordinal:'.length));
      if (n == null || n < 1) {
        return BrainStepResult(
          stepId: step.id,
          status: ExecutionStatus.failed,
          message: 'Invalid clip reference "$clipReference".',
        );
      }
      clipIndex = n;
    } else {
      // Filename reference: the adapter cannot resolve timeline position
      // without access to the timeline. Report what we know.
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.blocked,
        message:
            'Trim by filename is not supported via central orchestration. '
            'Use "trim clip 1" (ordinal) or trim manually in the editor.',
        data: {
          'action': 'trimClip',
          'clipReference': clipReference,
          'startSeconds': start,
          'endSeconds': end,
        },
      );
    }

    setClipTrim(clipIndex - 1, start, end);
    return BrainStepResult(
      stepId: step.id,
      status: ExecutionStatus.completed,
      message:
          'Trimmed clip $clipIndex from ${start.toStringAsFixed(2)} to '
          '${end.toStringAsFixed(2)} seconds.',
      data: {
        'action': 'trimClip',
        'clipIndex': clipIndex,
        'startSeconds': start,
        'endSeconds': end,
      },
    );
  }

  Future<BrainStepResult> _executeExport(BrainEditorStep step) async {
    try {
      await startExport().timeout(const Duration(seconds: 30));
    } on Exception {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Export could not be started. Check the editor and backend.',
      );
    }
    return BrainStepResult(
      stepId: step.id,
      status: ExecutionStatus.completed,
      message: 'Export started. The backend will verify completion.',
      data: {'action': 'exportSequence'},
    );
  }
}
