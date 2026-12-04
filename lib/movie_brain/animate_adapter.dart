/// Adapter that handles the make_scene action by opening the Animate screen.
library;

import '../movie_brain_core.dart';
import 'brain_hub.dart';

class AnimateAdapter extends BrainCapabilityAdapter {
  @override
  bool supports(BrainModule module) => module == BrainModule.animate;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is! BrainMakeSceneStep) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Animate adapter received an unexpected step.',
      );
    }
    MovieBrainHub.instance.openAnimateScreen?.call(
      sceneDescription: step.sceneDescription,
      characterIds: step.characterIds,
      background: step.background,
      durationSeconds: step.durationSeconds,
    );
    return BrainStepResult(
      stepId: step.id,
      status: ExecutionStatus.completed,
      message: 'Animate screen opened.',
    );
  }
}
