# Morning report: night of 2026-11-27

Everything you asked for is done and committed. Two installs are needed
from you before it works for real: **FFmpeg** and **Ollama** (steps below).
Neither existed on the laptop, so all AI behaviour was tested with a
simulated AI, and the Kaggle GPU render was never run.

## 1. What's finished

| Task | Status |
|---|---|
| Backups before and after | Done, every file SHA-256 verified (section 6) |
| Git repo + commit per stage | Done: 10 commits, history starts from the untouched original |
| Movie Brain steps 1–6 (Ollama default, Gemini optional) | Done, tested with simulated AI |
| New actions: split_clip, add_music, add_title, set_volume, generate_shotlist | All understood. Split and shot list work; music, title and volume say "not available yet" and change nothing |
| Android connection (Wi-Fi IP, 0.0.0.0, http in debug only) | Done; phone steps in section 4 |
| Kaggle Cloud Render (shot list → T4 script → import) | Done; dry run verified locally end to end |
| Caches moved off C: | Done: **5.06 GB freed** (C: had 6.84 GB free, then 11.90 GB; 13.26 GB at the end of the night) |
| Backend temp files on D:, cleaned after each job | Done (`D:\movie_studio\temp`) |
| CLAUDE.md updated | Done |

### What Movie Brain does now
- You type a normal sentence. The AI turns it into a **plan** using only a
  fixed list of actions. The backend checks every action against your real
  clips, files and times. Anything unclear becomes a question back to you.
- One sentence can produce several steps, e.g. "remove the last clip and
  save my movie" → Remove clip 3, then Export.
- Nothing destructive runs until you press **Confirm**. There is now also a
  **Cancel** button. Only "add a clip" runs straight away, as before.
- Safety fix: plan steps are tied to the clips as they were when the plan
  was made, so "remove clips 1 and 2" removes the right two clips.
- A picker chooses **Local AI (Ollama)** (the default) or **Gemini
  (online)**. A status line says if Ollama isn't running or the model isn't
  installed. If the AI can't be reached, Movie Brain explains why and falls
  back to the old keyword commands.
- Bugs fixed: "Please write a story about a lost dog" no longer becomes "a
  story about a lost dog"; "sci-fi story" no longer becomes "-fi story"; the
  genre you type is used; character names keep their capital letters.
- "automatic edit" typed into Movie Brain never worked before (nothing
  handled it). It now proposes a first cut in the Automatic Editing panel.
- The backend now starts **without** a Gemini key. Story Writer uses the
  local AI by default; its timeout is now 10 minutes, since a local AI is slow.

## 2. Test results (final run)

| Suite | Result |
|---|---|
| Flutter `flutter test` | **114 passed**, 1 skipped (a web-only test) |
| Backend `python -m unittest discover -s backend -p "test*.py"` | **72 passed** |
| `flutter analyze` | **0 errors, 0 warnings**, 20 style hints |
| Android `flutter build apk --debug` | **Built** (`build\app\outputs\flutter-apk\app-debug.apk`), using only the D: caches |
| Real backend start + endpoint smoke test | Passed |
| Kaggle script dry run, real Python + real MP4 + import check | Passed (832×480, 16 fps clip; importer accepted the zip) |

New tests cover: action checks, Ollama errors (not running, model missing,
timeout), Gemini used only when chosen, the backend starting with no key,
multi-step Confirm/Cancel in the app, the clip-position safety fix, split,
the honest "not available yet" result, the shot list, Cloud Render package and
import safety (no `../` paths, size caps), and temp-folder cleanup.

## 3. Install these two things (about 10 minutes)

### FFmpeg (needed for upload, thumbnails and export)
Without it, uploading and exporting fail with "Media tools are unavailable".
1. Download **ffmpeg-release-essentials.zip** from
   https://www.gyan.dev/ffmpeg/builds/ (the Windows build linked from ffmpeg.org).
2. Extract it so this file exists: `D:\Tools\ffmpeg\bin\ffmpeg.exe`
   (rename the extracted folder to `ffmpeg`).
3. In PowerShell:
   ```powershell
   [Environment]::SetEnvironmentVariable('FFMPEG_PATH','D:\Tools\ffmpeg\bin\ffmpeg.exe','User')
   [Environment]::SetEnvironmentVariable('FFPROBE_PATH','D:\Tools\ffmpeg\bin\ffprobe.exe','User')
   ```
4. Close and reopen your terminals.

### Ollama + the model (the free offline AI)
1. Download and run the installer from https://ollama.com/download. The
   program goes on C:, but models go to `D:\DevCache\ollama` because
   `OLLAMA_MODELS` is already set.
2. If Ollama started straight after installing, quit it from the tray icon
   and open it again from the Start menu, so it picks up `OLLAMA_MODELS`.
3. In a **new** PowerShell window:
   ```powershell
   ollama pull qwen3.5:2b-q4_K_M
   ollama run qwen3.5:2b-q4_K_M "Say hello in five words"
   ```
4. Check Movie Brain with the real AI (it changes nothing):
   ```powershell
   cd D:\movie_studio
   python backend\brain_live_check.py
   ```
   It prints what the AI understood for 12 everyday sentences and how long
   each took.

**Why this model:** your CPU is from 2014 (2 cores) with no usable GPU and
8 GB of RAM. `qwen3.5:2b-q4_K_M` is a 1.9 GB download that leaves memory for
the app and FFmpeg. Expect several seconds per command, and up to a minute
for the first one while the model loads. If it misunderstands too often, try
the 4B version: `ollama pull qwen3.5:4b-q4_K_M`, then set
`MOVIE_BRAIN_MODEL=qwen3.5:4b-q4_K_M` in `backend\.env`. It is slower and
needs about 3.5 GB of free RAM.

