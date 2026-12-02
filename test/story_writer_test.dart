import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_studio/story_writer.dart';

class _AbortAwarePendingClient extends http.BaseClient {
  int requestCount = 0;
  final Completer<void> requestAborted = Completer<void>();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requestCount++;
    final abortTrigger = (request as http.Abortable).abortTrigger!;
    abortTrigger.then((_) {
      if (!requestAborted.isCompleted) requestAborted.complete();
    });
    await abortTrigger;
    throw http.RequestAbortedException(request.url);
  }
}

void main() {
  testWidgets('shows loading, ignores duplicate taps, and aborts at timeout', (
    tester,
  ) async {
    final client = _AbortAwarePendingClient();
    await tester.pumpWidget(
      MaterialApp(
        home: StoryWriterScreen(
          httpClient: client,
          requestTimeout: const Duration(milliseconds: 100),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField).at(1), 'A mystery in space');
    final submitButton = find.byType(ElevatedButton);
    await tester.ensureVisible(submitButton);
    await tester.tap(find.text('CREATE STORY OUTLINE'));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(client.requestCount, 1);

    await tester.tap(submitButton, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 110));
    await tester.pump();
    await client.requestAborted.future;

    expect(client.requestCount, 1);
    expect(
      find.text(
        'Story generation timed out. Please try again with the same idea.',
      ),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('shows a clear message when the service returns 503', (
    tester,
  ) async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode({'detail': 'private backend detail'}),
        503,
      );
    });
    await tester.pumpWidget(
      MaterialApp(home: StoryWriterScreen(httpClient: client)),
    );

    await tester.enterText(find.byType(TextField).at(1), 'A mystery in space');
    await tester.ensureVisible(find.byType(ElevatedButton));
    await tester.tap(find.text('CREATE STORY OUTLINE'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'The story generation service is temporarily unavailable. '
        'Please try again shortly.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('private backend detail'), findsNothing);
  });

  testWidgets('generated story notifies the shared production context', (
    tester,
  ) async {
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode({'story': 'A precise scene-by-scene story outline.'}),
        200,
      );
    });
    String? receivedStory;
    await tester.pumpWidget(
      MaterialApp(
        home: StoryWriterScreen(
          httpClient: client,
          onStoryGenerated: (story, storyId) => receivedStory = story,
        ),
      ),
    );

    await tester.enterText(find.byType(TextField).at(1), 'A mystery in space');
    await tester.ensureVisible(find.byType(ElevatedButton));
    await tester.tap(find.text('CREATE STORY OUTLINE'));
    await tester.pumpAndSettle();

    expect(receivedStory, 'A precise scene-by-scene story outline.');
  });
}
