/// Client for the backend's Movie Brain AI (`/brain/*`), plus the mapping from
/// the AI's checked actions to orchestrator plan steps.
///
/// The backend talks to the local AI (Ollama, the default) or to Gemini when
/// the user chooses it. The backend checks every action against the project
/// before returning it; this file maps them to steps and never executes them.
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../api_config.dart';
import '../automatic_editing.dart';
import '../editor/project_model.dart';
import '../movie_brain.dart';
import '../movie_brain_core.dart';

/// Which AI interprets instructions.
enum BrainProvider { ollama, gemini }

extension BrainProviderInfo on BrainProvider {
  String get wireName => this == BrainProvider.ollama ? 'ollama' : 'gemini';
  String get label =>
      this == BrainProvider.ollama ? 'Local AI (Ollama)' : 'Gemini (online)';
}

/// What `/brain/status` reports.
class BrainAiStatus {
  const BrainAiStatus({
    required this.backendReachable,
    this.ollamaRunning = false,
    this.modelInstalled = false,
    this.model = '',
    this.geminiConfigured = false,
    this.message = '',
  });

  final bool backendReachable;
  final bool ollamaRunning;
  final bool modelInstalled;
  final String model;
  final bool geminiConfigured;
  final String message;

  bool get localReady => backendReachable && ollamaRunning && modelInstalled;

  static const unreachable = BrainAiStatus(
    backendReachable: false,
    message:
        'Movie Brain can\'t reach the backend. Start it with '
        '"python -m uvicorn main:app" in the backend folder.',
  );
}

/// One shot in a shot list.
class BrainShot {
  const BrainShot({
    required this.number,
    required this.description,
    this.scene = '',
    this.camera = '',
    this.durationSeconds = 4,
    this.characters = const [],
  });

  final int number;
  final String scene;
  final String description;
  final String camera;
  final double durationSeconds;
  final List<String> characters;

  factory BrainShot.fromJson(Map<String, dynamic> json) => BrainShot(
    number: (json['number'] as num?)?.toInt() ?? 0,
    scene: json['scene'] as String? ?? '',
    description: json['description'] as String? ?? '',
    camera: json['camera'] as String? ?? '',
    durationSeconds: (json['duration_seconds'] as num?)?.toDouble() ?? 4,
    characters:
        (json['characters'] as List?)?.whereType<String>().toList() ?? const [],
  );

  Map<String, dynamic> toJson() => {
    'number': number,
    'scene': scene,
    'description': description,
    'camera': camera,
    'duration_seconds': durationSeconds,
    'characters': characters,
  };
}

class BrainAiClient {
  BrainAiClient(this.client, {this.timeout = const Duration(seconds: 150)});

  final http.Client client;
  final Duration timeout;

