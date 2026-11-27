# Movie Brain Central Orchestration — Technical Implementation Plan

## Current State (V1 Complete)

| Module | File | Responsibility | Coupling |
|--------|------|---------------|----------|
| Media Library / Movie Editor | `lib/media_library.dart` | Timeline, trim, export, upload, Media Brain V1 commands, Automatic Editing V1 | Directly imports `movie_brain.dart`, `automatic_editing.dart` |
| Movie Brain V1 | `lib/movie_brain.dart` | Deterministic NLP parser (addClip, trimClip, exportSequence) + execution logic | Tightly coupled to Media Library state (`_timeline`, `_assets`, `_startExport`) |
| Story Writer | `lib/story_writer.dart` | Story generation via backend `/story` endpoint | Standalone screen, owns its `http.Client` |
| Character Studio | `lib/character_studio.dart` | Character profiles, photos, repository | Standalone screen, owns `CharacterRepository` |
| Backend | `backend/main.py` | Media, exports, analyze, story generation | REST API |

**Problem:** Movie Brain V1 lives inside `media_library.dart`. It cannot coordinate across Story Writer, Character Studio, or future modules (VFX, audio). Each module is a silo with its own state and network client.

## Goal

Make Movie Brain the **central controller** that:
1. Accepts natural-language instructions spanning multiple modules
2. Routes sub-commands to the correct module
3. Coordinates multi-step cross-module workflows
4. Maintains session state across module boundaries
5. Preserves all existing manual controls and direct module access

## Design Principles

- **No paid APIs, subscriptions, or mandatory API keys** — deterministic routing + optional local LLM fallback
- **Non-destructive migration** — existing screens keep working unchanged; Movie Brain is an orchestration layer on top
- **Modular** — each module exposes a well-defined interface; new modules can be added without rewriting
- **Explicit approval** — cross-module or destructive operations require user confirmation
- **Real operations only** — no fake success messages; verify backend completion before reporting success

## Architecture

### 1. Movie Brain Core (`lib/movie_brain_core.dart` — new)

A standalone, UI-independent orchestrator with no direct dependency on any screen widget.

```dart
/// A single instruction step that Movie Brain can execute.
sealed class BrainStep {
  final String description;
  final String module; // 'story' | 'character' | 'editor' | 'export'
  final bool requiresApproval;
  const BrainStep({required this.description, required this.module, required this.requiresApproval});
}

/// Step: create a story via Story Writer
class BrainStoryStep extends BrainStep { ... }
/// Step: create/update a character via Character Studio
class BrainCharacterStep extends BrainStep { ... }
/// Step: media library edit (add/trim/reorder/export)
class BrainEditorStep extends BrainStep { ... }
/// Step: request clarification from user
class BrainClarificationStep extends BrainStep { ... }

/// The orchestrator's output for a user instruction.
class BrainPlan {
  final List<BrainStep> steps;
  final String summary;
  final bool needsConfirmation;
}

/// Central orchestrator — pure Dart, no Flutter widget dependency.
class MovieBrainOrchestrator {
  /// Parse a natural-language instruction into a BrainPlan.
  BrainPlan parse(String instruction, {required SessionState session});

  /// Execute an approved step, returning the result.
  Future<BrainStepResult> execute(BrainStep step, {required SessionState session});
}
```

### 2. Session State (`lib/movie_brain_session.dart` — new)

Shared, module-agnostic state that Movie Brain reads and writes:

```dart
class SessionState {
  // Media Library
  List<MediaAsset> assets;
  List<TimelineClip> timeline;
  
  // Story Writer
  StoryDraft? currentStory;
  
  // Character Studio
  List<CharacterProfile> characters;
  
  // Cross-module references
  String? storyIdForCurrentEdit;
  List<String> characterIdsForCurrentStory;
}
```

### 3. Module Adapters

Each module exposes a thin adapter that Movie Brain calls. Adapters live in the module's own file (or a new `lib/movie_brain/` directory) and translate between `BrainStep` and module-specific actions.

