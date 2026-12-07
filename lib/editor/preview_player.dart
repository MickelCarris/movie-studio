/// Live preview of the edit sequence, played from small proxy copies.
///
/// The backend makes each video's proxy once (at most 640 px, 15 fps, a
/// keyframe every second; see backend/studio.py `proxy_args`), so playback is
/// light on an old laptop. The player plays the clips one after another with
/// their trims, speed, reverse and volume, and draws titles and subtitles on
/// top. Music, fades and transitions are only in the export (the preview cuts
/// straight from clip to clip).
///
/// Only one clip plays at a time; at most three proxies are kept open (the
/// current clip, the next one and one spare).
library;

import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'preview_audio_stub.dart'
    if (dart.library.js_interop) 'preview_audio_web.dart';
import 'project_model.dart';

/// One clip as the preview plays it.
class PreviewClip {
  const PreviewClip({
    required this.assetId,
    required this.filename,
    required this.startSeconds,
    required this.endSeconds,
    required this.sourceSeconds,
    this.speed = 1,
    this.reversed = false,
    this.volume = 1,
  });

  final String assetId;
  final String filename;

  /// Trim, in the source video's own time.
  final double startSeconds;
  final double endSeconds;

  /// Length of the whole source video.
  final double sourceSeconds;
  final double speed;
  final bool reversed;

  /// 0 (muted) to 1. Browsers can't play louder than 1, so 200% previews at 100%.
  final double volume;

  double get movieSeconds => (endSeconds - startSeconds) / speed;

  /// Where playback of this clip starts and ends in its proxy. A reversed
  /// proxy runs backwards, so the trim is mirrored.
  double proxyStart({required bool reversedProxy}) =>
      reversedProxy ? sourceSeconds - endSeconds : startSeconds;
  double proxyEnd({required bool reversedProxy}) =>
      reversedProxy ? sourceSeconds - startSeconds : endSeconds;

  String get signature =>
      '$assetId:$startSeconds:$endSeconds:$speed:$reversed:$volume';
}

/// Maps movie time to clips (cuts only, like the preview plays them).
class PreviewTimeline {
  PreviewTimeline(this.clips);

  final List<PreviewClip> clips;

  double get totalSeconds =>
      clips.fold(0.0, (total, clip) => total + clip.movieSeconds);

  /// Movie time when clip [index] starts.
  double clipStartTime(int index) {
    var time = 0.0;
    for (var i = 0; i < index && i < clips.length; i++) {
      time += clips[i].movieSeconds;
    }
    return time;
  }

  /// The clip playing at [movieSeconds] and how far into it (movie seconds).
  (int, double) locate(double movieSeconds) {
    var start = 0.0;
    for (var i = 0; i < clips.length; i++) {
      final length = clips[i].movieSeconds;
      if (movieSeconds < start + length || i == clips.length - 1) {
        return (i, (movieSeconds - start).clamp(0.0, length).toDouble());
      }
      start += length;
    }
    return (0, 0);
  }

  /// Movie time for a position in clip [index]'s proxy.
  double movieTimeAt(int index, double proxySeconds,
      {required bool reversedProxy}) {
    final clip = clips[index];
    final into =
        (proxySeconds - clip.proxyStart(reversedProxy: reversedProxy)) /
        clip.speed;
    return clipStartTime(index) +
        into.clamp(0.0, clip.movieSeconds).toDouble();
  }
}

/// What the preview needs from a video player. The app uses
/// [NetworkPreviewVideo]; tests use a fake.
abstract class PreviewVideo {
  Future<void> initialize();
  Future<void> seekTo(Duration position);
  Future<void> play();
  Future<void> pause();
  Future<void> setSpeed(double speed);
  Future<void> setVolume(double volume);
  Future<Duration> position();
  Size get size;
  Widget view();
  Future<void> dispose();
}

typedef PreviewVideoFactory = PreviewVideo Function(Uri uri);

/// Asks the backend for a proxy (making it the first time) and returns its
/// address. Throws [PreviewUnavailable] with a message for the user.
typedef PreviewProxyLoader =
    Future<Uri> Function(String assetId, {required bool reversed});

class PreviewUnavailable implements Exception {
  const PreviewUnavailable(this.message);
  final String message;
  @override
  String toString() => message;
}

/// [PreviewVideo] backed by the video_player plugin (web and Android).
class NetworkPreviewVideo implements PreviewVideo {
  NetworkPreviewVideo(Uri uri)
    : _controller = VideoPlayerController.networkUrl(uri);

  final VideoPlayerController _controller;

