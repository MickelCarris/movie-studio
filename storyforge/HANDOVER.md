# StoryForge AI — handover (2026-12-08)

Read this first. It describes what exists, how it runs, what has been
verified on the real phone, and what is still open. Where `README.md` or
`TERMUX_SETUP.md` disagree with this file, this file is current.

## What it is
An Android app that turns a written story into a short animated film,
using only free services:

story → scenes → voice (Edge TTS) → video clips (Kaggle free GPU,
CogVideoX-5B, Wan2.1-1.3B fallback) → FFmpeg film with voice, subtitles
and optional music → MP4 for YouTube.

## Owner's rules
- Free only: no paid APIs. Internet is fine (Edge TTS, Kaggle, MyMemory).
- The user should not have to type Termux commands in normal use.
- Never report something as working unless it was actually checked; say
  plainly what was only tested with mocks.
- Never commit `kaggle.json`, keys, `.env`, media or build output.
- The user writes in Tamil (and sometimes English). Tamil and English
  films are both required.

## Where everything is
Repo `github.com/MickelCarris/movie-studio` (private), branch
**`feature/storyforge-pipeline`**. Everything for this app is in
`storyforge/` plus the APK workflow.

| Part | Path |
|---|---|
| Backend (FastAPI, runs in Termux on the phone) | `storyforge/backend/app/` |
| — endpoints, Kaggle watcher, idle shutdown | `main.py` |
| — Kaggle CLI push/status/output | `kaggle_auto.py` |
| — Edge TTS, FFmpeg shots + film, SRT | `media.py` |
| — story → scenes (Ollama, else sentence split) | `planner.py` |
| — voice translation (MyMemory) | `translate.py` |
| — voices per language (`VOICE_MAP`) | `models.py` |
| — project files on disk | `storage.py` (`storage/<project_id>/`) |
| Kaggle notebook (what Kaggle runs) | `storyforge/kaggle/storyforge_render.ipynb` |
| Old standalone Kaggle script (not used by the app) | `storyforge/kaggle/render.py` |
| Flutter app (single screen file) | `storyforge/mobile/lib/main.dart`, `backend.dart`, `config.dart` |
| App icons (only Android files kept in git) | `storyforge/mobile/android/app/src/main/res/mipmap-*` |
| Termux scripts | `storyforge/scripts/start_backend.sh`, `setup_autostart.sh` |
| APK build | `.github/workflows/build_storyforge_apk.yml` |

The `android/` project is **generated in CI** (`flutter create`) and
merged with the committed icons (`cp -r --update=none`). Do not change
that back to `cp -r dir ./android`: it nests the project and the build fails.

## How it runs on the phone
- Termux (F-Droid) runs the backend on `localhost:8000`; the app talks to it.
- Working package versions on Termux (aarch64, no Rust compiler):
  `fastapi==0.100.1`, `pydantic>=1.10,<2.0`, `kaggle==1.5.16`,
  `edge-tts`, `httpx`, `uvicorn`, `python-multipart`, `aiofiles`
  (`backend/requirements.txt`). Newer fastapi/pydantic v2/kaggle need Rust.
- `pkg install ffmpeg` needed `apt install --only-upgrade libc++` first
  (CANNOT LINK `libplacebo` error). Do **not** tell the user to run a
  full `pkg upgrade`: it can upgrade Python and break the installed packages.
- Kaggle credentials: `~/.kaggle/kaggle.json` (legacy API key) on the phone.
- `setup_autostart.sh` (run once) adds a line to `~/.bashrc`, so opening
  Termux starts the backend (`start_backend.sh`: starts only if not
  running, pulls the branch first when online).
- The backend **stops itself after 15 idle minutes** unless a Kaggle render
  is being watched (`STORYFORGE_IDLE_MINUTES`, 0 = never).
- In the app, if the backend is down, the home screen shows
  **Start backend**, which opens Termux (that starts it) and waits.
- While a render is watched the backend holds `termux-wake-lock`, and
  releases it afterwards.

## Pipeline in detail
1. **Plan** `POST /api/projects/{pid}/scenes`: Ollama is not available on
   the phone, so the fallback splits the story into sentences. Each
   sentence becomes a scene, and the sentence is put into the visual prompt.
