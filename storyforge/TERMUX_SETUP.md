# Run StoryForge backend on your Android phone (Termux)

No laptop needed. Everything runs on your phone.

## 1. Install Termux
Download from F-Droid (NOT Play Store — Play Store version is outdated):
https://f-droid.org/packages/com.termux/

## 2. Setup (run once)
```bash
pkg update -y
pkg install -y python ffmpeg
pip install fastapi uvicorn[standard] python-multipart pydantic pydantic-settings edge-tts httpx
```

## 3. Get the backend
```bash
pkg install -y git
git clone --depth 1 https://github.com/MickelCarris/movie-studio /data/data/com.termux/files/home/movie-studio
cd movie-studio/storyforge/backend
```

## 4. Run backend
```bash
cd ~/movie-studio/storyforge/backend
uvicorn app.main:app --host 0.0.0.0 --port 8000
```

## 5. Install the APK
- Download `app-debug.apk` from GitHub Actions
- Install on your phone
- Open app — it connects to localhost:8000 automatically

## Notes
- Keep Termux open in background while using the app
- FFmpeg is included in Termux — merge will work
- Edge TTS needs internet for voice generation
- Kaggle render needs internet (free GPU)
- Ollama won't run on phone — keyword fallback will be used for scene planning
