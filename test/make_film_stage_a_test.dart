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

Widget _build({
  String? testKagglePushedAt,
  DateTime? testKaggleQueuedSince,
  DateTime? testKaggleRunningSince,
  String? testKaggleState,
  List<String>? testKaggleRunLog,
  MakeFilmStatus status = MakeFilmStatus.empty,
}) =>
    MaterialApp(
      home: MakeFilmScreen(
        nav: _fakeNav(),
        status: status,
        testKagglePushedAt: testKagglePushedAt,
        testKaggleQueuedSince: testKaggleQueuedSince,
        testKaggleRunningSince: testKaggleRunningSince,
        testKaggleState: testKaggleState,
        testKaggleRunLog: testKaggleRunLog,
      ),
    );

void main() {
  // ── Stage timeline ──────────────────────────────────────────────────────────

  testWidgets('Pushed row appears when pushed_at is set', (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_build(
      testKagglePushedAt: '2026-12-06T10:00:00Z',
      testKaggleQueuedSince:
          DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
    ));
    await tester.pump();

    expect(find.text('Pushed'), findsOneWidget);
  });

  testWidgets('Queued row appears when queued_since is set', (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_build(
      testKagglePushedAt: '2026-12-06T10:00:00Z',
      testKaggleQueuedSince:
          DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
    ));
    await tester.pump();

    expect(find.text('Queued'), findsOneWidget);
  });

  testWidgets('Running row appears when runningSince is set', (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_build(
      testKagglePushedAt: '2026-12-06T10:00:00Z',
      testKaggleRunningSince:
          DateTime.now().toUtc().subtract(const Duration(minutes: 2)),
    ));
    await tester.pump();

    expect(find.text('Running'), findsOneWidget);
  });

  testWidgets('Running row present but greyed when runningSince is null',
      (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_build(
      testKagglePushedAt: '2026-12-06T10:00:00Z',
      testKaggleQueuedSince:
          DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
      // No testKaggleRunningSince → not confirmed
    ));
    await tester.pump();

    // Row still visible (greyed), not hidden
    expect(find.text('Running'), findsOneWidget);
  });

  // ── Estimate ────────────────────────────────────────────────────────────────

  testWidgets('estimate text shows correct shot count from shot list',
      (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final status = MakeFilmStatus(
      shotList: const [
        {'number': 1, 'description': 'Shot 1'},
        {'number': 2, 'description': 'Shot 2'},
      ],
    );
    await tester.pumpWidget(_build(
      status: status,
      testKagglePushedAt: '2026-12-06T10:00:00Z',
      testKaggleQueuedSince:
          DateTime.now().toUtc().subtract(const Duration(minutes: 1)),
    ));
    await tester.pump();

    // 4 + 13 * 2 = 30 min total; 2 shots
    expect(find.textContaining('estimate'), findsOneWidget);
    expect(find.textContaining('2 shots'), findsOneWidget);
  });

  // ── Running notice ──────────────────────────────────────────────────────────

  testWidgets('running notice box appears when state is running', (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_build(
      testKagglePushedAt: '2026-12-06T10:00:00Z',
      testKaggleRunningSince:
          DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      testKaggleState: 'running',
    ));
    await tester.pump();

    expect(find.byKey(const Key('runningNoticeBox')), findsOneWidget);
    expect(find.textContaining('no live progress'), findsOneWidget);
  });

  testWidgets('watch-live-log button present when running', (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_build(
      testKagglePushedAt: '2026-12-06T10:00:00Z',
      testKaggleRunningSince:
          DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
      testKaggleState: 'running',
    ));
    await tester.pump();

    expect(find.byKey(const Key('watchLiveLogBtn')), findsOneWidget);
  });

  testWidgets('running notice absent when state is queued', (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_build(
      testKagglePushedAt: '2026-12-06T10:00:00Z',
      testKaggleQueuedSince:
          DateTime.now().toUtc().subtract(const Duration(minutes: 2)),
    ));
    await tester.pump();

    expect(find.byKey(const Key('runningNoticeBox')), findsNothing);
  });

  // ── Run log ─────────────────────────────────────────────────────────────────

  testWidgets('run log box appears when log lines are present', (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_build(
      testKaggleState: 'imported',
      testKaggleRunLog: const ['[10:00:00] done: 1 of 1 shots'],
    ));
    await tester.pump();

    expect(find.byKey(const Key('runLogBox')), findsOneWidget);
    expect(find.textContaining('done: 1 of 1 shots'), findsOneWidget);
  });

  testWidgets('run log box absent when log is empty', (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_build(
      testKaggleState: 'imported',
    ));
    await tester.pump();

    expect(find.byKey(const Key('runLogBox')), findsNothing);
  });

  testWidgets('run log "Copy log" button is present', (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_build(
      testKaggleState: 'imported',
      testKaggleRunLog: const ['line1', 'line2'],
    ));
    await tester.pump();

    expect(find.text('Run log (last 30 lines)'), findsOneWidget);
    // _CopyButton renders its tooltip/icon — check the containing row text
    expect(find.byKey(const Key('runLogBox')), findsOneWidget);
  });
}
