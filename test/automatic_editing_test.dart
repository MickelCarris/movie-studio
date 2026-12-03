import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_studio/automatic_editing.dart';
import 'package:movie_studio/media_library.dart';

void main() {
  group('AutomaticEditingPlanner', () {
    test('rejects empty clip selection', () {
      expect(
        () => AutomaticEditingPlanner.plan(
          client: MockClient((_) async => http.Response('[]', 200)),
          clips: const [],
          targetDuration: 30.0,
          style: EditingStyle.cinematic,
        ),
        throwsA(isA<AutoEditPlanningException>()),
      );
    });

    test('rejects non-positive target duration', () {
      expect(
        () => AutomaticEditingPlanner.plan(
          client: MockClient((_) async => http.Response('[]', 200)),
          clips: [
            ClipCandidate(
              id: 'a' * 32,
              filename: 'clip.mp4',
              durationSeconds: 10.0,
            ),
          ],
          targetDuration: 0.0,
          style: EditingStyle.cinematic,
        ),
        throwsA(isA<AutoEditPlanningException>()),
      );
    });

    test('creates full-clip fallback segment when backend is unavailable',
        () async {
      final plan = await AutomaticEditingPlanner.plan(
        client: MockClient((_) async => http.Response('', 503)),
        clips: [
          ClipCandidate(
            id: 'a' * 32,
            filename: 'clip.mp4',
            durationSeconds: 10.0,
          ),
        ],
        targetDuration: 30.0,
        style: EditingStyle.cinematic,
      );

      expect(plan.segments.length, 1);
      expect(plan.segments[0].startSeconds, 0.0);
      expect(plan.segments[0].endSeconds, 10.0);
      expect(plan.estimatedDuration, 10.0);
      expect(plan.segments[0].reason, contains('metadata only'));
    });

    test('respects target duration budget across multiple clips', () async {
      final plan = await AutomaticEditingPlanner.plan(
        client: MockClient((_) async => http.Response('{"segments":[]}', 200)),
        clips: [
          ClipCandidate(
            id: 'a' * 32,
            filename: 'first.mp4',
            durationSeconds: 10.0,
          ),
          ClipCandidate(
            id: 'b' * 32,
            filename: 'second.mp4',
            durationSeconds: 10.0,
          ),
        ],
        targetDuration: 30.0,
        style: EditingStyle.cinematic,
      );

      expect(plan.segments.length, 2);
      expect(plan.estimatedDuration, 20.0);
    });

    test('trims long segments to fit remaining budget', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'segments': [
              {
                'start_seconds': 0.0,
                'end_seconds': 10.0,
                'brightness': 0.6,
                'motion': 0.1,
                'score': 0.9,
                'reason': 'Good segment.',
              },
            ],
          }),
          200,
        );
      });

      final plan = await AutomaticEditingPlanner.plan(
        client: client,
        clips: [
          ClipCandidate(
            id: 'a' * 32,
            filename: 'long.mp4',
            durationSeconds: 60.0,
          ),
        ],
        targetDuration: 5.0,
        style: EditingStyle.cinematic,
      );

      expect(plan.segments.length, 1);
      expect(plan.segments[0].startSeconds, 0.0);
      expect(plan.segments[0].endSeconds, 5.0);
    });
  });

  group('Automatic Editing sequence creation', () {
    testWidgets('approving plan adds trimmed clips to timeline', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final assets = [
        _asset('a' * 32, 'first.mp4', duration: 10.0),
        _asset('b' * 32, 'second.mp4', duration: 10.0),
      ];

      final client = MockClient((request) async {
        if (request.method == 'GET' && request.url.path == '/media') {
          return http.Response(jsonEncode(assets), 200);
        }
        if (request.method == 'GET' &&
            request.url.path == '/media/${'a' * 32}/analyze') {
          return http.Response(
            jsonEncode({
              'segments': [
                {
                  'start_seconds': 0.0,
                  'end_seconds': 5.0,
                  'brightness': 0.6,
                  'motion': 0.1,
                  'score': 0.9,
                  'reason': 'Well-lit stable shot.',
                },
              ],
            }),
            200,
          );
        }
        if (request.method == 'GET' &&
            request.url.path == '/media/${'b' * 32}/analyze') {
          return http.Response(
            jsonEncode({
              'segments': [
                {
                  'start_seconds': 2.0,
                  'end_seconds': 7.0,
                  'brightness': 0.7,
                  'motion': 0.2,
                  'score': 0.85,
                  'reason': 'Active scene.',
                },
              ],
            }),
            200,
          );
        }
        return http.Response('{"detail":"Unexpected request"}', 404);
      });
      addTearDown(client.close);

      await tester.pumpWidget(
        MaterialApp(home: MediaLibraryScreen(client: client)),
      );
      await tester.pumpAndSettle();

      // Select both clips via the automatic editing panel chips.
      final chipList = find.byKey(const Key('autoEditClipList'));
      final chipFinder = find.descendant(of: chipList, matching: find.byType(FilterChip));
      expect(chipFinder, findsNWidgets(2));

      await tester.ensureVisible(chipFinder.first);
      await tester.tap(chipFinder.first);
      await tester.pumpAndSettle();

      await tester.ensureVisible(chipFinder.last);
      await tester.tap(chipFinder.last);
      await tester.pumpAndSettle();

      // Set target duration.
      final durationField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration is InputDecoration &&
            (widget.decoration as InputDecoration).hintText ==
                'e.g. 30',
      ).first;
      await tester.ensureVisible(durationField);
      await tester.enterText(durationField, '10');
      await tester.pumpAndSettle();

      // Generate plan.
      final generateButton = find.text('Generate first cut plan').first;
      await tester.ensureVisible(generateButton);
      await tester.tap(generateButton);
      await tester.pumpAndSettle();

      // Wait for async analysis to complete.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      // Proposed plan should be visible.
      expect(find.text('PROPOSED PLAN'), findsOneWidget);

      // Approve the plan.
      final approveButton = find.text('Approve & create sequence').first;
      await tester.ensureVisible(approveButton);
      await tester.tap(approveButton);
      await tester.pumpAndSettle();

      // Clips should now be in the timeline with applied trim values.
      expect(find.text('1. first.mp4'), findsOneWidget);
      expect(find.text('2. second.mp4'), findsOneWidget);

      // Trim fields should exist for the new clips.
      expect(find.byKey(const ValueKey('trim-start-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('trim-end-0')), findsOneWidget);
    });

    testWidgets('shows error when no clips selected and generating', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final client = MockClient((_) async => http.Response('[]', 200));
      addTearDown(client.close);

      await tester.pumpWidget(
        MaterialApp(home: MediaLibraryScreen(client: client)),
      );
      await tester.pumpAndSettle();

      // Generate plan with no clips selected.
      final generateButton = find.text('Generate first cut plan').first;
      await tester.ensureVisible(generateButton);
      await tester.tap(generateButton);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Select at least one clip'),
        findsOneWidget,
      );
    });

    testWidgets('shows error when target duration is invalid', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final assets = [
        _asset('a' * 32, 'first.mp4', duration: 10.0),
      ];

      final client = MockClient((request) async {
        if (request.method == 'GET' && request.url.path == '/media') {
          return http.Response(jsonEncode(assets), 200);
        }
        return http.Response('{"detail":"Unexpected request"}', 404);
      });
      addTearDown(client.close);

      await tester.pumpWidget(
        MaterialApp(home: MediaLibraryScreen(client: client)),
      );
      await tester.pumpAndSettle();

      // Select the clip.
      final chipList = find.byKey(const Key('autoEditClipList'));
      final chipFinder = find.descendant(of: chipList, matching: find.byType(FilterChip));
      expect(chipFinder, findsNWidgets(1));
      await tester.ensureVisible(chipFinder.first);
      await tester.tap(chipFinder.first);
      await tester.pumpAndSettle();

      // Set invalid target duration.
      final durationField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration is InputDecoration &&
            (widget.decoration as InputDecoration).hintText ==
                'e.g. 30',
      ).first;
      await tester.ensureVisible(durationField);
      await tester.enterText(durationField, '-5');
      await tester.pumpAndSettle();

      // Generate plan.
      final generateButton = find.text('Generate first cut plan').first;
      await tester.ensureVisible(generateButton);
      await tester.tap(generateButton);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('valid target duration'),
        findsOneWidget,
      );
    });
  });
}

Map<String, dynamic> _asset(String id, String filename,
    {required double duration}) {
  return {
    'id': id,
    'filename': filename,
    'file_size_bytes': 1024,
    'duration_seconds': duration,
    'width': 1280,
    'height': 720,
    'frame_rate': 24.0,
    'video_codec': 'h264',
    'audio_codec': 'aac',
    'thumbnail_url': '/media/$id/thumbnail',
  };
}
