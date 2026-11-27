/// Character Studio capability adapter for Movie Brain central orchestration.
///
/// Wraps the existing Character Studio repository so the orchestrator can
/// create real character profiles on the user's behalf. The adapter takes a
/// CharacterRepository so it can be tested with a mock repository.

import '../character_profile.dart';
import '../character_repository.dart';
import '../movie_brain_core.dart';

/// Callback the screen supplies to receive the created character profile.
typedef CharacterReceiver = void Function(CharacterProfile profile);

/// Adapter that dispatches character steps to the real Character Studio
/// repository.
class CharacterAdapter extends BrainCapabilityAdapter {
  CharacterAdapter({
    required this.repository,
    required this.onCharacterCreated,
  });

  final CharacterRepository repository;
  final CharacterReceiver onCharacterCreated;

  @override
  bool supports(BrainModule module) => module == BrainModule.character;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    if (step is! BrainCharacterStep) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Character adapter received a non-character step.',
      );
    }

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
}
