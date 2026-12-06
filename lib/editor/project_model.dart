/// Editor data beyond clip trims: per-clip sound/fades/transitions, background
/// music, titles and credits, export preset, and undo/redo history.
///
/// Everything serialises to plain JSON so it can be saved as a project file
/// and sent to the backend exporter (see backend/studio.py).
library;

enum ClipTransition { cut, crossfade, fadeBlack }

enum StillMove { none, zoomIn, zoomOut, panLeft, panRight }

extension StillMoveExt on StillMove {
  String get wire => switch (this) {
    StillMove.none => 'none',
    StillMove.zoomIn => 'zoom_in',
    StillMove.zoomOut => 'zoom_out',
    StillMove.panLeft => 'pan_left',
    StillMove.panRight => 'pan_right',
  };

  String get label => switch (this) {
    StillMove.none => 'None',
    StillMove.zoomIn => 'Slow zoom in',
    StillMove.zoomOut => 'Slow zoom out',
    StillMove.panLeft => 'Pan left',
    StillMove.panRight => 'Pan right',
  };

  static StillMove parse(Object? value) => switch (value) {
    'zoom_in' => StillMove.zoomIn,
    'zoom_out' => StillMove.zoomOut,
    'pan_left' => StillMove.panLeft,
    'pan_right' => StillMove.panRight,
    _ => StillMove.none,
  };
}

extension ClipTransitionWire on ClipTransition {
  String get wire => switch (this) {
    ClipTransition.cut => 'cut',
    ClipTransition.crossfade => 'crossfade',
    ClipTransition.fadeBlack => 'fade_black',
  };

  String get label => switch (this) {
    ClipTransition.cut => 'Cut',
    ClipTransition.crossfade => 'Crossfade',
    ClipTransition.fadeBlack => 'Fade to black',
  };

  static ClipTransition parse(Object? value) => switch (value) {
    'crossfade' => ClipTransition.crossfade,
    'fade_black' => ClipTransition.fadeBlack,
    _ => ClipTransition.cut,
  };
}

double _d(Object? value, double fallback) =>
    value is num && value.isFinite ? value.toDouble() : fallback;

double clampDouble(double value, double min, double max) =>
    value < min ? min : (value > max ? max : value);

/// Speeds offered in the editor (same limits as backend/studio.py).
const clipSpeeds = <double>[0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4];
const minClipSpeed = 0.25;
const maxClipSpeed = 4.0;

/// Reversing holds every frame of the clip in memory while exporting, so the
/// exporter accepts reversed clips up to this long (trimmed length).
const maxReverseSeconds = 20.0;

/// "0.5× (slow motion)", "2× (fast forward)", "1× (normal)".
String speedLabel(double speed) {
  final number = speed % 1 == 0
      ? speed.toStringAsFixed(0)
      : speed.toString().replaceAll(RegExp(r'0+$'), '');
  final kind = speed < 1
      ? ' (slow motion)'
      : speed > 1
      ? ' (fast forward)'
      : ' (normal)';
  return '$number×$kind';
}

/// Sound, speed, fades and the transition into the next clip, for one clip.
class ClipEffects {
  ClipEffects({
    this.volumePercent = 100,
    this.muted = false,
    this.fadeInSeconds = 0,
    this.fadeOutSeconds = 0,
    this.transition = ClipTransition.cut,
    this.transitionSeconds = 1,
    this.speed = 1,
    this.reversed = false,
    this.stillMove = StillMove.none,
  });

  double volumePercent;
  bool muted;
  double fadeInSeconds;
  double fadeOutSeconds;
  ClipTransition transition;
  double transitionSeconds;

  /// Playback speed: 0.5 = slow motion, 2 = fast forward.
  double speed;

  /// Play the clip backwards.
  bool reversed;

  /// Camera move for still-image clips; ignored for video clips.
  StillMove stillMove;

  bool get isDefault =>
      volumePercent == 100 &&
      !muted &&
      fadeInSeconds == 0 &&
      fadeOutSeconds == 0 &&
      transition == ClipTransition.cut &&
      speed == 1 &&
      !reversed &&
      stillMove == StillMove.none;

  /// Seconds a trimmed part of [sourceSeconds] lasts in the movie.
  double movieSeconds(double sourceSeconds) => sourceSeconds / speed;