| Module | Adapter File | Methods |
|--------|-------------|---------|
| Media Library | `lib/movie_brain/editor_adapter.dart` | `addClip`, `trimClip`, `reorder`, `export` |
| Story Writer | `lib/movie_brain/story_adapter.dart` | `generateStory`, `getStory` |
| Character Studio | `lib/movie_brain/character_adapter.dart` | `createCharacter`, `getCharacter`, `updateCharacter` |

### 4. Routing Table (deterministic, no LLM required)

Movie Brain parses instructions using keyword/pattern matching, extended from V1:

| Pattern | Module | Action |
|---------|--------|--------|
| "write a story about..." | Story Writer | `generateStory` |
| "create a character named..." | Character Studio | `createCharacter` |
| "add a clip / trim / export" | Media Library | existing V1 commands |
| "use story X in my edit" | Cross-module | link story → editor |
| "use character X in my story" | Cross-module | link character → story |

### 5. Multi-Step Workflow Example

User: "Write a sci-fi story about a robot, create a character for it, then make a 30-second cinematic edit using that story's mood."

1. Parse → `[BrainStoryStep(sci-fi robot), BrainCharacterStep(robot character), BrainEditorStep(30s cinematic)]`
2. Show plan to user for approval
3. Execute story → Story Writer backend → story draft
4. Execute character → Character Studio repository → character profile
5. Execute editor → automatic editing V1 planner → timeline + export

### 6. Migration Path (No Rewrite)

**Phase 1 — Extract orchestrator** (this plan):
- Create `movie_brain_core.dart` with `MovieBrainOrchestrator`, `BrainPlan`, `BrainStep`
- Create `movie_brain_session.dart` with `SessionState`
- Keep `movie_brain.dart` V1 parser as-is; wrap it as the `editor_adapter`
- Media Library continues to call V1 directly (unchanged)

**Phase 2 — Wire adapters**:
- Story Writer adapter calls existing `/story` endpoint
- Character Studio adapter calls existing `CharacterRepository`
- Media Library adapter wraps existing `_addToTimeline`, `_startExport`, etc.

**Phase 3 — Central UI** (optional, future):
- Add a Movie Brain overlay/side panel accessible from any screen
- User types instruction; orchestrator shows plan; user approves; steps execute

## Files to Create

| File | Purpose |
|------|---------|
| `lib/movie_brain_core.dart` | Orchestrator, BrainPlan, BrainStep, SessionState |
| `lib/movie_brain_session.dart` | Shared cross-module session state |
| `lib/movie_brain/editor_adapter.dart` | Wraps existing Media Library edit/export |
| `lib/movie_brain/story_adapter.dart` | Wraps existing Story Writer backend calls |
| `lib/movie_brain/character_adapter.dart` | Wraps existing Character Studio repository |
| `test/movie_brain_orchestrator_test.dart` | Parser + routing tests |
| `test/movie_brain_adapter_test.dart` | Adapter execution tests |

## Files to Modify (Minimal)

| File | Change |
|------|--------|
| `lib/media_library.dart` | Optional: expose public methods for editor_adapter (currently private `_addToTimeline`, etc.) |
| `lib/story_writer.dart` | Optional: expose public method for story_adapter |
| `lib/character_studio.dart` | Optional: expose public method for character_adapter |

## Constraints Honored

- ✅ No paid APIs, subscriptions, or mandatory API keys
- ✅ No rewrite of existing screens — they keep working unchanged
- ✅ Modular — new modules add adapters, not core changes
- ✅ Real operations — adapters call real backend/repository; success verified
- ✅ Explicit approval — BrainPlan shows steps before execution
- ✅ Backward compatible — V1 commands continue to work in Media Library

## Testing Strategy

1. **Orchestrator unit tests** — parsing, routing, clarification detection
2. **Adapter tests** — each adapter translates BrainStep to module action correctly
3. **Session state tests** — state persists correctly across steps
4. **No widget tests needed** — core is UI-independent; existing screen widget tests continue to pass
