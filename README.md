# Movie Studio

## Run the development app

Start the backend from PowerShell:

```powershell
Set-Location D:\movie_studio\backend
python -m pip install -r requirements-dev.txt
$env:FFMPEG_PATH = 'C:\path\to\ffmpeg.exe'
$env:FFPROBE_PATH = 'C:\path\to\ffprobe.exe'
python -m uvicorn main:app --host 127.0.0.1 --port 8000
```

No API key is needed. Movie Brain and Story Writer use the local AI (Ollama)
by default; see "Local AI" below. Gemini is optional: put `GEMINI_API_KEY` in
`backend\.env` only if you want to choose Gemini. Never put the key in Flutter
configuration.

From a second PowerShell window, launch Flutter Web:

```powershell
Set-Location D:\movie_studio
flutter run -d chrome
```

The Media Library accepts MP4, MOV, MKV, WebM, AVI, MPEG, and WMV files up to
250 MB. Media and thumbnails are stored outside the source tree under
`%USERPROFILE%\Videos\MovieStudio\media` by default; set `MOVIE_MEDIA_DIR` to
choose another absolute folder. Temporary upload/export files go to
`D:\movie_studio\temp` (override with `MOVIE_TEMP_DIR`) and are deleted after
each job. The backend only accepts local browser origins by default. Set
`CORS_ALLOWED_ORIGINS` to a comma-separated allowlist when serving the Flutter
app from a different origin.

## Local AI (Ollama, free and offline)

1. Download the Windows installer from https://ollama.com/download and install
   it on D: so C: stays free: `OllamaSetup.exe /DIR="D:\Ollama"` (this laptop
   already has it in `D:\Ollama`).
2. Open a **new** PowerShell window (so it sees `OLLAMA_MODELS=D:\DevCache\ollama`,
   which keeps models off the C: drive) and run:

   ```powershell
   ollama pull qwen3.5:2b-q4_K_M
   ```

   That is a 1.9 GB download. After that, no internet is needed.
3. Ollama starts automatically (tray icon). If it isn't running, open
   "Ollama" from the Start menu or run `ollama serve`.
4. Check it: `python backend\brain_live_check.py` from the project folder.

Settings (environment variables or `backend\.env`):

| Setting | Default | Meaning |
|---|---|---|
| `MOVIE_BRAIN_PROVIDER` | `ollama` | Default AI for Movie Brain and Story Writer (`ollama` or `gemini`) |
| `MOVIE_BRAIN_MODEL` | `qwen3.5:2b-q4_K_M` | Ollama model; `qwen3.5:4b-q4_K_M` is smarter but slower and needs ~3.5 GB free RAM |
| `OLLAMA_URL` | `http://127.0.0.1:11434` | Where Ollama listens |
| `MOVIE_BRAIN_TIMEOUT_SECONDS` | `120` | Max time to interpret one instruction |
| `OLLAMA_STORY_TIMEOUT_SECONDS` | `570` | Max time for the local AI to write a story |

In the app, the Movie Brain panel has a picker: **Local AI (Ollama)** or
**Gemini (online)**. If the chosen AI is unavailable, Movie Brain says why and
falls back to basic keyword commands.

## Editing features (all free, offline, FFmpeg)

- **Sound:** per-clip volume (0-200%), mute, fade in/out (picture and sound).
- **Music:** *Import music* (MP3, WAV, M4A, OGG, FLAC, OPUS), *Use as music*,
  then set volume, start/end time, fades and repeat. Music plays under the clips.
- **Titles and end credits:** text, position, size, colour, start, duration, fade.
- **Transitions:** crossfade or fade to black into the next clip.
- **Subtitles:** *Make subtitles* runs Whisper offline. Edit the lines, then burn
  them into the video or *Download .srt*.
- **Export:** YouTube 16:9 or Shorts 9:16, 720p or 1080p, fit (bars) or fill
  (crop). Shows each stage and the final file size.
- **Projects:** save, save as, open and new (files in `D:\MovieStudio\projects`).
- **Undo/redo:** buttons or Ctrl+Z / Ctrl+Y, for every edit including Movie Brain plans.
- **Movie Brain everywhere:** the gold *MOVIE BRAIN* tab on the right edge of
  every screen (side panel on PC, bottom sheet on phone).

| Setting | Default | Meaning |
|---|---|---|
| `FFMPEG_PATH`, `FFPROBE_PATH` | (required) | FFmpeg with libopenh264 and aac |
| `WHISPER_CLI_PATH` | `D:\Tools\whisper\bin\Release\whisper-cli.exe` | whisper.cpp program (CPU build from github.com/ggml-org/whisper.cpp releases) |
| `WHISPER_MODEL_PATH` | `D:\Tools\whisper\models\ggml-base.bin` | Whisper model (multilingual base, 148 MB) |
| `MOVIE_PROJECTS_DIR` | `D:\MovieStudio\projects` | Saved projects |
| `MOVIE_TITLE_FONT` | Arial Bold | Font file for titles |

## Upload to GitHub (private)

```powershell
powershell -ExecutionPolicy Bypass -File D:\movie_studio\scripts\push_to_github.ps1
```
It checks that no secrets, media or build files are in git, logs in (first
time), creates the private `movie-studio` repository and pushes.

## Test on an Android phone (same Wi-Fi)

1. Laptop and phone on the same home Wi-Fi.
2. Allow port 8000 through Windows Firewall once (PowerShell **as
   Administrator**), private networks only:

   ```powershell
   New-NetFirewallRule -DisplayName "Movie Studio backend" -Direction Inbound -Protocol TCP -LocalPort 8000 -Action Allow -Profile Private
   ```

   If Windows shows your Wi-Fi as "Public", switch it to "Private" in
   Settings > Network & Internet > Wi-Fi > (your network).
3. Start the backend for the network:
   `powershell -ExecutionPolicy Bypass -File D:\movie_studio\scripts\start_backend_lan.ps1`
   It prints the address to use, e.g. `http://10.220.35.164:8000`.
4. On the phone's browser, open that address. It should say
   "AI Movie Studio backend is running!".
5. Connect the phone by USB (USB debugging on) and run
   `powershell -ExecutionPolicy Bypass -File D:\movie_studio\scripts\run_on_phone.ps1`
   (or add `-Install` to just build and install the APK).

Plain `http://` is allowed in **debug builds only**
(`android/app/src/debug/res/xml/network_security_config.xml`); release builds
still require HTTPS. The backend has no login, so only expose it on a trusted
network.

## Caches on D: (keeps C: free)

User environment variables: `GRADLE_USER_HOME=D:\DevCache\gradle`,
`PUB_CACHE=D:\DevCache\pub`, `PIP_CACHE_DIR=D:\DevCache\pip`,
`OLLAMA_MODELS=D:\DevCache\ollama`. Open a new terminal after changing them.

## Tests

From the project root:

```powershell
python -m unittest discover -s backend -p "test*.py"
flutter test
flutter analyze
```
