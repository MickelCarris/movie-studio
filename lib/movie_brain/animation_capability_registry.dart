/// Capability registry for Movie Brain animation and 3D production.
///
/// Every entry describes one operation Movie Brain can (or cannot) perform:
/// which engine/service executes it, required dependencies, inputs and
/// outputs, whether it has been tested, and whether it is available or
/// blocked. Movie Brain consults this registry when answering questions
/// about its abilities and when deciding whether an animation step can
/// execute. It never claims modelling, rigging, animation or rendering
/// works unless the corresponding execution path exists.

/// Which engine or service performs an operation.
enum AnimationEngine {
  characterStudio,
  blender,
  ffmpeg,
  storyWriter,
  shotlistAi,
  exportPipeline,
  none,
}

extension AnimationEngineName on AnimationEngine {
  String get label {
    switch (this) {
      case AnimationEngine.characterStudio:
        return 'Character Studio';
      case AnimationEngine.blender:
        return 'Blender';
      case AnimationEngine.ffmpeg:
        return 'FFmpeg';
      case AnimationEngine.storyWriter:
        return 'Story Writer';
      case AnimationEngine.shotlistAi:
        return 'Shot list AI';
      case AnimationEngine.exportPipeline:
        return 'Export pipeline';
      case AnimationEngine.none:
        return 'None (not implemented)';
    }
  }
}

/// Whether an operation has been exercised end-to-end in this environment.
enum CapabilityMaturity {
  /// Executed and verified with real output in this environment.
  tested,
  /// Code path exists but has not been run end-to-end here.
  untested,
  /// No execution path exists; the operation is blocked.
  blocked,
}

/// One capability entry.
class AnimationCapability {
  AnimationCapability({
    required this.id,
    required this.name,
    required this.description,
    required this.engine,
    this.dependencies = const [],
    this.inputs = const [],
    this.outputs = const [],
    this.maturity = CapabilityMaturity.untested,
    this.available = false,
    this.unavailabilityReason,
  });

  final String id;
  final String name;
  final String description;
  final AnimationEngine engine;
  final List<String> dependencies;
  final List<String> inputs;
  final List<String> outputs;
  final CapabilityMaturity maturity;
  final bool available;
  final String? unavailabilityReason;

  bool get isBlocked => maturity == CapabilityMaturity.blocked || !available;

  AnimationCapability copyWith({
    bool? available,
    String? unavailabilityReason,
    bool clearUnavailabilityReason = false,
  }) {
    return AnimationCapability(
      id: id,
      name: name,
      description: description,
      engine: engine,
      dependencies: dependencies,
      inputs: inputs,
      outputs: outputs,
      maturity: maturity,
      available: available ?? this.available,
      unavailabilityReason:
          clearUnavailabilityReason
              ? null
              : unavailabilityReason ?? this.unavailabilityReason,
    );
  }
}

/// The registry. All entries are honest about availability: an entry is
/// [available] only when its engine and dependencies are present in this
/// environment and an execution path exists.
class AnimationCapabilityRegistry {
  AnimationCapabilityRegistry({
    bool blenderAvailable = false,
    bool ffmpegAvailable = false,
  }) : _entries = _buildEntries(blenderAvailable: blenderAvailable, ffmpegAvailable: ffmpegAvailable);

  final List<AnimationCapability> _entries;

  List<AnimationCapability> get all => List.unmodifiable(_entries);

  List<AnimationCapability> get available =>
      _entries.where((e) => e.available).toList();

  List<AnimationCapability> get blocked =>
      _entries.where((e) => e.isBlocked).toList();

