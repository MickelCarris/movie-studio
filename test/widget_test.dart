import 'package:flutter_test/flutter_test.dart';
import 'package:movie_studio/main.dart';

void main() {
  testWidgets('Movie Studio dashboard loads', (WidgetTester tester) async {
    await tester.pumpWidget(const MovieStudioApp());

    expect(find.text('WELCOME TO YOUR STUDIO'), findsOneWidget);
    expect(find.text('Bring your stories to life.'), findsOneWidget);
    expect(find.text('Create New Movie'), findsOneWidget);
  });

  testWidgets('Story Writer dropdown has Material localizations', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MovieStudioApp());

    await tester.tap(find.text('AI Story Writer').first);
    await tester.pumpAndSettle();
    expect(find.text('CREATE YOUR MOVIE STORY'), findsOneWidget);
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
