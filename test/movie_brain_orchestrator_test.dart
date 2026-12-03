import 'package:flutter_test/flutter_test.dart';
import 'package:movie_studio/automatic_editing.dart';
import 'package:movie_studio/movie_brain.dart';
import 'package:movie_studio/movie_brain_core.dart';

void main() {
  group('MovieBrainOrchestrator', () {
    final orchestrator = MovieBrainOrchestrator();
    final context = MovieBrainProjectContext();

    test('empty input returns failed result', () {
      final result = orchestrator.parse('', context: context);
      expect(result.plan.steps, isEmpty);
      expect(result.stepResults, isNotEmpty);
      expect(result.stepResults.first.status, ExecutionStatus.failed);
    });

    test('whitespace-only input returns failed result', () {
      final result = orchestrator.parse('   ', context: context);
      expect(result.stepResults.first.status, ExecutionStatus.failed);
    });

    test('export instruction maps to export step', () {
      final result = orchestrator.parse('export the video', context: context);
      expect(result.plan.steps.length, 1);
      expect(result.plan.steps.first, isA<BrainExportStep>());
      expect(result.plan.needsConfirmation, isTrue);
    });

    test('render instruction maps to export step', () {
      final result = orchestrator.parse(
        'render the sequence',
        context: context,
      );
      expect(result.plan.steps.first, isA<BrainExportStep>());
    });

    test('unrecognized input returns failed step', () {
      final result = orchestrator.parse('make me a sandwich', context: context);
      expect(result.plan.steps.first.status, ExecutionStatus.failed);
    });

    test('add clip maps to editor step without approval', () {
      final result = orchestrator.parse(
        'add first.mp4 to the sequence',
        context: context,
      );
      final step = result.plan.steps.first;
      expect(step, isA<BrainEditorStep>());
      expect(
        (step as BrainEditorStep).commandType,
        MovieBrainCommandType.addClip,
      );
      expect(step.assetReference, 'first.mp4');
      expect(step.requiresApproval, isFalse);
    });

    test(
      'action definitions declare executable operations and requirements',
      () {
        final registry = BrainActionRegistry(brainActionDefinitions);
        final addClip = registry.definition('add_clip');
        final removeClip = registry.definition('remove_clip');

        expect(addClip, isNotNull);
        expect(addClip!.module, BrainModule.editor);
        expect(addClip.requiredParameters, ['asset']);
        expect(addClip.requiresConfirmation, isFalse);
        expect(removeClip!.dependencies, contains('timeline'));
        expect(registry.availableOperations, isEmpty);
      },
    );

    test('trim clip maps to editor step with approval', () {
      final result = orchestrator.parse(
        'trim the first clip start 1 end 3',
        context: context,
      );
      final step = result.plan.steps.first;
      expect(step, isA<BrainEditorStep>());
      expect(
        (step as BrainEditorStep).commandType,
        MovieBrainCommandType.trimClip,
      );
      expect(step.requiresApproval, isTrue);
    });

    test('story instruction maps to story step', () {
      final result = orchestrator.parse(
        'write a story about a robot',
        context: context,
      );
      final step = result.plan.steps.first;
      expect(step, isA<BrainStoryStep>());
      expect((step as BrainStoryStep).idea, 'a robot');
      expect(step.requiresApproval, isTrue);
    });

    test('character instruction maps to character step', () {
      final result = orchestrator.parse(
        'create a character named John',
        context: context,
      );
      final step = result.plan.steps.first;
      expect(step, isA<BrainCharacterStep>());
      expect((step as BrainCharacterStep).name, 'John');
      expect(step.requiresApproval, isTrue);
    });

    test('automatic edit instruction maps to autoEdit step', () {
      final result = orchestrator.parse('automatic edit', context: context);
      final step = result.plan.steps.first;
      expect(step, isA<BrainAutoEditStep>());
      expect((step as BrainAutoEditStep).targetDuration, 30.0);
      expect(step.style, EditingStyle.cinematic);
      expect(step.requiresApproval, isTrue);
    });

    test('plan summary describes steps', () {
      final result = orchestrator.parse('export the video', context: context);
      expect(result.plan.summary, contains('1 step(s)'));
      expect(result.plan.summary, contains('export'));
    });

    test('planId is deterministic', () {
      final r1 = orchestrator.parse('hello world', context: context);
      final r2 = orchestrator.parse('hello world', context: context);
      expect(r1.plan.id, r2.plan.id);
    });
  });

  group('BrainStepResult', () {
    test('copyWith preserves fields', () {
      const result = BrainStepResult(
        stepId: 's1',
        status: ExecutionStatus.proposed,
        message: 'pending',
      );
      final updated = result.copyWith(status: ExecutionStatus.completed);
      expect(updated.stepId, 's1');
      expect(updated.status, ExecutionStatus.completed);
      expect(updated.message, 'pending');
    });
  });

  group('MovieBrainProjectContext', () {
    test('copyWith updates fields', () {
      const context = MovieBrainProjectContext(
        genre: 'Action',
        targetDuration: '5 minutes',
      );
      final updated = context.copyWith(genre: 'Comedy', clearStory: true);
      expect(updated.genre, 'Comedy');
      expect(updated.targetDuration, '5 minutes');
      expect(context.copyWith(projectId: 'project-1').projectId, 'project-1');
      expect(context.copyWith(clearProjectId: true).projectId, isNull);
    });

    test('toJson and fromJson round-trip', () {
      const context = MovieBrainProjectContext(
        projectName: 'My Movie',
        projectId: 'project-1',
        genre: 'Sci-Fi',
        targetDuration: '30 seconds',
        creativeStyle: 'cinematic',
        audioAssetIds: ['audio-1'],
        hasMusic: true,
        scenes: [
          ScenePlanningSnapshot(
            id: 'scene-1',
            title: 'Harbor chase',
            location: 'Harbor',
            timeOfDay: 'Night',
            mood: 'Tense',
            characterNames: ['Mara'],
          ),
        ],
      );
      final json = context.toJson();
      final restored = MovieBrainProjectContext.fromJson(json);
      expect(restored.projectName, 'My Movie');
      expect(restored.projectId, 'project-1');
      expect(restored.genre, 'Sci-Fi');
      expect(restored.targetDuration, '30 seconds');
      expect(restored.creativeStyle, 'cinematic');
      expect(restored.audioAssetIds, ['audio-1']);
      expect(restored.hasMusic, isTrue);
      expect(restored.scenes, hasLength(1));
      expect(restored.scenes.single.title, 'Harbor chase');
      expect(restored.scenes.single.characterNames, ['Mara']);
    });
  });
}
