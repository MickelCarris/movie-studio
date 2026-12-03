/// Character Studio capability adapter for Movie Brain central orchestration.
///
/// Wraps the existing Character Studio repository so the orchestrator can
/// create and edit real character profiles on the user's behalf. The adapter
/// takes a CharacterRepository so it can be tested with a mock repository.

import 'dart:async';

import '../character_profile.dart';
import '../character_repository.dart';
import '../movie_brain_core.dart';

/// Callback the screen supplies to receive the created character profile.
typedef CharacterReceiver = void Function(CharacterProfile profile);

/// Callback the screen supplies to add a character to a scene.
typedef SceneCharacterReceiver = FutureOr<String?> Function(
  String characterName,
  String sceneTitle,
);

/// Adapter that dispatches character steps to the real Character Studio
/// repository.
class CharacterAdapter extends BrainCapabilityAdapter {
  CharacterAdapter({
    required this.repository,
    required this.onCharacterCreated,
    this.onSceneCharacterAdded,
  });

  final CharacterRepository repository;
  final CharacterReceiver onCharacterCreated;
  final SceneCharacterReceiver? onSceneCharacterAdded;

  @override
  bool supports(BrainModule module) => module == BrainModule.character;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is BrainCharacterStep) return _create(step);
    if (step is BrainEditCharacterStep) return _edit(step);
    if (step is BrainSceneCharacterStep) return _addToScene(step, context);
    return BrainStepResult(
      stepId: step.id,
      status: ExecutionStatus.failed,
      message: 'Character adapter received an unsupported step type.',
    );
  }

  Future<BrainStepResult> _create(BrainCharacterStep step) async {
    if (step.name.isEmpty) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'No character name provided.',
      );
    }
    try {
      final id = await repository.createId();
      final profile = CharacterProfile(
        id: id,
        name: step.name,
        age: step.fields['age'] ?? '',
        genderPresentation: step.fields['genderPresentation'] ?? 'Feminine',
        storyRole: step.fields['storyRole'] ?? '',
        personality: step.fields['personality'] ?? '',
        appearance: step.fields['appearance'] ?? '',
        faceDetails: step.fields['faceDetails'] ?? '',
        hairstyle: step.fields['hairstyle'] ?? '',
        clothing: step.fields['clothing'] ?? '',
        voiceDescription: step.fields['voiceDescription'] ?? '',
        background: step.fields['background'] ?? '',
      );
      await repository.save(profile);
      onCharacterCreated(profile);
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.completed,
        message: 'Character "${profile.name}" created and saved.',
        data: {
          'action': 'createCharacter',
          'characterId': profile.id,
          'name': profile.name,
          'storyRole': profile.storyRole,
        },
      );
    } on Exception catch (error) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Character creation failed: $error',
      );
    }
  }

  Future<BrainStepResult> _edit(BrainEditCharacterStep step) async {
    if (step.name.isEmpty) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'No character name provided.',
      );
    }
    try {
      final profiles = await repository.loadAll();
      final nameLower = step.name.toLowerCase();
      final existing = profiles.cast<CharacterProfile?>().firstWhere(
        (p) => p!.name.toLowerCase() == nameLower,
        orElse: () => null,
      );
      if (existing == null) {
        return BrainStepResult(
          stepId: step.id,
          status: ExecutionStatus.failed,
          message: 'Character "${step.name}" not found in the library.',
        );
      }
      final field = step.field ?? '';
      final newValue = step.newValue ?? '';
      if (field.isEmpty || newValue.isEmpty) {
        return BrainStepResult(
          stepId: step.id,
          status: ExecutionStatus.failed,
          message: 'No field or value specified for edit.',
        );
      }
      final CharacterProfile updated;
      switch (field) {
        case 'appearance':
          updated = existing.copyWith(appearance: newValue);
        case 'hairstyle':
          updated = existing.copyWith(hairstyle: newValue);
        case 'clothing':
          updated = existing.copyWith(clothing: newValue);
        case 'personality':
          updated = existing.copyWith(personality: newValue);
        case 'voiceDescription':
          updated = existing.copyWith(voiceDescription: newValue);
        case 'storyRole':
          updated = existing.copyWith(storyRole: newValue);
        case 'age':
          updated = existing.copyWith(age: newValue);
        default:
          return BrainStepResult(
            stepId: step.id,
            status: ExecutionStatus.failed,
            message: 'Unknown field "$field".',
          );
      }
      await repository.save(updated);
      onCharacterCreated(updated);
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.completed,
        message: 'Character "${updated.name}" updated ($field).',
        data: {
          'action': 'editCharacter',
          'characterId': updated.id,
          'name': updated.name,
          'field': field,
        },
      );
    } on Exception catch (error) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Character edit failed: $error',
      );
    }
  }

  Future<BrainStepResult> _addToScene(
    BrainSceneCharacterStep step,
    MovieBrainProjectContext context,
  ) async {
    final character = context.characters.where(
      (item) => item.name.toLowerCase() == step.characterName.toLowerCase(),
    );
    if (character.isEmpty) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Character "${step.characterName}" not found in the project.',
      );
    }
    final scene = context.scenes.where(
      (item) => item.title.toLowerCase() == step.sceneTitle.toLowerCase(),
    );
    if (scene.isEmpty) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Scene "${step.sceneTitle}" not found in the project.',
      );
    }
    if (scene.first.characterNames.any(
      (name) => name.toLowerCase() == step.characterName.toLowerCase(),
    )) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.completed,
        message:
            '${step.characterName} is already in scene "${step.sceneTitle}".',
      );
    }

    final callback = onSceneCharacterAdded;
    if (callback == null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.blocked,
        message:
            'Adding characters to scenes requires the Scene Director screen. '
            'Open Scene Director and try again.',
      );
    }
    final error = await callback(step.characterName, step.sceneTitle);
    if (error != null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: error,
      );
    }
    return BrainStepResult(
      stepId: step.id,
      status: ExecutionStatus.completed,
      message: '${step.characterName} added to scene "${step.sceneTitle}".',
      data: {
        'action': 'addCharacterToScene',
        'characterName': step.characterName,
        'sceneTitle': step.sceneTitle,
      },
    );
  }
}
