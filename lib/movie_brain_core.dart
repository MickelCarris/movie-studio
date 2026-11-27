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

import 'movie_brain.dart';
import 'automatic_editing.dart';

/// The lifecycle status of a plan step or an overall plan.
enum ExecutionStatus {
  proposed,
  executing,
  completed,
  failed,
  blocked,
}

/// Which capability module a step targets.
enum BrainModule { story, character, editor, autoEdit, export }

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

/// Shared project context that Movie Brain reads and writes across modules.
///
/// Fields are intentionally optional: Movie Brain never invents data. A field
/// is only populated when the user or a prior step has provided it.
class MovieBrainProjectContext {
  /// User-facing project name, if set.
  final String? projectName;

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

  /// IDs of timeline clips in the current edit sequence.
  final List<int> timelineClipIds;

  /// Free-form editing decisions captured across steps.
  final Map<String, dynamic> editingDecisions;

  const MovieBrainProjectContext({
    this.projectName,
    this.genre,
    this.targetDuration,
    this.creativeStyle,
    this.currentStory,
    this.storyId,
    this.characters = const [],
    this.assetIds = const [],
    this.timelineClipIds = const [],
    this.editingDecisions = const {},
  });

  MovieBrainProjectContext copyWith({
    String? projectName,
    String? genre,
    String? targetDuration,
    String? creativeStyle,
    String? currentStory,
    String? storyId,
    List<CharacterProfileSnapshot>? characters,
    List<String>? assetIds,
    List<int>? timelineClipIds,
    Map<String, dynamic>? editingDecisions,
    bool clearStory = false,
    bool clearCharacters = false,
  }) {
    return MovieBrainProjectContext(
      projectName: projectName ?? this.projectName,
      genre: genre ?? this.genre,
      targetDuration: targetDuration ?? this.targetDuration,
      creativeStyle: creativeStyle ?? this.creativeStyle,
      currentStory: clearStory ? null : (currentStory ?? this.currentStory),
      storyId: clearStory ? null : (storyId ?? this.storyId),
      characters: clearCharacters
          ? const []
          : (characters ?? this.characters),
      assetIds: assetIds ?? this.assetIds,
      timelineClipIds: timelineClipIds ?? this.timelineClipIds,
      editingDecisions: editingDecisions ?? this.editingDecisions,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (projectName != null) 'projectName': projectName,
      if (genre != null) 'genre': genre,
      if (targetDuration != null) 'targetDuration': targetDuration,
      if (creativeStyle != null) 'creativeStyle': creativeStyle,
      if (currentStory != null) 'currentStory': currentStory,
      if (storyId != null) 'storyId': storyId,
      'characters': characters.map((c) => c.toJson()).toList(),
      'assetIds': assetIds,
      'timelineClipIds': timelineClipIds,
      'editingDecisions': editingDecisions,
    };
  }

