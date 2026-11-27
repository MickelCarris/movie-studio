/// Story Writer capability adapter for Movie Brain central orchestration.
///
/// Wraps the existing Story Writer backend (/generate-story) so the orchestrator
/// can generate real stories on the user's behalf. The adapter is UI-independent
/// and takes an http.Client so it can be tested with MockClient.

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../api_config.dart';
import '../movie_brain_core.dart';

/// Callback the screen supplies to receive the generated story text.
typedef StoryReceiver = void Function(String story, String? storyId);

/// Adapter that dispatches story steps to the real Story Writer backend.
class StoryAdapter extends BrainCapabilityAdapter {
  StoryAdapter({
    required this.client,
    required this.onStoryGenerated,
    this.timeoutSeconds = 180,
    this.provider,
  });

  /// Which AI writes the story ('ollama' or 'gemini'). Null lets the backend
  /// use its default, which is the local AI.
  final String? Function()? provider;

  final http.Client client;
  final StoryReceiver onStoryGenerated;
  final int timeoutSeconds;

  @override
  bool supports(BrainModule module) => module == BrainModule.story;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is! BrainStoryStep) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Story adapter received a non-story step.',
      );
    }

    if (step.idea.isEmpty) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'No story idea provided.',
      );
    }

    try {
      final response = await client
          .post(
            ApiConfig.generateStoryUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'title': step.title ?? 'Untitled Movie',
              'genre': step.genre ?? context.genre ?? 'Action',
              'duration': step.duration ?? context.targetDuration ?? '5 minutes',
              'idea': step.idea,
              'provider': ?provider?.call(),
            }),
          )
          .timeout(Duration(seconds: timeoutSeconds));

      if (response.statusCode != 200) {
        final detail = _extractDetail(response);
        return BrainStepResult(
          stepId: step.id,
          status: ExecutionStatus.failed,
          message: 'Story generation failed: $detail',
        );
      }

      final decoded = jsonDecode(response.body);
      final story = (decoded is Map<String, dynamic> && decoded['story'] is String)
          ? decoded['story'] as String
          : 'No story received.';

      final storyId = (decoded is Map<String, dynamic> && decoded['story_id'] is String)
          ? decoded['story_id'] as String
          : null;

      onStoryGenerated(story, storyId);

      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.completed,
        message: 'Story generated successfully.',
        data: {
          'action': 'generateStory',
          'story': story,
          'storyId': storyId,
        },
      );
    } on Exception catch (error) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Story generation failed: $error',
      );
    }
  }

  String _extractDetail(http.Response response) {
    try {
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic> && body['detail'] is String) {
        return body['detail'] as String;
      }
    } on FormatException {
      // Ignore, fall through to status code message.
    }
    return 'HTTP ${response.statusCode}';
  }
}
