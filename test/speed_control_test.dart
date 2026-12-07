import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_studio/editor/project_model.dart';
import 'package:movie_studio/media_library.dart';
import 'package:movie_studio/movie_brain/brain_ai_client.dart';
import 'package:movie_studio/movie_brain/brain_hub.dart';
import 'package:movie_studio/movie_brain_core.dart';

/// Speed control: slow motion, fast forward and reverse, in the editor and
/// through Movie Brain.
void main() {
  group('model', () {
    test('speed and reverse round-trip and are clamped', () {
      final effects = ClipEffects(speed: 0.5, reversed: true);
      expect(effects.isDefault, isFalse);
      expect(effects.toJson()['speed'], 0.5);
      expect(effects.toJson()['reverse'], isTrue);
      final copy = effects.copy();
      expect(copy.speed, 0.5);
      expect(copy.reversed, isTrue);
      expect(ClipEffects.fromJson({'speed': 10}).speed, maxClipSpeed);
      expect(ClipEffects.fromJson({'speed': 0}).speed, minClipSpeed);
      // Old projects without speed load at normal speed.
      expect(ClipEffects.fromJson({}).speed, 1);
      expect(ClipEffects.fromJson({}).reversed, isFalse);
    });

    test('movie length follows speed', () {
      expect(ClipEffects(speed: 0.5).movieSeconds(4), 8);
      expect(ClipEffects(speed: 2).movieSeconds(4), 2);
      expect(speedLabel(0.5), '0.5× (slow motion)');
      expect(speedLabel(2), '2× (fast forward)');
      expect(speedLabel(1), '1× (normal)');
    });
  });

  group('Movie Brain mapping and keyword fallback', () {
    test('AI set_speed becomes an approved project step', () {
      final steps = stepsFromAiActions(
        [
          {'action': 'set_speed', 'clip': 2, 'speed': 0.5},
          {'action': 'set_speed', 'clip': 3, 'reverse': true},
          {'action': 'set_speed', 'speed': 2, 'reverse': true},
        ],
        context: const MovieBrainProjectContext(),
      );
      final descriptions = [for (final s in steps) s.description];
      expect(descriptions, [
        'Play clip 2 at 0.5× (slow motion).',
        'Play clip 3 backwards.',
        'Play every clip at 2× (fast forward) and backwards.',
      ]);
      expect(steps.every((s) => s.requiresApproval), isTrue);
      expect((steps.first as BrainProjectEditStep).op, 'set_speed');
    });

    test('keyword parser understands speed sentences offline', () {
      Map<String, dynamic>? args(String text) =>
          (MovieBrainOrchestrator.trySpeedInstruction(text, clipCount: 3)
                  as BrainProjectEditStep?)
              ?.args;
      expect(args('make the second clip slow motion'), {'clip': 2, 'speed': 0.5});
      expect(args('speed up the first clip 2x'), {'clip': 1, 'speed': 2.0});
      expect(args('play the last clip in reverse'), {'clip': 3, 'reverse': true});
      expect(args('fast forward clip 2'), {'clip': 2, 'speed': 2});
      expect(args('slow everything down 4x'), {'speed': 0.25});
      expect(args('clip 1 at 75% speed'), {'clip': 1, 'speed': 0.75});
      expect(args('back to normal speed for clip 2'), {'clip': 2, 'speed': 1});
      expect(args('make a fast-paced edit'), isNull);
      expect(args('add a title'), isNull);
      expect(
        MovieBrainOrchestrator.trySpeedInstruction('clip 1 at 10x speed'),
        isA<BrainClarificationStep>(),
      );
    });
  });

  group('in the editor', () {
    late List<Map<String, dynamic>> exports;

    http.Client fakeBackend({
      Map<String, List<Map<String, dynamic>>> aiReplies = const {},
      bool ollamaDown = false,
      double secondClipSeconds = 5,
    }) {
      exports = [];
      final client = MockClient((request) async {
        final path = request.url.path;
        if (path == '/media') {
          return http.Response(
            jsonEncode([
              _asset('a' * 32, 'first.mp4', 5),
              _asset('b' * 32, 'second.mp4', secondClipSeconds),
            ]),
            200,
          );
        }
        if (path == '/audio' || (path == '/exports' && request.method == 'GET')) {
          return http.Response('[]', 200);
        }
        if (path == '/exports' && request.method == 'POST') {
          exports.add(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(_jobJson('queued'), 202);
        }
        if (path == '/exports/test-job') return http.Response(_jobJson('completed'), 200);
        if (path == '/brain/status') {
          return http.Response(
            jsonEncode({
              'ollama': {'running': !ollamaDown, 'model_installed': !ollamaDown, 'model': 'm', 'message': 'ok'},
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
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final reply = aiReplies[body['text']];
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

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> say(WidgetTester tester, String text) async {
      final input = find.byKey(const Key('movieBrainInput'));
      await tester.ensureVisible(input);
      await tester.enterText(input, text);
      await tester.tap(find.text('Execute').first);
      await tester.pumpAndSettle();
    }

    Future<Map<String, dynamic>> exportBody(WidgetTester tester) async {
      await tap(tester, find.text('🎬  Export Movie'));
      return exports.last;
    }

    testWidgets('speed and reverse from the clip panel reach the exporter, undoably',
        (tester) async {
      await pumpEditor(tester, fakeBackend());
      await tap(tester, find.text('Sound, speed, fades & transition').first);
      await tap(tester, find.byKey(const ValueKey('clip-speed-0')));
      await tap(tester, find.text('0.5× (slow motion)').last);
      await tap(tester, find.byKey(const ValueKey('clip-reverse-0')));
      expect(find.textContaining('0.5× (slow motion) · reversed'), findsOneWidget);

      var clips = (await exportBody(tester))['clips'] as List;
      expect(clips[0]['speed'], 0.5);
      expect(clips[0]['reverse'], isTrue);
      expect(clips[1]['speed'], 1);

      await tap(tester, find.byKey(const Key('undoButton'))); // reverse off
      clips = (await exportBody(tester))['clips'] as List;
      expect(clips[0]['reverse'], isFalse);
      expect(clips[0]['speed'], 0.5);
    });

    testWidgets('"make the second clip slow motion" via Movie Brain, then a title at the end',
        (tester) async {
      await pumpEditor(
        tester,
        fakeBackend(aiReplies: {
          'make the second clip slow motion': [
            {'action': 'set_speed', 'clip': 2, 'speed': 0.5},
          ],
          'title at the very end': [
            // 5 s + 10 s (slowed) = 15 s movie; the AI puts a 3 s title at 12 s.
            {'action': 'add_title', 'text': 'Fin', 'at': 12, 'duration_seconds': 3},
          ],
        }),
      );
      await say(tester, 'make the second clip slow motion');
      expect(find.textContaining('Play clip 2 at 0.5× (slow motion).'), findsOneWidget);
      expect(exports, isEmpty);
      await tap(tester, find.text('Confirm'));
      expect(find.textContaining('Done: Play clip 2'), findsOneWidget);

      // Would be refused as "after the movie ends" if speed were ignored.
      await say(tester, 'title at the very end');
      await tap(tester, find.text('Confirm'));
      expect(find.textContaining('Done: Add title'), findsOneWidget);

      final body = await exportBody(tester);
      final clips = body['clips'] as List;
      expect(clips[1]['speed'], 0.5);
      expect(clips[0]['speed'], 1);
      expect((body['titles'] as List).single['start_seconds'], 12);
    });

    testWidgets('a long clip is not reversed; the reason is shown', (tester) async {
      await pumpEditor(
        tester,
        fakeBackend(secondClipSeconds: 45, aiReplies: {
          'play clip 2 backwards': [
            {'action': 'set_speed', 'clip': 2, 'reverse': true},
          ],
        }),
      );
      await say(tester, 'play clip 2 backwards');
      await tap(tester, find.text('Confirm'));
      expect(find.textContaining('reversed clips can be up to 20 s'), findsOneWidget);
      final clips = (await exportBody(tester))['clips'] as List;
      expect(clips[1]['reverse'], isFalse);
    });

    testWidgets('offline keyword fallback reverses the last clip', (tester) async {
      await pumpEditor(tester, fakeBackend(ollamaDown: true));
      await say(tester, 'play the last clip in reverse');
      expect(find.textContaining('Using basic keyword commands'), findsOneWidget);
      expect(find.textContaining('Play clip 2 backwards.'), findsOneWidget);
      await tap(tester, find.text('Confirm'));
      final clips = (await exportBody(tester))['clips'] as List;
      expect(clips[1]['reverse'], isTrue);
      expect(clips[0]['reverse'], isFalse);
    });
  });
}

Map<String, dynamic> _asset(String id, String filename, double seconds) => {
  'id': id,
  'filename': filename,
  'file_size_bytes': 1024,
  'duration_seconds': seconds,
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
