/// Adapter that handles the make_film action by opening the Make Film screen.
library;

import '../movie_brain_core.dart';
import 'brain_hub.dart';

class MakeFilmAdapter extends BrainCapabilityAdapter {
  @override
  bool supports(BrainModule module) => module == BrainModule.makeFilm;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is! BrainMakeFilmStep) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Make Film adapter received an unexpected step.',
      );
    }
    MovieBrainHub.instance.openMakeFilmScreen?.call();
    return BrainStepResult(
      stepId: step.id,
      status: ExecutionStatus.completed,
      message: 'Make Film guide opened.',
    );
  }
}
