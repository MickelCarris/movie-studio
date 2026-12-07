# StoryForge AI

**Story → Animated Film. 100% free. No paid services.**

## What it does

1. Type your story (Tamil or English)
2. AI splits it into cinematic scenes with visual prompts
3. Edge TTS generates voice for each scene (free, offline)
4. Kaggle renders animated video — CogVideoX-5B (best quality) with Wan2.1 fallback
5. Import clips → FFmpeg assembles with voice + music + subtitles
6. Download YouTube-ready MP4

---

## Setup

### Backend (run on your laptop or any server)

```bash
cd storyforge/backend
pip install -r requirements.txt
cp .env.example .env        # edit if needed
uvicorn app.main:app --reload --port 8000
```

API docs: http://localhost:8000/docs

### Mobile app

```bash
cd storyforge/mobile
flutter pub get
# Android emulator:
flutter run
# Real device (replace IP):
flutter run --dart-define=API_BASE_URL=http://192.168.1.x:8000
```

---

## Workflow

### 1. Plan
- Open app → New Film
- Type title + story, pick language + voice gender
- Tap **Plan scenes** → AI creates scene breakdown

### 2. Voice
- Tap **Generate voice** → Edge TTS creates per-scene narration MP3s

### 3. Kaggle render
- Tap **Download render_request.json** → share to your computer
- Open Kaggle: https://kaggle.com/kernels
- Create new notebook → GPU T4 → upload `render_request.json`
- Upload `kaggle/storyforge_render.ipynb` or paste `kaggle/render.py`
- Run → download each `scene_NNN.mp4` from Output
- In app: tap each **Scene N** chip → pick the MP4 → import

### 4. Finalize
- Optionally upload background music
- Tap **Assemble film** → FFmpeg merges everything
- Tap **Download & Share** → MP4 + SRT ready

---

## Quality

| Model | Quality | Time/scene (T4) |
|-------|---------|-----------------|
| CogVideoX-5B | ★★★★☆ realistic animated | ~10 min |
| Wan2.1 1.3B | ★★★☆☆ basic animated | ~3 min |

CogVideoX-5B is used by default. If T4 VRAM runs out, Wan2.1 kicks in automatically.

---

## Lip sync (optional)

Requires [Wav2Lip](https://github.com/Rudrabha/Wav2Lip) installed locally.
Set `WAV2LIP_DIR` and `WAV2LIP_CHECKPOINT` in `.env`.
Use the `/api/projects/{pid}/lipsync` endpoint.

---

## YouTube guidelines

Always review before uploading:
- You own or have permission for all content
- Disclose AI-generated content
- Review community guidelines manually