  Map<String, dynamic> toJson() => {
    'volume_percent': volumePercent,
    'muted': muted,
    'fade_in_seconds': fadeInSeconds,
    'fade_out_seconds': fadeOutSeconds,
    'transition': transition.wire,
    'transition_seconds': transitionSeconds,
    'speed': speed,
    'reverse': reversed,
    'still_move': stillMove.wire,
  };

  factory ClipEffects.fromJson(Map<String, dynamic> json) => ClipEffects(
    volumePercent: clampDouble(_d(json['volume_percent'], 100), 0, 200),
    muted: json['muted'] == true,
    fadeInSeconds: clampDouble(_d(json['fade_in_seconds'], 0), 0, 10),
    fadeOutSeconds: clampDouble(_d(json['fade_out_seconds'], 0), 0, 10),
    transition: ClipTransitionWire.parse(json['transition']),
    transitionSeconds: clampDouble(_d(json['transition_seconds'], 1), 0.1, 3),
    speed: clampDouble(_d(json['speed'], 1), minClipSpeed, maxClipSpeed),
    reversed: json['reverse'] == true,
    stillMove: StillMoveExt.parse(json['still_move']),
  );

  ClipEffects copy() => ClipEffects.fromJson(toJson());
}

/// An imported audio file in the music library.
class AudioAsset {
  const AudioAsset({
    required this.id,
    required this.filename,
    required this.durationSeconds,
  });

  final String id;
  final String filename;
  final double durationSeconds;

  factory AudioAsset.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final filename = json['filename'];
    final duration = json['duration_seconds'];
    if (id is! String || filename is! String || duration is! num) {
      throw const FormatException('Invalid audio item.');
    }
    return AudioAsset(
      id: id,
      filename: filename,
      durationSeconds: duration.toDouble(),
    );
  }
}

/// Background music placed under the video.
class MusicTrack {
  MusicTrack({
    required this.audioId,
    required this.filename,
    required this.audioDurationSeconds,
    this.startSeconds = 0,
    this.endSeconds,
    this.volumePercent = 40,
    this.fadeInSeconds = 0,
    this.fadeOutSeconds = 2,
    this.loop = true,
  });

  final String audioId;
  final String filename;
  final double audioDurationSeconds;

  /// Movie time where the music starts.
  double startSeconds;

  /// Movie time where it stops; null means the end of the movie.
  double? endSeconds;
  double volumePercent;
  double fadeInSeconds;
  double fadeOutSeconds;
  bool loop;

  Map<String, dynamic> toJson() => {
    'audio_id': audioId,
    'filename': filename,
    'audio_duration_seconds': audioDurationSeconds,
    'start_seconds': startSeconds,
    'end_seconds': endSeconds,
    'volume_percent': volumePercent,
    'fade_in_seconds': fadeInSeconds,
    'fade_out_seconds': fadeOutSeconds,
    'loop': loop,
  };

  /// The subset the backend exporter accepts.
  Map<String, dynamic> toExportJson() => {
    'audio_id': audioId,
    'start_seconds': startSeconds,
    'end_seconds': ?endSeconds,
    'volume_percent': volumePercent,
    'fade_in_seconds': fadeInSeconds,
    'fade_out_seconds': fadeOutSeconds,
    'loop': loop,
  };

  static MusicTrack? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['audio_id'];
    final name = json['filename'];
    if (id is! String || name is! String) return null;
    final end = json['end_seconds'];
    return MusicTrack(
      audioId: id,
      filename: name,
      audioDurationSeconds: _d(json['audio_duration_seconds'], 0),
      startSeconds: _d(json['start_seconds'], 0),
      endSeconds: end is num ? end.toDouble() : null,
      volumePercent: clampDouble(_d(json['volume_percent'], 40), 0, 200),
      fadeInSeconds: clampDouble(_d(json['fade_in_seconds'], 0), 0, 10),
      fadeOutSeconds: clampDouble(_d(json['fade_out_seconds'], 2), 0, 10),
      loop: json['loop'] != false,
    );
  }
}

const titlePositions = ['top', 'center', 'bottom'];
const titleSizes = ['small', 'medium', 'large'];

/// Named colours offered in the title editor (hex is also accepted).
const titleColors = <String, String>{
  'White': '#FFFFFF',
  'Yellow': '#FFD60A',
  'Gold': '#FFC857',
  'Red': '#FF3B30',
  'Orange': '#FF9500',
  'Green': '#34C759',
  'Blue': '#0A84FF',
  'Pink': '#FF2D55',
  'Black': '#000000',
};

final _hexColor = RegExp(r'^#[0-9a-fA-F]{6}$');

