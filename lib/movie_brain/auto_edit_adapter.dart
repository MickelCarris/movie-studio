/// Automatic editing adapter: runs the existing Automatic Cinematic Editing
/// planner from a Movie Brain instruction. It only proposes a first cut; the
/// user still applies it from the Automatic Editing panel.
library;

import '../automatic_editing.dart';
import '../movie_brain_core.dart';

/// Runs the planner. Returns null on success or a user-facing error.
typedef AutoEditRunner = Future<String?> Function(
  double targetSeconds,
  EditingStyle style,
);

class AutoEditAdapter extends BrainCapabilityAdapter {
  AutoEditAdapter({required this.run});

  final AutoEditRunner run;

  @override
  bool supports(BrainModule module) => module == BrainModule.autoEdit;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is! BrainAutoEditStep) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Auto edit adapter received a different step.',
      );
    }
    final error = await run(step.targetDuration, step.style);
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
      message: 'Automatic first cut proposed. Review it in the Automatic '
          'Editing panel and apply it if you like it.',
    );
  }
}
