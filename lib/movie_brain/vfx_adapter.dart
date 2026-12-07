import 'dart:convert';
import 'package:http/http.dart' as http;
import '../movie_brain_core.dart';
import '../api_config.dart';

/// Adapter that handles [BrainApplyEffectStep] — sends the VFX effect to the
/// backend /vfx/apply-effect endpoint and returns a download URL.
///
/// [resolveClipAssetId] is a callback provided by the editor: given a clip
/// position (1-based), it returns the backend asset ID, or null if not found.
class VfxAdapter extends BrainCapabilityAdapter {
  final String? Function(int clipPosition) resolveClipAssetId;

  VfxAdapter({required this.resolveClipAssetId});

  @override
  bool supports(BrainModule module) => module == BrainModule.vfx;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is! BrainApplyEffectStep) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'VfxAdapter: unexpected step ${step.runtimeType}',
      );
    }
    return _applyEffect(step);
  }

  Future<BrainStepResult> _applyEffect(BrainApplyEffectStep step) async {
    final assetId = resolveClipAssetId(step.clipPosition);
    if (assetId == null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'No clip at position ${step.clipPosition}.',
      );
    }

    try {
      final uri = step.effect == 'chroma_key'
          ? ApiConfig.chromaKeyUri
          : ApiConfig.applyEffectUri;

      final body = step.effect == 'chroma_key'
          ? {
              'asset_id': assetId,
              'key_color': '00FF00',
              'similarity': step.amount,
              'blend': 0.08,
            }
          : {
              'asset_id': assetId,
              'effect': step.effect,
              'amount': step.amount,
              'preset': step.preset,
            };

      final response = await http
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(minutes: 15));

      final decoded = jsonDecode(response.body) as Map<String, dynamic>?;
      if (response.statusCode == 200 && decoded != null) {
        final downloadUrl = decoded['download_url'] as String?;
        return BrainStepResult(
          stepId: step.id,
          status: ExecutionStatus.completed,
          message: '✅ ${step.effect} applied to clip ${step.clipPosition}.'
              '${downloadUrl != null ? '\nDownload: $downloadUrl' : ''}',
        );
      }
      final detail = decoded?['detail'] as String? ?? 'Effect failed.';
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: '❌ $detail',
      );
    } catch (e) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: '❌ VFX request failed: $e',
      );
    }
  }
}
