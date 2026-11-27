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

1. Download the Windows installer from https://ollama.com/download and run it.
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
