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
import 'make_film_screen.dart' show MakeFilmStatus;
import 'movie_brain/make_film_adapter.dart';
import 'movie_brain/voiceover_adapter.dart';
import 'movie_brain/smart_vlog_adapter.dart';
import 'movie_brain/vfx_adapter.dart';
import 'movie_brain/shotlist_adapter.dart';
import 'movie_brain/timeline_adapter.dart';
import 'movie_brain_session.dart';
import 'movie_brain/project_edit_adapter.dart';
import 'movie_brain/brain_hub.dart';
import 'editor/editor_panels.dart';
import 'editor/preview_player.dart';
import 'editor/project_model.dart';

enum TimelineTrackType { video, audio }

enum MediaLibraryWorkspaceMode { legacy, editor, media, audio }

/// Normalize a scene name for tolerant matching: lowercase, strip punctuation,
/// collapse extra whitespace.
String _normalizeScene(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^\w\s]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

/// For each shot that has no characters yet, fill them from the matching scene.
/// Matching is case-insensitive and strips punctuation (tolerant matching).
List<BrainShot> enrichShotsWithSceneCharacters(
  List<BrainShot> shots,
  List<ScenePlanningSnapshot> scenes,
) {
  // Build lookup: normalized title → character names
  final sceneCharacters = {
    for (final s in scenes) _normalizeScene(s.title): s.characterNames,
  };
  return shots.map((shot) {
    if (shot.characters.isNotEmpty) return shot;
    final key = _normalizeScene(shot.scene);
    // Exact normalized match first; then substring match.
    List<String>? chars = sceneCharacters[key];
    if (chars == null) {
      final matches = sceneCharacters.entries
          .where((e) => key.isNotEmpty && (e.key.contains(key) || key.contains(e.key)))
          .toList();
      if (matches.length == 1) chars = matches.first.value;
    }
    if (chars == null || chars.isEmpty) return shot;
    return BrainShot(
      number: shot.number,
      scene: shot.scene,
      description: shot.description,
      camera: shot.camera,
      durationSeconds: shot.durationSeconds,
      characters: chars,
    );
  }).toList();
}

/// Build a name → characterSheet map for every character referenced in the shots.
Map<String, String> buildCharacterSheets(
  List<BrainShot> shots,
  List<CharacterProfile> profiles,
) {
  final allNames = {for (final shot in shots) ...shot.characters};
  final byName = {for (final p in profiles) p.name: p};
  return {
    for (final name in allNames)
      if (byName.containsKey(name)) name: byName[name]!.characterSheet,
  };
}

class _TimelineTrack {
  _TimelineTrack({
    required this.id,
    required this.type,
    this.name = '',
    this.muted = false,
    this.solo = false,
    this.volume = 1.0,
    double? height,
    List<_TimelineClip>? clips,
  }) : clips = clips ?? [],
       height = height ?? (type == TimelineTrackType.video ? 100.0 : 80.0);

  final int id;
  final TimelineTrackType type;
  String name;
  bool muted;
  bool solo;
  double volume;
  double height;
  final List<_TimelineClip> clips;
}

class MediaLibraryScreen extends StatefulWidget {
  const MediaLibraryScreen({
    super.key,
    this.client,
    this.previewVideoFactory,
    this.projectContextStore,
    this.multiTrackEnabled = false,
    this.workspaceMode = MediaLibraryWorkspaceMode.legacy,
    this.onBackToDashboard,
  });

  /// Feature flag: multi-track timeline UI (add-track buttons, audio tracks).
  /// OFF by default — the editor behaves as one honest sequence.
  static const bool defaultMultiTrackEnabled = false;

  static const int maxUploadBytes = 250_000_000;

  final http.Client? client;

  /// Video player for the live preview (tests pass a fake).
  final PreviewVideoFactory? previewVideoFactory;

  /// Shared context storage (tests may provide an isolated in-memory store).
  final MovieBrainProjectStore? projectContextStore;

  /// Feature flag: multi-track timeline UI (add-track buttons, audio tracks).
  final bool multiTrackEnabled;
  final MediaLibraryWorkspaceMode workspaceMode;

  /// Optional callback: tapping the leading back button navigates to dashboard.
  final VoidCallback? onBackToDashboard;

  @override
  State<MediaLibraryScreen> createState() => _MediaLibraryScreenState();
}

