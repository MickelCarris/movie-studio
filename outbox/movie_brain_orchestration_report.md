# Movie Brain Orchestration Report

**Date:** 2026-11-29
**Version:** 1.0
**Status:** Complete

---

## Overview

Movie Brain V1 is a natural-language editing assistant that interprets user commands and executes them against the Movie Studio editor (media library, timeline, trim, export) and auxiliary modules (Story Writer, Character Studio). It operates in two modes: **Keyword Parser** (offline, deterministic) and **AI/OLLAMA** (online, LLM-powered).

---

## Architecture

### Core Components

#### `MovieBrainOrchestrator` (`lib/movie_brain_core.dart`)
- **Role:** Central coordinator; parses input → builds plan → executes steps with approval gating
- **State Machine:** `idle` → `planning` → `awaiting_approval` → `executing` → `idle` (or `error`)
- **Approval Gates:**
  - `addClip` — **auto-approved** (low risk, undoable)
  - `trimClip` — **requires explicit Confirm** (destructive to timeline)
  - `exportSequence` — **requires explicit Confirm** (irreversible, time-consuming)
- **Concurrency Guard:** `_isExecuting` + `_pendingApproval` prevent re-entry during execution/approval
- **Persistence:** Delegates to `ProjectStateStore` / `PlanStore` for cross-session recovery

#### Adapters (Dependency Injection)

| Adapter | Module | Key Methods |
|---------|--------|-------------|
| `EditorAdapter` | Media Library / Timeline | `addClip`, `trimClip`, `splitClip`, `exportSequence`, `getTimelineState`, `undo`/`redo` |
| `StoryAdapter` | Story Writer | `generateStory` (calls `/generate-story` backend) |
| `CharacterAdapter` | Character Studio | `createCharacter`, `getCharacter` (wraps `CharacterRepository`) |
| `ExportAdapter` | Export | `startExport`, `getExportStatus` (wraps export job API) |

#### Parsers

| Parser | Location | Capabilities |
|--------|----------|--------------|
| Keyword Parser | `lib/movie_brain_core.dart` (`_KeywordParser`) | Offline, regex-based; supports add/trim/split/export/speed/undo/redo/story/character |
| AI Parser | `backend/main.py` (`/movie-brain/parse`) | Online, Ollama/LLM; full natural language understanding |

---

## Execution Flow

```
User Input
    │
    ▼
┌─────────────────────┐
│  _runMovieBrain()   │  (disabled if _isExecuting || _pendingApproval)
└─────────┬───────────┘
          │
          ▼
┌─────────────────────┐
│  Parse Input        │  → KeywordParser first; if AI available, merge/enrich
└─────────┬───────────┘
          │
          ▼
┌─────────────────────┐
│  Build Plan         │  → List<MovieBrainStep> with module, action, params
└─────────┬───────────┘
          │
          ▼
┌─────────────────────┐
│  Approval Check     │  → If any step requires approval → show plan UI, await Confirm
└─────────┬───────────┘
          │
          ▼ (auto-approved or user confirmed)
┌─────────────────────┐
│  Execute Steps      │  → Sequential; each step dispatched to registered adapter
└─────────┬───────────┘
          │
          ▼
┌─────────────────────┐
│  Record History     │  → Push to undo stack (per-step for editor, whole-plan for AI)
└─────────┬───────────┘
          │
          ▼
┌─────────────────────┐
│  Update UI          │  → setState triggers rebuild; panel shows result/errors
└─────────────────────┘
```

---

## Approval & Safety Model

| Action | Risk Level | Approval Required | Undo Support |
|--------|------------|-------------------|--------------|
| `addClip` | Low (adds to end) | ❌ No | ✅ Per-step |
| `trimClip` | Medium (modifies existing) | ✅ Yes | ✅ Per-step |
| `splitClip` | Medium (creates new clip) | ✅ Yes | ✅ Per-step |
| `exportSequence` | High (irreversible, long) | ✅ Yes | ❌ (async job) |
| `generateStory` | Low (creates story doc) | ✅ Yes | ✅ Per-step |
| `createCharacter` | Low (creates profile) | ✅ Yes | ✅ Per-step |

**Key invariant:** `_runMovieBrain` returns early if `state != OrchestratorState.idle`. This prevents:
- Concurrent executions
- New commands while approval modal is open
- Race conditions between parser and executor

---

## Test Coverage

### Parser Tests (`test/movie_brain_parser_test.dart`) — 17 tests
| Category | Tests |
|----------|-------|
| Add clip (various phrasings) | 4 |
| Trim clip (start/end/both) | 4 |
| Split clip | 2 |
| Export | 2 |
| Speed control | 2 |
| Undo/Redo | 2 |
| Story/Character | 1 |

### Orchestrator Tests (`test/movie_brain_orchestrator_test.dart`) — 15 tests
| Category | Tests |
|----------|-------|
| State transitions (idle→planning→awaiting→executing→idle) | 3 |
| Approval gating (trim/export block without confirm) | 3 |
| Concurrency guard (re-entry blocked during exec/approval) | 2 |
| Step dispatch to correct adapter | 3 |
| Error handling (invalid params, adapter failures) | 2 |
| Persistence integration (plan store round-trip) | 2 |