  Future<BrainAiStatus> status() async {
    try {
      final response = await client
          .get(ApiConfig.brainStatusUri)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return BrainAiStatus.unreachable;
      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) return BrainAiStatus.unreachable;
      final ollama = body['ollama'] is Map<String, dynamic>
          ? body['ollama'] as Map<String, dynamic>
          : const <String, dynamic>{};
      final gemini = body['gemini'] is Map<String, dynamic>
          ? body['gemini'] as Map<String, dynamic>
          : const <String, dynamic>{};
      return BrainAiStatus(
        backendReachable: true,
        ollamaRunning: ollama['running'] == true,
        modelInstalled: ollama['model_installed'] == true,
        model: ollama['model'] as String? ?? '',
        geminiConfigured: gemini['configured'] == true,
        message: ollama['message'] as String? ?? '',
      );
    } on Exception {
      return BrainAiStatus.unreachable;
    }
  }

  /// Ask the AI to interpret [text]. Throws [BrainInterpreterException] with a
  /// user-facing message when the AI can't be used.
  Future<List<Map<String, dynamic>>> interpret(
    String text, {
    required Map<String, dynamic> context,
    required BrainProvider provider,
  }) async {
    final body = await _post(ApiConfig.brainInterpretUri, {
      'text': text,
      'context': context,
      'provider': provider.wireName,
    });
    final actions = body['actions'];
    if (actions is! List) {
      throw const BrainInterpreterException(
        'The AI returned an unreadable plan.',
        code: 'ai_bad_output',
      );
    }
    return actions.whereType<Map<String, dynamic>>().toList();
  }

  Future<List<BrainShot>> shotlist({
    String? story,
    String? idea,
    int maxShots = 8,
    required BrainProvider provider,
  }) async {
    final body = await _post(ApiConfig.brainShotlistUri, {
      if (story != null && story.trim().isNotEmpty) 'story': story,
      if (idea != null && idea.trim().isNotEmpty) 'idea': idea,
      'max_shots': maxShots,
      'provider': provider.wireName,
    });
    final shots = body['shots'];
    if (shots is! List) {
      throw const BrainInterpreterException(
        'The AI returned an unreadable shot list.',
        code: 'ai_bad_output',
      );
    }
    return shots
        .whereType<Map<String, dynamic>>()
        .map(BrainShot.fromJson)
        .toList();
  }

  Future<Map<String, dynamic>> _post(
    Uri uri,
    Map<String, dynamic> payload,
  ) async {
    final http.Response response;
    try {
      response = await client
          .post(
            uri,
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw const BrainInterpreterException(
        'The AI took too long to answer.',
        code: 'ai_timeout',
      );
    } on Exception {
      throw const BrainInterpreterException(
        'Movie Brain can\'t reach the backend.',
        code: 'backend_unreachable',
      );
    }

    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      decoded = null;
    }
    if (response.statusCode == 200 && decoded is Map<String, dynamic>) {
      return decoded;
    }
    final detail = decoded is Map<String, dynamic> ? decoded['detail'] : null;
    if (detail is Map<String, dynamic> && detail['message'] is String) {
      throw BrainInterpreterException(
        detail['message'] as String,
        code: detail['code'] as String? ?? 'ai_error',
      );
    }
    if (response.statusCode == 404) {
      throw const BrainInterpreterException(
        'This backend has no Movie Brain AI. Restart it with the latest code.',
        code: 'backend_outdated',
      );
    }
    throw BrainInterpreterException(
      detail is String
          ? detail
          : 'The AI request failed (HTTP ${response.statusCode}).',
    );
  }
}

// ----------------------------------------------------------------------------
// Mapping checked AI actions to plan steps
// ----------------------------------------------------------------------------

double? _num(Map<String, dynamic> a, String key) =>
    (a[key] as num?)?.toDouble();
int? _int(Map<String, dynamic> a, String key) => (a[key] as num?)?.toInt();
String? _str(Map<String, dynamic> a, String key) {
  final value = a[key];
  return value is String && value.trim().isNotEmpty ? value.trim() : null;
}

String _secs(double value) => value.toStringAsFixed(value % 1 == 0 ? 0 : 1);

EditingStyle _style(String? value) {
  switch (value) {
    case 'fast-paced':
      return EditingStyle.fastPaced;
    case 'documentary':
      return EditingStyle.documentary;
    case 'relaxed':
      return EditingStyle.relaxed;
    default:
      return EditingStyle.cinematic;
  }
}

