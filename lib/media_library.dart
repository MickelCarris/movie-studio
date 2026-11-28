import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'api_config.dart';

import 'character_profile.dart';
import 'character_repository.dart';

import 'automatic_editing.dart';

import 'movie_brain_core.dart';
import 'movie_brain/editor_adapter.dart';
import 'movie_brain/export_adapter.dart';
import 'movie_brain/story_adapter.dart';
import 'movie_brain/character_adapter.dart';
import 'movie_brain/auto_edit_adapter.dart';
import 'movie_brain/brain_ai_client.dart';
import 'movie_brain/shotlist_adapter.dart';
import 'movie_brain/timeline_adapter.dart';
import 'movie_brain_session.dart';
import 'movie_brain/project_edit_adapter.dart';
import 'movie_brain/brain_hub.dart';
import 'editor/editor_panels.dart';
import 'editor/preview_player.dart';
import 'editor/project_model.dart';

class MediaLibraryScreen extends StatefulWidget {
  const MediaLibraryScreen({super.key, this.client, this.previewVideoFactory});

  static const int maxUploadBytes = 250_000_000;

  final http.Client? client;

  /// Video player for the live preview (tests pass a fake).
  final PreviewVideoFactory? previewVideoFactory;

  @override
  State<MediaLibraryScreen> createState() => _MediaLibraryScreenState();
}

