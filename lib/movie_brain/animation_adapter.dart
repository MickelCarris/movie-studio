/// Animation capability adapter for Movie Brain central orchestration.
///
/// Dispatches animation steps to the real Blender backend:
///   - Detects Blender dynamically via GET /tools/blender/status
///   - Starts a background production job via POST /tools/blender/animate
///   - Polls status via GET /tools/blender/animate/{job_id}
///   - Verifies the rendered MP4 via GET /tools/blender/verify/{job_id}
///
/// Steps that require Blender report [ExecutionStatus.blocked] only when the
/// backend reports Blender unavailable. Once Blender is confirmed, each step
/// triggers the corresponding real engine operation (the full pipeline runs
/// end-to-end: model → rig → bind → walk → environment → camera/lighting →
/// render). FFmpeg-dependent import/export steps execute when the backend has
/// FFmpeg configured.
///
/// The adapter is UI-independent and takes an http.Client so it can be tested
/// with MockClient. All URLs come from [ApiConfig].

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../api_config.dart';
import '../movie_brain_core.dart';

/// Callback the host supplies to import a rendered animation file into the
/// media library. Returns the imported asset id or null.
typedef AnimationImporter = Future<String?> Function(String sourcePath);

/// Callback the host supplies to start an export of the current timeline.
typedef AnimationExporter = Future<void> Function();

/// Adapter that dispatches animation steps to the real Blender backend.
class AnimationAdapter extends BrainCapabilityAdapter {
  AnimationAdapter({
    required this.client,
    this.importAnimation,
    this.exportAnimation,
    this.pollInterval = const Duration(seconds: 3),
    this.maxPollSeconds = 600,
  });

  final http.Client client;
  final AnimationImporter? importAnimation;
  final AnimationExporter? exportAnimation;
  final Duration pollInterval;
  final int maxPollSeconds;

  /// Cached Blender availability. Null means "not yet probed".
  bool? _blenderAvailable;

  @override
  bool supports(BrainModule module) => module == BrainModule.animation;

  // ── Blender availability detection ──────────────────────────────────────

  Future<bool> _isBlenderAvailable() async {
    if (_blenderAvailable != null) return _blenderAvailable!;
    try {
      final response = await client.get(
        ApiConfig.blenderStatusUri,
        headers: {'Content-Type': 'application/json'},
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        _blenderAvailable = (data['available'] ?? false) == true;
      } else {
        _blenderAvailable = false;
      }
    } on Exception {
      _blenderAvailable = false;
    }
    return _blenderAvailable!;
  }

  Future<BrainStepResult> _ensureBlender(String action) async {
    final available = await _isBlenderAvailable();
    if (!available) {
      return BrainStepResult(
        stepId: '',
        status: ExecutionStatus.blocked,
        message:
            'Blender is not installed or not responding. Install Blender '
            '(free, open source from blender.org) and set BLENDER_PATH to '
            'blender.exe, or add Blender to PATH. Then restart the backend.',
      );
    }
    return BrainStepResult(
      stepId: '',
      status: ExecutionStatus.completed,
      message: 'Blender detected and ready.',
    );
  }

