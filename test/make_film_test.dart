/// Tests for Stage 3: Make Film guided flow screen, make_film action mapping,
/// and tolerant scene-to-shot matching.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:movie_studio/make_film_screen.dart';
import 'package:movie_studio/movie_brain/brain_ai_client.dart';
import 'package:movie_studio/movie_brain_core.dart';
import 'package:movie_studio/media_library.dart';

void main() {
  late MakeFilmNav _nav;
  final _navCalls = <String>[];

  setUp(() {
    _navCalls.clear();
    _nav = MakeFilmNav(
      goToStory: () => _navCalls.add('story'),
      goToCharacters: () => _navCalls.add('characters'),
      goToScenes: () => _navCalls.add('scenes'),
      goToMovieBrain: () => _navCalls.add('movieBrain'),
      goToEditor: () => _navCalls.add('editor'),
      goToMedia: () => _navCalls.add('media'),
    );
  });

  Widget buildScreen() => MaterialApp(
        localizationsDelegates: const [
          DefaultMaterialLocalizations.delegate,
        ],
        home: MakeFilmScreen(nav: _nav),
      );

  // ── Screen renders all 8 steps ─────────────────────────────────────────────

  testWidgets('Make Film screen shows 8 steps', (tester) async {
    // Tall viewport so all 8 cards render without scrolling.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('Write the Story'), findsOneWidget);
    expect(find.text('Create Your Cast'), findsOneWidget);
    expect(find.text('Plan the Scenes'), findsOneWidget);
    expect(find.text('Generate a Shot List'), findsOneWidget);
    expect(find.text('Build the Render Package'), findsOneWidget);
    expect(find.text('Import Rendered Clips'), findsOneWidget);
    expect(find.text('Assemble in the Editor'), findsOneWidget);
    expect(find.text('Finish and Export'), findsOneWidget);
  });

  testWidgets('Make Film screen header shows step count', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('0 of 8 steps done'), findsOneWidget);
  });

  // ── Mark done / undone (tall viewport so all 8 cards render) ───────────────

  testWidgets('Mark done toggles step badge and count', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    final markDoneFinders = find.text('Mark done');
    expect(markDoneFinders, findsNWidgets(8));

    // Mark the first step done
    await tester.tap(markDoneFinders.first);
    await tester.pumpAndSettle();

    expect(find.text('1 of 8 steps done'), findsOneWidget);
    expect(find.text('Mark undone'), findsOneWidget);
    expect(find.text('Mark done'), findsNWidgets(7));
  });

  testWidgets('Reset clears all done steps', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    // Mark a step done so Reset button appears
    await tester.tap(find.text('Mark done').first);
    await tester.pumpAndSettle();

    expect(find.text('Reset'), findsOneWidget);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();

    expect(find.text('0 of 8 steps done'), findsOneWidget);
  });

  // ── Navigation buttons ─────────────────────────────────────────────────────

  testWidgets('Open Story Writer button fires goToStory', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Story Writer'));
    expect(_navCalls, contains('story'));
  });

  testWidgets('Open Character Studio button fires goToCharacters', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Character Studio'));
    expect(_navCalls, contains('characters'));
  });

  testWidgets('Open Scene Director button fires goToScenes', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Scene Director'));
    expect(_navCalls, contains('scenes'));
  });

  testWidgets('Open Movie Brain button fires goToMovieBrain', (tester) async {
    // Tall viewport so step 4 (Movie Brain) is visible without scrolling.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Movie Brain'));
    expect(_navCalls, contains('movieBrain'));
  });

  // ── No overflow at common breakpoints ─────────────────────────────────────

  testWidgets('no overflow at 360 px wide', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('no overflow at 1200 px wide', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  // ── BrainMakeFilmStep ──────────────────────────────────────────────────────

  test('BrainMakeFilmStep has makeFilm module and correct description', () {
    const step = BrainMakeFilmStep(id: 'mf1');
    expect(step.module, BrainModule.makeFilm);
    expect(step.description, contains('Make Film'));
    expect(step.requiresApproval, isTrue);
  });

  test('BrainMakeFilmStep copyWith preserves fields', () {
    const step = BrainMakeFilmStep(id: 'mf1');
    final copy = step.copyWith(status: ExecutionStatus.completed);
    expect(copy.id, 'mf1');
    expect(copy.status, ExecutionStatus.completed);
    expect(copy.module, BrainModule.makeFilm);
  });

  // ── Tolerant scene-to-shot matching ───────────────────────────────────────

  BrainShot makeShot(String scene) => BrainShot(
        number: 1,
        scene: scene,
        description: 'test shot',
        camera: 'Wide',
        durationSeconds: 5,
        characters: const [],
      );

  ScenePlanningSnapshot makeScene(String title, List<String> chars) =>
      ScenePlanningSnapshot(
        id: 'id',
        title: title,
        description: '',
        location: '',
        timeOfDay: '',
        mood: '',
        characterNames: chars,
      );

  test('exact lowercase match fills characters', () {
    final shots = enrichShotsWithSceneCharacters(
      [makeShot('harbour')],
      [makeScene('harbour', ['Zara', 'Callum'])],
    );
    expect(shots.first.characters, ['Zara', 'Callum']);
  });

  test('case-insensitive match fills characters', () {
    final shots = enrichShotsWithSceneCharacters(
      [makeShot('Harbour')],
      [makeScene('harbour', ['Zara'])],
    );
    expect(shots.first.characters, ['Zara']);
  });

  test('punctuation-stripped match: "Scene 1: The Harbour" vs "the harbour"', () {
    final shots = enrichShotsWithSceneCharacters(
      [makeShot('the harbour')],
      [makeScene('Scene 1: The Harbour', ['Tomas'])],
    );
    expect(shots.first.characters, ['Tomas']);
  });

  test('substring match: shot scene contained in scene title', () {
    final shots = enrichShotsWithSceneCharacters(
      [makeShot('jungle')],
      [makeScene('Deep Jungle at Night', ['Unit 7'])],
    );
    expect(shots.first.characters, ['Unit 7']);
  });

  test('no match if ambiguous (two scenes contain the query)', () {
    final shots = enrichShotsWithSceneCharacters(
      [makeShot('jungle')],
      [
        makeScene('jungle A', ['A']),
        makeScene('jungle B', ['B']),
      ],
    );
    // Ambiguous: no characters filled
    expect(shots.first.characters, isEmpty);
  });

  test('existing characters are not overwritten', () {
    final shot = BrainShot(
      number: 1,
      scene: 'harbour',
      description: 'x',
      camera: 'Wide',
      durationSeconds: 5,
      characters: const ['Existing'],
    );
    final shots = enrichShotsWithSceneCharacters(
      [shot],
      [makeScene('harbour', ['Zara'])],
    );
    expect(shots.first.characters, ['Existing']);
  });
}
