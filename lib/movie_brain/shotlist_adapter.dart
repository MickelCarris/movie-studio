/// Shot list adapter: asks the backend AI to break the current story (or an
/// idea) into numbered shots. The shot list is the input for Cloud Render.
library;

import '../movie_brain_core.dart';
import 'brain_ai_client.dart';

typedef ShotListReceiver = void Function(List<BrainShot> shots);
typedef ProviderGetter = BrainProvider Function();

class ShotlistAdapter extends BrainCapabilityAdapter {
  ShotlistAdapter({
    required this.ai,
    required this.provider,
    required this.onShotList,
  });

  final BrainAiClient ai;
  final ProviderGetter provider;
  final ShotListReceiver onShotList;

  @override
  bool supports(BrainModule module) => module == BrainModule.shotlist;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is! BrainShotlistStep) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Shot list adapter received a different step.',
      );
    }
    final story = context.currentStory;
    if ((story == null || story.trim().isEmpty) &&
        (step.idea == null || step.idea!.trim().isEmpty)) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'There\'s no story yet. Write a story first, or say what the '
            'shot list should be about.',
      );
    }
    try {
      final shots = await ai.shotlist(
        story: story,
        idea: step.idea,
        maxShots: step.maxShots,
        provider: provider(),
      );
      if (shots.isEmpty) {
        return BrainStepResult(
          stepId: step.id,
          status: ExecutionStatus.failed,
          message: 'The AI returned an empty shot list.',
        );
      }
      onShotList(shots);
      final seconds = shots.fold<double>(0, (sum, s) => sum + s.durationSeconds);
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.completed,
        message: 'Shot list ready: ${shots.length} shots, about '
            '${seconds.round()} seconds.',
        data: {'shots': shots.map((s) => s.toJson()).toList()},
      );
    } on BrainInterpreterException catch (error) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Shot list failed: ${error.message}',
      );
    }
  }
}