/// A text title or scrolling end credits drawn over the video.
class TitleOverlay {
  TitleOverlay({
    required this.id,
    required this.text,
    this.startSeconds = 0,
    this.durationSeconds = 3,
    this.position = 'center',
    this.size = 'medium',
    this.color = '#FFFFFF',
    this.fadeSeconds = 0.5,
    this.kind = 'title',
  });

  final int id;
  String text;
  double startSeconds;
  double durationSeconds;
  String position;
  String size;
  String color;
  double fadeSeconds;

  /// 'title' or 'credits' (credits scroll up from the bottom).
  String kind;

  bool get isCredits => kind == 'credits';

  Map<String, dynamic> toJson() => {'id': id, ...toExportJson()};

  Map<String, dynamic> toExportJson() => {
    'text': text,
    'start_seconds': startSeconds,
    'duration_seconds': durationSeconds,
    'position': position,
    'size': size,
    'color': color,
    'fade_seconds': fadeSeconds,
    'kind': kind,
  };

  static TitleOverlay? fromJson(Object? json, int fallbackId) {
    if (json is! Map<String, dynamic>) return null;
    final text = json['text'];
    if (text is! String || text.trim().isEmpty) return null;
    final position = json['position'];
    final size = json['size'];
    final color = json['color'];
    final id = json['id'];
    return TitleOverlay(
      id: id is int ? id : fallbackId,
      text: text,
      startSeconds: _d(
        json['start_seconds'],
        0,
      ).clamp(0, double.infinity).toDouble(),
      durationSeconds: clampDouble(_d(json['duration_seconds'], 3), 0.1, 120),
      position: titlePositions.contains(position)
          ? position as String
          : 'center',
      size: titleSizes.contains(size) ? size as String : 'medium',
      color: color is String && _hexColor.hasMatch(color)
          ? color.toUpperCase()
          : '#FFFFFF',
      fadeSeconds: clampDouble(_d(json['fade_seconds'], 0.5), 0, 5),
      kind: json['kind'] == 'credits' ? 'credits' : 'title',
    );
  }
}

/// Whole-movie cinematic post-processing applied by the backend in the final pass.
class CinematicFinishConfig {
  static const kNone = 'none';
  static const kWarm = 'warm';
  static const kCold = 'cold';
  static const kNeutralFilm = 'neutral_film';

  static const _validGrades = {kNone, kWarm, kCold, kNeutralFilm};

  CinematicFinishConfig({
    this.letterbox = false,
    this.colorGrade = kNone,
    this.grain = false,
    this.fadeInSeconds = 0.0,
    this.fadeOutSeconds = 0.0,
    this.loudnessNormalize = false,
  });

  bool letterbox;
  String colorGrade;
  bool grain;
  double fadeInSeconds;
  double fadeOutSeconds;
  bool loudnessNormalize;

  bool get hasEffect =>
      letterbox ||
      colorGrade != kNone ||
      grain ||
      fadeInSeconds > 0 ||
      fadeOutSeconds > 0 ||
      loudnessNormalize;

  Map<String, dynamic> toJson() => {
    'letterbox': letterbox,
    'color_grade': colorGrade,
    'grain': grain,
    'fade_in_seconds': fadeInSeconds,
    'fade_out_seconds': fadeOutSeconds,
    'loudness_normalize': loudnessNormalize,
  };

  factory CinematicFinishConfig.fromJson(Object? json) {
    final m = json is Map<String, dynamic> ? json : const <String, dynamic>{};
    final grade = m['color_grade'];
    return CinematicFinishConfig(
      letterbox: m['letterbox'] as bool? ?? false,
      colorGrade: (grade is String && _validGrades.contains(grade)) ? grade : kNone,
      grain: m['grain'] as bool? ?? false,
      fadeInSeconds: clampDouble(_d(m['fade_in_seconds'], 0.0), 0, 5),
      fadeOutSeconds: clampDouble(_d(m['fade_out_seconds'], 0.0), 0, 5),
      loudnessNormalize: m['loudness_normalize'] as bool? ?? false,
    );
  }

  CinematicFinishConfig copyWith({
    bool? letterbox,
    String? colorGrade,
    bool? grain,
    double? fadeInSeconds,
    double? fadeOutSeconds,
    bool? loudnessNormalize,
  }) => CinematicFinishConfig(
    letterbox: letterbox ?? this.letterbox,
    colorGrade: colorGrade ?? this.colorGrade,
    grain: grain ?? this.grain,
    fadeInSeconds: fadeInSeconds ?? this.fadeInSeconds,
    fadeOutSeconds: fadeOutSeconds ?? this.fadeOutSeconds,
    loudnessNormalize: loudnessNormalize ?? this.loudnessNormalize,
  );
}