class _MediaLibraryScreenState extends State<MediaLibraryScreen>
    implements MovieBrainHost {
  late final http.Client _client;
  late final bool _ownsClient;
  MovieBrainProjectStore get _projectContextStore =>
      widget.projectContextStore ?? movieBrainProjectStore();
  List<MediaAsset> _assets = [];
  bool _isLoading = true;
  bool _isUploading = false;
  String? _errorMessage;
  String? _successMessage;
  final List<_TimelineTrack> _tracks = [];
  int _nextTrackId = 0;
  int _selectedTrackIndex = 0;
  List<ExportJob> _exports = [];
  ExportJob? _activeExport;
  String? _exportError;
  String? _pollingExportId;
  int _nextTimelineId = 0;

  /// Shared horizontal scroll controller for multi-track timeline.
  final ScrollController _timelineScrollController = ScrollController();

  /// FocusNode for keyboard shortcuts on the timeline area.
  final FocusNode _timelineFocus = FocusNode();

  /// Timeline zoom: seconds per pixel (default ~30fps frame = 1/30 sec per pixel at 100% zoom).
  /// Mutable so the user can zoom in/out with +/- buttons or scroll wheel.
  double _secondsPerPixel = 1.0 / 30.0;

  /// Current playhead position in movie seconds (driven by preview player).
  double _playheadSeconds = 0.0;
  /// True while the user is actively dragging the playhead in the timeline ruler.
  /// Used to sync the preview to the scrub position.
  bool _isScrubbing = false;

  /// Flattened view of all clips across all tracks (for backward compat & orchestration).
  List<_TimelineClip> get _allClips => _tracks.expand((t) => t.clips).toList();

  // Music, titles, export format, undo/redo and saved projects.
  List<AudioAsset> _audioAssets = [];
  final TextEditingController _mediaSearchController = TextEditingController();
  double _editorLeftWidth = 220;
  double _editorRightWidth = 300;
  double _editorTimelineHeight = 220;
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
    _hub.kaggleStateCallback = _onKaggleStateChange;
    _hub.openProjectDialog = _openProject;
    _hub.saveProjectCallback = ({required bool saveAs}) => unawaited(_saveProject(saveAs: saveAs));
    _hub.newProjectCallback = _newProject;
    _hub.importMediaCallback = _pickAndUpload;
    _hub.importAudioCallback = _pickAndUploadAudio;
    unawaited(_loadAssets());
    unawaited(_loadExports());
    unawaited(_loadAudio());
    unawaited(_loadCharacterRepositoryCharacters());
    unawaited(_refreshBrainAiStatus());
    unawaited(_loadSavedProjectContext());
  }

  void _onKaggleStateChange(String kernelRef, String status) {
    if (!mounted) return;
    setState(() {
      _projectContext = _projectContext.copyWith(
        kaggleKernelRef: kernelRef,
        kaggleKernelStatus: status,
      );
    });
    unawaited(_saveProjectContext());
    // Auto-save the full project to backend disk so the kernel ref survives
    // an app restart even if browser storage is cleared (e.g. after a crash).
    if (status == 'queued') unawaited(_silentSaveProject());
  }

  /// Silently saves the full project to the backend without showing a dialog.
  /// Uses the current project name or falls back to a default.  Errors are
  /// swallowed — this is best-effort persistence on top of the context store.
  Future<void> _silentSaveProject() async {
    if (_projectBusy) return;
    final name =
        (_projectName != 'Untitled project' && _projectName.trim().isNotEmpty)
            ? _projectName
            : (_projectContext.projectName?.trim().isNotEmpty == true
                ? _projectContext.projectName!
                : 'My Film');
    setState(() => _projectBusy = true);
    try {
      final existing = _projectId;
      final body = jsonEncode({
        'name': name,
        'project': {
          ..._snapshot(),
          'story': _projectContext.currentStory,
          'shot_list': _projectContext.shotList,
          'movie_brain_context': _buildProjectContext()
              .copyWith(
                projectName: name,
                clearProjectId: existing == null,
              )
              .toJson(),
        },
      });
      final response = await (existing == null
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
      if (!mounted) return;
      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic> && decoded['id'] is String) {
          final id = decoded['id'] as String;
          setState(() {
            _projectId = id;
            _projectName = name;
            _projectContext = _buildProjectContext().copyWith(
              projectId: id,
              projectName: name,
            );
          });
          await _saveProjectContext();
        }
      }
    } on Object {
      // Auto-save is best-effort; silently ignore failures.
    } finally {
      if (mounted) setState(() => _projectBusy = false);
    }
  }

  Future<void> _refreshBrainAiStatus() async {
    final status = await _brainAi.status();
    if (mounted) setState(() => _brainAiStatus = status);
  }

  Future<void> _loadSavedProjectContext() async {
    try {
      final saved = await _projectContextStore.load();
      if (!mounted) return;
      setState(() {
        _projectContext = saved;
        _shotList = saved.shotList.map(BrainShot.fromJson).toList();
      });
      _pushMakeFilmStatus();
    } on Object {
      // No saved project yet, or storage unavailable (e.g. in tests).
    }
  }

  Future<void> _saveProjectContext() async {
    _pushMakeFilmStatus();
    try {
      await _projectContextStore.save(_projectContext);
    } on Object {
      // Saving is best effort; the in-memory project still works.
    }
  }

  void _pushMakeFilmStatus() {
    final ctx = _projectContext;
    final shots = ctx.shotList.map(BrainShot.fromJson).toList();
    final sheets = buildCharacterSheets(shots, _characterRepositoryCharacters);
    final status = MakeFilmStatus(
      hasStory: (ctx.currentStory ?? '').trim().isNotEmpty,
      characterCount: _characterRepositoryCharacters.length,
      sceneCount: ctx.scenes.length,
      shotCount: ctx.shotList.length,
      renderPackageId: ctx.renderPackageId,
      renderPackageCreatedAt: ctx.renderPackageCreatedAt,
      assetCountAfterPackage:
          (ctx.renderPackageId != null || ctx.kaggleKernelRef != null)
              ? _assets.length
              : 0,
      timelineClipCount: _allClips.length,
      kaggleKernelRef: ctx.kaggleKernelRef,
      kaggleKernelStatus: ctx.kaggleKernelStatus,
      shotList: ctx.shotList,
      characterSheets: sheets,
      projectTitle: ctx.projectName,
    );
    MovieBrainHub.instance.makeFilmStatusNotifier.value = status;
  }

  @override
  void dispose() {
    if (_hub.openProjectDialog == _openProject) _hub.openProjectDialog = null;
    if (_hub.saveProjectCallback != null) _hub.saveProjectCallback = null;
    if (_hub.newProjectCallback == _newProject) _hub.newProjectCallback = null;
    if (_hub.importMediaCallback == _pickAndUpload) _hub.importMediaCallback = null;
    if (_hub.importAudioCallback == _pickAndUploadAudio) _hub.importAudioCallback = null;
    _hub.removeListener(_onHubChanged);
    _hub.detach(this);
    for (final track in _tracks) {
      for (final clip in track.clips) {
        clip.dispose();
      }
    }
    _movieBrainController.dispose();
    _mediaSearchController.dispose();
    _autoEditTargetDurationController.dispose();
    _voiceTextController.dispose();
    _timelineFocus.dispose();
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
      _pushMakeFilmStatus();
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
    if (_allClips.any((clip) => clip.asset.id == asset.id)) {
      setState(
        () => _successMessage = '${asset.filename} is already in the sequence.',
      );
      return;
    }
    setState(() {
      _recordHistory();
      if (_selectedTrackIndex >= 0 && _selectedTrackIndex < _tracks.length) {
        final track = _tracks[_selectedTrackIndex];
        track.clips.add(
          _TimelineClip(
            id: _nextTimelineId++,
            asset: asset,
            trackIndex: track.id,
          ),
        );
      } else if (_tracks.isNotEmpty) {
        final track = _tracks.first;
        track.clips.add(
          _TimelineClip(
            id: _nextTimelineId++,
            asset: asset,
            trackIndex: track.id,
          ),
        );
      } else {
        // No tracks yet, create a default video track
        final track = _TimelineTrack(
          id: _nextTrackId++,
          type: TimelineTrackType.video,
          name: 'Video 1',
        );
        track.clips.add(
          _TimelineClip(
            id: _nextTimelineId++,
            asset: asset,
            trackIndex: track.id,
          ),
        );
        _tracks.add(track);
        _selectedTrackIndex = 0;
      }
      _successMessage = '${asset.filename} added to the edit sequence.';
    });
    _pushMakeFilmStatus();
  }

  void _removeFromTimeline(_TimelineClip clip) {
    setState(() {
      _recordHistory();
      final track = _tracks.firstWhere(
        (t) => t.id == clip.trackIndex,
        orElse: () => _tracks.first,
      );
      track.clips.removeWhere((item) => item.id == clip.id);
      clip.dispose();
    });
    _pushMakeFilmStatus();
  }

  void _reorderTimeline(int trackIndex, int oldIndex, int newIndex) {
    setState(() {
      _recordHistory();
      final track = _tracks[trackIndex];
      final clip = track.clips.removeAt(oldIndex);
      track.clips.insert(newIndex, clip);
    });
  }

  // Public method for testing reorder logic
  void reorderTimelineForTest(int trackIndex, int oldIndex, int newIndex) {
    _reorderTimeline(trackIndex, oldIndex, newIndex);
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
    if (_allClips.isEmpty) {
      _setExportError('Add at least one clip to the edit sequence.');
      return;
    }
    if (_allClips.any((clip) => !_isValidTrim(clip))) {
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
    for (final clip in _allClips)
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
  Future<Uri> _loadPreviewProxy(
    String assetId, {
    required bool reversed,
  }) async {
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
    for (var i = 0; i < _allClips.length; i++) {
      final clip = _allClips[i];
      final length = _clipMovieSeconds(clip);
      total += length;
      if (i < _allClips.length - 1 &&
          clip.effects.transition == ClipTransition.crossfade) {
        final next = _allClips[i + 1];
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
    'tracks': [
      for (final track in _tracks)
        {
          'id': track.id,
          'type': track.type.name,
          'name': track.name,
          'muted': track.muted,
          'solo': track.solo,
          'volume': track.volume,
          'height': track.height,
          'clips': [
            for (final clip in track.clips)
              {
                'id': clip.id,
                'asset_id': clip.asset.id,
                'filename': clip.asset.filename,
                'start': clip.startController.text,
                'end': clip.endController.text,
                'effects': clip.effects.toJson(),
              },
          ],
        },
    ],
    'selectedTrackIndex': _selectedTrackIndex,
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
    for (final track in _tracks) {
      for (final clip in track.clips) {
        clip.dispose();
      }
      track.clips.clear();
    }
    _tracks.clear();
    _nextTrackId = 0;

    // Check if this is the new tracks format or old timeline format
    final tracksData = snapshot['tracks'];
    final oldTimelineData = snapshot['timeline'];
    var maxId = _nextTimelineId - 1;
    var maxTrackId = 0;

    if (tracksData is List) {
      // New multi-track format
      for (final trackEntry in tracksData.whereType<Map<String, dynamic>>()) {
        final trackId = trackEntry['id'];
        final trackTypeName = trackEntry['type'];
        final trackType = trackTypeName == 'audio'
            ? TimelineTrackType.audio
            : TimelineTrackType.video;
        final track = _TimelineTrack(
          id: trackId is int ? trackId : _nextTrackId++,
          type: trackType,
          name: trackEntry['name'] ?? '',
          muted: trackEntry['muted'] == true,
          solo: trackEntry['solo'] == true,
          volume: (trackEntry['volume'] as num?)?.toDouble() ?? 1.0,
          height:
              (trackEntry['height'] as num?)?.toDouble() ??
              (trackType == TimelineTrackType.video ? 140.0 : 80.0),
        );
        if (track.id > maxTrackId) maxTrackId = track.id;
        final clipsData = trackEntry['clips'];
        if (clipsData is List) {
          for (final entry in clipsData.whereType<Map<String, dynamic>>()) {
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
            final id = rawId is int ? rawId : ++maxId;
            if (id > maxId) maxId = id;
            final effects = entry['effects'];
            final clip = _TimelineClip(
              id: id,
              asset: asset,
              trackIndex: track.id,
              effects: effects != null
                  ? ClipEffects.fromJson(effects as Map<String, dynamic>)
                  : ClipEffects(),
            );
            clip.startController.text = entry['start']?.toString() ?? '0.00';
            clip.endController.text =
                entry['end']?.toString() ??
                asset.durationSeconds.toStringAsFixed(2);
            track.clips.add(clip);
          }
        }
        _tracks.add(track);
      }
    } else if (oldTimelineData is List) {
      // Old single-track format - migrate to new format
      final track = _TimelineTrack(
        id: _nextTrackId++,
        type: TimelineTrackType.video,
        name: 'Video 1',
      );
      for (final entry in oldTimelineData.whereType<Map<String, dynamic>>()) {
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
        final id = rawId is int ? rawId : ++maxId;
        if (id > maxId) maxId = id;
        final effects = entry['effects'];
        final clip = _TimelineClip(
          id: id,
          asset: asset,
          trackIndex: track.id,
          effects: effects != null
              ? ClipEffects.fromJson(effects as Map<String, dynamic>)
              : ClipEffects(),
        );
        clip.startController.text = entry['start']?.toString() ?? '0.00';
        clip.endController.text =
            entry['end']?.toString() ??
            asset.durationSeconds.toStringAsFixed(2);
        track.clips.add(clip);
      }
      _tracks.add(track);
    }

    _nextTrackId = maxTrackId + 1;
    _nextTimelineId = maxId + 1;
    _selectedTrackIndex = (snapshot['selectedTrackIndex'] as int?) ?? 0;
    if (_selectedTrackIndex >= _tracks.length) _selectedTrackIndex = 0;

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
      for (final clip in _allClips)
        {
          'asset_id': clip.asset.id,
          'start_seconds': double.parse(clip.startController.text),
          'end_seconds': double.parse(clip.endController.text),
          ...clip.effects.toJson(),
        },
    ],
    'music': ?_music?.toExportJson(),
    'titles': [for (final title in _titles) title.toExportJson()],
    'settings': {
      'resolution': _exportPreset.resolution,
      'aspect': _exportPreset.aspect,
      'fit': _exportPreset.fit,
    },
    'cinematic': _exportPreset.cinematic.toJson(),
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
      return index < 0 ? null : _allClips[index];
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
        final clips = target == 'clip' ? [clipAt(a['clip'])] : _allClips;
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
        if (_allClips.isEmpty) return 'The sequence is empty.';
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
          if (fadeIn) _allClips.first.effects.fadeInSeconds = seconds;
          if (fadeOut) {
            _allClips.last.effects.fadeOutSeconds = seconds;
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
        if (_allClips.length < 2) return 'Transitions need at least two clips.';
        final style = ClipTransitionWire.parse(text('style') ?? 'crossfade');
        final seconds = clampDouble(number('seconds') ?? 1, 0.1, 3);
        final List<_TimelineClip> clips;
        if (a['clip'] == null) {
          clips = _allClips.sublist(0, _allClips.length - 1);
        } else {
          final clip = clipAt(a['clip']);
          if (clip == null || clip == _allClips.last) {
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
        if (_allClips.isEmpty) return 'The sequence is empty.';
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
          clips = List.of(_allClips);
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
      case 'add_still':
        final name = (text('asset') ?? '').toLowerCase();
        if (name.isEmpty) return 'Which image file should I add?';
        final asset = _assets.cast<MediaAsset?>().firstWhere(
          (a) => a!.filename.toLowerCase() == name,
          orElse: () => null,
        );
        if (asset == null) return "I can't find '$name' in the media library.";
        if (!asset.isStill) return "'${asset.filename}' is not a still image.";
        if (_allClips.any((c) => c.asset.id == asset.id)) {
          return '${asset.filename} is already in the sequence.';
        }
        final stillSeconds = (number('seconds') ?? 4.0).clamp(0.1, 60.0);
        final move = StillMoveExt.parse(text('move') ?? 'none');
        _edit(() {
          if (_tracks.isEmpty) {
            _tracks.add(_TimelineTrack(
              id: _nextTrackId++,
              type: TimelineTrackType.video,
            ));
          }
          final track = _tracks.first;
          final clip = _TimelineClip(
            id: _nextTimelineId++,
            asset: asset,
            trackIndex: track.id,
          );
          clip.endController.text = stillSeconds.toStringAsFixed(2);
          clip.effects.stillMove = move;
          track.clips.add(clip);
        });
        return null;
      case 'set_cinematic':
        _edit(() {
          final cin = _exportPreset.cinematic;
          final grade = a['color_grade'];
          _exportPreset.cinematic = cin.copyWith(
            colorGrade: (grade is String) ? grade : null,
            letterbox: a['letterbox'] as bool?,
            grain: a['grain'] as bool?,
            loudnessNormalize: a['loudness_normalize'] as bool?,
            fadeInSeconds: (a['fade_in_seconds'] as num?)?.toDouble(),
            fadeOutSeconds: (a['fade_out_seconds'] as num?)?.toDouble(),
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
    if (_subtitlesBusy || _allClips.isEmpty) return;
    if (_allClips.any((clip) => !_isValidTrim(clip))) {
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
    if (_allClips.isEmpty) return 'Add clips to the sequence first.';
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
      final existing = saveAs ? null : _projectId;
      final body = jsonEncode({
        'name': name,
        'project': {
          ..._snapshot(),
          'story': _projectContext.currentStory,
          'shot_list': _projectContext.shotList,
          'movie_brain_context': _buildProjectContext()
              .copyWith(
                projectName: name,
                clearProjectId: existing == null,
              )
              .toJson(),
        },
      });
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
        _projectContext = _buildProjectContext().copyWith(
          projectId: _projectId,
          projectName: name,
        );
        _projectDirty = false;
        _successMessage = 'Project "$name" saved.';
      });
      await _saveProjectContext();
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
        final savedContext = project['movie_brain_context'];
        final context = savedContext is Map<String, dynamic>
            ? MovieBrainProjectContext.fromJson(savedContext)
            : MovieBrainProjectContext(
                characters: _projectContext.characters,
                currentStory: story is String ? story : null,
                shotList: shots is List
                    ? shots.whereType<Map<String, dynamic>>().toList()
                    : const [],
              );
        _projectContext = context.copyWith(
          projectId: chosen,
          projectName: _projectName,
          assetIds: _assets.map((asset) => asset.id).toList(),
          audioAssetIds: _audioAssets.map((asset) => asset.id).toList(),
          hasMusic: _music != null,
          timelineClipIds: _allClips.map((clip) => clip.id).toList(),
          characters: _mergeCharacterSnapshots(
            context.characters,
            _charactersForContext,
          ),
        );
        _shotList = _projectContext.shotList.map(BrainShot.fromJson).toList();
        _successMessage = missing.isEmpty
            ? 'Opened "$_projectName".'
            : 'Opened "$_projectName". These clips are no longer in the media '
                  'library and were left out: ${missing.join(', ')}.';
      });
      await _saveProjectContext();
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
      _projectContext = MovieBrainProjectContext(
        characters: _mergeCharacterSnapshots(
          _projectContext.characters,
          _charactersForContext,
        ),
      );
      _shotList = const [];
      _projectDirty = false;
      _successMessage =
          'Started a new project. Your media library is unchanged.';
    });
    unawaited(_saveProjectContext());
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
    if (index < 0 || index >= _allClips.length) return;
    final clip = _allClips[index];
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
  List<_TimelineClip> get timeline => _allClips;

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
          onSceneCharacterAdded: _brainAddCharacterToScene,
        ),
      )
      ..registerAdapter(
        ExportAdapter(
          client: _client,
          startExport: performExport,
          isTimelineEmpty: () => _allClips.isEmpty,
        ),
      )
      ..registerAdapter(
        TimelineAdapter(
          timelineLength: () => _planTimelineSnapshot.isEmpty
              ? _allClips.length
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
      )
      ..registerAdapter(MakeFilmAdapter())
      ..registerAdapter(VoiceoverAdapter(import: _brainImportVoiceover))
      ..registerAdapter(VfxAdapter(
        resolveClipAssetId: (pos) {
          final clips = _allClips;
          if (pos < 1 || pos > clips.length) return null;
          return clips[pos - 1].asset.id;
        },
      ))
      ..registerAdapter(SmartVlogAdapter(
        applyEdit: _applyProjectEdit,
        requestVoiceover: (text, voiceId) async {
          final step = BrainVoiceoverStep(
            id: 'vo_smart_\${DateTime.now().millisecondsSinceEpoch}',
            text: text,
            voiceId: voiceId,
          );
          final adapter = VoiceoverAdapter(import: _brainImportVoiceover);
          final result = await adapter.execute(step, _buildProjectContext());
          return result.status == ExecutionStatus.failed ? result.message : null;
        },
      ));
  }


  /// Downloads a synthesised voiceover from the backend voice cache and
  /// uploads it to the audio library so it appears in the Music tab.
  /// Returns an error string on failure, null on success.
  Future<String?> _brainImportVoiceover({
    required String downloadUrl,
    required String suggestedName,
  }) async {
    try {
      // Download the MP3 from the voice cache endpoint
      final dlResponse = await _client
          .get(Uri.parse(downloadUrl))
          .timeout(const Duration(seconds: 60));
      if (dlResponse.statusCode != 200) {
        return 'Voice download failed (${dlResponse.statusCode}).';
      }
      final bytes = dlResponse.bodyBytes;
      if (bytes.isEmpty) return 'Voice download returned empty audio.';

      // Upload to the audio library as a named MP3
      final filename = '${suggestedName.replaceAll(RegExp(r'[^\w\s\-–—]'), '')}.mp3';
      final request = http.MultipartRequest('POST', ApiConfig.audioCollectionUri)
        ..files.add(
          http.MultipartFile.fromBytes(
            'file',
            bytes,
            filename: filename,
          ),
        );
      final streamed = await _client
          .send(request)
          .timeout(const Duration(minutes: 2));
      final response = await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 201) {
        return _responseError(response);
      }
      if (!mounted) return null;
      await _loadAudio();
      return null; // success
    } on http.ClientException catch (e) {
      return 'Network error importing voiceover: $e';
    } on TimeoutException {
      return 'Voiceover import timed out.';
    } catch (e) {
      return 'Voiceover import failed: $e';
    }
  }

  Future<String?> _brainAddCharacterToScene(
    String characterName,
    String sceneTitle,
  ) async {
    final sceneIndex = _projectContext.scenes.indexWhere(
      (scene) => scene.title.toLowerCase() == sceneTitle.toLowerCase(),
    );
    if (sceneIndex < 0) return 'Scene "$sceneTitle" was not found.';
    final scene = _projectContext.scenes[sceneIndex];
    if (scene.characterNames.any(
      (name) => name.toLowerCase() == characterName.toLowerCase(),
    )) {
      return null;
    }

    final updatedScene = ScenePlanningSnapshot(
      id: scene.id,
      title: scene.title,
      description: scene.description,
      location: scene.location,
      timeOfDay: scene.timeOfDay,
      mood: scene.mood,
      characterNames: [...scene.characterNames, characterName],
    );
    final updatedContext = _projectContext.copyWith(
      scenes: [
        for (var index = 0; index < _projectContext.scenes.length; index++)
          if (index == sceneIndex)
            updatedScene
          else
            _projectContext.scenes[index],
      ],
    );
    final saved = await _projectContextStore.save(updatedContext);
    if (!saved) return 'The scene update could not be saved.';
    if (!mounted) return 'The Movie Editor closed before the scene updated.';
    setState(() => _projectContext = updatedContext);
    _pushMakeFilmStatus();
    return null;
  }

  /// Current timeline index of the clip that was at [planIndex] when the
  /// plan was made, or -1 if that clip is gone.
  int _currentIndexForPlanIndex(int planIndex) {
    if (_planTimelineSnapshot.isEmpty) {
      return planIndex >= 0 && planIndex < _allClips.length ? planIndex : -1;
    }
    if (planIndex < 0 || planIndex >= _planTimelineSnapshot.length) return -1;
    final id = _planTimelineSnapshot[planIndex];
    return _allClips.indexWhere((clip) => clip.id == id);
  }

  String? _brainRemoveClip(int planIndex) {
    final index = _currentIndexForPlanIndex(planIndex);
    if (index < 0) return 'That clip is no longer in the sequence.';
    _removeFromTimeline(_allClips[index]);
    return null;
  }

  String? _brainMoveClip(int planIndex, int toIndex) {
    final index = _currentIndexForPlanIndex(planIndex);
    if (index < 0) return 'That clip is no longer in the sequence.';
    final target = toIndex.clamp(0, _allClips.length - 1);
    // For moving clips, we need to know which track the clip is on
    final clip = _allClips[index];
    final trackIndex = _tracks.indexWhere((t) => t.id == clip.trackIndex);
    if (trackIndex >= 0) {
      _reorderTimeline(trackIndex, index, target);
    }
    return null;
  }

  String? _brainSplitClip(int planIndex, double atSeconds) {
    final index = _currentIndexForPlanIndex(planIndex);
    if (index < 0) return 'That clip is no longer in the sequence.';
    final clip = _allClips[index];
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
              trackIndex: clip.trackIndex,
              effects: clip.effects.copy(),
            )
            ..startController.text = atSeconds.toStringAsFixed(2)
            ..endController.text = end.toStringAsFixed(2);
      final track = _tracks.firstWhere(
        (t) => t.id == clip.trackIndex,
        orElse: () => _tracks.first,
      );
      track.clips.insert(index + 1, second);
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
        for (var i = 0; i < _allClips.length; i++)
          {
            'position': i + 1,
            'filename': _allClips[i].asset.filename,
            'start_seconds':
                double.tryParse(_allClips[i].startController.text) ?? 0,
            'end_seconds':
                double.tryParse(_allClips[i].endController.text) ??
                _allClips[i].asset.durationSeconds,
            'source_duration_seconds': _allClips[i].asset.durationSeconds,
            'speed': _allClips[i].effects.speed,
            'reversed': _allClips[i].effects.reversed,
          },
      ],
      'characters': _characterRepositoryCharacters.map((c) => c.name).toList(),
      'workspace': _hub.activeWorkspace,
      'selected_assets': _assets
          .where((asset) => _autoEditSelectedIds.contains(asset.id))
          .map((asset) => asset.filename)
          .toList(),
      'recent_instructions': List<String>.of(_hub.recentInstructions),
      'has_story': (_projectContext.currentStory ?? '').trim().isNotEmpty,
      if (_projectContext.genre != null) 'story_genre': _projectContext.genre,
      if (_projectContext.projectName != null && _projectContext.projectName!.isNotEmpty)
        'story_title': _projectContext.projectName,
      'story': _projectContext.currentStory,
      'scenes': _projectContext.scenes.map((scene) => scene.toJson()).toList(),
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
      audioAssetIds: _audioAssets.map((a) => a.id).toList(),
      hasMusic: _music != null,
      timelineClipIds: _allClips.map((c) => c.id).toList(),
      characters: _mergeCharacterSnapshots(
        _projectContext.characters,
        _charactersForContext,
      ),
    );
  }

  List<CharacterProfileSnapshot> _mergeCharacterSnapshots(
    List<CharacterProfileSnapshot> saved,
    List<CharacterProfileSnapshot> current,
  ) {
    final currentById = {for (final character in current) character.id: character};
    return [
      ...saved.where((character) => !currentById.containsKey(character.id)),
      ...currentById.values,
    ];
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
        _pushMakeFilmStatus();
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
    final snapshot = _allClips.map((c) => c.id).toList();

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
          onProgress: (message) => _showMovieBrainStatus(message),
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
                // Animated status dot
                AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isExecuting
                        ? Colors.orangeAccent
                        : isThinking
                            ? Colors.amber
                            : pending
                                ? Colors.blueAccent
                                : colorScheme.primary.withValues(alpha: 0.6),
                    boxShadow: (isThinking || isExecuting) ? [
                      BoxShadow(
                        color: (isExecuting ? Colors.orangeAccent : Colors.amber)
                            .withValues(alpha: 0.6),
                        blurRadius: 8,
                        spreadRadius: 2,
                      ),
                    ] : null,
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.auto_awesome, color: colorScheme.primary, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    isExecuting
                        ? 'MOVIE BRAIN — Executing...'
                        : isThinking
                            ? 'MOVIE BRAIN — Thinking...'
                            : pending
                                ? 'MOVIE BRAIN — Plan ready!'
                                : 'MOVIE BRAIN',
                    style: TextStyle(
                      color: isExecuting
                          ? Colors.orangeAccent
                          : isThinking
                              ? Colors.amber
                              : colorScheme.primary,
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
              pending
                  ? 'Review and approve the plan below.'
                  : 'Tell Movie Brain what to do. You approve every change before it runs.',
              style: TextStyle(color: Colors.white60, fontSize: 12),
            ),
            const SizedBox(height: 8),
            _buildBrainAiRow(colorScheme),
            const SizedBox(height: 10),
            TextField(
              key: const Key('movieBrainInput'),
              controller: _movieBrainController,
              minLines: 2,
              maxLines: 4,
              style: const TextStyle(fontSize: 14, color: Colors.white),
              decoration: InputDecoration(
                hintText: 'e.g. "Make it stunning" or "Remove the last clip"',
                hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                isDense: false,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.06),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFFCFB25A), width: 1.5),
                ),
              ),
              onSubmitted: (_) => _runMovieBrain(),
            ),
            const SizedBox(height: 8),
            // Quick action chips
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in const [
                  ('✨ Make it stunning', 'Make it stunning'),
                  ('🎵 Add music',        'Add music'),
                  ('💬 Add subtitles',    'Add subtitles'),
                  ('🎬 Export movie',     'Export movie'),
                  ('🌅 Add fade',         'Add fade'),
                  ('↩ Undo',             'Undo'),
                ])
                  ActionChip(
                    label: Text(entry.$1, style: const TextStyle(fontSize: 11)),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                    visualDensity: VisualDensity.compact,
                    onPressed: (isExecuting || isThinking || pending)
                        ? null
                        : () {
                            _movieBrainController.text = entry.$2;
                            _runMovieBrain();
                          },
                  ),
              ],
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
                  FilledButton.icon(
                    onPressed: () => _confirmMovieBrainPlan(),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Confirm', style: TextStyle(fontWeight: FontWeight.w600)),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton.icon(
                    onPressed: _cancelMovieBrainPlan,
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Cancel'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: const BorderSide(color: Colors.redAccent, width: 1),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                  ),
                ],
              ],
            ),
            if (pending && _pendingPlan != null) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.blueAccent.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.blueAccent.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '📋  ${_pendingPlan!.summary}',
                      style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.8),
                          fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    ..._pendingPlan!.steps.asMap().entries.map((e) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${e.key + 1}. ',
                                style: const TextStyle(fontSize: 11,
                                    color: Colors.white38, fontWeight: FontWeight.bold)),
                            Expanded(
                              child: Text(
                                e.value.description,
                                style: const TextStyle(fontSize: 11, color: Colors.white60),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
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
      final enrichedShots = enrichShotsWithSceneCharacters(
        _shotList, _projectContext.scenes,
      );
      final characterSheets = buildCharacterSheets(
        enrichedShots, _characterRepositoryCharacters,
      );

      final response = await _client
          .post(
            ApiConfig.renderPackagesUri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({
              'title': _projectContext.projectName ?? 'Untitled Movie',
              'shots': enrichedShots.map((s) => s.toJson()).toList(),
              if (characterSheets.isNotEmpty) 'character_sheets': characterSheets,
            }),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 201) {
        throw _MediaRequestException(_responseError(response));
      }
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final pkgId = decoded['package_id'];
        if (pkgId is String) {
          _projectContext = _projectContext.copyWith(
            renderPackageId: pkgId,
            renderPackageCreatedAt: DateTime.now(),
          );
          await _saveProjectContext();
        }
      }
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
        if (_allClips.any((clip) => clip.asset.id == asset.id)) {
          continue;
        }
        final clip = _TimelineClip(
          id: _nextTimelineId++,
          asset: asset,
          trackIndex:
              _selectedTrackIndex >= 0 && _selectedTrackIndex < _tracks.length
              ? _tracks[_selectedTrackIndex].id
              : (_tracks.isNotEmpty ? _tracks.first.id : 0),
        );
        clip.startController.text = segment.startSeconds.toStringAsFixed(2);
        clip.endController.text = segment.endSeconds.toStringAsFixed(2);
        int targetTrackId;
        if (_selectedTrackIndex >= 0 && _selectedTrackIndex < _tracks.length) {
          targetTrackId = _tracks[_selectedTrackIndex].id;
        } else if (_tracks.isNotEmpty) {
          targetTrackId = _tracks.first.id;
        } else {
          // No tracks yet, create a default video track
          final track = _TimelineTrack(
            id: _nextTrackId++,
            type: TimelineTrackType.video,
            name: 'Video 1',
          );
          _tracks.add(track);
          targetTrackId = track.id;
          _selectedTrackIndex = 0;
        }
        final targetTrack = _tracks.firstWhere((t) => t.id == targetTrackId);
        targetTrack.clips.add(clip);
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
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const [
          'mp4', 'mov', 'mkv', 'avi', 'wmv', 'webm', 'm4v', 'mpeg', 'mpg',
          'png', 'jpg', 'jpeg', 'gif', 'bmp', 'webp', 'tiff', 'tif',
        ],
      );
      if (result.isEmpty) return;

      final file = result.single;
      final size = await file.length();
      if (size == null || size == 0) {
        _setError('The selected file is empty or could not be read.');
        return;
      }
      if (size > MediaLibraryScreen.maxUploadBytes) {
        _setError('Choose a file smaller than 250 MB.');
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
    if (widget.workspaceMode == MediaLibraryWorkspaceMode.legacy) {
      return _buildLegacyEditorBody();
    }
    if (widget.workspaceMode == MediaLibraryWorkspaceMode.media) {
      return _buildMediaWorkspace();
    }
    if (widget.workspaceMode == MediaLibraryWorkspaceMode.audio) {
      return _buildAudioWorkspace();
    }
    return _buildEditorWorkspace();
  }

  Widget _buildEditorWorkspace() {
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
            toolbarHeight: 44,
            leading: widget.onBackToDashboard != null
                ? IconButton(
                    key: const Key('backToDashboardButton'),
                    tooltip: 'Back to dashboard',
                    icon: const Icon(Icons.arrow_back),
                    onPressed: widget.onBackToDashboard,
                  )
                : null,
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
              IconButton(
                tooltip: 'Refresh editor',
                onPressed: _isLoading ? null : _refreshLibrary,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: Column(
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
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 900;
                    final leftWidth = compact
                        ? 180.0
                        : _editorLeftWidth.clamp(180, 320).toDouble();
                    final rightWidth = compact
                        ? 220.0
                        : _editorRightWidth.clamp(240, 380).toDouble();
                    return Row(
                      children: [
                        if (!compact)
                          SizedBox(
                            width: leftWidth,
                            child: _buildEditorMediaPanel(),
                          ),
                        if (!compact)
                          MouseRegion(
                            cursor: SystemMouseCursors.resizeLeftRight,
                            child: GestureDetector(
                              onHorizontalDragUpdate: (details) {
                                setState(() {
                                  _editorLeftWidth =
                                      (_editorLeftWidth + details.delta.dx)
                                          .clamp(180, 320)
                                          .toDouble();
                                });
                              },
                              child: const VerticalDivider(
                                width: 5,
                                thickness: 1,
                              ),
                            ),
                          ),
                        Expanded(
                          child: Column(
                            children: [
                              Expanded(
                                flex: 3,
                                child: ColoredBox(
                                  color: Colors.black,
                                  child: _allClips.isEmpty
                                      ? const Center(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.movie_outlined,
                                                size: 48,
                                                color: Colors.white38,
                                              ),
                                              SizedBox(height: 8),
                                              Text(
                                                'Preview Monitor',
                                                style: TextStyle(
                                                  color: Colors.white60,
                                                ),
                                              ),
                                              Text(
                                                'Add a clip to begin preview',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  color: Colors.white38,
                                                ),
                                              ),
                                            ],
                                          ),
                                        )
                                      : TimelinePreview(
                                          clips: _previewClips,
                                          titles: _titles,
                                          subtitles: _subtitles,
                                          preset: _exportPreset,
                                          loadProxy: _loadPreviewProxy,
                                          videoFactory:
                                              widget.previewVideoFactory,
                                          musicTrack: _music,
                                          musicBaseUrl: ApiConfig.baseUrl,
                                        ),
                                ),
                              ),
                              MouseRegion(
                                cursor: SystemMouseCursors.resizeUpDown,
                                child: GestureDetector(
                                  onVerticalDragUpdate: (details) {
                                    setState(() {
                                      _editorTimelineHeight =
                                          (_editorTimelineHeight -
                                                  details.delta.dy)
                                              .clamp(150, 360)
                                              .toDouble();
                                    });
                                  },
                                  child: const Divider(height: 5, thickness: 1),
                                ),
                              ),
                              SizedBox(
                                height: _editorTimelineHeight,
                                child: ColoredBox(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerLowest,
                                  child: _allClips.isEmpty
                                      ? const Center(
                                          child: Text(
                                            'Drop or add clips to the timeline',
                                          ),
                                        )
                                      : _buildMultiTrackTimeline(),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (!compact)
                          MouseRegion(
                            cursor: SystemMouseCursors.resizeLeftRight,
                            child: GestureDetector(
                              onHorizontalDragUpdate: (details) {
                                setState(() {
                                  _editorRightWidth =
                                      (_editorRightWidth + details.delta.dx)
                                          .clamp(240, 380)
                                          .toDouble();
                                });
                              },
                              child: const VerticalDivider(
                                width: 5,
                                thickness: 1,
                              ),
                            ),
                          ),
                        if (!compact)
                          SizedBox(
                            width: rightWidth,
                            child: _buildEditorInspector(),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLegacyEditorBody() {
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
                          inTimeline: _allClips.any(
                            (clip) => clip.asset.id == asset.id,
                          ),
                          onAdd: () => _addToTimeline(asset),
                        ),
                      ),
                  const SizedBox(height: 18),
                  _sectionHeading(
                    'EDIT SEQUENCE',
                    '${_allClips.length} clips across ${_tracks.length} tracks',
                  ),
                  _buildZoomControls(),
                  if (_allClips.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 22),
                      child: Text(
                        'Add clips from the Media Library (left panel) to build your sequence. Or tell Movie Brain: "Add all clips to timeline"',
                      ),
                    )
                  else
                    Focus(
                      focusNode: _timelineFocus,
                      onKeyEvent: _onTimelineKey,
                      child: GestureDetector(
                        onTap: () => _timelineFocus.requestFocus(),
                        child: _buildMultiTrackTimeline(),
                      ),
                    ),
                  if (_allClips.isNotEmpty && !widget.multiTrackEnabled)
                    for (var i = 0; i < _allClips.length; i++)
                      ClipEffectsEditor(
                        clipId: _allClips[i].id,
                        effects: _allClips[i].effects,
                        isLast: i == _allClips.length - 1,
                        isStill: _allClips[i].asset.isStill,
                        actions: _editActions,
                        trimmedSeconds:
                            (double.tryParse(
                                      _allClips[i].endController.text,
                                    ) ??
                                    _allClips[i].asset.durationSeconds) -
                                (double.tryParse(
                                      _allClips[i].startController.text,
                                    ) ??
                                    0),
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
                    onTimeChanged: (t) {
                      if (!_isScrubbing) setState(() => _playheadSeconds = t);
                    },
                    scrubSeconds: _isScrubbing ? _playheadSeconds : null,
                    musicTrack: _music,
                    musicBaseUrl: ApiConfig.baseUrl,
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
                    enabled: _allClips.isNotEmpty,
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
                    enabled: _allClips.isNotEmpty,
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

  Widget _buildEditorMediaPanel() {
    final query = _mediaSearchController.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? _assets
        : _assets
              .where((asset) => asset.filename.toLowerCase().contains(query))
              .toList();

    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        children: [
          Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
            child: const Text(
              'MEDIA',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.1,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              controller: _mediaSearchController,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Search media',
                prefixIcon: Icon(Icons.search, size: 16),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                ? const _EmptyLibrary()
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final asset = filtered[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _MediaAssetCard(
                          asset: asset,
                          inTimeline: _allClips.any(
                            (clip) => clip.asset.id == asset.id,
                          ),
                          onAdd: () => _addToTimeline(asset),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isUploading
                    ? null
                    : () => unawaited(_pickAndUpload()),
                icon: _isUploading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add, size: 16),
                label: Text(_isUploading ? 'Importing...' : 'Import video'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEditorInspector() {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: DefaultTabController(
        length: 5,
        child: Column(
          children: [
            const TabBar(
              isScrollable: true,
              labelPadding: EdgeInsets.symmetric(horizontal: 10),
              tabs: [
                Tab(text: 'Sequence'),
                Tab(text: 'Audio'),
                Tab(text: 'Titles'),
                Tab(text: 'Subs'),
                Tab(text: 'Brain'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  ListView(
                    padding: const EdgeInsets.all(10),
                    children: [
                      Text(
                        '${_allClips.length} clips · ${_tracks.length} tracks',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildExportPanel(),
                    ],
                  ),
                  ListView(
                    padding: const EdgeInsets.all(8),
                    children: [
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
                    ],
                  ),
                  ListView(
                    padding: const EdgeInsets.all(8),
                    children: [
                      TitlesPanel(
                        titles: _titles,
                        enabled: _allClips.isNotEmpty,
                        onAdd: (kind) => unawaited(_addTitleFromUi(kind)),
                        onEdit: (title) => unawaited(_editTitleFromUi(title)),
                        onDelete: (title) => _edit(
                          () => _titles.removeWhere((t) => t.id == title.id),
                        ),
                      ),
                    ],
                  ),
                  ListView(
                    padding: const EdgeInsets.all(8),
                    children: [
                      SubtitlesPanel(
                        lines: _subtitles,
                        language: _subtitleLanguage,
                        burnIn: _burnSubtitles,
                        busy: _subtitlesBusy,
                        status: _subtitleStatus,
                        statusIsError: _subtitleStatusIsError,
                        enabled: _allClips.isNotEmpty,
                        onLanguage: (value) =>
                            setState(() => _subtitleLanguage = value),
                        onGenerate: () => unawaited(_generateSubtitles()),
                        onDownload: () => unawaited(_downloadSrt()),
                        onAddLine: _addSubtitleLine,
                        onBurnIn: (value) =>
                            _edit(() => _burnSubtitles = value),
                        onDelete: (line) =>
                            _edit(() => _subtitles.remove(line)),
                        actions: _editActions,
                      ),
                    ],
                  ),
                  _buildMovieBrainPanel(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMediaWorkspace() {
    final query = _mediaSearchController.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? _assets
        : _assets
              .where((asset) => asset.filename.toLowerCase().contains(query))
              .toList();

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 44,
        title: const Text('Media Library'),
        actions: [
          IconButton(
            tooltip: 'Refresh media',
            onPressed: _isLoading ? null : _refreshLibrary,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _mediaSearchController,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Search clips',
                      prefixIcon: Icon(Icons.search, size: 16),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _isUploading
                      ? null
                      : () => unawaited(_pickAndUpload()),
                  icon: const Icon(Icons.upload_file, size: 16),
                  label: Text(_isUploading ? 'Importing...' : 'Import video'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                ? const _EmptyLibrary()
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final count = constraints.maxWidth >= 1100
                          ? 4
                          : constraints.maxWidth >= 760
                          ? 3
                          : constraints.maxWidth >= 520
                          ? 2
                          : 1;
                      return GridView.builder(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: count,
                          mainAxisExtent: 148,
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final asset = filtered[index];
                          return _MediaAssetCard(
                            asset: asset,
                            inTimeline: _allClips.any(
                              (clip) => clip.asset.id == asset.id,
                            ),
                            onAdd: () => _addToTimeline(asset),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  // ── Audio workspace state ───────────────────────────────────────────────────
  int _audioTab = 0; // 0 = Music, 1 = Voice

  // Voice synthesis state
  final _voiceTextController = TextEditingController();
  String _voiceId = 'en-US-AriaNeural';
  bool _voiceSynthesising = false;
  String? _voiceError;
  String? _voiceResultUrl;

  static const List<Map<String, String>> _voiceOptions = [
    {'id': 'ta-IN-PallaviNeural',  'label': 'Tamil — Female (Pallavi)',  'lang': 'ta'},
    {'id': 'ta-IN-ValluvarNeural', 'label': 'Tamil — Male (Valluvar)',   'lang': 'ta'},
    {'id': 'en-US-AriaNeural',     'label': 'English — Female (Aria)',   'lang': 'en'},
    {'id': 'en-US-GuyNeural',      'label': 'English — Male (Guy)',      'lang': 'en'},
  ];

  Future<void> _synthesiseVoice() async {
    final text = _voiceTextController.text.trim();
    if (text.isEmpty) return;
    setState(() { _voiceSynthesising = true; _voiceError = null; _voiceResultUrl = null; });
    try {
      final resp = await http.post(
        ApiConfig.resolve('/voice/synthesise'),
        headers: {'Content-Type': 'application/json'},
        body: '{"text":${_jsonStr(text)},"voice_id":"$_voiceId"}',
      ).timeout(const Duration(seconds: 60));
      if (resp.statusCode == 201) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        setState(() => _voiceResultUrl = ApiConfig.resolve(data['download_url'] as String).toString());
      } else {
        final detail = (jsonDecode(resp.body) as Map?)?['detail'] as String? ?? resp.body;
        setState(() => _voiceError = detail);
      }
    } catch (e) {
      setState(() => _voiceError = e.toString());
    } finally {
      setState(() => _voiceSynthesising = false);
    }
  }

  static String _jsonStr(String s) {
    final escaped = s.replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll('\n', '\\n');
    return '"$escaped"';
  }

  Widget _buildAudioWorkspace() {
    return DefaultTabController(
      length: 2,
      initialIndex: _audioTab,
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 44,
          title: const Text('Audio Studio'),
          actions: [
            if (_audioTab == 0)
              IconButton(
                tooltip: 'Import audio',
                onPressed: _isUploadingAudio ? null : () => unawaited(_pickAndUploadAudio()),
                icon: _isUploadingAudio
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.add),
              ),
          ],
          bottom: TabBar(
            onTap: (i) => setState(() => _audioTab = i),
            tabs: const [
              Tab(text: 'Music'),
              Tab(text: 'Voice Synthesis'),
            ],
          ),
        ),
        body: TabBarView(
          physics: const NeverScrollableScrollPhysics(),
          children: [
            // ── Music tab ──────────────────────────────────────────────────
            ListView(
              padding: const EdgeInsets.all(12),
              children: [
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
              ],
            ),
            // ── Voice Synthesis tab ────────────────────────────────────────
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // TEST warning banner
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A1200),
                    border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.5)),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 14, color: Colors.orangeAccent),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'TEST — Uses unofficial Microsoft Edge TTS API (free, no key). '
                          'Not licensed for monetised uploads. For final release, use a licensed TTS.',
                          style: TextStyle(fontSize: 11, color: Colors.orangeAccent, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Voice', style: TextStyle(fontSize: 11, color: Colors.white54)),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  value: _voiceId,
                  dropdownColor: const Color(0xFF1E1E2A),
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: const BorderSide(color: Color(0xFFCFB25A)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  items: _voiceOptions.map((v) => DropdownMenuItem(
                    value: v['id'],
                    child: Text(v['label']!),
                  )).toList(),
                  onChanged: (v) { if (v != null) setState(() => _voiceId = v); },
                ),
                const SizedBox(height: 12),
                const Text('Text to speak', style: TextStyle(fontSize: 11, color: Colors.white54)),
                const SizedBox(height: 4),
                TextField(
                  controller: _voiceTextController,
                  maxLines: 5,
                  style: const TextStyle(fontSize: 12, color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Enter text here…',
                    hintStyle: const TextStyle(fontSize: 12, color: Colors.white38),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: const BorderSide(color: Color(0xFFCFB25A)),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  icon: _voiceSynthesising
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                      : const Icon(Icons.record_voice_over, size: 16),
                  label: Text(_voiceSynthesising ? 'Generating…' : 'Generate Voice'),
                  onPressed: _voiceSynthesising ? null : _synthesiseVoice,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFCFB25A),
                    foregroundColor: Colors.black87,
                    minimumSize: const Size(140, 36),
                  ),
                ),
                if (_voiceError != null) ...[
                  const SizedBox(height: 8),
                  Text(_voiceError!, style: const TextStyle(fontSize: 11, color: Color(0xFFEF5350))),
                ],
                if (_voiceResultUrl != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A1A0A),
                      border: Border.all(color: const Color(0xFF1A4A1A)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline, size: 14, color: Color(0xFF66BB6A)),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text('Voice generated!', style: TextStyle(fontSize: 11, color: Color(0xFF66BB6A))),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.download, size: 13),
                          label: const Text('Download MP3', style: TextStyle(fontSize: 11)),
                          onPressed: () => launchUrl(Uri.parse(_voiceResultUrl!), mode: LaunchMode.externalApplication),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF66BB6A),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: Size.zero,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ],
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

  /// Zoom controls bar: − / zoom% / + and playhead time display.
  /// Handle keyboard shortcuts when the timeline area has focus.
  /// Space = seek to 0 / reset playhead; +/= = zoom in; - = zoom out;
  /// Arrow keys = step playhead by 1 s (Shift = 5 s).
  KeyEventResult _onTimelineKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final step = shift ? 5.0 : 1.0;
    final total = _movieSeconds;

    if (key == LogicalKeyboardKey.space) {
      // Reset playhead to 0 (play/pause handled by preview player separately)
      setState(() => _playheadSeconds = 0.0);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      setState(() => _playheadSeconds =
          (_playheadSeconds - step).clamp(0.0, total));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      setState(() => _playheadSeconds =
          (_playheadSeconds + step).clamp(0.0, total));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.equal || key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.numpadAdd) {
      setState(() => _secondsPerPixel =
          (_secondsPerPixel / 1.3).clamp(1 / 300.0, 2.0));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      setState(() => _secondsPerPixel =
          (_secondsPerPixel * 1.3).clamp(1 / 300.0, 2.0));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.home) {
      setState(() => _playheadSeconds = 0.0);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.end) {
      setState(() => _playheadSeconds = total);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _buildZoomControls() {
    final zoom = (_secondsPerPixel > 0)
        ? (1.0 / 30.0 / _secondsPerPixel * 100).round()
        : 100;
    final total = _allClips.fold<double>(
      0.0,
      (s, c) => s + ((double.tryParse(c.endController.text) ?? c.asset.durationSeconds) -
                     (double.tryParse(c.startController.text) ?? 0.0)),
    );
    final timeStr = total > 0
        ? '${(_playheadSeconds ~/ 60).toString().padLeft(2, '0')}:'
          '${(_playheadSeconds % 60).toStringAsFixed(1).padLeft(4, '0')}'
          ' / '
          '${(total ~/ 60).toString().padLeft(2, '0')}:'
          '${(total % 60).toStringAsFixed(1).padLeft(4, '0')}'
        : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          const SizedBox(width: 4),
          Tooltip(
            message: 'Zoom out timeline',
            child: IconButton(
              key: const Key('timelineZoomOut'),
              icon: const Icon(Icons.zoom_out, size: 18),
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() {
                _secondsPerPixel = (_secondsPerPixel * 1.5).clamp(1 / 300.0, 2.0);
              }),
            ),
          ),
          Text(
            '$zoom%',
            style: const TextStyle(fontSize: 11, fontFeatures: [FontFeature.tabularFigures()]),
          ),
          Tooltip(
            message: 'Zoom in timeline',
            child: IconButton(
              key: const Key('timelineZoomIn'),
              icon: const Icon(Icons.zoom_in, size: 18),
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() {
                _secondsPerPixel = (_secondsPerPixel / 1.5).clamp(1 / 300.0, 2.0);
              }),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: 'Reset zoom to 100%',
            child: InkWell(
              key: const Key('timelineZoomReset'),
              onTap: () => setState(() => _secondsPerPixel = 1.0 / 30.0),
              borderRadius: BorderRadius.circular(4),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text('1:1', style: TextStyle(fontSize: 11)),
              ),
            ),
          ),
          const Spacer(),
          if (timeStr.isNotEmpty)
            Text(
              timeStr,
              key: const Key('timelinePlayhead'),
              style: const TextStyle(
                fontSize: 11,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _buildMultiTrackTimeline() {
    return _MultiTrackTimeline(
      tracks: _tracks,
      selectedTrackIndex: _selectedTrackIndex,
      secondsPerPixel: _secondsPerPixel,
      onTrackSelect: (index) {
        setState(() => _selectedTrackIndex = index);
      },
      onTrackNameChanged: (trackIndex, name) {
        setState(() {
          _tracks[trackIndex].name = name;
        });
      },
      onTrackMuteToggle: (trackIndex) {
        setState(() {
          _tracks[trackIndex].muted = !_tracks[trackIndex].muted;
        });
      },
      onTrackSoloToggle: (trackIndex) {
        setState(() {
          _tracks[trackIndex].solo = !_tracks[trackIndex].solo;
        });
      },
      onTrackVolumeChanged: (trackIndex, volume) {
        setState(() {
          _tracks[trackIndex].volume = volume;
        });
      },
      onTrackDelete: (trackIndex) {
        setState(() {
          _recordHistory();
          for (final clip in _tracks[trackIndex].clips) {
            clip.dispose();
          }
          _tracks.removeAt(trackIndex);
          if (_selectedTrackIndex >= _tracks.length) {
            _selectedTrackIndex = _tracks.isEmpty ? 0 : _tracks.length - 1;
          }
        });
      },
      onTrackMoveUp: (trackIndex) {
        setState(() {
          _recordHistory();
          if (trackIndex > 0) {
            final track = _tracks.removeAt(trackIndex);
            _tracks.insert(trackIndex - 1, track);
            if (_selectedTrackIndex == trackIndex) {
              _selectedTrackIndex = trackIndex - 1;
            } else if (_selectedTrackIndex == trackIndex - 1) {
              _selectedTrackIndex = trackIndex;
            }
          }
        });
      },
      onTrackMoveDown: (trackIndex) {
        setState(() {
          _recordHistory();
          if (trackIndex < _tracks.length - 1) {
            final track = _tracks.removeAt(trackIndex);
            _tracks.insert(trackIndex + 1, track);
            if (_selectedTrackIndex == trackIndex) {
              _selectedTrackIndex = trackIndex + 1;
            } else if (_selectedTrackIndex == trackIndex + 1) {
              _selectedTrackIndex = trackIndex;
            }
          }
        });
      },
      onAddTrack: (type) {
        setState(() {
          _recordHistory();
          final track = _TimelineTrack(
            id: _nextTrackId++,
            type: type,
            name: type == TimelineTrackType.video
                ? 'Video ${_tracks.where((t) => t.type == TimelineTrackType.video).length + 1}'
                : 'Audio ${_tracks.where((t) => t.type == TimelineTrackType.audio).length + 1}',
          );
          _tracks.add(track);
          _selectedTrackIndex = _tracks.length - 1;
        });
      },
      onClipTap: (clip) {
        // Handle clip tap if needed
      },
      onClipDragStart: (clip, details) {
        // Handle clip drag start if needed
      },
      onClipReorder: (trackIndex, oldIndex, newIndex) {
        _reorderTimeline(trackIndex, oldIndex, newIndex);
      },
      onClipRemove: (clip) {
        _removeFromTimeline(clip);
      },
      onTrimFocus: _beginTrimEdit,
      onTrimChanged: _onTrimChanged,
      editActions: _editActions,
      isValidTrim: _isValidTrim,
      scrollController: _timelineScrollController,
      multiTrackEnabled: widget.multiTrackEnabled,
      playheadSeconds: _playheadSeconds,
      onPlayheadChanged: (s) => setState(() => _playheadSeconds = s),
      onPlayheadDragStart: () => setState(() => _isScrubbing = true),
      onPlayheadDragEnd: () => setState(() => _isScrubbing = false),
      totalSeconds: _movieSeconds,
      onZoomChanged: (newSpp, focalSec) {
        // Keep the focal point stationary: adjust scroll so the same second
        // stays under the cursor after zoom.
        final oldSpp = _secondsPerPixel;
        final scrollBefore = _timelineScrollController.hasClients
            ? _timelineScrollController.offset
            : 0.0;
        // pixel position of focal point before zoom
        final focalPx = focalSec / oldSpp;
        // pixel position after zoom
        final focalPxNew = focalSec / newSpp;
        final newScroll =
            (scrollBefore + (focalPx - focalPxNew)).clamp(0.0, double.infinity);
        setState(() => _secondsPerPixel = newSpp);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_timelineScrollController.hasClients) {
            final max = _timelineScrollController.position.maxScrollExtent;
            _timelineScrollController.jumpTo(newScroll.clamp(0.0, max));
          }
        });
      },
    );
  }

  Widget _buildExportPanel() {
    final job = _activeExport;
    final isRunning = job?.status == 'queued' || job?.status == 'processing';
    final canExport =
        _allClips.isNotEmpty && _allClips.every(_isValidTrim) && !isRunning;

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
            const SizedBox(height: 12),
            CinematicFinishPanel(
              config: _exportPreset.cinematic,
              enabled: !isRunning,
              portrait: _exportPreset.aspect == '9:16',
              onChanged: (cfg) => _edit(() => _exportPreset.cinematic = cfg),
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
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: canExport ? _startExport : null,
                icon: isRunning
                    ? const SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.movie_creation_outlined, size: 20),
                label: Text(
                  isRunning ? 'Exporting...' : '🎬  Export Movie',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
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

  /// True when this asset is a still image (PNG, JPEG, …), not a video.
  bool get isStill => videoCodec == 'still';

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
  _TimelineClip({
    required this.id,
    required this.asset,
    required this.trackIndex,
    ClipEffects? effects,
  }) : effects = effects ?? ClipEffects(),
       startController = TextEditingController(text: '0.00'),
       endController = TextEditingController(
         text: asset.isStill ? '4.00' : asset.durationSeconds.toStringAsFixed(2),
       );

  final int id;
  final MediaAsset asset;
  final int trackIndex;
  final ClipEffects effects;
  final TextEditingController startController;
  final TextEditingController endController;

  void dispose() {
    startController.dispose();
    endController.dispose();
  }
}

class _MediaAssetCard extends StatefulWidget {
  const _MediaAssetCard({
    required this.asset,
    required this.inTimeline,
    required this.onAdd,
  });

  final MediaAsset asset;
  final bool inTimeline;
  final VoidCallback onAdd;

  @override
  State<_MediaAssetCard> createState() => _MediaAssetCardState();
}

class _MediaAssetCardState extends State<_MediaAssetCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final asset = widget.asset;
    final inTimeline = widget.inTimeline;
    final thumbnailUri = Uri.parse(ApiConfig.baseUrl)
        .resolve(asset.thumbnailUrl);
    final cs = Theme.of(context).colorScheme;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onDoubleTap: inTimeline ? null : widget.onAdd,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.only(bottom: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: inTimeline
                  ? Colors.greenAccent.withValues(alpha: 0.5)
                  : _hovered
                      ? cs.primary.withValues(alpha: 0.6)
                      : Colors.white.withValues(alpha: 0.08),
              width: inTimeline ? 1.5 : 1.0,
            ),
            color: _hovered
                ? Colors.white.withValues(alpha: 0.04)
                : Colors.white.withValues(alpha: 0.02),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Row(
              children: [
                // Thumbnail with hover overlay
                Stack(
                  children: [
                    SizedBox(
                      width: 120,
                      height: 85,
                      child: Image.network(
                        thumbnailUri.toString(),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const ColoredBox(
                          color: Color(0xFF25252C),
                          child: Icon(Icons.movie_outlined, size: 36),
                        ),
                      ),
                    ),
                    if (_hovered && !inTimeline)
                      Positioned.fill(
                        child: Container(
                          color: Colors.black.withValues(alpha: 0.55),
                          child: const Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.add_circle, color: Colors.white, size: 26),
                                SizedBox(height: 2),
                                Text('Double-tap to add',
                                    style: TextStyle(color: Colors.white70, fontSize: 10)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (inTimeline)
                      Positioned(
                        top: 4, right: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.greenAccent.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text('✓',
                              style: TextStyle(color: Colors.black, fontSize: 10,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ),
                  ],
                ),
                // Info + button
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          asset.filename,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${_formatDuration(asset.durationSeconds)}  •  ${asset.width}×${asset.height}',
                          style: const TextStyle(fontSize: 11, color: Colors.white54),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatSize(asset.fileSizeBytes),
                          style: const TextStyle(fontSize: 11, color: Colors.white38),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: inTimeline
                              ? OutlinedButton.icon(
                                  onPressed: null,
                                  icon: const Icon(Icons.check, size: 13),
                                  label: const Text('In Timeline',
                                      style: TextStyle(fontSize: 11)),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(vertical: 4),
                                    side: BorderSide(
                                        color: Colors.greenAccent.withValues(alpha: 0.4)),
                                    foregroundColor: Colors.greenAccent,
                                    minimumSize: const Size(0, 28),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                )
                              : Tooltip(
                                  message: 'Add to sequence',
                                  child: FilledButton.icon(
                                    onPressed: widget.onAdd,
                                    icon: const Icon(Icons.add, size: 13),
                                    label: const Text('Add to Timeline',
                                        style: TextStyle(fontSize: 11)),
                                    style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(vertical: 4),
                                      minimumSize: const Size(0, 28),
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      backgroundColor: cs.primary.withValues(alpha: 0.85),
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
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

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.video_library_outlined, size: 64,
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6)),
            const SizedBox(height: 16),
            Text(
              'No videos imported yet',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Tap "Import video" at the bottom to add your clips.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.white54),
            ),
            const SizedBox(height: 20),
            Icon(Icons.arrow_downward,
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5), size: 28),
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

/// Header for a single track: name, type icon, mute/solo/volume, delete.
class _TrackHeader extends StatelessWidget {
  const _TrackHeader({
    required this.track,
    required this.index,
    required this.isSelected,
    required this.onSelect,
    required this.onNameChanged,
    required this.onMuteToggle,
    required this.onSoloToggle,
    required this.onVolumeChanged,
    required this.onDelete,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.canMoveUp,
    required this.canMoveDown,
  });

  final _TimelineTrack track;
  final int index;
  final bool isSelected;
  final VoidCallback onSelect;
  final ValueChanged<String> onNameChanged;
  final VoidCallback onMuteToggle;
  final VoidCallback onSoloToggle;
  final ValueChanged<double> onVolumeChanged;
  final VoidCallback onDelete;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final bool canMoveUp;
  final bool canMoveDown;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isVideo = track.type == TimelineTrackType.video;

    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: isSelected
            ? colorScheme.primaryContainer
            : colorScheme.surfaceContainerHighest,
        border: Border(
          bottom: BorderSide(color: colorScheme.outlineVariant),
          right: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 520;
          return Row(
            children: [
              // Track type indicator
              Container(
                width: 4,
                color: isVideo ? Colors.blueAccent : Colors.greenAccent,
              ),
              // Drag handle for track reordering
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(
                    Icons.drag_handle,
                    size: 20,
                    color: Colors.white54,
                  ),
                ),
              ),
              // Track name (editable)
              Expanded(
                child: TextField(
                  controller: TextEditingController(
                    text: track.name.isEmpty
                        ? (isVideo
                              ? 'Video ${index + 1}'
                              : 'Audio ${index + 1}')
                        : track.name,
                  ),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                  ),
                  onChanged: onNameChanged,
                  onSubmitted: (_) => onSelect(),
                ),
              ),
              // Mute button
              IconButton(
                tooltip: track.muted ? 'Unmute track' : 'Mute track',
                icon: Icon(
                  track.muted ? Icons.volume_off : Icons.volume_up,
                  color: track.muted
                      ? Colors.redAccent
                      : (track.solo ? Colors.greenAccent : Colors.white70),
                ),
                onPressed: onMuteToggle,
              ),
              // Solo button
              if (!compact)
                IconButton(
                  tooltip: track.solo ? 'Un-solo track' : 'Solo track',
                  icon: Icon(
                    Icons.headphones,
                    color: track.solo ? Colors.greenAccent : Colors.white54,
                  ),
                  onPressed: onSoloToggle,
                ),
              // Volume slider
              if (!compact)
                SizedBox(
                  width: 80,
                  child: Slider(
                    value: track.volume,
                    min: 0.0,
                    max: 2.0,
                    divisions: 20,
                    onChanged: onVolumeChanged,
                  ),
                ),
              // Track height
              if (!compact)
                SizedBox(
                  width: 60,
                  child: Slider(
                    value: track.height,
                    min: 60.0,
                    max: 200.0,
                    divisions: 14,
                    onChanged: (v) {}, // Handled by parent
                  ),
                ),
              // Move up/down
              if (!compact)
                IconButton(
                  tooltip: 'Move track up',
                  icon: const Icon(Icons.keyboard_arrow_up, size: 20),
                  onPressed: canMoveUp ? onMoveUp : null,
                ),
              if (!compact)
                IconButton(
                  tooltip: 'Move track down',
                  icon: const Icon(Icons.keyboard_arrow_down, size: 20),
                  onPressed: canMoveDown ? onMoveDown : null,
                ),
              // Delete track
              if (!compact)
                IconButton(
                  tooltip: 'Delete track',
                  icon: Icon(Icons.delete_outline, color: Colors.redAccent),
                  onPressed: onDelete,
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Clip list for a single track with reordering within track.
class _TrackClipList extends StatelessWidget {
  const _TrackClipList({
    required this.track,
    required this.trackIndex,
    required this.clips,
    required this.secondsPerPixel,
    required this.scrollController,
    required this.onClipTap,
    required this.onClipDragStart,
    required this.onReorder,
    required this.onRemove,
    required this.onTrimFocus,
    required this.onTrimChanged,
    required this.editActions,
    required this.isValidTrim,
    required this.clipHeight,
    this.playheadSeconds = 0.0,
    this.clipTimelineStarts = const [],
  });

  final _TimelineTrack track;
  final int trackIndex;
  final List<_TimelineClip> clips;
  final double secondsPerPixel;
  final ScrollController scrollController;
  final void Function(_TimelineClip clip) onClipTap;
  final void Function(_TimelineClip clip, DragStartDetails details)
  onClipDragStart;
  final void Function(int oldIndex, int newIndex) onReorder;
  final void Function(_TimelineClip clip) onRemove;
  final VoidCallback onTrimFocus;
  final VoidCallback onTrimChanged;
  final EditActions editActions;
  final bool Function(_TimelineClip clip) isValidTrim;
  final double clipHeight;
  /// Playhead position in timeline-seconds (passed to each clip card for snapping).
  final double playheadSeconds;
  /// Pre-computed timeline start (in seconds) for each clip in this track.
  final List<double> clipTimelineStarts;

  @override
  Widget build(BuildContext context) {
    if (clips.isEmpty) {
      return Container(
        height: track.height,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Center(
          child: Text(
            'Drop clips here',
            style: TextStyle(color: Colors.white38),
          ),
        ),
      );
    }

    return SizedBox(
      height: clipHeight,
      child: ReorderableListView.builder(
        scrollController: scrollController,
        scrollDirection: Axis.horizontal,
        buildDefaultDragHandles: true,
        itemCount: clips.length,
        onReorder: onReorder,
        itemBuilder: (context, index) {
          final clip = clips[index];
          return Padding(
            key: ValueKey(clip.id),
            padding: const EdgeInsets.only(right: 8),
            child: ReorderableDragStartListener(
              index: index,
              child: SizedBox(
                height: clipHeight,
                child: _TrackClipCard(
                  trackIndex: trackIndex,
                  index: index,
                  clip: clip,
                  isLast: index == clips.length - 1,
                  secondsPerPixel: secondsPerPixel,
                  trimIsValid: isValidTrim(clip),
                  onTap: () => onClipTap(clip),
                  onDragStart: (details) => onClipDragStart(clip, details),
                  onTrimFocus: onTrimFocus,
                  onTrimChanged: onTrimChanged,
                  onRemove: () => onRemove(clip),
                  actions: editActions,
                  height: clipHeight,
                  playheadSeconds: playheadSeconds,
                  clipTimelineStart: index < clipTimelineStarts.length
                      ? clipTimelineStarts[index]
                      : 0.0,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Individual clip card within a track.
class _TrackClipCard extends StatefulWidget {
  const _TrackClipCard({
    required this.trackIndex,
    required this.index,
    required this.clip,
    required this.isLast,
    required this.secondsPerPixel,
    required this.trimIsValid,
    required this.onTap,
    required this.onDragStart,
    required this.onTrimFocus,
    required this.onTrimChanged,
    required this.onRemove,
    required this.actions,
    required this.height,
    this.playheadSeconds = 0.0,
    this.clipTimelineStart = 0.0,
  });

  final int trackIndex;
  final int index;
  final _TimelineClip clip;
  final bool isLast;
  final double secondsPerPixel;
  final bool trimIsValid;
  final VoidCallback onTap;
  final void Function(DragStartDetails details) onDragStart;
  final VoidCallback onTrimFocus;
  final VoidCallback onTrimChanged;
  final VoidCallback onRemove;
  final EditActions actions;
  final double height;
  /// Playhead position in timeline-seconds (for snap-to-playhead).
  final double playheadSeconds;
  /// This clip's start position in the timeline (sum of previous clip durations).
  final double clipTimelineStart;

  double get _clipWidth {
    final duration =
        (double.tryParse(clip.endController.text) ??
            clip.asset.durationSeconds) -
        (double.tryParse(clip.startController.text) ?? 0);
    // No max cap — clip stretches freely with zoom. Min 48px so label is visible.
    return (duration / secondsPerPixel).clamp(48.0, double.infinity);
  }

  @override
  State<_TrackClipCard> createState() => _TrackClipCardState();
}

class _TrackClipCardState extends State<_TrackClipCard> {
  /// Accumulated drag delta for left-edge trim.
  double _leftDragAccum = 0;
  /// Accumulated drag delta for right-edge trim.
  double _rightDragAccum = 0;
  /// Whether snapping is active (shows highlight on handle).
  bool _snapping = false;

  /// Snap threshold: 8 logical pixels expressed in seconds.
  double get _snapThresholdSec => 8.0 * widget.secondsPerPixel;

  /// Try to snap [value] to [snapTarget]. Returns the snapped value and
  /// updates [_snapping] state. Snaps if within [_snapThresholdSec].
  double _snapTo(double value, double snapTarget) {
    final threshold = _snapThresholdSec;
    if ((value - snapTarget).abs() <= threshold) {
      if (!_snapping) setState(() => _snapping = true);
      return snapTarget;
    }
    if (_snapping) setState(() => _snapping = false);
    return value;
  }

  void _onLeftEdgeDrag(DragUpdateDetails d) {
    _leftDragAccum += d.delta.dx;
    final delta = _leftDragAccum * widget.secondsPerPixel;
    // Only move if we've accumulated at least 1px worth of drag
    if (delta.abs() < widget.secondsPerPixel) return;
    final cur = double.tryParse(widget.clip.startController.text) ?? 0.0;
    final raw = (cur + delta).clamp(0.0, widget.clip.asset.durationSeconds - 0.1);
    final snapTarget = (widget.playheadSeconds - widget.clipTimelineStart)
        .clamp(0.0, widget.clip.asset.durationSeconds - 0.1);
    final newStart = _snapTo(raw, snapTarget);
    widget.clip.startController.text = newStart.toStringAsFixed(3);
    _leftDragAccum = 0;
    widget.onTrimChanged();
  }

  void _onRightEdgeDrag(DragUpdateDetails d) {
    _rightDragAccum += d.delta.dx;
    final delta = _rightDragAccum * widget.secondsPerPixel;
    if (delta.abs() < widget.secondsPerPixel) return;
    final cur = double.tryParse(widget.clip.endController.text) ?? widget.clip.asset.durationSeconds;
    final raw = (cur + delta).clamp(0.1, widget.clip.asset.durationSeconds);
    final trimStart = double.tryParse(widget.clip.startController.text) ?? 0.0;
    final snapTarget = (trimStart + widget.playheadSeconds - widget.clipTimelineStart)
        .clamp(0.1, widget.clip.asset.durationSeconds);
    final newEnd = _snapTo(raw, snapTarget);
    widget.clip.endController.text = newEnd.toStringAsFixed(3);
    _rightDragAccum = 0;
    widget.onTrimChanged();
  }

  @override
  Widget build(BuildContext context) {
    final clip = widget.clip;
    final height = widget.height;
    final thumbnailUri = Uri.parse(ApiConfig.baseUrl)
        .resolve(clip.asset.thumbnailUrl);

    final clipW = widget._clipWidth;
    // Trimmed duration label
    final trimStart = double.tryParse(clip.startController.text) ?? 0.0;
    final trimEnd = double.tryParse(clip.endController.text) ?? clip.asset.durationSeconds;
    final trimmedDur = (trimEnd - trimStart).clamp(0.0, clip.asset.durationSeconds);
    final durLabel = trimmedDur >= 60
        ? '${(trimmedDur ~/ 60)}m${(trimmedDur % 60).toStringAsFixed(0)}s'
        : '${trimmedDur.toStringAsFixed(1)}s';
    final isInvalid = !widget.trimIsValid;

    return GestureDetector(
      onTap: widget.onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // ── Main clip body ───────────────────────────────────────────────
          Container(
            width: clipW,
            height: height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: isInvalid
                    ? Colors.red.withValues(alpha: 0.8)
                    : Colors.white.withValues(alpha: 0.18),
                width: isInvalid ? 2 : 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Full-height thumbnail as background
                  Image.network(
                    thumbnailUri.toString(),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      color: const Color(0xFF25252C),
                      child: const Center(
                        child: Icon(Icons.movie_outlined, color: Colors.white38),
                      ),
                    ),
                  ),
                  // Gradient overlay so text is readable
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.0),
                          Colors.black.withValues(alpha: 0.72),
                        ],
                        stops: const [0.4, 1.0],
                      ),
                    ),
                  ),
                  // Clip label at bottom-left
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 6,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.index + 1}. ${clip.asset.filename}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                          ),
                        ),
                        Text(
                          durLabel,
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.white.withValues(alpha: 0.7),
                            shadows: const [Shadow(blurRadius: 3, color: Colors.black)],
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Invalid trim warning badge
                  if (isInvalid)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.red,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: const Text(
                          '!',
                          style: TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // ── Hidden trim fields (for tests + keyboard editing) ────────────
          Offstage(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 60,
                  child: Focus(
                    onFocusChange: (f) => f ? widget.onTrimFocus() : null,
                    child: TextField(
                      key: ValueKey('trim-start-${widget.clip.id}'),
                      controller: widget.clip.startController,
                      onChanged: (_) => widget.onTrimChanged(),
                    ),
                  ),
                ),
                SizedBox(
                  width: 60,
                  child: Focus(
                    onFocusChange: (f) => f ? widget.onTrimFocus() : null,
                    child: TextField(
                      key: ValueKey('trim-end-${widget.clip.id}'),
                      controller: widget.clip.endController,
                      onChanged: (_) => widget.onTrimChanged(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          // ── Left trim handle ─────────────────────────────────────────────
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 12,
            child: GestureDetector(
              onHorizontalDragUpdate: _onLeftEdgeDrag,
              onHorizontalDragEnd: (_) => setState(() => _snapping = false),
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeLeftRight,
                child: Container(
                  decoration: BoxDecoration(
                    color: _snapping
                        ? Colors.cyanAccent.withValues(alpha: 0.9)
                        : const Color(0xFFD6AD62).withValues(alpha: 0.85),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(5),
                      bottomLeft: Radius.circular(5),
                    ),
                  ),
                  child: const Center(
                    child: Icon(Icons.drag_indicator, size: 10, color: Colors.black87),
                  ),
                ),
              ),
            ),
          ),
          // ── Right trim handle ────────────────────────────────────────────
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 12,
            child: GestureDetector(
              onHorizontalDragUpdate: _onRightEdgeDrag,
              onHorizontalDragEnd: (_) => setState(() => _snapping = false),
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeLeftRight,
                child: Container(
                  decoration: BoxDecoration(
                    color: _snapping
                        ? Colors.cyanAccent.withValues(alpha: 0.9)
                        : const Color(0xFFD6AD62).withValues(alpha: 0.85),
                    borderRadius: const BorderRadius.only(
                      topRight: Radius.circular(5),
                      bottomRight: Radius.circular(5),
                    ),
                  ),
                  child: const Center(
                    child: Icon(Icons.drag_indicator, size: 10, color: Colors.black87),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Width of the track-label column to the left of the clip area.
const double _kTrackLabelWidth = 120.0;

/// Multi-track timeline: vertical list of track headers + horizontal clip lists.
class _MultiTrackTimeline extends StatefulWidget {
  const _MultiTrackTimeline({
    required this.tracks,
    required this.selectedTrackIndex,
    required this.secondsPerPixel,
    required this.onTrackSelect,
    required this.onTrackNameChanged,
    required this.onTrackMuteToggle,
    required this.onTrackSoloToggle,
    required this.onTrackVolumeChanged,
    required this.onTrackDelete,
    required this.onTrackMoveUp,
    required this.onTrackMoveDown,
    required this.onAddTrack,
    required this.onClipTap,
    required this.onClipDragStart,
    required this.onClipReorder,
    required this.onClipRemove,
    required this.onTrimFocus,
    required this.onTrimChanged,
    required this.editActions,
    required this.isValidTrim,
    required this.scrollController,
    this.multiTrackEnabled = false,
    this.playheadSeconds = 0.0,
    this.onPlayheadChanged,
    this.onPlayheadDragStart,
    this.onPlayheadDragEnd,
    this.totalSeconds = 0.0,
    this.onZoomChanged,
  });

  final List<_TimelineTrack> tracks;
  final int selectedTrackIndex;
  final double secondsPerPixel;
  final void Function(int trackIndex) onTrackSelect;
  final void Function(int trackIndex, String name) onTrackNameChanged;
  final void Function(int trackIndex) onTrackMuteToggle;
  final void Function(int trackIndex) onTrackSoloToggle;
  final void Function(int trackIndex, double volume) onTrackVolumeChanged;
  final void Function(int trackIndex) onTrackDelete;
  final void Function(int trackIndex) onTrackMoveUp;
  final void Function(int trackIndex) onTrackMoveDown;
  final void Function(TimelineTrackType type) onAddTrack;
  final void Function(_TimelineClip clip) onClipTap;
  final void Function(_TimelineClip clip, DragStartDetails details)
  onClipDragStart;
  final void Function(int trackIndex, int oldIndex, int newIndex) onClipReorder;
  final void Function(_TimelineClip clip) onClipRemove;
  final VoidCallback onTrimFocus;
  final VoidCallback onTrimChanged;
  final EditActions editActions;
  final bool Function(_TimelineClip clip) isValidTrim;
  final ScrollController scrollController;
  final bool multiTrackEnabled;
  final double playheadSeconds;
  final void Function(double seconds)? onPlayheadChanged;
  /// Called when the user starts dragging the playhead (scrub start).
  final VoidCallback? onPlayheadDragStart;
  /// Called when the user releases the playhead drag (scrub end).
  final VoidCallback? onPlayheadDragEnd;
  final double totalSeconds;
  /// Called when the user scroll-zooms the timeline. Provides the new
  /// secondsPerPixel value and the focal point in seconds (so the parent can
  /// keep the view anchored at the cursor).
  final void Function(double newSecondsPerPixel, double focalSeconds)? onZoomChanged;

  @override
  State<_MultiTrackTimeline> createState() => _MultiTrackTimelineState();
}

class _MultiTrackTimelineState extends State<_MultiTrackTimeline> {
  late final List<ScrollController> _trackScrollControllers;

  @override
  void initState() {
    super.initState();
    _trackScrollControllers = List.generate(
      widget.tracks.length,
      (_) => ScrollController(),
    );
    // Sync horizontal scroll across all tracks + rebuild ruler
    widget.scrollController.addListener(_syncScroll);
    widget.scrollController.addListener(_rebuildRuler);
    for (final c in _trackScrollControllers) {
      c.addListener(_syncScroll);
    }
  }

  void _rebuildRuler() => setState(() {}); // ruler reads scroll offset

  @override
  void didUpdateWidget(_MultiTrackTimeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Adjust controllers if track count changed
    while (_trackScrollControllers.length < widget.tracks.length) {
      _trackScrollControllers.add(ScrollController());
    }
    while (_trackScrollControllers.length > widget.tracks.length) {
      _trackScrollControllers.removeLast().dispose();
    }
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_syncScroll);
    widget.scrollController.removeListener(_rebuildRuler);
    for (final c in _trackScrollControllers) {
      c.removeListener(_syncScroll);
      c.dispose();
    }
    super.dispose();
  }

  void _syncScroll() {
    final offset = widget.scrollController.offset;
    for (final c in _trackScrollControllers) {
      if (c.hasClients && c.offset != offset) {
        c.jumpTo(offset);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      // Scroll-wheel: Ctrl+scroll = zoom toward cursor; plain scroll = pan
      onPointerSignal: (event) {
        if (event is! PointerScrollEvent) return;
        final isZoom = event.kind == PointerDeviceKind.trackpad ||
            HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed;
        if (isZoom) {
          // Focal point in seconds at the cursor
          final scrollOffset = widget.scrollController.hasClients
              ? widget.scrollController.offset
              : 0.0;
          final cursorX = event.localPosition.dx - _kTrackLabelWidth;
          final focalSec =
              (cursorX + scrollOffset) * widget.secondsPerPixel;

          // Zoom factor: scroll up → zoom in (smaller spp), down → zoom out
          final factor = event.scrollDelta.dy > 0 ? 1.15 : (1.0 / 1.15);
          final newSpp = (widget.secondsPerPixel * factor)
              .clamp(1 / 300.0, 2.0);
          widget.onZoomChanged?.call(newSpp, focalSec);
        } else {
          // Plain scroll: horizontal pan
          if (widget.scrollController.hasClients) {
            final newOffset = (widget.scrollController.offset +
                    event.scrollDelta.dy * 2.0)
                .clamp(0.0, widget.scrollController.position.maxScrollExtent);
            widget.scrollController.jumpTo(newOffset);
          }
        }
      },
      child: Column(
        children: [
          // ── Ruler row (time ticks + draggable playhead) ───────────────────
          _buildRuler(),
          // Track headers + clip lists (audio tracks hidden when multi-track is off)
          for (int i = 0; i < widget.tracks.length; i++)
            if (widget.multiTrackEnabled ||
                widget.tracks[i].type == TimelineTrackType.video)
              _buildTrackRow(i),
          if (widget.multiTrackEnabled)
            // Add track button
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () => widget.onAddTrack(TimelineTrackType.video),
                    icon: const Icon(Icons.videocam_outlined, size: 18),
                    label: const Text('Add Video Track'),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () => widget.onAddTrack(TimelineTrackType.audio),
                    icon: const Icon(Icons.audiotrack_outlined, size: 18),
                    label: const Text('Add Audio Track'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// A time ruler above the tracks — tick marks every second (or every N seconds
  /// depending on zoom), plus a draggable amber playhead line.
  Widget _buildRuler() {
    const rulerH = 28.0;
    final pxPerSec = 1.0 / widget.secondsPerPixel;
    // Choose a tick interval that keeps ticks ≥ 40px apart
    double tickEvery = 1.0;
    for (final candidate in [0.5, 1.0, 2.0, 5.0, 10.0, 30.0, 60.0, 120.0, 300.0]) {
      if (candidate * pxPerSec >= 40) {
        tickEvery = candidate;
        break;
      }
    }

    final totalSec = widget.totalSeconds > 0 ? widget.totalSeconds : 60.0;
    final rulerWidth = (totalSec / widget.secondsPerPixel) + 200;
    // Current scroll offset — ruler canvas shifts by this amount
    final scrollOffset = widget.scrollController.hasClients
        ? widget.scrollController.offset
        : 0.0;

    return SizedBox(
      height: rulerH,
      child: ClipRect(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) {
            widget.onPlayheadDragStart?.call();
            _seekTo(d.localPosition.dx);
            widget.onPlayheadDragEnd?.call();
          },
          onHorizontalDragStart: (_) => widget.onPlayheadDragStart?.call(),
          onHorizontalDragUpdate: (d) => _seekTo(d.localPosition.dx),
          onHorizontalDragEnd: (_) => widget.onPlayheadDragEnd?.call(),
          onHorizontalDragCancel: () => widget.onPlayheadDragEnd?.call(),
          child: OverflowBox(
            alignment: Alignment.centerLeft,
            maxWidth: rulerWidth,
            child: Transform.translate(
              offset: Offset(-scrollOffset, 0),
              child: SizedBox(
                width: rulerWidth,
                height: rulerH,
                child: CustomPaint(
                  painter: _RulerPainter(
                    secondsPerPixel: widget.secondsPerPixel,
                    tickEvery: tickEvery,
                    totalSeconds: totalSec,
                    playheadSeconds: widget.playheadSeconds,
                    rulerH: rulerH,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _seekTo(double localX) {
    // localX is relative to the visible viewport. Add scroll offset for absolute position.
    final scrollOffset = widget.scrollController.hasClients
        ? widget.scrollController.offset
        : 0.0;
    final absX = localX + scrollOffset;
    final seconds = (absX * widget.secondsPerPixel)
        .clamp(0.0, widget.totalSeconds > 0 ? widget.totalSeconds : double.infinity);
    widget.onPlayheadChanged?.call(seconds);
  }

  Widget _buildTrackRow(int trackIndex) {
    final track = widget.tracks[trackIndex];
    final isSelected = trackIndex == widget.selectedTrackIndex;

    const double headerHeight = 36.0;
    final double clipListHeight = track.height.clamp(50.0, 300.0);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Track header
        SizedBox(
          height: headerHeight,
          child: _TrackHeader(
            track: track,
            index: trackIndex,
            isSelected: isSelected,
            onSelect: () => widget.onTrackSelect(trackIndex),
            onNameChanged: (name) =>
                widget.onTrackNameChanged(trackIndex, name),
            onMuteToggle: () => widget.onTrackMuteToggle(trackIndex),
            onSoloToggle: () => widget.onTrackSoloToggle(trackIndex),
            onVolumeChanged: (v) => widget.onTrackVolumeChanged(trackIndex, v),
            onDelete: () => widget.onTrackDelete(trackIndex),
            onMoveUp: () => widget.onTrackMoveUp(trackIndex),
            onMoveDown: () => widget.onTrackMoveDown(trackIndex),
            canMoveUp: trackIndex > 0,
            canMoveDown: trackIndex < widget.tracks.length - 1,
          ),
        ),
        // Clip list
        SizedBox(
          height: clipListHeight,
          child: _TrackClipList(
            track: track,
            trackIndex: trackIndex,
            clips: track.clips,
            secondsPerPixel: widget.secondsPerPixel,
            scrollController: _trackScrollControllers[trackIndex],
            onClipTap: widget.onClipTap,
            onClipDragStart: widget.onClipDragStart,
            onReorder: (oldIndex, newIndex) =>
                widget.onClipReorder(trackIndex, oldIndex, newIndex),
            onRemove: widget.onClipRemove,
            onTrimFocus: widget.onTrimFocus,
            onTrimChanged: widget.onTrimChanged,
            editActions: widget.editActions,
            isValidTrim: widget.isValidTrim,
            clipHeight: clipListHeight,
            playheadSeconds: widget.playheadSeconds,
            clipTimelineStarts: () {
              var t = 0.0;
              return track.clips.map((c) {
                final start = t;
                final trimStart = double.tryParse(c.startController.text) ?? 0.0;
                final trimEnd = double.tryParse(c.endController.text) ?? c.asset.durationSeconds;
                t += (trimEnd - trimStart).clamp(0.0, double.infinity);
                return start;
              }).toList();
            }(),
          ),
        ),
        // Divider
        Container(
          height: 1,
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ],
    );
  }
}

/// Paints the timeline ruler: tick marks + time labels + playhead line.
class _RulerPainter extends CustomPainter {
  const _RulerPainter({
    required this.secondsPerPixel,
    required this.tickEvery,
    required this.totalSeconds,
    required this.playheadSeconds,
    required this.rulerH,
  });

  final double secondsPerPixel;
  final double tickEvery;
  final double totalSeconds;
  final double playheadSeconds;
  final double rulerH;

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = const Color(0xFF1B1B22);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final tickPaint = Paint()
      ..color = const Color(0xFF4A4A5A)
      ..strokeWidth = 1;
    final majorTickPaint = Paint()
      ..color = const Color(0xFF7A7A8A)
      ..strokeWidth = 1;
    final textStyle = const TextStyle(
      color: Color(0xFF9A9AAA),
      fontSize: 9,
      fontWeight: FontWeight.w500,
    );

    final pxPerSec = 1.0 / secondsPerPixel;
    int tick = 0;
    while (tick * tickEvery <= totalSeconds + tickEvery) {
      final x = tick * tickEvery * pxPerSec;
      final isMajor = tick % 5 == 0;
      final tickH = isMajor ? rulerH * 0.55 : rulerH * 0.3;
      canvas.drawLine(
        Offset(x, rulerH - tickH),
        Offset(x, rulerH),
        isMajor ? majorTickPaint : tickPaint,
      );
      if (isMajor || pxPerSec * tickEvery > 60) {
        final secs = tick * tickEvery;
        final label = secs >= 60
            ? '${(secs ~/ 60)}:${(secs % 60).toStringAsFixed(0).padLeft(2, '0')}'
            : '${secs.toStringAsFixed(secs < 10 ? 1 : 0)}s';
        final tp = TextPainter(
          text: TextSpan(text: label, style: textStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x + 2, 2));
      }
      tick++;
    }

    // Playhead line — amber
    final playheadPaint = Paint()
      ..color = const Color(0xFFD6AD62)
      ..strokeWidth = 2;
    final phX = playheadSeconds * pxPerSec;
    canvas.drawLine(Offset(phX, 0), Offset(phX, rulerH), playheadPaint);
    // Playhead handle (triangle)
    final path = Path()
      ..moveTo(phX - 5, 0)
      ..lineTo(phX + 5, 0)
      ..lineTo(phX, 8)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFD6AD62));
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.secondsPerPixel != secondsPerPixel ||
      old.playheadSeconds != playheadSeconds ||
      old.totalSeconds != totalSeconds;
}

class _MediaRequestException implements Exception {
  const _MediaRequestException(this.message);

  final String message;
}
