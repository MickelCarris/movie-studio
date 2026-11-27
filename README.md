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

The backend also requires the existing `GEMINI_API_KEY` in `backend\.env` for
Story Writer. Do not put that key in Flutter configuration.

From a second PowerShell window, launch Flutter Web:

```powershell
Set-Location D:\movie_studio
flutter run -d chrome
```

The Media Library accepts MP4, MOV, MKV, WebM, AVI, MPEG, and WMV files up to
250 MB. Media and thumbnails are stored outside the source tree under
`%USERPROFILE%\Videos\MovieStudio\media` by default; set `MOVIE_MEDIA_DIR` to
choose another absolute folder. The backend only accepts local browser origins
by default. Set `CORS_ALLOWED_ORIGINS` to a comma-separated allowlist when
serving the Flutter app from a different origin.

## Backend tests

From the project root:

```powershell
python -m unittest discover -s backend -p "test*.py"
```