class _MediaLibraryScreenState extends State<MediaLibraryScreen>
    implements MovieBrainHost {
  late final http.Client _client;
  late final bool _ownsClient;
  List<MediaAsset> _assets = [];
  bool _isLoading = true;
  bool _isUploading = false;
  String? _errorMessage;
  String? _successMessage;
  final List<_TimelineClip> _timeline = [];
  List<ExportJob> _exports = [];
  ExportJob? _activeExport;
  String? _exportError;
  String? _pollingExportId;
  int _nextTimelineId = 0;

  // Music, titles, export format, undo/redo and saved projects.
  List<AudioAsset> _audioAssets = [];
  bool _isUploadingAudio = false;
  MusicTrack? _music;
  final List<TitleOverlay> _titles = [];
  int _nextTitleId = 0;
  ExportPreset _exportPreset = ExportPreset();
  final EditHistory _history = EditHistory();
  bool _historySuspended = false;
  Map<String, dynamic>? _beforeTrimEdit;
  bool _trimEditRecorded = false;
  String? _projectId;
  String _projectName = 'Untitled project';
  bool _projectDirty = false;
  bool _projectBusy = false;

  // Offline subtitles (Whisper).
  final List<SubtitleLine> _subtitles = [];
  bool _burnSubtitles = true;
  String _subtitleLanguage = 'auto';
  bool _subtitlesBusy = false;
  String _subtitleStatus = '';
  bool _subtitleStatusIsError = false;

  // Movie Brain v1 state.
  final TextEditingController _movieBrainController = TextEditingController();

  MovieBrainOrchestrator? _orchestrator;

  // Movie Brain's visible state is shared with the panel on every screen.
  final MovieBrainHub _hub = MovieBrainHub.instance;
  MovieBrainPlan? get _pendingPlan => _hub.pendingPlan;
  set _pendingPlan(MovieBrainPlan? value) =>
      _hub.update(() => _hub.pendingPlan = value);
  String get _movieBrainStatus => _hub.status;
  set _movieBrainStatus(String value) => _hub.update(() => _hub.status = value);
  bool get _movieBrainStatusIsError => _hub.statusIsError;
  set _movieBrainStatusIsError(bool value) =>
      _hub.update(() => _hub.statusIsError = value);
  bool get _movieBrainIsExecuting => _hub.isExecuting;
  set _movieBrainIsExecuting(bool value) =>
      _hub.update(() => _hub.isExecuting = value);
  bool get _movieBrainIsThinking => _hub.isThinking;
  set _movieBrainIsThinking(bool value) =>
      _hub.update(() => _hub.isThinking = value);
  String? get _movieBrainNotice => _hub.notice;
  set _movieBrainNotice(String? value) =>
      _hub.update(() => _hub.notice = value);
  BrainProvider get _brainProvider => _hub.provider;
  set _brainProvider(BrainProvider value) =>
      _hub.update(() => _hub.provider = value);
  BrainAiStatus? get _brainAiStatus => _hub.aiStatus;
  set _brainAiStatus(BrainAiStatus? value) =>
      _hub.update(() => _hub.aiStatus = value);

  void _onHubChanged() {
    if (mounted) setState(() {});
  }

  @override
  Future<void> run(String text) async {
    _movieBrainController.text = text;
    await _runMovieBrain();
  }

  @override
  void confirm() => _confirmMovieBrainPlan();

  @override
  void cancel() => _cancelMovieBrainPlan();

  @override
  Future<void> refreshStatus() => _refreshBrainAiStatus();
  MovieBrainProjectContext _projectContext = const MovieBrainProjectContext();

  // Movie Brain AI state. The local AI (Ollama) is the default; Gemini is
  // used only when the user picks it.
  late final BrainAiClient _brainAi = BrainAiClient(_client);
  List<BrainShot> _shotList = const [];

  // Cloud Render (Kaggle) state.
  bool _renderBusy = false;
  String _renderStatus = '';
  bool _renderStatusIsError = false;

  /// Timeline clip ids in order at the moment the pending plan was made.
  /// Plan steps refer to positions in this snapshot, so earlier steps that
  /// remove or split clips can't make later steps hit the wrong clip.
  List<int> _planTimelineSnapshot = const [];

  late final CharacterRepository _characterRepository = CharacterRepository();

  // Automatic Cinematic Editing V1 state.
  final Set<String> _autoEditSelectedIds = {};
  final TextEditingController _autoEditTargetDurationController =
      TextEditingController(text: '30');
  EditingStyle _autoEditStyle = EditingStyle.cinematic;
  AutoEditPlan? _autoEditProposedPlan;
  bool _autoEditIsAnalyzing = false;
  String _autoEditStatus = '';
  bool _autoEditStatusIsError = false;

  @override
  void initState() {
    super.initState();
    _ownsClient = widget.client == null;
    _client = widget.client ?? http.Client();
    _hub.attach(this);
    _hub.addListener(_onHubChanged);
    unawaited(_loadAssets());
    unawaited(_loadExports());
    unawaited(_loadAudio());
    unawaited(_loadCharacterRepositoryCharacters());
    unawaited(_refreshBrainAiStatus());
    unawaited(_loadSavedProjectContext());
  }

  Future<void> _refreshBrainAiStatus() async {
    final status = await _brainAi.status();
    if (mounted) setState(() => _brainAiStatus = status);
  }

  Future<void> _loadSavedProjectContext() async {
    try {
      final saved = await movieBrainProjectStore().load();
      if (!mounted) return;
      setState(() {
        _projectContext = saved;
        _shotList = saved.shotList.map(BrainShot.fromJson).toList();
      });
    } on Object {
      // No saved project yet, or storage unavailable (e.g. in tests).
    }
  }

  Future<void> _saveProjectContext() async {
    try {
      await movieBrainProjectStore().save(_projectContext);
    } on Object {
      // Saving is best effort; the in-memory project still works.
    }
  }

  @override
  void dispose() {
    _hub.removeListener(_onHubChanged);
    _hub.detach(this);
    for (final clip in _timeline) {
      clip.dispose();
    }
    _movieBrainController.dispose();
    _autoEditTargetDurationController.dispose();
    if (_ownsClient) _client.close();
    super.dispose();
  }

  Future<void> _loadAssets({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      final response = await _client
          .get(ApiConfig.mediaCollectionUri)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw _MediaRequestException(_responseError(response));
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) {
        throw const FormatException('Unexpected media library response.');
      }
      final assets = decoded.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('Unexpected media item response.');
        }
        return MediaAsset.fromJson(item);
      }).toList();

      if (!mounted) return;
      setState(() {
        _assets = assets;
        _errorMessage = null;
      });
    } on _MediaRequestException catch (error) {
      _setError(error.message);
    } on http.ClientException {
      _setError(
        'Could not reach the media service. Check that the backend is running.',
      );
    } on TimeoutException {
      _setError(
        'The media service took too long to respond. Please try again.',
      );
    } on FormatException {
      _setError('The media service returned an unreadable response.');
    } finally {
      if (mounted && showLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadExports() async {
    try {
      final response = await _client
          .get(ApiConfig.exportCollectionUri)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw _MediaRequestException(_responseError(response));
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! List) {
        throw const FormatException('Unexpected export list response.');
      }
      final exports = decoded.map((item) {
        if (item is! Map<String, dynamic>) {
          throw const FormatException('Unexpected export item response.');
        }
        return ExportJob.fromJson(item);
      }).toList();

      if (!mounted) return;
      final active = exports.cast<ExportJob?>().firstWhere(
        (job) => job?.status == 'queued' || job?.status == 'processing',
        orElse: () => null,
      );
      setState(() {
        _exports = exports;
        if (_activeExport == null && active != null) {
          _activeExport = active;
        }
      });
      if (active != null && _pollingExportId != active.id) {
        unawaited(_pollExport(active.id));
      }
    } on _MediaRequestException catch (error) {
      _setExportError(error.message);
    } on http.ClientException {
      _setExportError(
        'Could not load previous exports from the media service.',
      );
    } on TimeoutException {
      _setExportError('Loading previous exports timed out. Please refresh.');
    } on FormatException {
      _setExportError('The media service returned an unreadable export list.');
    }
  }

  void _addToTimeline(MediaAsset asset) {
    if (_timeline.any((clip) => clip.asset.id == asset.id)) {
      setState(
        () => _successMessage = '${asset.filename} is already in the sequence.',
      );
      return;
    }
    setState(() {
      _recordHistory();
      _timeline.add(_TimelineClip(id: _nextTimelineId++, asset: asset));
      _successMessage = '${asset.filename} added to the edit sequence.';
    });
  }

  void _removeFromTimeline(_TimelineClip clip) {
    setState(() {
      _recordHistory();
      _timeline.removeWhere((item) => item.id == clip.id);
      clip.dispose();
    });
  }

  void _reorderTimeline(int oldIndex, int newIndex) {
    setState(() {
      _recordHistory();
      final clip = _timeline.removeAt(oldIndex);
      _timeline.insert(newIndex, clip);
    });
  }

  bool _isValidTrim(_TimelineClip clip) {
    final start = double.tryParse(clip.startController.text);
    final end = double.tryParse(clip.endController.text);
    return start != null &&
        end != null &&
        start.isFinite &&
        end.isFinite &&
        start >= 0 &&
        end > start &&
        end <= clip.asset.durationSeconds;
  }

  void _setExportError(String message) {
    if (mounted) {
      setState(() => _exportError = _errorMessage == message ? null : message);
    }
  }

  Future<void> _startExport() async {
    if (_activeExport?.status == 'queued' ||
        _activeExport?.status == 'processing') {
      return;
    }
    if (_timeline.isEmpty) {
      _setExportError('Add at least one clip to the edit sequence.');
      return;
    }
    if (_timeline.any((clip) => !_isValidTrim(clip))) {
      _setExportError(
        'Correct the start and end trim values before exporting.',
      );
      return;
    }

    setState(() {
      _exportError = null;
      _successMessage = null;
    });
    try {
      final response = await _client
          .post(
            ApiConfig.exportCollectionUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(_exportRequestBody()),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 202) {
        throw _MediaRequestException(_responseError(response));
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Unexpected export job response.');
      }
      final job = ExportJob.fromJson(decoded);
      if (!mounted) return;
      setState(() {
        _activeExport = job;
      });
      unawaited(_pollExport(job.id));
    } on _MediaRequestException catch (error) {
      _setExportError(error.message);
    } on http.ClientException {
      _setExportError(
        'Could not start the export. Check that the backend is running.',
      );
    } on TimeoutException {
      _setExportError('The export request timed out. Please try again.');
    } on FormatException {
      _setExportError(
        'The media service returned an unreadable export response.',
      );
    }
  }

  Future<void> _pollExport(String jobId) async {
    if (_pollingExportId == jobId) return;
    _pollingExportId = jobId;
    final deadline = DateTime.now().add(const Duration(minutes: 21));

    try {
      while (mounted && DateTime.now().isBefore(deadline)) {
        final response = await _client
            .get(ApiConfig.exportStatusUri(jobId))
            .timeout(const Duration(seconds: 30));
        if (response.statusCode != 200) {
          throw _MediaRequestException(_responseError(response));
        }
        final decoded = jsonDecode(response.body);
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('Unexpected export status response.');
        }
        final job = ExportJob.fromJson(decoded);
        if (!mounted) return;
        setState(() {
          _activeExport = job;
          _exports = [job, ..._exports.where((item) => item.id != job.id)];
          _exportError = null;
        });

        if (job.status == 'completed') {
          setState(() {
            _successMessage = 'MP4 export is ready to download.';
          });
          return;
        }
        if (job.status == 'failed') {
          _setExportError(
            job.errorMessage ?? 'The export failed. Please try again.',
          );
          return;
        }
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      if (mounted) {
        _setExportError(
          'Export is still running. Refresh the editor to check its status.',
        );
      }
    } on _MediaRequestException catch (error) {
      _setExportError(error.message);
    } on http.ClientException {
      _setExportError('Lost connection while checking export progress.');
    } on TimeoutException {
      _setExportError('Checking export progress timed out. Please refresh.');
    } on FormatException {
      _setExportError(
        'The media service returned an unreadable export status.',
      );
    } finally {
      if (_pollingExportId == jobId) _pollingExportId = null;
    }
  }

  Future<void> _downloadExport(ExportJob job) async {
    try {
      final opened = await launchUrl(
        ApiConfig.exportDownloadUri(job.id),
        mode: LaunchMode.externalApplication,
      );
      if (opened) return;
      _setExportError('Could not open the MP4 download in your browser.');
    } on PlatformException {
      _setExportError('Could not open the MP4 download in your browser.');
    }
  }

  // --------------------------------------------------------------------------
  // Project state: snapshot / restore, undo / redo
  // --------------------------------------------------------------------------

  double _clipStart(_TimelineClip clip) =>
      double.tryParse(clip.startController.text) ?? 0;

  double _clipEnd(_TimelineClip clip) =>
      double.tryParse(clip.endController.text) ?? clip.asset.durationSeconds;

  /// The sequence as the live preview plays it (clips with valid trims).
  List<PreviewClip> get _previewClips => [
    for (final clip in _timeline)
      if (_isValidTrim(clip))
        PreviewClip(
          assetId: clip.asset.id,
          filename: clip.asset.filename,
          startSeconds: _clipStart(clip),
          endSeconds: _clipEnd(clip),
          sourceSeconds: clip.asset.durationSeconds,
          speed: clip.effects.speed,
          reversed: clip.effects.reversed,
          volume: clip.effects.muted ? 0 : clip.effects.volumePercent / 100,
        ),
  ];

  /// Ask the backend for a video's low-res preview copy (made once).
  Future<Uri> _loadPreviewProxy(String assetId, {required bool reversed}) async {
    try {
      final response = await _client
          .post(
            ApiConfig.resolve(
              '/media/$assetId/proxy${reversed ? '?reverse=true' : ''}',
            ),
          )
          .timeout(const Duration(minutes: 10));
      if (response.statusCode != 200) {
        throw PreviewUnavailable(_responseError(response));
      }
      final url = (jsonDecode(response.body) as Map<String, dynamic>)['url'];
      if (url is! String) {
        throw const PreviewUnavailable('The backend sent no preview address.');
      }
      return ApiConfig.resolve(url);
    } on http.ClientException {
      throw const PreviewUnavailable(
        'Could not reach the backend for the preview.',
      );
    } on TimeoutException {
      throw const PreviewUnavailable('Making the preview copy took too long.');
    } on FormatException {
      throw const PreviewUnavailable('The backend sent an unreadable reply.');
    }
  }

  /// Seconds a clip lasts in the finished movie (trim, then speed).
  double _clipMovieSeconds(_TimelineClip clip) => clip.effects.movieSeconds(
    (_clipEnd(clip) - _clipStart(clip)).clamp(0, double.infinity).toDouble(),
  );

  /// Length of the finished movie: all trims and speeds, minus crossfade
  /// overlaps (same rule as backend/studio.py).
  double get _movieSeconds {
    var total = 0.0;
    for (var i = 0; i < _timeline.length; i++) {
      final clip = _timeline[i];
      final length = _clipMovieSeconds(clip);
      total += length;
      if (i < _timeline.length - 1 &&
          clip.effects.transition == ClipTransition.crossfade) {
        final next = _timeline[i + 1];
        final shortest = [
          length,
          _clipMovieSeconds(next),
        ].reduce((a, b) => a < b ? a : b);
        total -= [
          clip.effects.transitionSeconds,
          shortest * 0.45,
        ].reduce((a, b) => a < b ? a : b).clamp(0, double.infinity);
      }
    }
    return total;
  }

  /// Everything the user edits, as plain JSON (for undo and project files).
  Map<String, dynamic> _snapshot() => {
    'timeline': [
      for (final clip in _timeline)
        {
          'id': clip.id,
          'asset_id': clip.asset.id,
          'filename': clip.asset.filename,
          'start': clip.startController.text,
          'end': clip.endController.text,
          'effects': clip.effects.toJson(),
        },
    ],
    'music': _music?.toJson(),
    'titles': [for (final title in _titles) title.toJson()],
    'export': _exportPreset.toJson(),
    'subtitles': [for (final line in _subtitles) line.toJson()],
    'burn_subtitles': _burnSubtitles,
  };

  /// Rebuild the editor from a snapshot. Returns file names of clips whose
  /// videos are no longer in the media library (they are left out).
  List<String> _restore(Map<String, dynamic> snapshot) {
    final missing = <String>[];
    for (final clip in _timeline) {
      clip.dispose();
    }
    _timeline.clear();
    final entries = snapshot['timeline'];
    var maxId = _nextTimelineId - 1;
    if (entries is List) {
      for (final entry in entries.whereType<Map<String, dynamic>>()) {
        final assetId = entry['asset_id'];
        final asset = _assets.cast<MediaAsset?>().firstWhere(
          (a) => a?.id == assetId,
          orElse: () => null,
        );
        if (asset == null) {
          missing.add('${entry['filename'] ?? assetId}');
          continue;
        }
        final rawId = entry['id'];
        final id = rawId is int && !_timeline.any((c) => c.id == rawId)
            ? rawId
            : ++maxId;
        if (id > maxId) maxId = id;
        final effects = entry['effects'];
        final clip = _TimelineClip(
          id: id,
          asset: asset,
          effects: effects is Map<String, dynamic>
              ? ClipEffects.fromJson(effects)
              : ClipEffects(),
        );
        final start = entry['start'];
        final end = entry['end'];
        if (start != null) clip.startController.text = '$start';
        if (end != null) clip.endController.text = '$end';
        _timeline.add(clip);
      }
    }
    _nextTimelineId = maxId + 1;

    _music = MusicTrack.fromJson(snapshot['music']);
    _titles.clear();
    final titles = snapshot['titles'];
    if (titles is List) {
      for (final raw in titles) {
        final title = TitleOverlay.fromJson(raw, _nextTitleId);
        if (title == null) continue;
        _titles.add(title);
        if (title.id >= _nextTitleId) _nextTitleId = title.id + 1;
      }
    }
    _exportPreset = ExportPreset.fromJson(snapshot['export']);
    _subtitles
      ..clear()
      ..addAll([
        for (final raw in (snapshot['subtitles'] as List?) ?? const [])
          ?SubtitleLine.fromJson(raw),
      ]);
    _burnSubtitles = snapshot['burn_subtitles'] != false;
    return missing;
  }

  /// Save the current state for undo. Call *before* changing anything.
  void _recordHistory() {
    _projectDirty = true;
    if (_historySuspended) return;
    _history.record(_snapshot());
    _beforeTrimEdit = null;
    _trimEditRecorded = false;
  }

  /// Apply a change as one undo step.
  void _edit(VoidCallback change) {
    setState(() {
      _recordHistory();
      change();
    });
  }

  EditActions get _editActions => EditActions(
    commit: _edit,
    begin: () => setState(_recordHistory),
    live: (change) => setState(() {
      change();
      _projectDirty = true;
    }),
  );

  /// A trim field got focus: remember the state before typing starts.
  void _beginTrimEdit() {
    _beforeTrimEdit = _snapshot();
    _trimEditRecorded = false;
  }

  /// Typing in a trim field: the whole edit of that field is one undo step.
  void _onTrimChanged() {
    setState(() {
      final before = _beforeTrimEdit;
      if (!_trimEditRecorded && before != null && !_historySuspended) {
        _history.record(before);
        _trimEditRecorded = true;
      }
      _projectDirty = true;
    });
  }

  String? _undo() {
    final previous = _history.undo(_snapshot());
    if (previous == null) return 'There is nothing to undo.';
    setState(() {
      final missing = _restore(previous);
      _projectDirty = true;
      _successMessage = missing.isEmpty
          ? 'Undone.'
          : 'Undone. Left out clips no longer in the library: ${missing.join(', ')}.';
    });
    return null;
  }

  String? _redo() {
    final next = _history.redo(_snapshot());
    if (next == null) return 'There is nothing to redo.';
    setState(() {
      final missing = _restore(next);
      _projectDirty = true;
      _successMessage = missing.isEmpty
          ? 'Redone.'
          : 'Redone. Left out clips no longer in the library: ${missing.join(', ')}.';
    });
    return null;
  }

  void _undoFromUi() {
    final error = _undo();
    if (error != null) setState(() => _successMessage = error);
  }

  void _redoFromUi() {
    final error = _redo();
    if (error != null) setState(() => _successMessage = error);
  }

  /// The export request: trims plus effects, music, titles and the preset.
  Map<String, dynamic> _exportRequestBody() => {
    'clips': [
      for (final clip in _timeline)
        {
          'asset_id': clip.asset.id,
          'start_seconds': double.parse(clip.startController.text),
          'end_seconds': double.parse(clip.endController.text),
          ...clip.effects.toJson(),
        },
    ],
    'music': ?_music?.toExportJson(),
    'titles': [for (final title in _titles) title.toExportJson()],
    'settings': _exportPreset.toJson(),
    'subtitles': [
      if (_burnSubtitles)
        for (final line in _subtitles) line.toJson(),
    ],
  };

  // --------------------------------------------------------------------------
  // Movie Brain project edits (music, volume, fades, titles, transitions,
  // export format, undo/redo). Returns null on success or an error message.
  // --------------------------------------------------------------------------

  FutureOr<String?> _applyProjectEdit(String op, Map<String, dynamic> a) {
    double? number(String key) => (a[key] as num?)?.toDouble();
    String? text(String key) {
      final value = a[key];
      return value is String && value.trim().isNotEmpty ? value.trim() : null;
    }

    _TimelineClip? clipAt(Object? position) {
      if (position is! num) return null;
      final index = _currentIndexForPlanIndex(position.toInt() - 1);
      return index < 0 ? null : _timeline[index];
    }

    final target = text('target') ?? (a['clip'] == null ? 'movie' : 'clip');
    switch (op) {
      case 'undo':
        return _undo();
      case 'redo':
        return _redo();
      case 'set_volume':
        final volume = clampDouble(number('volume_percent') ?? 100, 0, 200);
        if (target == 'music') {
          final music = _music;
          if (music == null) return 'There is no music in the movie yet.';
          _edit(() => music.volumePercent = volume);
          return null;
        }
        final clips = target == 'clip' ? [clipAt(a['clip'])] : _timeline;
        if (clips.isEmpty || clips.contains(null)) {
          return 'That clip is no longer in the sequence.';
        }
        _edit(() {
          for (final clip in clips.whereType<_TimelineClip>()) {
            clip.effects.muted = volume == 0;
            if (volume > 0) clip.effects.volumePercent = volume;
          }
        });
        return null;
      case 'add_music':
        final name = (text('music') ?? '').toLowerCase();
        final audio =
            _audioAssets.cast<AudioAsset?>().firstWhere(
              (x) => x!.filename.toLowerCase() == name,
              orElse: () => null,
            ) ??
            (_audioAssets.length == 1 ? _audioAssets.first : null);
        if (audio == null) {
          return "I can't find the music file '${text('music')}'. Import it first.";
        }
        _edit(() {
          _music = MusicTrack(
            audioId: audio.id,
            filename: audio.filename,
            audioDurationSeconds: audio.durationSeconds,
            startSeconds: number('start') ?? 0,
            endSeconds: number('end'),
            volumePercent: clampDouble(number('volume_percent') ?? 40, 0, 200),
          );
        });
        return null;
      case 'fade':
        final direction = text('direction') ?? 'out';
        final seconds = clampDouble(number('seconds') ?? 2, 0.1, 10);
        final fadeIn = direction == 'in' || direction == 'both';
        final fadeOut = direction == 'out' || direction == 'both';
        if (target == 'music') {
          final music = _music;
          if (music == null) return 'There is no music in the movie yet.';
          _edit(() {
            if (fadeIn) music.fadeInSeconds = seconds;
            if (fadeOut) music.fadeOutSeconds = seconds;
          });
          return null;
        }
        if (_timeline.isEmpty) return 'The sequence is empty.';
        if (target == 'clip') {
          final clip = clipAt(a['clip']);
          if (clip == null) return 'That clip is no longer in the sequence.';
          _edit(() {
            if (fadeIn) clip.effects.fadeInSeconds = seconds;
            if (fadeOut) clip.effects.fadeOutSeconds = seconds;
          });
          return null;
        }
        // The whole movie: first clip fades in, last clip (and the music)
        // fade out.
        _edit(() {
          if (fadeIn) _timeline.first.effects.fadeInSeconds = seconds;
          if (fadeOut) {
            _timeline.last.effects.fadeOutSeconds = seconds;
            final music = _music;
            if (music != null && music.fadeOutSeconds < seconds) {
              music.fadeOutSeconds = seconds;
            }
          }
        });
        return null;
      case 'add_title':
      case 'add_credits':
        final words = text('text');
        if (words == null) return 'The title has no text.';
        final length = _movieSeconds;
        if (length <= 0) return 'Add clips to the sequence first.';
        final credits = op == 'add_credits';
        final duration = clampDouble(
          number('duration_seconds') ?? (credits ? 8 : 3),
          0.5,
          length,
        );
        final start = number('at') ?? (credits ? length - duration : 0);
        if (start < 0 || start >= length) {
          return 'The movie is ${length.toStringAsFixed(1)} seconds long, so a '
              'title cannot start at ${start.toStringAsFixed(1)} seconds.';
        }
        _edit(() {
          _titles.add(
            TitleOverlay(
              id: _nextTitleId++,
              text: words,
              startSeconds: start,
              durationSeconds: duration,
              position: text('screen_position') ?? 'center',
              size: text('size') ?? 'medium',
              color: text('color') ?? '#FFFFFF',
              kind: credits ? 'credits' : 'title',
            ),
          );
        });
        return null;
      case 'add_transition':
        if (_timeline.length < 2) return 'Transitions need at least two clips.';
        final style = ClipTransitionWire.parse(text('style') ?? 'crossfade');
        final seconds = clampDouble(number('seconds') ?? 1, 0.1, 3);
        final List<_TimelineClip> clips;
        if (a['clip'] == null) {
          clips = _timeline.sublist(0, _timeline.length - 1);
        } else {
          final clip = clipAt(a['clip']);
          if (clip == null || clip == _timeline.last) {
            return 'There is no clip after that one to transition into.';
          }
          clips = [clip];
        }
        _edit(() {
          for (final clip in clips) {
            clip.effects.transition = style;
            clip.effects.transitionSeconds = seconds;
          }
        });
        return null;
      case 'set_speed':
        if (_timeline.isEmpty) return 'The sequence is empty.';
        final speed = number('speed');
        final reverse = a['reverse'];
        if (speed == null && reverse is! bool) {
          return 'Say how fast (for example half speed) or "backwards".';
        }
        if (speed != null && (speed < minClipSpeed || speed > maxClipSpeed)) {
          return 'Speed must be between ${minClipSpeed}x and ${maxClipSpeed}x.';
        }
        final List<_TimelineClip> clips;
        if (a['clip'] == null) {
          clips = List.of(_timeline);
        } else {
          final clip = clipAt(a['clip']);
          if (clip == null) return 'That clip is no longer in the sequence.';
          clips = [clip];
        }
        if (reverse == true) {
          for (final clip in clips) {
            final length = _clipEnd(clip) - _clipStart(clip);
            if (length > maxReverseSeconds + 0.01) {
              return '${clip.asset.filename} is ${length.toStringAsFixed(1)} s '
                  'long; reversed clips can be up to '
                  '${maxReverseSeconds.toStringAsFixed(0)} s. Trim it first.';
            }
          }
        }
        _edit(() {
          for (final clip in clips) {
            if (speed != null) clip.effects.speed = speed;
            if (reverse is bool) clip.effects.reversed = reverse;
          }
        });
        return null;
      case 'make_subtitles':
        return _brainMakeSubtitles(text('language') ?? 'auto');
      case 'set_export':
        _edit(() {
          _exportPreset = ExportPreset(
            resolution: text('resolution') ?? _exportPreset.resolution,
            aspect: text('aspect') ?? _exportPreset.aspect,
            fit: text('fit') ?? _exportPreset.fit,
          );
        });
        return null;
    }
    return "Movie Brain can't do '$op' yet. Nothing was changed.";
  }

  // --------------------------------------------------------------------------
  // Music library
  // --------------------------------------------------------------------------

  Future<void> _loadAudio() async {
    try {
      final response = await _client
          .get(ApiConfig.audioCollectionUri)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) return;
      final decoded = jsonDecode(response.body);
      if (decoded is! List) return;
      final audio = decoded
          .whereType<Map<String, dynamic>>()
          .map(AudioAsset.fromJson)
          .toList();
      if (mounted) setState(() => _audioAssets = audio);
    } on Object {
      // The music list is optional; the editor works without it.
    }
  }

  Future<void> _pickAndUploadAudio() async {
    if (_isUploadingAudio) return;
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const [
          'mp3',
          'wav',
          'm4a',
          'aac',
          'ogg',
          'flac',
          'opus',
        ],
      );
      if (result.isEmpty) return;
      final file = result.single;
      final size = await file.length();
      if (size == null || size == 0) {
        _setError('The selected music file is empty or could not be read.');
        return;
      }
      if (size > MediaLibraryScreen.maxUploadBytes) {
        _setError('Choose a music file smaller than 250 MB.');
        return;
      }
      setState(() {
        _isUploadingAudio = true;
        _errorMessage = null;
      });
      final request =
          http.MultipartRequest('POST', ApiConfig.audioCollectionUri)
            ..files.add(
              http.MultipartFile(
                'file',
                file.readAsByteStream(),
                size,
                filename: file.name,
              ),
            );
      final streamed = await _client
          .send(request)
          .timeout(const Duration(minutes: 5));
      final response = await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 201) {
        throw _MediaRequestException(_responseError(response));
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Unexpected music upload response.');
      }
      final audio = AudioAsset.fromJson(decoded);
      if (!mounted) return;
      setState(
        () => _successMessage =
            '${audio.filename} was added to the music library.',
      );
      await _loadAudio();
    } on _MediaRequestException catch (error) {
      _setError(error.message);
    } on PlatformException {
      _setError('The music file could not be selected.');
    } on http.ClientException {
      _setError(
        'Could not reach the media service. Check that the backend is running.',
      );
    } on TimeoutException {
      _setError('The music upload took too long.');
    } on FormatException {
      _setError('The media service returned an unreadable response.');
    } finally {
      if (mounted) setState(() => _isUploadingAudio = false);
    }
  }

  void _useMusic(AudioAsset audio) {
    _edit(() {
      _music = MusicTrack(
        audioId: audio.id,
        filename: audio.filename,
        audioDurationSeconds: audio.durationSeconds,
      );
    });
  }

  // --------------------------------------------------------------------------
  // Subtitles (offline Whisper)
  // --------------------------------------------------------------------------

  void _setSubtitleStatus(String message, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _subtitleStatus = message;
      _subtitleStatusIsError = isError;
    });
  }

  Future<void> _generateSubtitles() async {
    if (_subtitlesBusy || _timeline.isEmpty) return;
    if (_timeline.any((clip) => !_isValidTrim(clip))) {
      _setSubtitleStatus('Correct the trim values first.', isError: true);
      return;
    }
    setState(() {
      _subtitlesBusy = true;
      _subtitleStatus = '';
    });
    try {
      final response = await _client
          .post(
            ApiConfig.subtitlesTranscribeUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'clips': _exportRequestBody()['clips'],
              'language': _subtitleLanguage,
            }),
          )
          .timeout(const Duration(minutes: 31));
      if (response.statusCode != 200) {
        throw _MediaRequestException(_responseError(response));
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> || decoded['cues'] is! List) {
        throw const FormatException('Unexpected subtitles response.');
      }
      final lines = [
        for (final raw in decoded['cues'] as List) ?SubtitleLine.fromJson(raw),
      ];
      if (!mounted) return;
      _edit(() {
        _subtitles
          ..clear()
          ..addAll(lines);
      });
      _setSubtitleStatus(
        lines.isEmpty
            ? 'Whisper heard no speech in this movie.'
            : 'Made ${lines.length} subtitle line(s) in ${decoded['seconds_taken']} s. '
                  'Check them, then export or download the .srt.',
        isError: lines.isEmpty,
      );
    } on _MediaRequestException catch (error) {
      _setSubtitleStatus(error.message, isError: true);
    } on http.ClientException {
      _setSubtitleStatus('Could not reach the backend.', isError: true);
    } on TimeoutException {
      _setSubtitleStatus('Making subtitles took too long.', isError: true);
    } on FormatException {
      _setSubtitleStatus(
        'The backend returned an unreadable reply.',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _subtitlesBusy = false);
    }
  }

  /// Movie Brain's "make subtitles": the same offline Whisper run as the
  /// Make subtitles button. Success only when Whisper returned lines.
  Future<String?> _brainMakeSubtitles(String language) async {
    if (_timeline.isEmpty) return 'Add clips to the sequence first.';
    if (_subtitlesBusy) return 'Subtitles are already being made.';
    final code = subtitleLanguages.containsKey(language) ? language : 'auto';
    setState(() => _subtitleLanguage = code);
    await _generateSubtitles();
    if (!mounted) return 'The editor was closed.';
    if (_subtitleStatusIsError || _subtitleStatus.isEmpty) {
      return _subtitleStatus.isEmpty
          ? 'Subtitles could not be made.'
          : _subtitleStatus;
    }
    return null;
  }

  Future<void> _downloadSrt() async {
    try {
      final response = await _client
          .post(
            ApiConfig.subtitlesSrtUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'cues': [for (final line in _subtitles) line.toJson()],
            }),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 201) {
        throw _MediaRequestException(_responseError(response));
      }
      final url =
          (jsonDecode(response.body) as Map<String, dynamic>)['download_url'];
      if (url is! String) throw const FormatException('No download link.');
      final opened = await launchUrl(
        ApiConfig.resolve(url),
        mode: LaunchMode.externalApplication,
      );
      _setSubtitleStatus(
        opened
            ? 'Subtitle file (.srt) downloaded.'
            : 'The .srt file could not be opened.',
        isError: !opened,
      );
    } on _MediaRequestException catch (error) {
      _setSubtitleStatus(error.message, isError: true);
    } on PlatformException {
      _setSubtitleStatus('The .srt file could not be opened.', isError: true);
    } on http.ClientException {
      _setSubtitleStatus('Could not reach the backend.', isError: true);
    } on TimeoutException {
      _setSubtitleStatus('Saving the .srt timed out.', isError: true);
    } on FormatException {
      _setSubtitleStatus(
        'The backend returned an unreadable reply.',
        isError: true,
      );
    }
  }

  void _addSubtitleLine() {
    final last = _subtitles.isEmpty
        ? 0.0
        : _subtitles.map((l) => l.endSeconds).reduce((a, b) => a > b ? a : b);
    final start = last < _movieSeconds ? last : 0.0;
    _edit(
      () => _subtitles.add(
        SubtitleLine(
          startSeconds: start,
          endSeconds: start + 2,
          text: 'New line',
        ),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Titles
  // --------------------------------------------------------------------------

  Future<void> _addTitleFromUi(String kind) async {
    final length = _movieSeconds;
    if (length <= 0) return;
    final credits = kind == 'credits';
    final duration = credits
        ? (length < 8 ? length : 8.0)
        : (length < 3 ? length : 3.0);
    final result = await showTitleEditor(
      context,
      movieSeconds: length,
      initial: TitleOverlay(
        id: _nextTitleId,
        text: '',
        startSeconds: credits ? length - duration : 0,
        durationSeconds: duration,
        kind: kind,
      ),
    );
    if (result == null || !mounted) return;
    _edit(() {
      _titles.add(result);
      _nextTitleId = result.id + 1;
    });
  }

  Future<void> _editTitleFromUi(TitleOverlay title) async {
    final result = await showTitleEditor(
      context,
      initial: title,
      movieSeconds: _movieSeconds,
    );
    if (result == null || !mounted) return;
    _edit(() {
      final index = _titles.indexWhere((t) => t.id == title.id);
      if (index >= 0) _titles[index] = result;
    });
  }

  // --------------------------------------------------------------------------
  // Saved projects (JSON files on D: through the backend)
  // --------------------------------------------------------------------------

  Future<String?> _askProjectName(String initial) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save project'),
        content: TextField(
          key: const Key('projectNameField'),
          controller: controller,
          autofocus: true,
          maxLength: 120,
          decoration: const InputDecoration(labelText: 'Project name'),
          onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirmProjectName'),
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _saveProject({bool saveAs = false}) async {
    if (_projectBusy) return;
    var name = _projectName;
    if (_projectId == null || saveAs) {
      final chosen = await _askProjectName(_projectName);
      if (chosen == null || chosen.trim().isEmpty || !mounted) return;
      name = chosen.trim();
    }
    setState(() => _projectBusy = true);
    try {
      final body = jsonEncode({
        'name': name,
        'project': {
          ..._snapshot(),
          'story': _projectContext.currentStory,
          'shot_list': _projectContext.shotList,
        },
      });
      final existing = saveAs ? null : _projectId;
      final response =
          await (existing == null
                  ? _client.post(
                      ApiConfig.projectCollectionUri,
                      headers: const {'Content-Type': 'application/json'},
                      body: body,
                    )
                  : _client.put(
                      ApiConfig.projectUri(existing),
                      headers: const {'Content-Type': 'application/json'},
                      body: body,
                    ))
              .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200 && response.statusCode != 201) {
        throw _MediaRequestException(_responseError(response));
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic> || decoded['id'] is! String) {
        throw const FormatException('Unexpected save response.');
      }
      if (!mounted) return;
      setState(() {
        _projectId = decoded['id'] as String;
        _projectName = name;
        _projectDirty = false;
        _successMessage = 'Project "$name" saved.';
      });
    } on _MediaRequestException catch (error) {
      _setError('Could not save the project: ${error.message}');
    } on http.ClientException {
      _setError(
        'Could not save the project. Check that the backend is running.',
      );
    } on TimeoutException {
      _setError('Saving the project timed out.');
    } on FormatException {
      _setError('The backend returned an unreadable reply while saving.');
    } finally {
      if (mounted) setState(() => _projectBusy = false);
    }
  }

  Future<bool> _confirmDiscardChanges() async {
    if (!_projectDirty) return true;
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unsaved changes'),
        content: const Text(
          'Your current project has unsaved changes. Continue without saving?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('discardChanges'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    return answer == true;
  }

  Future<void> _openProject() async {
    if (_projectBusy) return;
    setState(() => _projectBusy = true);
    try {
      final response = await _client
          .get(ApiConfig.projectCollectionUri)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw _MediaRequestException(_responseError(response));
      }
      final decoded = jsonDecode(response.body);
      final projects = decoded is List
          ? decoded.whereType<Map<String, dynamic>>().toList()
          : [];
      if (!mounted) return;
      setState(() => _projectBusy = false);
      if (projects.isEmpty) {
        setState(
          () => _successMessage = 'No saved projects yet. Use Save first.',
        );
        return;
      }
      final chosen = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Open project'),
          children: [
            for (final project in projects)
              SimpleDialogOption(
                key: ValueKey('openProject-${project['id']}'),
                onPressed: () =>
                    Navigator.of(context).pop(project['id'] as String?),
                child: ListTile(
                  title: Text('${project['name']}'),
                  subtitle: Text(
                    '${project['clip_count']} clip(s) · saved '
                    '${'${project['updated_at']}'.replaceFirst('T', ' ').split('.').first}',
                  ),
                ),
              ),
          ],
        ),
      );
      if (chosen == null || !mounted) return;
      if (!await _confirmDiscardChanges() || !mounted) return;
      setState(() => _projectBusy = true);
      final opened = await _client
          .get(ApiConfig.projectUri(chosen))
          .timeout(const Duration(seconds: 30));
      if (opened.statusCode != 200) {
        throw _MediaRequestException(_responseError(opened));
      }
      final data = jsonDecode(opened.body);
      if (data is! Map<String, dynamic> ||
          data['project'] is! Map<String, dynamic>) {
        throw const FormatException('Unexpected project file.');
      }
      await _loadAssets(showLoading: false);
      await _loadAudio();
      if (!mounted) return;
      final project = data['project'] as Map<String, dynamic>;
      setState(() {
        final missing = _restore(project);
        _history.clear();
        _projectId = chosen;
        _projectName = '${data['name'] ?? 'Untitled project'}';
        _projectDirty = false;
        final story = project['story'];
        final shots = project['shot_list'];
        if (story is String || shots is List) {
          _projectContext = _projectContext.copyWith(
            currentStory: story is String ? story : null,
            shotList: shots is List
                ? shots.whereType<Map<String, dynamic>>().toList()
                : null,
          );
          _shotList = _projectContext.shotList.map(BrainShot.fromJson).toList();
        }
        _successMessage = missing.isEmpty
            ? 'Opened "$_projectName".'
            : 'Opened "$_projectName". These clips are no longer in the media '
                  'library and were left out: ${missing.join(', ')}.';
      });
    } on _MediaRequestException catch (error) {
      _setError('Could not open the project: ${error.message}');
    } on http.ClientException {
      _setError('Could not open projects. Check that the backend is running.');
    } on TimeoutException {
      _setError('Opening the project timed out.');
    } on FormatException {
      _setError('That project file could not be read.');
    } finally {
      if (mounted) setState(() => _projectBusy = false);
    }
  }

  Future<void> _newProject() async {
    if (!await _confirmDiscardChanges() || !mounted) return;
    setState(() {
      _restore(const {});
      _history.clear();
      _projectId = null;
      _projectName = 'Untitled project';
      _projectDirty = false;
      _successMessage =
          'Started a new project. Your media library is unchanged.';
    });
  }

  // --------------------------------------------------------------------------
  // Public API for Movie Brain central orchestration adapters
  // --------------------------------------------------------------------------

  /// Resolve a clip reference (filename or ordinal:N) to a media asset.
  Future<MediaAsset?> resolveMediaAsset(String reference) async {
    return _resolveMovieBrainAsset(reference);
  }

  /// Add a media asset to the timeline sequence.
  void addMediaAssetToTimeline(MediaAsset asset) {
    _addToTimeline(asset);
  }

  /// Set trim values on a timeline clip by its 0-based index.
  void setTimelineClipTrim(
    int planIndex,
    double startSeconds,
    double endSeconds,
  ) {
    final index = _currentIndexForPlanIndex(planIndex);
    if (index < 0 || index >= _timeline.length) return;
    final clip = _timeline[index];
    _recordHistory();
    clip.startController.text = startSeconds.toStringAsFixed(2);
    clip.endController.text = endSeconds.toStringAsFixed(2);
    setState(() {});
  }

  /// Start an export of the current timeline sequence.
  Future<void> performExport() async {
    await _startExport();
  }

  /// Current library assets (read-only for orchestration context).
  List<MediaAsset> get assets => _assets;

  /// Current timeline clips (read-only for orchestration context).
  List<_TimelineClip> get timeline => _timeline;

  // --------------------------------------------------------------------------
  // Movie Brain v1
  // --------------------------------------------------------------------------

  void _ensureOrchestrator() {
    if (_orchestrator != null) return;
    _orchestrator = MovieBrainOrchestrator()
      ..registerAdapter(
        EditorAdapter(
          client: _client,
          resolveAsset: resolveMediaAsset,
          addToTimeline: addMediaAssetToTimeline,
          setClipTrim: setTimelineClipTrim,
          startExport: performExport,
        ),
      )
      ..registerAdapter(
        StoryAdapter(
          client: _client,
          onStoryGenerated: _onStoryGenerated,
          timeoutSeconds: ApiConfig.storyWriterTimeout.inSeconds,
          provider: () => _brainProvider.wireName,
        ),
      )
      ..registerAdapter(
        CharacterAdapter(
          repository: _characterRepository,
          onCharacterCreated: _onCharacterCreated,
        ),
      )
      ..registerAdapter(
        ExportAdapter(
          client: _client,
          startExport: performExport,
          isTimelineEmpty: () => _timeline.isEmpty,
        ),
      )
      ..registerAdapter(
        TimelineAdapter(
          timelineLength: () => _planTimelineSnapshot.isEmpty
              ? _timeline.length
              : _planTimelineSnapshot.length,
          removeClip: _brainRemoveClip,
          moveClip: _brainMoveClip,
          splitClip: _brainSplitClip,
        ),
      )
      ..registerAdapter(AutoEditAdapter(run: _brainRunAutoEdit))
      ..registerAdapter(ProjectEditAdapter(apply: _applyProjectEdit))
      ..registerAdapter(
        ShotlistAdapter(
          ai: _brainAi,
          provider: () => _brainProvider,
          onShotList: _onShotList,
        ),
      );
  }

  /// Current timeline index of the clip that was at [planIndex] when the
  /// plan was made, or -1 if that clip is gone.
  int _currentIndexForPlanIndex(int planIndex) {
    if (_planTimelineSnapshot.isEmpty) {
      return planIndex >= 0 && planIndex < _timeline.length ? planIndex : -1;
    }
    if (planIndex < 0 || planIndex >= _planTimelineSnapshot.length) return -1;
    final id = _planTimelineSnapshot[planIndex];
    return _timeline.indexWhere((clip) => clip.id == id);
  }

  String? _brainRemoveClip(int planIndex) {
    final index = _currentIndexForPlanIndex(planIndex);
    if (index < 0) return 'That clip is no longer in the sequence.';
    _removeFromTimeline(_timeline[index]);
    return null;
  }

  String? _brainMoveClip(int planIndex, int toIndex) {
    final index = _currentIndexForPlanIndex(planIndex);
    if (index < 0) return 'That clip is no longer in the sequence.';
    final target = toIndex.clamp(0, _timeline.length - 1);
    _reorderTimeline(index, target);
    return null;
  }

  String? _brainSplitClip(int planIndex, double atSeconds) {
    final index = _currentIndexForPlanIndex(planIndex);
    if (index < 0) return 'That clip is no longer in the sequence.';
    final clip = _timeline[index];
    final start = double.tryParse(clip.startController.text) ?? 0;
    final end =
        double.tryParse(clip.endController.text) ?? clip.asset.durationSeconds;
    if (atSeconds <= start || atSeconds >= end) {
      return 'Split time must be between ${start.toStringAsFixed(2)} and '
          '${end.toStringAsFixed(2)} seconds.';
    }
    setState(() {
      _recordHistory();
      clip.endController.text = atSeconds.toStringAsFixed(2);
      final second =
          _TimelineClip(
              id: _nextTimelineId++,
              asset: clip.asset,
              effects: clip.effects.copy(),
            )
            ..startController.text = atSeconds.toStringAsFixed(2)
            ..endController.text = end.toStringAsFixed(2);
      _timeline.insert(index + 1, second);
    });
    return null;
  }

  Future<String?> _brainRunAutoEdit(
    double targetSeconds,
    EditingStyle style,
  ) async {
    if (_assets.isEmpty) return 'Import some clips before an automatic edit.';
    setState(() {
      _autoEditSelectedIds
        ..clear()
        ..addAll(_assets.map((a) => a.id));
      _autoEditStyle = style;
      _autoEditTargetDurationController.text = targetSeconds.toStringAsFixed(0);
    });
    await _generateAutoEditPlan();
    if (_autoEditStatusIsError || _autoEditProposedPlan == null) {
      return _autoEditStatus.isNotEmpty
          ? _autoEditStatus
          : 'The automatic edit could not be planned.';
    }
    return null;
  }

  void _onShotList(List<BrainShot> shots) {
    setState(() {
      _shotList = shots;
      _projectContext = _projectContext.copyWith(
        shotList: shots.map((s) => s.toJson()).toList(),
      );
    });
    unawaited(_saveProjectContext());
  }

  /// Project state sent to the AI so it can refer to real files and clips.
  Map<String, dynamic> _buildAiContext() {
    return {
      'assets': _assets
          .map(
            (a) => {
              'filename': a.filename,
              'duration_seconds': a.durationSeconds,
            },
          )
          .toList(),
      'timeline': [
        for (var i = 0; i < _timeline.length; i++)
          {
            'position': i + 1,
            'filename': _timeline[i].asset.filename,
            'start_seconds':
                double.tryParse(_timeline[i].startController.text) ?? 0,
            'end_seconds':
                double.tryParse(_timeline[i].endController.text) ??
                _timeline[i].asset.durationSeconds,
            'source_duration_seconds': _timeline[i].asset.durationSeconds,
            'speed': _timeline[i].effects.speed,
            'reversed': _timeline[i].effects.reversed,
          },
      ],
      'characters': _characterRepositoryCharacters.map((c) => c.name).toList(),
      'has_story': (_projectContext.currentStory ?? '').trim().isNotEmpty,
      'music_files': _audioAssets
          .map(
            (a) => {
              'filename': a.filename,
              'duration_seconds': a.durationSeconds,
            },
          )
          .toList(),
      'has_music': _music != null,
      'title_count': _titles.length,
    };
  }

  MovieBrainProjectContext _buildProjectContext() {
    return _projectContext.copyWith(
      assetIds: _assets.map((a) => a.id).toList(),
      timelineClipIds: _timeline.map((c) => c.id).toList(),
      characters: _charactersForContext,
    );
  }

  List<CharacterProfileSnapshot> get _charactersForContext {
    return _characterRepositoryCharacters.map((c) {
      return CharacterProfileSnapshot(
        id: c.id,
        name: c.name,
        storyRole: c.storyRole,
        visualDescription: c.visualDescription,
      );
    }).toList();
  }

  // Character repository for central orchestration.
  List<CharacterProfile> _characterRepositoryCharacters = [];

  Future<void> _loadCharacterRepositoryCharacters() async {
    try {
      final chars = await _characterRepository.loadAll();
      if (mounted) {
        setState(() => _characterRepositoryCharacters = chars);
      }
    } catch (_) {
      // Ignore load errors; context will just have no characters.
    }
  }

  void _onStoryGenerated(String story, String? storyId) {
    setState(() {
      _projectContext = _projectContext.copyWith(
        currentStory: story,
        storyId: storyId,
      );
      _movieBrainStatus = 'Story created and saved to project context.';
      _movieBrainStatusIsError = false;
    });
    unawaited(_saveProjectContext());
  }

  void _onCharacterCreated(CharacterProfile profile) {
    setState(() {
      _projectContext = _projectContext.copyWith(
        characters: [
          ..._projectContext.characters,
          CharacterProfileSnapshot(
            id: profile.id,
            name: profile.name,
            storyRole: profile.storyRole,
            visualDescription: profile.visualDescription,
          ),
        ],
      );
      _movieBrainStatus = 'Character "${profile.name}" created and saved.';
      _movieBrainStatusIsError = false;
    });
  }

  Future<void> _runMovieBrain() async {
    final input = _movieBrainController.text.trim();
    if (input.isEmpty) {
      _showMovieBrainStatus(
        'Please type an editing instruction.',
        isError: true,
      );
      return;
    }

    _ensureOrchestrator();
    final context = _buildProjectContext();
    final aiContext = _buildAiContext();
    final snapshot = _timeline.map((c) => c.id).toList();

    setState(() {
      _pendingPlan = null;
      _movieBrainStatus = '';
      _movieBrainStatusIsError = false;
      _movieBrainNotice = null;
      _movieBrainIsThinking = true;
    });

    final MovieBrainParseResult parseResult;
    try {
      parseResult = await _orchestrator!.interpret(
        input,
        context: context,
        interpreter: (text) async => stepsFromAiActions(
          await _brainAi.interpret(
            text,
            context: aiContext,
            provider: _brainProvider,
          ),
          context: context,
        ),
      );
    } finally {
      if (mounted) setState(() => _movieBrainIsThinking = false);
    }
    if (!mounted) return;
    final plan = parseResult.plan;
    setState(() {
      _movieBrainNotice = parseResult.notice;
      _planTimelineSnapshot = snapshot;
    });
    if (parseResult.notice != null) unawaited(_refreshBrainAiStatus());

    if (parseResult.stepResults.isNotEmpty) {
      // Immediate error from parsing (e.g. empty input).
      _showMovieBrainStatus(
        parseResult.stepResults.first.message,
        isError: true,
      );
      return;
    }

    // If the AI needs more information, ask instead of running anything.
    final questions = plan.steps.whereType<BrainClarificationStep>().toList();
    if (parseResult.usedAi && questions.isNotEmpty) {
      _showMovieBrainStatus(
        questions.map((q) => q.question).join(' '),
        isError: false,
      );
      return;
    }

    if (plan.needsConfirmation) {
      setState(() {
        _pendingPlan = plan;
      });
      _showMovieBrainStatus(
        'Proposed plan: ${plan.summary}. Confirm to proceed.',
        isError: false,
      );
    } else {
      // No approval needed: execute immediately.
      unawaited(_executePlan(plan));
    }
  }

  void _cancelMovieBrainPlan() {
    setState(() {
      _pendingPlan = null;
      _planTimelineSnapshot = const [];
      _movieBrainStatus = 'Plan cancelled. Nothing was changed.';
      _movieBrainStatusIsError = false;
    });
  }

  void _confirmMovieBrainPlan() {
    final plan = _pendingPlan;
    if (plan == null) return;
    setState(() => _pendingPlan = null);
    unawaited(_executePlan(plan));
  }

  Future<void> _executePlan(MovieBrainPlan plan) async {
    setState(() {
      _movieBrainIsExecuting = true;
      _movieBrainStatus = '';
      _movieBrainStatusIsError = false;
    });

    // The whole plan becomes one undo step (unless the plan is itself an
    // undo/redo), recorded only if it actually changed the project.
    final before = _snapshot();
    final isHistoryPlan = plan.steps.any(
      (s) => s is BrainProjectEditStep && (s.op == 'undo' || s.op == 'redo'),
    );
    _historySuspended = true;
    try {
      final messages = <String>[];
      var anyBlocked = false;
      final multiStep = plan.steps.length > 1;
      for (final step in plan.steps) {
        if (step.status == ExecutionStatus.completed) continue;
        if (step is BrainClarificationStep) {
          messages.add(step.question);
          continue;
        }
        // Rebuild context each step so it sees results of earlier steps.
        final result = await _orchestrator!.executeStep(
          step,
          context: _buildProjectContext(),
        );
        if (!mounted) return;
        if (result.status == ExecutionStatus.failed) {
          final done = messages.isEmpty ? '' : '${messages.join(' ')} ';
          setState(() {
            _movieBrainStatus = multiStep
                ? '${done}Stopped: ${result.message}'
                : result.message;
            _movieBrainStatusIsError = true;
            _movieBrainIsExecuting = false;
          });
          return;
        }
        if (result.status == ExecutionStatus.blocked) anyBlocked = true;
        messages.add(result.message);
      }

      setState(() {
        _movieBrainIsExecuting = false;
        _movieBrainStatus = messages.isEmpty
            ? 'Plan executed successfully.'
            : messages.join(' ');
        _movieBrainStatusIsError = anyBlocked;
      });
    } finally {
      _historySuspended = false;
      if (!isHistoryPlan && jsonEncode(before) != jsonEncode(_snapshot())) {
        _history.record(before);
        _projectDirty = true;
      }
      if (mounted) {
        setState(() => _movieBrainIsExecuting = false);
      }
    }
  }

  MediaAsset? _resolveMovieBrainAsset(String reference) {
    final lower = reference.toLowerCase();
    if (lower.startsWith('ordinal:')) {
      final n = int.tryParse(lower.substring('ordinal:'.length));
      if (n == null || n < 1 || n > _assets.length) return null;
      return _assets[n - 1];
    }
    for (final asset in _assets) {
      if (asset.filename.toLowerCase() == lower) return asset;
    }
    for (final asset in _assets) {
      if (asset.filename.toLowerCase().contains(lower)) return asset;
    }
    return null;
  }

  void _showMovieBrainStatus(String message, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _movieBrainStatus = message;
      _movieBrainStatusIsError = isError;
    });
  }

  Widget _buildMovieBrainPanel() {
    final colorScheme = Theme.of(context).colorScheme;
    final isExecuting = _movieBrainIsExecuting;
    final isThinking = _movieBrainIsThinking;
    final pending = _pendingPlan != null;

    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'MOVIE BRAIN',
                    style: TextStyle(
                      color: colorScheme.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Tell Movie Brain what to do in your own words. You approve '
              'every change before it happens.',
              style: TextStyle(color: Colors.white60, fontSize: 12),
            ),
            const SizedBox(height: 8),
            _buildBrainAiRow(colorScheme),
            const SizedBox(height: 10),
            TextField(
              key: const Key('movieBrainInput'),
              controller: _movieBrainController,
              decoration: InputDecoration(
                hintText:
                    'e.g. "Remove the last clip and save my movie" or '
                    '"Split clip 2 at 4 seconds"',
                isDense: true,
              ),
              onSubmitted: (_) => _runMovieBrain(),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 4,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: isExecuting || isThinking || pending
                      ? null
                      : _runMovieBrain,
                  icon: isExecuting || isThinking
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow),
                  label: Text(
                    isThinking
                        ? 'Thinking...'
                        : isExecuting
                        ? 'Executing...'
                        : 'Execute',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: colorScheme.primary,
                    foregroundColor: const Color(0xFF101014),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
                const SizedBox(width: 10),
                if (pending) ...[
                  TextButton(
                    onPressed: () => _confirmMovieBrainPlan(),
                    child: const Text('Confirm'),
                  ),
                  TextButton(
                    onPressed: _cancelMovieBrainPlan,
                    child: const Text('Cancel'),
                  ),
                ],
              ],
            ),
            if (pending && _pendingPlan != null) ...[
              const SizedBox(height: 10),
              Text(
                'Plan: ${_pendingPlan!.summary}',
                style: const TextStyle(fontSize: 11, color: Colors.white70),
              ),
              ..._pendingPlan!.steps.map((step) {
                return Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '  • ${step.description}',
                    style: const TextStyle(fontSize: 10, color: Colors.white60),
                  ),
                );
              }),
            ],
            if (isThinking) ...[
              const SizedBox(height: 10),
              Text(
                _brainProvider == BrainProvider.ollama
                    ? 'The local AI is reading your request. On this laptop '
                          'that can take up to a minute.'
                    : 'Gemini is reading your request...',
                style: const TextStyle(fontSize: 11, color: Colors.white60),
              ),
            ],
            if (_movieBrainNotice != null) ...[
              const SizedBox(height: 10),
              _StatusMessage(
                message: _movieBrainNotice!,
                color: Colors.orange.shade300,
                icon: Icons.info_outline,
              ),
            ],
            if (_movieBrainStatus.isNotEmpty) ...[
              const SizedBox(height: 10),
              _StatusMessage(
                message: _movieBrainStatus,
                color: _movieBrainStatusIsError
                    ? colorScheme.error
                    : Colors.green.shade300,
                icon: _movieBrainStatusIsError
                    ? Icons.error_outline
                    : Icons.check_circle_outline,
              ),
            ],
            if (_shotList.isNotEmpty) _buildShotList(),
          ],
        ),
      ),
    );
  }

  /// AI picker plus a one-line status, e.g. "Ollama isn't running".
  Widget _buildBrainAiRow(ColorScheme colorScheme) {
    final status = _brainAiStatus;
    String statusText;
    Color statusColor;
    if (status == null) {
      statusText = 'Checking AI...';
      statusColor = Colors.white54;
    } else if (!status.backendReachable) {
      statusText = status.message;
      statusColor = colorScheme.error;
    } else if (_brainProvider == BrainProvider.gemini) {
      statusText = status.geminiConfigured
          ? 'Gemini selected (needs internet).'
          : 'Gemini is not set up (no GEMINI_API_KEY). Basic keyword '
                'commands will be used.';
      statusColor = status.geminiConfigured
          ? Colors.green.shade300
          : Colors.orange.shade300;
    } else if (status.localReady) {
      statusText = 'Local AI ready (${status.model}). Works offline.';
      statusColor = Colors.green.shade300;
    } else {
      statusText = '${status.message} Until then, basic keyword commands work.';
      statusColor = Colors.orange.shade300;
    }

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 4,
      children: [
        DropdownButton<BrainProvider>(
          value: _brainProvider,
          isDense: true,
          onChanged: _movieBrainIsThinking || _movieBrainIsExecuting
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() => _brainProvider = value);
                },
          items: [
            for (final provider in BrainProvider.values)
              DropdownMenuItem(value: provider, child: Text(provider.label)),
          ],
        ),
        IconButton(
          tooltip: 'Check AI status',
          icon: const Icon(Icons.refresh, size: 18),
          onPressed: _refreshBrainAiStatus,
        ),
        Text(statusText, style: TextStyle(fontSize: 11, color: statusColor)),
      ],
    );
  }

  void _setRenderStatus(String message, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _renderStatus = message;
      _renderStatusIsError = isError;
    });
  }

  /// Build the Kaggle render package for the shot list and download it.
  Future<void> _makeRenderPackage() async {
    if (_renderBusy || _shotList.isEmpty) return;
    setState(() => _renderBusy = true);
    try {
      final response = await _client
          .post(
            ApiConfig.renderPackagesUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'title': _projectContext.projectName ?? 'Untitled Movie',
              'shots': _shotList.map((s) => s.toJson()).toList(),
            }),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 201) {
        throw _MediaRequestException(_responseError(response));
      }
      final decoded = jsonDecode(response.body);
      final url = decoded is Map<String, dynamic>
          ? decoded['download_url']
          : null;
      if (url is! String) {
        throw const FormatException('Unexpected render package response.');
      }
      final opened = await launchUrl(
        ApiConfig.resolve(url),
        mode: LaunchMode.externalApplication,
      );
      _setRenderStatus(
        opened
            ? 'Render package downloaded. Open README.txt inside it for the '
                  'free Kaggle steps, then import the result here.'
            : 'The package was made but could not be opened for download.',
        isError: !opened,
      );
    } on _MediaRequestException catch (error) {
      _setRenderStatus(error.message, isError: true);
    } on PlatformException {
      _setRenderStatus('Could not open the package download.', isError: true);
    } on http.ClientException {
      _setRenderStatus('Could not reach the backend.', isError: true);
    } on TimeoutException {
      _setRenderStatus('Making the package timed out.', isError: true);
    } on FormatException {
      _setRenderStatus(
        'The backend returned an unreadable reply.',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _renderBusy = false);
    }
  }

  /// Import movie_studio_render_output.zip from Kaggle into the library.
  Future<void> _importRender() async {
    if (_renderBusy) return;
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['zip'],
      );
      if (result.isEmpty) return;
      final file = result.single;
      final size = await file.length();
      if (size == null || size == 0) {
        _setRenderStatus('The selected zip is empty.', isError: true);
        return;
      }
      setState(() {
        _renderBusy = true;
        _renderStatus = 'Importing rendered shots...';
        _renderStatusIsError = false;
      });
      final request = http.MultipartRequest('POST', ApiConfig.renderImportUri)
        ..files.add(
          http.MultipartFile(
            'file',
            file.readAsByteStream(),
            size,
            filename: file.name,
          ),
        );
      final streamed = await _client
          .send(request)
          .timeout(const Duration(minutes: 15));
      final response = await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 60));
      if (response.statusCode != 200) {
        throw _MediaRequestException(_responseError(response));
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Unexpected import response.');
      }
      final imported = (decoded['imported'] as List?)?.length ?? 0;
      final skipped = (decoded['skipped'] as List?)?.length ?? 0;
      final warnings =
          (decoded['warnings'] as List?)?.whereType<String>().toList() ?? [];
      final dryRun = decoded['dry_run'] == true;
      _setRenderStatus(
        [
          'Imported $imported shot(s) into the media library.',
          if (skipped > 0) '$skipped could not be read and were skipped.',
          if (dryRun) 'These are dry-run placeholders, not real renders.',
          ...warnings,
        ].join(' '),
        isError: skipped > 0 || warnings.isNotEmpty,
      );
      await _loadAssets(showLoading: false);
    } on _MediaRequestException catch (error) {
      _setRenderStatus(error.message, isError: true);
    } on PlatformException {
      _setRenderStatus('The zip could not be selected.', isError: true);
    } on http.ClientException {
      _setRenderStatus('Could not reach the backend.', isError: true);
    } on TimeoutException {
      _setRenderStatus('The import took too long.', isError: true);
    } on FormatException {
      _setRenderStatus(
        'The backend returned an unreadable reply.',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _renderBusy = false);
    }
  }

  Widget _buildShotList() {
    final total = _shotList.fold<double>(
      0,
      (sum, s) => sum + s.durationSeconds,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text(
          'Shot list: ${_shotList.length} shots, about ${total.round()} seconds',
          style: const TextStyle(fontSize: 12),
        ),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _renderBusy ? null : _makeRenderPackage,
                icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                label: const Text('Make Kaggle render package'),
              ),
              OutlinedButton.icon(
                onPressed: _renderBusy ? null : _importRender,
                icon: const Icon(Icons.download_for_offline_outlined, size: 18),
                label: const Text('Import rendered shots'),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Free Cloud Render: renders each shot on a free Kaggle T4 GPU '
              'with an open text-to-video model.',
              style: TextStyle(fontSize: 10, color: Colors.white54),
            ),
          ),
          if (_renderStatus.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _StatusMessage(
                message: _renderStatus,
                color: _renderStatusIsError
                    ? Theme.of(context).colorScheme.error
                    : Colors.green.shade300,
                icon: _renderStatusIsError
                    ? Icons.error_outline
                    : Icons.check_circle_outline,
              ),
            ),
          for (final shot in _shotList)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${shot.number}. ${shot.description}',
                style: const TextStyle(fontSize: 11),
              ),
              subtitle: Text(
                [
                  if (shot.scene.isNotEmpty) shot.scene,
                  if (shot.camera.isNotEmpty) shot.camera,
                  '${shot.durationSeconds.toStringAsFixed(0)}s',
                  if (shot.characters.isNotEmpty) shot.characters.join(', '),
                ].join(' | '),
                style: const TextStyle(fontSize: 10, color: Colors.white54),
              ),
            ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------------------
  // Automatic Cinematic Editing V1
  // --------------------------------------------------------------------------

  void _selectAutoEditClip(Set<String> selectedIds) {
    setState(() {
      _autoEditSelectedIds
        ..clear()
        ..addAll(selectedIds);
      _autoEditProposedPlan = null;
      _autoEditStatus = '';
    });
  }

  void _setAutoEditStyle(EditingStyle style) {
    setState(() {
      _autoEditStyle = style;
      _autoEditProposedPlan = null;
      _autoEditStatus = '';
    });
  }

  Future<void> _generateAutoEditPlan() async {
    final selectedAssets = _assets
        .where((asset) => _autoEditSelectedIds.contains(asset.id))
        .toList();
    if (selectedAssets.isEmpty) {
      setState(() {
        _autoEditStatus = 'Select at least one clip to generate a plan.';
        _autoEditStatusIsError = true;
      });
      return;
    }

    final targetDuration = double.tryParse(
      _autoEditTargetDurationController.text.trim(),
    );
    if (targetDuration == null ||
        !targetDuration.isFinite ||
        targetDuration <= 0) {
      setState(() {
        _autoEditStatus = 'Enter a valid target duration greater than zero.';
        _autoEditStatusIsError = true;
      });
      return;
    }

    setState(() {
      _autoEditIsAnalyzing = true;
      _autoEditProposedPlan = null;
      _autoEditStatus = '';
      _autoEditStatusIsError = false;
    });

    try {
      final plan = await AutomaticEditingPlanner.plan(
        client: _client,
        clips: selectedAssets
            .map(
              (asset) => ClipCandidate(
                id: asset.id,
                filename: asset.filename,
                durationSeconds: asset.durationSeconds,
              ),
            )
            .toList(),
        targetDuration: targetDuration,
        style: _autoEditStyle,
      );

      if (!mounted) return;
      setState(() {
        _autoEditProposedPlan = plan;
        _autoEditIsAnalyzing = false;
        _autoEditStatus =
            'Proposed plan ready: ${plan.segments.length} segment(s), '
            '${plan.estimatedDuration.toStringAsFixed(1)}s estimated.';
        _autoEditStatusIsError = false;
      });
    } on AutoEditPlanningException catch (error) {
      if (!mounted) return;
      setState(() {
        _autoEditIsAnalyzing = false;
        _autoEditStatus = error.message;
        _autoEditStatusIsError = true;
      });
    } on http.ClientException {
      if (!mounted) return;
      setState(() {
        _autoEditIsAnalyzing = false;
        _autoEditStatus = 'Could not reach the media service. Check that the backend is running.';
        _autoEditStatusIsError = true;
      });
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _autoEditIsAnalyzing = false;
        _autoEditStatus =
            'The media service took too long to respond. Please try again.';
        _autoEditStatusIsError = true;
      });
    } on FormatException {
      if (!mounted) return;
      setState(() {
        _autoEditIsAnalyzing = false;
        _autoEditStatus = 'The media service returned an unreadable response.';
        _autoEditStatusIsError = true;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _autoEditIsAnalyzing = false;
        _autoEditStatus = 'Unexpected error: $error';
        _autoEditStatusIsError = true;
      });
    }
  }

  void _approveAutoEditPlan() {
    final plan = _autoEditProposedPlan;
    if (plan == null || plan.segments.isEmpty) {
      setState(() {
        _autoEditStatus = 'No plan to approve.';
        _autoEditStatusIsError = true;
      });
      return;
    }

    // Validate all segments before creating timeline clips.
    for (final segment in plan.segments) {
      final asset = _assets.firstWhere(
        (a) => a.id == segment.assetId,
        orElse: () => throw AutoEditPlanningException(
          'Clip "${segment.filename}" is no longer in the library.',
        ),
      );
      if (segment.endSeconds > asset.durationSeconds) {
        setState(() {
          _autoEditStatus =
              'Trim range for "${segment.filename}" exceeds its duration.';
          _autoEditStatusIsError = true;
        });
        return;
      }
      if (segment.endSeconds <= segment.startSeconds) {
        setState(() {
          _autoEditStatus = 'Invalid trim range for "${segment.filename}".';
          _autoEditStatusIsError = true;
        });
        return;
      }
    }

    setState(() {
      _recordHistory();
      for (final segment in plan.segments) {
        final asset = _assets.firstWhere((a) => a.id == segment.assetId);
        if (_timeline.any((clip) => clip.asset.id == asset.id)) {
          continue;
        }
        final clip = _TimelineClip(id: _nextTimelineId++, asset: asset);
        clip.startController.text = segment.startSeconds.toStringAsFixed(2);
        clip.endController.text = segment.endSeconds.toStringAsFixed(2);
        _timeline.add(clip);
      }
      _autoEditProposedPlan = null;
      _autoEditStatus =
          'First cut created with ${plan.segments.length} clip(s). You can adjust trims manually.';
      _autoEditStatusIsError = false;
    });
  }

  Future<void> _refreshLibrary() async {
    await Future.wait([_loadAssets(), _loadExports()]);
  }

  Future<void> _pickAndUpload() async {
    if (_isUploading) return;

    try {
      final result = await FilePicker.pickFiles(type: FileType.video);
      if (result.isEmpty) return;

      final file = result.single;
      final size = await file.length();
      if (size == null || size == 0) {
        _setError('The selected file is empty or could not be read.');
        return;
      }
      if (size > MediaLibraryScreen.maxUploadBytes) {
        _setError('Choose a video smaller than 250 MB.');
        return;
      }

      setState(() {
        _isUploading = true;
        _errorMessage = null;
        _successMessage = null;
      });

      final request =
          http.MultipartRequest('POST', ApiConfig.mediaCollectionUri)
            ..files.add(
              http.MultipartFile(
                'file',
                file.readAsByteStream(),
                size,
                filename: file.name,
              ),
            );
      final streamedResponse = await _client
          .send(request)
          .timeout(const Duration(minutes: 5));
      final response = await http.Response.fromStream(streamedResponse)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 201) {
        throw _MediaRequestException(_responseError(response));
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Unexpected uploaded media response.');
      }
      final uploaded = MediaAsset.fromJson(decoded);
      if (!mounted) return;
      setState(() {
        _successMessage = '${uploaded.filename} was added to the library.';
      });
      await _loadAssets(showLoading: false);
    } on _MediaRequestException catch (error) {
      _setError(error.message);
    } on PlatformException {
      _setError('The video could not be selected. Please try another file.');
    } on http.ClientException {
      _setError(
        'Could not reach the media service. Check that the backend is running.',
      );
    } on TimeoutException {
      _setError(
        'The upload took too long. Check your connection and try again.',
      );
    } on FormatException {
      _setError('The media service returned an unreadable response.');
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  String _responseError(http.Response response) {
    try {
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic> && body['detail'] is String) {
        return body['detail'] as String;
      }
    } on FormatException {
      // Use the status-specific message below for non-JSON responses.
    }

    if (response.statusCode == 413) {
      return 'Choose a video smaller than 250 MB.';
    }
    if (response.statusCode >= 500) {
      return 'The media service could not process this request. Please try again.';
    }
    return 'The request was rejected. Check the video file and try again.';
  }

  void _setError(String message) {
    if (mounted) {
      setState(() {
        _errorMessage = message;
        if (_exportError == message) _exportError = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true):
            _undoFromUi,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true):
            _redoFromUi,
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: true,
          shift: true,
        ): _redoFromUi,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () =>
            unawaited(_saveProject()),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              'Movie Editor · $_projectName${_projectDirty ? ' *' : ''}',
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                key: const Key('undoButton'),
                tooltip: 'Undo (Ctrl+Z)',
                onPressed: _history.canUndo ? _undoFromUi : null,
                icon: const Icon(Icons.undo),
              ),
              IconButton(
                key: const Key('redoButton'),
                tooltip: 'Redo (Ctrl+Y)',
                onPressed: _history.canRedo ? _redoFromUi : null,
                icon: const Icon(Icons.redo),
              ),
              IconButton(
                key: const Key('saveProjectButton'),
                tooltip: 'Save project (Ctrl+S)',
                onPressed: _projectBusy
                    ? null
                    : () => unawaited(_saveProject()),
                icon: const Icon(Icons.save_outlined),
              ),
              PopupMenuButton<String>(
                key: const Key('projectMenu'),
                tooltip: 'Project',
                onSelected: (value) {
                  switch (value) {
                    case 'open':
                      unawaited(_openProject());
                    case 'saveAs':
                      unawaited(_saveProject(saveAs: true));
                    case 'new':
                      unawaited(_newProject());
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'open', child: Text('Open project...')),
                  PopupMenuItem(value: 'saveAs', child: Text('Save as...')),
                  PopupMenuItem(value: 'new', child: Text('New project')),
                ],
              ),
              IconButton(
                tooltip: 'Refresh editor',
                onPressed: _isLoading ? null : _refreshLibrary,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: _refreshLibrary,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_errorMessage != null)
                    _StatusMessage(
                      message: _errorMessage!,
                      color: Theme.of(context).colorScheme.error,
                      icon: Icons.error_outline,
                    ),
                  if (_successMessage != null)
                    _StatusMessage(
                      message: _successMessage!,
                      color: Colors.green.shade300,
                      icon: Icons.check_circle_outline,
                    ),
                  if (_exportError != null)
                    _StatusMessage(
                      message: _exportError!,
                      color: Theme.of(context).colorScheme.error,
                      icon: Icons.error_outline,
                    ),
                  _sectionHeading('MEDIA LIBRARY', '${_assets.length} videos'),
                  if (_isLoading && _assets.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_assets.isEmpty)
                    const _EmptyLibrary()
                  else
                    for (final asset in _assets)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: _MediaAssetCard(
                          asset: asset,
                          inTimeline: _timeline.any(
                            (clip) => clip.asset.id == asset.id,
                          ),
                          onAdd: () => _addToTimeline(asset),
                        ),
                      ),
                  const SizedBox(height: 18),
                  _sectionHeading(
                    'EDIT SEQUENCE',
                    '${_timeline.length} clips · drag to reorder',
                  ),
                  if (_timeline.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 22),
                      child: Text(
                        'Add clips from the Media Library to build your sequence.',
                      ),
                    )
                  else
                    ReorderableListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      itemCount: _timeline.length,
                      onReorderItem: _reorderTimeline,
                      itemBuilder: (context, index) {
                        final clip = _timeline[index];
                        return Padding(
                          key: ValueKey(clip.id),
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _TimelineClipCard(
                            index: index,
                            clip: clip,
                            isLast: index == _timeline.length - 1,
                            trimIsValid: _isValidTrim(clip),
                            onTrimFocus: _beginTrimEdit,
                            onTrimChanged: _onTrimChanged,
                            onRemove: () => _removeFromTimeline(clip),
                            actions: _editActions,
                          ),
                        );
                      },
                    ),
                  const SizedBox(height: 8),
                  _sectionHeading('PREVIEW', 'low-res, plays the sequence'),
                  TimelinePreview(
                    clips: _previewClips,
                    titles: _titles,
                    subtitles: _subtitles,
                    preset: _exportPreset,
                    loadProxy: _loadPreviewProxy,
                    videoFactory: widget.previewVideoFactory,
                  ),
                  const SizedBox(height: 8),
                  MusicPanel(
                    audioAssets: _audioAssets,
                    music: _music,
                    movieSeconds: _movieSeconds,
                    isUploading: _isUploadingAudio,
                    onImport: () => unawaited(_pickAndUploadAudio()),
                    onUse: _useMusic,
                    onRemove: () => _edit(() => _music = null),
                    actions: _editActions,
                  ),
                  TitlesPanel(
                    titles: _titles,
                    enabled: _timeline.isNotEmpty,
                    onAdd: (kind) => unawaited(_addTitleFromUi(kind)),
                    onEdit: (title) => unawaited(_editTitleFromUi(title)),
                    onDelete: (title) => _edit(
                      () => _titles.removeWhere((t) => t.id == title.id),
                    ),
                  ),
                  SubtitlesPanel(
                    lines: _subtitles,
                    language: _subtitleLanguage,
                    burnIn: _burnSubtitles,
                    busy: _subtitlesBusy,
                    status: _subtitleStatus,
                    statusIsError: _subtitleStatusIsError,
                    enabled: _timeline.isNotEmpty,
                    onLanguage: (value) =>
                        setState(() => _subtitleLanguage = value),
                    onGenerate: () => unawaited(_generateSubtitles()),
                    onDownload: () => unawaited(_downloadSrt()),
                    onAddLine: _addSubtitleLine,
                    onBurnIn: (value) => _edit(() => _burnSubtitles = value),
                    onDelete: (line) => _edit(() => _subtitles.remove(line)),
                    actions: _editActions,
                  ),
                  _buildMovieBrainPanel(),
                  _buildAutomaticEditingPanel(),
                  _buildExportPanel(),
                  _buildExportHistory(),
                ],
              ),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _isUploading ? null : _pickAndUpload,
            icon: _isUploading
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.video_file_outlined),
            label: Text(_isUploading ? 'Importing...' : 'Import video'),
          ),
        ),
      ),
    );
  }

  Widget _sectionHeading(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.1,
              ),
            ),
          ),
          Text(subtitle, style: const TextStyle(color: Colors.white60)),
        ],
      ),
    );
  }

  Widget _buildAutomaticEditingPanel() {
    final availableClips = _assets
        .map(
          (asset) => ClipCandidate(
            id: asset.id,
            filename: asset.filename,
            durationSeconds: asset.durationSeconds,
          ),
        )
        .toList();

    return AutomaticEditingPanel(
      clips: availableClips,
      selectedIds: _autoEditSelectedIds,
      onSelectionChanged: _selectAutoEditClip,
      targetDurationController: _autoEditTargetDurationController,
      style: _autoEditStyle,
      onStyleChanged: _setAutoEditStyle,
      proposedPlan: _autoEditProposedPlan,
      isAnalyzing: _autoEditIsAnalyzing,
      statusMessage: _autoEditStatus,
      statusIsError: _autoEditStatusIsError,
      onGeneratePlan: _generateAutoEditPlan,
      onApprovePlan: _approveAutoEditPlan,
      thumbnailBuilder: (clip) {
        final asset = _assets.firstWhere(
          (a) => a.id == clip.id,
          orElse: () => throw StateError('Clip ${clip.id} not found.'),
        );
        final thumbnailUri = Uri.parse(ApiConfig.baseUrl)
            .resolve(asset.thumbnailUrl);
        return SizedBox(
          width: 40,
          height: 30,
          child: Image.network(
            thumbnailUri.toString(),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => const ColoredBox(
              color: Color(0xFF25252C),
              child: Icon(Icons.movie_outlined, size: 16),
            ),
          ),
        );
      },
    );
  }

  Widget _buildExportPanel() {
    final job = _activeExport;
    final isRunning = job?.status == 'queued' || job?.status == 'processing';
    final canExport =
        _timeline.isNotEmpty && _timeline.every(_isValidTrim) && !isRunning;

    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('EXPORT', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ExportPresetPicker(
              preset: _exportPreset,
              enabled: !isRunning,
              onChanged: (preset) => _edit(() => _exportPreset = preset),
            ),
            const SizedBox(height: 8),
            Text(
              'MP4 · H.264 · AAC · 24 fps · ${_exportPreset.label}'
              '${_music != null ? ' · with music' : ''}'
              '${_titles.isNotEmpty ? ' · ${_titles.length} title(s)' : ''}'
              '${_burnSubtitles && _subtitles.isNotEmpty ? ' · subtitles burned in' : ''}',
              key: const Key('exportSummary'),
            ),
            if (isRunning && job != null) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: job.progressPercent / 100,
                minHeight: 8,
              ),
              const SizedBox(height: 8),
              Text(
                '${job.status == 'queued' ? 'Queued' : 'Exporting'} · '
                '${job.progressPercent}%'
                '${job.stage != null ? ' · ${job.stage}' : ''}',
              ),
            ],
            if (job?.status == 'completed' && job?.downloadUrl != null) ...[
              const SizedBox(height: 12),
              Text(
                'Export complete and verified'
                '${job!.width != null ? ' · ${job.width}×${job.height}' : ''}'
                '${job.durationSeconds != null ? ' · ${job.durationSeconds!.toStringAsFixed(1)} s' : ''}'
                '${job.fileSizeBytes != null ? ' · ${formatBytes(job.fileSizeBytes!)}' : ''}.',
                key: const Key('exportDoneSummary'),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () => _downloadExport(job),
                icon: const Icon(Icons.download),
                label: const Text('Download MP4'),
              ),
            ],
            if (job?.status == 'failed' && job?.errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(job!.errorMessage!),
            ],
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: canExport ? _startExport : null,
              icon: const Icon(Icons.movie_creation_outlined),
              label: Text(isRunning ? 'Exporting...' : 'Export MP4'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExportHistory() {
    if (_exports.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeading('RECENT EXPORTS', '${_exports.length}'),
        for (final job in _exports)
          Card(
            child: ListTile(
              leading: Icon(
                job.status == 'completed'
                    ? Icons.check_circle_outline
                    : job.status == 'failed'
                    ? Icons.error_outline
                    : Icons.hourglass_top,
              ),
              title: Text('Export ${job.id.substring(0, 8)}'),
              subtitle: Text(
                job.status == 'completed'
                    ? '${job.durationSeconds?.toStringAsFixed(1) ?? '—'} seconds'
                          '${job.fileSizeBytes != null ? ' · ${formatBytes(job.fileSizeBytes!)}' : ''}'
                    : job.errorMessage ??
                          '${job.status} · ${job.progressPercent}%',
              ),
              trailing: job.status == 'completed'
                  ? IconButton(
                      tooltip: 'Download MP4',
                      onPressed: () => _downloadExport(job),
                      icon: const Icon(Icons.download),
                    )
                  : null,
            ),
          ),
      ],
    );
  }
}

