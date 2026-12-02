import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:movie_studio/main.dart';
import 'package:movie_studio/movie_brain_core.dart';
import 'package:movie_studio/movie_brain_session.dart';

class _MemorySceneStore implements MovieBrainProjectStore {
  MovieBrainProjectContext context = const MovieBrainProjectContext();

  @override
  Future<void> clear() async {
    context = const MovieBrainProjectContext();
  }

  @override
  Future<MovieBrainProjectContext> load() async => context;

  @override
  Future<bool> save(MovieBrainProjectContext context) async {
    this.context = context;
    return true;
  }
}

void main() {
  testWidgets('Scene Director opens and adds a persisted scene', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = _MemorySceneStore();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SceneDirectorWorkspace(store: store)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SCENE DIRECTOR'), findsOneWidget);
    expect(find.text('No scenes planned'), findsOneWidget);

    await tester.tap(find.text('Add scene').last);
    await tester.pumpAndSettle();
    expect(find.text('Add scene'), findsWidgets);

    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Scene title',
      ),
      'Harbor chase',
    );
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'Location',
      ),
      'Harbor',
    );
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'Mood',
      ),
      'Tense',
    );

    await tester.tap(find.widgetWithText(FilledButton, 'Add scene'));
    await tester.pumpAndSettle();
    expect(find.text('Harbor chase'), findsOneWidget);
    expect(find.text('Harbor'), findsOneWidget);
    expect(store.context.scenes, hasLength(1));
    expect(store.context.scenes.single.title, 'Harbor chase');
  });
}