2. **Voice** `POST /voice` `{language, gender}`: the voice language is
   chosen in the app (ta/en/hi/ml/te/kn, female/male). If it differs from
   the narration's script, the spoken text is translated with MyMemory
   (`speech_text`). Narration and subtitles are unchanged. A voice file is
   reused only if the text, voice, rate and pitch are all the same (`voice_key`).
3. **Render** `POST /kaggle/start`: the notebook is pushed with the job
   embedded as base64 (`EMBEDDED_JOB_B64`); no Kaggle dataset is used.
   kaggle 1.5.16 exits 0 even when a push is rejected, so only its
   "successfully pushed" message counts as success. On Kaggle, Indian-language
   prompts are translated to English with NLLB-200-600M, then CogVideoX-5B
   runs (Wan2.1 if that fails). A backend thread polls every 60 s, and
   `kaggle kernels output` imports `scene_NNN.mp4` into `clips/` when done.
   Unfinished renders resume when the backend starts.
4. **Assemble** `POST /finalize`: for each shot, the clip is looped to
   `max(planned length, voice length + 0.4 s)` at 24 fps yuv420p 1280×720.
   The voice is added (or a silent track). Subtitles are burned in with
   drawtext textfile and a Tamil font from `/system/fonts`; if that fails,
   the shot is redone without text. Then concat copy with absolute paths,
   and music mixed at 0.15 if uploaded.

## Verified on the real phone (2026-12-08)
- Kaggle auto-render → 4 clips imported automatically → film assembled.
  "Harbour" project: 25.6 s, 720p, voice and subtitles OK.
- FFmpeg in Termux, the backend watcher, and the idle/start scripts'
  happy path.

## Tested only here (mocks / cloud FFmpeg), not yet on the phone
- Voice-language dropdown and the MyMemory translation (real API was not
  reachable from the dev environment; quota/echo handling is mocked).
- NLLB translation on Kaggle (stand-in translator; real model untested).
- Tamil subtitle font from `/system/fonts`.
- Start backend button, `~/.bashrc` autostart, idle shutdown on the phone.
- The newest APK (CI build of `3bc4ad3`) installs and shows the dropdown.

## Known problems / limitations
- **Characters look different in every scene** (separate text-to-video
  generations). This is the next feature; see below.
- Kaggle GPU queue can take hours (one run sat in "queued" for 2 h).
- CogVideoX is loaded again for every scene (slow; could load once).
- Clips are ~6 s at 8 fps; scenes longer than that loop the clip.
- On a project page left idle for 15 min, the backend stops, and the next
  button gives "Connection refused". Go back to home → Start backend.
- Debug APKs from CI use a different signature each time, so the old app
  must be uninstalled first. Data is safe: it lives in Termux.
- If Termux is already open when Start backend is pressed, `.bashrc`
  doesn't run again. The app then tells the user to swipe Termux away
  and retry. A proper fix is Termux `RUN_COMMAND`.
- `TERMUX_SETUP.md` pip line is outdated (see versions above).

## Next step the user asked about: consistent characters
Planned in stages, all on the free Kaggle T4:
1. Characters section in the project (name + fixed look description),
   added word-for-word to every scene prompt, plus a fixed seed.
2. Reference image per character (SDXL). Per scene, a first frame with
   the same character (IP-Adapter), then animate it with
   **CogVideoX-5B-I2V**. This is a big consistency gain, about +1–2 min/scene.
3. Optional character LoRA (10–20 images, ~30–60 min training) for
   characters that recur across films.
Start with 1, test on the phone, then 2.

## Handy commands (Termux)
```bash
# update + restart backend
cd ~/movie-studio && git pull origin feature/storyforge-pipeline && pkill -f uvicorn; sleep 3; bash storyforge/scripts/start_backend.sh
# backend log
cat ~/backend.log
# Kaggle state of a project
F=$(ls ~/movie-studio/storyforge/backend/storage/<id>*/project.json); grep -o '"kaggle_[a-z_]*": [^,}]*' $F
```