class MediaAsset {
  const MediaAsset({
    required this.id,
    required this.filename,
    required this.fileSizeBytes,
    required this.durationSeconds,
    required this.width,
    required this.height,
    required this.frameRate,
    required this.videoCodec,
    required this.audioCodec,
    required this.thumbnailUrl,
  });

  final String id;
  final String filename;
  final int fileSizeBytes;
  final double durationSeconds;
  final int width;
  final int height;
  final double? frameRate;
  final String videoCodec;
  final String? audioCodec;
  final String thumbnailUrl;

  factory MediaAsset.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final filename = json['filename'];
    final fileSizeBytes = json['file_size_bytes'];
    final durationSeconds = json['duration_seconds'];
    final width = json['width'];
    final height = json['height'];
    final frameRate = json['frame_rate'];
    final videoCodec = json['video_codec'];
    final audioCodec = json['audio_codec'];
    final thumbnailUrl = json['thumbnail_url'];
    if (id is! String ||
        filename is! String ||
        fileSizeBytes is! int ||
        durationSeconds is! num ||
        width is! int ||
        height is! int ||
        (frameRate != null && frameRate is! num) ||
        videoCodec is! String ||
        (audioCodec != null && audioCodec is! String) ||
        thumbnailUrl is! String) {
      throw const FormatException('Invalid media item response.');
    }

