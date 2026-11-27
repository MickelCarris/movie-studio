import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_studio/automatic_editing.dart';
import 'package:movie_studio/movie_brain.dart';
import 'package:movie_studio/movie_brain/auto_edit_adapter.dart';
import 'package:movie_studio/movie_brain/brain_ai_client.dart';
import 'package:movie_studio/movie_brain/shotlist_adapter.dart';
import 'package:movie_studio/movie_brain/timeline_adapter.dart';
import 'package:movie_studio/movie_brain_core.dart';

const _ctx = MovieBrainProjectContext(assetIds: ['a', 'b']);

void main() {
  group('stepsFromAiActions', () {
    test('maps the new project actions to project edit steps', () {
      final steps = stepsFromAiActions([
        {'action': 'set_volume', 'target': 'music', 'volume_percent': 30},
        {'action': 'set_volume', 'target': 'clip', 'clip': 2, 'volume_percent': 0},
        {'action': 'fade', 'target': 'movie', 'direction': 'out', 'seconds': 2},
        {'action': 'add_credits', 'text': 'Directed by Maya'},
        {'action': 'add_transition', 'style': 'fade_black', 'seconds': 1},
        {'action': 'set_export', 'resolution': '1080p', 'aspect': '9:16'},
        {'action': 'undo'},
        {'action': 'redo'},
      ], context: _ctx);
      expect(steps.every((s) => s is BrainProjectEditStep && s.requiresApproval), isTrue);
      expect(
        steps.map((s) => s.description).toList(),
        [
          'Set the volume of the music to 30%.',
          'Mute clip 2.',
          'Fade out the movie over 2 seconds.',
          'Add end credits: "Directed by Maya".',
          'Use a fade-to-black between all clips.',
          'Set the export format to 1080p, 9:16 (Shorts).',
          'Undo the last change.',
          'Redo the last undone change.',
        ],
      );
      expect((steps[1] as BrainProjectEditStep).args['clip'], 2);
    });

    test('maps every action and asks approval for all but add_clip', () {
      final steps = stepsFromAiActions([
        {'action': 'add_clip', 'asset': 'beach.mp4'},
        {'action': 'remove_clip', 'clip': 3},
        {'action': 'trim_clip', 'clip': 1, 'start': 0, 'end': 5},
        {'action': 'split_clip', 'clip': 2, 'at': 4},
        {'action': 'reorder_clip', 'clip': 2, 'to_position': 1},
        {'action': 'set_volume', 'volume_percent': 50},
        {'action': 'add_music', 'music': 'calm piano'},
        {'action': 'add_title', 'text': 'The End', 'at': 10},
        {'action': 'export'},
        {'action': 'write_story', 'idea': 'a lost dog', 'genre': 'Drama'},
        {'action': 'create_character', 'name': 'Maya', 'role': 'pilot'},
        {'action': 'auto_edit', 'target_seconds': 20, 'style': 'fast-paced'},
        {'action': 'generate_shotlist', 'max_shots': 6},
        {'action': 'clarify', 'question': 'Which clip?'},
      ], context: _ctx);

      expect(steps.map((s) => s.runtimeType.toString()).toList(), [
        'BrainEditorStep',
        'BrainTimelineStep',
        'BrainEditorStep',
        'BrainTimelineStep',
        'BrainTimelineStep',
        'BrainProjectEditStep',
        'BrainProjectEditStep',
        'BrainProjectEditStep',
        'BrainExportStep',
        'BrainStoryStep',
        'BrainCharacterStep',
        'BrainAutoEditStep',
        'BrainShotlistStep',
        'BrainClarificationStep',
      ]);
      expect(steps.first.requiresApproval, isFalse);
      for (final step in steps.skip(1).take(12)) {
        expect(step.requiresApproval, isTrue, reason: step.description);
      }

      final trim = steps[2] as BrainEditorStep;
      expect(trim.commandType, MovieBrainCommandType.trimClip);
      expect(trim.clipReference, 'ordinal:1');
      expect(trim.endSeconds, 5);
      expect((steps[3] as BrainTimelineStep).op, TimelineOp.split);
      expect((steps[9] as BrainStoryStep).genre, 'Drama');
      expect((steps[10] as BrainCharacterStep).fields['storyRole'], 'pilot');
      final auto = steps[11] as BrainAutoEditStep;
      expect(auto.style, EditingStyle.fastPaced);
      expect(auto.targetDuration, 20);
      expect((steps[12] as BrainShotlistStep).maxShots, 6);
    });

    test('unknown actions become a question, never an action', () {
      final steps = stepsFromAiActions([
        {'action': 'launch_rocket'},
      ], context: _ctx);
      expect(steps.single, isA<BrainClarificationStep>());
    });
  });

  group('BrainAiClient', () {
    test('sends text, project and chosen provider; returns actions', () async {
      late Map<String, dynamic> sent;
      final client = BrainAiClient(MockClient((request) async {
        sent = jsonDecode(request.body) as Map<String, dynamic>;
        expect(request.url.path, '/brain/interpret');
        return http.Response(
          jsonEncode({
            'actions': [
              {'action': 'export'},
            ],
          }),
          200,
        );
      }));
      final actions = await client.interpret(
        'save my movie',
        context: {'timeline': []},
        provider: BrainProvider.ollama,
      );
      expect(actions.single['action'], 'export');
      expect(sent['provider'], 'ollama');
      expect(sent['text'], 'save my movie');
    });

    test('Ollama not running becomes a clear exception', () async {
      final client = BrainAiClient(MockClient((_) async => http.Response(
            jsonEncode({
              'detail': {
                'code': 'ollama_not_running',
                'message': "The local AI (Ollama) isn't running.",
              },
            }),
            503,
          )));
      await expectLater(
        client.interpret('x', context: {}, provider: BrainProvider.ollama),
        throwsA(isA<BrainInterpreterException>()
            .having((e) => e.code, 'code', 'ollama_not_running')
            .having((e) => e.message, 'message', contains("isn't running"))),
      );
    });

    test('backend down becomes backend_unreachable', () async {
      final client = BrainAiClient(
        MockClient((_) async => throw http.ClientException('refused')),
      );
      await expectLater(
        client.interpret('x', context: {}, provider: BrainProvider.ollama),
        throwsA(isA<BrainInterpreterException>()
            .having((e) => e.code, 'code', 'backend_unreachable')),
      );
    });

    test('status parses Ollama and Gemini readiness', () async {
      final client = BrainAiClient(MockClient((_) async => http.Response(
            jsonEncode({
              'default_provider': 'ollama',
              'ollama': {
                'running': true,
                'model_installed': true,
                'model': 'qwen3.5:2b-q4_K_M',
                'message': 'Local AI is ready.',
              },
              'gemini': {'configured': false},
            }),
            200,
          )));
      final status = await client.status();
      expect(status.localReady, isTrue);
      expect(status.geminiConfigured, isFalse);
    });

    test('status when backend is down', () async {
      final client = BrainAiClient(
        MockClient((_) async => throw http.ClientException('refused')),
      );
      expect((await client.status()).backendReachable, isFalse);
    });
  });

  group('orchestrator.interpret', () {
    final orchestrator = MovieBrainOrchestrator();

    test('uses AI steps when available', () async {
      final result = await orchestrator.interpret(
        'remove the last clip and save it',
        context: _ctx,
        interpreter: (_) async => stepsFromAiActions([
          {'action': 'remove_clip', 'clip': 2},
          {'action': 'export'},
        ], context: _ctx),
      );
      expect(result.usedAi, isTrue);
      expect(result.plan.steps, hasLength(2));
      expect(result.plan.needsConfirmation, isTrue);
      expect(result.notice, isNull);
    });

    test('falls back to keywords with a notice when the AI is down', () async {
      final result = await orchestrator.interpret(
        'export the video',
        context: _ctx,
        interpreter: (_) async => throw const BrainInterpreterException(
          "The local AI (Ollama) isn't running.",
          code: 'ollama_not_running',
        ),
      );
      expect(result.usedAi, isFalse);
      expect(result.plan.steps.single, isA<BrainExportStep>());
      expect(result.notice, contains("isn't running"));
      expect(result.notice, contains('keyword'));
    });
  });

  group('keyword parser fixes', () {
    final orchestrator = MovieBrainOrchestrator();
    BrainStep first(String text) =>
        orchestrator.parse(text, context: _ctx).plan.steps.first;

    test('idea starts after "about" even with words before the verb', () {
      final step = first('Please write a story about a lost dog') as BrainStoryStep;
      expect(step.idea, 'a lost dog');
    });

    test('genre in the sentence is used and not mangled', () {
      final step = first('Write a sci-fi story about a robot') as BrainStoryStep;
      expect(step.genre, 'Sci-Fi');
      expect(step.idea, 'a robot');
    });

    test('character called X keeps original case and stops at comma', () {
      final step =
          first('I want a character called Maya, a brave pilot') as BrainCharacterStep;
      expect(step.name, 'Maya');
    });

    test('character without a name asks', () {
      expect(first('create a character'), isA<BrainClarificationStep>());
    });
  });

  group('TimelineAdapter', () {
    late List<String> calls;
    late TimelineAdapter adapter;

    setUp(() {
      calls = [];
      adapter = TimelineAdapter(
        timelineLength: () => 3,
        removeClip: (i) {
          calls.add('remove $i');
          return null;
        },
        moveClip: (from, to) {
          calls.add('move $from->$to');
          return null;
        },
        splitClip: (i, at) {
          calls.add('split $i@$at');
          return null;
        },
      );
    });

    Future<BrainStepResult> run(BrainTimelineStep step) =>
        adapter.execute(step, _ctx);

    test('remove, move and split call the editor with 0-based indexes',
        () async {
      expect((await run(const BrainTimelineStep(
              id: 'r', description: '', op: TimelineOp.remove, clipPosition: 3)))
          .status, ExecutionStatus.completed);
      await run(const BrainTimelineStep(
          id: 'm', description: '', op: TimelineOp.reorder, clipPosition: 2, toPosition: 1));
      await run(const BrainTimelineStep(
          id: 's', description: '', op: TimelineOp.split, clipPosition: 1, atSeconds: 2.5));
      expect(calls, ['remove 2', 'move 1->0', 'split 0@2.5']);
    });

    test('out-of-range clip fails without calling the editor', () async {
      final result = await run(const BrainTimelineStep(
          id: 'r', description: '', op: TimelineOp.remove, clipPosition: 9));
      expect(result.status, ExecutionStatus.failed);
      expect(calls, isEmpty);
    });

    test('volume, music and titles are honestly blocked', () async {
      for (final op in [TimelineOp.setVolume, TimelineOp.addMusic, TimelineOp.addTitle]) {
        final result = await run(BrainTimelineStep(
            id: 'x', description: '', op: op, volumePercent: 50, text: 'Hi', music: 'piano'));
        expect(result.status, ExecutionStatus.blocked);
        expect(result.message, contains('Nothing was changed'));
      }
      expect(calls, isEmpty);
    });
  });

  group('ShotlistAdapter', () {
    BrainAiClient fakeAi(List<Map<String, dynamic>> shots) =>
        BrainAiClient(MockClient((request) async {
          expect(request.url.path, '/brain/shotlist');
          return http.Response(jsonEncode({'shots': shots}), 200);
        }));

    test('needs a story or an idea', () async {
      final adapter = ShotlistAdapter(
        ai: fakeAi(const []),
        provider: () => BrainProvider.ollama,
        onShotList: (_) => fail('should not be called'),
      );
      final result = await adapter.execute(
          const BrainShotlistStep(id: 's', description: ''), _ctx);
      expect(result.status, ExecutionStatus.failed);
    });

    test('creates shots from the current story', () async {
      List<BrainShot>? received;
      final adapter = ShotlistAdapter(
        ai: fakeAi([
          {'number': 1, 'description': 'Wide beach', 'duration_seconds': 4},
          {'number': 2, 'description': 'Maya smiles', 'duration_seconds': 3},
        ]),
        provider: () => BrainProvider.ollama,
        onShotList: (shots) => received = shots,
      );
      final result = await adapter.execute(
        const BrainShotlistStep(id: 's', description: ''),
        const MovieBrainProjectContext(currentStory: 'Maya at the beach.'),
      );
      expect(result.status, ExecutionStatus.completed);
      expect(received, hasLength(2));
      expect(result.message, contains('2 shots'));
    });
  });

  test('AutoEditAdapter reports planner errors', () async {
    final adapter = AutoEditAdapter(run: (_, _) async => 'Import some clips first.');
    final result = await adapter.execute(
      const BrainAutoEditStep(
        id: 'a',
        description: '',
        clipIds: [],
        targetDuration: 30,
        style: EditingStyle.cinematic,
      ),
      _ctx,
    );
    expect(result.status, ExecutionStatus.failed);
  });
}