## 4. Test on your phone
1. Phone and laptop on the same home Wi-Fi. Make sure Windows treats that
   Wi-Fi as **Private** (Settings > Network & Internet > Wi-Fi > your network).
2. Once, in PowerShell **as Administrator**:
   ```powershell
   New-NetFirewallRule -DisplayName "Movie Studio backend" -Direction Inbound -Protocol TCP -LocalPort 8000 -Action Allow -Profile Private
   ```
3. Start the backend for the network:
   ```powershell
   powershell -ExecutionPolicy Bypass -File D:\movie_studio\scripts\start_backend_lan.ps1
   ```
   It prints your address. Last night it was `http://10.220.35.164:8000`.
4. In the phone's browser, open that address. It should say "AI Movie Studio
   backend is running!". If it doesn't, the firewall or the Wi-Fi profile is
   the problem.
5. Plug the phone in by USB (with USB debugging on), then in a second window:
   ```powershell
   powershell -ExecutionPolicy Bypass -File D:\movie_studio\scripts\run_on_phone.ps1
   ```
   Add `-Install` to only build and install the APK.

Plain `http://` is allowed in debug builds only. Release builds still need
HTTPS. The backend has no login, so only do this on your own Wi-Fi.

## 5. What you must test by hand
1. **Real AI understanding** (the big unknown): run `brain_live_check.py`,
   then try sentences in the app (`flutter run -d chrome`). Check that plans
   make sense, that Confirm/Cancel work, and how fast it feels.
2. **Upload and export** after installing FFmpeg: import a clip, have Movie
   Brain trim or split it, then export.
3. **Story Writer** with the local AI. It's slow; check the quality.
4. **Phone**, as in section 4.
5. **Kaggle Cloud Render**:
   - In Movie Brain type e.g. "make a shot list about a robot learning to
     paint". Confirm. Open the shot list, then press **Make Kaggle render package**.
   - Open README.txt inside the downloaded zip and follow Option A. First run
     with `DRY_RUN = True` (about 1 minute), then **Import rendered shots**
     to test the round trip.
   - Then run the real render with 2–3 shots. Things to watch: the model
     download (~15 GB, on Kaggle's side, not yours), time per shot on the
     T4, and black frames. The script flags black frames, since fp16 on a T4
     is the riskiest part.
   - Kaggle needs a free account with a verified phone number for GPU and
     internet. Free GPU time is limited per week.

## 6. Decisions I made (no one to ask overnight)
- **Story Writer also uses the local AI by default**, so it works offline.
  For Gemini stories, set `MOVIE_BRAIN_PROVIDER=gemini` in `backend\.env`.
  Movie Brain has its own picker in the app.
- **Music, titles and volume** are understood but not executed: the editor
  and exporter can't do them yet. They report "not available yet, nothing
  was changed" rather than pretending.
- **Git:** set your name and email for this repository only. `backend/.env`
  (your Gemini key) is excluded and was never committed. There is no remote,
  so nothing was pushed anywhere.
- The first commit is the untouched original project (from the first
  backup), so `git diff 04d6ce2` shows every change I made.
- `kotlin.incremental=false` stays in `android/gradle.properties`. It was the
  build fix; with the pub cache now on D: it could be re-enabled for faster
  builds, but I didn't risk it.
- All Python temp files from the backend now go to `D:\movie_studio\temp`,
  including large upload buffering.
- Your media folder is still the default `C:\Users\Karthik\Videos\MovieStudio\media`.
  Moving media wasn't asked for. To move it, set `MOVIE_MEDIA_DIR`, e.g. `D:\MovieStudio\media`.
- Old C: caches were deleted only after the copies matched exactly (same
  file count and bytes) **and** a full Android build succeeded using only the
  D: caches.
- I didn't install FFmpeg or Ollama for you.

## 7. What failed and why
- Nothing had to be skipped under the "3 failures" rule.
- Fixed along the way: the backend sent an empty model name when
  `MOVIE_BRAIN_MODEL` was set but empty; two old tests expected the buggy
  story and character text; my first temp-folder test approach recursed and
  was rewritten.
- **Not verified:** real Ollama answers (not installed), real Kaggle GPU
  renders (no account or GPU here), phone testing (no phone connected), and
  upload/export with real files (no FFmpeg).

## 8. Backups
| Backup | Contents |
|---|---|
| `D:\MovieStudio_Backups\movie_studio_20261127_221245_before` | Original project, before any of my changes |
| `D:\MovieStudio_Backups\Before_Night_2026-11-27` | Start of the night (includes the first in-progress changes) |
| `D:\MovieStudio_Backups\After_Night_2026-11-27` | End of the night |

Each backup skips only rebuildable folders (build, .dart_tool, .gradle,
caches) and is checked file by file with SHA-256.

## 9. Next steps (my suggestion)
1. Install FFmpeg and Ollama, then run the live check. If the 2B model often
   misreads requests, I'll tune the prompt with your real examples, or switch to 4B.
2. Make volume, titles and music real in the exporter (FFmpeg `volume`,
   `drawtext` and `amix`), so those three actions stop being "not available yet".
3. Do a first real Kaggle render with 2–3 shots and adjust the settings
   (steps, length, resolution) to how long a T4 actually takes.
4. Make Movie Brain a panel you can open from any screen, not just the Media Library.
5. Later: Whisper for subtitles and voice commands; Blender for simple
   generated scenes.
