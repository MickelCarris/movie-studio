import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:movie_studio/editor/preview_player.dart';
import 'package:movie_studio/editor/project_model.dart';
import 'package:movie_studio/media_library.dart';
import 'package:movie_studio/movie_brain/brain_hub.dart';

/// A video player that does nothing but record what it was asked; the test
/// moves its playback position by hand.
class FakeVideo implements PreviewVideo {
  FakeVideo(this.uri, this.log);

  final Uri uri;
  final List<String> log;
  Duration current = Duration.zero;
  double speed = 1;
  double volume = 1;
  bool playing = false;
  bool disposed = false;

  String get name => uri.path.split('/')[2].substring(0, 1) +
      (uri.query.contains('reverse') ? 'R' : '');

  @override
  Future<void> initialize() async => log.add('$name init');
  @override
  Future<void> seekTo(Duration position) async {
    current = position;
    log.add('$name seek ${position.inMilliseconds / 1000}');
  }

  @override
  Future<void> play() async {
    playing = true;
    log.add('$name play');
  }

  @override
  Future<void> pause() async {
    playing = false;
  }

  @override
  Future<void> setSpeed(double value) async => speed = value;
  @override
  Future<void> setVolume(double value) async => volume = value;
  @override
  Future<Duration> position() async => current;
  @override
  Size get size => const Size(640, 360);
  @override
  Widget view() => ColoredBox(key: ValueKey('video-$name'), color: Colors.blue);
  @override
  Future<void> dispose() async => disposed = true;
}

