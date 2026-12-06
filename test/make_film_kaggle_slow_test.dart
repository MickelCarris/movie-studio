import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:movie_studio/make_film_screen.dart';

MakeFilmNav _fakeNav() => MakeFilmNav(
      goToStory: () {},
      goToCharacters: () {},
      goToScenes: () {},
      goToMovieBrain: () {},
      goToEditor: () {},
      goToMedia: () {},
    );

void main() {
  // ── slow-queue banner ───────────────────────────────────────────────────────

  testWidgets(
    'slow-queue banner hidden when queued < 10 min',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // 5 minutes ago — not slow yet
      final recent = DateTime.now().toUtc().subtract(const Duration(minutes: 5));
      await tester.pumpWidget(MaterialApp(
        home: MakeFilmScreen(
          nav: _fakeNav(),
          testKaggleQueuedSince: recent,
        ),
      ));
      await tester.pump();

      expect(find.byKey(const Key('slowQueueBanner')), findsNothing);
    },
  );

  testWidgets(
    'slow-queue banner visible when queued > 10 min',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      // 11 minutes ago — slow
      final longAgo =
          DateTime.now().toUtc().subtract(const Duration(minutes: 11));
      await tester.pumpWidget(MaterialApp(
        home: MakeFilmScreen(
          nav: _fakeNav(),
          testKaggleQueuedSince: longAgo,
        ),
      ));
      await tester.pump();

      expect(find.byKey(const Key('slowQueueBanner')), findsOneWidget);
    },
  );

  testWidgets(
    'slow-queue banner shows 3-step instructions text',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final longAgo =
          DateTime.now().toUtc().subtract(const Duration(minutes: 11));
      await tester.pumpWidget(MaterialApp(
        home: MakeFilmScreen(
          nav: _fakeNav(),
          testKaggleQueuedSince: longAgo,
        ),
      ));
      await tester.pump();

      expect(
        find.textContaining('Kaggle is slow'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('openKaggleEditBtn')), findsOneWidget);
      expect(find.textContaining('GPU T4'), findsAtLeast(1));
      expect(find.textContaining('Run All'), findsAtLeast(1));
    },
  );

  // ── import-from-downloads button ────────────────────────────────────────────

  testWidgets(
    'import button hidden when no pushed_at',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final longAgo =
          DateTime.now().toUtc().subtract(const Duration(minutes: 11));
      await tester.pumpWidget(MaterialApp(
        home: MakeFilmScreen(
          nav: _fakeNav(),
          testKaggleQueuedSince: longAgo,
          // No testKagglePushedAt
        ),
      ));
      await tester.pump();

      expect(find.byKey(const Key('importFromDownloadsBtn')), findsNothing);
    },
  );

  testWidgets(
    'import button visible in progress view when pushed_at is set',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final longAgo =
          DateTime.now().toUtc().subtract(const Duration(minutes: 11));
      await tester.pumpWidget(MaterialApp(
        home: MakeFilmScreen(
          nav: _fakeNav(),
          testKaggleQueuedSince: longAgo,
          testKagglePushedAt: '2026-12-06T10:00:00Z',
        ),
      ));
      await tester.pump();

      expect(find.byKey(const Key('importFromDownloadsBtn')), findsOneWidget);
    },
  );

  testWidgets(
    'import button label reads "Import finished render"',
    (tester) async {
      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final longAgo =
          DateTime.now().toUtc().subtract(const Duration(minutes: 11));
      await tester.pumpWidget(MaterialApp(
        home: MakeFilmScreen(
          nav: _fakeNav(),
          testKaggleQueuedSince: longAgo,
          testKagglePushedAt: '2026-12-06T10:00:00Z',
        ),
      ));
      await tester.pump();

      expect(find.text('Import finished render'), findsWidgets);
    },
  );
}