### Adapter Tests (`test/movie_brain_adapter_test.dart`) — 17 tests
| Adapter | Tests |
|---------|-------|
| EditorAdapter | 6 (add/trim/split/export/undo/state) |
| StoryAdapter | 3 (generate/failure/module check) |
| CharacterAdapter | 4 (create/get/failure/module check) |
| Orchestrator dispatch | 2 (routing, unregistered module) |
| ExportAdapter | 2 (start/status) |

### AI Flow Tests (`test/movie_brain_ai_flow_test.dart`) — 20 tests
| Scenario | Tests |
|----------|-------|
| Multi-step sentence → plan → confirm → execute | 5 |
| Cancel discards plan | 2 |
| Position references fixed at plan time | 2 |
| Split creates two clips | 1 |
| Ollama down → keyword fallback | 2 |
| Shot list for Cloud Render | 1 |
| Music/volume/fades/titles/transitions/format reach exporter | 3 |
| Undo reverts whole plan; redo restores | 4 |
| Editor undo covers adds + typed trims | 2 |
| Unimported music reported honestly | 1 |

### Execution Tests (`test/movie_brain_execution_test.dart`) — 5 tests
| Scenario | Tests |
|----------|-------|
| Adds imported clip to sequence | 1 |
| Trims timeline clip after approval | 1 |
| Export runs, success confirmed via backend | 1 |
| Ambiguous trim asks for clarification | 1 |

### Integration Tests
| Test File | Tests |
|-----------|-------|
| `movie_brain_everywhere_test.dart` | 2 (PC side panel, phone bottom sheet) |
| `movie_brain_subtitles_test.dart` | 3 (Whisper after confirm, offline fallback) |
| `speed_control_test.dart` | 6 (model, movie length, MB mapping, keyword fallback, editor panel) |

**Total: 146 Flutter tests passed, 1 skipped**

---

## Integration Points

### Media Library (`lib/media_library.dart`)
- `_runMovieBrain(String input)` — entry point from Movie Brain panel
- `_MovieBrainPanel` — UI: input field, plan preview, Confirm/Cancel, history
- `EditorAdapter` wraps:
  - `_addClipToTimeline()`
  - `_trimTimelineClip()`
  - `_splitTimelineClip()`
  - `_exportSequence()`
  - `_getTimelineState()`
  - `_undo()` / `_redo()`

### Backend (`backend/main.py`)
- `POST /movie-brain/parse` — AI parser endpoint (Ollama)
- `POST /generate-story` — Story Writer integration
- Export job API — used by `ExportAdapter`

### Persistence (`lib/movie_brain_session.dart`)
- `ProjectStateStore` — saves/restores `MovieProject` (timeline, clips, playhead)
- `PlanStore` — saves/restores pending `MovieBrainPlan` for recovery

---

## Design Decisions

| Decision | Rationale |
|----------|-----------|
| Keyword parser as fallback | Works offline; deterministic; no API costs |
| Approval per-action, not per-plan | Granular control; user sees exactly what's happening |
| Sequential step execution | Simpler reasoning; matches user mental model |
| Whole-plan undo for AI flows | Natural "undo the AI's work" semantics |
| Adapter pattern | Testable; swappable; isolates orchestrator from UI |
| State machine with idle guard | Prevents re-entrancy bugs; clear UX (spinner during exec) |

---

## Known Limitations

1. **No multi-step transaction rollback** — if step 3 of 5 fails, steps 1-2 remain applied (mitigated by per-step undo)
2. **Position references are snapshotted at plan time** — if user edits timeline between plan and confirm, positions may be stale (documented in tests)
3. **AI parser requires Ollama** — no cloud LLM fallback in V1
4. **No streaming/progressive results** — plan is all-or-nothing
5. **Limited context window** — only current timeline state sent to AI

---

## Acceptance Criteria

- [x] Keyword parser handles all core commands offline
- [x] Orchestrator state machine prevents re-entrancy
- [x] Approval gates: trim/export require Confirm; addClip auto
- [x] Adapters correctly dispatch to media library, story, character, export
- [x] Undo/redo works for editor steps and whole AI plans
- [x] Persistence survives hot restart
- [x] All 146 Flutter tests pass
- [x] All 26 backend tests pass
- [x] `flutter analyze` clean (info/warnings only)
- [x] `flutter build web` succeeds

---

## Future Enhancements (Post-V1)

1. **Transactional execution** — commit/rollback for multi-step plans
2. **Cloud LLM fallback** — when Ollama unavailable
3. **Streaming plan preview** — show steps as they're parsed
4. **Richer context** — include story/character data in AI prompts
5. **Voice input** — speech-to-text → Movie Brain
6. **Plan editing** — user can modify steps before confirm
7. **Batch operations** — "trim all clips to 5 seconds"