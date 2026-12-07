import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_studio/media_library.dart';
import 'package:movie_studio/movie_brain/brain_hub.dart';
import 'package:movie_studio/movie_brain_core.dart';
import 'package:movie_studio/movie_brain_session.dart';

/// Editor features: subtitles, saved projects and the title dialog.
void main() {
  late List<Map<String, dynamic>> exports;
  late Map<String, Map<String, dynamic>> savedProjects;
  late List<Map<String, dynamic>> transcribeRequests;

  http.Client fakeBackend() {
    exports = [];
    savedProjects = {};
    transcribeRequests = [];
    final client = MockClient((request) async {
      final path = request.url.path;
      final method = request.method;
      if (path == '/media') {
        return http.Response(
          jsonEncode([_asset('a' * 32, 'first.mp4'), _asset('b' * 32, 'second.mp4')]),
          200,
        );
      }
      if (path == '/audio' || (path == '/exports' && method == 'GET')) {
        return http.Response('[]', 200);
      }
      if (path == '/exports' && method == 'POST') {
        exports.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(_jobJson('queued'), 202);
      }
      if (path == '/exports/test-job') {
        return http.Response(_jobJson('completed'), 200);
      }
      if (path == '/subtitles/transcribe') {
        transcribeRequests.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(
          jsonEncode({
            'cues': [
              {'start_seconds': 0.0, 'end_seconds': 2.0, 'text': 'The lost dog'},
              {'start_seconds': 2.0, 'end_seconds': 4.0, 'text': 'ran home.'},
            ],
            'seconds_taken': 3.2,
          }),
          200,
        );
      }
      if (path == '/projects' && method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final id = 'p' * 32;
        savedProjects[id] = {
          'format': 'movie-studio-project/1',
          'id': id,
          'name': body['name'],
          'updated_at': '2026-11-28T03:00:00Z',
          'project': body['project'],
        };
        final projectData = body['project'] as Map<String, dynamic>;
        final clipCount = projectData.containsKey('tracks')
            ? (projectData['tracks'] as List).fold<int>(
                0, (sum, track) => sum + ((track['clips'] as List?)?.length ?? 0))
            : (projectData['timeline'] as List?)?.length ?? 0;
        return http.Response(
          jsonEncode({
            'id': id,
            'name': body['name'],
            'updated_at': '2026-11-28T03:00:00Z',
            'clip_count': clipCount,
          }),
          201,
        );
      }
      if (path == '/projects' && method == 'GET') {
        return http.Response(
          jsonEncode([
            for (final p in savedProjects.values)
              {
                'id': p['id'],
                'name': p['name'],
                'updated_at': p['updated_at'],
                'clip_count': p['project'].containsKey('tracks')
                    ? (p['project']['tracks'] as List).fold<int>(
                        0, (sum, track) => sum + ((track['clips'] as List?)?.length ?? 0))
                    : (p['project']['timeline'] as List?)?.length ?? 0,
              },
          ]),
          200,
        );
      }
      if (path.startsWith('/projects/') && method == 'GET') {
        return http.Response(jsonEncode(savedProjects[path.split('/').last]), 200);
      }
      if (path == '/brain/status') {
        return http.Response(
          jsonEncode({
            'ollama': {'running': true, 'model_installed': true, 'model': 'm', 'message': 'Local AI is ready.'},
          }),
          200,
        );
      }
      return http.Response('{"detail":"Unexpected request"}', 404);
    });
    addTearDown(client.close);
    return client;
  }

  Future<void> pumpEditor(
    WidgetTester tester, {
    MovieBrainProjectStore? projectContextStore,
  }) async {
    tester.view.physicalSize = const Size(1280, 3400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    MovieBrainHub.instance.resetForTest();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaLibraryScreen(
          client: fakeBackend(),
          projectContextStore: projectContextStore,
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Add to sequence').first);
      await tester.pumpAndSettle();
    }
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('subtitles: make, burn in or not, and undo', (tester) async {
    await pumpEditor(tester);
    await tapKey(tester, 'generateSubtitles');
    expect(transcribeRequests.single['language'], 'auto');
    expect((transcribeRequests.single['clips'] as List), hasLength(2));
    expect(find.textContaining('Made 2 subtitle line(s)'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'The lost dog'), findsOneWidget);

    await tapKey(tester, 'exportSummary'); // scroll helper
    await tester.tap(find.text('🎬  Export Movie'));
    await tester.pumpAndSettle();
    expect((exports.last['subtitles'] as List), hasLength(2));

    await tapKey(tester, 'burnSubtitles');
    await tester.tap(find.text('🎬  Export Movie'));
    await tester.pumpAndSettle();
    expect(exports.last['subtitles'], isEmpty);

    // Undo the burn-in switch, then undo making the subtitles.
    await tapKey(tester, 'undoButton');
    await tapKey(tester, 'undoButton');
    expect(find.widgetWithText(TextField, 'The lost dog'), findsNothing);
  });

  testWidgets('save a project, start a new one, then reopen it', (tester) async {
    final contextStore = _MemoryProjectContextStore(
      MovieBrainProjectContext(
        currentStory: 'A dog finds its way home.',
        characters: const [
          CharacterProfileSnapshot(
            id: 'hero',
            name: 'Milo',
            storyRole: 'Hero',
          ),
        ],
        scenes: const [
          ScenePlanningSnapshot(id: 'home', title: 'The journey home'),
        ],
      ),
    );
    await pumpEditor(tester, projectContextStore: contextStore);
    await tapKey(tester, 'clip-effects-0');
    await tapKey(tester, 'clip-mute-0');
    await tapKey(tester, 'saveProjectButton');
    await tester.enterText(find.byKey(const Key('projectNameField')), 'Lost Dog');
    await tapKey(tester, 'confirmProjectName');
    expect(find.text('Project "Lost Dog" saved.'), findsOneWidget);
    final saved = savedProjects.values.single['project'] as Map<String, dynamic>;
    final savedBrainContext =
        saved['movie_brain_context'] as Map<String, dynamic>;
    expect(savedBrainContext['currentStory'], 'A dog finds its way home.');
    expect(savedBrainContext['scenes'], hasLength(1));
    expect(savedBrainContext['characters'], hasLength(1));
    final clips = saved.containsKey('tracks')
        ? (saved['tracks'] as List).expand((track) => (track['clips'] as List?) ?? const []).toList()
        : (saved['timeline'] as List?) ?? const [];
    expect(clips, hasLength(2));
    expect(((clips.first['effects'] as Map)['muted']), isTrue);

    await tapKey(tester, 'projectMenu');
    await tester.tap(find.text('New project'));
    await tester.pumpAndSettle();
    expect(find.text('1. first.mp4'), findsNothing);
    expect(contextStore.context.currentStory, isNull);
    expect(contextStore.context.scenes, isEmpty);
    expect(contextStore.context.characters.single.name, 'Milo');
    expect(contextStore.context.projectId, isNull);

    await tapKey(tester, 'projectMenu');
    await tester.tap(find.text('Open project...'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lost Dog'));
    await tester.pumpAndSettle();
    expect(find.text('Opened "Lost Dog".'), findsOneWidget);
    expect(find.text('1. first.mp4'), findsOneWidget);
    expect(find.text('2. second.mp4'), findsOneWidget);
    expect(find.textContaining('Muted'), findsOneWidget);
    expect(contextStore.context.currentStory, 'A dog finds its way home.');
    expect(contextStore.context.scenes.single.title, 'The journey home');
    expect(contextStore.context.projectId, 'p' * 32);
  });

  testWidgets('add a title with colour and position through the dialog', (tester) async {
    await pumpEditor(tester);
    await tapKey(tester, 'addTitleButton');
    await tester.enterText(find.byKey(const Key('titleText')), 'The Lost Dog');
    await tester.tap(find.text('top'));
    await tester.tap(find.text('large'));
    await tester.tap(find.byKey(const ValueKey('titleColor-Yellow')));
    await tester.tap(find.byKey(const Key('saveTitle')));
    await tester.pumpAndSettle();
    expect(find.text('The Lost Dog'), findsOneWidget);

    await tester.tap(find.text('🎬  Export Movie'));
    await tester.pumpAndSettle();
    final title = (exports.last['titles'] as List).single as Map<String, dynamic>;
    expect(title['position'], 'top');
    expect(title['size'], 'large');
    expect(title['color'], '#FFD60A');
    expect(title['start_seconds'], 0);
  });
}

class _MemoryProjectContextStore implements MovieBrainProjectStore {
  _MemoryProjectContextStore(this.context);

  MovieBrainProjectContext context;

  @override
  Future<MovieBrainProjectContext> load() async => context;

  @override
  Future<bool> save(MovieBrainProjectContext value) async {
    context = value;
    return true;
  }

  @override
  Future<void> clear() async {
    context = const MovieBrainProjectContext();
  }
}

Map<String, dynamic> _asset(String id, String filename) => {
      'id': id,
      'filename': filename,
      'file_size_bytes': 1024,
      'duration_seconds': 5.0,
      'width': 1280,
      'height': 720,
      'frame_rate': 24.0,
      'video_codec': 'h264',
      'audio_codec': 'aac',
      'thumbnail_url': '/media/$id/thumbnail',
      'created_at': '2026-11-27T00:00:00Z',
    };

String _jobJson(String status) => jsonEncode({
      'id': 'test-job',
      'status': status,
      'progress_percent': status == 'completed' ? 100 : 0,
      'error_message': null,
      'download_url': status == 'completed' ? '/exports/test-job/download' : null,
      'duration_seconds': status == 'completed' ? 6.5 : null,
      'file_size_bytes': status == 'completed' ? 2500000 : null,
      'created_at': '2026-11-27T00:00:00Z',
      'updated_at': '2026-11-27T00:00:00Z',
    });
