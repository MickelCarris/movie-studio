/// Timeline capability adapter: remove, reorder and split clips, plus honest
/// "not available yet" results for volume, music and titles.
///
/// The Media Library screen owns the timeline and supplies callbacks. Each
/// callback returns null on success or a user-facing error message.
library;

import '../movie_brain_core.dart';

typedef ClipRemover = String? Function(int index);
typedef ClipMover = String? Function(int fromIndex, int toIndex);
typedef ClipSplitter = String? Function(int index, double atSeconds);
typedef TimelineLength = int Function();

class TimelineAdapter extends BrainCapabilityAdapter {
  TimelineAdapter({
    required this.timelineLength,
    required this.removeClip,
    required this.moveClip,
    required this.splitClip,
  });

  final TimelineLength timelineLength;
  final ClipRemover removeClip;
  final ClipMover moveClip;
  final ClipSplitter splitClip;

  @override
  bool supports(BrainModule module) => module == BrainModule.timeline;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is! BrainTimelineStep) {
      return _result(step, ExecutionStatus.failed,
          'Timeline adapter received a non-timeline step.');
    }

    switch (step.op) {
      case TimelineOp.setVolume:
      case TimelineOp.addMusic:
      case TimelineOp.addTitle:
        final feature = switch (step.op) {
          TimelineOp.setVolume => 'Changing volume',
          TimelineOp.addMusic => 'Adding music',
          _ => 'Adding titles',
        };
        return _result(
          step,
          ExecutionStatus.blocked,
          '$feature is understood but the editor and exporter can\'t do it '
          'yet. Nothing was changed.',
        );
      case TimelineOp.remove:
      case TimelineOp.reorder:
      case TimelineOp.split:
        break;
    }

    final length = timelineLength();
    final position = step.clipPosition;
    if (position == null || position < 1 || position > length) {
      return _result(step, ExecutionStatus.failed,
          'There is no clip ${position ?? '?'} in the sequence.');
    }
    final index = position - 1;

    String? error;
    String done;
    switch (step.op) {
      case TimelineOp.remove:
        error = removeClip(index);
        done = 'Removed clip $position from the sequence.';
      case TimelineOp.reorder:
        final to = step.toPosition;
        if (to == null || to < 1 || to > length) {
          return _result(step, ExecutionStatus.failed,
              'Position ${to ?? '?'} is outside the sequence.');
        }
        error = moveClip(index, to - 1);
        done = 'Moved clip $position to position $to.';
      case TimelineOp.split:
        final at = step.atSeconds;
        if (at == null) {
          return _result(step, ExecutionStatus.failed, 'No split time given.');
        }
        error = splitClip(index, at);
        done = 'Split clip $position at ${at.toStringAsFixed(2)} seconds.';
      default:
        return _result(step, ExecutionStatus.failed, 'Unsupported operation.');
    }

    if (error != null) return _result(step, ExecutionStatus.failed, error);
    return _result(step, ExecutionStatus.completed, done);
  }

  BrainStepResult _result(BrainStep step, ExecutionStatus status, String message) =>
      BrainStepResult(stepId: step.id, status: status, message: message);
}
