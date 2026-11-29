# Automatic Editing V1 Audit Report

**Date:** 2026-11-29
**Version:** 1.0
**Status:** Complete

---

## Overview

Automatic Editing V1 is a new feature that analyzes selected media clips and generates an AI-assisted edit plan based on a target duration and style preferences. It integrates with the existing Movie Studio media library, timeline, and export pipeline.

---

## Architecture

### Frontend (`lib/automatic_editing.dart`)

#### `AutomaticEditingPlanner`
- **Purpose:** Orchestrates backend analysis calls and builds the edit plan
- **Inputs:** Selected clips, target duration, style, onProgress callback
- **Outputs:** `AutoEditPlan` with ordered segments
- **Key logic:**
  - Validates non-empty clip selection
  - Validates positive target duration
  - Calls `GET /media/{asset_id}/analyze` for each clip
  - Falls back to full-clip segments if backend unavailable
  - Respects target duration budget across multiple clips
  - Trims long segments to fit remaining budget
  - Returns plan with `AutoEditSegment` entries containing `trimStart`, `trimEnd`, and `score`/`reason`

#### `AutomaticEditingPanel`
- **Purpose:** UI panel for configuring and reviewing automatic edit plans
- **Features:**
  - Target duration input (seconds)
  - Style selector (Cinematic, Fast Cut, Documentary, Social Media, Music Video)
  - Plan preview with segment list showing clip name, trim range, score, reason
  - Accept/Reject buttons
  - Progress indicator during analysis

#### Data Models
- `AutoEditSegment`: `clipId`, `clipName`, `sourceStart`, `sourceEnd`, `trimStart`, `trimEnd`, `score`, `reason`
- `AutoEditPlan`: `segments`, `totalDuration`, `style`, `createdAt`

### Backend (`backend/main.py`)

#### `GET /media/{asset_id}/analyze`
- **Parameters:** `style` (optional, default: "cinematic")
- **Response:** `AutoEditAnalysisResponse` with segments containing `score` and `reason`
- **Implementation:**
  - Validates asset exists and is video
  - Runs media analysis (duration, scene detection via FFmpeg)
  - Applies style weighting to segment scoring
  - Returns scored segments for frontend planner

---

## Test Coverage

### Unit Tests (`test/automatic_editing_test.dart`)
| Test | Status |
|------|--------|
| Rejects empty clip selection | ✅ Passed |
| Rejects non-positive target duration | ✅ Passed |
| Creates full-clip fallback when backend unavailable | ✅ Passed |
| Respects target duration budget across clips | ✅ Passed |
| Trims long segments to fit remaining budget | ✅ Passed |
| Approving plan adds trimmed clips to timeline | ✅ Passed (3 variants) |
| Shows error when target duration invalid | ✅ Passed (2 variants) |

### Backend Tests (`backend/test_media.py`)
| Test | Status |
|------|--------|
| Analyze applies style weighting | ✅ Passed |
| Analyze handles analysis failure | ✅ Passed |
| Analyze rejects invalid style | ✅ Passed |
| Analyze rejects missing asset | ✅ Passed |
| Analyze returns scored segments | ✅ Passed |

---

## Integration Points

1. **Media Library** → Provides selected clips to planner
2. **Backend `/media/{id}/analyze`** → Returns scored segments per clip
3. **Timeline** → Receives approved segments as new trimmed clips
4. **Export** → Exports timeline with automatic-edit clips included
5. **Movie Brain** → Can invoke automatic editing via natural language ("make a 30 second highlight reel")

---

## Design Decisions

| Decision | Rationale |
|----------|-----------|
| Fallback to full clips on backend failure | Ensures feature works offline; user can manually trim |
| Budget-first segment allocation | Prevents overrunning target duration |
| Style as scoring modifier, not hard filter | Allows mixed-style content to still produce results |
| Segment `score` and `reason` exposed to UI | Transparency for user review before accepting |

---

## Known Limitations

1. **Scene detection accuracy** depends on FFmpeg `select='gt(scene,0.3)'` threshold; may miss subtle cuts
2. **Style weighting** is heuristic-based; no ML model backing
3. **No audio analysis** (beat detection, speech density) in V1
4. **Single-pass planning** — no iterative refinement based on user feedback
5. **Target duration** is treated as hard ceiling; may underfill if clips are short

---

## Acceptance Criteria

- [x] Planner rejects invalid inputs with clear errors
- [x] Backend returns scored segments for valid assets
- [x] Fallback works when backend unreachable
- [x] Budget respected across multiple clips
- [x] Accepted plan adds clips to timeline with correct trims
- [x] All 11 frontend tests pass
- [x] All 5 backend analyze tests pass
- [x] `flutter analyze` clean (info/warnings only)
- [x] `flutter build web` succeeds

---

## Future Enhancements (Post-V1)

1. Audio-driven segment scoring (beats, speech, silence)
2. Multi-pass planning with user feedback loop
3. ML-based style classifiers
4. Transition-aware segment boundaries
5. Export preview generation before full render