import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_studio/media_library.dart';
import 'package:movie_studio/movie_brain/brain_everywhere.dart';
import 'package:movie_studio/movie_brain/brain_hub.dart';

/// Movie Brain opened from a screen that is not the editor.
void main() {
  final hub = MovieBrainHub.instance;
  late List<String> exportsStarted;
  late List<Map<String, dynamic>> receivedContexts;

  http.Client fakeBackend(Map<String, List<Map<String, dynamic>>> replies) {
    exportsStarted = [];
    receivedContexts = [];
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/media') {
        return http.Response(jsonEncode([_asset('a' * 32, 'first.mp4')]), 200);
      }
      if (path == '/audio' || (path == '/exports' && request.method == 'GET')) {
        return http.Response('[]', 200);
      }
      if (path == '/exports' && request.method == 'POST') {
        exportsStarted.add(request.body);
        return http.Response('{"detail":"not in this test"}', 503);
      }
      if (path == '/brain/status') {
        return http.Response(
          jsonEncode({
            'default_provider': 'ollama',
            'ollama': {
              'running': true,
              'model_installed': true,
              'model': 'm',
              'message': 'Local AI is ready.',
            },
            'gemini': {'configured': false},
          }),
          200,
        );
      }
      if (path == '/brain/interpret') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        receivedContexts.add(Map<String, dynamic>.from(body['context'] as Map));
        final text = body['text'] as String;
        final reply = replies[text];
        if (reply == null) return http.Response('{"detail":"no reply"}', 500);
        return http.Response(jsonEncode({'actions': reply}), 200);
      }
      return http.Response('{"detail":"Unexpected request"}', 404);
    });
    addTearDown(client.close);
    return client;
  }

  Future<void> pumpApp(
    WidgetTester tester,
    http.Client client,
    Size size,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    hub.resetForTest();
    addTearDown(hub.resetForTest);
    hub.editorBuilder = () => MediaLibraryScreen(client: client);
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: hub.navigatorKey,
        builder: (context, child) => MovieBrainEverywhere(child: child!),
        home: const Scaffold(body: Center(child: Text('Story Writer screen'))),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> ask(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const Key('globalBrainInput')), text);
    await tester.tap(find.byKey(const Key('globalBrainExecute')));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'real panel composition keeps dropdown under Material and bounded',
    (tester) async {
      final client = fakeBackend({});
      await pumpApp(tester, client, const Size(420, 900));

      await tester.tap(find.byKey(const Key('movieBrainEverywhereButton')));
      await tester.pumpAndSettle();

      final dropdown = find.byKey(const Key('globalBrainProvider'));
      expect(dropdown, findsOneWidget);
      expect(
        find.ancestor(of: dropdown, matching: find.byType(Material)),
        findsWidgets,
      );

      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      expect(find.text('Gemini (online)'), findsOneWidget);
    },
  );

  testWidgets('reopening desktop panel twice leaves no layout exceptions', (
    tester,
  ) async {
    final client = fakeBackend({});
    await pumpApp(tester, client, const Size(1400, 1000));

    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.tap(find.byKey(const Key('movieBrainEverywhereButton')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('globalBrainProvider')), findsOneWidget);
      await tester.tap(find.byTooltip('Close Movie Brain'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('side panel on PC opens the editor and keeps plan / Confirm', (
    tester,
  ) async {
    await pumpApp(
      tester,
      fakeBackend({
        'add first.mp4': [
          {'action': 'add_clip', 'asset': 'first.mp4'},
        ],
        'mute clip 1 and fade it out': [
          {
            'action': 'set_volume',
            'target': 'clip',
            'clip': 1,
            'volume_percent': 0,
          },
          {
            'action': 'fade',
            'target': 'clip',
            'clip': 1,
            'direction': 'out',
            'seconds': 2,
          },
        ],
      }),
      const Size(1400, 1000),
    );
    expect(find.text('Story Writer screen'), findsOneWidget);
    hub.setWorkspace('story');
    await tester.tap(find.byKey(const Key('movieBrainEverywhereButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('globalBrainInput')), findsOneWidget);

    // No editor yet: the request opens it, runs, and the panel comes back.
    await ask(tester, 'add first.mp4');
    expect(find.text('1. first.mp4'), findsOneWidget);
    expect(find.byKey(const Key('globalBrainInput')), findsOneWidget);
    expect(receivedContexts.single['workspace'], 'story');
    expect(receivedContexts.single['recent_instructions'], isEmpty);

    await ask(tester, 'mute clip 1 and fade it out');
    expect(receivedContexts.last['workspace'], 'story');
    expect(receivedContexts.last['recent_instructions'], ['add first.mp4']);
    expect(find.textContaining('Mute clip 1.'), findsWidgets);
    expect(find.byKey(const Key('globalBrainConfirm')), findsOneWidget);
    await tester.tap(find.byKey(const Key('globalBrainConfirm')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('globalBrainStatus'))).data,
      contains('Done: Fade out clip 1 over 2 seconds.'),
    );
    expect(find.byKey(const Key('globalBrainConfirm')), findsNothing);
  });

  testWidgets('bottom sheet on phone; Cancel changes nothing', (tester) async {
    await pumpApp(
      tester,
      fakeBackend({
        'add first.mp4': [
          {'action': 'add_clip', 'asset': 'first.mp4'},
        ],
        'remove clip 1': [
          {'action': 'remove_clip', 'clip': 1},
        ],
      }),
      const Size(420, 900),
    );
    await tester.tap(find.byKey(const Key('movieBrainEverywhereButton')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await ask(tester, 'add first.mp4');
    expect(find.byType(BottomSheet), findsOneWidget);
    await ask(tester, 'remove clip 1');
    await tester.tap(find.byKey(const Key('globalBrainCancel')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('globalBrainStatus'))).data,
      'Plan cancelled. Nothing was changed.',
    );
    expect(find.text('1. first.mp4'), findsOneWidget);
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
