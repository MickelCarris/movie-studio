import 'package:flutter_test/flutter_test.dart';
import 'package:movie_studio/main.dart';

void main() {
  testWidgets('Movie Studio dashboard loads', (WidgetTester tester) async {
    await tester.pumpWidget(const MovieStudioApp());
    await tester.pumpAndSettle();

    // The workspace icon rail always shows Blender, VFX and Characters as tooltips.
    expect(find.byTooltip('Blender'), findsOneWidget);
    expect(find.byTooltip('VFX'), findsOneWidget);
    expect(find.byTooltip('Characters').first, findsOneWidget);

    // Navigate to the Dashboard workspace via the menu bar button.
    await tester.tap(find.text('Dashboard'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Project Overview'));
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

    // Navigate to the Story workspace via the icon rail tooltip.
    await tester.tap(find.byTooltip('Story').first);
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