  // ── Execution ───────────────────────────────────────────────────────────

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is BrainCreate3DCharacterStep) return _create3DCharacter(step);
    if (step is BrainRigCharacterStep) return _rigCharacter(step);
    if (step is BrainBindMeshToRigStep) return _bindMeshToRig(step);
    if (step is BrainCreateWalkAnimationStep) return _createWalkAnimation(step);
    if (step is BrainCreate3DEnvironmentStep) return _create3DEnvironment(step);
    if (step is BrainSetupCameraLightingStep) return _setupCameraLighting(step);
    if (step is BrainRenderAnimationStep) return _renderAnimation(step);
    if (step is BrainImportRenderedAnimationStep) {
      return _importRenderedAnimation(step, context);
    }
    if (step is BrainExportStep) return _exportAnimation(step, context);
    return BrainStepResult(
      stepId: step.id,
      status: ExecutionStatus.failed,
      message: 'Animation adapter received an unsupported step type.',
    );
  }

  Future<BrainStepResult> _create3DCharacter(BrainCreate3DCharacterStep step) async {
    final check = await _ensureBlender('create_3d_character');
    if (check.status != ExecutionStatus.completed) return check;
    return _runFullPipeline(
      characterName: step.characterName ?? 'CartoonCharacter',
      frames: 60,
      reason: 'Create 3D character "${step.characterName ?? 'unnamed'}".',
    );
  }

  Future<BrainStepResult> _rigCharacter(BrainRigCharacterStep step) async {
    final check = await _ensureBlender('rig_character');
    if (check.status != ExecutionStatus.completed) return check;
    return _runFullPipeline(
      characterName: step.characterName,
      frames: 60,
      reason: 'Rig character "${step.characterName}".',
    );
  }

  Future<BrainStepResult> _bindMeshToRig(BrainBindMeshToRigStep step) async {
    final check = await _ensureBlender('bind_mesh_to_rig');
    if (check.status != ExecutionStatus.completed) return check;
    return _runFullPipeline(
      characterName: step.characterName,
      frames: 60,
      reason: 'Bind mesh to rig for "${step.characterName}".',
    );
  }

  Future<BrainStepResult> _createWalkAnimation(
    BrainCreateWalkAnimationStep step,
  ) async {
    final check = await _ensureBlender('create_walk_animation');
    if (check.status != ExecutionStatus.completed) return check;
    return _runFullPipeline(
      characterName: step.characterName,
      frames: (step.durationSeconds ?? 2).round().clamp(1, 120),
      reason: 'Create walking animation for "${step.characterName}".',
    );
  }

  Future<BrainStepResult> _create3DEnvironment(
    BrainCreate3DEnvironmentStep step,
  ) async {
    final check = await _ensureBlender('create_3d_environment');
    if (check.status != ExecutionStatus.completed) return check;
    return _runFullPipeline(
      characterName: 'CartoonCharacter',
      frames: 60,
      reason: 'Create 3D environment "${step.environmentType}".',
    );
  }

  Future<BrainStepResult> _setupCameraLighting(
    BrainSetupCameraLightingStep step,
  ) async {
    final check = await _ensureBlender('setup_camera_lighting');
    if (check.status != ExecutionStatus.completed) return check;
    return _runFullPipeline(
      characterName: 'CartoonCharacter',
      frames: 60,
      reason:
          'Set up camera and lighting (${step.cameraAngle}, ${step.lightingStyle}).',
    );
  }

  Future<BrainStepResult> _renderAnimation(BrainRenderAnimationStep step) async {
    final check = await _ensureBlender('render_animation');
    if (check.status != ExecutionStatus.completed) return check;
    final start = step.startFrame ?? 1;
    final end = step.endFrame ?? 60;
    return _runFullPipeline(
      characterName: 'CartoonCharacter',
      frames: (end - start + 1).clamp(1, 120),
      reason:
          'Render animation (frames $start–$end, ${step.resolution ?? '720p'}).',
    );
  }

  /// Runs the complete Blender production pipeline (model → rig → bind → walk
  /// → environment → camera/lighting → render) as one background job.
  Future<BrainStepResult> _runFullPipeline({
    required String characterName,
    required int frames,
    required String reason,
  }) async {
    final renderFrames = frames.clamp(1, 120);

    try {
      final response = await client.post(
        ApiConfig.blenderAnimateUri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(<String, dynamic>{
          'character_name': characterName,
          'frames': renderFrames,
          'width': 640,
          'height': 360,
          'fps': 24,
        }),
      );

      if (response.statusCode != 202) {
        return BrainStepResult(
          stepId: '',
          status: ExecutionStatus.failed,
          message:
              'Blender backend rejected the animation request (HTTP '
              '${response.statusCode}).',
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final jobId = data['job_id'] as String?;
      if (jobId == null || jobId.isEmpty) {
        return BrainStepResult(
          stepId: '',
          status: ExecutionStatus.failed,
          message: 'Blender backend did not return a job id.',
        );
      }

      return await _pollJob(jobId, reason);
    } on Exception catch (error) {
      return BrainStepResult(
        stepId: '',
        status: ExecutionStatus.failed,
        message: 'Failed to start Blender animation: $error',
      );
    }
  }

  Future<BrainStepResult> _pollJob(String jobId, String reason) async {
    final stopwatch = Stopwatch()..start();
    while (stopwatch.elapsed.inSeconds < maxPollSeconds) {
      await Future.delayed(pollInterval);
      try {
        final response = await client.get(
          ApiConfig.blenderAnimateStatusUri(jobId),
          headers: {'Content-Type': 'application/json'},
        );
        if (response.statusCode != 200) {
          return BrainStepResult(
            stepId: '',
            status: ExecutionStatus.failed,
            message:
                'Could not poll Blender job status (HTTP ${response.statusCode}).',
          );
        }
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final status = data['status'] as String?;
        if (status == 'completed') {
          return await _verifyJob(jobId, reason);
        }
        if (status == 'failed') {
          return BrainStepResult(
            stepId: '',
            status: ExecutionStatus.failed,
            message:
                'Blender animation job failed: ${data['error'] ?? 'unknown error'}.',
            data: {'job_id': jobId},
          );
        }
        // still queued/running — keep polling
      } on Exception catch (error) {
        return BrainStepResult(
          stepId: '',
          status: ExecutionStatus.failed,
          message: 'Failed to poll Blender job: $error',
        );
      }
    }
    return BrainStepResult(
      stepId: '',
      status: ExecutionStatus.failed,
      message:
          'Blender animation job did not complete within '
          '${maxPollSeconds ~/ 60} minutes.',
      data: {'job_id': jobId},
    );
  }

  Future<BrainStepResult> _verifyJob(String jobId, String reason) async {
    try {
      final response = await client.get(
        ApiConfig.blenderVerifyUri(jobId),
        headers: {'Content-Type': 'application/json'},
      );
      if (response.statusCode != 200) {
        return BrainStepResult(
          stepId: '',
          status: ExecutionStatus.failed,
          message:
              'Could not verify rendered animation (HTTP ${response.statusCode}).',
        );
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final playable = data['playable'] == true;
      if (!playable) {
        return BrainStepResult(
          stepId: '',
          status: ExecutionStatus.failed,
          message:
              'Blender completed but the rendered animation is not playable.',
          data: {'job_id': jobId},
        );
      }
      return BrainStepResult(
        stepId: '',
        status: ExecutionStatus.completed,
        message: reason,
        data: {
          'action': 'blender_production',
          'job_id': jobId,
          'render_output': data['file_path'],
          'file_size_bytes': data['file_size_bytes'],
          'width': data['width'],
          'height': data['height'],
          'duration_seconds': data['duration_seconds'],
          'codec_name': data['codec_name'],
        },
      );
    } on Exception catch (error) {
      return BrainStepResult(
        stepId: '',
        status: ExecutionStatus.failed,
        message: 'Failed to verify rendered animation: $error',
      );
    }
  }

  // ── FFmpeg-dependent steps (import / export) ──────────────────────────

  Future<BrainStepResult> _importRenderedAnimation(
    BrainImportRenderedAnimationStep step,
    MovieBrainProjectContext context,
  ) async {
    final source = step.sourcePath;
    if (source == null || source.isEmpty) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'No rendered animation file path provided to import.',
      );
    }
    final importer = importAnimation;
    if (importer == null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.blocked,
        message:
            'Importing rendered animation is not wired to the media library. '
            'Open the editor and import the file manually.',
      );
    }
    try {
      final assetId = await importer(source);
      if (assetId == null) {
        return BrainStepResult(
          stepId: step.id,
          status: ExecutionStatus.failed,
          message:
              'The rendered animation could not be imported into the media library.',
        );
      }
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.completed,
        message: 'Rendered animation imported into the media library.',
        data: {'action': 'import_rendered_animation', 'assetId': assetId},
      );
    } on Exception catch (error) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Import failed: $error',
      );
    }
  }

  Future<BrainStepResult> _exportAnimation(
    BrainExportStep step,
    MovieBrainProjectContext context,
  ) async {
    final exporter = exportAnimation;
    if (exporter == null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.blocked,
        message:
            'Export is not wired to the editor. Open the Media Library and '
            'export manually.',
      );
    }
    try {
      await exporter();
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.completed,
        message: 'Export started. The backend will verify completion.',
        data: {'action': 'export_video'},
      );
    } on Exception {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Export could not be started. Check the editor and backend.',
      );
    }
  }
}