  @override
  Future<void> initialize() => _controller.initialize();
  @override
  Future<void> seekTo(Duration position) => _controller.seekTo(position);
  @override
  Future<void> play() => _controller.play();
  @override
  Future<void> pause() => _controller.pause();
  @override
  Future<void> setSpeed(double speed) => _controller.setPlaybackSpeed(speed);
  @override
  Future<void> setVolume(double volume) => _controller.setVolume(volume);
  @override
  Future<Duration> position() async =>
      await _controller.position ?? Duration.zero;
  @override
  Size get size => _controller.value.size;
  @override
  Widget view() => VideoPlayer(_controller);
  @override
  Future<void> dispose() => _controller.dispose();
}

Duration _duration(double seconds) =>
    Duration(microseconds: (seconds * 1e6).round());

String _clock(double seconds) {
  final whole = seconds.isFinite ? seconds.floor() : 0;
  return '${whole ~/ 60}:${(whole % 60).toString().padLeft(2, '0')}';
}

class TimelinePreview extends StatefulWidget {
  const TimelinePreview({
    super.key,
    required this.clips,
    required this.loadProxy,
    this.titles = const [],
    this.subtitles = const [],
    this.preset,
    this.videoFactory,
    this.onTimeChanged,
    this.tick = const Duration(milliseconds: 50),
    this.scrubSeconds,
    this.musicTrack,
    this.musicBaseUrl,
  });

  final List<PreviewClip> clips;
  final List<TitleOverlay> titles;
  final List<SubtitleLine> subtitles;
  final ExportPreset? preset;
  final PreviewProxyLoader loadProxy;
  final PreviewVideoFactory? videoFactory;

  /// Called every tick with the current movie-time in seconds.
  final void Function(double seconds)? onTimeChanged;

  /// How often the player checks for the end of a clip.
  final Duration tick;

  /// When non-null and changed, the player seeks to this position (in
  /// movie-seconds) and pauses. Set this while the user drags the playhead
  /// to sync the preview frame to the scrub position. Set to null when the
  /// drag ends (the preview stays paused at the last scrubbed frame).
  final double? scrubSeconds;

  /// Optional background music to play in sync with the preview (web only).
  final MusicTrack? musicTrack;

  /// Base URL for audio file endpoint, e.g. "http://localhost:8000".
  final String? musicBaseUrl;

  @override
  State<TimelinePreview> createState() => _TimelinePreviewState();
}

class _LoadedVideo {
  _LoadedVideo(this.video, {required this.reversedProxy});
  final PreviewVideo video;

  /// False when a reversed clip fell back to the forward proxy.
  final bool reversedProxy;
}

class _TimelinePreviewState extends State<TimelinePreview> {
  static const _maxOpenVideos = 3;

  final Map<String, Future<_LoadedVideo?>> _loading = {};
  final Map<String, _LoadedVideo> _open = {};
  final List<String> _recent = [];
  final FocusNode _focusNode = FocusNode();

  _LoadedVideo? _current;
  int _index = 0;
  double _movieTime = 0;
  bool _playing = false;
  bool _preparing = false;
  bool _ticking = false;
  String? _status;
  bool _statusIsError = false;

  // Music preview (web only).
  PreviewAudio? _music;
  String? _musicSrc;
  final Set<String> _forwardOnly = {};
  Timer? _timer;
  int _generation = 0; // bumps on every seek/play so stale work is ignored

  PreviewTimeline get _timeline => PreviewTimeline(widget.clips);

  String _signature(List<PreviewClip> clips) =>
      clips.map((c) => c.signature).join('|');

