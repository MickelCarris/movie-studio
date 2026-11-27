# AI Movie Studio — project background

## Goal
A dedicated movie-making app where one AI, **"Movie Brain"**, does everything
from the user's plain text, with **no paid services required**.

Realistic scope of "free AI that does everything":
- **Planning, scripts, editing commands** — free: local Ollama (default) or
  Gemini's free tier (optional). The dev laptop is an i5-4300U (2 cores,
  2014), 8 GB RAM, Intel HD graphics, so only small models run, on the CPU.
- **Real editing, effects, sound, export** — free via FFmpeg. Blender and
  Whisper are planned but **not integrated or installed**.
- **Generating realistic video from text** — not possible on this laptop.
  Free path: Kaggle Cloud Render (free T4 GPU) from the shot list.

## Hard rules from the user
- Ollama (offline) is the DEFAULT AI. Gemini only when the user picks it.
- Everything except optional Gemini must work with no internet and no key.
- Keep the plan → Confirm/Cancel screen. Nothing destructive without approval.
- Real operations only: never report success unless the backend or
  repository confirms it. Unsupported features must say so ("blocked").
- Don't change the dashboard design (`lib/main.dart`).
- Keep C: free: caches live on D: (see below). Never delete media, backups
  (`D:\MovieStudio_Backups`) or `C:\Android`.
- Heavy jobs (builds, test suites) one at a time — 8 GB RAM.
- Commit after each completed stage (repo is git, local only, no remote).

## Stack
- Flutter app (`lib/`), Dart 3.14, Flutter 3.50 stable. Targets: web (main
  dev target), Android, desktop.
- FastAPI backend (`backend/`), Python 3.15. Start: `python -m uvicorn
  main:app` from `backend/` (both `from backend import main` and running from
  inside `backend/` must keep working — main.py has an import fallback).
- Needs `FFMPEG_PATH` / `FFPROBE_PATH`. Set as user env vars (2026-11-28) to
  the user's existing FFmpeg 9.0.2 LGPL build:
  `C:\MovieStudio-Phase0\FFmpeg-9.0\ffmpeg-n9.0-latest-win64-lgpl-shared-9.0\bin`.
  Use that copy; don't install a second one. It has libopenh264 + aac (what
  export needs; no libx264) plus volume/amix/drawtext filters. Real upload,
  thumbnail, analyze and export verified with it. `GEMINI_API_KEY` in
  `backend/.env` is optional.

## Key files
| Area | File |
|---|---|
| Dashboard (don't redesign) | `lib/main.dart` |
| Media Library, editor, Movie Brain panel, Cloud Render buttons | `lib/media_library.dart` |
| Keyword parser (offline fallback) | `lib/movie_brain.dart` |
| Orchestrator: steps, plans, `interpret()` AI-first with fallback | `lib/movie_brain_core.dart` |
| AI client + AI-action → step mapping | `lib/movie_brain/brain_ai_client.dart` |
| Adapters | `lib/movie_brain/*_adapter.dart` (editor, export, story, character, timeline, auto_edit, shotlist) |
| Project context persistence (story, shot list) | `lib/movie_brain_session.dart` |
| Backend app, media, export, temp files | `backend/main.py` |
| Movie Brain AI: action list, Ollama/Gemini, validation | `backend/brain.py` |
| Kaggle Cloud Render package + import | `backend/cloud_render.py` |
| Live check against real Ollama | `backend/brain_live_check.py` |
| Phone testing scripts | `scripts/start_backend_lan.ps1`, `scripts/run_on_phone.ps1` |

## How Movie Brain works now
1. App sends sentence + project state (library files, sequence with
   positions/trims, characters, has_story) to `POST /brain/interpret`.
2. `brain.py` asks the AI for JSON from a fixed action list: add_clip,
   remove_clip, trim_clip, split_clip, reorder_clip, set_volume, add_music,
   add_title, export, write_story, create_character, auto_edit,
   generate_shotlist, clarify. Ollama gets a JSON schema via `format`.
3. Every action is validated against the real project; problems become a
   `clarify` question. Nothing executes in the backend.
4. App maps actions to steps; shows the plan; only `add_clip` runs without
   approval. Positions are snapshotted at plan time
   (`_planTimelineSnapshot`) so earlier removals/splits can't shift targets.
5. If the AI is unreachable, `interpret()` falls back to the keyword parser
   and shows why (e.g. "Ollama isn't running").
- Executable now: add, trim, remove, reorder, split, export, story,
  character, auto edit (proposes a first cut), shot list.
- **Understood but blocked** (no editor/export support yet): set_volume,
  add_music, add_title.

## Model choice
Default `qwen3.5:2b-q4_K_M` (1.9 GB). Option `qwen3.5:4b-q4_K_M` (3.3 GB,
slower, needs ~3.5 GB free RAM). Env: `MOVIE_BRAIN_MODEL`,
`MOVIE_BRAIN_PROVIDER`, `OLLAMA_URL`, `MOVIE_BRAIN_TIMEOUT_SECONDS`,
`OLLAMA_STORY_TIMEOUT_SECONDS`. Ollama is **not installed** yet; everything
was tested with a simulated AI. Prompt quality with the real model is
unverified — run `python backend\brain_live_check.py` once installed.

## Cloud Render (Kaggle, free)
Shot list → `POST /render/kaggle/packages` → zip with self-contained
`render_shots.py` (Wan2.1 T2V 1.3B, fp16 transformer + fp32 VAE + CPU
offload for T4, resumable, time budget, DRY_RUN mode), kernel-metadata.json,
README → user runs on Kaggle → `movie_studio_render_output.zip` →
`POST /render/kaggle/import` (strict checks) → shots in media library.
Dry-run path verified locally end to end; real GPU render never run.

## Disk layout (keep C: free)
User env vars: `GRADLE_USER_HOME=D:\DevCache\gradle`, `PUB_CACHE=D:\DevCache\pub`,
`PIP_CACHE_DIR=D:\DevCache\pip`, `OLLAMA_MODELS=D:\DevCache\ollama`. Shells
started before 2026-11-27 23:00 don't have them; export them before
`flutter pub get`/builds or pub will repopulate C:. Backend temp:
`D:\movie_studio\temp` (`MOVIE_TEMP_DIR`), cleaned per job and at startup.
Media default is still `%USERPROFILE%\Videos\MovieStudio\media` on C:
(set `MOVIE_MEDIA_DIR` to move it).

## Android
- `android/gradle.properties`: `kotlin.incremental=false` (was failing across
  drives when pub cache was on C:; could be re-enabled now that it's on D:),
  Gradle heap 2 GB.
- Debug builds allow cleartext http (`android/app/src/debug/res/xml/
  network_security_config.xml`); release requires HTTPS.
- Phone: backend on `0.0.0.0` via `scripts/start_backend_lan.ps1`, app with
  `--dart-define=API_BASE_URL=http://<wifi-ip>:8000` via
  `scripts/run_on_phone.ps1`. Firewall rule needed (README).

## Tests (2026-11-27, end of night)
- Flutter: `flutter test` — 114 pass, 1 skipped (web-only).
- Backend: `python -m unittest discover -s backend -p "test*.py"` — 72 pass.
- `flutter analyze`: 0 errors, 0 warnings, 20 infos (style).

## Backups
`D:\MovieStudio_Backups\movie_studio_20261127_221245_before` (untouched
original), `Before_Night_2026-11-27`, `After_Night_2026-11-27`. Script:
copy + SHA-256 verify of every file (skips build caches).
