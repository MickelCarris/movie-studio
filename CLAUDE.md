# AI Movie Studio — project background

## Sync rules (laptop ↔ GitHub ↔ cloud sessions)
Repo: https://github.com/MickelCarris/movie-studio (private), branch `master`.
On the laptop, gh is `D:\Tools\GitHubCLI\gh.exe` (on PATH), logged in as MickelCarris.

- **Start of every session ON THE LAPTOP** (`D:\movie_studio`): run
  `git fetch origin` and compare (`git rev-list --left-right --count
  origin/master...HEAD`).
  - GitHub has newer commits → tell the user and **ask to pull before doing
    anything else**.
  - Unpushed local commits → remind the user to push.
- **Start of every CLOUD session**:
  - Remind the user that the laptop must pull these changes later.
  - Check that the laptop's latest work is on GitHub (recent commits, and
    nothing that looks half-finished or missing).
- **End of every session (both)**:
  - Commit, then push.
  - Remind the user what the other side needs to do: on the laptop, **pull
    at home**; after cloud work, **test on the laptop using LAPTOP_TEST.md**.

## Goal
A dedicated movie-making app where one AI, **"Movie Brain"**, does everything
from the user's plain text, with **no paid services required**.

Realistic scope of "free AI that does everything":
- **Planning, scripts, editing commands** — free: local Ollama (default) or
  Gemini's free tier (optional). The dev laptop is an i5-4300U (2 cores,
  2014), 8 GB RAM, Intel HD graphics, so only small models run, on the CPU.
- **Real editing, effects, sound, titles, subtitles, export** — free via
  FFmpeg and whisper.cpp (offline). Blender is planned, not integrated.
- **Generating realistic video from text** — not possible on this laptop.
  Free path: Kaggle Cloud Render (free T4 GPU) from the shot list.

## Hard rules from the user
- Ollama (offline) is the DEFAULT AI. Gemini only when the user picks it.
- Everything except optional Gemini must work with no internet and no key.
- Keep the plan → Confirm/Cancel screen. Nothing destructive without approval.
- Real operations only: never report success unless the backend or
  repository confirms it. Unsupported features must say so ("blocked").
- Don't change the dashboard design (`lib/main.dart`; only the MaterialApp
  shell has the Movie Brain navigator key + overlay).
- Keep C: free: install new tools on D:, caches in `D:\DevCache`. Never
  delete media or backups (`D:\MovieStudio_Backups`).
- The old `C:\Android` SDK was MOVED (not deleted) to
  `D:\Moved_from_C\Android_C` on 2026-11-28 with the user's approval; never
  delete that copy without asking. The SDK in use is `D:\Android`.
- Moving things off C: = copy, verify every file (size + SHA-256), then
  delete the original. Low priority, one item at a time (the laptop crashed
  once under heavy load).
- Heavy jobs (builds, test suites, the AI) one at a time — 8 GB RAM.
- Commit after each completed stage, and push when GitHub login exists
  (`scripts/push_to_github.ps1`, private repo `movie-studio`).
- Never commit `backend/.env`, keys, `kaggle.json`, media or build output.

## Stack and tools (all verified 2026-11-28)
- Flutter app (`lib/`), Dart 3.14, Flutter 3.50. Targets: web (main dev
  target), Android, desktop.
- FastAPI backend (`backend/`), Python 3.15. Start: `python -m uvicorn
  main:app` from `backend/` (`from backend import main` must also work).
