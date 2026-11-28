/// Project edit adapter: music, volume, fades, titles, credits, transitions,
/// speed, subtitles, export format, undo and redo.
///
/// The editor owns the project and applies each edit through [apply], which
/// returns null on success or a user-facing error. Success is only reported
/// when the editor confirms the change. Most edits finish at once; making
/// subtitles waits for offline Whisper, so the handler may return a Future.
library;

import 'dart:async';

import '../movie_brain_core.dart';

typedef ProjectEditHandler = FutureOr<String?> Function(
  String op,
  Map<String, dynamic> args,
);

class ProjectEditAdapter extends BrainCapabilityAdapter {
  ProjectEditAdapter({required this.apply});

  final ProjectEditHandler apply;

  @override
  bool supports(BrainModule module) => module == BrainModule.project;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is! BrainProjectEditStep) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Project adapter received a different kind of step.',
      );
    }
    final error = await apply(step.op, step.args);
    if (error != null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: error,
      );
    }
    return BrainStepResult(
      stepId: step.id,
      status: ExecutionStatus.completed,
      message: 'Done: ${step.description}',
    );
  }
}
