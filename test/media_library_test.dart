// ignore: deprecated_member_use
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_studio/character_profile.dart';
import 'package:movie_studio/media_library.dart';
import 'package:movie_studio/movie_brain/brain_ai_client.dart';
import 'package:movie_studio/movie_brain_core.dart';

void main() {
  testWidgets('shows an empty library and an import action', (tester) async {
    final client = MockClient((_) async => http.Response('[]', 200));
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(home: MediaLibraryScreen(client: client)),
    );
    await tester.pumpAndSettle();

    expect(find.text('No videos imported yet'), findsOneWidget);
    expect(find.text('Import video'), findsOneWidget);
  });

  testWidgets('shows a useful backend error and keeps refresh available', (
    tester,
  ) async {
    final client = MockClient(
      (_) async => http.Response(
        '{"detail":"Media tools are unavailable. Configure FFPROBE_PATH and FFMPEG_PATH."}',
        503,
      ),
    );
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(home: MediaLibraryScreen(client: client)),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Media tools are unavailable. Configure FFPROBE_PATH and FFMPEG_PATH.',
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('Refresh editor'), findsOneWidget);
    expect(find.text('Import video'), findsOneWidget);
  });

  testWidgets('exports selected clips in timeline order with trim values', (
    tester,
  ) async {
    // Tall enough for the whole editor (the preview panel added ~450 px).
    tester.view.physicalSize = const Size(1280, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final assets = [
      _asset('a' * 32, 'first.mp4'),
      _asset('b' * 32, 'second.mp4'),
    ];
    Map<String, dynamic>? submitted;
    final client = MockClient((request) async {
      if (request.method == 'GET' && request.url.path == '/media') {
        return http.Response(jsonEncode(assets), 200);
      }
      if (request.method == 'GET' && request.url.path == '/exports') {
        return http.Response('[]', 200);
      }
      if (request.method == 'POST' && request.url.path == '/exports') {
        submitted = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(_jobJson('queued'), 202);
      }
      if (request.method == 'GET' && request.url.path == '/exports/test-job') {
        return http.Response(_jobJson('completed'), 200);
      }
      return http.Response('{"detail":"Unexpected request"}', 404);
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(home: MediaLibraryScreen(client: client)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add to sequence').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add to sequence').first);
    await tester.pumpAndSettle();

// Check horizontal list (ReorderableListView) for clip order in the first track
    final listFinder = find.byType(ReorderableListView);
    expect(listFinder, findsOneWidget);
    expect(find.descendant(of: listFinder, matching: find.text('1. first.mp4')), findsOneWidget);
    expect(find.descendant(of: listFinder, matching: find.text('2. second.mp4')), findsOneWidget);

    // Test reorder logic directly by calling the callback (avoids Flutter animation bug in horizontal ReorderableListView tests)
    final state = tester.state(find.byType(MediaLibraryScreen)) as dynamic;
    state.reorderTimelineForTest(0, 0, 1); // Move first clip to position 1 (after second)
    await tester.pumpAndSettle();

    // Check horizontal list order after reorder
    expect(find.descendant(of: listFinder, matching: find.text('1. second.mp4')), findsOneWidget);
    expect(find.descendant(of: listFinder, matching: find.text('2. first.mp4')), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('trim-start-1')), '1.0');
    await tester.enterText(find.byKey(const ValueKey('trim-end-1')), '2.5');
    await tester.ensureVisible(find.text('🎬  Export Movie'));
    await tester.tap(find.text('🎬  Export Movie'));
    await tester.pumpAndSettle();

    expect(find.text('MP4 export is ready to download.'), findsOneWidget);
    expect(find.text('Download MP4'), findsOneWidget);
    final clips = (submitted?['clips'] as List).cast<Map<String, dynamic>>();
    expect(
      clips.map((c) => {
            'asset_id': c['asset_id'],
            'start_seconds': c['start_seconds'],
            'end_seconds': c['end_seconds'],
          }),
      [
        {'asset_id': 'b' * 32, 'start_seconds': 1.0, 'end_seconds': 2.5},
        {'asset_id': 'a' * 32, 'start_seconds': 0.0, 'end_seconds': 5.0},
      ],
    );
    // Untouched clips export with normal sound, no fades and plain cuts.
    expect(clips.first['volume_percent'], 100);
    expect(clips.first['muted'], false);
    expect(clips.first['transition'], 'cut');
    expect(submitted?['titles'], isEmpty);
    expect(submitted?.containsKey('music'), isFalse);
    expect(submitted?['settings'], {'resolution': '720p', 'aspect': '16:9', 'fit': 'pad'});
  });
  // --- Render package helpers (pure-function unit tests) ---

  test('enrichShotsWithSceneCharacters: fills characters from scene when shot has none', () {
    final scenes = [
      ScenePlanningSnapshot(
        id: 's1', title: 'Harbour', characterNames: ['Callum', 'Zara'],
      ),
    ];
    final shots = [
      const BrainShot(number: 1, description: 'Wide shot', scene: 'harbour'),
      const BrainShot(number: 2, description: 'Close-up', scene: 'harbour', characters: ['Unit 7']),
    ];
    final enriched = enrichShotsWithSceneCharacters(shots, scenes);
    expect(enriched[0].characters, ['Callum', 'Zara']);
    expect(enriched[1].characters, ['Unit 7']); // already set, unchanged
  });

  test('enrichShotsWithSceneCharacters: case-insensitive scene match', () {
    final scenes = [
      ScenePlanningSnapshot(id: 's1', title: 'Jungle Scene', characterNames: ['Tomas']),
    ];
    final shots = [const BrainShot(number: 1, description: 'd', scene: 'jungle scene')];
    final enriched = enrichShotsWithSceneCharacters(shots, scenes);
    expect(enriched[0].characters, ['Tomas']);
  });

  test('buildCharacterSheets: returns sheets only for characters in shots', () {
    final profile = CharacterProfile(
      id: 'p1', name: 'Zara Voss', age: '28', genderPresentation: 'Feminine',
      storyRole: 'Pilot', personality: 'Brave', appearance: 'Athletic',
      faceDetails: '', hairstyle: 'Short bob', clothing: 'Flight suit',
      voiceDescription: 'Firm', background: '',
    );
    final shots = [const BrainShot(number: 1, description: 'd', characters: ['Zara Voss'])];
    final sheets = buildCharacterSheets(shots, [profile]);
    expect(sheets.keys, containsAll(['Zara Voss']));
    expect(sheets['Zara Voss'], contains('Zara Voss'));
    expect(sheets['Zara Voss'], contains('Pilot'));
  });

  test('buildCharacterSheets: excludes characters with no matching profile', () {
    final shots = [const BrainShot(number: 1, description: 'd', characters: ['Ghost'])];
    final sheets = buildCharacterSheets(shots, []);
    expect(sheets, isEmpty);
  });

  testWidgets('multi-track UI is hidden when flag is off (default)', (tester) async {
    final client = MockClient((request) async {
      return http.Response('[]', 200);
    });
    await tester.pumpWidget(
      MaterialApp(home: MediaLibraryScreen(client: client)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add Video Track'), findsNothing);
    expect(find.text('Add Audio Track'), findsNothing);
  });

  testWidgets('multi-track UI is visible when flag is on', (tester) async {
    final client = MockClient((request) async {
      if (request.url.path == '/media') {
        return http.Response(jsonEncode([
          {
            'id': 'a1',
            'filename': 'first.mp4',
            'file_size_bytes': 1024,
            'duration_seconds': 5.0,
            'width': 1280,
            'height': 720,
            'frame_rate': 24.0,
            'video_codec': 'h264',
            'audio_codec': 'aac',
            'thumbnail_url': '/media/a1/thumbnail',
          },
        ]), 200);
      }
      return http.Response('[]', 200);
    });
    await tester.pumpWidget(
      MaterialApp(home: MediaLibraryScreen(client: client, multiTrackEnabled: true)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add to sequence').first);
    await tester.pumpAndSettle();
    expect(find.text('Add Video Track'), findsOneWidget);
    expect(find.text('Add Audio Track'), findsOneWidget);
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
};

String _jobJson(String status) => jsonEncode({
  'id': 'test-job',
  'status': status,
  'progress_percent': status == 'completed' ? 100 : 0,
  'error_message': null,
  'download_url': status == 'completed' ? '/exports/test-job/download' : null,
  'duration_seconds': status == 'completed' ? 6.5 : null,
});
