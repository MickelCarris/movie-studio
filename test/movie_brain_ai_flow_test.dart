import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_studio/media_library.dart';

/// End-to-end Movie Brain flows in the Media Library with a simulated AI.
void main() {
  group('Movie Brain with simulated AI', () {
    late List<String> exportsStarted;

    http.Client fakeBackend({
      Map<String, List<Map<String, dynamic>>> aiReplies = const {},
      bool ollamaDown = false,
      bool hasMusicFile = true,
    }) {
      exportsStarted = [];
      final client = MockClient((request) async {
        final path = request.url.path;
        if (request.method == 'GET' && path == '/media') {
          return http.Response(
            jsonEncode([
              _asset('a' * 32, 'first.mp4'),
              _asset('b' * 32, 'second.mp4'),
              _asset('c' * 32, 'third.mp4'),
            ]),
            200,
          );
        }
        if (request.method == 'GET' && path == '/audio') {
          return http.Response(
            jsonEncode([
              if (hasMusicFile)
                {
                  'id': 'd' * 32,
                  'filename': 'calm_piano.mp3',
                  'file_size_bytes': 2048,
                  'duration_seconds': 95.0,
                  'audio_codec': 'mp3',
                  'created_at': '2026-11-27T00:00:00Z',
                },
            ]),
            200,
          );
        }
        if (request.method == 'GET' && path == '/exports') {
          return http.Response('[]', 200);
        }
        if (request.method == 'POST' && path == '/exports') {
          exportsStarted.add(request.body);
          return http.Response(_jobJson('queued'), 202);
        }
        if (request.method == 'GET' && path == '/exports/test-job') {
          return http.Response(_jobJson('completed'), 200);
        }
        if (path == '/brain/status') {
          return http.Response(
            jsonEncode({
              'default_provider': 'ollama',
              'ollama': {
                'running': !ollamaDown,
                'model_installed': !ollamaDown,
                'model': 'qwen3.5:2b-q4_K_M',
                'message': ollamaDown
                    ? "The local AI (Ollama) isn't running."
                    : 'Local AI is ready.',
              },
              'gemini': {'configured': false},
            }),
            200,
          );
        }
        if (path == '/brain/shotlist') {
          return http.Response(
            jsonEncode({
              'shots': [
                {'number': 1, 'description': 'A robot dips a brush', 'duration_seconds': 4},
                {'number': 2, 'description': 'The canvas glows', 'duration_seconds': 3},
              ],
            }),
            200,
          );
        }
        if (path == '/brain/interpret') {
          if (ollamaDown) {
            return http.Response(
              jsonEncode({
                'detail': {
                  'code': 'ollama_not_running',
                  'message': "The local AI (Ollama) isn't running.",
                },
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

    Future<void> pumpWithThreeClips(WidgetTester tester, http.Client client) async {
      tester.view.physicalSize = const Size(1280, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(home: MediaLibraryScreen(client: client)));
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byTooltip('Add to sequence').first);
        await tester.pumpAndSettle();
      }
      expect(find.text('3. third.mp4'), findsOneWidget);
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

    testWidgets('multi-step sentence shows a plan and runs only after Confirm',
        (tester) async {
      await pumpWithThreeClips(
        tester,
        fakeBackend(aiReplies: {
          'remove the last clip and save my movie': [
            {'action': 'remove_clip', 'clip': 3},
            {'action': 'export'},
          ],
        }),
      );
      await say(tester, 'remove the last clip and save my movie');

      expect(find.textContaining('Remove clip 3 from the sequence.'), findsOneWidget);
      expect(find.textContaining('Export the current sequence as MP4.'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      // Nothing happened yet.
      expect(find.text('3. third.mp4'), findsOneWidget);
      expect(exportsStarted, isEmpty);

      await confirm(tester);
      expect(find.text('3. third.mp4'), findsNothing);
      expect(exportsStarted, hasLength(1));
      expect(exportsStarted.single, isNot(contains('c' * 32)));
      expect(find.text('MP4 export is ready to download.'), findsOneWidget);
    });

    testWidgets('Cancel discards the plan and changes nothing', (tester) async {
      await pumpWithThreeClips(
        tester,
        fakeBackend(aiReplies: {
          'delete everything': [
            {'action': 'remove_clip', 'clip': 1},
            {'action': 'remove_clip', 'clip': 2},
            {'action': 'remove_clip', 'clip': 3},
          ],
        }),
      );
      await say(tester, 'delete everything');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Plan cancelled. Nothing was changed.'), findsOneWidget);
      expect(find.text('1. first.mp4'), findsOneWidget);
      expect(find.text('3. third.mp4'), findsOneWidget);
    });

    testWidgets('positions refer to the sequence as it was when planned',
        (tester) async {
      await pumpWithThreeClips(
        tester,
        fakeBackend(aiReplies: {
          'remove clips 1 and 2': [
            {'action': 'remove_clip', 'clip': 1},
            {'action': 'remove_clip', 'clip': 2},
          ],
        }),
      );
      await say(tester, 'remove clips 1 and 2');
      await confirm(tester);
      // Without the snapshot, the second removal would hit third.mp4.
      expect(find.text('1. third.mp4'), findsOneWidget);
      expect(find.text('1. first.mp4'), findsNothing);
      expect(find.text('2. second.mp4'), findsNothing);
      expect(find.text('2. third.mp4'), findsNothing);
    });

    testWidgets('split creates two clips from one', (tester) async {
      await pumpWithThreeClips(
        tester,
        fakeBackend(aiReplies: {
          'split the first clip at 2 seconds': [
            {'action': 'split_clip', 'clip': 1, 'at': 2},
          ],
        }),
      );
      await say(tester, 'split the first clip at 2 seconds');
      await confirm(tester);
      expect(find.text('1. first.mp4'), findsOneWidget);
      expect(find.text('2. first.mp4'), findsOneWidget);
      expect(find.text('4. third.mp4'), findsOneWidget);
      expect(find.text('Split clip 1 at 2.00 seconds.'), findsOneWidget);
    });

    testWidgets('AI question is shown instead of running anything',
        (tester) async {
      await pumpWithThreeClips(
        tester,
        fakeBackend(aiReplies: {
          'make it better': [
            {'action': 'clarify', 'question': 'What should I change?'},
          ],
        }),
      );
      await say(tester, 'make it better');
      expect(find.text('What should I change?'), findsOneWidget);
      expect(find.text('Confirm'), findsNothing);
    });

    testWidgets('Ollama not running: clear message, keyword commands still work',
        (tester) async {
      await pumpWithThreeClips(tester, fakeBackend(ollamaDown: true));
      expect(find.textContaining("isn't running"), findsWidgets);
      await say(tester, 'export the video');
      expect(
        find.textContaining('Using basic keyword commands for now.'),
        findsOneWidget,
      );
      await confirm(tester);
      expect(exportsStarted, hasLength(1));
    });

    testWidgets('shot list from a sentence, ready for Cloud Render',
        (tester) async {
      await pumpWithThreeClips(
        tester,
        fakeBackend(aiReplies: {
          'make a shot list about a robot painting': [
            {
              'action': 'generate_shotlist',
              'idea': 'a robot painting',
              'max_shots': 2,
            },
          ],
        }),
      );
      await say(tester, 'make a shot list about a robot painting');
      expect(find.textContaining('Make a shot list for: a robot painting'),
          findsOneWidget);
      await confirm(tester);
      expect(find.text('Shot list ready: 2 shots, about 7 seconds.'),
          findsOneWidget);
      expect(find.text('Shot list: 2 shots, about 7 seconds'), findsOneWidget);
      await tester.tap(find.text('Shot list: 2 shots, about 7 seconds'));
      await tester.pumpAndSettle();
      expect(find.text('Make Kaggle render package'), findsOneWidget);
      expect(find.text('Import rendered shots'), findsOneWidget);
      expect(find.text('1. A robot dips a brush'), findsOneWidget);
    });

    testWidgets('music, volume, fades, titles, transitions and format reach the exporter',
        (tester) async {
      await pumpWithThreeClips(
        tester,
        fakeBackend(aiReplies: {
          'make it a quiet piano Short with a title and credits': [
            {'action': 'add_music', 'music': 'calm_piano.mp3', 'volume_percent': 40},
            {'action': 'set_volume', 'target': 'music', 'volume_percent': 20},
            {'action': 'set_volume', 'target': 'clip', 'clip': 2, 'volume_percent': 0},
            {'action': 'fade', 'target': 'movie', 'direction': 'out', 'seconds': 2},
            {
              'action': 'add_title',
              'text': 'The Lost Dog',
              'at': 0,
              'duration_seconds': 3,
              'screen_position': 'top',
              'size': 'large',
              'color': '#FFD60A',
            },
            {'action': 'add_credits', 'text': 'Directed by Maya', 'at': 5, 'duration_seconds': 8},
            {'action': 'add_transition', 'style': 'crossfade', 'seconds': 1},
            {'action': 'set_export', 'resolution': '1080p', 'aspect': '9:16'},
          ],
          'save my movie': [
            {'action': 'export'},
          ],
        }),
      );
      await say(tester, 'make it a quiet piano Short with a title and credits');
      expect(find.textContaining("Add 'calm_piano.mp3' as background music at 40%."), findsOneWidget);
      expect(find.textContaining('Mute clip 2.'), findsOneWidget);
      expect(find.textContaining('Fade out the movie over 2 seconds.'), findsOneWidget);
      await confirm(tester);
      expect(find.textContaining('Done: Set the export format'), findsOneWidget);
      expect(find.textContaining('Music: calm_piano.mp3'), findsOneWidget);
      expect(find.text('The Lost Dog'), findsOneWidget);

      await say(tester, 'save my movie');
      await confirm(tester);
      final body = jsonDecode(exportsStarted.single) as Map<String, dynamic>;
      final clips = (body['clips'] as List).cast<Map<String, dynamic>>();
      expect(clips[1]['muted'], isTrue);
      expect(clips[2]['fade_out_seconds'], 2);
      expect([for (final c in clips) c['transition']], ['crossfade', 'crossfade', 'cut']);
      expect(body['music'], {
        'audio_id': 'd' * 32,
        'start_seconds': 0.0,
        'volume_percent': 20.0,
        'fade_in_seconds': 0.0,
        'fade_out_seconds': 2.0,
        'loop': true,
      });
      final titles = (body['titles'] as List).cast<Map<String, dynamic>>();
      expect(titles.first['text'], 'The Lost Dog');
      expect(titles.first['color'], '#FFD60A');
      expect(titles.first['position'], 'top');
      expect(titles.last['kind'], 'credits');
      expect(body['settings'], {'resolution': '1080p', 'aspect': '9:16', 'fit': 'pad'});
    });

    testWidgets('undo reverts a whole Movie Brain plan; redo brings it back',
        (tester) async {
      await pumpWithThreeClips(
        tester,
        fakeBackend(aiReplies: {
          'remove clips 1 and 2': [
            {'action': 'remove_clip', 'clip': 1},
            {'action': 'remove_clip', 'clip': 2},
          ],
          'undo that': [
            {'action': 'undo'},
          ],
        }),
      );
      await say(tester, 'remove clips 1 and 2');
      await confirm(tester);
      expect(find.text('1. third.mp4'), findsOneWidget);

      await say(tester, 'undo that');
      await confirm(tester);
      expect(find.text('1. first.mp4'), findsOneWidget);
      expect(find.text('3. third.mp4'), findsOneWidget);

      await tester.tap(find.byKey(const Key('redoButton')));
      await tester.pumpAndSettle();
      expect(find.text('1. third.mp4'), findsOneWidget);
      expect(find.text('2. second.mp4'), findsNothing);

      await tester.tap(find.byKey(const Key('undoButton')));
      await tester.pumpAndSettle();
      expect(find.text('2. second.mp4'), findsOneWidget);
    });

    testWidgets('editor undo covers adding clips and typing trims', (tester) async {
      await pumpWithThreeClips(tester, fakeBackend());
      final endField = find.byKey(const ValueKey('trim-end-0'));
      await tester.tap(endField);
      await tester.pumpAndSettle();
      await tester.enterText(endField, '2.0');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('undoButton')));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byKey(const ValueKey('trim-end-0')));
      expect(field.controller!.text, '5.00');
      // The three adds are undoable too.
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const Key('undoButton')));
        await tester.pumpAndSettle();
      }
      expect(find.text('1. first.mp4'), findsNothing);
      expect(
        tester.widget<IconButton>(find.byKey(const Key('undoButton'))).onPressed,
        isNull,
      );
    });

    testWidgets('music that was never imported is reported honestly', (tester) async {
      await pumpWithThreeClips(
        tester,
        fakeBackend(hasMusicFile: false, aiReplies: {
          'add calm piano music': [
            {'action': 'add_music', 'music': 'calm piano'},
          ],
        }),
      );
      await say(tester, 'add calm piano music');
      await confirm(tester);
      expect(find.textContaining("can't find the music file"), findsOneWidget);
      expect(find.textContaining('Music: '), findsNothing);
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

String _jobJson(String status) => jsonEncode({
  'id': 'test-job',
  'status': status,
  'progress_percent': status == 'completed' ? 100 : 0,
  'error_message': null,
  'download_url': status == 'completed' ? '/exports/test-job/download' : null,
  'duration_seconds': status == 'completed' ? 6.5 : null,
  'created_at': '2026-11-27T00:00:00Z',
  'updated_at': '2026-11-27T00:00:00Z',
});