  @override
  void didUpdateWidget(TimelinePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_signature(oldWidget.clips) != _signature(widget.clips)) {
      final wasPlaying = _playing;
      _stop();
      _movieTime = _movieTime.clamp(0, _timeline.totalSeconds).toDouble();
      if (wasPlaying) {
        _status = 'The sequence changed. Press play to watch it again.';
        _statusIsError = false;
      }
    }
    // Scrubbing: seek when scrubSeconds changes to a new non-null value.
    final newScrub = widget.scrubSeconds;
    final oldScrub = oldWidget.scrubSeconds;
    if (newScrub != null && newScrub != oldScrub) {
      if (_playing) _stop();
      unawaited(_seek(newScrub.clamp(0.0, _timeline.totalSeconds)));
    }
    // Keep music element in sync when track/url changes.
    if (widget.musicTrack?.audioId != oldWidget.musicTrack?.audioId ||
        widget.musicBaseUrl != oldWidget.musicBaseUrl) {
      _syncMusicElement();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focusNode.dispose();
    for (final loaded in _open.values) {
      unawaited(loaded.video.dispose());
    }
    _music?.dispose();
    _music = null;
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Music helpers (web only via conditional import)
  // ---------------------------------------------------------------------------

  String? _buildMusicSrc() {
    if (!kIsWeb) return null;
    final track = widget.musicTrack;
    final base = widget.musicBaseUrl;
    if (track == null || base == null) return null;
    return '$base/audio/${track.audioId}/file';
  }

  void _syncMusicElement() {
    if (!kIsWeb) return;
    final src = _buildMusicSrc();
    if (src == null) {
      _music?.dispose();
      _music = null;
      _musicSrc = null;
      return;
    }
    if (_music == null || _musicSrc != src) {
      _music?.dispose();
      _music = PreviewAudio(src);
      _musicSrc = src;
      final track = widget.musicTrack!;
      _music!.setVolume(track.volumePercent / 100.0);
    }
  }

  void _musicPlay(double movieSeconds) {
    final track = widget.musicTrack;
    if (!kIsWeb || _music == null || track == null) return;
    // Map movie-time to music position.
    final musicPos = (movieSeconds - track.startSeconds)
        .clamp(0.0, track.audioDurationSeconds);
    _music!.seek(musicPos);
    _music!.play();
  }

  void _musicPause() {
    if (!kIsWeb) return;
    _music?.pause();
  }

  void _musicSeek(double movieSeconds) {
    final track = widget.musicTrack;
    if (!kIsWeb || _music == null || track == null) return;
    final musicPos = (movieSeconds - track.startSeconds)
        .clamp(0.0, track.audioDurationSeconds);
    _music!.seek(musicPos);
  }

  /// Handle J/K/L / Space shortcuts.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space) {
      setState(() {
        if (_playing) {
          _stop();
        } else {
          unawaited(_play());
        }
      });
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyK) {
      setState(_stop);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyJ) {
      // Reverse / slow — seek back 5 s
      unawaited(_seek((_movieTime - 5).clamp(0.0, _timeline.totalSeconds)));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyL) {
      // Forward — seek ahead 5 s
      unawaited(_seek((_movieTime + 5).clamp(0.0, _timeline.totalSeconds)));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  String _key(PreviewClip clip) => '${clip.assetId}|${clip.reversed}';

  Future<_LoadedVideo?> _videoFor(PreviewClip clip) {
    final key = _key(clip);
    final open = _open[key];
    if (open != null) {
      _recent
        ..remove(key)
        ..add(key);
      return Future.value(open);
    }
    // (A block body: returning the removed future would make whenComplete
    // wait for itself.)
    return _loading[key] ??= _load(clip, key).whenComplete(() {
      _loading.remove(key);
    });
  }

  Future<_LoadedVideo?> _load(PreviewClip clip, String key) async {
    final factory = widget.videoFactory ?? NetworkPreviewVideo.new;
    var reversed = clip.reversed && !_forwardOnly.contains(clip.assetId);
    Uri uri;
    try {
      uri = await widget.loadProxy(clip.assetId, reversed: reversed);
    } on PreviewUnavailable catch (error) {
      if (!reversed) {
        _setStatus(error.message, isError: true);
        return null;
      }
      // A reversed preview isn't available (e.g. a long video): play it
      // forwards and say so. The export still reverses it.
      _forwardOnly.add(clip.assetId);
      _setStatus(
        '${clip.filename} plays forwards in the preview: ${error.message}',
      );
      reversed = false;
      try {
        uri = await widget.loadProxy(clip.assetId, reversed: false);
      } on PreviewUnavailable catch (error) {
        _setStatus(error.message, isError: true);
        return null;
      }
    }
    final video = factory(uri);
    try {
      await video.initialize();
    } on Object {
      unawaited(video.dispose());
      _setStatus(
        "This version of the app can't play video. The preview works in "
        'Chrome and on Android.',
        isError: true,
      );
      return null;
    }
    final loaded = _LoadedVideo(video, reversedProxy: reversed);
    if (!mounted) {
      unawaited(video.dispose());
      return null;
    }
    _open[key] = loaded;
    _recent
      ..remove(key)
      ..add(key);
    _evict();
    return loaded;
  }

  void _evict() {
    final keep = <String>{
      for (final i in [_index, _index + 1])
        if (i >= 0 && i < widget.clips.length) _key(widget.clips[i]),
    };
    while (_open.length > _maxOpenVideos) {
      final victim = _recent.firstWhere(
        (k) => !keep.contains(k),
        orElse: () => '',
      );
      if (victim.isEmpty) break;
      _recent.remove(victim);
      final loaded = _open.remove(victim);
      if (loaded != null) unawaited(loaded.video.dispose());
    }
  }

  void _setStatus(String? message, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _status = message;
      _statusIsError = isError;
    });
  }

  /// Show clip [index] from [offset] movie seconds into it, playing if
  /// [_playing]. Returns false when the clip couldn't be loaded.
  Future<bool> _showClip(int index, double offset) async {
    final generation = ++_generation;
    final clip = widget.clips[index];
    if (!_open.containsKey(_key(clip))) {
      setState(() => _preparing = true);
    }
    final loaded = await _videoFor(clip);
    if (!mounted || generation != _generation) return false;
    setState(() => _preparing = false);
    if (loaded == null) {
      _stop();
      return false;
    }
    final previous = _current;
    if (previous != null && previous != loaded) {
      await previous.video.pause();
    }
    final video = loaded.video;
    await video.setVolume(clip.volume.clamp(0.0, 1.0).toDouble());
    await video.setSpeed(clip.speed);
    final start = clip.proxyStart(reversedProxy: loaded.reversedProxy);
    await video.seekTo(_duration(start + offset * clip.speed));
    if (!mounted || generation != _generation) return false;
    setState(() {
      _current = loaded;
      _index = index;
      _movieTime = _timeline.clipStartTime(index) + offset;
    });
    if (_playing) await video.play();
    // Get the next clip ready so the cut is quick.
    if (index + 1 < widget.clips.length) {
      unawaited(_videoFor(widget.clips[index + 1]));
    }
    return true;
  }

  Future<void> _play() async {
    if (widget.clips.isEmpty || _playing) return;
    if (_movieTime >= _timeline.totalSeconds - 0.05) _movieTime = 0;
    final (index, offset) = _timeline.locate(_movieTime);
    _syncMusicElement();
    setState(() {
      _playing = true;
      _status = null;
      _statusIsError = false;
    });
    final shown = await _showClip(index, offset);
    if (!shown || !mounted || !_playing) return;
    _musicPlay(_movieTime);
    _timer?.cancel();
    _timer = Timer.periodic(widget.tick, (_) => unawaited(_onTick()));
  }

  void _stop() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _playing = false;
    _preparing = false;
    final current = _current;
    if (current != null) unawaited(current.video.pause());
    _musicPause();
  }

  void _pause() => setState(_stop);

  Future<void> _seek(double movieSeconds) async {
    if (widget.clips.isEmpty) return;
    final (index, offset) = _timeline.locate(movieSeconds);
    await _showClip(index, offset);
    _musicSeek(movieSeconds);
    widget.onTimeChanged?.call(_movieTime);
  }

  Future<void> _onTick() async {
    final loaded = _current;
    if (!_playing || _ticking || loaded == null || !mounted) return;
    _ticking = true;
    try {
      final generation = _generation;
      final seconds = (await loaded.video.position()).inMicroseconds / 1e6;
      if (!mounted || generation != _generation || !_playing) return;
      final clip = widget.clips[_index];
      final end = clip.proxyEnd(reversedProxy: loaded.reversedProxy);
      setState(() {
        _movieTime = _timeline.movieTimeAt(
          _index,
          seconds,
          reversedProxy: loaded.reversedProxy,
        );
      });
      widget.onTimeChanged?.call(_movieTime);
      if (seconds >= end - 0.03) {
        if (_index + 1 < widget.clips.length) {
          await _showClip(_index + 1, 0);
        } else {
          setState(() {
            _stop();
            _movieTime = _timeline.totalSeconds;
          });
        }
      }
    } finally {
      _ticking = false;
    }
  }

  // ------------------------------------------------------------------------
  // Overlays (titles, credits, subtitles), timed in movie seconds.
  // ------------------------------------------------------------------------

  List<Widget> _overlays(BoxConstraints box) {
    final shortSide = box.maxWidth < box.maxHeight ? box.maxWidth : box.maxHeight;
    final widgets = <Widget>[];
    for (final title in widget.titles) {
      final into = _movieTime - title.startSeconds;
      if (into < 0 || into >= title.durationSeconds) continue;
      final color = Color(
        int.parse('FF${title.color.substring(1)}', radix: 16),
      );
      final scale = switch (title.size) {
        'small' => 0.045,
        'large' => 0.1,
        _ => 0.07,
      };
      final text = Text(
        title.text,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: color,
          fontSize: shortSide * (title.isCredits ? 0.045 : scale),
          fontWeight: FontWeight.bold,
          shadows: const [Shadow(blurRadius: 4)],
        ),
      );
      if (title.isCredits) {
        // Scroll up from below the frame, like the export.
        final progress = into / title.durationSeconds;
        widgets.add(
          Positioned(
            left: 8,
            right: 8,
            top: box.maxHeight * (1 - progress * 1.6),
            child: text,
          ),
        );
      } else {
        widgets.add(
          Align(
            alignment: switch (title.position) {
              'top' => const Alignment(0, -0.8),
              'bottom' => const Alignment(0, 0.8),
              _ => Alignment.center,
            },
            child: Padding(padding: const EdgeInsets.all(8), child: text),
          ),
        );
      }
    }
    for (final line in widget.subtitles) {
      if (_movieTime < line.startSeconds || _movieTime >= line.endSeconds) {
        continue;
      }
      widgets.add(
        Align(
          alignment: const Alignment(0, 0.92),
          child: Container(
            key: const Key('previewSubtitle'),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            color: Colors.black54,
            child: Text(
              line.text,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: shortSide * 0.05),
            ),
          ),
        ),
      );
      break;
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.clips.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Text('Add clips to the sequence to preview the movie.'),
      );
    }
    final preset = widget.preset ?? ExportPreset();
    final (frameWidth, frameHeight) = preset.frameSize;
    final total = _timeline.totalSeconds;
    final current = _current;
    // Readable on the editor's light theme and on a dark one.
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final player = AspectRatio(
      aspectRatio: frameWidth / frameHeight,
      child: ColoredBox(
        color: Colors.black,
        child: LayoutBuilder(
          builder: (context, box) => ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (current != null)
                  FittedBox(
                    fit: preset.fit == 'crop' ? BoxFit.cover : BoxFit.contain,
                    child: SizedBox(
                      width: current.video.size.width > 0
                          ? current.video.size.width
                          : 640,
                      height: current.video.size.height > 0
                          ? current.video.size.height
                          : 360,
                      child: current.video.view(),
                    ),
                  ),
                if (current != null)
                  ..._overlays(box)
                else if (!_preparing)
                  const Center(
                    child: Text(
                      'Press play to watch the sequence.',
                      style: TextStyle(color: Colors.white54),
                    ),
                  ),
                if (_preparing)
                  const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(),
                        SizedBox(height: 8),
                        Text(
                          'Preparing a small preview copy...',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return Focus(
      focusNode: _focusNode,
      onKeyEvent: _onKey,
      autofocus: false,
      child: GestureDetector(
        onTap: () => _focusNode.requestFocus(),
        child: Column(
      key: const Key('timelinePreview'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ConstrainedBox(
            // Phone-shaped previews stay a sensible height on a PC.
            constraints: const BoxConstraints(maxHeight: 360),
            child: Center(child: player),
          ),
        ),
        Row(
          children: [
            IconButton(
              key: const Key('previewPlay'),
              tooltip: _playing ? 'Pause preview' : 'Play preview',
              color: Theme.of(context).colorScheme.primary,
              icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
              onPressed: _playing ? _pause : () => unawaited(_play()),
            ),
            IconButton(
              key: const Key('previewRestart'),
              tooltip: 'Back to the start',
              color: Theme.of(context).colorScheme.primary,
              icon: const Icon(Icons.skip_previous),
              onPressed: () => unawaited(_seek(0)),
            ),
            Expanded(
              child: Slider(
                key: const Key('previewSeek'),
                value: _movieTime.clamp(0, total).toDouble(),
                max: total > 0 ? total : 1,
                onChanged: (value) => setState(() => _movieTime = value),
                onChangeEnd: (value) => unawaited(_seek(value)),
              ),
            ),
            Text(
              '${_clock(_movieTime)} / ${_clock(total)}',
              key: const Key('previewClock'),
            ),
          ],
        ),
        Text(
          'Clip ${_index + 1} of ${widget.clips.length}: '
          '${widget.clips[_index.clamp(0, widget.clips.length - 1)].filename}',
          key: const Key('previewClipLabel'),
          style: TextStyle(fontSize: 12, color: muted),
        ),
        if (_status != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _status!,
              key: const Key('previewStatus'),
              style: TextStyle(
                fontSize: 12,
                color: _statusIsError
                    ? Theme.of(context).colorScheme.error
                    : Theme.of(context).colorScheme.tertiary,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'Low-res preview: trims, speed, reverse, clip volume, titles, '
            'subtitles and music. Fades and transitions are only in the export.',
            style: TextStyle(fontSize: 11, color: muted),
          ),
        ),
      ],
        ),  // Column
      ),  // GestureDetector
    );  // Focus
  }
}