/// Export format: YouTube 16:9 or Shorts 9:16, 720p or 1080p, pad or crop.
class ExportPreset {
  ExportPreset({
    this.resolution = '720p',
    this.aspect = '16:9',
    this.fit = 'pad',
    CinematicFinishConfig? cinematic,
  }) : cinematic = cinematic ?? CinematicFinishConfig();

  String resolution;
  String aspect;
  String fit;
  CinematicFinishConfig cinematic;

  (int, int) get frameSize {
    final short = resolution == '1080p' ? 1080 : 720;
    final long = resolution == '1080p' ? 1920 : 1280;
    return aspect == '9:16' ? (short, long) : (long, short);
  }

  String get label {
    final (w, h) = frameSize;
    final kind = aspect == '9:16' ? 'Shorts / phone 9:16' : 'YouTube 16:9';
    final how = fit == 'crop' ? 'crop to fill' : 'bars to fit';
    return '$kind · $resolution ($w×$h) · $how';
  }

  Map<String, dynamic> toJson() => {
    'resolution': resolution,
    'aspect': aspect,
    'fit': fit,
    'cinematic': cinematic.toJson(),
  };

  factory ExportPreset.fromJson(Object? json) {
    final map = json is Map<String, dynamic> ? json : const <String, dynamic>{};
    return ExportPreset(
      resolution: map['resolution'] == '1080p' ? '1080p' : '720p',
      aspect: map['aspect'] == '9:16' ? '9:16' : '16:9',
      fit: map['fit'] == 'crop' ? 'crop' : 'pad',
      cinematic: CinematicFinishConfig.fromJson(map['cinematic']),
    );
  }
}

/// Undo/redo over JSON snapshots of the whole editable project.
///
/// Callers push the state *before* each change. Snapshots are plain maps, so
/// restoring one rebuilds the editor exactly (clips, effects, music, titles,
/// export settings).
class EditHistory {
  EditHistory({this.limit = 100});

  final int limit;
  final List<Map<String, dynamic>> _undo = [];
  final List<Map<String, dynamic>> _redo = [];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  int get undoCount => _undo.length;

  void record(Map<String, dynamic> before) {
    _undo.add(before);
    if (_undo.length > limit) _undo.removeAt(0);
    _redo.clear();
  }

  /// Returns the state to restore, or null if there is nothing to undo.
  Map<String, dynamic>? undo(Map<String, dynamic> current) {
    if (_undo.isEmpty) return null;
    _redo.add(current);
    return _undo.removeLast();
  }

  Map<String, dynamic>? redo(Map<String, dynamic> current) {
    if (_redo.isEmpty) return null;
    _undo.add(current);
    return _redo.removeLast();
  }

  void clear() {
    _undo.clear();
    _redo.clear();
  }
}

String formatBytes(int bytes) {
  if (bytes >= 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '$bytes bytes';
}

/// One subtitle line, in movie time.
class SubtitleLine {
  SubtitleLine({
    required this.startSeconds,
    required this.endSeconds,
    required this.text,
  });

  double startSeconds;
  double endSeconds;
  String text;

  Map<String, dynamic> toJson() => {
    'start_seconds': startSeconds,
    'end_seconds': endSeconds,
    'text': text,
  };

  static SubtitleLine? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final start = json['start_seconds'];
    final end = json['end_seconds'];
    final text = json['text'];
    if (start is! num || end is! num || text is! String || text.trim().isEmpty) {
      return null;
    }
    if (end <= start) return null;
    return SubtitleLine(
      startSeconds: start.toDouble(),
      endSeconds: end.toDouble(),
      text: text,
    );
  }
}

/// Languages offered for offline subtitles (Whisper "base" is multilingual).
const subtitleLanguages = <String, String>{
  'auto': 'Detect automatically',
  'en': 'English',
  'ta': 'Tamil',
  'hi': 'Hindi',
  'te': 'Telugu',
  'ml': 'Malayalam',
  'kn': 'Kannada',
  'es': 'Spanish',
  'fr': 'French',
  'de': 'German',
  'ja': 'Japanese',
  'zh': 'Chinese',
};