  factory MovieBrainProjectContext.fromJson(Map<String, dynamic> json) {
    return MovieBrainProjectContext(
      projectName: json['projectName'] as String?,
      genre: json['genre'] as String?,
      targetDuration: json['targetDuration'] as String?,
      creativeStyle: json['creativeStyle'] as String?,
      currentStory: json['currentStory'] as String?,
      storyId: json['storyId'] as String?,
      characters: (json['characters'] as List?)
          ?.whereType<Map<String, dynamic>>()
          .map(CharacterProfileSnapshot.fromJson)
          .toList()
          ?? const [],
      assetIds: (json['assetIds'] as List?)
          ?.whereType<String>()
          .toList()
          ?? const [],
      timelineClipIds: (json['timelineClipIds'] as List?)
          ?.whereType<int>()
          .toList()
          ?? const [],
      editingDecisions: (json['editingDecisions'] as Map<String, dynamic>?)
          ?.map((k, v) => MapEntry(k, v))
          ?? const {},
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
      steps.isNotEmpty && steps.every((s) => s.status == ExecutionStatus.completed);

  bool get anyFailed => steps.any((s) => s.status == ExecutionStatus.failed);

  MovieBrainPlan copyWith({
    List<BrainStep>? steps,
    ExecutionStatus? status,
  }) {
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

  const MovieBrainParseResult({
    required this.plan,
    this.stepResults = const [],
  });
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
  final List<BrainCapabilityAdapter> _adapters = [];

  /// Register a capability adapter. Adapters are consulted in registration
  /// order; the first adapter that [supports] a module handles it.
  void registerAdapter(BrainCapabilityAdapter adapter) {
    _adapters.add(adapter);
  }

  /// Find the adapter responsible for a module.
  BrainCapabilityAdapter? _adapterFor(BrainModule module) {
    try {
      return _adapters.firstWhere((a) => a.supports(module));
    } on StateError {
      return null;
    }
  }

  /// Parse a natural-language instruction into an executable plan.
  ///
  /// The [context] provides shared project state that may inform resolution
  /// (e.g. which clips are already in the timeline). The returned plan is
  /// always [ExecutionStatus.proposed]; no side effects occur here.
  MovieBrainParseResult parse(String instruction,
      {required MovieBrainProjectContext context}) {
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
    final needsConfirmation = steps.any((s) => s.requiresApproval);

    final plan = MovieBrainPlan(
      id: _planId(trimmed),
      summary: _summarizePlan(steps),
      steps: steps,
      needsConfirmation: needsConfirmation,
    );

    return MovieBrainParseResult(plan: plan);
  }

  /// Execute an approved step and return a verified result.
  ///
  /// The result status reflects the real outcome of the underlying module
  /// operation. A [ExecutionStatus.completed] status is only returned when
  /// the adapter confirms success against real backend/application state.
  Future<BrainStepResult> executeStep(
    BrainStep step, {
    required MovieBrainProjectContext context,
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

    final adapter = _adapterFor(step.module);
    if (adapter == null) {
      return BrainStepResult(
        stepId: step.id,
        status: ExecutionStatus.blocked,
        message: 'No capability registered for module ${step.module.label}.',
      );
    }

    try {
      final result = await adapter.execute(step, context);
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

  // --------------------------------------------------------------------------
  // Intent classification (deterministic, no LLM)
  // --------------------------------------------------------------------------

  List<BrainStep> _classifyIntent(String instruction,
      {required MovieBrainProjectContext context}) {
    final lower = instruction.toLowerCase();

    // Cross-module story request first (multi-step workflows).
    final storyMatch = _tryStoryInstruction(lower, original: instruction);
    if (storyMatch != null) return [storyMatch];

    // Character creation request.
    final charMatch = _tryCharacterInstruction(lower);
    if (charMatch != null) return [charMatch];

    // Automatic editing request.
    final autoEditMatch = _tryAutoEditInstruction(lower, context: context);
    if (autoEditMatch != null) return [autoEditMatch];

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

  BrainStep? _tryStoryInstruction(String lower, {required String original}) {
    final storyVerbs = ['write a story', 'create a story', 'story about',
        'generate story', 'make a story'];
    final matched = storyVerbs.firstWhere(
      (v) => lower.contains(v),
      orElse: () => '',
    );
    if (matched.isEmpty) return null;

    final after = lower.substring(matched.length).trim();
    final idea = after.isNotEmpty ? after : original;

    // Extract optional title/genre/duration hints from context.
    // Note: context is captured from the enclosing _classifyIntent scope.
    return BrainStoryStep(
      id: 'story-1',
      description: 'Write a story: $idea',
      idea: idea,
      requiresApproval: true,
    );
  }

  BrainStep? _tryCharacterInstruction(String lower) {
    final charVerbs = ['create a character', 'add a character',
        'new character', 'character named'];
    final matched = charVerbs.firstWhere(
      (v) => lower.contains(v),
      orElse: () => '',
    );
    if (matched.isEmpty) return null;

    final after = lower.substring(matched.length).trim();
    // Strip leading "named" / "called" if present.
    String name = after;
    for (final prefix in ['named ', 'called ']) {
      if (name.startsWith(prefix)) {
        name = name.substring(prefix.length).trim();
        break;
      }
    }
    if (name.isEmpty) name = after;

    return BrainCharacterStep(
      id: 'character-1',
      description: 'Create character: $name',
      name: name,
      fields: {},
      requiresApproval: true,
    );
  }

  BrainStep? _tryAutoEditInstruction(String lower,
      {required MovieBrainProjectContext context}) {
    final autoEditVerbs = ['automatic edit', 'auto edit', 'first cut',
        'automatically edit', 'auto-edit'];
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
      if ((ch >= 0x30 && ch <= 0x39) ||
          (ch >= 0x61 && ch <= 0x7a)) {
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