- **FFmpeg 9.0.2 LGPL** (user's existing copy): `C:\MovieStudio-Phase0\FFmpeg-9.0\
  ffmpeg-n9.0-latest-win64-lgpl-shared-9.0\bin`, via user env vars
  `FFMPEG_PATH` / `FFPROBE_PATH`. Has libopenh264 + aac (no libx264), drawtext,
  libass (subtitles filter), amix, xfade. Don't install a second copy.
- **Ollama 0.40.18** in `D:\Ollama` (moved off C: 2026-11-28), models in
  `D:\DevCache\ollama` (`OLLAMA_MODELS`). Model `qwen3.5:2b-q4_K_M` installed.
  The tray app can give up starting its server on this slow laptop; `ollama
  serve` works. Verified installer kept in `D:\Tools\installers`.
- **whisper.cpp b5907** CPU build in `D:\Tools\whisper\bin\Release`, model
  `D:\Tools\whisper\models\ggml-base.bin` (multilingual); env
  `WHISPER_CLI_PATH`, `WHISPER_MODEL_PATH`.
- **GitHub CLI** `D:\Tools\GitHubCLI\gh.exe` (on user PATH), logged in as
  MickelCarris; remote `origin` = github.com/MickelCarris/movie-studio (private).
- `GEMINI_API_KEY` in `backend/.env` is optional.

## Key files
| Area | File |
|---|---|
| Dashboard (don't redesign) | `lib/main.dart` |
| Movie Editor: library, sequence, music/titles/subtitles panels, undo, projects, export, Movie Brain panel | `lib/media_library.dart` |
| Editor model (effects, music, titles, preset, subtitles, undo history) | `lib/editor/project_model.dart` |
| Editor panels (clip sound/fades/transition, music, titles dialog, subtitles, export format) | `lib/editor/editor_panels.dart` |
| Movie Brain shared session + global panel (side panel / bottom sheet) | `lib/movie_brain/brain_hub.dart`, `brain_everywhere.dart` |
| Keyword parser (offline fallback) | `lib/movie_brain.dart` |
| Orchestrator: steps, plans, `interpret()` AI-first with fallback | `lib/movie_brain_core.dart` |
| AI client + AI-action → step mapping | `lib/movie_brain/brain_ai_client.dart` |
| Adapters | `lib/movie_brain/*_adapter.dart` (editor, export, story, character, timeline, auto_edit, shotlist, project_edit) |
| Backend app: media, audio, export job, projects, subtitles endpoints | `backend/main.py` |
| Export features, presets, music/titles/subtitle filters, projects store, SRT | `backend/studio.py` |
| Movie Brain AI: actions, prompt + examples, validation | `backend/brain.py` |
| Live check against real Ollama (12 + 8 sentences) | `backend/brain_live_check.py` |
| Kaggle Cloud Render | `backend/cloud_render.py` |
| Scripts | `scripts/start_backend_lan.ps1`, `run_on_phone.ps1`, `push_to_github.ps1` |

## How Movie Brain works now
1. App sends sentence + project state (library files, sequence with
   positions/trims, music_files, has_music, characters, has_story, active
   workspace, selected assets, and up to six recent instructions) to
   `POST /brain/interpret`. Recent instructions help resolve references in the
   current request; they are not replayed as new actions.
2. `brain.py` asks the AI for JSON from a fixed action list: add_clip,
   remove_clip, trim_clip, split_clip, reorder_clip, set_volume (target clip/
   music/movie), add_music, fade, add_title (placement start/end/at, position,
   size, colour), add_credits, add_transition, set_speed (clip, speed 0.25–4, reverse),
   make_subtitles (language), set_export, export,
   undo, redo,
   write_story, create_character, auto_edit, generate_shotlist, clarify.
   Worked examples in the prompt; a test forbids copying check sentences.
3. Every action is validated against the real project; problems become a
   `clarify` question. Small-model slips are repaired deterministically
   (no-op trims ask, invented music names map to the real file, "at the end"
   computed from the sped-up length, clip number read from the sentence,
   music added earlier in a plan counts for later steps, speed numbers from
   "slow motion"/"2x"/"50%", subtitle language from the sentence). Nothing executes in the backend.
4. App maps actions to steps and validates them through the shared
   `BrainActionRegistry`, then dispatches to module adapters. New project edits
   are `BrainProjectEditStep`, applied by the editor's `_applyProjectEdit`.
   The plan is shown; only `add_clip` runs without approval. Positions are
   snapshotted at plan time. A whole plan is one undo step.
5. `MovieBrainHub` shares plan/status, workspace, and recent instruction
   context between the editor panel and the global panel; a request from
   another screen opens the editor first.
6. If the AI is unreachable, falls back to the keyword parser with a notice.
- Live check (2026-11-28): original 12 sentences 12/12 (was 7/12), new 8/8,
  ~20 s per sentence (first ~40 s). 4B model not needed.
- `make_subtitles` runs the same Whisper call as the button, after Confirm
  (keyword fallback too: "add subtitles in Tamil"). Project-edit handlers may
  be async (`FutureOr<String?>`).

## Export pipeline (backend/studio.py + main.py)
Per clip: trim (input `-ss`/`-t`), scale to preset (720p/1080p, 16:9 or 9:16,
pad or crop), reverse/areverse, speed (setpts + fps, atempo chain; pitch kept;
0.25–4×; reversed clips ≤ 20 s because reverse buffers every frame),
volume/mute, video+audio fades (fade-to-black transitions add fades) →
join (concat copy, or xfade/acrossfade when any crossfade) → final pass when
titles/subtitles/music: libass subtitles (subs.srt + fonts dir), drawtext
titles (text from files, size from short side, text_align=C), music
(stream_loop, atrim, volume, fades, adelay, amix normalize=0). Extras are
saved as `request.json` next to the job. Job reports stage, width/height,
file size. Verified by real-FFmpeg tests and frame inspection.

## Live preview (editor, PREVIEW section)
- `POST /media/{id}/proxy[?reverse=true]` makes a proxy once (≤640 px, 15 fps,
  keyframe every 1 s, mono AAC; `-tune fastdecode` with libx264, 600k with
  openh264; reversed proxies for videos ≤ 60 s), saved next to the original;
  `GET /media/{id}/proxy.mp4` serves it with HTTP Range (seeking).
- `lib/editor/preview_player.dart`: plays clips one after another (cuts) with
  trims, speed, reverse, clip volume; titles/subtitles drawn on top. Music,
  fades, transitions only in the export. `video_player` package (web + Android;
  no Windows desktop player, which shows a message). Tests use a fake
  `PreviewVideo`.

## Saved projects and subtitles
- `/projects` (POST/PUT/GET) JSON files in `D:\MovieStudio\projects`
  (`MOVIE_PROJECTS_DIR`). Project = editor snapshot + story + shot list +
  serialized Movie Brain context (project ID, characters, scenes, creative
  settings and render-package state). Opening a project restores that context;
  starting a new project clears project-specific story/scenes while preserving
  available character profiles.
- `/audio` music library under the media folder `audio/`.
- `/subtitles/transcribe` builds the soundtrack with the export's trims and
  crossfades, runs whisper.cpp, returns cues; `/subtitles/srt` for download.

## Cloud Render (Kaggle, free)
Shot list → `POST /render/kaggle/packages` → zip with `render_shots.py`
(Wan2.1 T2V 1.3B, fp16 + fp32 VAE + CPU offload for T4, resumable, DRY_RUN)
→ user runs on Kaggle → `POST /render/kaggle/import`. Dry run verified
locally; real GPU render never run.

## Disk layout (keep C: free)
User env vars: `GRADLE_USER_HOME=D:\DevCache\gradle`, `PUB_CACHE=D:\DevCache\pub`,
`PIP_CACHE_DIR=D:\DevCache\pip`, `OLLAMA_MODELS=D:\DevCache\ollama`. Export
them in shells started earlier. Backend temp: `D:\movie_studio\temp`
(`MOVIE_TEMP_DIR`), cleaned per job and at startup. Media default is still
`%USERPROFILE%\Videos\MovieStudio\media` on C: (`MOVIE_MEDIA_DIR` to move).

## Android
- `android/gradle.properties`: `kotlin.incremental=false`, Gradle heap 2 GB.
- Debug builds allow cleartext http; release requires HTTPS.
- Phone: `scripts/start_backend_lan.ps1` + `scripts/run_on_phone.ps1`.
- `flutter build apk --debug` OK 2026-11-28 (117 s, D: caches).

## Tests
- 2026-11-28 laptop (end of MVP): backend 109, Flutter 123 + 1 skipped.
- 2026-11-28 cloud (subtitles action, speed, preview): backend **143** with
  real Ubuntu FFmpeg (2 Whisper tests skipped); Flutter **146** + 1 skipped
  (that one passes in Chrome); `flutter analyze` 0 errors/warnings, 19 infos;
  `flutter build web` OK. Laptop checks still to do: `LAPTOP_TEST.md`.
- 2026-12-02 laptop (feature/character-studio): backend **149** (12 skipped —
  Whisper/Ollama); Flutter **152** + 1 skipped, 0 failing.
  Dashboard redesigned 2026-12-02 (b4d4735), approved by the user.
  Scene Director, Blender and VFX screens live in lib/main.dart.
- 2026-12-02 cloud (character-studio-2, Stages A–F): backend **161**
  (12 skipped — Whisper/Ollama); Flutter **166** + 1 skipped, 0 failing.
  `flutter analyze` 0 errors/0 warnings (24 infos, all pre-existing).
  Laptop checks still to do: `LAPTOP_TEST.md`.
- 2026-12-03 laptop (character-studio-2, Tasks 1–5): backend **168**
  (12 skipped — Whisper/Ollama); Flutter **171** + 1 skipped, 0 failing.
  edit_character now field-based; character sheets wired into render packages;
  cross-language fixture test; _match_name helper deduplication.
  Laptop checks still to do: `LAPTOP_TEST.md`.
- 2026-12-03 laptop (studio-upgrade, Stage 1): Flutter **175** + 1 skipped,
  0 failing. Character Studio redesigned as 3-column cinematic workspace
  (LayoutBuilder ≥900px / narrow); 6-tab inspector; search + filter chips;
  completeness meter; sticky save footer; overflow tests at 360/700/1200px
  and text scale 1.5. Backend unchanged.
  Laptop checks still to do: `LAPTOP_TEST.md`.
- 2026-12-03 laptop (studio-upgrade, Stage 2): Flutter **179** + 1 skipped,
  0 failing. modelAsset field on CharacterProfile; 4 CC0 placeholder .glb
  files in assets/models/; bundled model-viewer.min.js (Apache-2.0) in web/;
  ModelStageViewer widget (web: HtmlElementView, non-web: avatar fallback);
  kSampleCharacters reference their models; THIRD_PARTY_LICENSES.md.
  Laptop checks still to do: `LAPTOP_TEST.md`.
- 2026-12-03 laptop (studio-upgrade, Stage 3): backend **174** (0 skipped);
  Flutter **197** + 1 skipped, 0 failing. Make Film 8-step guided flow screen
  (MakeFilmScreen + MakeFilmNav); `make_film` Movie Brain action (BrainMakeFilmStep,
  MakeFilmAdapter, 2 worked examples); makeFilm WorkspaceModule wired into
  StudioShell + hub; tolerant scene-to-shot matching (strip punctuation,
  substring fallback) in enrichShotsWithSceneCharacters.
  Laptop checks still to do: `LAPTOP_TEST.md`.
- 2026-12-03 laptop (studio-upgrade, Stage 4): backend **205** (20 skipped —
  Whisper/Ollama/FFmpeg); Flutter **214** + 1 skipped, 0 failing.
  Cinematic finish at export: 2.39:1 letterbox, 3 colour-grade presets
  (warm/cold/neutral_film), film grain, whole-movie fade in/out, loudness-
  normalised music mix (FFmpeg-only, `CinematicFinish` Pydantic model,
  `cinematic_video_filters` / `cinematic_audio_filters` helpers, 31 backend
  tests, 17 Flutter tests). Dead code cluster removed from `main.dart`
  (0 warnings); auto-edit chip finder scoped to prevent false positives.
  `flutter analyze` 0 errors/0 warnings (31 infos, all pre-existing).
  Laptop checks still to do: `LAPTOP_TEST.md`.
- 2026-12-03 laptop (studio-upgrade, Tasks 1–5): backend **206** run (1 pre-existing
  CRC failure test_neutral_film_grade — LGPL FFmpeg lacks libx264; 6 pre-existing
  NameError in real-FFmpeg tests); Flutter **225** + 1 skipped, 0 failing.
  Character Studio: samples always visible (seeded by ID), Restore samples button,
  detailed avatar painters, Placeholder model chip, 7-tab inspector with 3D/Blender
  tab (both layouts). Make Film real status (MakeFilmStatus, hub notifier, no manual
  toggle). Letterbox skipped for portrait (9:16) exports. THIRD_PARTY_LICENSES.md
  now lists Lit (BSD-3-Clause) and three.js (MIT) bundled in model-viewer.min.js.
  Laptop checks still to do: `LAPTOP_TEST.md`.
- 2026-12-04 cloud (overnight-kaggle-auto): backend **244** (12 skipped —
  Whisper/Ollama; 38 new Kaggle auto tests all mocked); Flutter **234** + 1 skipped,
  0 failing. `flutter analyze` 0 errors/0 warnings (32 infos, all pre-existing).
  Kaggle automation Stage 1: `backend/kaggle_auto.py` (auth check, kernel push,
  status poll, output fetch); 4 new endpoints (GET /render/kaggle/auth,
  POST /render/kaggle/start, GET /render/kaggle/status, POST /render/kaggle/fetch);
  Auto Render panel in Make Film step 4 (Check → Start → poll every 30 s →
  auto-import when complete); kernel_ref persisted in project context via
  kaggleStateCallback; manual Kaggle steps kept as fallback.
  `kaggle>=1.5.12` added to requirements. Real Kaggle end-to-end check in LAPTOP_TEST.md.

## Cloud development (Claude Code on the web)
**Rule: cloud = code and mocked tests; laptop = final tests with the real
Ollama, Whisper and FFmpeg.** Never report a feature as verified from the
cloud alone. Real-AI and real-Whisper checks always go in `LAPTOP_TEST.md`.

Setup (Linux container, ~2 min first time; `scripts/cloud_setup.sh`, safe to rerun):
1. FFmpeg: Ubuntu's `ffmpeg` (6.x). It has **libx264, not libopenh264**; the
   backend prefers libopenh264 (laptop) and falls back to libx264
   (`main._verify_export_encoders`).
2. Flutter 3.50.1 (Dart 3.14) in `/opt/flutter`, linked into `/usr/local/bin`.
3. `pip install -r backend/requirements-dev.txt`, then `flutter pub get`.
4. Environment setup script: `if [ -f movie-studio/scripts/cloud_setup.sh ]; then bash movie-studio/scripts/cloud_setup.sh; fi`

Run tests in the cloud:
- `FFMPEG_PATH=/usr/bin/ffmpeg FFPROBE_PATH=/usr/bin/ffprobe python3 -m unittest discover -s backend -p "test*.py"`
  (without the two variables the real-FFmpeg tests skip).
- `flutter test`; the web-only test: `CHROME_EXECUTABLE=/usr/bin/google-chrome flutter test --platform chrome test/character_studio_web_test.dart`.
- What runs where: everything runs in the cloud except **Whisper** (no
  whisper.cpp/model; the speech test also needs the Windows voice) and
  **Ollama** (mocked/simulated AI only; `backend/brain_live_check.py` is laptop-only).
- Driving the real app in headless Chrome works: `flutter build web --profile
  --no-web-resources-cdn` (release needs API_BASE_URL; the CDN for CanvasKit is
  blocked), serve `build/web` on :8080, backend on :8000, Playwright clicks by
  screenshot coordinates. Preview playback was checked this way.
- GitHub downloads outside this repo are blocked, so the laptop's BtbN FFmpeg
  build can't be fetched here. Cloud has 4 cores / 15 GB; the laptop has 2 / 8 GB,
  so CPU-heavy defaults must be tuned for the laptop, not the cloud.

## Backups
`D:\MovieStudio_Backups\movie_studio_20261127_221245_before` (untouched
original), `Before_Night_2026-11-27`, `After_Night_2026-11-27`,
`After_MVP_2026-11-28`. Copy + SHA-256 verify of every file (skips build caches).

## Golden Seed app: the finish line (Karthik, 2026-12-20)
"When you finish our app, it should handle the jobs you do. I should never
need your help in future." The app is only finished when, from a typed
script and with no help from Claude, it can:
- draw anything new the script asks for (actions like scratching a head,
  places, vehicles, objects): Gemini (free key) writes the drawing/motion in
  a format the app can run, Karthik previews and approves, it is saved to the
  library for good;
- make the full episode in one tap (parts joined, intro, title card, outro),
  in English and in Tamil (translation, voice direction per line, voices,
  Tamil subtitles), spreading Gemini's free daily limits across days/models;
- make vertical Shorts, titles and thumbnails.
Every new feature is judged against this: does it remove a reason to ask Claude?

## Tamil voices: do it the Episode 1 way (Karthik, 2026-12-21)
Episode 2's Tamil voices were uneven in places; Episode 1's were better. From
Episode 3 on, make Tamil voices the way Episode 1 did (/home/claude/tamil/batch_vo.py):
- ONE Gemini request per character with ALL that character's lines, asking for a
  two-second pause between lines, then split on the silences. Each character then
  sounds the same in every line, the delivery flows naturally, and the whole
  episode needs about 9 requests (no daily-limit problem).
- Same model for everyone (Episode 1 used gemini-3.1-flash-tts-preview with
  "Read the following Tamil text aloud as <style>. Only speak the Tamil text").
  Do NOT spread characters over different models (Episode 2 did; it sounded uneven).
- Check every split line (length vs text, a hear-back transcription) and re-record
  only the bad ones, then have Karthik listen to a sample before rendering.
- The app's GeminiVoiceMaker should switch to this batched method too.