    return MediaAsset(
      id: id,
      filename: filename,
      fileSizeBytes: fileSizeBytes,
      durationSeconds: durationSeconds.toDouble(),
      width: width,
      height: height,
      frameRate: (frameRate as num?)?.toDouble(),
      videoCodec: videoCodec,
      audioCodec: audioCodec as String?,
      thumbnailUrl: thumbnailUrl,
    );
  }
}

class ExportJob {
  const ExportJob({
    required this.id,
    required this.status,
    required this.progressPercent,
    required this.errorMessage,
    required this.downloadUrl,
    required this.durationSeconds,
    this.fileSizeBytes,
    this.stage,
    this.width,
    this.height,
  });

  final String id;
  final String status;
  final int progressPercent;
  final String? errorMessage;
  final String? downloadUrl;
  final double? durationSeconds;
  final int? fileSizeBytes;
  final String? stage;
  final int? width;
  final int? height;

  factory ExportJob.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final status = json['status'];
    final progress = json['progress_percent'];
    final error = json['error_message'];
    final downloadUrl = json['download_url'];
    final duration = json['duration_seconds'];
    if (id is! String ||
        status is! String ||
        progress is! int ||
        (error != null && error is! String) ||
        (downloadUrl != null && downloadUrl is! String) ||
        (duration != null && duration is! num)) {
      throw const FormatException('Invalid export status response.');
    }

