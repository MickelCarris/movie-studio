/// Export capability adapter for Movie Brain central orchestration.
///
/// Wraps the Media Library export functionality so the orchestrator can
/// trigger a real export without duplicating code. The adapter is UI-independent:
/// it receives callbacks for state checks and export startup so it can be tested
/// with mocks and used by the Media Library screen which owns the timeline state.

import 'package:http/http.dart' as http;

import '../movie_brain_core.dart';

/// Callback signatures used by the export adapter.
typedef ExportStarter = Future<void> Function();
typedef IsTimelineEmpty = bool Function();

/// Adapter that dispatches export steps to the Media Library export operation.
class ExportAdapter extends BrainCapabilityAdapter {
  ExportAdapter({
    required this.client,
    required this.startExport,
    required this.isTimelineEmpty,
  });

  final http.Client client;
  final ExportStarter startExport;
  final IsTimelineEmpty isTimelineEmpty;

  @override
  bool supports(BrainModule module) => module == BrainModule.export;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is! BrainExportStep) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Export adapter received a non-export step.',
      );
    }

    if (isTimelineEmpty()) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Add at least one clip to the sequence before exporting.',
      );
    }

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
