import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_studio/media_library.dart';

void main() {
  group('Movie Brain execution', () {
    List<Map<String, dynamic>> assets() => [
          _asset('a' * 32, 'first.mp4'),
          _asset('b' * 32, 'second.mp4'),
        ];

    http.Client clientWithAssets() {
      final client = MockClient((request) async {
        if (request.method == 'GET' && request.url.path == '/media') {
          return http.Response(jsonEncode(assets()), 200);
        }
        if (request.method == 'GET' && request.url.path == '/exports') {
          return http.Response('[]', 200);
        }
        if (request.method == 'POST' && request.url.path == '/exports') {
          return http.Response(_jobJson('queued'), 202);
        }
        if (request.method == 'GET' &&
            request.url.path == '/exports/test-job') {
          return http.Response(_jobJson('completed'), 200);
        }
        return http.Response('{"detail":"Unexpected request"}', 404);
      });
      addTearDown(client.close);
      return client;
    }

    Future<void> pumpWithBrain(
      WidgetTester tester, {
      required http.Client client,
      bool addFirstToTimeline = false,
    }) async {
      tester.view.physicalSize = const Size(1280, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(MaterialApp(home: MediaLibraryScreen(client: client)));
      await tester.pumpAndSettle();
      if (addFirstToTimeline) {
        await tester.tap(find.byTooltip('Add to sequence').first);
        await tester.pumpAndSettle();
        expect(find.text('1. first.mp4'), findsOneWidget);
      }
    }

    Future<void> typeBrainInstruction(
      WidgetTester tester,
      String instruction,
    ) async {
      final brainInput = find.byWidgetPredicate(
        (widget) => widget is TextField &&
            widget.decoration is InputDecoration &&
            (widget.decoration as InputDecoration).hintText ==
                'e.g. "Trim my first clip to 5 seconds" or "Export the video"',
      );
      await tester.ensureVisible(brainInput);
      await tester.enterText(brainInput, instruction);
    }

    testWidgets('adds an imported clip to the sequence', (tester) async {
      final client = clientWithAssets();
      await pumpWithBrain(tester, client: client);

      await typeBrainInstruction(tester, 'add first.mp4 to the sequence');
      final executeButton = find.text('Execute').first;
      await tester.ensureVisible(executeButton);
      await tester.tap(executeButton);
      await tester.pumpAndSettle();

      expect(
        find.text('first.mp4 added to the edit sequence.'),
        findsAtLeastNWidgets(1),
      );
      expect(find.text('1. first.mp4'), findsOneWidget);
    });

    testWidgets('trims a timeline clip after approval', (tester) async {
      final client = clientWithAssets();
      await pumpWithBrain(tester, client: client, addFirstToTimeline: true);

      await typeBrainInstruction(tester, 'trim the first clip start 1 end 3');
      final executeButton = find.text('Execute').first;
      await tester.ensureVisible(executeButton);
      await tester.tap(executeButton);
      await tester.pumpAndSettle();

      // Trim is potentially state-changing, so approval is requested first.
      expect(find.text('Confirm'), findsOneWidget);
      expect(find.text('Trimmed first.mp4'), findsNothing);

      final confirmButton = find.text('Confirm').first;
      await tester.ensureVisible(confirmButton);
      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      expect(
        find.text('Trimmed clip 1 from 1.00 to 3.00 seconds.'),
        findsOneWidget,
      );
    });

    testWidgets('export runs and success is confirmed after backend verification',
        (tester) async {
      final submitted = <String, dynamic>{};
      final client = MockClient((request) async {
        if (request.method == 'GET' && request.url.path == '/media') {
          return http.Response(jsonEncode(assets()), 200);
        }
        if (request.method == 'GET' && request.url.path == '/exports') {
          return http.Response('[]', 200);
        }
        if (request.method == 'POST' && request.url.path == '/exports') {
          submitted.addAll(jsonDecode(request.body) as Map<String, dynamic>);
          return http.Response(_jobJson('queued'), 202);
        }
        if (request.method == 'GET' &&
            request.url.path == '/exports/test-job') {
          return http.Response(_jobJson('completed'), 200);
        }
        return http.Response('{"detail":"Unexpected request"}', 404);
      });
      addTearDown(client.close);

      await pumpWithBrain(tester, client: client, addFirstToTimeline: true);

      await typeBrainInstruction(tester, 'export the video');
      final executeButton = find.text('Execute').first;
      await tester.ensureVisible(executeButton);
      await tester.tap(executeButton);
      await tester.pumpAndSettle();

      // Proposed action shown and approval requested.
      expect(
        find.textContaining('Export the current sequence as MP4.'),
        findsOneWidget,
      );
      expect(find.text('Confirm'), findsOneWidget);

      final confirmButton = find.text('Confirm').first;
      await tester.ensureVisible(confirmButton);
      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      // Success only after the backend reports completed.
      expect(find.text('MP4 export is ready to download.'), findsOneWidget);
      expect(
        submitted['clips'],
        [
          {
            'asset_id': 'a' * 32,
            'start_seconds': 0.0,
            'end_seconds': 5.0,
          },
        ],
      );
    });

    testWidgets('invalid command shows an error and does not execute',
        (tester) async {
      final client = clientWithAssets();
      await pumpWithBrain(tester, client: client);

      await typeBrainInstruction(tester, 'make me a sandwich');
      final executeButton = find.text('Execute').first;
      await tester.ensureVisible(executeButton);
      await tester.tap(executeButton);
      await tester.pumpAndSettle();

      expect(
        find.textContaining("I didn't recognize that command"),
        findsOneWidget,
      );
      expect(find.text('1. first.mp4'), findsNothing);
    });

    testWidgets('ambiguous trim asks for clarification instead of guessing',
        (tester) async {
      final client = clientWithAssets();
      await pumpWithBrain(tester, client: client);

      await typeBrainInstruction(tester, 'trim my first clip to 5 seconds');
      final executeButton = find.text('Execute').first;
      await tester.ensureVisible(executeButton);
      await tester.tap(executeButton);
      await tester.pumpAndSettle();

      // The clarification message asks about duration vs end-at specifically,
      // not the auto-edit panel's "Target duration (seconds)" label.
      expect(
        find.textContaining('Do you want the clip to run for that many seconds'),
        findsOneWidget,
      );
      expect(find.text('Confirm'), findsNothing);
      expect(find.text('1. first.mp4'), findsNothing);
    });

    testWidgets('export with empty timeline reports an error after approval',
        (tester) async {
      final client = MockClient((_) async => http.Response('[]', 200));
      addTearDown(client.close);

      await pumpWithBrain(tester, client: client);

      await typeBrainInstruction(tester, 'export the video');
      final executeButton = find.text('Execute').first;
      await tester.ensureVisible(executeButton);
      await tester.tap(executeButton);
      await tester.pumpAndSettle();

      final confirmButton = find.text('Confirm').first;
      await tester.ensureVisible(confirmButton);
      await tester.tap(confirmButton);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Add at least one clip'),
        findsOneWidget,
      );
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
};

String _jobJson(String status) => jsonEncode({
  'id': 'test-job',
  'status': status,
  'progress_percent': status == 'completed' ? 100 : 0,
  'error_message': null,
  'download_url': status == 'completed' ? '/exports/test-job/download' : null,
  'duration_seconds': status == 'completed' ? 6.5 : null,
});
