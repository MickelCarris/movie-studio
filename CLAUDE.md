# AI Movie Studio — project background

## Goal
A dedicated movie-making app where one AI, **"Movie Brain"**, does everything
from the user's plain text, with **no paid services required**.

Realistic scope of "free AI that does everything":
- **Planning, scripts, editing commands** — can be free: Gemini free tier, or a
  small local model via Ollama. The dev laptop has ~8 GB RAM, so only small
  models (1–4B parameters) run locally, and slowly.
- **Real editing, effects, sound, export** — free via FFmpeg (in use now);
  Blender and Whisper are planned but **not integrated or installed yet**.
- **Generating realistic new video footage from text** — not realistic for free
  on this laptop (needs a powerful GPU). The app can plan scenes and later
  make simple ones in Blender; realistic AI footage needs a cloud GPU later.

## Stack
- Flutter app (`lib/`), Dart 3.14, Flutter 3.50 stable. Targets: web (main dev
  target, `flutter run -d chrome`), Android, desktop.
- FastAPI backend (`backend/main.py`), Python 3.15. Endpoints: `/generate-story`
  (Gemini, model `gemini-3.5-flash-lite`), `/media` upload/list/thumbnail,
  `/media/{id}/analyze` (deterministic FFmpeg frame metrics),
  `/exports` (FFmpeg MP4 export jobs).
- Needs `FFMPEG_PATH` / `FFPROBE_PATH` env vars and `GEMINI_API_KEY` in
  `backend/.env` (never put the key in Flutter code).
- See `README.md` for run commands and `MOVIE_BRAIN_CENTRAL_ORCHESTRATION_PLAN.md`
  for the orchestration design.

## Key files
| Area | File |
|---|---|
| Dashboard / navigation | `lib/main.dart` |
| Media Library + editor + Movie Brain text box | `lib/media_library.dart` |
| Movie Brain V1 keyword parser (add / trim / export) | `lib/movie_brain.dart` |
| Movie Brain orchestrator (plan, approve, dispatch) | `lib/movie_brain_core.dart` |
| Adapters (editor, story, character, export) | `lib/movie_brain/*.dart` |
| Project context persistence | `lib/movie_brain_session.dart` |
| Automatic first-cut planner | `lib/automatic_editing.dart` |
| Story Writer / Character Studio screens | `lib/story_writer.dart`, `lib/character_studio.dart` |

## Tests
- Flutter: `flutter test` — 87 pass, 1 skipped (web-only test), as of 2026-11-27.
- Backend: `python -m unittest discover -s backend -p "test*.py"` — 26 pass.
- `flutter analyze`: no errors; 4 warnings, 18 infos (lint only).

## Verified status (audit 2026-11-27)
Works (with tests and code behind it):
- Upload, thumbnails, timeline, manual trim, FFmpeg MP4 export with job status.
- Deterministic automatic first-cut planning from FFmpeg frame analysis.
- Story Writer via Gemini (needs API key and network).
- Character Studio profiles and photos, stored locally.
- Movie Brain: plan → approval → adapter execution, **for exact phrasings only**.

Claimed but not true yet:
- "Natural language": Movie Brain is keyword matching. Plain sentences such as
  "make the second clip shorter", "remove the last clip", "save my movie as a
  video", "I want a character called Maya" are rejected.
- Multi-step workflows: the orchestrator always returns **one** step. "Write a
  story, create a character, then edit" is not split into steps.
- Story idea extraction bug: `_tryStoryInstruction` / `_tryCharacterInstruction`
  in `lib/movie_brain_core.dart` slice from the start of the string instead of
  from the match position. "Please write a story about a lost dog" gives the
  idea "a story about a lost dog"; "sci-fi story…" gives "-fi story…". The genre
  in the text is ignored (defaults to "Action").
- "No mandatory API keys": the backend raises at import time if
  `GEMINI_API_KEY` is missing, so editing and export also stop working without it.
- Movie Brain lives only inside the Media Library screen; it is not a central
  panel across screens yet.
- Blender, Whisper, audio, VFX, reorder/delete clip commands: not implemented.

## Android
- Debug build fix (2026-11-27): the project is on `D:` and the pub cache is on
  `C:`, so Kotlin incremental compilation failed with "Could not close
  incremental caches". `android/gradle.properties` now sets
  `kotlin.incremental=false` and lowers the Gradle heap from 8 GB to 2 GB.
- Known runtime blocker (not fixed): `network_security_config.xml` forbids
  cleartext HTTP, but the dev backend URL is `http://10.0.2.2:8000` (emulator
  only). A real phone needs `--dart-define=API_BASE_URL=http://<laptop-LAN-IP>:8000`,
  the backend started with `--host 0.0.0.0`, and a debug-only cleartext exception.

## Working rules
- No paid APIs or subscriptions as a requirement; any cloud AI must be optional
  with a local or deterministic fallback.
- Real operations only: never report success unless the backend or repository
  confirms it.
- Destructive or cross-module actions need explicit user approval (existing
  plan → confirm flow).
- Keep existing screens and manual controls working; Movie Brain is a layer on top.
