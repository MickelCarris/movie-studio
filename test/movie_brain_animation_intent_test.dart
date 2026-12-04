import 'package:flutter_test/flutter_test.dart';
import 'package:movie_studio/movie_brain_core.dart';

void main() {
  group('MovieBrainOrchestrator animation intent', () {
    final orchestrator = MovieBrainOrchestrator();
    final context = MovieBrainProjectContext();

    test('3D animation keywords trigger animation steps', () {
      final result = orchestrator.parse('create 3d animated character', context: context);
      expect(result.plan.steps, isNotEmpty);
      expect(result.plan.steps.first.requiresApproval, isTrue);
    });

    test('walk animation keyword maps to walk animation step', () {
      final result = orchestrator.parse('make the character walk', context: context);
      expect(result.plan.steps.any((s) => s is BrainCreateWalkAnimationStep), isTrue);
    });

    test('rig keyword maps to rig character step', () {
      final result = orchestrator.parse('rig the character', context: context);
      expect(result.plan.steps.any((s) => s is BrainRigCharacterStep), isTrue);
    });

    test('animation model/rig/walk/render/export steps require approval', () {
      final result = orchestrator.parse('create 3d animated character', context: context);
      for (final step in result.plan.steps) {
        // import step (step 8) does not require approval; all others do
        if (step is! BrainImportRenderedAnimationStep) {
          expect(step.requiresApproval, isTrue);
        }
      }
    });

    test('non-animation input returns no animation steps', () {
      final result = orchestrator.parse('export the video', context: context);
      expect(
        result.plan.steps.any(
          (s) =>
              s is BrainCreateWalkAnimationStep ||
              s is BrainRigCharacterStep ||
              s is BrainBindMeshToRigStep ||
              s is BrainCreate3DCharacterStep,
        ),
        isFalse,
      );
    });

    test('animation plan has 9 steps', () {
      final result = orchestrator.parse('create a 3d character and animate it', context: context);
      expect(result.plan.steps.length, 9);
    });

    test('animation steps are ordered model -> rig -> bind -> walk -> env -> camera -> render -> import -> export', () {
      final result = orchestrator.parse('create 3d animated character', context: context);
      final types = result.plan.steps.map((s) => s.runtimeType.toString()).toList();
      expect(types[0], 'BrainCreate3DCharacterStep');
      expect(types[1], 'BrainRigCharacterStep');
      expect(types[2], 'BrainBindMeshToRigStep');
      expect(types[3], 'BrainCreateWalkAnimationStep');
      expect(types[4], 'BrainCreate3DEnvironmentStep');
      expect(types[5], 'BrainSetupCameraLightingStep');
      expect(types[6], 'BrainRenderAnimationStep');
      expect(types[7], 'BrainImportRenderedAnimationStep');
      expect(types[8], 'BrainExportStep');
    });
  });
}
