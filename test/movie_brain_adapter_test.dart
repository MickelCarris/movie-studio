import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:movie_studio/character_profile.dart';
import 'package:movie_studio/character_repository.dart';
import 'package:movie_studio/media_library.dart';
import 'package:movie_studio/movie_brain.dart';
import 'package:movie_studio/movie_brain_core.dart';
import 'package:movie_studio/movie_brain/character_adapter.dart';
import 'package:movie_studio/movie_brain/editor_adapter.dart';
import 'package:movie_studio/movie_brain/story_adapter.dart';

class _MockCharacterRepository extends CharacterRepository {
  final List<CharacterProfile> saved = [];
  final bool shouldFail;

  _MockCharacterRepository({this.shouldFail = false});

  @override
  Future<String> createId() async => 'test-id-123';

  @override
  Future<void> save(CharacterProfile profile) async {
    if (shouldFail) throw Exception('Save failed');
    saved.add(profile);
  }
}

void main() {
  group('EditorAdapter', () {
    test('supports only editor module', () {
      final adapter = EditorAdapter(
        client: http.Client(),
        resolveAsset: (_) async => null,
        addToTimeline: (_) {},
        setClipTrim: (_, _, _) {},
        startExport: () async {},
      );
      expect(adapter.supports(BrainModule.editor), isTrue);
      expect(adapter.supports(BrainModule.story), isFalse);
      expect(adapter.supports(BrainModule.character), isFalse);
    });

    test('addClip resolves asset and adds to timeline', () async {
      MediaAsset? added;
      final adapter = EditorAdapter(
        client: http.Client(),
        resolveAsset: (ref) async {
          if (ref == 'first.mp4') {
            return MediaAsset(
              id: 'asset-1',
              filename: 'first.mp4',
              fileSizeBytes: 1024,
              durationSeconds: 10.0,
              width: 1280,
              height: 720,
              frameRate: 24.0,
              videoCodec: 'h264',
              audioCodec: 'aac',
              thumbnailUrl: '/media/asset-1/thumbnail',
            );
          }
          return null;
        },
        addToTimeline: (asset) => added = asset,
        setClipTrim: (_, _, _) {},
        startExport: () async {},
      );

      final step = BrainEditorStep(
        id: 's1',
        description: 'Add first.mp4',
        commandType: MovieBrainCommandType.addClip,
        assetReference: 'first.mp4',
      );

      final result = await adapter.execute(step, MovieBrainProjectContext());

      expect(result.status, ExecutionStatus.completed);
      expect(added, isNotNull);
      expect(added!.filename, 'first.mp4');
    });

    test('addClip reports failure when asset not found', () async {
      final adapter = EditorAdapter(
        client: http.Client(),
        resolveAsset: (_) async => null,
        addToTimeline: (_) {},
        setClipTrim: (_, _, _) {},
        startExport: () async {},
      );

      final step = BrainEditorStep(
        id: 's1',
        description: 'Add missing.mp4',
        commandType: MovieBrainCommandType.addClip,
        assetReference: 'missing.mp4',
      );

      final result = await adapter.execute(step, MovieBrainProjectContext());
      expect(result.status, ExecutionStatus.failed);
      expect(result.message, contains('not found'));
    });

    test('trimClip sets trim values by ordinal index', () async {
      int? trimmedIndex;
      double? trimmedStart;
      double? trimmedEnd;
      final adapter = EditorAdapter(
        client: http.Client(),
        resolveAsset: (_) async => null,
        addToTimeline: (_) {},
        setClipTrim: (index, start, end) {
          trimmedIndex = index;
          trimmedStart = start;
          trimmedEnd = end;
        },
        startExport: () async {},
      );

      final step = BrainEditorStep(
        id: 's1',
        description: 'Trim clip 1',
        commandType: MovieBrainCommandType.trimClip,
        clipReference: 'ordinal:1',
        startSeconds: 1.0,
        endSeconds: 3.0,
      );

      final result = await adapter.execute(step, MovieBrainProjectContext());

      expect(result.status, ExecutionStatus.completed);
      expect(trimmedIndex, 0);
      expect(trimmedStart, 1.0);
      expect(trimmedEnd, 3.0);
    });

    test('trimClip with invalid range reports failure', () async {
      final adapter = EditorAdapter(
        client: http.Client(),
        resolveAsset: (_) async => null,
        addToTimeline: (_) {},
        setClipTrim: (_, _, _) {},
        startExport: () async {},
      );

      final step = BrainEditorStep(
        id: 's1',
        description: 'Trim clip 1',
        commandType: MovieBrainCommandType.trimClip,
        clipReference: 'ordinal:1',
        startSeconds: 5.0,
        endSeconds: 3.0,
      );

      final result = await adapter.execute(step, MovieBrainProjectContext());
      expect(result.status, ExecutionStatus.failed);
    });

    test('exportSequence starts export', () async {
      bool exportStarted = false;
      final adapter = EditorAdapter(
        client: http.Client(),
        resolveAsset: (_) async => null,
        addToTimeline: (_) {},
        setClipTrim: (_, _, _) {},
        startExport: () async {
          exportStarted = true;
        },
      );

      final step = BrainEditorStep(
        id: 's1',
        description: 'Export video',
        commandType: MovieBrainCommandType.exportSequence,
      );

      final result = await adapter.execute(step, MovieBrainProjectContext());
      expect(result.status, ExecutionStatus.completed);
      expect(exportStarted, isTrue);
    });

    test('non-editor step reports failure', () async {
      final adapter = EditorAdapter(
        client: http.Client(),
        resolveAsset: (_) async => null,
        addToTimeline: (_) {},
        setClipTrim: (_, _, _) {},
        startExport: () async {},
      );

      // Temporarily change module to test wrong module handling
      // EditorAdapter.execute checks step type, not module
      final wrongStep = BrainStoryStep(
        id: 's1',
        description: 'Story',
        idea: 'test',
      );

      final result = await adapter.execute(
        wrongStep,
        MovieBrainProjectContext(),
      );
      expect(result.status, ExecutionStatus.failed);
    });
  });

  group('StoryAdapter', () {
    test('supports only story module', () {
      final adapter = StoryAdapter(
        client: http.Client(),
        onStoryGenerated: (_, __) {},
      );
      expect(adapter.supports(BrainModule.story), isTrue);
      expect(adapter.supports(BrainModule.editor), isFalse);
    });

    test('generateStory calls backend and returns story', () async {
      String? receivedStory;
      String? receivedId;
      final client = MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.headers['content-type'], 'application/json');
        final body = jsonDecode(request.body);
        expect(body['idea'], 'a robot story');
        return http.Response(
          jsonEncode({'story': 'Once upon a time...', 'story_id': 'story-456'}),
          200,
        );
      });

      final adapter = StoryAdapter(
        client: client,
        onStoryGenerated: (story, storyId) {
          receivedStory = story;
          receivedId = storyId;
        },
      );

      final step = BrainStoryStep(
        id: 's1',
        description: 'Write story',
        idea: 'a robot story',
        genre: 'Sci-Fi',
        duration: '10 minutes',
      );

      final context = MovieBrainProjectContext();
      final result = await adapter.execute(step, context);

      expect(result.status, ExecutionStatus.completed);
      expect(receivedStory, 'Once upon a time...');
      expect(receivedId, 'story-456');
      expect(result.data['story'], 'Once upon a time...');
    });

    test('generateStory reports failure on non-200', () async {
      final client = MockClient((_) async => http.Response('error', 500));
      final adapter = StoryAdapter(
        client: client,
        onStoryGenerated: (_, __) {},
      );

      final step = BrainStoryStep(
        id: 's1',
        description: 'Write story',
        idea: 'test',
      );

      final result = await adapter.execute(step, MovieBrainProjectContext());
      expect(result.status, ExecutionStatus.failed);
    });

    test('empty idea reports failure', () async {
      final adapter = StoryAdapter(
        client: http.Client(),
        onStoryGenerated: (_, __) {},
      );

      final step = BrainStoryStep(
        id: 's1',
        description: 'Write story',
        idea: '',
      );

      final result = await adapter.execute(step, MovieBrainProjectContext());
      expect(result.status, ExecutionStatus.failed);
      expect(result.message, contains('No story idea'));
    });
  });

  group('CharacterAdapter', () {
    test('supports only character module', () {
      final adapter = CharacterAdapter(
        repository: _MockCharacterRepository(),
        onCharacterCreated: (_) {},
      );
      expect(adapter.supports(BrainModule.character), isTrue);
      expect(adapter.supports(BrainModule.editor), isFalse);
    });

    test('createCharacter saves profile via repository', () async {
      CharacterProfile? created;
      final repo = _MockCharacterRepository();
      final adapter = CharacterAdapter(
        repository: repo,
        onCharacterCreated: (profile) => created = profile,
      );

      final step = BrainCharacterStep(
        id: 's1',
        description: 'Create character',
        name: 'Alice',
        fields: {'age': '30', 'storyRole': 'hero', 'personality': 'brave'},
      );

      final result = await adapter.execute(step, MovieBrainProjectContext());

      expect(result.status, ExecutionStatus.completed);
      expect(repo.saved.length, 1);
      expect(repo.saved.first.name, 'Alice');
      expect(created, isNotNull);
      expect(created!.name, 'Alice');
      expect(result.data['characterId'], 'test-id-123');
    });

    test('empty name reports failure', () async {
      final adapter = CharacterAdapter(
        repository: _MockCharacterRepository(),
        onCharacterCreated: (_) {},
      );

      final step = BrainCharacterStep(
        id: 's1',
        description: 'Create character',
        name: '',
      );

      final result = await adapter.execute(step, MovieBrainProjectContext());
      expect(result.status, ExecutionStatus.failed);
      expect(result.message, contains('No character name'));
    });

    test('repository save failure reports failure', () async {
      final repo = _MockCharacterRepository(shouldFail: true);
      final adapter = CharacterAdapter(
        repository: repo,
        onCharacterCreated: (_) {},
      );

      final step = BrainCharacterStep(
        id: 's1',
        description: 'Create character',
        name: 'Bob',
      );

      final result = await adapter.execute(step, MovieBrainProjectContext());
      expect(result.status, ExecutionStatus.failed);
    });

    test('addCharacterToScene saves the real scene update', () async {
      String? addedCharacter;
      String? addedScene;
      final adapter = CharacterAdapter(
        repository: _MockCharacterRepository(),
        onCharacterCreated: (_) {},
        onSceneCharacterAdded: (character, scene) async {
          addedCharacter = character;
          addedScene = scene;
          return null;
        },
      );
      final context = MovieBrainProjectContext(
        characters: const [
          CharacterProfileSnapshot(
            id: 'character-1',
            name: 'Maya',
            storyRole: 'Hero',
          ),
        ],
        scenes: const [
          ScenePlanningSnapshot(id: 'scene-1', title: 'Harbor at dawn'),
        ],
      );
      final result = await adapter.execute(
        const BrainSceneCharacterStep(
          id: 's1',
          description: 'Add Maya to the scene',
          characterName: 'Maya',
          sceneTitle: 'Harbor at dawn',
        ),
        context,
      );

      expect(result.status, ExecutionStatus.completed);
      expect(addedCharacter, 'Maya');
      expect(addedScene, 'Harbor at dawn');
    });

    test('addCharacterToScene refuses unknown scene before dispatch', () async {
      var callbackCalled = false;
      final adapter = CharacterAdapter(
        repository: _MockCharacterRepository(),
        onCharacterCreated: (_) {},
        onSceneCharacterAdded: (_, _) {
          callbackCalled = true;
          return null;
        },
      );
      final result = await adapter.execute(
        const BrainSceneCharacterStep(
          id: 's1',
          description: 'Add Maya to the scene',
          characterName: 'Maya',
          sceneTitle: 'Missing scene',
        ),
        const MovieBrainProjectContext(
          characters: [
            CharacterProfileSnapshot(
              id: 'character-1',
              name: 'Maya',
              storyRole: 'Hero',
            ),
          ],
        ),
      );

      expect(result.status, ExecutionStatus.failed);
      expect(result.message, contains('not found'));
      expect(callbackCalled, isFalse);
    });
  });

  group('Orchestrator dispatch', () {
    test('routes editor steps to editor adapter', () async {
      final orchestrator = MovieBrainOrchestrator();
      bool editorCalled = false;
      orchestrator.registerAdapter(
        _TestAdapter(
          module: BrainModule.editor,
          onExecute: (_) {
            editorCalled = true;
            return const BrainStepResult(
              stepId: 's1',
              status: ExecutionStatus.completed,
              message: 'done',
            );
          },
        ),
      );

      final step = BrainEditorStep(
        id: 's1',
        description: 'Test',
        commandType: MovieBrainCommandType.addClip,
        assetReference: 'clip.mp4',
      );

      final result = await orchestrator.executeStep(
        step,
        context: MovieBrainProjectContext(assetIds: ['asset-1']),
      );
      expect(editorCalled, isTrue);
      expect(result.status, ExecutionStatus.completed);
    });

    test('validates parameters before invoking a registered handler', () async {
      final orchestrator = MovieBrainOrchestrator();
      var handlerCalled = false;
      orchestrator.registerAdapter(
        _TestAdapter(
          module: BrainModule.editor,
          onExecute: (_) {
            handlerCalled = true;
            return const BrainStepResult(
              stepId: 's1',
              status: ExecutionStatus.completed,
              message: 'done',
            );
          },
        ),
      );

      final result = await orchestrator.executeStep(
        const BrainEditorStep(
          id: 's1',
          description: 'Add a clip',
          commandType: MovieBrainCommandType.addClip,
        ),
        context: const MovieBrainProjectContext(assetIds: ['asset-1']),
      );

      expect(result.status, ExecutionStatus.failed);
      expect(result.message, contains('requires "asset"'));
      expect(handlerCalled, isFalse);
    });

    test(
      'validates declared dependencies before invoking an export handler',
      () async {
        final orchestrator = MovieBrainOrchestrator();
        var handlerCalled = false;
        orchestrator.registerAdapter(
          _TestAdapter(
            module: BrainModule.export,
            onExecute: (_) {
              handlerCalled = true;
              return const BrainStepResult(
                stepId: 's1',
                status: ExecutionStatus.completed,
                message: 'done',
              );
            },
          ),
        );

        final result = await orchestrator.executeStep(
          const BrainExportStep(id: 's1', description: 'Export'),
          context: const MovieBrainProjectContext(),
        );

        expect(result.status, ExecutionStatus.failed);
        expect(result.message, contains('Add at least one clip'));
        expect(handlerCalled, isFalse);
      },
    );

    test('unregistered module returns blocked', () async {
      final orchestrator = MovieBrainOrchestrator();
      // No adapters registered

      final step = BrainStoryStep(id: 's1', description: 'Story', idea: 'test');

      final result = await orchestrator.executeStep(
        step,
        context: MovieBrainProjectContext(),
      );
      expect(result.status, ExecutionStatus.blocked);
      expect(result.message, contains('No capability registered'));
    });
  });
}

/// Test adapter for dispatch testing.
class _TestAdapter extends BrainCapabilityAdapter {
  _TestAdapter({required this.module, required this.onExecute});

  final BrainModule module;
  final BrainStepResult Function(BrainStep) onExecute;

  @override
  bool supports(BrainModule m) => m == module;

  @override
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  ) async {
    return onExecute(step);
  }
}
