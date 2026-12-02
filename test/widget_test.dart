import 'package:flutter_test/flutter_test.dart';
import 'package:movie_studio/main.dart';

void main() {
  testWidgets('Movie Studio dashboard loads', (WidgetTester tester) async {
    await tester.pumpWidget(const MovieStudioApp());
    await tester.pumpAndSettle();

    // The workspace toolbar always shows all modules; Blender and VFX are new screens.
    expect(find.text('Blender'), findsOneWidget);
    expect(find.text('VFX'), findsOneWidget);
    expect(find.text('Characters'), findsWidgets);

    // Navigate to the Dashboard workspace.
    // index 0 = top menu-bar button; index 1 = toolbar tab.
    await tester.tap(find.text('Dashboard').at(1));
    // pump() rather than pumpAndSettle(): DashboardWorkspace shows an
    // indeterminate LinearProgressIndicator while loading projects, which
    // would cause pumpAndSettle to time out.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // These widgets are rendered unconditionally in DashboardWorkspace,
    // regardless of whether the project-list HTTP request has completed.
    expect(find.text('Movie Editor'), findsOneWidget);
    expect(find.text('Scene Director'), findsOneWidget);
    expect(find.text('RECENT SAVED PROJECTS'), findsOneWidget);
  });

  testWidgets('Story Writer dropdown has Material localizations', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MovieStudioApp());
    await tester.pumpAndSettle();

    // Navigate to the Story workspace via the toolbar tab.
    // index 0 = top menu-bar button; index 1 = toolbar tab.
    await tester.tap(find.text('Story').at(1));
    await tester.pumpAndSettle();
    expect(find.text('STORY SETUP'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final dropdown = find
        .byWidgetPredicate(
          (widget) =>
              widget.runtimeType.toString().contains('DropdownButtonFormField'),
        )
        .first;
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();

    expect(find.text('Adventure'), findsOneWidget);
    await tester.tap(find.text('Adventure'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
