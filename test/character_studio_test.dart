import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movie_studio/character_avatars.dart';
import 'package:movie_studio/character_studio.dart';
import 'package:movie_studio/character_profile.dart';
import 'package:movie_studio/character_repository.dart';
import 'package:movie_studio/character_repository_io.dart' as io_repository;

void main() {
  late Directory tempDirectory;
  late CharacterRepository repository;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('movie-studio-cast-');
    repository = CharacterRepository(rootPath: tempDirectory.path);
  });

  tearDown(() async {
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test('creates reusable description and image prompt from profile fields', () {
    final character = _profile();
    expect(character.visualDescription, contains('Mara Venn'));
    expect(character.visualDescription, contains('silver braid'));
    expect(character.imagePrompt, contains('Cinematic character concept art'));
    expect(character.imagePrompt, contains('Do not add text or watermarks'));
  });

  test(
    'persists profiles, retains stable IDs, and deletes profile photos',
    () async {
      final character = _profile();
      final photo = File('${tempDirectory.path}/reference.jpg');
      await photo.writeAsBytes([1, 2, 3]);
      final savedPhoto = await repository.saveReferencePhoto(
        character.id,
        photo.path,
      );
      final withPhoto = character.copyWith(referencePhotoPath: savedPhoto);

      await repository.save(withPhoto);
      final loaded = await repository.loadAll();

      expect(loaded.single.id, character.id);
      expect(loaded.single.name, 'Mara Venn');
      expect(loaded.single.referencePhotoPath, savedPhoto);
      expect(await File(savedPhoto).exists(), isTrue);

      await repository.delete(character.id);
      expect(await repository.loadAll(), isEmpty);
      expect(
        await Directory('${tempDirectory.path}/characters/${character.id}')
            .exists(),
        isFalse,
      );
    },
  );

  test('preserves the current library when replacement fails', () async {
    final original = _profile();
    await repository.save(original);
    final failingRepository = io_repository.CharacterRepository(
      rootPath: tempDirectory.path,
      renameForTesting: (_, destinationPath) async {
        await File(destinationPath).delete();
        throw FileSystemException('simulated replacement failure');
      },
    );

    await expectLater(
      failingRepository.save(original.copyWith(name: 'Unsaved update')),
      throwsA(isA<FileSystemException>()),
    );

    final loaded = await repository.loadAll();
    expect(loaded, hasLength(1));
    expect(loaded.single.id, original.id);
    expect(loaded.single.name, original.name);
    expect(
      await File('${tempDirectory.path}/characters/library.json.bak').exists(),
      isTrue,
    );

    await repository.save(original.copyWith(name: 'Recovered update'));
    expect((await repository.loadAll()).single.name, 'Recovered update');
    expect(
      await File('${tempDirectory.path}/characters/library.json.bak').exists(),
      isFalse,
    );
  });

  test('rejects unsupported and oversized reference photos', () async {
    final wrongType = File('${tempDirectory.path}/notes.txt');
    await wrongType.writeAsString('not an image');
    await expectLater(
      repository.saveReferencePhoto('safe-id', wrongType.path),
      throwsFormatException,
    );

    final tooLarge = File('${tempDirectory.path}/large.png');
    await tooLarge.writeAsBytes(List<int>.filled(10 * 1024 * 1024 + 1, 1));
    await expectLater(
      repository.saveReferencePhoto('safe-id', tooLarge.path),
      throwsFormatException,
    );
  });

  test('preserves the saved photo when a profile update fails', () async {
    final character = _profile();
    final originalSource = File('${tempDirectory.path}/original.jpg');
    await originalSource.writeAsBytes([1, 2, 3]);
    final originalPhotoPath = await repository.saveReferencePhoto(
      character.id,
      originalSource.path,
    );
    await repository.save(
      character.copyWith(referencePhotoPath: originalPhotoPath),
    );

    final replacementSource = File('${tempDirectory.path}/replacement.jpg');
    await replacementSource.writeAsBytes([4, 5, 6]);
    final replacementPhotoPath = await repository.saveReferencePhoto(
      character.id,
      replacementSource.path,
    );
    expect(replacementPhotoPath, isNot(originalPhotoPath));

    final failingRepository = io_repository.CharacterRepository(
      rootPath: tempDirectory.path,
      renameForTesting: (_, destinationPath) async {
        await File(destinationPath).delete();
        throw FileSystemException('simulated profile save failure');
      },
    );
    await expectLater(
      failingRepository.save(
        character.copyWith(
          name: 'Updated character',
          referencePhotoPath: replacementPhotoPath,
        ),
      ),
      throwsA(isA<FileSystemException>()),
    );

    final savedProfile = (await repository.loadAll()).single;
    expect(savedProfile.name, character.name);
    expect(savedProfile.referencePhotoPath, originalPhotoPath);
    expect(await File(originalPhotoPath).readAsBytes(), [1, 2, 3]);
  });

  testWidgets('validates required fields before saving', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CharacterStudioScreen(
          repository: repository,
          seedSamplesForTesting: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('New Character'));
    await tester.pump();
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -5000),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('SAVE CHARACTER PROFILE'));
    await tester.pump();
    expect(
      find.text('Please complete all required fields before saving.'),
      findsOneWidget,
    );
    for (final label in [
      'Character name',
      'Age',
      'Story role',
      'Personality',
      'Appearance',
      'Face details',
      'Hairstyle',
      'Clothing',
      'Voice description',
      'Background',
    ]) {
      expect(find.text('Enter $label.'), findsOneWidget);
    }
  });

  testWidgets('saves a complete profile and displays it in the library', (
    tester,
  ) async {
    final memoryRepository = _MemoryRepository();
    await _openNewProfile(tester, memoryRepository);
    await _fillRequiredFields(tester);

    await _revealSaveButton(tester);
    await tester.tap(find.text('SAVE CHARACTER PROFILE'));
    await _pumpUntilVisible(tester, find.text('CHARACTER LIBRARY'));
    await tester.pump();

    expect(memoryRepository.saveCalls, 1);
    final saved = memoryRepository.savedProfiles;
    expect(saved, hasLength(1));
    expect(saved.single.name, 'Mara Venn');
    expect(find.text('CHARACTER LIBRARY'), findsOneWidget);
    expect(find.text('Mara Venn'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('Character saved to your library.'),
      ),
      findsOneWidget,
    );
    expect(
      find.text('Please complete all required fields before saving.'),
      findsNothing,
    );
    expect(find.textContaining('Could not save this character.'), findsNothing);
  });

  testWidgets('edits a saved profile without changing its ID', (tester) async {
    final original = _profile();
    final memoryRepository = _MemoryRepository()..savedProfiles.add(original);
    await tester.pumpWidget(
      MaterialApp(
        home: CharacterStudioScreen(
          repository: memoryRepository,
          seedSamplesForTesting: false,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();

    await tester.tap(find.text(original.name));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit profile'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('character-name')),
      'Mara Venn Updated',
    );
    final saveButton = find
        .ancestor(
          of: find.text('SAVE CHARACTER PROFILE'),
          matching: find.byType(FilledButton),
        )
        .first;
    tester.widget<FilledButton>(saveButton).onPressed!.call();
    await _pumpUntilVisible(tester, find.text('CHARACTER LIBRARY'));
    await tester.pump();

    expect(find.text('Mara Venn Updated'), findsOneWidget);
    final saved = memoryRepository.savedProfiles;
    expect(saved, hasLength(1));
    expect(saved.single.id, original.id);
    expect(saved.single.name, 'Mara Venn Updated');
  });

  testWidgets('shows a saved profile even if a later library read fails', (
    tester,
  ) async {
    final repository = _LoadFailsAfterInitialReadRepository();
    await _openNewProfile(tester, repository);
    await _fillRequiredFields(tester);

    await _revealSaveButton(tester);
    await tester.tap(find.text('SAVE CHARACTER PROFILE'));
    await _pumpUntilVisible(tester, find.text('CHARACTER LIBRARY'));
    await tester.pump();

    expect(repository.saveCalls, 1);
    expect(find.text('Mara Venn'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('Character saved to your library.'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Could not save this character.'), findsNothing);
  });

  testWidgets('ignores repeated taps while a save is pending', (tester) async {
    final delayedRepository = _DelayedRepository();
    await _openNewProfile(tester, delayedRepository);
    await _fillRequiredFields(tester);

    final saveButton = find.text('SAVE CHARACTER PROFILE');
    await _revealSaveButton(tester);
    await tester.tap(saveButton);
    await tester.tap(saveButton, warnIfMissed: false);
    await tester.pump();

    expect(delayedRepository.saveCalls, 1);
    delayedRepository.completeSave();
    await _pumpUntilVisible(tester, find.text('CHARACTER LIBRARY'));
    await tester.pump();
    expect(find.text('Mara Venn'), findsOneWidget);
  });

  testWidgets('locks the editor and saves the snapshot taken at submit time', (
    tester,
  ) async {
    final delayedIdRepository = _DelayedIdRepository();
    await _openNewProfile(tester, delayedIdRepository);
    await _fillRequiredFields(tester);
    await _revealSaveButton(tester);

    await tester.tap(find.text('SAVE CHARACTER PROFILE'));
    await tester.pump();

    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('character-name')))
          .enabled,
      isFalse,
    );
    expect(
      tester
          .widget<IconButton>(
            find
                .ancestor(
                  of: find.byIcon(Icons.arrow_back),
                  matching: find.byType(IconButton),
                )
                .first,
          )
          .onPressed,
      isNull,
    );
    expect(
      tester.widget<PopScope<Object?>>(find.byType(PopScope)).canPop,
      isFalse,
    );
    expect(
      tester
          .widget<DropdownButtonFormField<String>>(
            find.byType(DropdownButtonFormField<String>),
          )
          .onChanged,
      isNull,
    );
    expect(
      tester.widget<OutlinedButton>(find.byType(OutlinedButton).last).onPressed,
      isNull,
    );

    tester
            .widget<TextFormField>(find.byKey(const ValueKey('character-name')))
            .controller!
            .text =
        'Changed during save';
    delayedIdRepository.completeId('snapshot-character-id');
    await _pumpUntilVisible(tester, find.text('CHARACTER LIBRARY'));
    await tester.pump();

    expect(delayedIdRepository.savedProfiles, hasLength(1));
    expect(delayedIdRepository.savedProfiles.single.name, 'Mara Venn');
  });

  testWidgets('shows an error when repository saving fails', (tester) async {
    final failingRepository = _FailingRepository();
    await _openNewProfile(tester, failingRepository);
    await _fillRequiredFields(tester);

    await _revealSaveButton(tester);
    await tester.tap(find.text('SAVE CHARACTER PROFILE'));
    await _pumpUntilVisible(
      tester,
      find.textContaining('Details: Bad state: storage unavailable'),
    );

    expect(
      find.descendant(
        of: find.byType(SingleChildScrollView),
        matching: find.text(
          'Could not save this character. Check available storage and try again. Details: Bad state: storage unavailable',
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Could not save this character. Check available storage and try again.',
      ),
      findsOneWidget,
    );
  });

  // Stage F: sample characters
  testWidgets('sample characters seed an empty library on first load', (tester) async {
    final emptyRepo = _MemoryRepository();
    await tester.pumpWidget(
      MaterialApp(home: CharacterStudioScreen(repository: emptyRepo)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();

    expect(find.text('Zara Voss'), findsOneWidget);
    expect(find.text('Callum Maris'), findsOneWidget);
    expect(find.text('Unit 7 (Sev)'), findsOneWidget);
    expect(find.text('Tomás Reyes'), findsOneWidget);
    expect(emptyRepo.savedProfiles, hasLength(4));
    expect(emptyRepo.savedProfiles.every((p) => p.tag == 'Sample'), isTrue);
  });

  testWidgets('sample characters seed alongside existing profiles', (tester) async {
    // Samples are always shown — they seed even when the library already has profiles.
    final repo = _MemoryRepository()..savedProfiles.add(_profile());
    await tester.pumpWidget(
      MaterialApp(home: CharacterStudioScreen(repository: repo)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();

    // All 4 samples appear in the SAMPLES section.
    expect(find.text('Zara Voss'), findsOneWidget);
    // User character still present in MY CHARACTERS section.
    expect(find.text('Mara Venn'), findsOneWidget);
    // 4 samples seeded + 1 original = 5.
    expect(repo.savedProfiles, hasLength(5));
  });

  testWidgets('samples do not duplicate if library is loaded twice', (tester) async {
    final emptyRepo = _MemoryRepository();
    await tester.pumpWidget(
      MaterialApp(home: CharacterStudioScreen(repository: emptyRepo)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();

    expect(emptyRepo.savedProfiles, hasLength(4));
    // A second screen instance with the same (now populated) repository.
    final key = GlobalKey<State>();
    await tester.pumpWidget(
      MaterialApp(
        home: CharacterStudioScreen(key: key, repository: emptyRepo),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();

    // Still 4 — not 8.
    expect(emptyRepo.savedProfiles, hasLength(4));
  });

  testWidgets('deleting a sample removes it from the repo but it stays visible', (tester) async {
    // Samples are always shown via kSampleCharacters; deleting one removes it
    // from the repo (so edits are lost) but the template still renders.
    final emptyRepo = _MemoryRepository();
    await tester.pumpWidget(
      MaterialApp(home: CharacterStudioScreen(repository: emptyRepo)),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();

    expect(emptyRepo.savedProfiles, hasLength(4));

    // Open popup menu for the Callum Maris card and tap Delete.
    final card = find.ancestor(
      of: find.text('Callum Maris'),
      matching: find.byType(Card),
    );
    await tester.tap(
      find.descendant(of: card, matching: find.byType(PopupMenuButton<String>)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    // Confirm dialog: tap the Delete button (not Cancel).
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    // Callum still appears in the SAMPLES section (rendered from kSampleCharacters).
    expect(find.text('Callum Maris'), findsOneWidget);
    // But the saved repo only has 3 entries (the deletion was persisted).
    expect(emptyRepo.savedProfiles, hasLength(3));
    // The Restore samples button appears because one sample is missing from the repo.
    expect(find.text('Restore samples'), findsOneWidget);
  });

  test('kSampleCharacters has 4 entries all tagged Sample', () {
    expect(kSampleCharacters, hasLength(4));
    expect(kSampleCharacters.every((p) => p.tag == 'Sample'), isTrue);
    expect(kSampleCharacters.map((p) => p.id).toSet(), hasLength(4));
  });

  // Stage A: multiple reference photos
  test('referencePhotoPaths includes primary and additional photos', () {
    final p = _profile().copyWith(
      referencePhotoPath: '/photos/main.jpg',
      additionalPhotoPaths: ['/photos/b.jpg', '/photos/c.jpg'],
    );
    expect(p.referencePhotoPaths, ['/photos/main.jpg', '/photos/b.jpg', '/photos/c.jpg']);
  });

  test('referencePhotoPaths omits null primary photo', () {
    final p = _profile().copyWith(
      additionalPhotoPaths: ['/photos/only.jpg'],
    );
    expect(p.referencePhotoPaths, ['/photos/only.jpg']);
  });

  test('referencePhotoPaths is empty when no photos', () {
    expect(_profile().referencePhotoPaths, isEmpty);
  });

  test('copyWith(referencePhotoPaths:) sets primary and additional', () {
    final p = _profile().copyWith(
      referencePhotoPaths: ['/a.jpg', '/b.jpg', '/c.jpg'],
    );
    expect(p.referencePhotoPath, '/a.jpg');
    expect(p.additionalPhotoPaths, ['/b.jpg', '/c.jpg']);
  });

  test('copyWith(referencePhotoPaths:[]) clears all photos', () {
    final p = _profile()
        .copyWith(referencePhotoPath: '/x.jpg', additionalPhotoPaths: ['/y.jpg'])
        .copyWith(referencePhotoPaths: [], clearReferencePhoto: true);
    expect(p.referencePhotoPaths, isEmpty);
  });

  test('toJson and fromJson round-trips additionalPhotoPaths', () {
    final p = _profile().copyWith(
      referencePhotoPath: '/a.jpg',
      additionalPhotoPaths: ['/b.jpg', '/c.jpg'],
      tag: 'Sample',
    );
    final json = p.toJson();
    final loaded = CharacterProfile.fromJson(json);
    expect(loaded.referencePhotoPath, '/a.jpg');
    expect(loaded.additionalPhotoPaths, ['/b.jpg', '/c.jpg']);
    expect(loaded.tag, 'Sample');
  });

  // Task 5: cross-language fixture — must match _FIXTURE_PROFILE / _FIXTURE_SHEET in
  // backend/test_cloud_render.py so that Dart and Python produce identical text.
  test('characterSheet matches Python character_sheet() for shared fixture', () {
    const p = CharacterProfile(
      id: 'fixture',
      name: 'Zara Voss',
      age: '28',
      genderPresentation: 'Feminine',
      storyRole: 'Pilot',
      appearance: 'Athletic build, sharp eyes',
      faceDetails: '',
      hairstyle: 'Short bob',
      clothing: 'Flight suit',
      personality: 'Brave and decisive',
      voiceDescription: 'Firm and clear',
      background: '',
    );
    expect(
      p.characterSheet,
      'Zara Voss (28, Feminine). Pilot. '
      'Appearance: Athletic build, sharp eyes. '
      'Outfit: Flight suit. Hair: Short bob. '
      'Personality: Brave and decisive. Voice: Firm and clear',
    );
  });

  // Stage B: character sheet
  test('characterSheet includes name, age, gender, role and appearance', () {
    final sheet = _profile().characterSheet;
    expect(sheet, contains('Mara Venn'));
    expect(sheet, contains('34'));
    expect(sheet, contains('Feminine'));
    expect(sheet, contains('Reluctant detective'));
    expect(sheet, contains('Tall with a silver braid'));
  });

  test('characterSheet includes outfit, hair, personality and voice when set', () {
    final sheet = _profile().characterSheet;
    expect(sheet, contains('Weathered navy coat'));
    expect(sheet, contains('Long silver braid'));
    expect(sheet, contains('Observant, guarded'));
    expect(sheet, contains('Low, measured voice'));
  });

  test('characterSheet omits empty optional fields', () {
    final p = const CharacterProfile(
      id: 'x',
      name: 'Leo',
      age: '25',
      genderPresentation: 'Masculine',
      storyRole: '',
      personality: '',
      appearance: 'Stocky',
      faceDetails: '',
      hairstyle: '',
      clothing: '',
      voiceDescription: '',
      background: '',
    );
    final sheet = p.characterSheet;
    expect(sheet, contains('Leo'));
    expect(sheet, isNot(contains('Outfit:')));
    expect(sheet, isNot(contains('Hair:')));
    expect(sheet, isNot(contains('Personality:')));
    expect(sheet, isNot(contains('Voice:')));
  });

  // Stage 2: 3D model support.
  test('kSampleCharacters all have non-empty modelAsset', () {
    for (final p in kSampleCharacters) {
      expect(
        p.modelAsset,
        isNotEmpty,
        reason: '${p.name} is missing a modelAsset',
      );
    }
  });

  test('modelAsset round-trips through toJson/fromJson', () {
    final p = _profile().copyWith(modelAsset: 'assets/models/test.glb');
    expect(CharacterProfile.fromJson(p.toJson()).modelAsset, 'assets/models/test.glb');
  });

  test('modelAsset defaults to empty on fromJson without the key', () {
    final json = _profile().toJson()..remove('modelAsset');
    expect(CharacterProfile.fromJson(json).modelAsset, '');
  });

  testWidgets('stage panel shows avatar fallback on non-web platform', (tester) async {
    // On Windows (test runner), ModelStageViewer always uses the fallback.
    final repo = _MemoryRepository()..savedProfiles.addAll(kSampleCharacters);
    await tester.pumpWidget(
      MaterialApp(
        home: CharacterStudioScreen(repository: repo, seedSamplesForTesting: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();

    // Select Zara (has modelAsset set).
    await tester.tap(find.text('Zara Voss'));
    await tester.pumpAndSettle();

    // The fallback avatar (CustomPaint from characterAvatar) must be present.
    expect(find.byType(CustomPaint), findsWidgets);
    // No overflow.
    expect(tester.takeException(), isNull);
  });

  // Stage 1: layout overflow tests at multiple widths and text scales.
  group('no overflow at different screen sizes', () {
    Future<void> _noOverflow(
      WidgetTester tester,
      double width, {
      double textScale = 1.0,
    }) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: MaterialApp(
            home: CharacterStudioScreen(
              repository: _MemoryRepository()..savedProfiles.addAll(kSampleCharacters),
              seedSamplesForTesting: false,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();

      expect(tester.takeException(), isNull,
          reason: 'No RenderFlex overflow at width=$width textScale=$textScale');
    }

    testWidgets('360px wide', (t) => _noOverflow(t, 360));
    testWidgets('700px wide', (t) => _noOverflow(t, 700));
    testWidgets('1200px wide', (t) => _noOverflow(t, 1200));
    testWidgets('700px + text scale 1.5', (t) => _noOverflow(t, 700, textScale: 1.5));
  });
}

Future<void> _openNewProfile(
  WidgetTester tester,
  CharacterRepository repository,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: CharacterStudioScreen(
        repository: repository,
        seedSamplesForTesting: false,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
  await tester.tap(find.text('New Character'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _fillRequiredFields(
  WidgetTester tester, {
  String name = 'Mara Venn',
}) async {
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
    await tester.enterText(field, entry.key == 'name' ? name : entry.value);
  }
}

Future<void> _revealSaveButton(WidgetTester tester) async {
  // The save button is a sticky footer — always visible, no scrolling needed.
  await tester.pumpAndSettle();
}

Future<void> _pumpUntilVisible(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 30; attempt++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 100));
  }
}

class _MemoryRepository extends CharacterRepository {
  final List<CharacterProfile> savedProfiles = [];
  int saveCalls = 0;
  int _nextId = 0;

  @override
  Future<List<CharacterProfile>> loadAll() async => List.of(savedProfiles);

  @override
  Future<void> save(CharacterProfile profile) async {
    saveCalls++;
    _upsert(profile);
  }

  @override
  Future<String> createId() async => 'test-character-${++_nextId}';

  void _upsert(CharacterProfile profile) {
    savedProfiles.removeWhere((item) => item.id == profile.id);
    savedProfiles.insert(0, profile);
  }

  @override
  Future<void> delete(String id) async {
    savedProfiles.removeWhere((item) => item.id == id);
  }
}

class _DelayedRepository extends _MemoryRepository {
  final Completer<void> _saveCompleter = Completer<void>();

  @override
  Future<void> save(CharacterProfile profile) async {
    saveCalls++;
    await _saveCompleter.future;
    _upsert(profile);
  }

  void completeSave() => _saveCompleter.complete();
}

class _DelayedIdRepository extends _MemoryRepository {
  final Completer<String> _idCompleter = Completer<String>();

  @override
  Future<String> createId() => _idCompleter.future;

  void completeId(String id) => _idCompleter.complete(id);
}

class _LoadFailsAfterInitialReadRepository extends _MemoryRepository {
  var _loadCalls = 0;

  @override
  Future<List<CharacterProfile>> loadAll() async {
    _loadCalls++;
    if (_loadCalls > 1) {
      throw StateError('library read unavailable');
    }
    return super.loadAll();
  }
}

class _FailingRepository extends CharacterRepository {
  @override
  Future<List<CharacterProfile>> loadAll() async => [];

  @override
  Future<void> save(CharacterProfile profile) async {
    throw StateError('storage unavailable');
  }
}

CharacterProfile _profile() => const CharacterProfile(
  id: 'profile-stable-id',
  name: 'Mara Venn',
  age: '34',
  genderPresentation: 'Feminine',
  storyRole: 'Reluctant detective',
  personality: 'Observant, guarded',
  appearance: 'Tall with a silver braid',
  faceDetails: 'Strong jaw, green eyes',
  hairstyle: 'Long silver braid',
  clothing: 'Weathered navy coat',
  voiceDescription: 'Low, measured voice',
  background: 'Former city investigator',
);
