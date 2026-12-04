/// Movie Brain Central Orchestration — Core Module.
///
/// This is the central intelligence layer for the AI Movie Studio. It is
/// intentionally UI-independent and dependency-light: no paid APIs, no cloud
/// services, no mandatory API keys, and no heavyweight local models. Intent
/// classification is deterministic keyword/pattern matching, which keeps it
/// testable and suitable for low-powered laptops.
///
/// The orchestrator accepts natural-language instructions, classifies intent,
/// builds an action plan, dispatches steps to module adapters, and tracks
/// execution through proposed → executing → completed/failed/blocked states.
///
/// Existing screens (Media Library, Story Writer, Character Studio) keep
/// working unchanged. Movie Brain is an orchestration layer on top.

import 'editor/project_model.dart';
import 'movie_brain.dart';
import 'automatic_editing.dart';

/// The lifecycle status of a plan step or an overall plan.
enum ExecutionStatus { proposed, executing, completed, failed, blocked }

/// Which capability module a step targets.
enum BrainModule {
  story,
  character,
  editor,
  autoEdit,
  export,
  timeline,
  shotlist,
  project,
  makeFilm,
  animation,
}

extension BrainModuleName on BrainModule {
  String get label {
    switch (this) {
      case BrainModule.story:
        return 'story';
      case BrainModule.character:
        return 'character';
      case BrainModule.editor:
        return 'editor';
      case BrainModule.autoEdit:
        return 'autoEdit';
      case BrainModule.export:
        return 'export';
      case BrainModule.timeline:
        return 'timeline';
      case BrainModule.shotlist:
        return 'shotlist';
      case BrainModule.project:
        return 'project';
      case BrainModule.makeFilm:
        return 'makeFilm';
      case BrainModule.animation:
        return 'animation';
    }
  }
}

/// A lightweight snapshot of a character profile for cross-module context.
class CharacterProfileSnapshot {
  final String id;
  final String name;
  final String storyRole;
  final String? visualDescription;

  const CharacterProfileSnapshot({
    required this.id,
    required this.name,
    required this.storyRole,
    this.visualDescription,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'storyRole': storyRole,
      if (visualDescription != null) 'visualDescription': visualDescription,
    };
  }

  factory CharacterProfileSnapshot.fromJson(Map<String, dynamic> json) {
    return CharacterProfileSnapshot(
      id: json['id'] as String,
      name: json['name'] as String,
      storyRole: json['storyRole'] as String,
      visualDescription: json['visualDescription'] as String?,
    );
  }
}

class ScenePlanningSnapshot {
  final String id;
  final String title;
  final String description;
  final String location;
  final String timeOfDay;
  final String mood;
  final List<String> characterNames;

  const ScenePlanningSnapshot({
    required this.id,
    required this.title,
    this.description = '',
    this.location = '',
    this.timeOfDay = '',
    this.mood = '',
    this.characterNames = const [],
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'location': location,
    'timeOfDay': timeOfDay,
    'mood': mood,
    'characterNames': characterNames,
  };

  factory ScenePlanningSnapshot.fromJson(Map<String, dynamic> json) =>
      ScenePlanningSnapshot(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        description: json['description'] as String? ?? '',
        location: json['location'] as String? ?? '',
        timeOfDay: json['timeOfDay'] as String? ?? '',
        mood: json['mood'] as String? ?? '',
        characterNames:
            (json['characterNames'] as List?)?.whereType<String>().toList() ??
            const [],
      );
}

/// Shared project context that Movie Brain reads and writes across modules.
///
/// Fields are intentionally optional: Movie Brain never invents data. A field
/// is only populated when the user or a prior step has provided it.
class MovieBrainProjectContext {
  /// User-facing project name, if set.
  final String? projectName;

  /// Backend project identifier that owns this shared context.
  final String? projectId;

  /// Genre chosen by the user (e.g. "Sci-Fi", "Documentary").
  final String? genre;

  /// Target duration chosen by the user (e.g. "5 minutes", "30 seconds").
  final String? targetDuration;

  /// Creative style chosen by the user (e.g. "cinematic", "fast-paced").
  final String? creativeStyle;

  /// Generated story text from the Story Writer, if any.
  final String? currentStory;

  /// Backend story identifier, if a story was generated server-side.
  final String? storyId;

  /// Known character profiles.
  final List<CharacterProfileSnapshot> characters;

  /// IDs of media assets known to the editor.
  final List<String> assetIds;

  /// IDs of audio assets available to project operations.
  final List<String> audioAssetIds;

  /// Whether a music track is currently present in the timeline.
  final bool hasMusic;

  /// IDs of timeline clips in the current edit sequence.
  final List<int> timelineClipIds;

  /// Free-form editing decisions captured across steps.
  final Map<String, dynamic> editingDecisions;

  /// Shot list produced by Movie Brain (input for Cloud Render).
  final List<Map<String, dynamic>> shotList;

  /// Persisted production scenes for cross-module scene planning.
  final List<ScenePlanningSnapshot> scenes;

  /// Package ID returned by POST /render/kaggle/packages (201 response).
  final String? renderPackageId;

  /// When the render package was created.
  final DateTime? renderPackageCreatedAt;

  const MovieBrainProjectContext({
    this.projectName,
    this.projectId,
    this.genre,
    this.targetDuration,
    this.creativeStyle,
    this.currentStory,
    this.storyId,
    this.characters = const [],
    this.assetIds = const [],
    this.audioAssetIds = const [],
    this.hasMusic = false,
    this.timelineClipIds = const [],
    this.editingDecisions = const {},
    this.shotList = const [],
    this.scenes = const [],
    this.renderPackageId,
    this.renderPackageCreatedAt,
  });

  MovieBrainProjectContext copyWith({
    String? projectName,
    String? projectId,
    String? genre,
    String? targetDuration,
    String? creativeStyle,
    String? currentStory,
    String? storyId,
    List<CharacterProfileSnapshot>? characters,
    List<String>? assetIds,
    List<String>? audioAssetIds,
    bool? hasMusic,
    List<int>? timelineClipIds,
    Map<String, dynamic>? editingDecisions,
    List<Map<String, dynamic>>? shotList,
    List<ScenePlanningSnapshot>? scenes,
    String? renderPackageId,
    DateTime? renderPackageCreatedAt,
    bool clearStory = false,
    bool clearCharacters = false,
    bool clearRenderPackage = false,
    bool clearProjectId = false,
  }) {
    return MovieBrainProjectContext(
      projectName: projectName ?? this.projectName,
      projectId: clearProjectId ? null : (projectId ?? this.projectId),
      genre: genre ?? this.genre,
      targetDuration: targetDuration ?? this.targetDuration,
      creativeStyle: creativeStyle ?? this.creativeStyle,
      currentStory: clearStory ? null : (currentStory ?? this.currentStory),
      storyId: clearStory ? null : (storyId ?? this.storyId),
      characters: clearCharacters ? const [] : (characters ?? this.characters),
      assetIds: assetIds ?? this.assetIds,
      audioAssetIds: audioAssetIds ?? this.audioAssetIds,
      hasMusic: hasMusic ?? this.hasMusic,
      timelineClipIds: timelineClipIds ?? this.timelineClipIds,
      editingDecisions: editingDecisions ?? this.editingDecisions,
      shotList: shotList ?? this.shotList,
      scenes: scenes ?? this.scenes,
      renderPackageId: clearRenderPackage
          ? null
          : (renderPackageId ?? this.renderPackageId),
      renderPackageCreatedAt: clearRenderPackage
          ? null
          : (renderPackageCreatedAt ?? this.renderPackageCreatedAt),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (projectName != null) 'projectName': projectName,
      if (projectId != null) 'projectId': projectId,
      if (genre != null) 'genre': genre,
      if (targetDuration != null) 'targetDuration': targetDuration,
      if (creativeStyle != null) 'creativeStyle': creativeStyle,
      if (currentStory != null) 'currentStory': currentStory,
      if (storyId != null) 'storyId': storyId,
      'characters': characters.map((c) => c.toJson()).toList(),
      'assetIds': assetIds,
      'audioAssetIds': audioAssetIds,
      'hasMusic': hasMusic,
      'timelineClipIds': timelineClipIds,
      'editingDecisions': editingDecisions,
      'shotList': shotList,
      'scenes': scenes.map((scene) => scene.toJson()).toList(),
      if (renderPackageId != null) 'renderPackageId': renderPackageId,
      if (renderPackageCreatedAt != null)
        'renderPackageCreatedAt': renderPackageCreatedAt!.toIso8601String(),
    };
  }