/// Convert the backend's checked actions into orchestrator steps.
///
/// Only adding a clip runs without approval (as before). Everything that
/// changes or removes work, calls the AI, or exports needs approval.
List<BrainStep> stepsFromAiActions(
  List<Map<String, dynamic>> actions, {
  required MovieBrainProjectContext context,
}) {
  final steps = <BrainStep>[];
  for (var i = 0; i < actions.length; i++) {
    final a = actions[i];
    final id = '${a['action']}-${i + 1}';
    final clip = _int(a, 'clip');
    switch (a['action']) {
      case 'add_clip':
        steps.add(
          BrainEditorStep(
            id: id,
            description: "Add '${_str(a, 'asset')}' to the sequence.",
            commandType: MovieBrainCommandType.addClip,
            assetReference: _str(a, 'asset'),
            requiresApproval: false,
          ),
        );
      case 'trim_clip':
        final start = _num(a, 'start') ?? 0;
        final end = _num(a, 'end') ?? 0;
        steps.add(
          BrainEditorStep(
            id: id,
            description:
                'Trim clip $clip to ${_secs(start)}–${_secs(end)} seconds.',
            commandType: MovieBrainCommandType.trimClip,
            clipReference: 'ordinal:$clip',
            startSeconds: start,
            endSeconds: end,
            requiresApproval: true,
          ),
        );
      case 'export':
        steps.add(
          BrainExportStep(
            id: id,
            description: 'Export the current sequence as MP4.',
          ),
        );
      case 'remove_clip':
        steps.add(
          BrainTimelineStep(
            id: id,
            description: 'Remove clip $clip from the sequence.',
            op: TimelineOp.remove,
            clipPosition: clip,
          ),
        );
      case 'reorder_clip':
        final to = _int(a, 'to_position');
        steps.add(
          BrainTimelineStep(
            id: id,
            description: 'Move clip $clip to position $to.',
            op: TimelineOp.reorder,
            clipPosition: clip,
            toPosition: to,
          ),
        );
      case 'split_clip':
        final at = _num(a, 'at') ?? 0;
        steps.add(
          BrainTimelineStep(
            id: id,
            description: 'Split clip $clip at ${_secs(at)} seconds.',
            op: TimelineOp.split,
            clipPosition: clip,
            atSeconds: at,
          ),
        );
      case 'set_volume':
        final volume = _num(a, 'volume_percent') ?? 100;
        final target = _str(a, 'target') ?? (clip == null ? 'movie' : 'clip');
        final what = switch (target) {
          'music' => 'the music',
          'clip' => 'clip $clip',
          _ => 'all clips',
        };
        steps.add(
          BrainProjectEditStep(
            id: id,
            description: volume == 0
                ? 'Mute $what.'
                : 'Set the volume of $what to ${_secs(volume)}%.',
            op: 'set_volume',
            args: a,
          ),
        );
      case 'add_music':
        final volume = _num(a, 'volume_percent');
        steps.add(
          BrainProjectEditStep(
            id: id,
            description:
                "Add '${_str(a, 'music')}' as background music"
                '${volume != null ? ' at ${_secs(volume)}%' : ''}.',
            op: 'add_music',
            args: a,
          ),
        );
      case 'fade':
        final target = _str(a, 'target') ?? 'movie';
        final direction = _str(a, 'direction') ?? 'out';
        final seconds = _num(a, 'seconds') ?? 2;
        final what = switch (target) {
          'music' => 'the music',
          'clip' => 'clip $clip',
          _ => 'the movie',
        };
        final how = switch (direction) {
          'in' => 'Fade in',
          'both' => 'Fade in and out',
          _ => 'Fade out',
        };
        steps.add(
          BrainProjectEditStep(
            id: id,
            description: '$how $what over ${_secs(seconds)} seconds.',
            op: 'fade',
            args: a,
          ),
        );
      case 'add_title':
        final at = _num(a, 'at') ?? 0;
        final duration = _num(a, 'duration_seconds') ?? 3;
        steps.add(
          BrainProjectEditStep(
            id: id,
            description:
                "Add title \"${_str(a, 'text')}\" at ${_secs(at)}s for "
                '${_secs(duration)}s.',
            op: 'add_title',
            args: a,
          ),
        );
      case 'add_credits':
        steps.add(
          BrainProjectEditStep(
            id: id,
            description: "Add end credits: \"${_str(a, 'text')}\".",
            op: 'add_credits',
            args: a,
          ),
        );
      case 'add_transition':
        final style = _str(a, 'style') ?? 'crossfade';
        final label = switch (style) {
          'fade_black' => 'fade-to-black',
          'cut' => 'plain cut',
          _ => 'crossfade',
        };
        steps.add(
          BrainProjectEditStep(
            id: id,
            description: clip == null
                ? 'Use a $label between all clips.'
                : 'Use a $label after clip $clip.',
            op: 'add_transition',
            args: a,
          ),
        );
      case 'set_speed':
        final speed = _num(a, 'speed');
        final reverse = a['reverse'];
        final what = clip == null ? 'every clip' : 'clip $clip';
        final parts = [
          if (speed != null && speed != 1) 'play $what at ${speedLabel(speed)}',
          if (speed == 1) 'play $what at normal speed',
          if (reverse == true) '${speed == null ? 'play $what' : 'and'} backwards',
          if (reverse == false) '${speed == null ? 'play $what' : 'and'} forwards',
        ];
        final sentence = parts.join(' ');
        steps.add(
          BrainProjectEditStep(
            id: id,
            description: sentence.isEmpty
                ? 'Change the speed of $what.'
                : '${sentence[0].toUpperCase()}${sentence.substring(1)}.',
            op: 'set_speed',
            args: a,
          ),
        );
      case 'make_subtitles':
        final language = _str(a, 'language') ?? 'auto';
        steps.add(
          BrainProjectEditStep(
            id: id,
            description: language == 'auto'
                ? 'Make subtitles with offline Whisper (detect the language). '
                      'Replaces any current subtitle lines.'
                : 'Make subtitles with offline Whisper in '
                      '${subtitleLanguages[language] ?? language}. '
                      'Replaces any current subtitle lines.',
            op: 'make_subtitles',
            args: {'language': language},
          ),
        );
      case 'set_export':
        final parts = [
          ?_str(a, 'resolution'),
          if (_str(a, 'aspect') == '9:16') '9:16 (Shorts)',
          if (_str(a, 'aspect') == '16:9') '16:9 (YouTube)',
          if (_str(a, 'fit') == 'crop') 'crop to fill',
          if (_str(a, 'fit') == 'pad') 'bars to fit',
        ];
        steps.add(
          BrainProjectEditStep(
            id: id,
            description: 'Set the export format to ${parts.join(', ')}.',
            op: 'set_export',
            args: a,
          ),
        );
      case 'undo':
        steps.add(
          BrainProjectEditStep(
            id: id,
            description: 'Undo the last change.',
            op: 'undo',
          ),
        );
      case 'redo':
        steps.add(
          BrainProjectEditStep(
            id: id,
            description: 'Redo the last undone change.',
            op: 'redo',
          ),
        );
      case 'write_story':
        final idea = _str(a, 'idea') ?? '';
        final genre = _str(a, 'genre');
        steps.add(
          BrainStoryStep(
            id: id,
            description:
                'Write a ${genre != null ? '$genre ' : ''}story: $idea',
            idea: idea,
            genre: genre,
            title: _str(a, 'title'),
          ),
        );
      case 'create_character':
        final name = _str(a, 'name') ?? '';
        final role = _str(a, 'role');
        steps.add(
          BrainCharacterStep(
            id: id,
            description:
                'Create character: $name${role != null ? ' ($role)' : ''}',
            name: name,
            fields: {
              'storyRole': ?role,
              'background': ?_str(a, 'description'),
            },
          ),
        );
      case 'edit_character':
        final name = _str(a, 'name') ?? '';
        final field = _str(a, 'field');
        final newValue = _str(a, 'new_value');
        steps.add(
          BrainEditCharacterStep(
            id: id,
            description: field != null && newValue != null
                ? 'Edit $name: set $field to "$newValue"'
                : 'Edit character $name',
            name: name,
            field: field,
            newValue: newValue,
          ),
        );
      case 'add_character_to_scene':
        final charName = _str(a, 'name') ?? '';
        final sceneTitle = _str(a, 'scene') ?? '';
        steps.add(
          BrainSceneCharacterStep(
            id: id,
            description: 'Add $charName to scene "$sceneTitle".',
            characterName: charName,
            sceneTitle: sceneTitle,
          ),
        );
      case 'auto_edit':
        final target =
            _num(a, 'target_seconds') ??
            double.tryParse(
              (context.targetDuration ?? '').replaceAll(RegExp(r'[^0-9.]'), ''),
            ) ??
            30;
        final style = _style(_str(a, 'style'));
        steps.add(
          BrainAutoEditStep(
            id: id,
            description:
                'Create automatic first cut (${_secs(target)}s, ${style.label}).',
            clipIds: context.assetIds,
            targetDuration: target,
            style: style,
          ),
        );
      case 'generate_shotlist':
        final idea = _str(a, 'idea');
        steps.add(
          BrainShotlistStep(
            id: id,
            description: idea == null
                ? 'Make a shot list from the current story.'
                : 'Make a shot list for: $idea',
            idea: idea,
            maxShots: _int(a, 'max_shots') ?? 8,
          ),
        );
      case 'make_film':
        steps.add(BrainMakeFilmStep(id: id));
      case 'add_voiceover':
        final voText = _str(a, 'text') ?? '';
        if (voText.isNotEmpty) {
          steps.add(BrainVoiceoverStep(
            id: id,
            text: voText,
            voiceId: _str(a, 'voice_id') ?? 'en-US-AriaNeural',
            afterClip: _int(a, 'clip'),
          ));
        }
      case 'add_still':
        final asset = _str(a, 'asset') ?? '';
        final seconds = _num(a, 'seconds') ?? 4.0;
        final move = _str(a, 'move') ?? 'none';
        final moveLabel = switch (move) {
          'zoom_in' => 'slow zoom in',
          'zoom_out' => 'slow zoom out',
          'pan_left' => 'pan left',
          'pan_right' => 'pan right',
          _ => '',
        };
        steps.add(
          BrainProjectEditStep(
            id: id,
            description: moveLabel.isEmpty
                ? "Show '$asset' for ${_secs(seconds)} seconds."
                : "Show '$asset' for ${_secs(seconds)} seconds with $moveLabel.",
            op: 'add_still',
            args: {'asset': asset, 'seconds': seconds, 'move': move},
          ),
        );
      case 'set_cinematic':
        steps.add(BrainSetCinematicStep(
          id: id,
          colorGrade: _str(a, 'color_grade') ?? 'warm',
          letterbox: a['letterbox'] as bool?,
          grain: a['grain'] as bool?,
          loudnessNormalize: a['loudness_normalize'] as bool?,
          fadeInSeconds: _num(a, 'fade_in_seconds'),
          fadeOutSeconds: _num(a, 'fade_out_seconds'),
        ));
      case 'smart_vlog':
        steps.add(BrainSmartVlogStep(
          id: id,
          style: _str(a, 'style') ?? 'vlog',
          mood: _str(a, 'mood') ?? 'epic',
          durationSeconds: _num(a, 'target_seconds') ?? 90,
          voiceover: (a['voiceover'] as bool?) ?? true,
          title: _str(a, 'title'),
        ));
      case 'apply_effect':
        steps.add(BrainApplyEffectStep(
          id: id,
          clipPosition: (_num(a, 'clip') ?? 1).toInt(),
          effect: _str(a, 'effect') ?? 'blur',
          amount: (_num(a, 'amount') ?? 1.0).toDouble(),
          preset: _str(a, 'preset') ?? '',
        ));
      case 'clarify':
      default:
        steps.add(
          BrainClarificationStep(
            id: id,
            question: _str(a, 'question') ?? 'Could you say that another way?',
          ),
        );
    }
  }
  return steps;
}