  AnimationCapability? byId(String id) {
    for (final entry in _entries) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  String summary() {
    final availableNames = available.map((e) => e.name).join(', ');
    final blockedNames = blocked.map((e) => e.name).join(', ');
    final buffer = StringBuffer();
    buffer.writeln('Movie Studio 3D animation capabilities:');
    buffer.writeln('  Available: $availableNames');
    buffer.writeln('  Blocked: $blockedNames');
    for (final e in blocked) {
      if (e.unavailabilityReason != null) {
        buffer.writeln('    - ${e.name}: ${e.unavailabilityReason}');
      }
    }
    return buffer.toString();
  }

  void setBlenderAvailable(bool value) {
    _entries.replaceRange(
      0,
      _entries.length,
      _entries.map((e) {
        if (e.engine == AnimationEngine.blender) {
          return e.copyWith(
            available: value && e.id != 'create_3d_character_model' &&
                e.id != 'rig_character' &&
                e.id != 'bind_mesh_to_rig' &&
                e.id != 'create_walk_animation' &&
                e.id != 'create_3d_environment' &&
                e.id != 'setup_camera_lighting' &&
                e.id != 'render_animation'
                ? e.available
                : value,
            unavailabilityReason:
                value
                    ? null
                    : 'Blender is not installed on this system. Install Blender from '
                        'blender.org and set BLENDER_PATH.',
            clearUnavailabilityReason: value,
          );
        }
        return e;
      }).toList(),
    );
  }

  void setFfmpegAvailable(bool value) {
    _entries.replaceRange(
      0,
      _entries.length,
      _entries.map((e) {
        if (e.engine == AnimationEngine.ffmpeg ||
            e.engine == AnimationEngine.exportPipeline) {
          return e.copyWith(
            available: value,
            unavailabilityReason: value ? null : e.unavailabilityReason,
            clearUnavailabilityReason: value,
          );
        }
        return e;
      }).toList(),
    );
  }

  static List<AnimationCapability> _buildEntries({
    required bool blenderAvailable,
    required bool ffmpegAvailable,
  }) {
    return [
      // ── Character design (text profiles) ──────────────────────────────
      AnimationCapability(
        id: 'create_character_profile',
        name: 'Create character profile',
        description:
            'Creates a saved character profile (name, role, appearance, '
            'personality, voice, background, etc.) in Character Studio. '
            'This is a text/visual-description profile, not a 3D model.',
        engine: AnimationEngine.characterStudio,
        dependencies: const [],
        inputs: const ['name', 'storyRole', 'personality', 'appearance'],
        outputs: const ['characterId', 'CharacterProfile'],
        maturity: CapabilityMaturity.tested,
        available: true,
      ),
      AnimationCapability(
        id: 'apply_character_preset',
        name: 'Apply character preset',
        description:
            'Fills the new-character form from one of four role templates '
            '(lead, mentor, antagonist, sidekick) so the user can edit it.',
        engine: AnimationEngine.characterStudio,
        dependencies: const [],
        inputs: const ['presetId'],
        outputs: const ['filledCharacterForm'],
        maturity: CapabilityMaturity.tested,
        available: true,
      ),

      // ── Story and shot planning ───────────────────────────────────────
      AnimationCapability(
        id: 'write_story',
        name: 'Write a story',
        description:
            'Generates a cinematic story (logline, summary, characters, '
            'three-act structure, scenes, dialogue) from an idea via the '
            'local AI (Ollama) or Gemini.',
        engine: AnimationEngine.storyWriter,
        dependencies: const ['ai_provider'],
        inputs: const ['idea', 'genre', 'title', 'duration'],
        outputs: const ['storyText', 'storyId'],
        maturity: CapabilityMaturity.tested,
        available: true,
      ),
      AnimationCapability(
        id: 'generate_shotlist',
        name: 'Generate shot list',
        description:
            'Breaks a story (or an idea) into numbered shots with scene, '
            'description, camera, duration and characters. Input for render '
            'packages.',
        engine: AnimationEngine.shotlistAi,
        dependencies: const ['story_or_idea'],
        inputs: const ['story', 'idea', 'maxShots'],
        outputs: const ['shots'],
        maturity: CapabilityMaturity.tested,
        available: true,
      ),

      // ── 3D character modelling (blocked without Blender) ─────────────
      AnimationCapability(
        id: 'create_3d_character_model',
        name: 'Create 3D character model',
        description:
            'Generates an original low-poly 3D character mesh from a '
            'character profile. Requires Blender with a Python modelling '
            'script; not available in this environment.',
        engine: AnimationEngine.blender,
        dependencies: const ['blender_installed', 'blender_python_api'],
        inputs: const ['characterProfile', 'targetPolyCount'],
        outputs: const ['characterMeshFile (.blend/.obj/.glb)'],
        maturity: CapabilityMaturity.blocked,
        available: false,
        unavailabilityReason:
            'Blender is not installed on this system. Install Blender from '
            'blender.org and set BLENDER_PATH, or run on a machine with '
            'Blender available.',
      ),
      AnimationCapability(
        id: 'rig_character',
        name: 'Rig character',
        description:
            'Generates a usable character skeleton and body rig (armature '
            'with bones, inverse kinematics, constraints). Requires Blender.',
        engine: AnimationEngine.blender,
        dependencies: const ['blender_installed', 'blender_python_api', 'character_mesh'],
        inputs: const ['characterMeshFile', 'rigType'],
        outputs: const ['riggedCharacterFile (.blend)'],
        maturity: CapabilityMaturity.blocked,
        available: false,
        unavailabilityReason:
            'Blender is not installed on this system. A body rig cannot be '
            'generated without Blender.',
      ),
      AnimationCapability(
        id: 'bind_mesh_to_rig',
        name: 'Bind mesh to rig',
        description:
            'Binds the character mesh to the rig (armature modifier, vertex '
            'groups, weight painting). Requires Blender.',
        engine: AnimationEngine.blender,
        dependencies: const ['blender_installed', 'blender_python_api', 'rigged_character'],
        inputs: const ['riggedCharacterFile'],
        outputs: const ['boundCharacterFile (.blend)'],
        maturity: CapabilityMaturity.blocked,
        available: false,
        unavailabilityReason:
            'Blender is not installed on this system. Mesh-to-rig binding '
            'cannot be performed without Blender.',
      ),

      // ── Animation ────────────────────────────────────────────────────
      AnimationCapability(
        id: 'create_walk_animation',
        name: 'Create walking animation',
        description:
            'Creates a basic walking animation cycle for the rigged '
            'character (keyframed bone animation over a walk cycle). '
            'Requires Blender.',
        engine: AnimationEngine.blender,
        dependencies: const ['blender_installed', 'blender_python_api', 'bound_character'],
        inputs: const ['boundCharacterFile', 'walkCycleSeconds', 'loop'],
        outputs: const ['animationFile (.blend with action)'],
        maturity: CapabilityMaturity.blocked,
        available: false,
        unavailabilityReason:
            'Blender is not installed on this system. Animation cannot be '
            'created without Blender.',
      ),

      // ── Scene and rendering ──────────────────────────────────────────
      AnimationCapability(
        id: 'create_3d_environment',
        name: 'Create 3D environment',
        description:
            'Creates a simple 3D environment (ground plane, basic geometry, '
            'optional props) for the character to act in. Requires Blender.',
        engine: AnimationEngine.blender,
        dependencies: const ['blender_installed', 'blender_python_api'],
        inputs: const ['environmentType', 'size'],
        outputs: const ['environmentFile (.blend)'],
        maturity: CapabilityMaturity.blocked,
        available: false,
        unavailabilityReason:
            'Blender is not installed on this system. Environment creation '
            'cannot be performed without Blender.',
      ),
      AnimationCapability(
        id: 'setup_camera_lighting',
        name: 'Set up camera and lighting',
        description:
            'Places a camera and configures lighting for the animated '
            'scene. Requires Blender.',
        engine: AnimationEngine.blender,
        dependencies: const ['blender_installed', 'blender_python_api', 'environment_or_character'],
        inputs: const ['sceneFile', 'cameraAngle', 'lightingStyle'],
        outputs: const ['litSceneFile (.blend)'],
        maturity: CapabilityMaturity.blocked,
        available: false,
        unavailabilityReason:
            'Blender is not installed on this system. Camera and lighting '
            'setup cannot be performed without Blender.',
      ),
      AnimationCapability(
        id: 'render_animation',
        name: 'Render animation',
        description:
            'Renders the animated scene to a video file or image sequence. '
            'Supports low-resolution test renders. Requires Blender.',
        engine: AnimationEngine.blender,
        dependencies: const ['blender_installed', 'blender_python_api', 'animated_scene'],
        inputs: const ['sceneFile', 'startFrame', 'endFrame', 'resolution'],
        outputs: const ['renderedVideoFile (.mp4) or image sequence'],
        maturity: CapabilityMaturity.blocked,
        available: false,
        unavailabilityReason:
            'Blender is not installed on this system. Rendering cannot be '
            'performed without Blender.',
      ),

      // ── Import and assembly ──────────────────────────────────────────
      AnimationCapability(
        id: 'import_rendered_animation',
        name: 'Import rendered animation',
        description:
            'Imports a rendered video or image sequence into the Movie '
            'Studio media library so it can be added to the timeline and '
            'exported. Uses FFmpeg for validation.',
        engine: AnimationEngine.ffmpeg,
        dependencies: const ['ffmpeg_path', 'ffprobe_path'],
        inputs: const ['renderedVideoFile', 'imageSequenceFolder'],
        outputs: const ['mediaAssetId'],
        maturity: CapabilityMaturity.untested,
        available: ffmpegAvailable,
        unavailabilityReason:
            ffmpegAvailable
                ? null
                : 'FFmpeg is not configured. Set FFMPEG_PATH and FFPROBE_PATH.',
      ),
      AnimationCapability(
        id: 'export_video',
        name: 'Export video',
        description:
            'Exports the current timeline (including imported animation) to '
            'an MP4 via the FFmpeg pipeline with trims, speed, titles, '
            'music and cinematic finish.',
        engine: AnimationEngine.exportPipeline,
        dependencies: const ['ffmpeg_path', 'ffprobe_path', 'timeline_clips'],
        inputs: const ['clips', 'resolution', 'aspectRatio', 'settings'],
        outputs: const ['outputMp4File'],
        maturity: CapabilityMaturity.tested,
        available: ffmpegAvailable,
        unavailabilityReason:
            ffmpegAvailable
                ? null
                : 'FFmpeg is not configured. Set FFMPEG_PATH and FFPROBE_PATH.',
      ),

      // ── Blender status / launch (UI only) ────────────────────────────
      AnimationCapability(
        id: 'blender_status',
        name: 'Check Blender status',
        description:
            'Queries the backend for whether Blender is installed and '
            'responding. UI-only; does not perform 3D work.',
        engine: AnimationEngine.blender,
        dependencies: const ['backend'],
        inputs: const [],
        outputs: const ['available', 'version', 'path'],
        maturity: CapabilityMaturity.tested,
        available: true,
      ),
      AnimationCapability(
        id: 'launch_blender',
        name: 'Launch Blender',
        description:
            'Asks the backend to launch Blender as an external application. '
            'UI-only; does not perform modelling, rigging or rendering.',
        engine: AnimationEngine.blender,
        dependencies: const ['blender_installed'],
        inputs: const [],
        outputs: const ['launched'],
        maturity: CapabilityMaturity.untested,
        available: blenderAvailable,
        unavailabilityReason:
            blenderAvailable
                ? null
                : 'Blender is not installed on this system.',
      ),
    ];
  }
}