    return ExportJob(
      id: id,
      status: status,
      progressPercent: progress,
      errorMessage: error as String?,
      downloadUrl: downloadUrl as String?,
      durationSeconds: (duration as num?)?.toDouble(),
      fileSizeBytes: json['file_size_bytes'] is int
          ? json['file_size_bytes'] as int
          : null,
      stage: json['stage'] is String ? json['stage'] as String : null,
      width: json['width'] is int ? json['width'] as int : null,
      height: json['height'] is int ? json['height'] as int : null,
    );
  }
}

class _TimelineClip {
  _TimelineClip({required this.id, required this.asset, ClipEffects? effects})
    : effects = effects ?? ClipEffects(),
      startController = TextEditingController(text: '0.00'),
      endController = TextEditingController(
        text: asset.durationSeconds.toStringAsFixed(2),
      );

  final int id;
  final MediaAsset asset;
  final ClipEffects effects;
  final TextEditingController startController;
  final TextEditingController endController;

  void dispose() {
    startController.dispose();
    endController.dispose();
  }
}

class _MediaAssetCard extends StatelessWidget {
  const _MediaAssetCard({
    required this.asset,
    required this.inTimeline,
    required this.onAdd,
  });

  final MediaAsset asset;
  final bool inTimeline;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final thumbnailUri = Uri.parse(ApiConfig.baseUrl)
        .resolve(asset.thumbnailUrl);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          SizedBox(
            width: 150,
            height: 100,
            child: Image.network(
              thumbnailUri.toString(),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const ColoredBox(
                color: Color(0xFF25252C),
                child: Icon(Icons.movie_outlined, size: 36),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    asset.filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${asset.width} × ${asset.height}  •  '
                    '${_formatDuration(asset.durationSeconds)}  •  '
                    '${asset.frameRate == null ? 'Unknown fps' : '${asset.frameRate} fps'}',
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${asset.videoCodec.toUpperCase()}'
                    '${asset.audioCodec == null ? '' : ' / ${asset.audioCodec!.toUpperCase()}'}'
                    '  •  ${_formatSize(asset.fileSizeBytes)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: inTimeline ? 'Already in sequence' : 'Add to sequence',
            onPressed: inTimeline ? null : onAdd,
            icon: Icon(
              inTimeline
                  ? Icons.check_circle_outline
                  : Icons.add_circle_outline,
            ),
          ),
        ],
      ),
    );
  }

  String _formatDuration(double seconds) {
    final duration = Duration(seconds: seconds.round());
    final minutes = duration.inMinutes;
    final remainingSeconds = duration.inSeconds % 60;
    return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
  }

  String _formatSize(int bytes) {
    final megabytes = bytes / (1024 * 1024);
    return '${megabytes.toStringAsFixed(1)} MB';
  }
}