  factory MovieBrainProjectContext.fromJson(Map<String, dynamic> json) {
    return MovieBrainProjectContext(
      projectName: json['projectName'] as String?,
      projectId: json['projectId'] as String?,
      genre: json['genre'] as String?,
      targetDuration: json['targetDuration'] as String?,
      creativeStyle: json['creativeStyle'] as String?,
      currentStory: json['currentStory'] as String?,
      storyId: json['storyId'] as String?,
      characters:
          (json['characters'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .map(CharacterProfileSnapshot.fromJson)
              .toList() ??
          const [],
      assetIds:
          (json['assetIds'] as List?)?.whereType<String>().toList() ?? const [],
      audioAssetIds:
          (json['audioAssetIds'] as List?)?.whereType<String>().toList() ??
          const [],
      hasMusic: json['hasMusic'] as bool? ?? false,
      timelineClipIds:
          (json['timelineClipIds'] as List?)?.whereType<int>().toList() ??
          const [],
      editingDecisions:
          (json['editingDecisions'] as Map<String, dynamic>?)?.map(
            (k, v) => MapEntry(k, v),
          ) ??
          const {},
      shotList:
          (json['shotList'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .toList() ??
          const [],
      scenes:
          (json['scenes'] as List?)
              ?.whereType<Map<String, dynamic>>()
              .map(ScenePlanningSnapshot.fromJson)
              .toList() ??
          const [],
      renderPackageId: json['renderPackageId'] as String?,
      renderPackageCreatedAt: json['renderPackageCreatedAt'] is String
          ? DateTime.tryParse(json['renderPackageCreatedAt'] as String)
          : null,
    );
  }
}

/// The outcome of executing a single plan step.
class BrainStepResult {
  final String stepId;
  final ExecutionStatus status;
  final String message;
  final Map<String, dynamic> data;

  const BrainStepResult({
    required this.stepId,
    required this.status,
    required this.message,
    this.data = const {},
  });

  BrainStepResult copyWith({
    ExecutionStatus? status,
    String? message,
    Map<String, dynamic>? data,
  }) {
    return BrainStepResult(
      stepId: stepId,
      status: status ?? this.status,
      message: message ?? this.message,
      data: data ?? this.data,
    );
  }
}

/// A single actionable step in a Movie Brain plan.
class BrainStep {
  /// Unique identifier for the step within a plan.
  final String id;

  /// Human-readable description of what the step does.
  final String description;

  /// Capability module that owns this step.
  final BrainModule module;

  /// Whether the user must approve before execution.
  final bool requiresApproval;

  /// Current lifecycle status.
  final ExecutionStatus status;

  const BrainStep({
    required this.id,
    required this.description,
    required this.module,
    required this.requiresApproval,
    this.status = ExecutionStatus.proposed,
  });

  String? get operationId => switch (this) {
    BrainStoryStep() => 'write_story',
    BrainCharacterStep() => 'create_character',
    BrainEditCharacterStep() => 'edit_character',
    BrainSceneCharacterStep() => 'add_character_to_scene',
    BrainEditorStep(commandType: MovieBrainCommandType.addClip) => 'add_clip',
    BrainEditorStep(commandType: MovieBrainCommandType.trimClip) => 'trim_clip',
    BrainEditorStep(commandType: MovieBrainCommandType.exportSequence) =>
      'export',
    BrainExportStep() => 'export',
    BrainTimelineStep(op: TimelineOp.remove) => 'remove_clip',
    BrainTimelineStep(op: TimelineOp.reorder) => 'reorder_clip',
    BrainTimelineStep(op: TimelineOp.split) => 'split_clip',
    BrainProjectEditStep(:final op) => op,
    BrainAutoEditStep() => 'auto_edit',
    BrainShotlistStep() => 'generate_shotlist',
    BrainMakeFilmStep() => 'make_film',
    BrainCreate3DCharacterStep() => 'create_3d_character',
    BrainRigCharacterStep() => 'rig_character',
    BrainBindMeshToRigStep() => 'bind_mesh_to_rig',
    BrainCreateWalkAnimationStep() => 'create_walk_animation',
    BrainCreate3DEnvironmentStep() => 'create_3d_environment',
    BrainSetupCameraLightingStep() => 'setup_camera_lighting',
    BrainRenderAnimationStep() => 'render_animation',
    BrainImportRenderedAnimationStep() => 'import_rendered_animation',
    _ => null,
  };

  Map<String, Object?> get operationParameters => switch (this) {
    BrainStoryStep(:final idea, :final title, :final genre, :final duration) =>
      {'idea': idea, 'title': title, 'genre': genre, 'duration': duration},
    BrainCharacterStep(:final name, :final fields) => {'name': name, ...fields},
    BrainEditCharacterStep(:final name, :final field, :final newValue) => {
      'name': name,
      'field': field,
      'new_value': newValue,
    },
    BrainSceneCharacterStep(:final characterName, :final sceneTitle) => {
      'name': characterName,
      'scene': sceneTitle,
    },
    BrainEditorStep(
      :final assetReference,
      :final clipReference,
      :final startSeconds,
      :final endSeconds,
    ) =>
      {
        'asset': assetReference,
        'clip': clipReference,
        'start': startSeconds,
        'end': endSeconds,
      },
    BrainExportStep() => const {},
    BrainTimelineStep(
      :final clipPosition,
      :final toPosition,
      :final atSeconds,
    ) =>
      {'clip': clipPosition, 'to_position': toPosition, 'at': atSeconds},
    BrainProjectEditStep(:final args) => args,
    BrainAutoEditStep(:final targetDuration, :final style, :final clipIds) => {
      'target_seconds': targetDuration,
      'style': style.name,
      'clip_ids': clipIds,
    },
    BrainShotlistStep(:final idea, :final maxShots) => {
      'idea': idea,
      'max_shots': maxShots,
    },
    BrainMakeFilmStep() => const {},
    BrainCreate3DCharacterStep(:final characterName, :final characterDescription, :final targetPolyCount) => {
      if (characterName != null) 'name': characterName,
      if (characterDescription != null) 'description': characterDescription,
      if (targetPolyCount != null) 'target_poly_count': targetPolyCount,
    },
    BrainRigCharacterStep(:final characterName) => {'name': characterName},
    BrainBindMeshToRigStep(:final characterName) => {'name': characterName},
    BrainCreateWalkAnimationStep(:final characterName, :final durationSeconds, :final loop) => {
      'name': characterName,
      if (durationSeconds != null) 'duration_seconds': durationSeconds,
      'loop': loop,
    },
    BrainCreate3DEnvironmentStep(:final environmentType) => {'environment_type': environmentType},
    BrainSetupCameraLightingStep(:final cameraAngle, :final lightingStyle) => {
      'camera_angle': cameraAngle,
      'lighting_style': lightingStyle,
    },
    BrainRenderAnimationStep(:final startFrame, :final endFrame, :final resolution) => {
      if (startFrame != null) 'start_frame': startFrame,
      if (endFrame != null) 'end_frame': endFrame,
      if (resolution != null) 'resolution': resolution,
    },
    BrainImportRenderedAnimationStep(:final sourcePath) => {
      if (sourcePath != null) 'source_path': sourcePath,
    },
    _ => const {},
  };

  BrainStep copyWith({ExecutionStatus? status}) {
    return BrainStep(
      id: id,
      description: description,
      module: module,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

typedef BrainOperationValidator = String? Function(
  BrainStep step,
  MovieBrainProjectContext context,
);
typedef BrainOperationProgress = void Function(String message);
typedef BrainOperationHandler = Future<BrainStepResult> Function(
  BrainStep step,
  MovieBrainProjectContext context,
);

class BrainActionDefinition {
  const BrainActionDefinition({
    required this.id,
    required this.description,
    required this.module,
    this.requiredParameters = const [],
    this.dependencies = const [],
    this.requiresConfirmation = true,
    this.validate,
  });

  final String id;
  final String description;
  final BrainModule module;
  final List<String> requiredParameters;
  final List<String> dependencies;
  final bool requiresConfirmation;
  final BrainOperationValidator? validate;
}

class BrainActionRegistry {
  BrainActionRegistry(Iterable<BrainActionDefinition> definitions)
    : _definitions = {
        for (final definition in definitions) definition.id: definition,
      };

  final Map<String, BrainActionDefinition> _definitions;
  final Map<String, BrainOperationHandler> _handlers = {};

  List<BrainActionDefinition> get definitions =>
      List.unmodifiable(_definitions.values);

  BrainActionDefinition? definition(String id) => _definitions[id];

  void registerHandler(String id, BrainOperationHandler handler) {
    if (!_definitions.containsKey(id)) {
      throw ArgumentError.value(
        id,
        'id',
        'No action definition is registered.',
      );
    }
    _handlers[id] = handler;
  }

  BrainOperationHandler? handler(String id) => _handlers[id];

  List<BrainActionDefinition> get availableOperations => [
    for (final definition in _definitions.values)
      if (_handlers.containsKey(definition.id)) definition,
  ];
}

final List<BrainActionDefinition> brainActionDefinitions = [
  const BrainActionDefinition(
    id: 'add_clip',
    description: 'Add an existing media asset to the timeline.',
    module: BrainModule.editor,
    requiredParameters: ['asset'],
    dependencies: ['media_library'],
    requiresConfirmation: false,
  ),
  const BrainActionDefinition(
    id: 'trim_clip',
    description: 'Set a timeline clip trim range.',
    module: BrainModule.editor,
    requiredParameters: ['clip', 'start', 'end'],
    dependencies: ['timeline'],
  ),
  const BrainActionDefinition(
    id: 'remove_clip',
    description: 'Remove a clip from the timeline.',
    module: BrainModule.timeline,
    requiredParameters: ['clip'],
    dependencies: ['timeline'],
  ),
  const BrainActionDefinition(
    id: 'reorder_clip',
    description: 'Move a clip to another timeline position.',
    module: BrainModule.timeline,
    requiredParameters: ['clip', 'to_position'],
    dependencies: ['timeline'],
  ),
  const BrainActionDefinition(
    id: 'split_clip',
    description: 'Split a timeline clip at a time.',
    module: BrainModule.timeline,
    requiredParameters: ['clip', 'at'],
    dependencies: ['timeline'],
  ),
  const BrainActionDefinition(
    id: 'set_volume',
    description: 'Change clip, music, or movie volume.',
    module: BrainModule.project,
    requiredParameters: ['volume_percent'],
    validate: _validateVolumeAction,
  ),
  const BrainActionDefinition(
    id: 'add_music',
    description: 'Add a library audio asset as background music.',
    module: BrainModule.project,
    requiredParameters: ['music'],
    dependencies: ['audio_library'],
  ),
  const BrainActionDefinition(
    id: 'fade',
    description: 'Set an audio or video fade.',
    module: BrainModule.project,
    requiredParameters: ['seconds'],
    validate: _validateFadeAction,
  ),
  const BrainActionDefinition(
    id: 'add_title',
    description: 'Add a title to the exported movie.',
    module: BrainModule.project,
    requiredParameters: ['text', 'duration_seconds'],
    dependencies: ['timeline'],
  ),
  const BrainActionDefinition(
    id: 'add_credits',
    description: 'Add end credits to the exported movie.',
    module: BrainModule.project,
    requiredParameters: ['text'],
    dependencies: ['timeline'],
  ),
  const BrainActionDefinition(
    id: 'add_transition',
    description: 'Set a transition between timeline clips.',
    module: BrainModule.project,
    requiredParameters: ['seconds'],
    dependencies: ['timeline'],
    validate: _validateTransitionAction,
  ),
  const BrainActionDefinition(
    id: 'set_speed',
    description: 'Change timeline playback speed or direction.',
    module: BrainModule.project,
    dependencies: ['timeline'],
    validate: _validateSpeedAction,
  ),
  const BrainActionDefinition(
    id: 'make_subtitles',
    description: 'Transcribe the movie audio with offline Whisper.',
    module: BrainModule.project,
    dependencies: ['timeline'],
  ),
  const BrainActionDefinition(
    id: 'set_export',
    description: 'Configure the export resolution and aspect ratio.',
    module: BrainModule.project,
    validate: _validateExportAction,
  ),
  const BrainActionDefinition(
    id: 'export',
    description: 'Render the current timeline to an MP4.',
    module: BrainModule.export,
    dependencies: ['timeline'],
  ),
  const BrainActionDefinition(
    id: 'undo',
    description: 'Undo the most recent project edit.',
    module: BrainModule.project,
  ),
  const BrainActionDefinition(
    id: 'redo',
    description: 'Redo the most recently undone project edit.',
    module: BrainModule.project,
  ),
  const BrainActionDefinition(
    id: 'write_story',
    description: 'Generate a story through Story Writer.',
    module: BrainModule.story,
    requiredParameters: ['idea'],
  ),
  const BrainActionDefinition(
    id: 'create_character',
    description: 'Create a character profile.',
    module: BrainModule.character,
    requiredParameters: ['name'],
  ),
  const BrainActionDefinition(
    id: 'edit_character',
    description: 'Update a supported field on a character profile.',
    module: BrainModule.character,
    requiredParameters: ['name', 'field', 'new_value'],
    dependencies: ['character'],
  ),
  const BrainActionDefinition(
    id: 'add_character_to_scene',
    description: 'Add a character to an existing scene.',
    module: BrainModule.character,
    requiredParameters: ['name', 'scene'],
    dependencies: ['character', 'scene'],
  ),
  const BrainActionDefinition(
    id: 'auto_edit',
    description: 'Create a proposed first cut from selected media.',
    module: BrainModule.autoEdit,
    requiredParameters: ['target_seconds'],
    dependencies: ['media_library'],
  ),
  const BrainActionDefinition(
    id: 'generate_shotlist',
    description: 'Generate a shot list from the current story or an idea.',
    module: BrainModule.shotlist,
    requiredParameters: ['max_shots'],
    validate: _validateShotlistAction,
  ),
  const BrainActionDefinition(
    id: 'make_film',
    description: 'Open the Make Film production guide.',
    module: BrainModule.makeFilm,
  ),
  const BrainActionDefinition(
    id: 'create_3d_character',
    description: 'Create an original low-poly 3D character model.',
    module: BrainModule.animation,
    dependencies: ['blender'],
  ),
  const BrainActionDefinition(
    id: 'rig_character',
    description: 'Generate a body rig (armature) for a 3D character.',
    module: BrainModule.animation,
    dependencies: ['blender', 'character_3d_model'],
  ),
  const BrainActionDefinition(
    id: 'bind_mesh_to_rig',
    description: 'Bind a 3D character mesh to its rig.',
    module: BrainModule.animation,
    dependencies: ['blender', 'rigged_character'],
  ),
  const BrainActionDefinition(
    id: 'create_walk_animation',
    description: 'Create a basic walking animation for a rigged character.',
    module: BrainModule.animation,
    dependencies: ['blender', 'bound_character'],
  ),
  const BrainActionDefinition(
    id: 'create_3d_environment',
    description: 'Create a simple 3D environment for an animated scene.',
    module: BrainModule.animation,
    dependencies: ['blender'],
  ),
  const BrainActionDefinition(
    id: 'setup_camera_lighting',
    description: 'Set up camera and lighting for an animated scene.',
    module: BrainModule.animation,
    dependencies: ['blender', 'character_or_environment'],
  ),
  const BrainActionDefinition(
    id: 'render_animation',
    description: 'Render an animated scene to video or image sequence.',
    module: BrainModule.animation,
    dependencies: ['blender', 'animated_scene'],
  ),
  const BrainActionDefinition(
    id: 'import_rendered_animation',
    description: 'Import a rendered animation into the media library.',
    module: BrainModule.animation,
    dependencies: ['ffmpeg'],
  ),
];

String? _validateVolumeAction(
  BrainStep step,
  MovieBrainProjectContext context,
) {
  final target = step.operationParameters['target'];
  if (target == 'music' && !context.hasMusic) {
    return 'Add music to the project before changing its volume.';
  }
  if (target != 'music' && context.timelineClipIds.isEmpty) {
    return 'Add a clip to the timeline before changing volume.';
  }
  return null;
}

String? _validateFadeAction(BrainStep step, MovieBrainProjectContext context) {
  final target = step.operationParameters['target'];
  if (target == 'music' && !context.hasMusic) {
    return 'Add music to the project before setting its fade.';
  }
  if (target != 'music' && context.timelineClipIds.isEmpty) {
    return 'Add a clip to the timeline before setting a fade.';
  }
  return null;
}

String? _validateTransitionAction(
  BrainStep step,
  MovieBrainProjectContext context,
) {
  if (context.timelineClipIds.length < 2) {
    return 'Add at least two clips before setting a transition.';
  }
  return null;
}

String? _validateSpeedAction(BrainStep step, MovieBrainProjectContext context) {
  final parameters = step.operationParameters;
  if (parameters['speed'] == null && parameters['reverse'] is! bool) {
    return 'Provide a speed or playback direction.';
  }
  return null;
}

String? _validateExportAction(
  BrainStep step,
  MovieBrainProjectContext context,
) {
  final parameters = step.operationParameters;
  if (!parameters.keys.any(
    (key) => parameters[key] != null && parameters[key] != '',
  )) {
    return 'Provide at least one export setting.';
  }
  return null;
}

String? _validateShotlistAction(
  BrainStep step,
  MovieBrainProjectContext context,
) {
  final idea = step.operationParameters['idea'];
  if ((context.currentStory == null || context.currentStory!.trim().isEmpty) &&
      (idea is! String || idea.trim().isEmpty)) {
    return 'Write a story or provide an idea before generating a shot list.';
  }
  return null;
}

/// Generate a story via the Story Writer.
class BrainStoryStep extends BrainStep {
  final String idea;
  final String? title;
  final String? genre;
  final String? duration;

  const BrainStoryStep({
    required super.id,
    required super.description,
    required this.idea,
    this.title,
    this.genre,
    this.duration,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.story);

  @override
  BrainStoryStep copyWith({ExecutionStatus? status}) {
    return BrainStoryStep(
      id: id,
      description: description,
      idea: idea,
      title: title,
      genre: genre,
      duration: duration,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Create or update a character via Character Studio.
class BrainCharacterStep extends BrainStep {
  final String name;
  final Map<String, String> fields;

  const BrainCharacterStep({
    required super.id,
    required super.description,
    required this.name,
    this.fields = const {},
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.character);

  @override
  BrainCharacterStep copyWith({ExecutionStatus? status}) {
    return BrainCharacterStep(
      id: id,
      description: description,
      name: name,
      fields: fields,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Update a specific field of an existing character via Character Studio.
class BrainEditCharacterStep extends BrainStep {
  final String name;
  final String? field;
  final String? newValue;

  const BrainEditCharacterStep({
    required super.id,
    required super.description,
    required this.name,
    this.field,
    this.newValue,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.character);

  @override
  BrainEditCharacterStep copyWith({ExecutionStatus? status}) {
    return BrainEditCharacterStep(
      id: id,
      description: description,
      name: name,
      field: field,
      newValue: newValue,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Add a character to a scene in Scene Director.
class BrainSceneCharacterStep extends BrainStep {
  final String characterName;
  final String sceneTitle;

  const BrainSceneCharacterStep({
    required super.id,
    required super.description,
    required this.characterName,
    required this.sceneTitle,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.character);

  @override
  BrainSceneCharacterStep copyWith({ExecutionStatus? status}) {
    return BrainSceneCharacterStep(
      id: id,
      description: description,
      characterName: characterName,
      sceneTitle: sceneTitle,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Edit the timeline (add / trim / reorder) via the Media Library editor.
class BrainEditorStep extends BrainStep {
  final MovieBrainCommandType commandType;
  final String? assetReference;
  final String? clipReference;
  final double? startSeconds;
  final double? endSeconds;
  final double? durationSeconds;

  const BrainEditorStep({
    required super.id,
    required super.description,
    required this.commandType,
    this.assetReference,
    this.clipReference,
    this.startSeconds,
    this.endSeconds,
    this.durationSeconds,
    super.requiresApproval = false,
    super.status,
  }) : super(module: BrainModule.editor);

  @override
  BrainEditorStep copyWith({ExecutionStatus? status}) {
    return BrainEditorStep(
      id: id,
      description: description,
      commandType: commandType,
      assetReference: assetReference,
      clipReference: clipReference,
      startSeconds: startSeconds,
      endSeconds: endSeconds,
      durationSeconds: durationSeconds,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Run Automatic Cinematic Editing to create a proposed first cut.
class BrainAutoEditStep extends BrainStep {
  final List<String> clipIds;
  final double targetDuration;
  final EditingStyle style;

  const BrainAutoEditStep({
    required super.id,
    required super.description,
    required this.clipIds,
    required this.targetDuration,
    required this.style,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.autoEdit);

  @override
  BrainAutoEditStep copyWith({ExecutionStatus? status}) {
    return BrainAutoEditStep(
      id: id,
      description: description,
      clipIds: clipIds,
      targetDuration: targetDuration,
      style: style,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Export the current sequence as MP4 via the FFmpeg pipeline.
class BrainExportStep extends BrainStep {
  const BrainExportStep({
    required super.id,
    required super.description,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.export);

  @override
  BrainExportStep copyWith({ExecutionStatus? status}) {
    return BrainExportStep(
      id: id,
      description: description,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Timeline operations Movie Brain can request beyond add/trim.
enum TimelineOp { remove, reorder, split, setVolume, addMusic, addTitle }

/// Change the edit sequence (remove, reorder, split) or its sound and titles.
class BrainTimelineStep extends BrainStep {
  final TimelineOp op;

  /// 1-based sequence position of the clip, when the operation targets one.
  final int? clipPosition;

  /// Target 1-based position for [TimelineOp.reorder].
  final int? toPosition;

  /// Seconds inside the clip for [TimelineOp.split], or seconds into the
  /// movie for [TimelineOp.addTitle].
  final double? atSeconds;

  final double? volumePercent;
  final String? music;
  final String? text;
  final double? durationSeconds;

  const BrainTimelineStep({
    required super.id,
    required super.description,
    required this.op,
    this.clipPosition,
    this.toPosition,
    this.atSeconds,
    this.volumePercent,
    this.music,
    this.text,
    this.durationSeconds,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.timeline);

  @override
  BrainTimelineStep copyWith({ExecutionStatus? status}) {
    return BrainTimelineStep(
      id: id,
      description: description,
      op: op,
      clipPosition: clipPosition,
      toPosition: toPosition,
      atSeconds: atSeconds,
      volumePercent: volumePercent,
      music: music,
      text: text,
      durationSeconds: durationSeconds,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Project edits: sound, music, fades, titles, credits, transitions, export
/// format, undo and redo. [op] is the backend action name (e.g. 'fade') and
/// [args] its checked fields, applied by the editor through one callback.
class BrainProjectEditStep extends BrainStep {
  final String op;
  final Map<String, dynamic> args;

  const BrainProjectEditStep({
    required super.id,
    required super.description,
    required this.op,
    this.args = const {},
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.project);

  @override
  BrainProjectEditStep copyWith({ExecutionStatus? status}) {
    return BrainProjectEditStep(
      id: id,
      description: description,
      op: op,
      args: args,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Break the current story (or an idea) into a numbered shot list.
class BrainShotlistStep extends BrainStep {
  final String? idea;
  final int maxShots;

  const BrainShotlistStep({
    required super.id,
    required super.description,
    this.idea,
    this.maxShots = 8,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.shotlist);

  @override
  BrainShotlistStep copyWith({ExecutionStatus? status}) {
    return BrainShotlistStep(
      id: id,
      description: description,
      idea: idea,
      maxShots: maxShots,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Open the Make Film guided flow screen (8-step checklist).
class BrainMakeFilmStep extends BrainStep {
  const BrainMakeFilmStep({
    required super.id,
    super.requiresApproval = true,
    super.status,
  }) : super(
         module: BrainModule.makeFilm,
         description: 'Open the Make Film step-by-step guide.',
       );

  @override
  BrainMakeFilmStep copyWith({ExecutionStatus? status}) {
    return BrainMakeFilmStep(
      id: id,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Create an original low-poly 3D character model (requires Blender).
class BrainCreate3DCharacterStep extends BrainStep {
  final String? characterName;
  final String? characterDescription;
  final int? targetPolyCount;

  const BrainCreate3DCharacterStep({
    required super.id,
    required super.description,
    this.characterName,
    this.characterDescription,
    this.targetPolyCount,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.animation);

  @override
  BrainCreate3DCharacterStep copyWith({ExecutionStatus? status}) {
    return BrainCreate3DCharacterStep(
      id: id,
      description: description,
      characterName: characterName,
      characterDescription: characterDescription,
      targetPolyCount: targetPolyCount,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Generate a body rig (armature) for a 3D character (requires Blender).
class BrainRigCharacterStep extends BrainStep {
  final String characterName;

  const BrainRigCharacterStep({
    required super.id,
    required super.description,
    required this.characterName,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.animation);

  @override
  BrainRigCharacterStep copyWith({ExecutionStatus? status}) {
    return BrainRigCharacterStep(
      id: id,
      description: description,
      characterName: characterName,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Bind a 3D character mesh to its rig (requires Blender).
class BrainBindMeshToRigStep extends BrainStep {
  final String characterName;

  const BrainBindMeshToRigStep({
    required super.id,
    required super.description,
    required this.characterName,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.animation);

  @override
  BrainBindMeshToRigStep copyWith({ExecutionStatus? status}) {
    return BrainBindMeshToRigStep(
      id: id,
      description: description,
      characterName: characterName,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Create a basic walking animation for a rigged character (requires Blender).
class BrainCreateWalkAnimationStep extends BrainStep {
  final String characterName;
  final double? durationSeconds;
  final bool loop;

  const BrainCreateWalkAnimationStep({
    required super.id,
    required super.description,
    required this.characterName,
    this.durationSeconds,
    this.loop = true,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.animation);

  @override
  BrainCreateWalkAnimationStep copyWith({ExecutionStatus? status}) {
    return BrainCreateWalkAnimationStep(
      id: id,
      description: description,
      characterName: characterName,
      durationSeconds: durationSeconds,
      loop: loop,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Create a simple 3D environment for an animated scene (requires Blender).
class BrainCreate3DEnvironmentStep extends BrainStep {
  final String environmentType;

  const BrainCreate3DEnvironmentStep({
    required super.id,
    required super.description,
    required this.environmentType,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.animation);

  @override
  BrainCreate3DEnvironmentStep copyWith({ExecutionStatus? status}) {
    return BrainCreate3DEnvironmentStep(
      id: id,
      description: description,
      environmentType: environmentType,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Set up camera and lighting for an animated scene (requires Blender).
class BrainSetupCameraLightingStep extends BrainStep {
  final String cameraAngle;
  final String lightingStyle;

  const BrainSetupCameraLightingStep({
    required super.id,
    required super.description,
    required this.cameraAngle,
    required this.lightingStyle,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.animation);

  @override
  BrainSetupCameraLightingStep copyWith({ExecutionStatus? status}) {
    return BrainSetupCameraLightingStep(
      id: id,
      description: description,
      cameraAngle: cameraAngle,
      lightingStyle: lightingStyle,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Render an animated scene to video or image sequence (requires Blender).
class BrainRenderAnimationStep extends BrainStep {
  final int? startFrame;
  final int? endFrame;
  final String? resolution;

  const BrainRenderAnimationStep({
    required super.id,
    required super.description,
    this.startFrame,
    this.endFrame,
    this.resolution,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.animation);

  @override
  BrainRenderAnimationStep copyWith({ExecutionStatus? status}) {
    return BrainRenderAnimationStep(
      id: id,
      description: description,
      startFrame: startFrame,
      endFrame: endFrame,
      resolution: resolution,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Import a rendered animation into the media library (uses FFmpeg).
class BrainImportRenderedAnimationStep extends BrainStep {
  final String? sourcePath;

  const BrainImportRenderedAnimationStep({
    required super.id,
    required super.description,
    this.sourcePath,
    super.requiresApproval = true,
    super.status,
  }) : super(module: BrainModule.animation);

  @override
  BrainImportRenderedAnimationStep copyWith({ExecutionStatus? status}) {
    return BrainImportRenderedAnimationStep(
      id: id,
      description: description,
      sourcePath: sourcePath,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// Ask the user for clarification before proceeding.
class BrainClarificationStep extends BrainStep {
  final String question;

  const BrainClarificationStep({
    required super.id,
    required this.question,
    super.requiresApproval = false,
    super.status,
  }) : super(module: BrainModule.editor, description: question);

  @override
  BrainClarificationStep copyWith({ExecutionStatus? status}) {
    return BrainClarificationStep(
      id: id,
      question: question,
      requiresApproval: requiresApproval,
      status: status ?? this.status,
    );
  }
}

/// A complete action plan produced by the orchestrator.
class MovieBrainPlan {
  final String id;
  final String summary;
  final List<BrainStep> steps;
  final bool needsConfirmation;
  final ExecutionStatus status;

  const MovieBrainPlan({
    required this.id,
    required this.summary,
    required this.steps,
    required this.needsConfirmation,
    this.status = ExecutionStatus.proposed,
  });

  bool get allCompleted =>
      steps.isNotEmpty &&
      steps.every((s) => s.status == ExecutionStatus.completed);

  bool get anyFailed => steps.any((s) => s.status == ExecutionStatus.failed);

  MovieBrainPlan copyWith({List<BrainStep>? steps, ExecutionStatus? status}) {
    return MovieBrainPlan(
      id: id,
      summary: summary,
      steps: steps ?? this.steps,
      needsConfirmation: needsConfirmation,
      status: status ?? this.status,
    );
  }
}

/// Result returned by the orchestrator's parse method.
class MovieBrainParseResult {
  final MovieBrainPlan plan;
  final List<BrainStepResult> stepResults;

  /// True when the plan came from the AI rather than keyword matching.
  final bool usedAi;

  /// A message to show next to the plan, e.g. why the AI was not used.
  final String? notice;

  const MovieBrainParseResult({
    required this.plan,
    this.stepResults = const [],
    this.usedAi = false,
    this.notice,
  });
}

/// Turns a sentence into steps using an AI. Throws [BrainInterpreterException]
/// when the AI cannot be reached, so the orchestrator can fall back.
typedef BrainInterpreter = Future<List<BrainStep>> Function(String instruction);

class BrainInterpreterException implements Exception {
  const BrainInterpreterException(this.message, {this.code = 'ai_error'});
  final String code;
  final String message;

  @override
  String toString() => message;
}

/// Registry of capability adapters that Movie Brain dispatches to.
abstract class BrainCapabilityAdapter {
  /// Whether this adapter can handle the given step module.
  bool supports(BrainModule module);

  /// Execute a step against the real module functionality.
  Future<BrainStepResult> execute(
    BrainStep step,
    MovieBrainProjectContext context,
  );
}

/// The central orchestrator: parses intent, plans, dispatches, and verifies.
class MovieBrainOrchestrator {
  MovieBrainOrchestrator({BrainActionRegistry? actionRegistry})
    : actionRegistry =
          actionRegistry ?? BrainActionRegistry(brainActionDefinitions);

  final BrainActionRegistry actionRegistry;
  final List<BrainCapabilityAdapter> _adapters = [];

  /// Register a capability adapter. Adapters are consulted in registration
  /// order; the first adapter that [supports] an operation's module handles it.
  void registerAdapter(BrainCapabilityAdapter adapter) {
    _adapters.add(adapter);
    for (final definition in actionRegistry.definitions) {
      if (adapter.supports(definition.module) &&
          actionRegistry.handler(definition.id) == null) {
        actionRegistry.registerHandler(definition.id, adapter.execute);
      }
    }
  }

  bool _needsConfirmation(List<BrainStep> steps) => steps.any((step) {
    final id = step.operationId;
    return actionRegistry.definition(id ?? '')?.requiresConfirmation ??
        step.requiresApproval;
  });

  /// Parse a natural-language instruction into an executable plan.
  ///
  /// The [context] provides shared project state that may inform resolution
  /// (e.g. which clips are already in the timeline). The returned plan is
  /// always [ExecutionStatus.proposed]; no side effects occur here.
  MovieBrainParseResult parse(
    String instruction, {
    required MovieBrainProjectContext context,
  }) {
    final trimmed = instruction.trim();
    if (trimmed.isEmpty) {
      return MovieBrainParseResult(
        plan: const MovieBrainPlan(
          id: '',
          summary: 'No instruction provided.',
          steps: [],
          needsConfirmation: false,
        ),
        stepResults: const [
          BrainStepResult(
            stepId: '',
            status: ExecutionStatus.failed,
            message: 'Please type a Movie Brain instruction.',
          ),
        ],
      );
    }

    final steps = _classifyIntent(trimmed, context: context);
    final plan = MovieBrainPlan(
      id: _planId(trimmed),
      summary: _summarizePlan(steps),
      steps: steps,
      needsConfirmation: _needsConfirmation(steps),
    );

    return MovieBrainParseResult(plan: plan);
  }

  /// Parse with the AI first, falling back to keyword matching when the AI
  /// is unavailable. Like [parse], this has no side effects.
  Future<MovieBrainParseResult> interpret(
    String instruction, {
    required MovieBrainProjectContext context,
    BrainInterpreter? interpreter,
  }) async {
    final trimmed = instruction.trim();
    if (trimmed.isEmpty || interpreter == null) {
      return parse(instruction, context: context);
    }
    try {
      final steps = await interpreter(trimmed);
      if (steps.isEmpty) return parse(instruction, context: context);
      return MovieBrainParseResult(
        plan: MovieBrainPlan(
          id: _planId(trimmed),
          summary: _summarizePlan(steps),
          steps: steps,
          needsConfirmation: _needsConfirmation(steps),
        ),
        usedAi: true,
      );
    } on BrainInterpreterException catch (error) {
      final fallback = parse(instruction, context: context);
      return MovieBrainParseResult(
        plan: fallback.plan,
        stepResults: fallback.stepResults,
        notice: '${error.message} Using basic keyword commands for now.',
      );
    }
  }

  /// Execute an approved step and return a verified result.
  ///
  /// The result status reflects the real outcome of the underlying module
  /// operation. A [ExecutionStatus.completed] status is only returned when
  /// the adapter confirms success against real backend/application state.
  Future<BrainStepResult> executeStep(
    BrainStep step, {
    required MovieBrainProjectContext context,
    BrainOperationProgress? onProgress,
  }) async {
    // Steps already in a terminal state (e.g. parser errors) bypass the adapter.
    if (step.status == ExecutionStatus.failed ||
        step.status == ExecutionStatus.blocked) {
      return BrainStepResult(
        stepId: step.id,
        status: step.status,
        message: step.description,
      );
    }

    final operationId = step.operationId;
    final definition = operationId == null
        ? null
        : actionRegistry.definition(operationId);
    if (definition == null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.blocked,
        message:
            'No executable operation is registered for ${step.description}.',
      );
    }
    if (definition.module != step.module) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Operation "$operationId" is registered for the wrong module.',
      );
    }

    final handler = actionRegistry.handler(definition.id);
    if (handler == null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.blocked,
        message: 'No capability registered for module ${step.module.label}.',
      );
    }

    final validationError = _validateOperation(definition, step, context);
    if (validationError != null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: validationError,
      );
    }

    try {
      onProgress?.call('Executing ${definition.description}');
      final result = await handler(step, context);
      onProgress?.call(result.message);
      return BrainStepResult(
        stepId: step.id,
        status: result.status,
        message: result.message,
        data: result.data,
      );
    } on Exception catch (error) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.failed,
        message: 'Step failed: $error',
      );
    }
  }

  String? _validateOperation(
    BrainActionDefinition definition,
    BrainStep step,
    MovieBrainProjectContext context,
  ) {
    final parameters = step.operationParameters;
    for (final parameter in definition.requiredParameters) {
      final value = parameters[parameter];
      if (value == null || (value is String && value.trim().isEmpty)) {
        return 'Operation "${definition.id}" requires "$parameter".';
      }
    }

    for (final dependency in definition.dependencies) {
      switch (dependency) {
        case 'media_library':
          if (context.assetIds.isEmpty) {
            return 'Import media before this operation.';
          }
        case 'audio_library':
          // The adapter resolves the requested filename and can give a
          // precise error when the named track is unavailable.
          continue;
        case 'timeline':
          if (context.timelineClipIds.isEmpty) {
            return 'Add at least one clip to the sequence before this operation.';
          }
        case 'character':
          final name = parameters['name'];
          if (name is! String ||
              !context.characters.any(
                (character) =>
                    character.name.toLowerCase() == name.toLowerCase(),
              )) {
            return 'The character was not found in the project.';
          }
        case 'scene':
          final title = parameters['scene'];
          if (title is! String ||
              !context.scenes.any(
                (scene) => scene.title.toLowerCase() == title.toLowerCase(),
              )) {
            return 'The scene was not found in the project.';
          }
        case 'blender':
          return 'Blender is not installed on this system. Install Blender from blender.org and set BLENDER_PATH, or run on a machine with Blender available.';
        case 'ffmpeg':
          return 'FFmpeg is not configured. Set FFMPEG_PATH and FFPROBE_PATH.';
        case 'character_3d_model':
          return 'No 3D character model exists yet. Create a 3D character model first (requires Blender).';
        case 'rigged_character':
          return 'No rigged character exists yet. Rig the character first (requires Blender).';
        case 'bound_character':
          return 'No bound character exists yet. Bind the mesh to the rig first (requires Blender).';
        case 'character_or_environment':
          return 'No character or environment scene exists yet. Create a character and environment first (requires Blender).';
        case 'animated_scene':
          return 'No animated scene exists yet. Create and animate the character first (requires Blender).';
      }
    }
    return definition.validate?.call(step, context);
  }

  // --------------------------------------------------------------------------
  // Intent classification (deterministic, no LLM)
  // --------------------------------------------------------------------------

  List<BrainStep> _classifyIntent(
    String instruction, {
    required MovieBrainProjectContext context,
  }) {
    final lower = instruction.toLowerCase();

    // Cross-module story request first (multi-step workflows).
    final storyMatch = _tryStoryInstruction(lower, original: instruction);
    if (storyMatch != null) return [storyMatch];

    // 3D animation request ("create a 3D cartoon character", "make it walk",
    // "animate a scene"). Returns a multi-step production plan; individual
    // steps report blocked when Blender is unavailable. Checked before
    // character creation so "create 3d animated character" routes to
    // animation rather than a plain character profile.
    final animationMatch = _tryAnimationInstruction(lower, original: instruction);
    if (animationMatch != null) return animationMatch;

    // Automatic editing request.
    final autoEditMatch = _tryAutoEditInstruction(lower, context: context);
    if (autoEditMatch != null) return [autoEditMatch];

    // Character creation request.
    final charMatch = _tryCharacterInstruction(lower, original: instruction);
    if (charMatch != null) return [charMatch];

    // Subtitles request ("add subtitles", "make subtitles in English").
    final subtitlesMatch = trySubtitlesInstruction(lower);
    if (subtitlesMatch != null) return [subtitlesMatch];

    // Speed request ("slow motion on clip 2", "play the last clip backwards").
    final speedMatch = trySpeedInstruction(
      lower,
      clipCount: context.timelineClipIds.length,
    );
    if (speedMatch != null) return [speedMatch];

    // Export request.
    if (_containsWord(lower, 'export') || _containsWord(lower, 'render')) {
      return [
        const BrainExportStep(
          id: 'export-1',
          description: 'Export the current sequence as MP4.',
          requiresApproval: true,
        ),
      ];
    }

    // Delegate editor commands to the existing Movie Brain V1 parser.
    final v1Result = MovieBrainParser().parse(instruction);
    if (v1Result is MovieBrainCommand) {
      return [_v1CommandToStep(v1Result)];
    }
    if (v1Result is MovieBrainClarification) {
      return [
        BrainClarificationStep(
          id: 'clarify-1',
          question: v1Result.question,
          requiresApproval: false,
        ),
      ];
    }
    if (v1Result is MovieBrainInvalid) {
      return [
        BrainStep(
          id: 'invalid-1',
          description: v1Result.reason,
          module: BrainModule.editor,
          requiresApproval: false,
          status: ExecutionStatus.failed,
        ),
      ];
    }

    return [
      BrainStep(
        id: 'unknown-1',
        description:
            "I didn't recognize that instruction. Try 'write a story about ...', "
            "'create a character named ...', 'add first.mp4 to the sequence', "
            "'trim the first clip', 'export the video', or 'automatic edit'.",
        module: BrainModule.editor,
        requiresApproval: false,
        status: ExecutionStatus.failed,
      ),
    ];
  }

  /// Offline keyword version of the AI's `make_subtitles` action.
  static BrainProjectEditStep? trySubtitlesInstruction(String lower) {
    if (!RegExp(r'\b(subtitles?|captions?|transcribe|transcript)\b')
        .hasMatch(lower)) {
      return null;
    }
    // "download the subtitles" / "remove subtitles" are not requests to make them.
    if (RegExp(r'\b(download|remove|delete|clear|srt)\b').hasMatch(lower)) {
      return null;
    }
    var language = 'auto';
    for (final entry in subtitleLanguages.entries) {
      if (entry.key == 'auto') continue;
      if (RegExp('\\b${entry.value.toLowerCase()}\\b').hasMatch(lower)) {
        language = entry.key;
        break;
      }
    }
    return BrainProjectEditStep(
      id: 'make_subtitles-1',
      description: language == 'auto'
          ? 'Make subtitles with offline Whisper (detect the language). '
                'Replaces any current subtitle lines.'
          : 'Make subtitles with offline Whisper in '
                '${subtitleLanguages[language]}. '
                'Replaces any current subtitle lines.',
      op: 'make_subtitles',
      args: {'language': language},
    );
  }

  /// Offline keyword version of the AI's `set_speed` action. Returns null
  /// when the sentence is not about speed or direction.
  static BrainStep? trySpeedInstruction(String lower, {int clipCount = 0}) {
    if (lower.contains('fast-paced') || lower.contains('fast paced')) {
      return null; // an automatic-edit style, not a clip speed
    }
    final slow = RegExp(
      r'\b(slow[\s-]*mo(tion)?|slow(\s+\w+){0,3}\s+down|slowly|slower|half[\s-]*speed)\b',
    ).hasMatch(lower);
    final quarter = RegExp(r'\bquarter[\s-]*speed\b').hasMatch(lower);
    final fast = RegExp(
      r'\b(fast[\s-]*forward|speed\s+(\w+\s+){0,3}up|speed\s+up|faster|double[\s-]*speed|twice\s+as\s+fast|time[\s-]*lapse)\b',
    ).hasMatch(lower);
    final normal = RegExp(r'\b(normal|regular|original)\s+speed\b')
        .hasMatch(lower);
    final backwards = RegExp(r'\b(reverse|reversed|backwards?|rewind)\b')
        .hasMatch(lower);
    final forwards =
        RegExp(r'\b(forwards?|not\s+reversed)\b').hasMatch(lower) &&
        !lower.contains('fast forward');
    final times = RegExp(r'\b(\d+(?:\.\d+)?)\s*(?:x|×|times)\b')
        .firstMatch(lower);
    final percent = RegExp(r'\b(\d{1,3})\s*%').firstMatch(lower);
    final mentionsSpeed = RegExp(r'\bspeed\b').hasMatch(lower);
    if (!(slow ||
        quarter ||
        fast ||
        normal ||
        backwards ||
        (forwards && mentionsSpeed) ||
        ((times != null || percent != null) && mentionsSpeed))) {
      return null;
    }

    double? speed;
    if (normal) {
      speed = 1;
    } else if (quarter) {
      speed = 0.25;
    } else if (times != null) {
      final n = double.parse(times.group(1)!);
      speed = slow && n > 1 ? 1 / n : n;
    } else if (percent != null && mentionsSpeed) {
      speed = double.parse(percent.group(1)!) / 100;
    } else if (slow) {
      speed = 0.5;
    } else if (fast) {
      speed = 2;
    }
    final bool? reverse = backwards ? true : (forwards ? false : null);

    int? clip;
    final number = RegExp(r'\bclip\s*#?(\d{1,3})\b').firstMatch(lower);
    if (number != null) {
      clip = int.parse(number.group(1)!);
    } else {
      final ordinal = RegExp(
        r'\b(first|second|third|fourth|fifth|sixth|seventh|eighth|ninth|tenth|last|final)\s+(clip|shot|video)\b',
      ).firstMatch(lower);
      if (ordinal != null) {
        final word = ordinal.group(1)!;
        clip = word == 'last' || word == 'final'
            ? (clipCount > 0 ? clipCount : null)
            : const {
                'first': 1,
                'second': 2,
                'third': 3,
                'fourth': 4,
                'fifth': 5,
                'sixth': 6,
                'seventh': 7,
                'eighth': 8,
                'ninth': 9,
                'tenth': 10,
              }[word];
      }
    }
    if (speed != null && (speed < minClipSpeed || speed > maxClipSpeed)) {
      return BrainClarificationStep(
        id: 'clarify-1',
        question:
            'Speed can be from 0.25× (very slow) to 4× (very fast). '
            'How fast should it play?',
        requiresApproval: false,
      );
    }
    final what = clip == null ? 'every clip' : 'clip $clip';
    final parts = [
      if (speed != null) 'play $what at ${speedLabel(speed)}',
      if (reverse == true)
        speed == null ? 'play $what backwards' : 'and backwards',
      if (reverse == false)
        speed == null ? 'play $what forwards' : 'and forwards',
    ];
    final sentence = parts.join(' ');
    return BrainProjectEditStep(
      id: 'set_speed-1',
      description: '${sentence[0].toUpperCase()}${sentence.substring(1)}.',
      op: 'set_speed',
      args: {'clip': ?clip, 'speed': ?speed, 'reverse': ?reverse},
    );
  }

  static const _genreKeywords = <String, String>{
    'sci-fi': 'Sci-Fi',
    'science fiction': 'Sci-Fi',
    'horror': 'Horror',
    'comedy': 'Comedy',
    'drama': 'Drama',
    'action': 'Action',
    'thriller': 'Thriller',
    'romance': 'Romance',
    'romantic': 'Romance',
    'fantasy': 'Fantasy',
    'documentary': 'Documentary',
    'mystery': 'Mystery',
    'adventure': 'Adventure',
  };

  /// Finds a genre word in [lower], or null when none is mentioned.
  static String? detectGenre(String lower) {
    for (final entry in _genreKeywords.entries) {
      if (RegExp('(^|[^a-z])${RegExp.escape(entry.key)}([^a-z]|\$)')
          .hasMatch(lower)) {
        return entry.value;
      }
    }
    return null;
  }

  BrainStep? _tryStoryInstruction(String lower, {required String original}) {
    final storyPattern = RegExp(
      r'\b(write|create|generate|make)\b[^.]*?\bstory\b|\bstory about\b',
    );
    final match = storyPattern.firstMatch(lower);
    if (match == null) return null;

    // The idea is what follows "about" when present, otherwise whatever
    // follows the matched phrase. Slice the original text so case is kept.
    final aboutIndex = lower.indexOf('about', match.start);
    final ideaStart = aboutIndex >= 0 ? aboutIndex + 'about'.length : match.end;
    // Lowercasing can change length for some non-English letters; fall back
    // to the lowercase text so slicing indexes stay valid.
    final source = original.length == lower.length ? original : lower;
    var idea = source.substring(ideaStart).trim();
    idea = idea.replaceAll(RegExp(r'^[\s,:;-]+|[\s.?!]+$'), '');
    if (idea.isEmpty) idea = source.trim();

    return BrainStoryStep(
      id: 'story-1',
      description: 'Write a story: $idea',
      idea: idea,
      genre: detectGenre(lower),
      requiresApproval: true,
    );
  }

  BrainStep? _tryCharacterInstruction(
    String lower, {
    required String original,
  }) {
    final namePattern = RegExp(
      r'\bcharacter\b[^.]*?\b(?:named|called)\s+([^,.;!?]+)',
    );
    final named = namePattern.firstMatch(lower);
    final createPattern = RegExp(
      r'\b(create|add|make|new)\b[^.]*?\bcharacter\b',
    );
    if (named == null && createPattern.firstMatch(lower) == null) return null;

    var name = '';
    if (named != null) {
      final source = original.length == lower.length ? original : lower;
      // Group 1 ends the pattern, so it ends where the whole match ends.
      final groupStart = named.end - named.group(1)!.length;
      name = source.substring(groupStart, named.end).trim();
      // Keep at most three words so "Maya who flies planes" becomes "Maya".
      final words = name.split(RegExp(r'\s+'));
      final stop = words.indexWhere(
        (w) => const {
          'who',
          'that',
          'with',
          'and',
          'as',
          'for',
        }.contains(w.toLowerCase()),
      );
      name = (stop > 0 ? words.take(stop) : words.take(3)).join(' ');
    }
    if (name.isEmpty) {
      return const BrainClarificationStep(
        id: 'clarify-character',
        question:
            'What should the character be called? Say e.g. '
            '"create a character named Maya".',
      );
    }

    return BrainCharacterStep(
      id: 'character-1',
      description: 'Create character: $name',
      name: name,
      fields: const {},
      requiresApproval: true,
    );
  }

  BrainStep? _tryAutoEditInstruction(
    String lower, {
    required MovieBrainProjectContext context,
  }) {
    final autoEditVerbs = [
      'automatic edit',
      'auto edit',
      'first cut',
      'automatically edit',
      'auto-edit',
    ];
    final matched = autoEditVerbs.firstWhere(
      (v) => lower.contains(v),
      orElse: () => '',
    );
    if (matched.isEmpty) return null;

    // Default target duration from context or 30 seconds.
    double targetDuration = 30.0;
    if (context.targetDuration != null) {
      final parsed = double.tryParse(
        context.targetDuration!.replaceAll(RegExp(r'[^0-9.]'), ''),
      );
      if (parsed != null && parsed > 0) targetDuration = parsed;
    }

    EditingStyle style = EditingStyle.cinematic;
    if (context.creativeStyle != null) {
      switch (context.creativeStyle!.toLowerCase()) {
        case 'fast-paced':
          style = EditingStyle.fastPaced;
          break;
        case 'documentary':
          style = EditingStyle.documentary;
          break;
        case 'relaxed':
          style = EditingStyle.relaxed;
          break;
        default:
          style = EditingStyle.cinematic;
      }
    }

    return BrainAutoEditStep(
      id: 'autoEdit-1',
      description:
          'Create automatic first cut (${targetDuration.toStringAsFixed(0)}s, ${style.label}).',
      clipIds: context.assetIds,
      targetDuration: targetDuration,
      style: style,
      requiresApproval: true,
    );
  }

  /// Detect a 3D animation request and return a multi-step production plan.
  ///
  /// Keywords: "3D", "animated", "animation", "cartoon character", "rig",
  /// "walk", "animate", "animated scene". Each step reports blocked when its
  /// engine (Blender/FFmpeg) is unavailable.
  List<BrainStep>? _tryAnimationInstruction(
    String lower, {
    required String original,
  }) {
    final animationKeywords = [
      '3d',
      'animated',
      'animation',
      'cartoon character',
      'rig',
      'walk',
      'animate',
      'animated scene',
      '3d character',
      'three-dimensional',
    ];
    final hasAnimationKeyword =
        animationKeywords.any((k) => lower.contains(k));
    if (!hasAnimationKeyword) return null;

    final steps = <BrainStep>[];

    // 1. Create 3D character model
    steps.add(
      BrainCreate3DCharacterStep(
        id: 'anim-1',
        description: 'Create an original low-poly 3D character model.',
        characterName: _extractCharacterName(original),
        targetPolyCount: 1000,
        requiresApproval: true,
      ),
    );

    // 2. Rig character
    steps.add(
      BrainRigCharacterStep(
        id: 'anim-2',
        description: 'Generate a body rig (armature) for the character.',
        characterName: _extractCharacterName(original) ?? 'the character',
        requiresApproval: true,
      ),
    );

    // 3. Bind mesh to rig
    steps.add(
      BrainBindMeshToRigStep(
        id: 'anim-3',
        description: 'Bind the character mesh to its rig.',
        characterName: _extractCharacterName(original) ?? 'the character',
        requiresApproval: true,
      ),
    );

    // 4. Create walking animation
    steps.add(
      BrainCreateWalkAnimationStep(
        id: 'anim-4',
        description: 'Create a basic walking animation cycle.',
        characterName: _extractCharacterName(original) ?? 'the character',
        durationSeconds: 2,
        loop: true,
        requiresApproval: true,
      ),
    );

    // 5. Create 3D environment
    steps.add(
      BrainCreate3DEnvironmentStep(
        id: 'anim-5',
        description: 'Create a simple 3D environment for the scene.',
        environmentType: 'simple room',
        requiresApproval: true,
      ),
    );

    // 6. Set up camera and lighting
    steps.add(
      BrainSetupCameraLightingStep(
        id: 'anim-6',
        description: 'Set up camera and lighting for the animated scene.',
        cameraAngle: 'eye level',
        lightingStyle: 'three-point',
        requiresApproval: true,
      ),
    );

    // 7. Render animation
    steps.add(
      BrainRenderAnimationStep(
        id: 'anim-7',
        description: 'Render the animated scene to video.',
        startFrame: 1,
        endFrame: 60,
        resolution: '720p',
        requiresApproval: true,
      ),
    );

    // 8. Import rendered animation (FFmpeg)
    steps.add(
      BrainImportRenderedAnimationStep(
        id: 'anim-8',
        description: 'Import the rendered animation into the media library.',
        sourcePath: null,
        requiresApproval: false,
      ),
    );

    // 9. Export video (FFmpeg)
    steps.add(
      BrainExportStep(
        id: 'anim-9',
        description: 'Export the final animated scene as MP4.',
        requiresApproval: true,
      ),
    );

    return steps;
  }

  String? _extractCharacterName(String original) {
    // Try to extract a character name from "create a ... character named X"
    final named = RegExp(
      r'\bcharacter\b[^.]*?\b(?:named|called)\s+([^,.;!?]+)',
      caseSensitive: false,
    ).firstMatch(original);
    if (named != null) {
      final name = named.group(1)!.trim();
      final words = name.split(RegExp(r'\s+'));
      final stop = words.indexWhere(
        (w) => const {
          'who', 'that', 'with', 'and', 'as', 'for', 'in', 'a', 'the',
        }.contains(w.toLowerCase()),
      );
      final trimmed = (stop > 0 ? words.take(stop) : words.take(3)).join(' ');
      if (trimmed.isNotEmpty) return trimmed;
    }
    return null;
  }

  BrainStep _v1CommandToStep(MovieBrainCommand command) {
    switch (command.type) {
      case MovieBrainCommandType.addClip:
        return BrainEditorStep(
          id: 'editor-add-1',
          description:
              "Add '${command.assetReference ?? 'a clip'}' to the sequence.",
          commandType: MovieBrainCommandType.addClip,
          assetReference: command.assetReference,
          requiresApproval: false,
        );
      case MovieBrainCommandType.trimClip:
        return BrainEditorStep(
          id: 'editor-trim-1',
          description:
              "Trim '${command.clipReference ?? 'a clip'}' from "
              '${command.startSeconds ?? 0} to '
              '${command.endSeconds ?? 0} seconds.',
          commandType: MovieBrainCommandType.trimClip,
          clipReference: command.clipReference,
          startSeconds: command.startSeconds,
          endSeconds: command.endSeconds,
          durationSeconds: command.durationSeconds,
          requiresApproval: true,
        );
      case MovieBrainCommandType.exportSequence:
        return const BrainExportStep(
          id: 'editor-export-1',
          description: 'Export the current sequence as MP4.',
          requiresApproval: true,
        );
    }
  }

  String _summarizePlan(List<BrainStep> steps) {
    if (steps.isEmpty) return 'No actions planned.';
    final count = steps.length;
    final modules = <String>{};
    for (final step in steps) {
      modules.add(step.module.label);
    }
    return '$count step(s) across ${modules.join(', ')}.';
  }

  String _planId(String instruction) {
    final buffer = StringBuffer();
    for (final ch in instruction.toLowerCase().codeUnits) {
      if ((ch >= 0x30 && ch <= 0x39) || (ch >= 0x61 && ch <= 0x7a)) {
        buffer.writeCharCode(ch);
      }
    }
    final id = buffer.toString();
    return 'plan-${id.length > 12 ? id.substring(0, 12) : id}';
  }

  bool _containsWord(String text, String word) {
    return text.split(RegExp(r'\s+')).contains(word);
  }
}
