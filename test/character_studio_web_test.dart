import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:movie_studio/character_profile.dart';
import 'package:movie_studio/character_repository.dart';
import 'package:movie_studio/character_studio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'browser_preferences_registration.dart' as browser_preferences;

const _libraryStorageKey = 'movie_studio.character_library.v1';

void main() {
  late SharedPreferences preferences;

  setUpAll(browser_preferences.register);

  setUp(() async {
    preferences = await SharedPreferences.getInstance();
    await preferences.remove(_libraryStorageKey);
  });

  tearDown(() async {
    await preferences.remove(_libraryStorageKey);
  });

  testWidgets('creates, edits, and reloads a browser-persisted profile', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CharacterStudioScreen(repository: CharacterRepository()),
      ),
    );
    await _pumpLibraryLoad(tester);
    await tester.tap(find.text('New Character'));
    await tester.pumpAndSettle();
    await _fillRequiredFields(tester);

    await _revealSaveButton(tester);
    await tester.tap(find.text('SAVE CHARACTER PROFILE'));
    await _pumpUntilVisible(tester, find.text('CHARACTER LIBRARY'));
    await tester.pump();

    expect(find.text('Mara Venn'), findsOneWidget);
    // Shown in the page's status line and in a snackbar; check the page one.
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('Character saved to your library.'),
      ),
      findsOneWidget,
    );
    final original = (await tester.runAsync(
      () => CharacterRepository().loadAll(),
    ))!.single;

    // Reload the plugin cache from Chrome localStorage and read through a new
    // repository instance, as a page reload would after the app is restarted.
    await tester.runAsync(preferences.reload);
    final reloadedRepository = CharacterRepository();
    final afterReload = await tester.runAsync(
      () => reloadedRepository.loadAll(),
    );
    expect(afterReload, isNotNull);
    expect(afterReload, hasLength(1));
    expect(afterReload!.single.id, original.id);
    expect(afterReload.single.name, 'Mara Venn');

    await tester.pumpWidget(
      MaterialApp(home: CharacterStudioScreen(repository: reloadedRepository)),
    );
    await _pumpLibraryLoad(tester);
    expect(find.text('Mara Venn'), findsOneWidget);

    await tester.tap(find.text('Mara Venn'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit profile'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('character-name')),
      'Mara Venn Updated',
    );
    // The edit form's save button sits below the 800x600 test window, so
    // press it directly (as character_studio_test.dart does).
    final saveButton = find
        .ancestor(
          of: find.text('SAVE CHARACTER PROFILE'),
          matching: find.byType(FilledButton),
        )
        .first;
    tester.widget<FilledButton>(saveButton).onPressed!.call();
    // Browser storage is truly asynchronous: let real time pass until the
    // save has landed (the name on screen may still be the text field's).
    List<CharacterProfile>? updated;
    for (var attempt = 0; attempt < 40; attempt++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      updated = await tester.runAsync(() => reloadedRepository.loadAll());
      if (updated?.single.name == 'Mara Venn Updated') break;
    }
    await tester.pumpAndSettle();

    expect(find.text('Mara Venn Updated'), findsWidgets);
    expect(updated, isNotNull);
    expect(updated, hasLength(1));
    expect(updated!.single.id, original.id);
    expect(updated.single.name, 'Mara Venn Updated');
    expect(tester.takeException(), isNull);
  }, skip: !kIsWeb);
}

Future<void> _pumpLibraryLoad(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
}

Future<void> _fillRequiredFields(WidgetTester tester) async {
  const values = <String, String>{
    'name': 'Mara Venn',
    'age': '34',
    'storyRole': 'Reluctant detective',
    'personality': 'Observant and guarded',
    'appearance': 'Tall with a silver braid',
    'faceDetails': 'Strong jaw and green eyes',
    'hairstyle': 'Long silver braid',
    'clothing': 'Weathered navy coat',
    'voiceDescription': 'Low and measured',
    'background': 'Former city investigator',
  };
  for (final entry in values.entries) {
    final field = find.byKey(ValueKey('character-${entry.key}'));
    await tester.ensureVisible(field);
    await tester.enterText(field, entry.value);
  }
}

Future<void> _revealSaveButton(WidgetTester tester) async {
  await tester.dragUntilVisible(
    find.text('SAVE CHARACTER PROFILE'),
    find.byType(SingleChildScrollView).last,
    const Offset(0, -250),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpUntilVisible(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 30; attempt++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 100));
  }
}