class _TimelineClipCard extends StatelessWidget {
  const _TimelineClipCard({
    required this.index,
    required this.clip,
    required this.isLast,
    required this.trimIsValid,
    required this.onTrimFocus,
    required this.onTrimChanged,
    required this.onRemove,
    required this.actions,
  });

  final int index;
  final _TimelineClip clip;
  final bool isLast;
  final bool trimIsValid;
  final VoidCallback onTrimFocus;
  final VoidCallback onTrimChanged;
  final VoidCallback onRemove;
  final EditActions actions;

  @override
  Widget build(BuildContext context) {
    final thumbnailUri = Uri.parse(ApiConfig.baseUrl)
        .resolve(clip.asset.thumbnailUrl);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ReorderableDragStartListener(
                  index: index,
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.drag_handle),
                  ),
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    width: 96,
                    height: 58,
                    child: Image.network(
                      thumbnailUri.toString(),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: Color(0xFF25252C),
                        child: Icon(Icons.movie_outlined),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${index + 1}. ${clip.asset.filename}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${clip.asset.width} × ${clip.asset.height} · '
                        '${clip.asset.durationSeconds.toStringAsFixed(2)} sec',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Remove from sequence',
                  onPressed: onRemove,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Focus(
                    onFocusChange: (focused) {
                      if (focused) onTrimFocus();
                    },
                    child: TextField(
                      key: ValueKey('trim-start-${clip.id}'),
                      controller: clip.startController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Start (seconds)',
                        isDense: true,
                      ),
                      onChanged: (_) => onTrimChanged(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Focus(
                    onFocusChange: (focused) {
                      if (focused) onTrimFocus();
                    },
                    child: TextField(
                      key: ValueKey('trim-end-${clip.id}'),
                      controller: clip.endController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'End (seconds)',
                        isDense: true,
                      ),
                      onChanged: (_) => onTrimChanged(),
                    ),
                  ),
                ),
              ],
            ),
            if (!trimIsValid)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Use 0 ≤ start < end ≤ ${clip.asset.durationSeconds.toStringAsFixed(2)} seconds.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ClipEffectsEditor(
              clipId: clip.id,
              effects: clip.effects,
              isLast: isLast,
              actions: actions,
              trimmedSeconds:
                  (double.tryParse(clip.endController.text) ??
                      clip.asset.durationSeconds) -
                  (double.tryParse(clip.startController.text) ?? 0),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.video_library_outlined, size: 52),
            SizedBox(height: 12),
            Text('No videos imported yet'),
            SizedBox(height: 6),
            Text('Use “Import video” to add a clip to this library.'),
          ],
        ),
      ),
    );
  }
}

class _StatusMessage extends StatelessWidget {
  const _StatusMessage({
    required this.message,
    required this.color,
    required this.icon,
  });

  final String message;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}

class _MediaRequestException implements Exception {
  const _MediaRequestException(this.message);

  final String message;
}
