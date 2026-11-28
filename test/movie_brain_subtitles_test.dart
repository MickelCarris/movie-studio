import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_studio/media_library.dart';
import 'package:movie_studio/movie_brain/brain_ai_client.dart';
import 'package:movie_studio/movie_brain/brain_hub.dart';
import 'package:movie_studio/movie_brain_core.dart';

/// Movie Brain's "make subtitles" action, with a simulated AI and Whisper.
void main() {
  group('mapping and keyword fallback', () {
    test('AI action becomes an approved project step with the language', () {
      final steps = stepsFromAiActions(
        [
          {'action': 'make_subtitles', 'language': 'en'},
        ],
        context: const MovieBrainProjectContext(),
      );
      final step = steps.single as BrainProjectEditStep;
      expect(step.op, 'make_subtitles');
      expect(step.args, {'language': 'en'});
      expect(step.requiresApproval, isTrue);
      expect(step.description, contains('English'));
    });

    test('keyword parser understands subtitle requests offline', () {
      final cases = {
        'add subtitles': 'auto',
        'make subtitles in english': 'en',
        'please caption it in tamil': 'ta',
        'transcribe the hindi dialogue': 'hi',
      };
      cases.forEach((text, language) {
        final step = MovieBrainOrchestrator.trySubtitlesInstruction(text);
        expect(step, isNotNull, reason: text);
        expect(step!.args['language'], language, reason: text);
      });
      expect(MovieBrainOrchestrator.trySubtitlesInstruction('download the subtitles'), isNull);
      expect(MovieBrainOrchestrator.trySubtitlesInstruction('add a title'), isNull);
    });
  });

  group('in the editor', () {
    late List<Map<String, dynamic>> transcribeRequests;

    http.Client fakeBackend({
      Map<String, List<Map<String, dynamic>>> aiReplies = const {},
      bool ollamaDown = false,
      bool whisperMissing = false,
    }) {
      transcribeRequests = [];
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/media') {
          return http.Response(
            jsonEncode([_asset('a' * 32, 'first.mp4'), _asset('b' * 32, 'second.mp4')]),
            200,
          );
        }
        if (path == '/audio' || path == '/exports') return http.Response('[]', 200);
        if (path == '/subtitles/transcribe') {
          transcribeRequests.add(jsonDecode(request.body) as Map<String, dynamic>);
          if (whisperMissing) {
            return http.Response(
              jsonEncode({
                'detail':
                    'Offline subtitles need whisper.cpp: set WHISPER_CLI_PATH and WHISPER_MODEL_PATH (see README).',
              }),
              503,
            );
          }
          return http.Response(
            jsonEncode({
              'cues': [
                {'start_seconds': 0.0, 'end_seconds': 2.0, 'text': 'Where is the dog'},
                {'start_seconds': 2.0, 'end_seconds': 4.0, 'text': 'He ran home'},
              ],
              'seconds_taken': 2.5,
            }),
            200,
          );
        }
        if (path == '/brain/status') {
          return http.Response(
            jsonEncode({
              'ollama': {
                'running': !ollamaDown,
                'model_installed': !ollamaDown,
                'model': 'm',
                'message': 'ok',
              },
            }),
            200,
          );
        }
        if (path == '/brain/interpret') {
          if (ollamaDown) {
            return http.Response(
              jsonEncode({
                'detail': {'code': 'ollama_not_running', 'message': "The local AI (Ollama) isn't running."},
              }),
              503,
            );
          }
          final text = (jsonDecode(request.body) as Map)['text'] as String;
          final reply = aiReplies[text];
          if (reply == null) return http.Response('{"detail":"no reply"}', 500);
          return http.Response(jsonEncode({'actions': reply}), 200);
        }
        return http.Response('{"detail":"Unexpected request"}', 404);
      });
      addTearDown(client.close);
      return client;
    }

    Future<void> pumpEditor(WidgetTester tester, http.Client client) async {
      tester.view.physicalSize = const Size(1280, 3400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      MovieBrainHub.instance.resetForTest();
      await tester.pumpWidget(MaterialApp(home: MediaLibraryScreen(client: client)));
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byTooltip('Add to sequence').first);
        await tester.pumpAndSettle();
      }
    }

    Future<void> say(WidgetTester tester, String text) async {
      final input = find.byKey(const Key('movieBrainInput'));
      await tester.ensureVisible(input);
      await tester.enterText(input, text);
      await tester.tap(find.text('Execute').first);
      await tester.pumpAndSettle();
    }

    Future<void> confirm(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Confirm'));
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
    }

    testWidgets('"make subtitles in English" runs Whisper only after Confirm',
        (tester) async {
      await pumpEditor(
        tester,
        fakeBackend(aiReplies: {
          'make subtitles in English': [
            {'action': 'make_subtitles', 'language': 'en'},
          ],
        }),
      );
      await say(tester, 'make subtitles in English');
      expect(find.textContaining('Make subtitles with offline Whisper in English'), findsOneWidget);
      expect(transcribeRequests, isEmpty);

      await confirm(tester);
      expect(transcribeRequests.single['language'], 'en');
      expect((transcribeRequests.single['clips'] as List), hasLength(2));
      expect(find.widgetWithText(TextField, 'Where is the dog'), findsOneWidget);
      expect(find.textContaining('Done: Make subtitles'), findsOneWidget);

      // One undo removes them (the plan is one undo step).
      final undo = find.byKey(const Key('undoButton'));
      await tester.ensureVisible(undo);
      await tester.tap(undo);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, 'Where is the dog'), findsNothing);
      expect(find.text('2. second.mp4'), findsOneWidget);
    });

    testWidgets('missing Whisper is reported, nothing is claimed', (tester) async {
      await pumpEditor(
        tester,
        fakeBackend(
          whisperMissing: true,
          aiReplies: {
            'add subtitles': [
              {'action': 'make_subtitles', 'language': 'auto'},
            ],
          },
        ),
      );
      await say(tester, 'add subtitles');
      await confirm(tester);
      expect(transcribeRequests, hasLength(1));
      expect(find.textContaining('need whisper.cpp'), findsWidgets);
      expect(find.textContaining('Done: Make subtitles'), findsNothing);
    });

    testWidgets('works offline with the keyword parser when Ollama is down',
        (tester) async {
      await pumpEditor(tester, fakeBackend(ollamaDown: true));
      await say(tester, 'add subtitles in Tamil');
      expect(find.textContaining('Using basic keyword commands'), findsOneWidget);
      expect(find.textContaining('Whisper in Tamil'), findsOneWidget);
      await confirm(tester);
      expect(transcribeRequests.single['language'], 'ta');
      expect(find.widgetWithText(TextField, 'He ran home'), findsOneWidget);
    });
  });
}

Map<String, dynamic> _asset(String id, String filename) => {
  'id': id,
  'filename': filename,
  'file_size_bytes': 1024,
  'duration_seconds': 5.0,
  'width': 1280,
  'height': 720,
  'frame_rate': 24.0,
  'video_codec': 'h264',
  'audio_codec': 'aac',
  'thumbnail_url': '/media/$id/thumbnail',
  'created_at': '2026-11-27T00:00:00Z',
};