void main() {
  group('PreviewTimeline', () {
    const a = PreviewClip(
      assetId: 'a', filename: 'a.mp4', startSeconds: 1, endSeconds: 3, sourceSeconds: 5,
    );
    const b = PreviewClip(
      assetId: 'b', filename: 'b.mp4', startSeconds: 0, endSeconds: 4, sourceSeconds: 10,
      speed: 2, reversed: true,
    );
    final timeline = PreviewTimeline(const [a, b]);

    test('length and clip start times follow speed', () {
      expect(timeline.totalSeconds, 4); // 2 s + 4 s at 2x
      expect(timeline.clipStartTime(1), 2);
    });

    test('locate maps movie time to a clip and offset', () {
      expect(timeline.locate(0.5), (0, 0.5));
      expect(timeline.locate(2.5), (1, 0.5));
      expect(timeline.locate(99), (1, 2.0)); // clamped to the end
    });

    test('reversed clips mirror the trim in the reversed proxy', () {
      expect(b.proxyStart(reversedProxy: true), 6);
      expect(b.proxyEnd(reversedProxy: true), 10);
      expect(b.proxyStart(reversedProxy: false), 0);
      // 1 s of the reversed proxy at 2x is 0.5 s of movie.
      expect(timeline.movieTimeAt(1, 7, reversedProxy: true), 2.5);
    });
  });

  group('TimelinePreview', () {
    late List<String> log;
    late List<String> proxyRequests;
    late Map<String, FakeVideo> videos;

    Future<Uri> loadProxy(String assetId, {required bool reversed}) async {
      proxyRequests.add('$assetId${reversed ? ' reversed' : ''}');
      return Uri.parse(
        'http://backend/media/$assetId/proxy.mp4${reversed ? '?reverse=true' : ''}',
      );
    }

    PreviewVideo factory(Uri uri) {
      final video = FakeVideo(uri, log);
      videos[video.name] = video;
      return video;
    }

    setUp(() {
      log = [];
      proxyRequests = [];
      videos = {};
    });

    Future<void> pumpPreview(
      WidgetTester tester, {
      required List<PreviewClip> clips,
      PreviewProxyLoader? loader,
      List<TitleOverlay> titles = const [],
      List<SubtitleLine> subtitles = const [],
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TimelinePreview(
                clips: clips,
                loadProxy: loader ?? loadProxy,
                videoFactory: factory,
                titles: titles,
                subtitles: subtitles,
              ),
            ),
          ),
        ),
      );
    }

    Future<void> advance(WidgetTester tester, String video, double seconds) async {
      videos[video]!.current = Duration(milliseconds: (seconds * 1000).round());
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
    }

    final clips = [
      PreviewClip(
        assetId: 'a' * 32, filename: 'first.mp4', startSeconds: 1, endSeconds: 3,
        sourceSeconds: 5, volume: 0.5,
      ),
      PreviewClip(
        assetId: 'b' * 32, filename: 'second.mp4', startSeconds: 0, endSeconds: 4,
        sourceSeconds: 10, speed: 2, reversed: true,
      ),
    ];

    testWidgets('plays clips in order with trims, speed, reverse and volume',
        (tester) async {
      await pumpPreview(tester, clips: clips);
      expect(proxyRequests, isEmpty); // nothing is made until Play
      expect(find.text('0:00 / 0:04'), findsOneWidget);

      await tester.tap(find.byKey(const Key('previewPlay')));
      await tester.pump();
      await tester.pump();
      final first = videos['a']!;
      expect(first.playing, isTrue);
      expect(first.volume, 0.5);
      expect(log, containsAllInOrder(['a init', 'a seek 1.0', 'a play']));
      // The next clip's reversed proxy is fetched ahead of time.
      expect(proxyRequests, ['a' * 32, '${'b' * 32} reversed']);

      await advance(tester, 'a', 2.0);
      expect(find.text('0:01 / 0:04'), findsOneWidget);

      await advance(tester, 'a', 3.0); // end of clip 1's trim
      final second = videos['bR']!;
      expect(first.playing, isFalse);
      expect(second.playing, isTrue);
      expect(second.speed, 2);
      expect(log, contains('bR seek 6.0')); // 10 s source, trim 0-4, reversed
      expect(find.text('Clip 2 of 2: second.mp4'), findsOneWidget);

      await advance(tester, 'bR', 10.0); // end of the movie
      expect(second.playing, isFalse);
      expect(find.text('0:04 / 0:04'), findsOneWidget);
      expect(find.byTooltip('Play preview'), findsOneWidget);
    });

    testWidgets('titles and subtitles appear at their movie times', (tester) async {
      await pumpPreview(
        tester,
        clips: clips,
        titles: [TitleOverlay(id: 1, text: 'The Lost Dog', startSeconds: 0, durationSeconds: 1.5)],
        subtitles: [SubtitleLine(startSeconds: 2, endSeconds: 3, text: 'Where is he?')],
      );
      await tester.tap(find.byKey(const Key('previewPlay')));
      await tester.pump();
      await tester.pump();
      expect(find.text('The Lost Dog'), findsOneWidget);
      expect(find.text('Where is he?'), findsNothing);

      await advance(tester, 'a', 3.0); // movie 2.0 s: clip 2 starts
      expect(find.text('The Lost Dog'), findsNothing);
      expect(find.text('Where is he?'), findsOneWidget);

      await tester.tap(find.byKey(const Key('previewPlay'))); // pause
      await tester.pump();
      expect(videos['bR']!.playing, isFalse);
    });

    testWidgets('a reversed clip without a reversed proxy plays forwards, with a note',
        (tester) async {
      Future<Uri> loader(String assetId, {required bool reversed}) async {
        if (reversed) {
          throw const PreviewUnavailable(
            'A reversed preview works for videos up to 60 seconds.',
          );
        }
        return loadProxy(assetId, reversed: false);
      }

      await pumpPreview(tester, clips: [clips[1]], loader: loader);
      await tester.tap(find.byKey(const Key('previewPlay')));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('second.mp4 plays forwards in the preview'), findsOneWidget);
      expect(log, contains('b seek 0.0')); // forward proxy, original trim
      await tester.tap(find.byKey(const Key('previewPlay')));
      await tester.pump();
    });

    testWidgets('a proxy that cannot be made is reported', (tester) async {
      Future<Uri> loader(String assetId, {required bool reversed}) async =>
          throw const PreviewUnavailable('FFmpeg is unavailable. Configure FFMPEG_PATH.');

      await pumpPreview(tester, clips: [clips[0]], loader: loader);
      await tester.tap(find.byKey(const Key('previewPlay')));
      await tester.pump();
      await tester.pump();
      expect(find.text('FFmpeg is unavailable. Configure FFMPEG_PATH.'), findsOneWidget);
      expect(find.byTooltip('Play preview'), findsOneWidget);
    });

    testWidgets('seeking jumps to the right clip and place', (tester) async {
      await pumpPreview(tester, clips: clips);
      final slider = tester.widget<Slider>(find.byKey(const Key('previewSeek')));
      slider.onChangeEnd!(3.0); // movie 3 s = 1 s into clip 2 (2x, reversed)
      await tester.pump();
      await tester.pump();
      expect(log, contains('bR seek 8.0'));
      expect(find.text('0:03 / 0:04'), findsOneWidget);
      expect(videos['bR']!.playing, isFalse); // seeking while paused stays paused
    });

    testWidgets('changing the sequence stops playback', (tester) async {
      await pumpPreview(tester, clips: clips);
      await tester.tap(find.byKey(const Key('previewPlay')));
      await tester.pump();
      await tester.pump();
      await pumpPreview(tester, clips: [clips[0]]);
      await tester.pump();
      expect(videos['a']!.playing, isFalse);
      expect(find.textContaining('The sequence changed'), findsOneWidget);
    });

    testWidgets('scrubSeconds seeks preview and stops playback', (tester) async {
      // Build with no scrub
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TimelinePreview(
                clips: clips,
                loadProxy: loadProxy,
                videoFactory: factory,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // Start playback
      await tester.tap(find.byKey(const Key('previewPlay')));
      await tester.pump();
      await tester.pump();
      expect(videos['a']!.playing, isTrue);

      // Begin scrub: set scrubSeconds = 1.0 (into first clip)
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TimelinePreview(
                clips: clips,
                loadProxy: loadProxy,
                videoFactory: factory,
                scrubSeconds: 1.0,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      // Playback should have stopped
      expect(videos['a']?.playing ?? false, isFalse);
      // Seek should have been issued to clip a at the right offset
      expect(log, contains('a seek 2.0')); // clip a: startSeconds=1, so offset=1+1=2

      // Scrub further
      log.clear();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TimelinePreview(
                clips: clips,
                loadProxy: loadProxy,
                videoFactory: factory,
                scrubSeconds: 1.5,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(log, contains('a seek 2.5')); // 1 + 1.5
    });
  });

  testWidgets('the editor asks the backend for proxies and plays the sequence',
      (tester) async {
    final proxyCalls = <String>[];
    final client = MockClient((request) async {
      final path = request.url.path;
      if (path == '/media') {
        return http.Response(jsonEncode([_asset('a' * 32, 'first.mp4'), _asset('b' * 32, 'second.mp4')]), 200);
      }
      if (path == '/audio' || path == '/exports') return http.Response('[]', 200);
      if (path.endsWith('/proxy') && request.method == 'POST') {
        proxyCalls.add('${path.split('/')[2].substring(0, 1)} ${request.url.query}');
        return http.Response(
          jsonEncode({'url': '$path.mp4${request.url.query.isEmpty ? '' : '?${request.url.query}'}', 'cached': false}),
          200,
        );
      }
      if (path == '/brain/status') {
        return http.Response(jsonEncode({'ollama': {'running': true, 'model_installed': true, 'model': 'm', 'message': 'ok'}}), 200);
      }
      return http.Response('{"detail":"Unexpected request"}', 404);
    });
    addTearDown(client.close);
    final log = <String>[];
    final videos = <FakeVideo>[];
    tester.view.physicalSize = const Size(1280, 3400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    MovieBrainHub.instance.resetForTest();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaLibraryScreen(
          client: client,
          previewVideoFactory: (uri) {
            final video = FakeVideo(uri, log);
            videos.add(video);
            return video;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add clips to the sequence to preview the movie.'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('Add to sequence').first);
      await tester.pumpAndSettle();
    }
    // Second clip plays backwards at 2x.
    await tester.ensureVisible(find.text('Sound, speed, fades & transition').last);
    await tester.tap(find.text('Sound, speed, fades & transition').last);
    await tester.pumpAndSettle();
    final reverseChip = find.byKey(const ValueKey('clip-reverse-1'));
    await tester.ensureVisible(reverseChip);
    await tester.tap(reverseChip);
    await tester.pumpAndSettle();

    final play = find.byKey(const Key('previewPlay'));
    await tester.ensureVisible(play);
    await tester.tap(play);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(proxyCalls, ['a ', 'b reverse=true']);
    expect(videos.first.uri.toString(), endsWith('/media/${'a' * 32}/proxy.mp4'));
    expect(videos.first.playing, isTrue);

    await tester.tap(play); // pause before the test ends
    await tester.pump();
    expect(videos.first.playing, isFalse);
  });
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
