import 'package:flutter_test/flutter_test.dart';
import 'package:movie_studio/movie_brain_core.dart';

void main() {
  group('BrainApplyEffectStep', () {
    test('creates with correct module and description', () {
      const step = BrainApplyEffectStep(
        id: 'e1',
        clipPosition: 2,
        effect: 'blur',
        amount: 1.0,
      );
      expect(step.module, BrainModule.vfx);
      expect(step.description, contains('blur'));
      expect(step.description, contains('2'));
      expect(step.requiresApproval, isTrue);
    });

    test('copyWith preserves fields', () {
      const step = BrainApplyEffectStep(
        id: 'e2',
        clipPosition: 1,
        effect: 'color_grade',
        amount: 1.0,
        preset: 'warm',
        status: ExecutionStatus.pending,
      );
      final updated = step.copyWith(status: ExecutionStatus.completed);
      expect(updated.effect, 'color_grade');
      expect(updated.preset, 'warm');
      expect(updated.clipPosition, 1);
      expect(updated.status, ExecutionStatus.completed);
    });

    test('defaults preset to empty string', () {
      const step = BrainApplyEffectStep(
        id: 'e3',
        clipPosition: 1,
        effect: 'vignette',
      );
      expect(step.preset, isEmpty);
      expect(step.amount, 1.0);
    });
  });

  group('BrainModule.vfx', () {
    test('module name is vfx', () {
      expect(BrainModule.vfx.name, 'vfx');
    });
  });
}
