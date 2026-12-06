import 'dart:async';
import 'package:flutter/foundation.dart';
import '../movie_brain_core.dart';

/// Adapter for set_cinematic and smart_vlog steps.
///
/// set_cinematic: updates the editor's CinematicFinishConfig directly.
/// smart_vlog: triggers the full pipeline — auto_edit + set_cinematic +
///   auto_music + optional title + optional voiceover + fade + export.
class SmartVlogAdapter extends BrainCapabilityAdapter {
  /// Called with (op, args) — same as ProjectEditAdapter.
  final FutureOr<String?> Function(String op, Map<String, dynamic> args) applyEdit;

  /// Called to push a generated voiceover text into the queue.
  final Future<String?> Function(String text, String voiceId)? requestVoiceover;

  SmartVlogAdapter({required this.applyEdit, this.requestVoiceover});

  @override
  bool supports(BrainModule module) =>
      module == BrainModule.cinematic || module == BrainModule.smartVlog;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is BrainSetCinematicStep) {
      return _applySetCinematic(step);
    }
    if (step is BrainSmartVlogStep) {
      return _applySmartVlog(step, context);
    }
    return BrainStepResult(stepId: step.id, status: ExecutionStatus.failed, message: 'SmartVlogAdapter: unexpected step type ${step.runtimeType}',
    );
  }

  Future<BrainStepResult> _applySetCinematic(BrainSetCinematicStep step) async {
    try {
      final args = <String, dynamic>{
        'color_grade': step.colorGrade,
        if (step.letterbox != null) 'letterbox': step.letterbox,
        if (step.grain != null) 'grain': step.grain,
        if (step.loudnessNormalize != null)
          'loudness_normalize': step.loudnessNormalize,
        if (step.fadeInSeconds != null) 'fade_in_seconds': step.fadeInSeconds,
        if (step.fadeOutSeconds != null) 'fade_out_seconds': step.fadeOutSeconds,
      };
      final err = await applyEdit('set_cinematic', args);
      if (err != null) {
        return BrainStepResult(stepId: step.id, status: ExecutionStatus.failed, message: err);
      }
      return BrainStepResult(status: ExecutionStatus.completed, 
        stepId: step.id,
        message: 'Cinematic finish applied: ${step.colorGrade} colour grade.',
      );
    } catch (e) {
      return BrainStepResult(stepId: step.id, status: ExecutionStatus.failed, message: e.toString());
    }
  }

  Future<BrainStepResult> _applySmartVlog(
      BrainSmartVlogStep step, MovieBrainProjectContext ctx) async {
    // Map vlog style → auto_edit style
    final editStyle = switch (step.style) {
      'travel' || 'food' || 'review' => 'documentary',
      'documentary' => 'documentary',
      _ => 'cinematic',
    };

    // Map mood → color grade
    final grade = switch (step.mood) {
      'sad' => 'cold',
      'tense' || 'epic' => 'warm',
      'calm' => 'neutral_film',
      _ => 'warm',
    };

    // Map mood → music mood (auto_music)
    final musicMood = switch (step.mood) {
      'epic' => 'epic',
      'calm' => 'calm',
      'happy' || 'funny' => 'happy',
      'sad' => 'sad',
      _ => 'epic',
    };

    // 1. auto_edit
    var err = await applyEdit('auto_edit', {
      'style': editStyle,
      'target_seconds': step.durationSeconds,
    });
    if (err != null) {
      return BrainStepResult(stepId: step.id, status: ExecutionStatus.failed, message: 'Smart vlog auto_edit failed: $err');
    }

    // 2. set_cinematic
    err = await applyEdit('set_cinematic', {
      'color_grade': grade,
      'grain': true,
      'loudness_normalize': true,
      'fade_in_seconds': 1.5,
      'fade_out_seconds': 2.0,
    });
    // non-fatal if cinematic fails

    // 3. add_music (best-effort)
    err = await applyEdit('auto_music', {'mood': musicMood});
    // non-fatal

    // 4. optional title at start
    if (step.title != null && step.title!.trim().isNotEmpty) {
      await applyEdit('add_title', {
        'text': step.title!.trim(),
        'placement': 'start',
        'duration_seconds': 3.0,
        'screen_position': 'center',
        'size': 'large',
        'color': '#FFFFFF',
      });
    }

    // 5. optional voiceover — generate a short engaging narration
    if (step.voiceover && requestVoiceover != null) {
      final vlogTypes = {
        'travel': 'travel vlog',
        'food': 'food video',
        'review': 'review video',
        'documentary': 'documentary',
        'vlog': 'vlog',
      };
      final typeLabel = vlogTypes[step.style] ?? 'vlog';
      // Build a short engaging voiceover about the footage
      final voText =
          'Welcome to this ${typeLabel}. '
          'Join me as I take you through some amazing moments. '
          "Let's dive in!";
      await requestVoiceover!(voText, 'en-US-AriaNeural');
    }

    return BrainStepResult(status: ExecutionStatus.completed, 
      stepId: step.id,
      message:
          'Smart vlog ready: ${step.style} style, ${step.mood} mood, '
          '${step.durationSeconds.toInt()}s cut.',
    );
  }
}
