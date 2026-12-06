/// Adapter that handles add_voiceover: calls the Edge-TTS backend endpoint,
/// then passes the resulting audio URL to the media-library importer so the
/// voiceover MP3 appears as a track the editor can use.
///
/// Edge-TTS is an UNOFFICIAL Microsoft API and is labelled TEST throughout
/// the UI. It is NOT suitable for monetised uploads.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../api_config.dart';
import '../movie_brain_core.dart';

/// Called after a successful synthesis to register the audio in the library.
/// Returns an error string on failure, null on success.
typedef VoiceoverImporter = Future<String?> Function({
  required String downloadUrl,
  required String suggestedName,
});

class VoiceoverAdapter extends BrainCapabilityAdapter {
  VoiceoverAdapter({required this.import});

  final VoiceoverImporter import;

  @override
  bool supports(BrainModule module) => module == BrainModule.voiceover;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is! BrainVoiceoverStep) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Voiceover adapter received an unexpected step.',
      );
    }

    // --- call backend ---
    final uri = ApiConfig.resolve('/voice/synthesise');
    final http.Response response;
    try {
      response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'text': step.text,
              'voice_id': step.voiceId,
              'rate': '+0%',
              'pitch': '+0Hz',
            }),
          )
          .timeout(const Duration(seconds: 60));
    } catch (e) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Voice synthesis failed: $e',
      );
    }

    if (response.statusCode != 201) {
      final detail = (() {
        try {
          return (jsonDecode(response.body) as Map?)?['detail'] as String?;
        } catch (_) {
          return null;
        }
      })();
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message:
            'Voice synthesis error (${response.statusCode}): ${detail ?? response.body}',
      );
    }

    final Map<String, dynamic> body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (e) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Could not parse synthesis response: $e',
      );
    }

    final downloadPath = body['download_url'] as String?;
    if (downloadPath == null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'No download URL in synthesis response.',
      );
    }

    final downloadUrl = ApiConfig.resolve(downloadPath).toString();
    // Create a short readable name from the first ~30 chars of the text
    final snippet = step.text.length > 30
        ? '${step.text.substring(0, 30)}…'
        : step.text;
    final suggestedName = 'VO – $snippet';

    final importError = await import(
      downloadUrl: downloadUrl,
      suggestedName: suggestedName,
    );
    if (importError != null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Synthesis succeeded but import failed: $importError',
      );
    }

    final voiceLabel = switch (step.voiceId) {
      'ta-IN-PallaviNeural' => 'Tamil (Female)',
      'ta-IN-ValluvarNeural' => 'Tamil (Male)',
      'en-US-AriaNeural' => 'English (Female)',
      'en-US-GuyNeural' => 'English (Male)',
      _ => step.voiceId,
    };

    return BrainStepResult(
      stepId: step.id,
      status: ExecutionStatus.completed,
      message:
          'Voiceover synthesised in $voiceLabel and added to the Audio library. '
          'Note: Edge-TTS is an unofficial API (TEST) — not for monetised uploads.',
    );
  }
}
